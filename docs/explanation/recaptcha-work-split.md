# The reCAPTCHA SDK: remaining work

The engineering blocks that remain on the translated reCAPTCHA SDK, each with a goal, a criterion that can be measured,
where the code is, how to test it, and what to build on. The starting point is [the SDK page](recaptcha-sdk-on-ios6.md),
which also lists the open questions. The app runs the SDK in a helper process ([the design](recaptcha-helper-process.md)),
so no block below concerns loading the SDK into the app's own process.

## What is shared

- The input is the arm64 slice of the SDK, local use only. The imports that block a lift, by the block that answers them:

  | Names | Count | Answered by |
  | --- | --- | --- |
  | `$s10Foundation…`, `…So…` (Foundation, imported ObjC types) | 59 + 22 | block A |
  | `$s9CryptoKit…` | 18 | block B |
  | `$s8Dispatch…` | 9 | block A |
  | `$s7Network…` | 8 | block B |
  | Darwin overlay names | 2 | block A |
  | `$ss…` and `_swift_*` | 65 + 76 | the guest `libswiftCore` (done) |
  | host functions with no generated bridge (libc, ObjC, CF, Security, dispatch, CommonCrypto) | 114 | block E |

- The guest runtime is the arm64 build of `revenant@swift-runtime` (`-p iphoneos -a arm64`, `apple_minimum` 7.0), the
  recipe `packages/s/swift-runtime/xmake.lua`. Its guest images are translated together with the program
  ([`recompiler/tools/translate.lua`](https://github.com/revenant-ios/recompiler/blob/main/tools/translate.lua), the images as arguments or as `XL_REPLACES`). The program's own Swift classes with a
  host ancestor need `XL_SWIFT_HOST_ANCESTORS=1`. See "Classes the Swift runtime lays out" in
  [how the recompiler works](https://github.com/revenant-ios/recompiler/blob/main/docs/explanation/how-it-works.md#classes-the-swift-runtime-lays-out).
- The check of the object model is [`recompiler/tests/swiftobjc`](https://github.com/revenant-ios/recompiler/tree/main/tests/swiftobjc) (device, see [the corpus](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/corpus.md)).
  A block's own check is a fixture beside it, in the same shape: a Swift program compiled for `arm64-apple-ios12.0`,
  translated with the guest images, run on the device, and a list of `ok <name>` lines that the check expects.
- The repository's rules hold: forward-only git, one commit per component, the host tests before a push, scratch and
  build output under the private cache, the device used through the skill `device-session`.

## Building the guest runtime

The arm64 runtime is a package build, not a project of its own. A scratch project outside the repository requires it, and
configuring that project for `iphoneos` and `arm64` installs the runtime into the private cache:

```lua
set_project("guest")
add_repositories("revenant <worktree>")
add_addons("revenant", {sourcedir = "<worktree>/toolchain"})
set_config("apple_minimum", "7.0")
set_config("apple_compat_only", true)
includes("@addon/revenant/apple-ios")
add_requires("revenant@libcxx", {alias = "libcxx"})
add_requires("revenant@swift-runtime", {alias = "swift-runtime", configs = {library_evolution = true}})
target("guest")
    set_kind("phony")
    add_packages("swift-runtime", "libcxx")
```

```sh
xmake f -P <scratch>/guest -p iphoneos -a arm64 -y -c
```

With LLVM, Swift and ld64 already installed the configure step takes minutes on a warm cache. The images land in the
install folder of `swift-runtime` (`xmake where swift-runtime` in the scratch project prints it), under `lib/swift/iphoneos/`: `libswiftCore.dylib`,
`libswiftDarwin.dylib`, `libswift_Concurrency.dylib`, `libswiftObservation.dylib`, `libswiftSynchronization.dylib`,
`libswift_StringProcessing.dylib`, `libswift_RegexParser.dylib`, `libswiftRegexBuilder.dylib`,
`libswiftSwiftOnoneSupport.dylib`, each with its `.swiftmodule`. `libc++.1.dylib` and `libc++abi.1.dylib` are in the
`libcxx` package's `lib`. The key changes when the recipe or one of its patches changes, so look it up, do not copy it.

A worker needs its own private cache; the recipe takes its install prefix from the package.

## A. arm64 overlays: Foundation, Dispatch, Darwin

Goal: the guest has the Swift overlays the SDK imports from Foundation, Dispatch and Darwin, so the 59 + 22 + 9 + 2 names
resolve to guest images.

Criterion: `xlate` run on the SDK's 319 objects with the guest images no longer lists those names in `out/unresolved.txt`;
a fixture that builds a `URLRequest`, sets headers and a body, round-trips `Data` and `JSONSerialization`, and uses a
`DispatchQueue` and `DispatchSemaphore`, prints all its lines on the device.

Where: the overlay block of `packages/s/swift-runtime/xmake.lua` is under `if not package:is_arch("arm64")`; the armv7 build
makes `ObjectiveC`, `Dispatch`, `CoreFoundation` and `Foundation` there (`build_overlay`), with the sources at the commit of `revenant-ios/swift` that
`packages/s/swift-runtime/xmake.lua` pins (`fe26ad06`, Swift 6.4.0). The work is the arm64 variant of those, then their translation as guest
images (each is one more `--replaces` or image argument). The simd overlay is the known trap: at SDK 26.2
`_DarwinFoundation1` makes the overlay's own `sqrt` of Darwin ambiguous, which is why simd is skipped for arm64.

Test: the host check is `xlate` plus the name diff above; the device check is the fixture.

Build on: the armv7 overlay recipe; `swift-corelibs-foundation` and `swift-foundation` (Apache-2.0) for behaviour only if
an overlay symbol is implemented there and not in the overlay sources.

## B. arm64 CryptoKit and Network

Goal: the 18 CryptoKit and 8 Network names resolve to guest images.

Criterion: the names leave `out/unresolved.txt`; a fixture hashes with `SHA256`, runs `HMAC` and `AES.GCM` seal and open
against fixed vectors, and starts and cancels an `NWPathMonitor`, printing all lines on the device.

Where: `packages/c/cryptokit` is the CryptoKit module as swift-crypto's `Crypto` re-exported with the SDK's nested names
(armv7 and arm64 share its sources). `frameworks/Backports/src/Network/` has `NWPathMonitor.swift` and `NWConnection.swift`
(the overlay runs over SCNetworkReachability, see [Swift overlays](backports-loading.md#swift-overlays)). The reachability
calls Network makes are host functions, so they need bridges (block E) and no guest copy.

Current state: the guest images are two packages with the arm64-only config `evolution`, not `packages/c/cryptokit`
(which re-exports `Crypto` under the module name `Crypto`, so none of the SDK's `$s9CryptoKit…` names are in it).
`swift-crypto` with `evolution` compiles the sources as the module `CryptoKit` with library evolution, against the runtime
built with `library_evolution`. `network` with `evolution` compiles the path monitor of the Network overlay
(`NWPathMonitor`, `NWPath`, `NWInterface`, `NWEndpoint`, the two IP address types) and links it on SystemConfiguration;
connections and listeners are not built, and the backports package is not part of it. The SDK imports 25
`$s9CryptoKit…` and 11 `$s7Network…` names in all; the built dylibs export them (`nm -gU` against `nm -u` of the SDK
image). The fixtures on the device are still to do.

The path monitor calls `SCNetworkReachabilityCreateWithAddress`, `GetFlags`, `SetCallback` and `SetDispatchQueue`. A
translation whose includes file lacks `SystemConfiguration` has no declaration for them, so `xlate` reports them as
`UNSUPPORTED: no declaration in the SDK headers`, and the first `NWPathMonitor` aborts with
`xlate: unsupported: SCNetworkReachabilityCreateWithAddress`. [`recompiler/include/recaptcha-includes.h`](https://github.com/revenant-ios/recompiler/blob/main/include/recaptcha-includes.h) imports
`SystemConfiguration/SystemConfiguration.h` for that reason; a fixture that starts a path monitor needs the same line.

### Measuring the unresolved names without a lift

`xlate` reports every import no guest image resolves before it lifts anything, so the list costs a fraction of a second,
not a translation:

1. Link the arm64 slice of the SDK's static archive into one dylib: `lipo -thin arm64` of the framework binary, then
   `clang -arch arm64 -dynamiclib -all_load -Wl,-undefined,dynamic_lookup -install_name @rpath/libRecaptchaGuest.dylib
   -framework Foundation` over the archive (319 members, 712 undefined names).
2. Run `xlate --base 0x10000000 --output lifted.bc --layout layout.txt --passthrough <empty file> --state-header xl_state.h
   --bridge libxl-guest.dylib` with the SDK dylib and the guest images. Do not pass `--objc-manifest`: that route is the
   analysis pass, which writes `manifest.json` and `guest-resolved.txt` and never reports. The run exits 1 and prints
   `call stub for unresolved import _X` for each name left; the image named in the line says whose import it is.
3. A bind that names a library by path takes that library: every image needs `--replaces <path the SDK binds>=<image>`
   (`/usr/lib/swift/libswiftX.dylib` for each overlay, `/usr/lib/libc++.1.dylib`, and
   `/System/Library/Frameworks/CryptoKit.framework/CryptoKit` for the CryptoKit image). Otherwise `xlate` refuses the image
   (`a bind names …, which no guest image is`).

Count only the lines of the SDK image: the images' own unresolved stubs (libswiftCore, libc++, Dispatch, …) are host imports
of the images, the same kind as the SDK's own remaining ones.

Result with the Xcode 27.2 SDK and an empty passthrough: with only libswiftCore and libc++, 300 names of the SDK are
unresolved; with the whole set (CoreFoundation, Darwin, Dispatch, ObjectiveC, `_Concurrency`, Foundation, CoreGraphics,
Network, CryptoKit added) 113. All 187 Swift names (Foundation 59, CryptoKit 18, Dispatch 9, Network 8, other overlay and
standard library 93) resolve. The 113 left are host C and Objective-C runtime symbols (libSystem, libobjc, CoreFoundation,
Security, `CC_SHA256`, `Block_*`, `dispatch_once`, `os_unfair_lock_*`), which block E covers. Three weak `Locale.Language`
names bind to `Foundation.framework` and stay unbound; the SDK takes its fallback for them.

To tell which of the 113 have a bridge, run `xlgen` ([`recompiler/src/xlate/xlgen.cpp`](https://github.com/revenant-ios/recompiler/blob/main/src/xlate/xlgen.cpp)) with the names as `--symbols`, the
`manifest.json` of an analysis pass of the same images as `--objc-manifest`, and an includes file that imports Foundation,
UIKit, WebKit, DeviceCheck, Security, CoreMotion, CoreTelephony, AdSupport, SystemConfiguration and
`CommonCrypto/CommonDigest.h`. Without Foundation, six `NS*` functions read "no declaration in the SDK headers". Six symbols
read UNSUPPORTED with an empty `--guest-provided`: `class_copyMethodList`, `class_getMethodImplementation`,
`method_getImplementation`, `imp_implementationWithBlock`, `getaddrinfo` and `sscanf`. They are not gaps: the runtime
bridges them by hand (`objc_bridge.m`, `bridge.m`), and `tests/hostbridges` runs them on the device. Of the 298 selectors
left UNSUPPORTED with that includes file, almost all are the SDK's own protobuf getters and obfuscated selectors of its own
classes.

## C. Objective-C exceptions across guest frames

Goal: an Objective-C or Swift error raised in guest code and caught in guest code works, and one raised by the host and
caught in the guest works.

Criterion: the 14 `objc_begin_catch` sites of the SDK are reachable without the trap; a corpus fixture (device) throws an
`NSException` in a guest frame under a guest `@try`, and one in a host method called from a guest `@try`, and both are
caught, with the unwind through at least two guest frames and one translated C++ frame.

Where: [`recompiler/src/xlate/`](https://github.com/revenant-ios/recompiler/tree/main/src/xlate/) lifts `__Unwind_Resume`, `objc_begin_catch` and `__gxx_personality_v0`
([`recompiler/tests/cxxinit`](https://github.com/revenant-ios/recompiler/tree/main/tests/cxxinit) is the regression test for the C++ static-initialiser case).

Current state: each lifted call that has a landing pad is an `invoke` whose pad names the host personality, so the host's own
unwinder runs through translated frames. The SDK's 14 catch sites and 15 resume sites are among 349 call sites in 60
functions that unwind to 54 landing pads.

Test: the corpus fixture above; the SDK's catch sites by the coverage count of `xlate --coverage`.

Build on: libunwind's sources for the LSDA and compact unwind formats (read for the format; not copied where the licence
forbids), and `xl_walk_guest` in [`recompiler/src/runtime/runtime.c`](https://github.com/revenant-ios/recompiler/blob/main/src/runtime/runtime.c).

## D. Library mode

The tree builds the SDK as a library (`XL_LIBRARY=1`: the library, a registry of the guest's Objective-C classes and
`xl_loader`, see [the library mode reference](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/library-mode.md)). The app does not load it: the
helper process does ([the design](recaptcha-helper-process.md)). The open items for this mode are the ones the helper
design lists.

## E. Host bridges

Goal: the host functions the SDK and the guest runtime import have generated bridges.

Criterion: `xlgen` reports no `UNSUPPORTED: no declaration in the SDK headers` for the names in `out/unresolved.txt` that are
host functions; the names the SDK headers lack (`NSClassFromString` at the include level of the corpus, `_NSGetArgc`,
`_Unwind_*`) get an include or a hand-written bridge in [`recompiler/src/runtime/`](https://github.com/revenant-ios/recompiler/tree/main/src/runtime/).

Where: [`recompiler/src/xlate/xlgen.cpp`](https://github.com/revenant-ios/recompiler/blob/main/src/xlate/xlgen.cpp) and the include header [`recompiler/include/swiftdemo-includes.h`](https://github.com/revenant-ios/recompiler/blob/main/include/swiftdemo-includes.h).

Current state: the bridges exist, and the `hostbridges` corpus program passes on the device (see
[the corpus reference](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/corpus.md)). The one function the iOS 6 host lacks that the SDK imports,
`SecKeyCreateWithData`, is a Backports implementation (see [Security](../reference/backports/Security/README.md), "Keys made
from data").

## Known open problems

The Mirror and `AnyCollection` failures in the guest `libswiftCore`, and the other open items, are listed in
[the SDK page](recaptcha-sdk-on-ios6.md#object-model) and [its open list](recaptcha-sdk-on-ios6.md#open).
