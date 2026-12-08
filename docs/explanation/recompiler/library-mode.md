# Library mode

An app that links a translated library cannot start a second process for it: the reCAPTCHA token is bound to the app
(main bundle, bundle id, keychain, `Info.plist`). Library mode therefore builds the translated program as an armv7
dylib that an app loads into its own process, next to its own code and heap.

`XL_LIBRARY=1 ./xmakew l -P . recompiler/tools/translate.lua <input>.dylib includes.h out/ [guest images]` makes
`out/<name>.dylib` instead of an executable. [The reference](../../reference/recompiler/library-mode.md) has the
variables, the loader API, the file formats and the checks; [the guide](../../guides/recompiler/build-and-translate.md#translate-a-library)
has the commands.

## The constraint: a guest address is a host address

The guest keeps its arm64 memory image at its own addresses, and the lifted code reaches it by absolute address, so a
guest segment has to sit where it was linked. An executable gets that from `-segaddr` and `-no_pie`. A dylib does not:
dyld slides a dylib to wherever it has room, and a dylib that asks for a fixed address gets it only while nothing else
holds that range.

So only what has to be fixed is fixed, and the library is two parts:

| Part | Address |
|---|---|
| the lifted code, the runtime, the bridges (the host part) | linked at address 0 and placed by dyld in any hole that is large enough |
| the guest image: its segments at the guest's own addresses | a range at `XL_BASE` (default `0x10000000`) |

The guest image is not linked. It is a section of the dylib, `__XGUEST,__image`, that holds the bytes of the guest's segments
in a documented format ([the reference](../../reference/recompiler/library-mode.md#the-guest-image-recompilerincludexl_guest_imageh)).
The loader maps it at the guest's addresses with `mmap(MAP_FIXED|MAP_PRIVATE)` over a reservation it took before. A word of the
guest that holds the address of something on the host (a class, a system symbol) is not in the bytes: it is an entry of a
table of slots that dyld relocates with the rest of the dylib's data, and the loader writes it after the mapping.

## Where the guest range goes

An address space fills from the bottom: every mapping takes the lowest hole that fits, and the heap starts at a random place
above the images. The range right under the main thread's stack is therefore the last one that a process takes, and it stays
free for as long as the process has room for a library at all. That is why `XL_BASE` for a library loaded on first use is
below the main stack's floor (`XL_GUEST_CEILING`, `0x2fc00000`). The host part needs only a hole of its size, wherever it is.

A range between the images and the heap is free only at launch, because the heap start is random. A host that wants it must
reserve it from a constructor, and then holds the guest range and the room for the host part for the life of the process, also
when the library is never loaded. That is a cost the host pays on purpose, not a default.

## Loading

The loader (`recompiler/src/loader/xl_loader.c`, `recompiler/include/xl_loader.h`, and the format header
`recompiler/include/xl_guest_image.h`) is a `dlopen` loader, linked into the host app:

1. `xl_load(path)`, called when the app first needs the library, reads the guest image's header from the file, takes the guest
   range with `vm_allocate` at the fixed address (protected `VM_PROT_NONE`), and takes room for the host part anywhere. If the
   guest range is held, it fails and names the holder.
2. It gives the room for the host part back and calls `dlopen`: dyld takes the first hole that fits, which is the one just given
   back. It then calls the library's `xl_library_init`, which checks the header again, checks that the guest range is still an
   untouched reservation, maps the segments, writes the slots, and loads the registry.
3. Failures are statuses with a message (`xl_load_error`). The host app decides what to do; nothing in the loader aborts it. A
   library that was not reserved refuses to map anything, so it cannot write over memory that is not its own. A load that
   fails before the library's initialization gives back what it took, so the process is as it was and the load can be tried again.

`xl_reserve(path)` does step 1 ahead of the load and keeps the two ranges until `xl_load` or `xl_release`. It is for a library
whose guest range is free only early in the process's life; the price is the address space held while the library is not
loaded. A library translated with its guest range under the main stack does not need it.

Behaviour the design relies on, which the device check exercises: `dlopen` of a dylib linked at address 0 slides it into the
first hole that fits, and `MAP_FIXED` of file pages over a `VM_PROT_NONE` reservation replaces the reservation exactly.

### The registry

libobjc registers the classes of an image while `dlopen` loads it, reading the class structures from the image's
`__objc_classlist`. The guest's class structures are in the guest image, which the library maps only after dyld has placed the
host part and relocated the slots that point into it. A list in the host dylib would therefore be read before the classes
exist.

So the lists are in a second, tiny dylib, `<name>-classes.dylib`, next to the library: the sections `__objc_classlist`,
`__objc_protolist`, `__objc_catlist` and `__objc_imageinfo`, and no code. `xl_library_init` `dlopen`s it as its last step before
the guest's initializers run. The second dylib is found by a rule (the library's name without `.dylib`, plus `-classes.dylib`), and
`xl_reserve` refuses a library that has none next to it.

`xlgen` writes the lists under the names `__xlcls`, `__xlproto` and `__xlcat`, and `translate.lua` gives them the real names once
the registry is linked. Under the real names ld64's Objective-C pass reads every entry of a class list as a class structure, and
the numbers that stand for guest addresses make it fail.

The host dylib exports only `xl_library_init`, `xl_library_diagnostics`, `xl_library_class` and the structures of the guest's
categories (`xl_objc_category_<n>`, which the registry refers to). The guest's symbols stay inside, so a library never takes a name
from the host's images or the other way round.

## The runtime inside someone else's process

The runtime was written for a process of its own. Under `XL_LIBRARY` its process-wide parts are gone or opt-in:

- No `main`, no constructor, no `atexit` hook. The crash handlers, the alternate signal stack and the exit note are installed by
  `xl_library_diagnostics()` only if the app asks.
- `xl_setup` keeps the core (layout fixes, shadow tables, bridge tables). The application setup (uncaught exception handler, load
  rules, layout wrapping, storyboard classes) belongs to an executable and stays out.
- The dyld image callbacks are not forwarded to the real dyld, so the host's own images are not announced to the guest.
- The guest initializers and the bridge tables are set up lazily, by the first host-to-guest transition: every `xl_invoke` and
  `xl_invoke_n` begins with `xl_ensure_ready`, a mutex with an atomic ready flag that a thread already initializing may re-enter.

## The guest in a foreign process

- **Threads.** A thread that enters the guest gets its own state with a guest stack, and a thread-specific data block for
  `TPIDRRO_EL0` as in an executable. The guest creates no thread of its own except through the host's `pthread_create` and
  Dispatch. A thread whose state cannot be set up stops the process with the call that failed and the address map. The stack rule
  is in the [reference](../../reference/recompiler/library-mode.md#the-guest-stack-of-a-thread).
- **Classes.** The library's classes are registered with the host's Objective-C runtime when the library loads, under their own
  names. An app reaches them with `NSClassFromString`, only after `xl_load` has succeeded. A Swift class with an Objective-C
  ancestor is a host object with a twin (`XL_SWIFT_HOST_ANCESTORS`). A block parameter of a public method needs the library's own
  header in the translator's includes file, because a block's type encoding has no signature.
- **`NSBundle.mainBundle`.** The guest calls the host's `NSBundle`, so it sees the app's bundle, bundle id and `Info.plist`.
- **Names.** The guest `libswiftCore` and the overlays are registered beside whatever Swift runtime the host app has loaded, and
  the two have classes of the same names (`__SwiftValue`, `_TtCs12_SwiftObject`, `__SwiftNativeNSArrayBase`, the array and string
  storage classes). With one name for two classes the Objective-C runtime keeps one, and the host's Swift can be handed the guest's
  class. So the classes of every guest image but the first are registered under a prefix (`XLG.` by default, `XL_NAMESPACE`; `none`
  keeps the names). The translator writes the prefixed name into the class, the runtime registers the shadows under the same prefix,
  and `objc_getClass`, `objc_lookUpClass` and `class_getName` are bridged so that the guest sees its own names and the host sees only
  its own. The classes of the library's first image keep their names. A name that is taken anyway registers the shadow as
  `<name>@<guest address>` instead of stopping the load. Protocols are not namespaced.

## What it does not do

- It does not make the library smaller. The lifted `libswiftCore` is almost all of the 119 MB of the Swift variant. Code that is
  mapped and never run costs no resident memory, so a dead-strip would shrink the file and the address window, not the resident set.
- It does not share a guest `libswiftCore` between two libraries. One library holds one guest runtime.
- The lifted code cannot be lazily lifted; every function of `LC_FUNCTION_STARTS` is lifted into the library.
