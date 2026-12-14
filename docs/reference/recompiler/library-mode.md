# Library mode

What `XL_LIBRARY=1` builds, the loader API, the file formats, the runtime switches and the device check. The design is in
[library mode](../../explanation/recompiler/library-mode.md); the commands are in
[the guide](../../guides/recompiler/build-and-translate.md#translate-a-library).

## Build interface

`XL_LIBRARY=1 xmake l -P . recompiler/tools/translate.lua <input>.dylib includes.h out/ [guest images]` writes `out/<name>.dylib`
and `out/<name>-classes.dylib`; the two files go into one folder, and the second is found by its name.

| Variable | Meaning | Default |
|---|---|---|
| `XL_LIBRARY` | build a dylib instead of an executable | unset |
| `XL_BASE` | address of the first guest segment: where the loader maps the guest image | `0x10000000` |
| `XL_INSTALL_NAME` | install name of the output | `@rpath/<name>.dylib` |
| `XL_METADATA_ARENA` | bytes of the arena for the metadata the guest's Swift runtime builds ([the budget](#the-address-space-budget-of-a-loaded-library)) | the writable segments of the guest images |
| `XL_WORD_SLOTS` | how many distinct opaque 64-bit words the guest may hand to the host; a power of two, 32 bytes of address space each | 262144 |
| `XL_ALIAS_ARENA` | bytes for the 8-aligned copies of host constants | 4 MiB |
| `XL_SWIFT_HOST_ANCESTORS` | Swift classes with an Objective-C ancestor are host objects with a twin | unset |
| `XL_REPLACES` | guest images that stand for system libraries | unset |
| `XL_NAMESPACE` | prefix of the Objective-C class names of every guest image but the first; `none` leaves the names | `XLG.` |
| `BACKPORTS_DIR` | folder with the `lib*Backports.dylib` of the app's build: the imports the iOS 6.1.3 shared cache lacks bind to them | unset |
| `XL_PROXY_CLASSES` | `1` keeps every class the Backports export bound to them, also one the iOS 6 cache has | unset |

A library for an app that ships the Backports is translated with `BACKPORTS_DIR`. Without it every weak import the cache lacks
(`NSURLComponents`, `NSURLQueryItem`, `NSURLSession`, `NSISO8601DateFormatter`, `WKWebView`, `NSDateInterval`, the `NSURL*Key` constants and
the like) is left unbound and is nil or zero on the phone, even though the app carries the class; the translation lists them in
`weak-absent.txt` and, for classes, in `uncovered-classes.txt`. With it the library gets one load command for each Backports library it uses
(`-dead_strip_dylibs` drops the others), by that library's install name, `/private/var/revenant/lib/org.revenant.backports/lib<Name>Backports.dylib`;
the app has to have those files. The registry and the loader do not change.

A class reference is covered, and bound strongly, when it is bound to a Backports library, or to a system library whose copy in the iOS 6.0 cache
exports the symbol (`dyld.exported_by`, the check the import check of the translation applies), or, for a flat lookup, when the class is in
`classes_armv7.json` of that cache. The others are uncovered: the translation imports them weakly (`macho.weaken_classrefs`), so a phone that lacks
them has nil and not a failed load. The class list is a JSON object, and it is read by its keys.

### Which class binds to the proxy and which to the system library

The Backports come first in the link, so every class symbol they export binds to them, whether or not the iOS 6 cache has the class: a Backports
library exports `_OBJC_CLASS_$_X` as an alias of its proxy `RevenantX` ([how the Backports load](../../explanation/backports-loading.md)). After the
link the translator moves part of those binds back, in `bind_system_classes` of `recompiler/tools/translate.lua`, with `rebind` of
`toolchain/modules/revenant/apple/macho.lua`: a class symbol (`_OBJC_CLASS_$_X` and `_OBJC_METACLASS_$_X`) that the library imports from a Backports library is
rebound to the system library the SDK links it from, unless one of these holds, in this order:

| Kept on the Backports because | Why |
|---|---|
| the class is not in `classes_armv7.json` of the iOS 6.0 cache (the deployment floor, `e.dyld`) | the system has no such class; the proxy registers one (`+load`) |
| `XL_PROXY_CLASSES=1` | keeps every class on the Backports (no test checks it) |
| the class is in `frameworks/Backports/tools/shadowed-classes.txt` (`XL_SHADOWED_CLASSES` names another list) | the system class lacks members the proxy has, and the proxy is the one that has them |
| a Backports library exports `___revenant_override_OBJC_CLASS_$_X` | the same marker `revenant.rebind` reads: the library says it replaces the system symbol |
| the iOS 6.0 cache does not export the symbol from the library the SDK links it from (`OS_dispatch_queue`, `OS_dispatch_source` from `libSystem.B.dylib`) | a strong bind to a library that does not export it fails when dyld loads the image |
| the SDK links no system library for the symbol | nothing to rebind to |

The system library is found by linking a probe object with a reference to each class symbol, against the frameworks of the real link and without the
Backports, and reading which library each symbol is imported from. A library that the `-dead_strip_dylibs` link dropped gets its load command from
`rebind`. The load commands of the Backports libraries stay, because `frameworks/Backports/src/attach.c` runs when such a library loads, and adds to the system class what the
proxy has and the system class lacks, and reparents a proxy that has no instance variables under the system class. A caller bound to the system class
therefore gets the same members, and a guest class whose superclass is `NSMutableDictionary` inherits from the system class, not from a proxy.

`system-classes.txt` lists the rebound symbols (`symbol`, the Backports library it left, the install name it moved to) and `proxy-classes.txt` those that
stay (`symbol`, library, reason).

The reason for the rule is that a guest class whose superclass is a system class must bind to that system class. The Objective-C categories of the guest
images are checked against the same rule: a category on a class that a Backports library exports is answered by that library's proxy.

## The output: two dylibs

| Part | Where | Holds |
|---|---|---|
| host `__TEXT`, `__DATA`, `__LINKEDIT` of `<name>.dylib` | wherever dyld puts the dylib (linked at address 0 and slid) | lifted code, runtime, the table of slots |
| `__XGUEST,__image` | a section in the file, read-only, aligned to 16 KiB; dyld maps it and nobody reads it there | the guest image: the guest's segments as bytes, to be mapped at the addresses the guest was linked at |

There are no guest segments in the link (`__X<n>TEXT` and `__X<n>DATA` do not exist), and no window under `XL_BASE`: the host part does not depend on
where the guest is. Exports are `_xl_library_class`, `_xl_library_diagnostics`, `_xl_library_init` and one `_xl_objc_category_<n>` for each Objective-C
category of the guest (the registry refers to them); the check fails on anything else.

The second, `<name>-classes.dylib`, is the registry: `__DATA,__objc_classlist` (the guest's classes, by guest address), `__objc_protolist` (its protocols),
`__objc_catlist` (the categories, which are the first dylib's `xl_objc_category_<n>` structures, bound by dyld) and `__objc_imageinfo`; no code, no exports,
and a dependency on the first dylib by its install name. The first dylib has none of these lists.

## The integer width of a method the SDK does not declare

The guest's methods reach the armv7 host through stubs (`xl_imp_<n>`) that the host runtime registers in its Objective-C tables, so that a message sent by host
code runs guest code. A stub has the host's calling convention, so it needs the host's type of each parameter. For a method that an SDK header declares, the
types are the header's (`NSInteger` is `int` on armv7). For a method that no header declares, the translator has only the guest's type encoding, and the
arm64 encoding does not tell `Int`, `NSInteger` and `long` (all `q`, and `Q` unsigned) from `Int64` and `long long` (also `q`): the armv7 callers pass the
first group in one register and the second in two (low word in `r3`, high word at `[sp]`, no alignment to an even register on iOS).

The rule of `xlgen` (`HostScalar`) for a method with no SDK declaration takes the host type from the class that carries it:

- a category on a system class (any class the guest imports, `NSObject` included), a class that has a system class other than `NSObject` among its ancestors,
  and a Swift class (its name begins with `_Tt`) can be called by host code with the host's headers or the host's Swift. A top-level `q` is the host's `long`,
  `Q` the `unsigned long`, and `^q` and `^Q` a pointer to one. The report line says so: `host IMP from guest type encoding Q24@0:8q16 (q/Q as 32-bit long: category
  on system class NSObject) as L12@0:4l8`.
- any other class (an Objective-C class of the guest that derives from `NSObject` alone) is reached by host code only through methods that an SDK header declares,
  so the guest's own 64-bit type stays: `q24@0:8q16` becomes `q16@0:4q8`.

The limit: a method in the first group that takes a real `Int64`, `UInt64` or `long long` and that no header declares would be read as one word. The encoding cannot
tell them apart; the Swift symbol of the `@objc` thunk can. The methods of the first group in the SDK image and its overlays are read from the mangled name of the
thunk (`nm`, `xcrun swift-demangle`; the name of the `@objc` thunk ends in `To`). Those of the reCAPTCHA SDK are:

| method | class that carries it | parameter or result | Swift type |
| --- | --- | --- | --- |
| `newTaggedNSStringWithASCIIBytes_:length_:` | category on `NSObject` (`createTaggedString(bytes:count:)`) | `count` | `Int` |
| `initWithBytes:length:` | `__NSSwiftData`, a subclass of `NSData` | `length` | `Int` |
| `insertObjects:count:atIndex:` | `_SwiftNSMutableArray` | `count`, `at` | `Int`, `Int` |
| `initWithObjects:forKeys:count:` | `__EmptyDictionarySingleton` and the generic Swift dictionary storage | `count` | `Int` |
| `getCString:maxLength:encoding:` | `__StringStorage`, `__SharedStringStorage` | `maxLength`, `encoding` | `Int`, `UInt` |
| `_fastUTF8StringContents:utf8Length:` | `__StringStorage`, `__SharedStringStorage` | `utf8Length` | `UnsafeMutablePointer<UInt>` |
| `retainCount` (class and instance), `_cfTypeID` | `_SwiftObject` | result | `NSUInteger`, `CFTypeID` |
| `initWithAction:` | `RecaptchaAction` | `action` | `RecaptchaActionType`, an `@objc` enum of raw type `Int` |
| `errorCode` | `RecaptchaError` | result | `RecaptchaErrorCode`, an `@objc` enum of raw type `Int` |
| `rcbxd:` | `RCbwz` | result | `Int` |

None of them takes an `Int64` or `UInt64`. A new image has to be checked the same way: translate it, take the lines of `report.txt` that say
`q/Q as 32-bit long`, find the guest address of each stub's `imp` in the manifest, and read the symbol of the thunk.

A guest block that the host calls (a completion handler, `enumerateObjectsUsingBlock:`) and a guest method that the host calls through the word trampoline
of a Swift class have the same ambiguity, and the same answer: a `q` is a host `NSInteger` of one word, a `Q` an `NSUInteger`. The word the host passes is
widened to the guest's register by its sign: `-5` is `-5`, the host's `NSNotFound` (`0x7fffffff`) is the arm64 `NSNotFound` (`INT64_MAX`), `INT_MIN` is
`INT64_MIN`; a `Q` is zero-extended and the host's `UINT_MAX` is `UINT64_MAX`. A `q` result of the guest comes back as its low word, with `INT64_MAX` and
`INT64_MIN` mapped to the host's `INT_MAX` and `INT_MIN`, and `UINT64_MAX` to `UINT_MAX`. A block whose signature has an `i`, `s`, `c` or `B` is unchanged.

### A block that the host passes to a guest method that no header declares

The host reaches a guest Swift class's `@objc` method through a host IMP. For a method that an SDK header declares, `xlgen` types every parameter, a block
included. For a method that no header declares, the guest's encoding is `v32@0:8@16@?24`, which does not say what the block takes. The host block does: a
block that clang or the Swift compiler makes carries its signature in its descriptor (`BLOCK_HAS_SIGNATURE`). So the runtime makes, for such a method, a guest
block that holds the host block (a guest `Block_copy` of it works, the host block is released when the guest block is), whose invoke function is one generic
function that `xlgen` emits in every translation (`xl_hblock_generic_invoke` and `xl_hblock_generic_descriptor`, which `xlgen` emits and `recompiler/src/runtime/swift_classes.m` defines). When the guest calls the block,
the runtime reads the host block's signature, converts each of up to four arguments by its kind (an object through `xl_object_in`, a pointer, an integer of one
word: a `q`/`Q` in a host block is a real 64-bit value and is refused) and widens the result. A method with a structure parameter, a block result, or more than
four words of arguments after `self` and `_cmd` stops with a message that names its selector and encoding when the host calls it. A `float` or a `double`
among the arguments or as the result is marshalled ([floating-point values](#floating-point-arguments-and-results)). A host block that the guest calls with a
`float` or a `double` is not supported: the block's signature is read with the kinds of one word and `f`/`d` stop the program with `the bridge cannot marshal`.

### Floating-point arguments and results

The arm64 guest passes a `float` or a `double` in `v0` to `v7`, counting them apart from the integer arguments in `x0` to `x7`. The armv7 iOS host passes both in
the integer registers `r0` to `r3` and then on the stack, a `float` in one 4-byte word and a `double` in two (low word first), and returns a `float` in `r0` and a
`double` in `r0` and `r1`. The armv7 iOS ABI does not align a 64-bit value to an even register: a `double` after a one-word argument starts in the very next register.
Three places turn one convention into the other:

- `xl_dynamic_send`, a guest message to a host method without a generated bridge. The send takes each argument from the next integer register or the next vector
  register by its type, so `f` and `d` read the low 32 or 64 bits of `v<n>`, the result `f` or `d` is written to `v0`, and a method that does not fit in the registers
  (more than eight integers, eight vectors or twelve host words) stops with `stack-passed arguments`.
- The wrapper of a guest block that the host calls (`xl_block_tf`). It splits the host's words by the kinds of the block's signature into `x1`.. and `v0`.. of the
  guest call, and returns `v0` for a `float` or `double` result. A block of up to eight arguments is wrapped.
- The IMPs for a guest method that the host calls (`xl_guest_method_imp`, and `xl_block_method_imp` for a method with a block): `f` and `d` arguments are split the same way.

`xl_invoke_typed` (in `objc_bridge.m`) builds the guest registers from host words and kinds, and `xl_invoke_registers` (in `runtime.c`) saves and restores `x0`..`x7`
and `v0`..`v7`, calls the guest function and reads `x0` and `v0`.

The check `recompiler/tests/library` runs the shape on the device: the fixture class `RCFFloat` adds methods with `class_addMethod` and a block (encodings such as
`f@:fd`, `d@:ifd`, `v@:f`, `d@:`, `f@:ffff`, `@@:@f`), the guest sends them and the host sends them as the armv7 compiler passes them.

Not covered: a structure by value (`CGPoint`, `CGRect`, `NSRange`) as an argument or result of a message without a bridge (the encoding is refused, `argument type`),
a `long double` (the encoding `D` is refused), a vector type, a guest `q`/`Q` in a block that the host calls (taken as one host word), and a `float` or `double`
parameter of a host block that the guest calls.

## The guest image (`recompiler/include/xl_guest_image.h`)

The loader, the runtime and `xlate` include one header, which is the format. All numbers are little-endian 32-bit words, every address, size and offset is a multiple of
the 16 KiB granule (`XL_GUEST_GRANULE`; `xlate` refuses a segment that is not).

| Part | Layout |
|---|---|
| header (at the start of the section) | `magic` `XLGI` (`0x49474c58`), `version` (2), `low`, `high` (the range the loader reserves), `segment_count`, `images_high` (the end of the last segment), `arena` (bytes), `word_slots` (a count), `aliases` (bytes) |
| `segment_count` records, right after the header | `address`, `size` (in the guest), `offset` (of its bytes from the start of the section), `length` (bytes in the file: the segment without its zero tail, up to the granule), `protection` (`1` read, `2` write; what the segment has when the library is ready) |
| bytes | each segment's `length` bytes at its `offset`; a segment that is all zeros has `length` 0 |

`[low, high)` is everything of a fixed size that the loaded library holds beside its own dylib, in this order: the guest images up to `images_high`; the arena of
`arena` bytes that the guest's Swift runtime builds its metadata in; the table of opaque 64-bit words (`word_slots` slots of 32 bytes: 16 of an inaccessible address that
stands for the word on the host's side, 8 of the word, 8 of the index); and the `aliases` bytes of 8-aligned copies of host constants. `high` is exactly where the last
one ends (`xl_guest_budget_fits`). In a library the guest images lie one after another at the granule. A program that is not a library keeps its images at megabytes, and
has no header.

The slots are not in the section. `xl_guest_slots` (`{address, value}` words, sorted by address) and `xl_guest_slot_count` are host data of the dylib, because the `value` of
a slot is the address of a symbol (a class, an `xl_objc_ro_*` structure, `__CFConstantStringClassReference`, a system symbol) that dyld relocates when it loads the dylib.
A guest word that holds such an address is zero in the bytes.

### Load order

1. The reservation reads the header of the file (not the section in memory): refuses a wrong `magic` or `version`, takes `[low, high)` with `vm_allocate` at the fixed address and
   `VM_PROT_NONE`, and takes the size of the host part anywhere with `VM_PROT_NONE`. If the guest range is held it fails with the region that holds it, its range, what it is
   and its size. It also refuses a library whose registry file (`<name>-classes.dylib` in the same folder) is not there. `xl_load` makes the reservation itself when it runs, so a
   host that only calls `xl_load` holds no address space of the library until it uses it.
2. `xl_load` gives the host reservation back and `dlopen`s the dylib: dyld takes the first hole that fits, which is the one just given back. It calls `xl_library_init`.
3. `xl_library_init` checks the header again (`magic`, `version`, that every segment and every slot is inside `[low, images_high)`, that the arena, the words and the aliases end at
   `high`), checks that `[low, high)` is one untouched `VM_PROT_NONE` range (it writes nothing if it is not), then for each segment: `mmap(address, length, READ|WRITE, MAP_FIXED|MAP_PRIVATE)`
   of the file at the segment's `offset`, and `vm_protect` read-write for the zero tail. It writes every slot, makes the arena, the words and the aliases read-write where they lie
   (the 16 bytes of address of each word stay inaccessible), applies the segment's `protection`, `dlopen`s the registry, runs the guest's initializers (once, behind a lock) and returns.

Pages of the guest that nothing touches stay clean file pages and are not in the resident set.

## Loader API (`recompiler/include/xl_loader.h`)

| Function | Does |
|---|---|
| `xl_load(path)` | takes the guest range and room for the host part if the host did not reserve them, gives the host room back, `dlopen`s, calls `xl_library_init`; the library owns the guest range from then on. A load that fails before the library's initialization gives back what it took itself |
| `xl_reserve(path)` | optional: reads the guest image's header from the file and takes the guest range and room for the host part, `VM_PROT_NONE`, and keeps them until `xl_load` or `xl_release`. After a failed `dlopen` a host that reserved still holds both |
| `xl_release()` | gives back the guest range and the host room that `xl_reserve` holds; `xl_reserve` or `xl_load` can take the ranges again later, if they are still free. Nothing happens when nothing is reserved or the library is loaded |
| `xl_load_error()` | text of the last failure |
| `void *xl_find_class(const char *name)` | the Objective-C class (a `Class`, as a pointer) that the loaded library answers to for `name`, or `NULL`: before `xl_load` succeeded, for a `NULL` name, or for a name the library has no class of. Calls the library's export `xl_library_class` (found with `dlsym` on the handle of `xl_load`) |

Statuses: `XL_LOAD_OK`, `XL_LOAD_BAD_IMAGE` (not an armv7 dylib, no guest image, a `magic` or `version` that is not read, no registry next to the library), `XL_LOAD_RANGE_BUSY`
(the guest range is held, naming the holder; or no hole of the host's size), `XL_LOAD_DLOPEN_FAILED` (the library; the message has dyld's text), `XL_LOAD_MAP_FAILED` (`mmap` or
`vm_protect` of the guest's segments, the arena, the words or the aliases failed), `XL_LOAD_RESERVATION_LOST` (the reservation was not an untouched inaccessible range when the
library attached), `XL_LOAD_REGISTRY_FAILED` (when the library attached, its registry was not next to the image dyld had loaded, or dyld refused it), and `XL_LOAD_ATTACH_REFUSED`
(the library itself refused the guest image when it attached).

A status says by itself whether another call can help:

| Status | Another `xl_load` | Why |
|---|---|---|
| `XL_LOAD_RANGE_BUSY`, `XL_LOAD_DLOPEN_FAILED` | can succeed | they come before the library's initialization has run: the loader gave back what it took itself, and the next call starts again |
| `XL_LOAD_BAD_IMAGE` | answers the same while the files are the same | the loader found it in the files, before the library's initialization ran. Nothing is remembered: with the files put right the next call loads. (A second library while another is reserved is refused with this status too, until `xl_release`) |
| `XL_LOAD_MAP_FAILED`, `XL_LOAD_RESERVATION_LOST`, `XL_LOAD_REGISTRY_FAILED`, `XL_LOAD_ATTACH_REFUSED` | answers the same until the process ends | they come after the library's initialization has run, which happens once in a process: the loader remembers the status, gives the guest range back and loads nothing again |

The library reports `XL_LIBRARY_OK`, `XL_LIBRARY_BAD_FORMAT`, `XL_LIBRARY_NOT_RESERVED`, `XL_LIBRARY_MAP_FAILED`, `XL_LIBRARY_NO_REGISTRY` or `XL_LIBRARY_REGISTRY_FAILED` from `xl_library_init` (`xl_guest_image.h`); the loader turns
them into the statuses above. Called before `xl_load` by a host that never reserved, `xl_library_init` answers `XL_LIBRARY_NOT_RESERVED` and maps nothing, and any entry of the
library aborts with "the guest image of the translated library is not attached".

## The class of a name (`xl_find_class`, `xl_library_class`, `objc_setHook_getClass`)

`NSClassFromString(@"RCFClient")` finds a class the library registered under that Objective-C name. It does not find a Swift class by the name Swift gives it, `"Module.Class"` or the
mangled name: iOS 6 has no `objc_setHook_getClass`, the call that lets the Swift runtime answer those names. The library provides the call itself, as a bridge
(`_objc_setHook_getClass` in `recompiler/src/runtime/bridge-provides.txt`; the translation report says `manual bridge xl_manual_objc_setHook_getClass`), so a guest `libswiftCore`
installs its `getObjCClassByMangledName` there. The runtime keeps the hook and asks it as Apple's libobjc does, after its own table and only for a name the table does not have:

| Who asks | Order |
|---|---|
| the guest's `objc_getClass`, `objc_lookUpClass` and `NSClassFromString` | the registered name (with the `XLG.` prefix rule of the namespaced images), then the installed hook; the answer is the class's shadow |
| the host's `xl_find_class(name)`, through the library's `void *xl_library_class(const char *name)` | the same lookup (`objc_lookUpClass` semantics: the class is not initialized, no class handler) |
| the host's own `NSClassFromString` | the host's libobjc alone: it has no hook, so it does not find a Swift class by `"Module.Class"`; this is the reason for `xl_find_class` |

The first hook a guest installs gets, in `*outOldValue`, a guest function that answers `NO`, so a hook can chain to the one before it. A hook that asks the lookup again from
inside itself is not called a second time on that thread. What the hook answers with is a guest `Class`; the runtime turns it into the host class (`xl_class_in`).

```c
void *xl_find_class(const char *name);       /* loader (xl_loader.c): Class or NULL */
void *xl_library_class(const char *name);    /* export of the library, found with dlsym; the loader calls it */
```

A host that built its own loader reads the class with `dlsym(handle, "xl_library_class")`, with the handle of its `dlopen` of the library, after `xl_load` returned
`XL_LOAD_OK`; the export answers `NULL` before the library is ready.

## The address-space map (`XL_LOADER_MAP`)

With `XL_LOADER_MAP` set in the environment to anything but `0`, the loader prints the process's virtual memory to `stderr` (or the crash log, where the runtime's
other lines go) in the phases `before-reserve`, `reserve`, `before-dlopen`, `release` and `load` (a failed call prints `reserve-failed` or `load-failed`), and, once
`xl_library_diagnostics` has installed the handlers, `crash` (a fatal signal) and `fault` (a guest fault). After `reserve` one line
`xl-map reserve config host_reserve=0|1 host_size=… host_low=… guest_low=… guest_high=…` gives the placement.

| Line | Fields |
|---|---|
| `xl-map PHASE begin`, `xl-map PHASE end` | the walk of one phase |
| `xl-map PHASE region START END SIZE PROT/MAX SHARE TAG NAME` | one mapping from `vm_region_recurse_64` (submaps are entered): `PROT` and `MAX` as `rwx` with `-` for a missing bit, `SHARE` the share mode, `TAG` the `user_tag` in decimal, `NAME` the path of the image whose segment overlaps it, else `malloc`, `malloc small`, `malloc large`, `malloc tiny` or `stack`, else `-` |
| `xl-map PHASE hole START END SIZE` | a free range of 1 MB or more between two mappings, counted up to `XL_VM_MAP_USER_END` (`0x40000000`) |
| `xl-map PHASE summary mapped=… free=… largest_start=… largest_size=… free_below_0x30000000=…` | totals over the walk |

The code is one header, `recompiler/include/xl_vm_map.h`, that the loader and the runtime both include.

## Runtime switches and the files on the phone

A translated process writes nothing under `/private/var/revenant` by default. Every switch is read by one function, `xl_diag_on` of `recompiler/src/runtime/xl_diag.h`: a
switch named `xl-<thing>` is on when the environment has `XL_<THING>` (capitals, `-` as `_`) or the phone has the file `/private/var/revenant/xl-<thing>`. The answer is
read once per process, so a file or a variable that appears later does not change a running process. Every file the runtime writes under `/private/var/revenant` is
opened by `xl_diag_open`.

| Switch | Effect |
|---|---|
| `xl-log` (`XL_LOG`) | turns on the files that every process writes: `xlate-crash.log` (the crash handler and `xl_fault`), `xl-exit.log` (each exit and each terminating signal, with the guest frames), `xlate-exception.log` (an uncaught exception), `xlate-variant-miss.log`, `xlate-nobridge.log`, `xl-dlsym.log` (a `dlsym` refused by the rule of [`dlsym`](../../guides/recompiler/build-and-translate.md)). A file bigger than 1 MiB is emptied when the next process opens it. With the switch off the crash handler prints to stderr |
| `xl-crash` | the crash handler prints the host registers and frames and, from the translated thread's state, the guest pc, `x0` to `x7` and the chain of guest frames. Without it nothing is printed and no region is read |
| `xl-stats` | the counters described under [the budget](#the-address-space-budget-of-a-loaded-library), a line per window of 5 s, and the per-message timing lines |
| `xl-trace` | a line in `xlate-msgtrace.log` for every message the guest sends to a host object. It probes the receiver with two `write` calls to `/dev/null` for each message, so it shifts timing. The flag is read at the first message of the process. `xl-trace-rc` adds the receiver's retain count (off by default) |
| `xl-trace-errno` | `xl-errno.log`, the `errno` of the file calls that the bridge makes |
| `xl-sysctl-trace` | `xl-sysctl.log`, a line for each of the first 50 `sysctl`/`sysctlbyname` calls and for every thousandth after them |
| `xl-shadow-log` | `xlate-shadow.log`, the classes that have protocols, properties or ivars, which a shadow does not carry |
| `xl-init-trace` | `init-trace.log`, the initialization of the bridge tables |
| `xl-collect` | `xlate-missing.log`: missing bridges are recorded in it, and the run goes on |
| `xl-poolcheck` | the journal of object lifetimes ([below](#xl_poolcheck-the-journal-of-object-lifetimes)) |

A crash that appears only in a run with `xl-trace` is not a finding about the guest until it also appears without it (with `xl-crash`, which does not change the timing).

### `xl-stats`

Each message that the guest sends to a host object is timed from the entry of `xl_h_objc_msgSend` to the decision (the routing). A message sent dynamically is timed again across
the host call. The process prints, for each thread that starts or ends, `xlate: threads: created|ended (guest stack N KiB, U KiB of it used): L live, C created, E ended, S KiB of
guest stack live, D KiB the deepest use of one`, and after the 1,000th, the 5,000th and every 10,000th dynamic message `xlate: messages: N in all, D of them dynamic; routing R us in all
(A us each), host call H us in the dynamic ones (B us each)`, followed by the four dynamic messages (class and selector) that took the most time. A thread of the library, started with the
flag, wakes at a fixed interval, samples the host `pc` of each running thread, and every window prints `xlate: profile: S samples …` with the buckets that have most samples and the
pairs of receiver class and selector that were sent most often in the window. `recompiler/tools/profile_symbols.lua` resolves the sampled addresses to the symbols of the guest image.

Reading a window: many samples and few messages is guest code (or code of the system that no message reaches); many messages and the samples in `objc_msgSend`,
`CFDictionaryGetValue` or in `_xl_*` symbols is the bridge.

The counters are per thread, written with no lock on the path of a message and read by the thread that prints. The totals are exact; the table of classes and selectors of a window
misses at most the one message each sending thread was counting when the window closed.

The `xlate: no bridge for -[Class selector]` lines on stderr, with the receiver and the guest frames, belong to the same switch. They say that a guest message to a host object found no
generated bridge; the message is then sent through the host method's own type encoding (`xl_dynamic_send`), whose arguments and result may be objects, classes, selectors, pointers,
`float`, `double` and integers of up to 64 bits, in at most eight integer arguments and eight vector arguments. A message whose method has a structure, a union or a vector among them,
or more arguments, stops with `xlate: message without a bridge (argument type)` (or `return type`, `stack-passed arguments`).

The lines are written in full for the first three messages of each class and selector; after that one line says `N messages so far` for every 10,000th.

### `XL_POOLCHECK`: the journal of object lifetimes

`XL_POOLCHECK` in the environment, or the file `/private/var/revenant/xl-poolcheck`, turns on a journal of the events that decide whether an object is released twice or too early:
`proxy-new`, `proxy-live`, `proxy-retain`, `proxy-release` and `proxy-autorelease` (with the retain count and the caller's address), `proxy-dealloc` and `proxy-free`, the `retain`,
`release` and `autorelease` the guest sends through the bridge, `pool-push`, `pool-pop`, the entries of the pool that a `pool-pop` drains (`pool-entry`; a token whose page has not the pool's
magic is `pool-pop-bad-token`), `alloc-object`, `create-instance` and `object-dispose`. The events go into a ring of 262,144 entries (`XL_JOURNAL_SIZE`). The ring is written to stderr and
to `/private/var/revenant/xl-journal.log` when the process gets `SIGABRT`, `SIGSEGV` or `SIGBUS`: a header line, the last 3,000 events, and every event of the objects that the last
`pool-pop` of the crashing thread drained, one line each: `xlate-journal: #SEQUENCE t=THREAD OP POINTER extra=… caller=… isa=… CLASS`, ended by `xlate-journal: end`. `xl_journal_dump(why)`
writes the same dump on request.

With the switch off the cost is a flag test. The code is `recompiler/src/runtime/journal.m`; `recompiler/tests/proxytable` runs it on the Mac.

### `XL_LOADER_HOST_RESERVE=0`

A diagnostic switch for comparing placements: with `XL_LOADER_HOST_RESERVE=0` in the environment `xl_reserve` takes only the guest range (at its fixed address) and leaves the room for
the host part to `dlopen` at `xl_load`, which then takes the first hole that fits. The risk of the switch is a `dlopen` that finds no hole of the host part's size when `xl_load` runs late in the
process's life (`XL_LOAD_DLOPEN_FAILED`); `before-dlopen` and its `largest_size` against `host_size` of the config line show whether one is there.

## The guest stack of a thread

A thread that enters the guest maps its own guest stack, as long as the stack the thread itself has (`pthread_get_stacksize_np`, rounded up to a page) plus one page below it that is
`PROT_NONE`. The main thread is not a case of its own: the system reports its stack as it is. The rule is `xl_stack_length` in `recompiler/src/runtime/xl_tsd_guard.h`, and the guest never needs
more guest stack than the thread has stack; a larger size is address space nothing can use.

A mapping that fails is not replaced by a smaller one: the process stops (`abort`) with `xlate: cannot set up a thread for translated code: the mapping of the guest stack with its guard page, as
long as the thread's own stack, of N bytes failed, errno E`, the count of threads and the address map. The same holds for a thread whose own stack the system reports as nothing, or as so long that
the length with the guard is no size at all: the process stops with `xlate: cannot set up a thread for translated code: the thread says its own stack is N bytes long, and no guest stack can be as long as that`.
The page below the stack is always inaccessible, so a guest frame that goes below the stack faults. A `SIGSEGV` or `SIGBUS` whose address is in that page prints
`xlate: the guest stack of this thread overflowed: …` before the crash dump, so a stack overflow is told from a bad pointer.

`xl_stack_map` maps the stack and its guard, and `xl_stack_used` reads how deep a stack has been written. The stack, the thread-specific page and the state of a thread are released together when the
thread ends (`xl_state_destroy`, a `pthread_key_t` destructor), so a thread that came and went leaves nothing behind. The runtime counts the threads it set up (`created`, `ended`, the guest stack of the
live ones); `created - ended` is the number of live threads, to be compared with the thread count of the process.

## `sysctl` and `sysctlbyname`

`sysctl` and `sysctlbyname` are manual bridges (`recompiler/src/runtime/sysctl_bridge.m`): the guest's structures are not the host's, so a value is translated by the layout of its name and not
by a size. The kind of a name comes from a table by number and, for every other name, from the format string that the kernel itself reports (`sysctl` with `{0, 4, mib…}`, the format of an
object), cached for 64 names:

| name | host value | guest value | what the bridge does |
| --- | --- | --- | --- |
| `kern.boottime` | `timeval`, 8 bytes | `timeval`, 16 bytes | `tv_sec` widened to 64 bits, `tv_usec` to 32 plus padding |
| `vm.loadavg` (`S,loadavg`) | `loadavg`, 16 bytes | 24 bytes | the three `fixpt_t` and the scale, widened |
| `kern.proc.all`, `.pid`, `.pgrp`, `.session`, `.tty`, `.uid`, `.ruid`, `.lcid` | `kinfo_proc` | 648 bytes | every field converted (`extern_proc` 296 bytes, `eproc` 352; pointers zero-extended); the whole list is fetched on the host and `ENOMEM` with length 0 is decided there |
| `S,timeval` of another name | 8 bytes | 16 bytes | as `kern.boottime` |
| a format `L` or `LU` (`long`, `unsigned long`) | 4 bytes | 8 bytes | widened, signed or unsigned |
| `S,clockinfo`, `S,xsw_usage`, the `CTL_SYSCTL` tree, `kern.procargs`, `kern.procargs2`, `CTL_NET` `PF_ROUTE` with `NET_RT_DUMP` or `NET_RT_FLAGS` | the same in both | the same | passed through |
| an `int`, a quad, a string or a node (`hw.ncpu`, `hw.memsize`, `hw.machine`, `kern.ostype`, `kern.osversion`, `kern.hostname`, `kern.argmax`, …) | the same in both | the same | passed through |
| a name that does not exist | | | the host's own error (`ENOENT`), returned as it is |
| any other structure that exists | | | stderr `xlate: sysctl NAME exists on this system but the bridge has no arm64 layout for its value …` and `ENOTSUP` |

A buffer that is too small for a translated value gives `ENOMEM` and a length of 0, as the 64-bit kernel does; a size probe (no buffer) gives the guest size. A write (`newp`) to a
translated name gives `ENOTSUP`. A guest loop that waits until two reads of `kern.boottime` agree depends on the 16-byte answer, so the bridge fills the whole buffer.

## What the phone's dyld and kernel do

The design relies on these behaviours of iOS 6.1.3, armv7, which the device part of the check exercises:

- `dlopen` of a dylib linked at address 0 slides it into the first hole that fits (`vm_allocate` anywhere): the range that `xl_reserve` took and `xl_load` gave back, in the same call.
- `MAP_FIXED|MAP_PRIVATE` of the pages of a file over a `VM_PROT_NONE` `vm_allocate` reservation replaces the reservation exactly; a write copies the page and does not change the file; `vm_protect`
  to read-only makes a write fault.
- A dylib that is larger than a few tens of megabytes loads; dyld reports `F_ADDFILESIGS` failures for its signature, which do not stop the load.
- Mapped code that is never run costs no resident memory.
- A library whose install name is `@executable_path/<leaf>` is found by dyld with no environment. A name `@rpath/<leaf>` is found only through `DYLD_FALLBACK_LIBRARY_PATH`.

## The check

`xmake l -P . <absolute path of>/recompiler/tests/library/check.lua <out> [objc|swift] [--host-only]` builds a fixture library (`RCFClient`, `RCFToken`, and a category
`RCFClient (RCFExtra)`; Objective-C or Swift) and a host app (`xl-library-host`). The path of the script has to be absolute. The fixture is linked with
`-no_objc_category_merging`: ld64 merges a category into its class when both are in one dylib, which leaves the category list empty.

The fixture is two guest images: `RCFixture.dylib` links a second one, `RCSecond.dylib` (a protocol with a method and a property, and a class that adopts it), and the category's value is
42 only when the class of the second image is made, conforms to its protocol and answers. Both the manifest run and the lift run get `--library`, and each writes where it put every image
(`<name>.manifest-images.txt`, `<name>.images.txt`); `translate.lua` stops when the two differ, naming the image and both ranges.

The host part of the check first runs the loader on the Mac (`loader.c`): `xl_loader.c` itself, compiled for the Mac with `vm_allocate`, `vm_deallocate`, `vm_protect`,
`vm_region_recurse_64`, `dlopen` and `dlsym` replaced by a model of a process's address space (an allocation anywhere takes the lowest hole that fits), and library files that the test writes.
Fourteen scenarios, each in a process of its own, prove the loader:

| Scenario | Proves |
|---|---|
| a reservation kept until the load | `xl_reserve` holds the guest range and the host room; `xl_load` loads into them after the app grew; `xl_release` and a second reserve and load of the loaded library change nothing |
| release and reserve again | `xl_release` leaves the address space exactly as it was before `xl_reserve`, twice; `xl_load` after it takes the range itself |
| load without a reservation | a host that never reserved holds nothing while the app grows; the range under the main stack is still free, and `xl_load` takes it and loads |
| load without a reservation, guest range held | `XL_LOAD_RANGE_BUSY`, the message names the holder, nothing is held and nothing mapped, and the next load succeeds once the range is free |
| load without a reservation, no room for the host part | refused, and the guest range it took is given back |
| load without a reservation, `dlopen` fails | `XL_LOAD_DLOPEN_FAILED` and nothing held; a library without `xl_library_init` is refused and nothing held; the next load succeeds |
| a kept reservation, `dlopen` fails | a host that reserved keeps the guest range and the host room |
| the library fails to attach | the status is final, the guest range is given back |
| the reservation is not whole when the library attaches | `XL_LOAD_RESERVATION_LOST`, not `XL_LOAD_RANGE_BUSY`; the guest range is given back, and the next `xl_load` and `xl_reserve` answer the same |
| the registry fails to load after the attach | `XL_LOAD_REGISTRY_FAILED`, not `XL_LOAD_DLOPEN_FAILED`; final |
| the library refuses its image when it attaches | `XL_LOAD_ATTACH_REFUSED`, not `XL_LOAD_BAD_IMAGE`; final |
| the registry is gone when the library attaches | `XL_LOAD_REGISTRY_FAILED`, not `XL_LOAD_BAD_IMAGE`; final |
| refusals take nothing | an unknown format version, a missing registry, a header whose images, arena, words and aliases do not end at `high`, a second library while one is reserved; `XL_LOAD_BAD_IMAGE` follows the files |
| guest range only | `XL_LOADER_HOST_RESERVE=0` |

On the phone the check copies the library and its registry into one folder, runs four launches that must be refused, then grows the host to `XL_LIBRARY_RESIDENT_MB` (85 by default)
`XL_LIBRARY_LAUNCHES` times (1 by default) and expects these names `ok`, then `done` and `exit=0` in every launch:

| Control | Host argument | Proves |
|---|---|---|
| a range another mapping holds | `@LOW-HIGH` over the guest range, `--expect=busy` | `xl_reserve` refuses, the message names the holder, the occupant's pages are untouched (`occupant.intact`), the class is not registered |
| a guest image format this loader does not read | a copy of the library whose `version` word is 3, `--expect=image` | `xl_reserve` refuses with the version found, nothing is registered |
| a library whose registry is not next to it | the library alone in a folder, `--expect=registry` | `xl_reserve` refuses and names the missing file, no crash |
| an init without a reservation, over a mapping with data | `+LOW-HIGH` (a read-write mapping with a sentinel), `--expect=direct` | `dlopen` of the library and the call of `xl_library_init` without `xl_reserve` is refused, and the occupant's data is intact |

The device part's names:

| Name | Proves |
|---|---|
| `reserve`, `load` | the guest range was taken at the guest's own addresses, the library loaded wherever dyld put it |
| `class`, `create` | the public class is found by name and made |
| `methods`, `describe` | calls with `NSInteger` arguments and results, state kept between calls; a string built in the library |
| `bundle`, `bundle.path` | the library sees the host's `NSBundle.mainBundle` (same object, same path) |
| `token` | an object result of a public method |
| `category` | a method that a category of the guest adds to a guest class is found (the category is in the registry; Objective-C variant only) |
| `completion`, `completion.thread` | a host block called from the library, on a thread that is not the main one |
| `find.unloaded` | negative control: `xl_find_class` answers `NULL` after `xl_reserve` and before `xl_load` |
| `find.exact` | `xl_find_class("RCFClient")` is the class `NSClassFromString` finds |
| `find.unknown` | negative control: a name that no class and no hook answers, and a `NULL` name, give `NULL` |
| `find.thread` | `xl_find_class` from a thread that did not load the library finds the class that needs the hook |
| `find.before`, `hook.absent` (Objective-C variant) | negative control: before the guest installs a hook, `"RCFixture.Hooked"` is not found by any of the lookups |
| `hook.old`, `hook.guest`, `hook.exact`, `hook.unknown` (Objective-C variant) | the guest installs a hook that answers `"RCFixture.Hooked"`; `*outOldValue` is a function that answers `NO`; a registered name does not call the hook; unknown names call it and stay `Nil` |
| `find.hook` (Objective-C variant) | `xl_find_class("RCFixture.Hooked")` is the class, and the host's own `NSClassFromString` of it is still `Nil` |
| `find.swift`, `find.host`, `block.generic` (Swift variant) | the guest's `libswiftCore` installed its hook; `xl_find_class("RCFixture.Client")` finds the class that `NSClassFromString(@"RCFClient")` finds; the host's `NSClassFromString(@"RCFixture.Client")` is `Nil`; a host block passed to a private `@objc` method of a Swift class is called synchronously with a signed argument |

The `swift` variant builds the host with Swift code of its own (`hostswift.swift`, armv7, iOS 6.0) and its own `libswiftCore`, and expects the names `host.bridge.before`, `host.names`,
`names.disjoint` and `host.bridge.after` as well: the host's Swift makes a struct boxed as `AnyObject`, an `[Any]` and a `String`, and `host.m` keeps the class of each and the class of every
name in the host's `libswiftCore`. After the library loads the host's names answer with the host's classes, the registry registers classes that none of them shares a name with, and the boxes
are the same classes with the same contents.

`XL_LIBRARY_HOST_RUNTIME` names the folder with the host's runtime and overlays; unset, the package's armv7 Swift runtime is used.
`XL_LIBRARY_HOST_BRIDGING` makes the host's Swift import Foundation, so that the `[Any]` and the `String` cross as `NSArray` and `NSString`. iOS 6.1.3 has no `@rpath` in dyld: a library named
`@rpath/libswiftCore.dylib` is found through `DYLD_FALLBACK_LIBRARY_PATH` by its leaf name, which is how the check starts the host.

A watchdog `alarm` ends a hung host after 180 seconds. Everything a launch on the phone printed is in `device.txt` of the output folder as soon as the launch ends.

Under `XL_STATS=1` with `--linger=6`, the host stays for six seconds after its calls, so that one window of the statistics closes while it lives. Its output must have `xlate: guest stacks: L live, M KiB mapped; …`
with a live stack of at least a thread's size, and `xlate: budget: metadata arena A of S KiB touched, opaque words N of M, aliases U of S KiB` whose arena, word count and alias size are the
header's. The host takes `--mark=ADDRESS` and writes one byte in the middle of the arena after its calls, so the meter has something to count.

## The address-space budget of a loaded library

What a process gives the library is stated in one table and nowhere else: the file (the dylib's own size, and `[low, high)` of the guest image's header) and the number of threads that enter the guest.

| Part | Size | Where the number comes from | When it is taken, and what a failure is |
|---|---|---|---|
| the host part (the dylib: lifted code, bridges, data, the bytes of the guest image, link data) | the dylib's segments | the linker | `dlopen` in `xl_load`: `XL_LOAD_RANGE_BUSY` (no hole of that size) or `XL_LOAD_DLOPEN_FAILED` |
| the guest images | `images_high - low` | `xlate`: the images' own segments, one after another at the 16 KiB granule | with `[low, high)`, at the start of `xl_load`: `XL_LOAD_RANGE_BUSY` with the holder |
| the metadata arena | `arena` | the build variable `XL_METADATA_ARENA` | the same reservation |
| the opaque 64-bit words | `word_slots` × 32 bytes | the build variable `XL_WORD_SLOTS` | the same reservation |
| the aliases | `aliases` | the build variable `XL_ALIAS_ARENA` | the same reservation |
| a guest stack for each thread in the guest | the thread's own stack and a page | `pthread_get_stacksize_np` ([the rule](#the-guest-stack-of-a-thread)) | when the thread first enters the guest: the thread stops with a message that names the size |
| the thread-specific pages of each such thread | 2 pages | the offset in `recompiler/include/xl_tsd_offset.h` | the same moment |

Before `xl_load` and after `xl_load` failed with a status that is not final, the library holds nothing (a host that calls `xl_reserve` holds `[low, high)` and the host part's size from that call
on, by its own choice). A loaded library is not unloaded: its classes are registered with the Objective-C runtime and its threads run, so what it holds it holds until the process ends.

Three of the numbers are not derived from the library, because nothing in the library bounds them, and each is a limit whose end is a message, not a corruption:

- **The arena** holds the metadata the guest's Swift runtime builds (generic types, witness tables), which have to lie where the runtime tells a class of the
  guest from a class of the host by the address. Its size is `arena` of the header.
- **The words** are the 64-bit values that the guest hands to the host where the host has a pointer, each a slot for as long as the process lives. Its end is
  `… needs a slot of the table of opaque 64-bit words, which holds N distinct words and is full`.
- **The aliases** are the 8-aligned copies of the host's constant strings and protocols that the guest was handed. Its end is `xlate: the arena of 8-aligned copies of host constants is full`.

Under `xl-stats` every window prints what is in use:
`xlate: guest stacks: L live, M KiB mapped; the deepest live one has used U KiB of S KiB, the deepest ever D KiB` and
`xlate: budget: metadata arena A of S KiB touched, opaque words N of M, aliases U of S KiB`. `A` is the end of the highest page of the arena that is in memory (`mincore`); when the kernel
does not answer, the line says `metadata arena of S KiB not read (mincore: errno E)` and gives no number.

The crash report of `xl-crash` has the same two lines, right after its `xlate: signal` line, so a process that dies before its first window is over says what its address space held when it
died. In the handler the lines are made without `printf` (`recompiler/src/runtime/xl_budget_lines.h`, the same builders the window uses), nothing is allocated, and the list of the threads
is read under `pthread_mutex_trylock`; when another thread holds the lock the line says `not read (the lock of the list of threads is held)`.

A third line follows the two in both places, `xlate: pair stores: …` ([pair exclusives](#pair-exclusives-ldxp-and-stxp)).

The sizes of the two tables are set by the translation (`XL_WORD_SLOTS`, `XL_ALIAS_ARENA`). Their values come from the highest use that a window or crash
line printed, multiplied by a large margin.

## Choosing `XL_BASE`

The guest range `[XL_BASE, XL_BASE + guest size)` is the only part of the library at a fixed address, and where it is decides when it can still be taken.

**Under the main stack**, for a library that is loaded when it is first used (a host that calls only `xl_load`):

```
XL_BASE + guest size  <=  0x2fc00000
```

`0x2fc00000` is `XL_GUEST_CEILING` (`xl_guest_image.h`). The base is as high as the
guest's size, and what it may grow by, allow. `xlate` refuses a library whose guest range ends above the ceiling. This is the range the process reaches last, so it is free at whatever moment the
library is needed, for as long as the process has the address space for the library at all: the guest range and a hole of the host part's size. When it has not, `xl_load` answers
`XL_LOAD_RANGE_BUSY` with the holder or with the size it found no hole for, holds nothing, and can be called again. The reCAPTCHA SDK is translated with `XL_BASE=0x2e000000`
(`recompiler/tools/recaptcha_build.lua`).

**Between the images and the heap**, only for a host that reserves in a constructor and accepts the cost:

```
frontier + 64 MiB  <=  XL_BASE  and  XL_BASE + guest size  <=  0x1c500000 - 16 MiB
```

where `frontier` is the highest end of an image of the host app. Such a range is free only at launch, so `xl_reserve` has to run in a constructor, and from then on the guest range and the room for the host part
are held whether the library is loaded or not. `xl_release` gives them back, but a later `xl_reserve` or `xl_load` finds the range taken.

The default `0x10000000` is in the middle of the images of a large host app and is for a small host, such as the one of the check. Whatever the base, a host whose images, heap or stack hold the range gets
`XL_LOAD_RANGE_BUSY` with the name of the holder, never a crash. The check (`recompiler/tests/library/host.m`) runs both ways: with `xl_reserve` before it grows its heap, and with `xl_load` alone after it.

## A host that has its own Swift runtime

A host app with a Swift runtime and Swift code of its own has classes of the same names as the guest runtime (`__SwiftValue`, the array and
string storage classes). Without a namespace the Objective-C runtime reports "Class X is implemented in both …" for every such pair and keeps one of the two classes.

`XL_NAMESPACE` (default `XLG.`) registers the guest runtime and the overlays under the prefix, so the host keeps its names and a clash is the exception:

- the translator writes `XLG.<name>` into the class of every guest image but the first, and three tables into the generated code: `xl_namespace_prefix`, `xl_namespaced_classes` (the namespaced
  Swift classes by guest address), `xl_namespace_modules` (the modules whose classes the runtime may make later);
- `xl_build_shadow` registers the shadow of a moved Swift class under the prefix when the class is in the first table or its mangled name is in a namespaced module; a class that still clashes is
  registered under `<name>@<guest address>`;
- `objc_getClass`, `objc_lookUpClass` and `class_getName` are manual bridges: a name is looked up under the prefix first, a name of a namespaced module only there, and the name the guest gets back has
  no prefix. With no prefix they pass the call through.

Not covered: protocols are not namespaced (`xl_protocol` looks them up by the guest's name); `NSClassFromString` is a manual bridge with the lookup of `objc_lookUpClass` (prefix first); `NSStringFromClass` has no bridge. The secondary
guest images of an SDK are namespaced like the runtime, so a host reaches by name only the classes of the first image.

## Two threads that send at once

The tables the route reads are written while the program runs: a class of the guest gets its shadow at its first use, a method its function, a host method its variant. They are `CFDictionary` objects, which two threads may
read together and no thread may read or change while another changes them.

The tables are behind read-write locks (`recompiler/src/runtime/xl_shared_table.h`): a table is a `struct xl_shared_table`, which no `CFDictionary` call accepts, so a caller cannot reach one without the lock.
`xl_shared_get` reads under the read side and `xl_shared_set` writes under the write side. A thread that did not find a key and wants to put it does not keep what it saw under the read side:
`xl_shared_claim` takes the write side, looks again, and returns the value that is in the table, its own or the one another thread put first (`xl_shared_claim_pair` does the same for two tables that lead to each
other, a host class and its twin; both must be behind one lock, and the process stops with `xlate: the two tables of a pair are behind different locks` when they are not). Several lookups that must agree are
one read section: `xl_class_from_guest` asks for the shadow, the twin and the class waiting to be built in one, because a class is moved from "waiting" to "built" in one write section. A message takes three read
sections (the class, the shadow method, the variant).

The lock that fails stops the process with `xlate: the lock of the runtime's tables could not be taken to read|taken to write|given back (error N)`: going on would break the invariant silently.

The table of dynamic messages keeps a mutex: a dynamic message is a host call, so the lock is taken once per call and held for one probe of the table.

## Pair exclusives (`LDXP` and `STXP`)

clang compiles a 16-byte atomic for arm64 to a loop of a load-pair and a store-pair: `ldxp`, change, `stxp`, again when the status is not 0. Its 128-bit atomic load is `ldxp`, `stxp` of the same two words,
again; its atomic store is an `ldxp` into the zero register and an `stxp`.

**Where the guest has them.** In the reCAPTCHA Enterprise SDK's guest images, pair exclusives occur in `libswift_Concurrency` (the status of a task and of a default actor) and in `libswiftCore` (the reference
counts of a side table, the metadata allocator's pool and two caches). The SDK itself, `libc++`, `libc++abi` and the other overlays have single-word exclusives only.

**How they are lifted** (rellume patch 0014, `recompiler/src/runtime/pair.c`).

- `LDXP` loads both words atomically and records them and the address in the monitor of the thread (`EXCL_ADDR`, `EXCL_VAL`, `EXCL_VAL2` at the end of the state). The address is recorded with its lowest
  bit set, so a single-word `STXR` never matches the monitor of a load-pair, nor an `STXP` the monitor of an `LDXR`. The load takes no lock.
- `STXP` calls `rellume_aarch64_stxp(address, armed, the two recorded words, the two new words)`. An address that is not a multiple of 16 stops the process there, armed or not. Not armed (no load-pair
  before it, another address, the monitor cleared by `CLREX` or by an exclusive store) answers 1 and reads nothing. Armed, it takes the lock of the address, compares both words in memory with the
  recorded ones, stores both when they are the same and answers 0, answers 1 when they are not. The monitor is cleared either way.
- The pair forms of 32-bit registers are 64 bits wide and lift as the 64-bit `LDXR` and `STXR` do.

**The lock.** 64 locks in the library's own data (`XL_PAIR_LOCKS`), chosen by the address (`(address >> 4 ^ address >> 10) & 63`), each a word taken with `__sync_lock_test_and_set` and released with `__sync_lock_release`. A thread that finds its lock
taken spins, and after `XL_PAIR_SPINS` tries gives up the processor with `thread_switch`. It is not a `pthread_mutex`.

**Two pairs that share a word.** The lock is chosen by the 16 bytes a pair lies in. That is right only when two different pairs never share a word, and arm64 makes it so: a 64-bit load-pair or store-pair
at an address that is not a multiple of 16 is an alignment fault, with the monitor armed or not. The lifted code does not fault by itself, so the pair store refuses such an address before it looks at the
monitor, with `xlate: a store-pair at 0x... is not aligned to 16 bytes: arm64 answers it with an alignment fault, so the process stops here` and `abort`. The load-pair is not checked: it changes nothing, and the
store-pair of its loop stops the process. A pair at a multiple of 16 lies in one page and in the 16 bytes of one lock.

The 32-bit pair needs no rule of the runtime. It is one 64-bit exclusive of the host, which stores whole or faults. The translation is therefore an arm64 without `FEAT_LSE2`: an exclusive that is not aligned
to its size stops the process where newer processors would run some of them.

**The rule of the lock.** The held section is two loads, a comparison, two stores and four counters, with no call. The check reads the calls of the armv7 object: the pair store calls `thread_switch`, while it
waits and holds nothing, and its refusal, which does not return; `write` and `abort` are called by the refusal only. A fault taken with the lock held makes the crash handler report and the process end: the handler
does not take the locks, and no path goes back to guest code. The runtime installs no guest signal handler. A change that lets a fault return to guest code has to release the lock on that path first.

**The line.** In every window of `xl-stats` and in the crash report:

`xlate: pair stores: S stored and F failed in this window, S stored and F failed since the start (a failed one found the pair changed after its load); W waited for a lock and gave up the processor Y times; H of 64 locks held now`

(the crash report has no window part). `F` counts store-pairs whose pair another thread had changed since the load-pair. `W` counts stores that found their lock taken, `Y` the times such a store gave up the processor. `H` other than 0 in a
crash report says the crash is inside a pair store.

## Dead-strip and lazy loading

Not built: a strip of the lifted code by reachability, and lazy lifting of a function at its first call.

- The lifted code of the Swift variant is almost all of the lifted `libswiftCore`: `xlate` lifts every function in `LC_FUNCTION_STARTS`.

## C++ exceptions from guest code

Objective-C and C++ exceptions work in a library as they do in an executable: `@throw` in a guest frame, an `NSException` the host raises, `@catch` of a guest subclass, of `NSException` and of `id`,
`@finally`, and a C++ `throw` in guest code with `catch` by value, by reference, by a base class, by `...`, destructors on the way, `std::rethrow_exception` and a `std::exception_ptr` kept past the handler.
A guest image that carries libc++ and libc++abi throws and catches through the host's libc++abi ([how it works](../../explanation/recompiler/how-it-works.md#decisions-in-the-translator)); the checks are
[libcxxexceptions](corpus.md#libcxxexceptions) and [libexceptions](corpus.md#libexceptions).

What does not work:

- A host `catch` of a type that a guest image defines (`catch (const std::exception &)` in the host, for a `std::runtime_error` that guest libc++ built) does not match, because the guest's `type_info` has no
  host layout that the host's `catch` compares equal to its own; the host's `catch (...)` takes it. A guest `catch` of a class that the host throws is not tried by a test: a guest `catch (int)` takes a host `int`, and a
  guest `catch (...)` takes everything the host throws.
- `__cxa_init_primary_exception`, `__cxa_allocate_dependent_exception` and `__cxa_free_dependent_exception`, which libc++'s `std::make_exception_ptr` uses, are absent from iOS 6.1.3's libc++abi; a call is a loud fault.
- A landing pad whose catch names a `type_info` that no guest image defines is dropped, and xlate says how many; a function with an exception specification keeps plain calls.

## Not done

- Three bridged answers are fixed on purpose: `CGImageGetUTType` (iOS 9) answers NULL for every image, because iOS 6 keeps no record of an image's source (the limit is in
  `docs/explanation/backports-gaps.md`); `CGImageSourceRemoveCacheAtIndex` (iOS 7) frees nothing and logs one line; and `NSGetUncaughtExceptionHandler`
  answers NULL to the guest whatever the host has installed.
- The guest `libswiftCore` is not shared between two libraries.
- A library has not been run as a whole with the reCAPTCHA SDK's own host; the fixture stands for it.
- The host's UI and its own use of the library are not run: the fixture host is a console tool.
- The `XL_NAMESPACE=none` control, the Swift host with a Foundation overlay, and a category written in Swift are not run on the device.
