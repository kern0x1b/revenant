# Loading the backports

How a symbol that iOS 6 lacks resolves to a backports library, and how one `.deb` serves iOS 6 and later.

## The mechanism

- **Binding.** A two-level import names one library by ordinal, and the lookup stays inside that image and what it re-exports
  (`ImageLoaderMachOCompressed::resolveTwolevel` in dyld-210.2.3). A missing weak import binds to 0. A missing non-weak import
  stops the process: at bind for a non-lazy pointer, at the first call for a lazy one. Only a flat-namespace import searches
  every loaded image (`resolveFlat`). A loaded image that does not export a name does not satisfy an import that names another
  library.
- **Classes.** A backported class is a proxy `RevenantX`. Its symbol `_OBJC_CLASS_$_X` is an alias of the proxy's
  (`frameworks/Backports/src/revenant_alias.h`, `REVENANT_ALIAS_LINKAGE`). The proxy forwards to `objc_getClass("X")` when the
  system has X, and `attach.c` reparents it to the system class at load. Where the system has no X, the proxy's `+load` registers
  one runtime subclass of the proxy named `X`, so the public name exists on iOS 6; the binary still binds through the proxy
  symbol. `+load` runs after the proxy's superclass is realized, so the registration is not made from the image's constructor.
  One class carries the name X, and `RevenantX` is never registered twice.
- **Protocols of a class.** The proxy adopts the protocols that the SDK's `@interface X` lists, with
  `REVENANT_ALIAS_ADOPTS(X, NSCopying, ...)` after its `REVENANT_ALIAS_STATE`. Its `+load` adds them to the runtime subclass,
  because `class_conformsToProtocol` does not look at superclasses. Swift's generic requirements ask `conformsToProtocol:`, so a
  class without its protocols fails them. `frameworks/Backports/tests/alias_protocols_test.lua` runs the macro on the host, and
  `alias_adoption_test.lua` checks that every `REVENANT_ALIAS_ADOPTS` in `src/` reached the proxy's class in the built library.
- **Wrappers of a system method.** A binary that binds through the proxy does not message the system class. The methods the
  proxy declares that the system also implements keep the proxy's method entries, and `attach.c` (`revenant_adopt_methods`)
  points each at the system's implementation as it is when the constructor runs. A wrapper that a Backports constructor installs
  later with `method_setImplementation` on the system's method is therefore not reached by the proxy's callers. A wrapper is
  installed with `REVENANT_ALIAS_WRAP(X, selector, wrapper)` (`revenant_alias.h`), which sets the system method and the proxy's
  own entry and returns the system implementation.
- **Which class a recompiled library binds.** The Backports export `_OBJC_CLASS_$_X` for a class the iOS 6 cache has as well as
  for one it lacks, and they come first in the link. The translator therefore moves the binds of the classes the cache has to the
  system library after the link ([library mode](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/library-mode.md) gives the rules). At load `attach.c` adds
  to the system class the methods, protocols and properties the proxy has and the system class lacks, and reparents the proxy under
  the system class when the proxy has no instance variables.
- **Categories on a class that has a proxy.** A translated library attaches its categories with libobjc to the class its symbol
  names. The Backports carry the dictionary selectors that the Swift overlay needs as a category of their own
  (`NSDictionary+SwiftOverlay.m`), which `attach.c` adds to the system class. The table of the private selectors the overlay
  uses is [the Swift Foundation selectors](../reference/backports/Foundation/SwiftOverlaySelectors.md).
- **A source that implements a class** takes it out of the skeleton, so the library no longer exports `_OBJC_CLASS_$_X` for it.
  A library translated against an earlier build binds that symbol strongly and fails at load; it has to be translated again.
  `alias_adoption_test.lua` checks that the built library exports no such symbol.
- **Consumers.** Native apps link the Backports libraries of their build (`backport_libraries` and `provided_libraries` in
  `toolchain:modules/revenant/apple/platform.lua`) and require the package `org.revenant.backports`, which `xmake deb -P .` writes
  (`toolchain:modules/revenant/apple/backports_package.lua`). Recompiled apps are relinked against `BACKPORTS_DIR` with
  `-Wl,-dead_strip_dylibs` ([`recompiler/tools/translate.lua`](https://github.com/revenant-ios/recompiler/blob/main/tools/translate.lua)). The Backports come before the stock frameworks, so iOS 7+ classes
  bind from them, and dead stripping keeps only the libraries an image uses. The relink is gated on `BACKPORTS_DIR`. A framework the
  target lacks, such as WebKit for `WKWebView`, is linked weakly, so the image loads and faults only when that API is called.
- **Notifications.** The UserNotifications classes are in `UserNotificationsBackports`, not `UIKitBackports`, so an app that uses
  them links that library too; its package is the same `org.revenant.backports`.

## Swift overlays

A Swift overlay defines the public Swift API of a backported framework: classes, structs, enums and protocol conformances. The
overlays are Swift sources under `frameworks/Backports/src/`, for example `src/Network/NWPathMonitor.swift`.

An overlay implements its API in Swift over the backport's own C and Objective-C layers, on every release, including a release
that ships the same module. It does not defer a Swift symbol to the system's, and it does not forward a symbol to a renamed copy
of its own. `NWPathMonitor` reads reachability from `SCNetworkReachability` on every release.

A Swift value type's layout and witness tables belong to the module that defines it. The backport's `NWPath` and the system's
`NWPath` are different types even when the name and the signature match, so a call that forwards one to the other mixes two
representations. Each dynamic library has its own namespace under two-level namespaces, and an app binds each symbol to the
library it was linked with, so the two modules do not collide.

- The `BACKPORT_IMPL` forwarders apply to C functions and data constants, not to Swift symbols.
- A comparison of an overlay with the system's Swift exports on iOS 12 or later measures coverage, not forwarding targets. The
  mangled names of two compilers differ in their details (`$S` and `$s` prefixes, witness-table names), so a raw set difference
  overstates the gap.
- A gap in an overlay is closed in the overlay, not by pointing an app at the system's symbol.
- No check reads the overlays for forwarding; a new overlay symbol is checked against this section in review.

## What is built and what is not

- Built: the proxies and wrappers above, the translator's binds of classes the cache has, the `attach.c` runtime attachments, and
  the rebind tool for a prebuilt image ([rebind guide](https://github.com/revenant-ios/toolchain/blob/main/docs/guides/toolchain/rebind.md)), which rewrites the ordinals of an image and adds
  the load command of the Backports library that exports the symbol.
- Deferral to the system's definition at run time: built for generated C functions and globals. A typed forwarder tail-calls the
  system's symbol, looked up in the system image's handle (`dlsym`), and a global takes the system's value at load. It is tested on a
  host with a fake system image, not on a device. A C function or global that `src/` implements links from `src/` and shadows the
  system's; a Swift stub has no forwarder.
- Not built: a Swift forwarder, and a real-path install of an absent framework (Metal).
- Not measured on a device: the load order and the failure of a missing non-weak symbol at launch or at first call, the native load
  set and its resident size, C shadowing on iOS 7 and later, and whether a Metal load command is left in a translated binary built
  with a weak Metal framework.
