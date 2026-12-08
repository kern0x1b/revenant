# How the recompiler works

The recompiler lifts each arm64 function to LLVM IR (through [Rellume](https://github.com/aengelke/rellume)), rewrites
the Objective-C class, protocol and ivar metadata and the data binds for the 32-bit runtime, re-emits the code as
armv7, and links it against a small support runtime plus generated ABI bridges. The result is an ordinary armv7
Mach-O that an iOS 6 device or the emulator loads and runs as a normal app.

Paths are relative to the top of revenant.

## The pipeline

| Component | Role |
|---|---|
| `recompiler/src/xlate/` (target `xlate`) | Lifts arm64 to LLVM IR, recovers jump tables, rewrites Objective-C class, protocol and ivar metadata and data binds to the 32-bit layout, and emits `lifted.bc`. |
| `recompiler/src/xlate/` (target `xlgen`) | Generates the guest-to-host ABI bridges (calling convention, `va_list`, blocks, Objective-C message dispatch, data-symbol shims) from the SDK headers. |
| `recompiler/src/runtime/` | The armv7 support runtime: message routing, block bridging, weak references, ivar-layout reconciliation and Objective-C compatibility shims. It is compiled per translation, because it includes the state header that xlate writes for each app. |
| `recompiler/tools/translate.lua` | The end-to-end pipeline: arm64 executable to armv7 iOS 6 executable, or to a library with `XL_LIBRARY=1`. |
| `recompiler/tools/ipa.lua` | The same for a whole `.ipa`, its embedded frameworks lifted as guest images. |
| `recompiler/tests/`, `recompiler/tests/perf/` | The translator's regression programs, and the on-device translated-versus-native benchmark. |

Rellume, farmdec and BlocksRuntime are packages of the package repository, pinned by commit, with the changes of this
project as patches. Rellume is the lifter, and it is built for AArch64 only, the one architecture xlate lifts.

## Memory model

- The guest keeps its arm64 memory image, rebased below 4 GiB. Guest address equals host address, so the lifted code
  uses the guest's pointers as 32-bit host pointers without any translation.
- Pointers are not narrowed during the lift. The guest keeps its 64-bit field and struct layouts, and the boundary
  converts them.
- The system frameworks stay native armv7. Code runs natively; only the crossings into system frameworks go through
  bridges generated from the SDK headers.
- At the boundary, scalars are extended or narrowed with an overflow check (an overflow stops the program with a
  diagnostic); structs by value are converted field by field; pointers to scalars or objects are copied into a host
  temporary and back; pointers to structs are copied and copied back unless `const`; counted arrays are converted
  element by element; callbacks go through pools of static trampolines per signature; blocks are wrapped (see below);
  `printf`-family formats are rewritten; weak references pass the guest slot's address; fast enumeration has a
  hand-written marshaller.

A rebased word is slid as dyld slides it, as a whole 64-bit value: the address part moves to the guest base and the
top byte stays. The top byte is data. A Swift `String` whose literal lives in the image has `0x80` (immortal) in its
object word, and `swift_bridgeObjectRetain` tests bit 63 to leave the literal alone. A word that lost that bit would be
taken for a native object and retained, which writes into `__cstring`.

## What a lifted function is

Rellume lifts a function from its start with every block that its direct branches reach, so the unit of lifting is the
control-flow graph, not the symbol. Two cases are handled in xlate with changes to Rellume
(`packages/r/rellume/patches`, patches 0012 and 0013):

- **A jump table's targets are entries of the function that holds the table.** The function has several entries: its
  first block loads `pc` and switches to a stub per entry that unpacks the registers and branches to the entry's
  block. A block that several entries reach exists once. An indirect jump that can still reach such a target enters the
  function again with a `switch` on `pc`.
- **A branch to the start of another function is a tail call.** The decoder stops at an address that
  `LC_FUNCTION_STARTS` lists, and the branch becomes a call of that function that keeps the stack constant (`musttail`,
  through `xl_tail` when the address is not known to be a function). In a function that has landing pads the call is a
  plain call; see the exceptions entry below.

`xlate --report-duplicates` (`XL_REPORT_DUPLICATES=1`) prints how many guest instructions the lift decoded in all and how
many of them were different, per kind of function and per image.

## Classes the Swift runtime lays out

Swift keeps class metadata in the platform's `objc_class` layout (arm64: isa, superclass, two cache words, a data word
with the `class_ro_t` and the Swift flags, then Swift's own fields) and reads those fields itself. iOS 6's libobjc has a
32-bit `objc_class` and none of the calls the Swift runtime uses to register classes. A class the guest lays out in
that layout keeps it, and the host runtime gets a **shadow**: an ordinary host class built from the guest's `class_ro_t`
(name, superclass, instance and class methods, instance size). The bridge translates a class to and from its shadow
where it crosses (`xl_class_in`, `xl_class_out`). Nothing writes to the guest object. The code is
`recompiler/src/runtime/swift_classes.m`.

- A shadow is made when the Swift runtime hands a class over, through the calls the bridge provides
  (`_objc_readClassPair`, `__objc_realizeClassFromSwift`, `_objc_setHook_lazyClassNamer`, `_objc_setHook_getImageName`,
  `_objc_setHook_getClass`; `recompiler/src/runtime/bridge-provides.txt`). A class in `__objc_classlist` is made at
  start-up. A class listed only in `__objc_clsrolist` is made when the first message or call reaches it.
- A class whose `ro` gives no name (a generic class instantiated at run time, or a prespecialized one) is named by the
  Swift runtime's own lazy class namer, which the shadow builder asks.
- Only Swift classes whose whole ancestry is the guest's own move to this layout (`SplitGuestLayoutClasses` in
  `recompiler/src/xlate/objc.cpp`). A Swift class with a host ancestor, and every Objective-C class, keep the host layout
  that the class-list rewrite gives them, because host code sends their instances messages.
- With `--swift-host-ancestors` (`XL_SWIFT_HOST_ANCESTORS=1` for `translate.lua`) a Swift class with a host ancestor moves
  too, in every image that is not a runtime image. The class then has two classes, a **twin pair**: the guest's own,
  untouched (what Swift reads), and a host shadow whose superclass is the host ancestor, with a copy of the Swift part of
  the guest's class after its 20 bytes. An instance is a real host object (its isa word is the shadow), so host code can
  message it. The guest's class gets a guest-layout twin of the host ancestor as its superclass, so the Swift runtime can
  walk the ancestry (`xl_publish_twins`). Until a Swift class with that ancestor exists, the host class goes out under its
  own address, so `class_getSuperclass` of a guest class and `object_getClass` of an `NSObject` agree with
  `&OBJC_CLASS_$_NSObject`. A class of the guest's own image never gets a twin. The runtime keeps the tables in both
  directions (`xl_guest_to_host`, `xl_host_to_guest`, `xl_host_twin`, `xl_twin_host`).
- The copy of the Swift part is made when the shadow is built and again before `+alloc` (`xl_swift_sync_class`), because
  the Swift runtime writes into its class when it first uses it.
- The host's libobjc does not run the `.cxx_destruct` of a guest class it did not read from an image. The runtime runs the
  guest's `.cxx_destruct` of each shadow in the instance's ancestry when the last `[super dealloc]` leaves for a host
  class (`xl_swift_super_dealloc`). A shadow whose guest class has no `-dealloc` gets one that does the same.
- A class compiled for iOS 12.2 or later marks itself Swift with bit 1 of its data word, not bit 0 of the guest's
  libswiftCore (built with `-DSWIFT_CLASS_IS_SWIFT_MASK=1ULL`). The runtime rewrites the bit when it sets the class up.
- A class that the Swift runtime builds at run time (`_ContiguousArrayStorage<T>`, `_DictionaryStorage<K, V>`) copies the
  superclass's instance size, alignment mask and vtable only when the superclass metadata is the guest's. The runtime
  therefore reconciles the new class with its superclass when it registers the shadow (`xl_reconcile_swift_super`): it
  raises the alignment mask, moves the instance start behind the superclass's instance, shifts `ro->instance_size`, the
  metadata's size and the field offset vector by the same amount, and fills the vtable slots the class left empty. A
  class smaller than its superclass stops the program with the class named.
- A shadow cannot give the host an *instance* that the guest allocated. The bridge looks the shadow up when a guest message
  reaches the instance and answers `-retain`, `-release` and `-autorelease` with the guest's own methods. A class object
  the guest holds is not reference counted, and the bridge answers those three with the object itself.
- A shadow carries no protocols, properties or ivars yet. A class that has any says so in the shadow log (create
  `/private/var/revenant/xl-shadow-log` on the device, then read `xlate-shadow.log`).
- A method that a shadow adds is a block IMP that carries `self`, the selector and four more words to the guest method,
  unless the method has a typed host IMP. `xlgen` builds one from the SDK's declaration for every method of a class in the
  class list and of the `ro` of a generic class (`swift_generic_methods` in the manifest). The runtime finds it by the
  guest function (`xl_swift_methods`). The typed IMP converts what words cannot carry: a block (through the block bridge),
  an `id *` buffer whose length is another argument, a record such as `NSFastEnumerationState`. A method with a block and
  no typed IMP stops with a message when it is called.

**Telling a host class from a guest class.** The Swift runtime reads a word at offset 32 of a class (`ClassMetadata`'s
`Data`). A host class has a 20-byte `objc_class`, so that word is whatever follows the class in the host's memory. The
arm64 runtime therefore answers `isTypeMetadata()` with `false` for a class that lies neither in the guest images
(`xl_guest_image_low`, `xl_guest_image_high`) nor in the arena that the host reserved for runtime-built metadata
(`xl_guest_arena_low`, `xl_guest_arena_high`). The generated bridge copies the four words into the guest
(`common-includes.h` and `uikit-includes.h` declare them). The arena is the part of the loader's reservation right after the
guest images. Every other read of the word and `isPureObjC()` goes through `isTypeMetadata()`. The superclass is read by
layout as well: a class that `isPureObjC()` answers through `class_getSuperclass`, any other through its field. The patches
are `packages/s/swift-runtime/patches/a-class-outside-the-guest-images-is-not-class-metadata.patch`,
`.../the-metadata-allocator-takes-the-guests-metadata-from-the-hosts-arena.patch` and
`.../the-superclass-of-a-class-of-the-host-comes-from-the-host.patch`.

**`for … in` of the guest over a host collection.** The guest's `NSFastEnumerationState` is 64 bytes with 64-bit items; the
host's is 32 bytes with 32-bit items. `xl_manual_fast_enumeration` keeps the host's state in four of the five `extra`
words of the guest's state, asks the host collection for a batch, and hands the batch over through the buffer the guest's
loop passed (at most 16 items a call). The guest's `state` word remembers how many items have been handed over, so the
enumeration state lives in the loop's own frame and any number of loops, nested or on any number of threads, are
independent. A host collection may answer with more items than the buffer holds, in its own storage; the bridge is then
called once for every 16 items of that answer. A collection that changes under a loop raises `objc_enumerationMutation`,
at most 15 items later than the host's loop would, because the bridge compares the host's mutations word each time it
hands on a batch. One case is not served: a host caller that enumerates a guest collection which forwards the call to a
host collection. The typed IMP narrows the state back word by word, and that does not fit the host's state, so the call
stops with `… does not fit the host type` and names `xl_g_NSFastEnumerationState`.

**Proxies for guest objects that the host messages.** A guest object of a class that the Swift runtime builds at run time,
or a static Swift class that the guest autoreleases, is not an Objective-C object for the host. When a pointer to such an
instance crosses to the host (`xl_object_in`, the receiver of a host message), `recompiler/src/runtime/proxy.m` gives the
host a **proxy**: an instance of `XLProxy.<shadow name>`, a subclass of the shadow made once per guest class, whose extra
bytes hold the guest pointer. Messages from the host are entered in the guest with the guest pointer (`xl_self_out`), and a
proxy that crosses back gives the guest its own pointer again (`xl_object_out`), so identity holds on a round trip.

- A parameter typed as an Objective-C object gets a proxy. A parameter typed as a Core Foundation record that the SDK marks
  as bridged to a Foundation class (`CF_BRIDGED_TYPE(NSDictionary)` and the like, read by `xlgen`) takes the same path. In
  the iOS 26.2 SDK the set is `CFArray`, `CFAttributedString`, `CFBoolean`, `CFCalendar`, `CFCharacterSet`, `CFData`,
  `CFDate`, `CFDictionary`, `CFError`, `CFFileSecurity`, `CFLocale`, `CFMachPort`, `CFMessagePort`, `CFNull`, `CFNumber`,
  `CFReadStream`, `CFRunLoopTimer`, `CFSet`, `CFString`, `CFTimeZone`, `CFURL` and `CFWriteStream`. A record bridged to `id`
  (`CFAllocator`, `CFRunLoop`, `CFUUID` and the others) is not toll-free and stays a plain pointer.
- Not covered, because the type names no object: a result of such a type, a value inside a collection that the guest fills
  through `CFDictionarySetValue`, `CFDictionaryCreate` or `CFArrayAppendValue`, and an `inout` slot such as `CFErrorRef *`.
- The proxy class replaces `retain`, `release`, `autorelease`, `retainCount`, `_tryRetain`, `_isDeallocating`,
  `allowsWeakReference` and `retainWeakReference` with `NSObject`'s, so host reference counting never runs guest code.
  `-class` answers the shadow, so `isKind(of:)` looks like the Swift type.
- A live proxy holds one count on the guest object (`swift_retain` in the guest, `swift_release` in the proxy's
  `dealloc`). While the host holds the object, the guest's `isKnownUniquelyReferenced` is false, and a copy-on-write value
  whose storage was handed out is copied on its next mutation. The guest object's `deinit` runs when the proxy dies.
- A guest method that the host calls returns its result at the count its selector promises. For the `alloc`, `new`,
  `copy` and `mutableCopy` families the result goes through `xl_object_in_owned` (`xl_proxy_owned`), which retains the
  proxy for the host and releases the guest's returned +1.
- Two tables answer the questions, under two locks: the classes (guest class to proxy class, read-write lock) and the
  proxies (guest pointer to a weak reference to the live proxy and the proxy that owns the entry, mutex). A lookup takes the
  weak reference with `objc_loadWeakRetained`, so a proxy that is already deallocating is not revived; the dying proxy
  removes the entry only if it still owns it. At most one proxy of a guest object is alive at a time.
- Objects of a *static* guest class that the guest autoreleases (a `getVaList` builder, for instance) get a proxy at their
  first autorelease (`xl_proxy_hold`), and `_objc_rootAutorelease` puts the proxy in the pool in place of the object.
- `XL_PROXY=0` turns the proxies off. It exists so that the tests show the proxies are needed: the host then reaches the raw
  guest object and stops with a signal 11.

**Method implementations (`IMP`).** An `IMP` is a bare code address, and the guest and the host disagree on what one means.
A guest method's `IMP` is the guest function, and the host reaches it through a block `IMP` that `class_addMethod`,
`class_replaceMethod` and `method_setImplementation` build (`xl_host_imp_for_guest`, cached per guest function and
selector; only `self`, `_cmd` and up to four 32-bit word arguments cross, anything else is an `xl_unsupported` with the
reason). A host `IMP` that reaches the guest (`class_getMethodImplementation`, `method_getImplementation`,
`imp_implementationWithBlock`) becomes a fake guest address in a region the runtime owns (`xl_imp_region`, 4096 slots; one
`IMP` asked for twice gets the same address). `xl_lookup` falls back to `xl_imp_lookup` for an address in that region,
which routes the call through the bridge for the method's type encoding and forces that exact `IMP` (`xl_take_forced_imp`).
A block `IMP` has no selector and cannot be called as a function from the guest; that is a fault.

**Blocks.** A block parameter of a host function becomes a host block that holds a copy of the guest block (`Block_copy` in
the guest) and invokes it. The guest copy belongs to that one host block: the generated stub takes it with a count of +1 and
both go when the stub returns. An API that keeps the block past the call (`dispatch_async`) has copied it, and the copy
keeps the guest block until the host releases it. ARC operations on guest blocks (`objc_retainBlock`) go to the guest's
`_Block_copy`, because a guest block carries the arm64 `Block_layout`. A block the host passes to a guest method that no SDK
header declares is wrapped by the generic `xl_hblock_generic_invoke`, which reads the host block's signature from its
descriptor.

**Function pointers the guest hands to the host.** The host cannot call a guest address, so a function pointer parameter
becomes one of 32 host trampolines of its signature, each bound to the guest function it was given. The slot is counted:
for functions the host runs only during the call (`dispatch_once_f`, `dispatch_sync_f`, `dispatch_barrier_sync_f`,
`dispatch_apply_f`, `pthread_once`, `qsort`, `bsearch` and the Core Foundation apply and sort functions) the slot is freed
when the call returns; for functions that run once later (`dispatch_async_f`, `dispatch_after_f`, `dispatch_barrier_async_f`,
`dispatch_group_async_f`, `dispatch_group_notify_f`) it is freed when the trampoline has run the function; for every other
function (a `pthread_key` destructor, an event handler, a signal handler, `atexit`) it is held for good. Two registrations
of one function share a slot. A function with all 32 slots live stops the program, with the count of each kind in its
message.

**Opaque words the guest hands to the host.** A pointer position of the host is 32 bits wide, so a guest value above 4 GB
there stops the program with `does not fit the host type`. Some positions only carry a word that the host stores, compares
or hands back and never reads through. `recompiler/src/xlate/opaque_words.h` lists these positions explicitly, each as a
function (or selector) and an index with the meaning the SDK headers give it: the keys and values of associations and
queue specifics, the contexts of the `dispatch_*_f` functions, the values and results of the thread functions, the thunk of
`qsort_r`, the Foundation tables with the pointer personality, the Core Foundation collections with NULL callbacks, the
`info` of timers, sources, observers, streams, sockets and ports, the arguments of `performSelector:withObject:`, and the
result of a `void *(*)(void *)` callback. Nothing is picked by the name of a parameter. A word that fits passes as the pointer
it is; a word that does not takes a slot of the table of opaque words (`recompiler/src/runtime`, `xl_widen_pointer` through
`xl_alias_pointer` and `xl_object_out` map a slot back to its word). The slot is in a region reserved without access rights,
4 modulo 8, so a host that reads through it faults at once. The table holds 262144 distinct words (`XL_WORD_SLOTS`), and the
next one stops the program. The table is checked against the SDK declaration when a function is bridged; a row that names
a parameter that does not exist or is not a pointer makes the function `UNSUPPORTED: opaque word table: ...` in
`report.txt`. The positions left out on purpose are those where the host retains or messages the value (an
object-personality collection, the asynchronous `performSelector` forms, `NSThread` and `NSTimer` arguments); a word above
4 GB there is still refused.

**`scanf` family.** The guest `long`, `size_t`, `ptrdiff_t`, pointers and `%n` are 8 bytes and the host's are 4. The varargs of
`scanf`, `sscanf` and `fscanf` are read into host temporaries for the conversions that differ, the call goes to `vscanf`,
`vsscanf` or `vfscanf`, and the temporaries are widened back only for the conversions the call completed (`xl_scanf_marshal`,
`xl_scanf_finish`).

**`getaddrinfo`, `class_copyMethodList`, `class_copyIvarList`.** The guest `struct addrinfo` is 48 bytes and the host's 32;
the result is converted into a `calloc`ed array of guest-layout nodes behind a header that `freeaddrinfo` finds by its magic.
The host's 4-byte `Method` pointers of `class_copyMethodList` are widened in place into 8-byte slots, and `class_copyIvarList`
does the same.

**Host constants at 4 mod 8.** The guest Swift runtime clears the low three bits of an object pointer, so an object that the host
hands out at an address that is not a multiple of 8 comes back as another object. The host's `malloc` blocks and its singletons
are 0 mod 8. The constant strings (`__NSCFConstantString`, the `__DATA,__cfstring` constants of CoreFoundation, Security,
SystemConfiguration, IOKit and the app) and some `Protocol` objects are not. `recompiler/src/runtime/alignment.m` gives the
guest an **alias** instead: for a constant string a copy made with a private `CFAllocator` over a 4 MiB arena
(`XL_ALIAS_ARENA`), for a `Protocol` a 16-byte shell that holds the isa word and the name. The same constant is the same alias
for every caller and every thread. Each alias sits behind an 8-byte header that holds the original, so the host gets the
original constant back (`xl_narrow_pointer`, `xl_object_in`). An object at 4 mod 8 that is neither a constant string, nor a
protocol, nor a class stops the program with its class named.

**What an import of a guest image becomes.** `xlgen` sorts every symbol that no guest image defines by what differs between
the arm64 guest and the armv7 host. A symbol it cannot place is `UNSUPPORTED` in `report.txt`, is printed by the translation,
and aborts with its name if the guest reaches it. Nothing is stubbed to look like it worked.

- *Same ABI*: the declaration is in `recompiler/include/common-includes.h` and the call goes through the generated bridge.
  Variadic functions with a format get their `va_list` variant.
- *Layout differs*: a bridge by hand in `recompiler/src/runtime/bridge.m`, with a case in `recompiler/tests/hostbridges`
  (for example `CGColorCreate`, `getifaddrs`, `localeconv_l`, `swprintf`).
- *`sysctl` and `sysctlbyname`*: a manual bridge (`recompiler/src/runtime/sysctl_bridge.m`). The value of a name is translated
  by the layout of its name, not by a size; see [the library-mode reference](../../reference/recompiler/library-mode.md#sysctl-and-sysctlbyname).
- *Opaque handles*: `catopen`, `malloc_default_zone`, `malloc_zone_from_ptr` and `copyfile_state_alloc` return host pointers
  that the guest only hands back. `-1` crosses as `-1`.
- *Data*: `__progname` is a copy of the host's pointer, filled at start-up. `NSDataDeallocatorFree`, `Unmap` and `VM` are
  private blocks of Foundation that iOS 6.1.3 does not have; the guest gets blocks of its own that call `free`, `munmap`
  and `vm_deallocate`. `__swiftImmortalRefCount` is an absolute symbol of libswiftCore (`0x80000004ffffffff`): a bind to it
  takes the value, unslid.
- *`__chkstk_darwin`*: the stack probe of a large arm64 frame. It keeps every register but `x16`, `x17` and the flags, and
  touches each page of the new frame so that a frame cannot jump over the guard page.
- *Not implemented, and loud*: `__Unwind_RaiseException`. The functions of a guest libc++abi that call it are replaced by the
  host's exception functions (see below), so only a guest that raises an exception without libc++abi reaches the fault.

## Decisions in the translator

- **Ivar layout never shrinks.** The translator does not slide guest ivars down when the host superclass is smaller than
  the arm64 one. The lifted code addresses ivars with arm64 offsets, so a shrunken instance would leave the last ivar past
  the allocation. The ivar's original offset is taken from the arm64 offset (`ivar.offset_value`), and the 8-byte slots are kept.
- **Floating-point data symbols** such as `NSFoundationVersionNumber` and `UIWindowLevelNormal` are bridged through a copy
  of the guest's globals that is filled at start-up, in the guest's float width.
- **Large binaries are split, and the globals stay whole.** A module of more than `XL_OBJECT_BYTES` of bitcode (6 MB by
  default) is split into pieces of about that size, compiled `XL_COMPILE_JOBS` at a time (4 by default). Two limits ask for it:
  direct calls reach 32 MB, so the pieces let ld64 insert branch islands; and an armv7 Mach-O scattered relocation addresses
  24 bits of a section, so a function with a landing pad (whose SjLj frame uses a label difference between `__text` and
  `__gcc_except_tab`) cannot be in an object whose `__text` passes 16 MB. All globals (the rehosted guest image and the
  Objective-C metadata) stay in one data object, and only the functions are distributed, using `llvm-extract --delete`. A
  global moved to another piece leaves `__objc_classlist` pointing at the wrong class objects.
- **Every Objective-C list of the executable is merged before linking.** The guest's `__objc_*` lists and those of host objects
  are merged into `__xlcls`, `__xlcat` and `__xlproto` before ld64 links, and `translate.lua` renames them back to the real
  section names afterwards, because the ld64 pass otherwise fails in `fixClassAliases`.
- **C++ runtime.** `__cxa_atexit` is bridged: the guest's static destructor is recorded and run through the runtime.
  `operator new`, `new[]`, `delete` and `delete[]` go to the host allocator.
- **Exceptions.** Objective-C and C++ exceptions pass through lifted frames, from guest code to guest code and from host code to
  guest code. The host armv7 runtime unwinds with setjmp/longjmp function contexts, and a lifted function has none. xlate therefore
  reads the guest's `__unwind_info` and LSDA (and the `__eh_frame` entry of a function the compact encoding cannot describe), and
  turns every lifted call that has a landing pad into an `invoke`. Its unwind edge is a `landingpad` that names the host's
  personality routine (`__objc_personality_v0`, `__gxx_personality_sj0` or `__gcc_personality_sj0`) with the catch types of the
  LSDA. At the pad the callee-saved registers and the stack pointer come back from a snapshot taken before the call. A pad inside a
  continuation does not nest another host frame: it leaves a marker in the program counter, and one loop calls the next
  continuation, so a loop that catches many exceptions keeps a constant stack. `objc_begin_catch` and `__Unwind_Resume` go to the
  host; the last one calls `_Unwind_SjLj_Resume`, because iOS 6 has no `_Unwind_Resume`. xlate prints how many call sites in how
  many functions unwind to how many landing pads, and counts the ones it left as plain calls (an exception specification, an
  unknown personality, a function that mixes personalities).
  - A C++ `throw` of guest code goes to the host's libc++abi. The whole exception ABI that a guest image imports or defines is a
    function of the runtime that calls the host's own; the list is `recompiler/src/xlate/host_routed.h`. `std::exception_ptr`
    of the guest is eight bytes that hold the thrown object, as on the host.
  - The `type_info` objects of every guest image are decoded by their arm64 layout and rebuilt, for each distinct name, as
    objects of the host's armv7 layout (`xl_typeinfos`). The fixed-size fundamental types map to the host's own `__ZTIi`,
    `__ZTIc` and the rest, so `catch (int)` takes an `int` that the host throws. Guest and host typed `catch` of a class that
    the other side defines do not match, because the layouts differ; `catch (...)` matches everything.
  - A tail call in a function that has landing pads becomes a plain call, so the caller's frame is gone when the callee throws
    and no pad of the caller is dispatched (`recompiler/tests/libexceptions`, `stepTail`).
- **Callbacks into the guest.** A thread has one set of guest registers, and host code that calls a guest function runs it on
  that set: a method libobjc dispatches (`+initialize`, a delegate method, `+class` of a guest root class), a block, a C
  callback, a hook. Every such call goes through `xl_invoke` or `xl_invoke_n`, which save and restore the program counter, the
  link register and `x0` to `x7` and return the callee's `x0`. A message send in flight also depends on the registers: the
  three places that route a message and then enter guest code with the arguments (`objc_msgSend`, `objc_msgSendSuper2` and the
  entry of a guest `IMP`) save `x0` to `x8` and `v0` to `v7` before they route and restore them after it. Routing can run guest
  code (the shadow of a statically laid out class sends `+class` to the superclass, and libobjc sends `+initialize` before it
  answers with the method), so that save is required.
  `recompiler/tests/classpair` has both cases.

## Status

- OneBusAway 2.3.2, the official arm64 App Store IPA, recompiles to armv7 and iOS 6 and reaches its interactive main screen:
  map view, search bar, tab bar, a native `UIAlertView`, and touch input. It has no app-specific rules and no source changes.
- The translated compute kernels of `recompiler/tests/perf` execute more instructions than the native armv7 build of the same
  source (the benchmark reports the ratio per kernel). No CPU cycles were measured on a device.
- Swift: a demo app with `libswiftCore` lifted as a guest image is being brought up. It does not yet run to its end.
  Swift metadata is 64-bit, so the guest's Swift runtime runs through the layout rules above.

## Scope and limits

- A translated program can also be built as a library that an app loads into its own process, at a fixed guest address
  (`XL_LIBRARY=1`); see [library mode](library-mode.md).
- The AES, SHA-1 and SHA-256 instructions of the ARMv8 Crypto extension, `PMULL` and the half-precision `FCVT` are lifted to
  calls of C helpers in the runtime, because armv7 has no instruction to lower them to
  ([the helpers](../../reference/recompiler/lifted-helpers.md)). SHA-512 and SHA-3 are not lifted: the iOS 6 target does not
  have them, and the one SHA-512 routine in the SDK images is behind a capability bit that the target never sets.
- Objective-C and C are supported. A C++ or Swift program is supported only through its guest runtime images (libc++,
  libc++abi, libswiftCore and the overlays); `setjmp` and `longjmp` through guest frames and the FPSR flags are not
  translated.
- A very large translated binary (100 MB and more) links through the module split above.
- iOS 7+ system APIs that the app calls must exist on the target. Ones that do not are reported, not stubbed; they belong to
  the backports.
- Functions that cannot be lifted (hand-written assembly in crash reporters, for instance) become traps that fault only if
  they are actually called.
- The condition flags do not cross a call. The lift treats a call and a return as clobbering NZCV, as the arm64 procedure call
  standard allows. The machine outliner of newer compilers can break that, so xlate scans every `bl` and `blr` of every guest
  image at every translation (`recompiler/src/xlate/flagflow.cpp`) for a read of the flags after the call, and stops the
  translation with the function, the call and the callee in the error. The check is `recompiler/tests/flagflow`. Until a
  second lifter configuration exists, build a guest image that has such a call with `-mno-outline`.
- The lift is deterministic: `xlate`, `llvm-split` and the linker give the same bytes for the same input. The final armv7 objects
  are deterministic with the llvm package's patch `packages/l/llvm/patches/llvm-sjlj-demote-phis-in-block-order.patch`, which
  orders the SjLj phis by block. A build with an llvm key from before that patch can differ in its object from run to run; compare
  such builds by what they do.
- A pathologically large single function (about 288 KB of arm64 code) makes rellume or LLVM assert during the lift. Real apps
  have no functions of that size.
