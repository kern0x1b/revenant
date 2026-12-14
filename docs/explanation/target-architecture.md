# Target architecture

This document is the architecture revenant is rebuilt to. It replaces the model in [architecture](architecture.md),
which describes the tree as it is before the rebuild. Each section states the rule, what in the tree breaks it today,
and what replaces it. The rebuild is one pull request; the steps at the end are its order of work.

## The problem in one paragraph

Our own code is built as xmake packages. Thirty recipes under `packages/` have no url: each writes a nested xmake
project at install time, runs `xmake f`, `xmake build` and `xmake install` in it, and copies the result out
(`toolchain/modules/apple/wrapper.lua`, `package_recipes.lua`). A package with no url has no source hash, so its
buildhash does not change when our sources change. To make it change, every such recipe carries a digest of the
files it builds (`packages/*/port/digest.lua`, 30 files, written by `toolchain/tools/recipe_digests.lua` and
`toolchain/modules/digest.lua`) as a read-only `sources` or `recipe` config, and the toolchain's name carries a
`flags=<hash>`. Upstream packages depend on these (libcxx and swift-runtime on apple-compat), so nearly every commit
gives the whole dependency tree a new buildhash: a new install and a new build folder of llvm, libcxx and the Swift
runtime per revision, hours per check, tens of gigabytes in the shared store, and parallel builds that fight over the
same packages. Everything else that is not standard grew around this: an xmake fork with 26 patches built by `xmakew`
(addon pinning, package locks, build generations, hash tweaks, store records), a store of our own under
`~/.revenant/store`, generations, memos, analysis caches, tree clones, retention and cleaning tools, a lock check of
our own, and a pre-push runner.

## Rules of the target

1. **Stock tools as their authors ship them.** xmake is the released xmake (3.1.3 today, `set_xmakever`), installed
   the way the user installs xmake. There is no `xmakew`, no fork, no patch of xmake. Where xmake lacks something we
   need, the change goes upstream to xmake; the tree never carries it.
2. **Our code is targets.** Every piece of our code (the toolchain's sources, apple-compat, Backports with its
   Objective-C libraries and its Swift modules, SwiftUI, Combine's tests, the WebKit port's own code, React Native's
   own code, the emulator, the recompiler, the firmware tools, render-png, air2es, swift-embedded) is an ordinary
   target of the one project, and a target that uses another names it with `add_deps`. xmake tracks the files of a
   target itself; there is no digest, stamp or memo of ours anywhere.
3. **Packages are upstream code only.** A recipe under `packages/` has an url pinned by version and commit or
   checksum, and its upstream's own build system run as shipped. **A package never depends on our code**: no recipe
   reads a path of the checkout, and no recipe requires a recipe of our code. That is what keeps a commit to our code
   from rebuilding a package. A package is at its upstream's latest release (Swift at its latest release, WebKit at
   the latest commit that can be made to work); what upstream removed and iOS 6 needs is carried from upstream's git
   history onto that version, never kept by staying on an old one.
4. **A patch of upstream is deployment-target support, and nothing else.** A `git format-patch` file under a
   recipe's `patches/` is allowed in one case only: the upstream cannot build or run for armv7 and iOS 6 as a
   deployment target (a target triple, an architecture case, a minimum version check, a build option it lacks). Such
   a patch is general and could go upstream as support for that deployment target. A patch never implements an API
   that iOS 6 lacks: that is the Backports, which the system provides. The criterion is the question "would this change
   still be needed if iOS 6 had every API the upstream calls?"; if not, it is a backport and not a patch. Upstream
   code that applications build from source (React Native and its community modules, the libraries they use) has no
   patches at all: its recipe is an url, a tag and its stock build, and whatever it lacks on iOS 6 is provided by the
   platform (Backports, the toolchain, the rules).
5. **Two products in two repositories.** revenant is the platform: the frameworks, classes and symbols an iOS
   release lacks, installed into the device's system by a `.deb` and loaded by the system's own loader. The build
   tools (compiler, linker, start files, packaging, the xmake toolchain and rules, the emulator) are a separate
   repository with its own name and releases, which knows nothing of revenant (see
   [The build tools](#the-build-tools)). revenant builds itself with those tools as any application does.
6. **An application knows nothing of revenant.** It is built with the stock build tools against Apple's latest
   iOS SDK, unmodified, with the deployment target it builds for, and links the system frameworks by their system
   install names. Its code, build, recipes, packages and documents name revenant nowhere; it does not link, pin,
   depend on or carry revenant. On the device the system answers its imports: the system's own implementation
   where the release has one, revenant's where it does not ([The gateway](#the-gateway)).
7. **Generated things are built, not committed, and are made by reading.** What is derived from the SDK, the
   firmware or our sources (the lowered overlay, the member lists, shadowed and re-exported classes, framework stubs)
   is the output of a build rule with its inputs declared, so xmake rebuilds it when they change. A rule reads its
   input through a parser of the format (clang's own AST and ExtractAPI output for headers, the Mach-O and `.tbd`
   readers for binaries), never by matching lines of text. No generated file is in git.
8. **Nothing of ours around xmake.** No lock, queue, cache layer, index, store, retention, cleaning step, generation,
   tree clone or scratch manager of our own. Concurrency is xmake's own package and project locks; disk is xmake's
   own store, cleaned with `xmake require --clean` and `xmake clean`; tests are `add_tests` run by `xmake test`;
   pins of the packages a build resolves are xmake's `xmake-requires.lock`. Growth is fixed at its cause.
9. **The mechanism names no application.** No path, name, code, test or document of the toolchain, the frameworks or
   the emulator names an application (Telegram, Classicgram or any other). What one application needs is an issue
   here, and the result is a general capability; the application's own surveys and recipes live in its own
   repository.
10. **Backports implement what the release lacks.** A missing API is implemented. An error, a constant, a no-op or a
   log is the answer only where the hardware is missing, and then it is the answer Apple's API gives on such
   hardware. A backport tests whether the system has a class, method or symbol at run time (`objc_getClass`,
   `class_getInstanceMethod`, `dlsym`) and never which release it runs on, so the same build serves every release
   it installs on.
11. **Nothing is hard-coded.** Code holds no path, version, address, host, magic number or list of names. Each comes
   from where it is defined: the SDK (its headers, `.tbd` stubs and settings), a package (its install folder, its
   version, its exports), the xmake configuration (options, `xmake-requires.lock`) or the parse of a file (a Mach-O
   image, a shared cache, a header). There is no special case for one application, one device or one test: a
   behaviour that holds for one holds for all.

## The two products

```
  application (any repository)      written for the latest iOS; names neither product below in its code
        | builds with                                         | runs on
        v                                                     v
  build tools (own repository)      device: iOS release + packages installed by Cydia
  compiler, linker, start files,     /System/Library/Frameworks/<Framework>.framework  (Apple's)
  xmake toolchain + rules, deb,      + revenant.deb: missing frameworks at their system paths,
  emulator, Apple's SDK unmodified     missing members re-exported by the system's frameworks,
        ^                              the Swift runtime at /usr/lib/swift
        | builds with
  revenant (this repository)        frameworks/ (Backports, SwiftUI, Combine, WebKit), the Swift runtime,
                                    the gateway, their tests
```

## How an application is built and why it can run on iOS 6

### What the SDK gives a build

- **Stubs, not libraries.** An SDK carries the headers and a text-based stub (`.tbd`) of each library: its install
  name, current and compatibility version, targets, exported symbols, Objective-C classes and re-exported libraries
  ([TAPI TBD v5 format](https://keith.github.io/xcode-man-pages/tapi-tbdv5.1.html),
  [LLVM TextAPI reader](https://llvm.org/docs/doxygen/TextStub_8cpp_source.html)). The linker records for each
  imported symbol the install name of the library that exports it (two-level namespace,
  [Apple forum: two-level namespace](https://developer.apple.com/forums/thread/693813)). The code of a framework is
  never in the application: it is on the device, at the install name.
- **Availability and weak linking.** Each declaration carries `API_AVAILABLE(ios(N))`. A use of a declaration
  introduced after the deployment target is linked weak: the import is marked weak and binds to 0 when the library
  lacks it ([Apple: Frameworks and Weak Linking](https://developer.apple.com/library/mac/DOCUMENTATION/MacOSX/Conceptual/BPFrameworks/Concepts/WeakLinking.html),
  [Swift IRGen test: extern_weak after the deployment target](https://sources.debian.org/src/swiftlang/6.1.3-2/swift/test/IRGen/weak_import_deployment_target.swift)).
  An unguarded use is a warning (`-Wunguarded-availability`), not an error, unless the application makes it one. An
  `@available` check reads the running release's version, so on iOS 6 a branch guarded by `iOS 15` is not taken;
  that is the application's own decision and stays as Apple defines it.
- **Deployment target.** It sets the minimum in the image (`LC_VERSION_MIN_IPHONEOS`), the weak imports above and
  which start files and runtime libraries the link uses. iOS 6's dyld stores that load command and does not refuse a
  binary for it (dyld-210.2.3, `ImageLoaderMachO::parseLoadCmds`). For armv7, clang allows a deployment target up
  to iOS 10 ([iOSOpenDev note](https://github.com/sohsatoh/iOSOpenDev)), so an armv7 build for iOS 6 sets 6.0.

### What a current SDK lacks for armv7 and iOS 6, and where each lives

| Gap | Where it is solved | Part of |
| --- | --- | --- |
| The `.tbd` files of current SDKs list arm64 and arm64e only, so ld64 refuses an armv7 link against them ([Theos issue](https://github.com/theos/theos/issues/700): tapi error on armv7 with recent SDKs) | the linker reads a stub's symbols for armv7 when the stub has no armv7 target; a deployment-target patch of ld64 and TAPI | build tools |
| Start files `crt1.3.1.o` and the `libgcc_s.1` helpers that iOS 6 executables start through are gone from current SDKs | shipped by the build tools beside the compiler and passed by the toolchain, the SDK left unchanged | build tools |
| Swift and clang stop at a minimum above iOS 6 and armv7 | compiler patches as deployment-target support (rule 4) | build tools |
| Classes and functions moved into private sub-frameworks (`_LocationEssentials` re-exported by `CoreLocation`), so an import names a library iOS 6 does not have | a framework at that system path on the device that re-exports the system one ([the gateway](#the-gateway)) | revenant |
| Frameworks, classes, methods and functions iOS 6 lacks | the gateway | revenant |
| The Swift runtime, which iOS has only from 12.2 at `/usr/lib/swift` ([Swift ABI stability](https://www.swift.org/blog/abi-stability-and-apple/)) | installed by revenant at `/usr/lib/swift`, where the system has it on later releases | revenant |
| libc++ symbols newer than iOS 6's `/usr/lib/libc++.1.dylib` | the gateway re-exports them from `libc++.1.dylib`; the SDK's libc++ availability markup is turned off for the target by the toolchain with libc++'s documented `_LIBCPP_DISABLE_AVAILABILITY` ([libc++ availability markup](https://www.llvm.org/releases/9.0.1/projects/libcxx/docs/DesignDocs/AvailabilityMarkup.html)) | revenant, build tools |

The SDK is Apple's, as Xcode installs it: we carry no SDK of our own. Today's `iphoneos-sdk` package rewrites the
SDK (armv7 in stubs, start files, lowered headers); in the target those become the linker support and the start
files of the build tools, and the device-side frameworks of the gateway. The header lowering goes: the application
sees Apple's headers.

## The gateway

The gateway is how an import that names a system install name reaches revenant's implementation on a release that
lacks it, and the system's on a release that has it, with no code in the application.

### How iOS 6's dyld finds a library and a symbol

Read in dyld-210.2.3 ([source](https://github.com/apple-oss-distributions/dyld/tree/dyld-210.2.3/src)):

- **A library path in the shared cache** is taken from the cache by path alone; the file on disk is not looked at
  (`findInSharedCacheImage`, `loadPhase5load`). The exception is the flag file
  `/System/Library/Caches/com.apple.dyld/enable-dylibs-to-override-cache`, which makes dyld look on disk first
  (`mapSharedCache`, `loadPhase5stat`).
- **A library path not in the cache** is loaded from disk normally (`loadPhase5stat`, `loadPhase5open`,
  `loadPhase6`).
- **A two-level import** is looked up only in the library it names: `resolveTwolevel` calls
  `targetImage->findExportedSymbol(name, true, ...)`, where the second argument is `searchReExports`
  ([ImageLoader.h](https://opensource.apple.com/source/dyld/dyld-195.5/src/ImageLoader.h.auto.html)); a missing weak
  import binds to 0, a missing strong import stops the process. A library's re-exports are part of its lookup.
- **`DYLD_INSERT_LIBRARIES`** images are loaded before the main executable is linked, but a two-level import names
  its library, so an inserted image cannot satisfy it; only a flat lookup searches inserted images (`_main`,
  `resolveTwolevel`; [Cydia Substrate](https://theapplewiki.com/wiki/Dev:MobileSubstrate) loads through this
  variable). `DYLD_SHARED_REGION=avoid` turns the cache off for a process.

### The two cases

1. **A framework the release does not have at all** (SwiftUI, Combine, Network, UserNotifications, Photos, the
   private sub-frameworks of the current SDK). revenant installs the framework at its system path,
   `/System/Library/Frameworks/<Name>.framework/<Name>`, with Apple's install name. iOS 6's dyld does not find the
   path in its cache and loads it from disk. On a release whose cache has the framework, the cache wins by path and
   the system's framework is used; the file revenant installed is not read. This is verified in the source above and
   not yet on a device.
2. **A class, method or symbol missing from a framework the release has** (Foundation, UIKit, libSystem,
   libc++). The import names the system framework, so the system framework itself must export the name. Options:

| Option | How | Cost and risk | Verdict |
| --- | --- | --- | --- |
| A. The system's own image re-exports revenant's library | revenant's installer writes a new shared cache from the device's cache in which each framework that has a backport carries an `LC_REEXPORT_DYLIB` of its library (`/usr/lib/revenant/<Framework>.dylib`); the original cache is kept and restored on removal | writing a valid cache for each firmware; a broken cache stops the boot, so it is proved on the emulator first and the original cache stays beside it; the cache is written with Apple's own `update_dyld_shared_cache` from the dyld sources, run as shipped, not re-implemented (to verify: that its iOS 6 launch-cache builder still builds and accepts re-exports) | **chosen**: lookup by Apple's rules, the system's export found first, every process, the cache's sharing kept |
| B. A framework at the system path overrides the cache | the `enable-dylibs-to-override-cache` flag plus an on-disk framework that re-exports the original image extracted from the cache under another path | the extracted original is not in the cache: its pages are not shared and it is loaded and bound in every process, which on the A5's 512 MB is memory and launch time; how the cache's pre-bound images behave when one of them is overridden is not known | rejected for the frameworks every process loads; kept as the fallback if A cannot be built |
| C. `DYLD_INSERT_LIBRARIES` or MobileSubstrate | a library inserted into every process | cannot satisfy a two-level import (dyld-210.2.3 `resolveTwolevel`); would need hooking of dyld's lookup | rejected |
| D. The application links revenant's libraries | today's model: the app names `libFoundationBackports` and its deb depends on `org.revenant.backports` | the app knows revenant | rejected by rule 6 |
| E. Another dyld | replace `/usr/lib/dyld` | dyld is APSL, not on the licence list; an error bricks the device | rejected |

With A, a lookup in Foundation finds the system's own export first and revenant's only where Foundation has none,
so "the system's if present" is the loader's own order, with no forwarding code. On a release that has a member,
revenant's copy of it is never bound.

### What stays of today's loading

From [loading the backports](backports-loading.md):

- **Stays:** the proxy classes and `REVENANT_ALIAS` (one class named X, registered at run time only when the
  system lacks X), `attach.c` (the proxy's methods, protocols and properties added to a system class that lacks them,
  the reparenting), `REVENANT_ALIAS_WRAP`, and the rules for the Swift overlays.
- **Goes:** the application linking the Backports libraries (`backport_libraries`, `provided_libraries`), the
  Backports ahead of the stock frameworks in the link line, `revenant@backports` and the `Depends` the packaging adds
  for `org.revenant.backports`, the rebind tool, the recompiler's relink against `BACKPORTS_DIR` and its moving of
  class binds, the `BACKPORT_IMPL` forwarders that call the system's symbol through `dlsym` (the loader's order does
  it), and the lowered overlay that marks backported declarations available.

## The build tools

A separate repository, proposed name **`legacy-ios-toolchain`** (xmake addon `legacy-ios`), with its own releases.
It builds for old iOS releases and names no platform layer: what it produces runs on Apple's iOS releases as they
are, and on a device with revenant installed only because the device's system then answers more imports.

| Moves to the build tools | From |
| --- | --- |
| the `apple-ios` xmake toolchain; the rules `app`, `tweak`, `daemon`, `library`, `swift`, `rust`, `macro`, `check` | `toolchain/toolchains`, `toolchain/rules` |
| the plugins `deb`, `device`, `firmware`, `emulate`, `swift-sdk`, `bazel-toolchain`, `compile-commands`, `where` | `toolchain/plugins` |
| the packages of the compiler and tools: `llvm`, `swift`, `ld64`, `ldid`, `cctools-strip`, the start files, the host tools | `packages/` |
| the Mach-O, `.tbd` and shared cache readers, bundle and asset catalog, the Debian packaging, the import check | `toolchain/modules` |
| the emulator, `air2es`, `render-png`, `firmware-tools` | `emulator/`, `frameworks/Backports/src/air2es`, `toolchain/src` |
| the firmware packages (`iphoneos-dyld-cache`, `iphoneos-rootfs`, `iphoneos-kernelcache`) | #292's design |
| building React Native and its modules from source | `frameworks/ReactNative` (build side) |

Stays in revenant: `frameworks/` (Backports, SwiftUI, Combine, WebKit) as system frameworks, the Swift runtime as
a system library, the gateway (the device-side frameworks, the cache writer and its installer), the `.deb` and the
tests that run on the emulator and the device. The recompiler is a separate question: it translates prebuilt
binaries and is a build tool, so it moves too, after the toolchain.

Inside revenant the build tools are a stock addon at a release tag: `add_addons("legacy-ios <version>")` from the
tool repository's addon recipe. The question of an addon from a folder of the project (patch 0007 of the fork) does
not arise: revenant is a user of the addon like any application.

An application connects the same way:

```lua
add_repositories("legacy-ios https://github.com/<owner>/legacy-ios-toolchain.git <tag>")
add_addons("legacy-ios <version>")
includes("@addon/legacy-ios/ios")
target("app")
    add_rules("@addon/legacy-ios/app")
```

The import check of the build tools checks an image against a target system: a firmware's shared cache plus the
packages installed on that system, read from the device or the emulator image the application targets. It names no
platform layer; a device with revenant installed simply exports more.

### libc++, OpenSSL and the package's dependencies

- **libc++:** the application compiles against the SDK's libc++ headers and links `/usr/lib/libc++.1.dylib` by its
  system name, as on any iOS. What iOS 6's copy lacks is re-exported by the gateway. No application carries libc++
  and no `revenant@libcxx` exists.
- **OpenSSL** and any other third-party library: an ordinary dependency of the application from its upstream package
  (xmake-repo's `openssl`), built with the build tools. revenant's own TLS (BoringSSL inside the Backports) is
  internal and hidden.
- **`Depends`:** the application's deb names no revenant package. revenant is part of the installed system, like a
  firmware update.

## Classicgram today, and what replaces each part

This section is the plan of one transition and leaves the tree when the transition is done (rule 9).

Classicgram's `main` at 90819f57, as its lead listed it:

| What classicgram uses | Kind | In the target |
| --- | --- | --- |
| its sources call backports as system APIs | correct | unchanged |
| `REVENANT_PATH`, `add_repositories("revenant … main")`, `add_addons("revenant")`, `includes("@addon/revenant/apple-ios")` | build tool reached through revenant | the `legacy-ios` addon at a tag |
| `@addon.revenant.binding.check()` | build tool | the build tools' import check against the target system |
| third-party recipes through `@addon.revenant.apple.cmake/envs/compat/install/sources` | build tool | stock `package.tools.cmake` and `autoconf` with the `legacy-ios` toolchain; no helper module |
| `revenant@apple-compat` | runtime linked into the app | gone: libSystem re-exports it through the gateway |
| `revenant@libcxx` | runtime linked into the app | gone: the system's `libc++.1.dylib` plus the gateway |
| `revenant@openssl` | third-party | xmake-repo's `openssl` |
| `revenant@backports` with `AVFoundationBackports`, `GraphicsBackports`, `FoundationBackports` | runtime linked into the app | gone: the app links `AVFoundation`, `CoreGraphics`, `Foundation` |
| rules `@addon/revenant/library|app|tweak|daemon|check` and `revenant.*` values (control, entitlements, strip, version, install) | build tool | the same rules and values in the `legacy-ios` addon; `rebind` goes |
| `/private/var/revenant/libexec` | a revenant path in the app | the app's own path |
| `xmake-requires.lock` (48 `revenant@` entries), `scripts/check-revenant-pin.lua` | pin of revenant | gone; the lock holds the app's own packages |
| tools reading revenant's checkout through `REVENANT_PATH` (device, root cleanup, gate, `~/.revenant/cache`) | build tool | the `legacy-ios` plugins (`device`, `emulate`) |
| `Depends` on `org.revenant.backports` and `org.revenant.libcxx-…` added by the `app` rule | runtime dependency | none |

The transition, in order:

1. The build tools have a first release and revenant builds with them.
2. revenant's deb with the gateway installs through Cydia on the iPhone 4S and the iPad 2, and the test application
   below passes.
3. Classicgram replaces its `revenant` addon, repository, pin and tools with the `legacy-ios` addon, drops
   `revenant@*` from its requires and links, takes OpenSSL from xmake-repo, and rebuilds; nothing in its sources
   changes.
4. Its deb is installed on a device with revenant installed. When it runs, `~/.revenant/store` is removed.

## How the result is checked, for the platform

- revenant's deb installs through Cydia on an iPhone 4S and an iPad 2 on iOS 6.1.3, and removing it restores the
  original system (the original shared cache in place).
- A test application, in its own repository with no mention of revenant anywhere, built with the build tools
  against Apple's latest SDK for armv7 and iOS 6.0, calls APIs iOS 6 lacks (a class of a framework iOS 6 has, a
  method added to a Foundation class, a C function of libSystem, a framework iOS 6 lacks, Swift with SwiftUI), and
  each call returns the real result on the iPhone 4S.
- The same application on a release that has those APIs gets the system's implementation: the image of each
  method's implementation (`dladdr`) is the system's framework.
- Each case runs on the emulator before the device.

## What changes, part by part

### xmake and the wrapper

Removed: `xmakew`, `packages/x/xmake` and its 26 patches, the store under `~/.revenant/store`, `REVENANT_CACHE`,
`REVENANT_STORE`, the links from `.cache` into the store, the lock check of `revenant@` entries, the scratch sweep,
`toolchain/tools/pin_repository.lua`, `toolchain/modules/generations.lua`. Every patch of the fork serves one of
three needs: pinning an addon taken from a folder (gone: revenant takes the build tools as a stock addon at a
release), sharing installs of our own packages between processes and generations (gone: our code is not a package),
and keying a buildhash by our recipes (gone: no digests). The commands are `xmake f`, `xmake build`, `xmake test`.
Packages install into xmake's own global folder, or wherever the user's `XMAKE_GLOBALDIR` points; the repository
does not choose it.

### Our code as targets

Removed: the 30 recipes with no url (`activitykit`, `air2es`, `appintents`, `apple-compat`, `authenticationservices`,
`backports`, `cloudkit`, `createml`, `cryptokit`, `emulator-guest`, `emulator`, `firmware-tools`, `iosurface`,
`musickit`, `network`, `realityfoundation`, `realitykit`, `render-png`, `spatial`, `storekit`, `swift-data`,
`swift-embedded`, `swiftui`, `tipkit`, `translation`, `uniformtypeidentifiers`, `weatherkit`, `webkit-engine`,
`widgetkit`, `metal-toolchain`), `wrapper.lua`, `package_recipes.lua`, `digest.lua`, every `port/digest.lua`,
`recipe_digests.lua`, the `sources` and `recipe` configs, and the `flags=` digest in the toolchain's name. Each
becomes the target it wraps, consumed with `add_deps`. A host tool the rules run (the emulator, firmware-tools,
render-png, air2es) is a target of the build tools' repository, built for the host, and the rule that needs it
depends on it.
`metal-toolchain`, which installs a file the user supplies, becomes a configuration option naming that file, read by
the rule that compiles Metal.

### Packages that depended on our code

- `libcxx` leaves: the system's `libc++.1.dylib` and the gateway take its place. `swift-runtime` stops depending
  on `apple-compat` and becomes revenant's system library at `/usr/lib/swift`, built by Swift's own build for armv7
  with patches only where that build cannot target armv7 or iOS 6 (rule 4). A function of the system that the
  runtime calls and iOS 6 lacks is implemented in the Backports and reached through the gateway. `apple-compat`
  joins the Backports' libSystem library, so each definition exists once.
- `swift` and `swift-runtime` are at Swift's latest release. What a newer Swift removed that iOS 6 needs is carried
  from Swift's git history onto that release, as deployment-target support.
- The Foundation overlays in `toolchain/src/swift-runtime/overlay`, which the `swift-runtime` recipe reads by path,
  become a target built against the installed runtime.
- `webkit-engine`, which reads `frameworks/WebKit` by path, becomes the upstream `webkit` package at the latest
  commit that can be made to work. Its patches are deployment-target support only (the 32-bit armv7 build, the
  iOS 6 minimum, code upstream removed and carried back from its history); a system function WebKit calls and iOS 6
  lacks is in the Backports. The port's own code (the loader, the Settings pane) is targets of `frameworks/WebKit`
  that link it.
- No recipe sets a config read from a file of ours, and `add_requireconfs` gives no package a config that changes
  with our sources.

### Firmware and the SDK

Apple's firmware is three packages, `iphoneos-dyld-cache`, `iphoneos-rootfs` and `iphoneos-kernelcache`, by Apple's
url and sha256, read through `package:installdir()`. The firmware module stops keeping folders of its own and stops
cloning between checkouts (`heavy.lua`, `dyld_caches.lua`, `tools/dyld_caches.lua`, `tree_clone`).

### Generation by reading

The lowered overlay goes with the gateway: the application compiles against Apple's headers. What remains of
`toolchain/modules/apple/lowered.lua` (3,499 lines, which lowers the SDK's headers and lists members by scanning
lines) is the lists the Backports need about themselves;
`BACKPORT_IMPL` is found by a line scan; the member and class lists are committed. In the target, the lowered
overlay and every list are outputs of build rules whose inputs are declared, so `xmake build` makes them and xmake
rebuilds them when an input changes. The headers are read through clang (`-extract-api` symbol graphs and
`-ast-dump=json`), which knows availability, declarations and macros as the compiler does; the result memos
(`sdk_fingerprint`, `input_digest`, `lowering_key`) and `memo.lua` go.

### Infrastructure of our own

Removed: `memo.lua`, `cache.lua`, `analysis_cache.lua`, `heavy.lua`, `retention.lua`, `store_retention.lua`,
`cleaning.lua`, the scratch helpers of `workspace.lua`, `toolchain/tools/cache_index`, `toolchain/tools/tree_clone`
and its root target, `tools/prepush.lua`, `tools/clean.lua`, `tools/analysis_cache.lua`, `tools/dyld_caches.lua`,
`tools/publish.lua`, and the device claim folders under `~/.revenant/devices` (a lock of our own). The checks a
component has are its `add_tests`; `xmake test` runs them, with groups for the ones that need a device, an emulator
image or firmware. Every remaining tool of `tools/` lives in the component it serves, or becomes a plugin when it is
a repository-wide command.

### Pins

Per-recipe version pins of host tools (`cmake 4.1.4` written into each recipe) are not used. The versions a build
resolves are in `xmake-requires.lock`, written and read by xmake with `package.requires_lock`; the monthly update of
every pin refreshes that file and the recipes' own `add_versions`.

### React Native

The environment inputs (`RN_INPUTS`, `RN_SRC`, `RN_DEPS_REPO`) and the tools that copy, isolate or rewrite module
sources (`tools/isolate.lua`, `tools/host_install.lua`, `tools/inputs.lua`) go. React Native and each community
module are packages: an url, an upstream tag and the module's stock build, with no patch, no rewrite, no copied or
skipped source and no list of what is built. Whatever React Native or a module lacks on iOS 6 is provided by the
platform: an API by the Backports, a build need by the toolchain and the rules. The framework's own code is
targets.

### Names of applications

Telegram-specific documents and tests (the surface surveys under `docs/explanation/backports/`, the TLS probes that
name an application's hosts) leave the tree. What they found stays as tests of the general capability.

## What stays

The frameworks' sources, the proxies and `attach.c`, the Swift overlays, the WebKit port, and every upstream package
with its patches. The build tools keep the toolchain, the checks against the device's libraries, the packaging, the
emulator and the SwiftPM and Bazel delivery of [delivery](toolchain/delivery.md), without the parts that name
revenant.

## How the result is checked

- With stock xmake 3.1.3 and no `xmakew`, `xmake f -p iphoneos -a armv7 && xmake build` builds every component,
  and `xmake test` on the host is green.
- A commit that changes one source file of Backports rebuilds the objects of that target and its dependents only:
  `xmake require --list` shows the same buildhash for every package before and after, and no folder appears in the
  package store or its build cache.
- No recipe has a config whose value comes from a file of this repository; no recipe without an url exists; no file
  of the tree names `~/.revenant`.
- The checks of [the platform](#how-the-result-is-checked-for-the-platform) above pass.
- The lines of code on `main` before and after, by component.
- Three counters of the goals, each read from the tree and reported with every step:
  - React Native modules built from source with no change: the number of React Native and community module
    recipes, and the number of them with any patch (the target is zero);
  - Swift modules with no workaround: the number of Swift targets and packages that build and pass their tests with
    no skip list, no disabled availability check and no fixed answer, out of all of them;
  - the WebKit version: the commit the `webkit` package builds, and how far it is behind upstream's main.

## Order of work

In this repository, in the one pull request:

1. This document.
2. Infrastructure of our own goes; checks become `add_tests`; `AGENTS.md` and the docs say the new commands.
3. Names of applications and React Native's environment inputs go.
4. Our code as targets: the 30 recipes, the wrapper and every digest go; `apple-compat` joins the Backports'
   libSystem library.
5. Packages depend on packages only: `swift-runtime` as revenant's system library, `libcxx` gone, `webkit` without
   our code.
6. Firmware as packages.
7. The lowered overlay and the header lowering go; the Backports' own lists are build rules over clang's output.
8. The gateway: the frameworks at their system paths, the shared cache with re-exports and its installer, the
   Swift runtime at `/usr/lib/swift`, the deb; the emulator, then the iPhone 4S and the iPad 2.

After the approval of the build tools' repository, which is published from the owner's account:

9. The build tools move to `legacy-ios-toolchain` with their first release, and revenant takes them as a stock
   addon at that release; `xmakew`, the fork and the store leave with this step, since no addon is taken from a
   folder any more.
10. The test application of the checks above, in its own repository.
11. Classicgram's transition, by its own lead, on the release of both.
