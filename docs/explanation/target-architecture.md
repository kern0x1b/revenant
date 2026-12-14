# Target architecture: a map of products

This document is the architecture revenant is rebuilt to. It replaces [architecture](architecture.md), which
describes the tree as it is today.

## In short

Today one repository holds five products that do not need each other, glued into one build. Each knows things it
should not: the compiler knows about our backports, the emulator about our libraries, the recompiler links against
them. That glue is where the scripts, settings, rebuilds, disk and memory go. The target is five products, each with
one job, one public interface and dependencies in one direction only.

An analogy for a reader who knows Java servers: the **build tools** are the JDK plus a build plugin; **revenant** is
an upgrade of the runtime installed on the server, which programs use without knowing it is there; the **emulator**
is a virtual machine for a server you do not have; the **recompiler** is a translator from one bytecode to another;
the **React Native target** is a build plugin for one framework.

| Product | One phrase | Who uses it |
| --- | --- | --- |
| **legacy-ios-toolchain** (build tools) | builds an app written for the latest iOS into an armv7 app for iOS 6, from Apple's own SDK | every app, revenant itself |
| **revenant** (platform) | installed on the device as a system package, it gives the system the frameworks, classes and functions that old iOS lacks | the device; no app names it |
| **legacy-ios-emulator** | runs an old iPhone or iPad on a Mac, so any app can be started and checked without the device | developers, tests of every product |
| **legacy-ios-recompiler** | turns a finished 64-bit (arm64) iOS app into a 32-bit (armv7) one, without its source | whoever has only the binary |
| **legacy-ios-react-native** | builds open-source React Native apps and their modules from source as native iOS 6 apps | React Native apps |

An app is written as for the latest iOS. It is built with the build tools against Apple's SDK and links the system
frameworks by their system names. On a device with revenant installed, the system answers what it lacked. Nothing in
the app names revenant.

## The products

| Product | Inside | Public interface (what it gives others) | Depends on |
| --- | --- | --- | --- |
| legacy-ios-toolchain | the patched compiler and linker packages (`llvm`, `swift`, `ld64`, `ldid`, `cctools`), start files for old releases, the xmake toolchain and rules (`app`, `tweak`, `daemon`, `library`, `swift`, `rust`), packaging into `.deb`, the import check against a target system, Apple's firmware as packages, the device plugin, the Swift SDK bundle and the Bazel toolchain | an xmake addon `legacy-ios` at a release tag; an xmake package repository of its packages; a SwiftPM Swift SDK bundle; a Bazel toolchain repository | Apple's SDK from Xcode; upstream packages |
| revenant | the backports (Objective-C and Swift), SwiftUI, Combine, WebKit as system frameworks, the Swift runtime as a system library, the gateway (frameworks at system paths, the shared cache with re-exports and its installer) | a `.deb` in a Cydia repository; on the device, Apple's install names | build: the toolchain's addon; tests: the emulator's command line |
| legacy-ios-emulator | the emulated kernel and devices, the CPU translator, graphics, audio and input on macOS, device images, snapshots | a macOS app with a command-line tool (create, boot, install, launch, screenshot, log, shutdown); an xmake addon `legacy-ios-emulator` with the `emulate` plugin and a test runner | firmware packages from the toolchain's package repository; its own host packages; the toolchain only to build its guest test programs |
| legacy-ios-recompiler | the arm64 lifter, the armv7 re-emitter, the Objective-C metadata rewriter and its support runtime | a command-line tool and an xmake rule: arm64 Mach-O in, armv7 Mach-O out | the toolchain's packages (LLVM) and addon; its own host packages (Rellume) |
| legacy-ios-react-native | the package recipes of React Native, Hermes and the community modules (upstream, unpatched), the codegen and JavaScript bundling steps as xmake rules | an xmake package repository and rules: `add_requires("react-native")`, `add_rules("@addon/legacy-ios-react-native/app")` | the toolchain's addon |

```mermaid
graph LR
  app[any app] -->|build with| tc[legacy-ios-toolchain]
  app -->|test on| emu[legacy-ios-emulator]
  rnapp[React Native app] -->|build with| rn[legacy-ios-react-native]
  rn -->|build with| tc
  rev[revenant] -->|build with| tc
  rev -->|test on| emu
  emu -->|guest test programs, firmware packages| tc
  rec[legacy-ios-recompiler] -->|LLVM packages, build with| tc
  app -.->|runs on, through the device's system only| dev[(device or emulator image with revenant's .deb)]
```

Every arrow is through a public interface: an addon at a tag, a package, a command-line tool or a `.deb`. Nothing
points back: the toolchain names no other product; the emulator names no backport; the recompiler links nothing of
revenant; revenant is reached by apps only through the device's system.

## One repository or several

| | Separate repositories | One repository, isolated folders |
| --- | --- | --- |
| Build | each is its own xmake project; a change in one never reconfigures or rebuilds another | one root project; today's `--component` option and the 30 package wrappers are the cost of filtering one tree |
| Versions | each has release tags; a consumer pins one with xmake's own addon and package versions, which is how an app must take the toolchain anyway | one version for five products; a product that did not change still gets a release |
| Checks without CI | `xmake test` in one repository runs that product's tests only | a filter decides which tests a change needs, which is the logic that grew into `prepush.lua` |
| Disk | a checkout of only the product worked on; packages shared through xmake's store by their build hash | one checkout of everything in each worktree (today 16 GB of `.cache` per checkout) |
| Isolation | mechanical: a file cannot reach a path in another repository; the only way in is the interface | needs a check that no file imports another folder's file, plus the discipline that the check is not waived |
| Convenience | a change across two products is two pull requests and a tag; history is per product | one pull request; one history |

**Recommendation: separate repositories.** The owner's requirement that an app does not know revenant already makes
the toolchain an outside dependency taken at a tag; the same holds for the emulator and the recompiler. Separate
repositories make the boundary a fact instead of a rule, end the filtering of one tree (the root of today's rebuilds
and disk use), and let each product be released and tested alone. The cost, a second pull request and a tag when an
interface changes, is small because the interfaces are narrow. The repositories are made from this one with their
history (`git filter-repo` per folder), after the owner approves, since they are published from the owner's account.

## Where everything in the tree goes

Every folder and tool of today's tree, and its owner after the split. "Deleted" means it does what a standard tool
does, or it serves a crutch the split removes.

| Today | Goes to | Note |
| --- | --- | --- |
| `xmakew`, `packages/x/xmake` and its 26 patches | deleted | stock xmake; the patches served our packages of our own code, our store and an addon from a folder, none of which remain |
| `xmake.lua` (root) | each product's own `xmake.lua` | the `component` option and `tree_clone` target are deleted |
| `tools/prepush.lua`, `tools/clean.lua`, `tools/analysis_cache.lua`, `tools/dyld_caches.lua`, `tools/publish.lua` | deleted | `xmake test`, `xmake require --clean`, firmware packages, `git filter-repo` |
| `tools/snapshot/`, `tools/snapshot_ledger.lua`, `tools/snapshot_round_trip.lua`, `tools/booted_members.lua` | legacy-ios-emulator (`tools/`, or `add_tests` where they check) | they read only emulator sources |
| `toolchain/toolchains`, `toolchain/rules`, `toolchain/includes` | legacy-ios-toolchain | the rules stop attaching backports (`apple/backports.lua`) |
| `toolchain/plugins/deb`, `device`, `firmware`, `swift-sdk`, `bazel-toolchain`, `compile-commands`, `where`, `check` | legacy-ios-toolchain | |
| `toolchain/plugins/emulate`, `toolchain/includes/emulate`, `toolchain/modules/emulator.lua` | legacy-ios-emulator | its addon |
| `toolchain/modules`: `macho`, `dyld`, `sdkstubs`, `platform`, `firmware`, `bundle`, `asset_catalog`, `compile_metal`, `debian`, `packaging`, `swift`, `rust`, `device` | legacy-ios-toolchain | |
| `toolchain/modules`: `digest`, `memo`, `cache`, `analysis_cache`, `heavy`, `retention`, `store_retention`, `cleaning`, `generations`, `workspace` (scratch part), `package_recipes`, `apple/wrapper`, `apple/backports_package`, `apple/backports`, `apple/lowered`, `apple/runtime_reads`, `apple/overlay_stubs`, `apple/flat_classes` | deleted | digests, memos, caches and the parts that made the compiler know the backports |
| `toolchain/tools/cache_index`, `tree_clone`, `pin_repository.lua`, `recipe_digests.lua` | deleted | |
| `toolchain/tools/deb_check.lua`, `order_file`, `assets_extract`, `sdk_inventory.lua`, `library_versions.lua` | legacy-ios-toolchain | `sdk_inventory` reads the firmware package |
| `toolchain/src/apple-compat` | revenant (`frameworks/Backports` libSystem) | one definition, reached through the gateway |
| `toolchain/src/swift-runtime` (overlays) | revenant | the Swift runtime is a system library |
| `toolchain/src/iphoneos-sdk`, `bazel`, `rust`, `assets-extract`, `render-png`, `firmware-tools` | legacy-ios-toolchain | `iphoneos-sdk` keeps only the start files; Apple's SDK is not rewritten |
| `toolchain/src/guest-memory` | legacy-ios-emulator | a guest helper |
| `toolchain/src/swift-embedded` | revenant if a framework uses it, else deleted | decided by its users when the split runs |
| `toolchain/tests` | legacy-ios-toolchain, minus the tests of deleted modules | |
| `emulator/` | legacy-ios-emulator | |
| `recompiler/` | legacy-ios-recompiler | minus `tools/recaptcha_build.lua` (one SDK of one app) and the relink against `BACKPORTS_DIR` |
| `neon/` | legacy-ios-toolchain | the AArch64 intrinsics on armv7 are a compiler header |
| `frameworks/Backports`, `SwiftUI`, `Combine`, `WebKit` | revenant | `src/air2es` goes to the toolchain (a Metal shader compiler step) |
| `frameworks/ReactNative` | legacy-ios-react-native (build side); what is a system API goes to revenant | see [React Native](#legacy-ios-react-native) |
| `packages/` | the product whose code requires each package; a package nothing requires is deleted | decided by the `add_requires` graph, not by hand |
| `addons/r/revenant` | legacy-ios-toolchain (as `addons/l/legacy-ios`) | |
| `agent-skills/`, `.claude/skills/` | each product's own `.claude/skills/` | a skill describes one product |
| `docs/` | each product's own `docs/`, by the same Diátaxis kinds | the documents about one application (Telegram surveys) are deleted |
| `LICENSES/`, `REUSE.toml`, `AGENTS.md`, `README.md`, `CONTRIBUTING.md`, `SECURITY.md` | every product, each with what it holds | |
| `private/tmp`, `device.iphone.env`, `device.ipad.env` | deleted; device settings are the user's, outside git | |

The packages by owner, as their users stand today (the `add_requires` graph decides at the split):

- **toolchain:** `llvm`, `swift`, `swift-bootstrap`, `swift-syntax`, `ld64`, `ldid`, `cctools-lipo`, `cctools-strip`,
  `iphoneos-sdk` (start files), `rust`, `bazel`, `rules-apple`, `rules-swift`, `apple-support`, `meson`, `resvg`,
  `lzfse`, `7zip`, `xz`, `openssl-host`, `libplist`, `metal-toolchain`, and the firmware packages.
- **emulator:** `dynarmic`, `glslang`, `spirv-cross`, `swiftshader` (until Metal replaces it).
- **recompiler:** `rellume`.
- **React Native:** `react-native*`, `expo-*`, `hermes`, `folly`, `glog`, `fmt`, `double-conversion`,
  `fast_float`, `boost`, `yoga`, `node`, `lottie-react-native`, `socketrocket`, `sdwebimage*`,
  `unimodules-app-loader`.
- **revenant:** `swift-runtime`, `webkit`, `icu`, `boringssl`, `combine`, `swift-crypto`, `swift-system`,
  `tesseract`, `tessdata`, `leptonica`, `ggml`, `zxing-cpp`, `zxingobjc`, `dav1d`, `ffmpeg`, `ffmpeg-hevc`,
  `libwebp`, `woff2`, `brotli`, `lz4`, `libxml2`, `libxslt`, `libpsl`, `micro-ecc`, `monocypher`, `box2d`,
  `wasm3`, and the rest whose only users are frameworks.
- **an application's own, not ours:** `td`, `vpx`, `opus`, `mozjpeg` and any package only one application uses.
  They leave for that application or for xmake-repo.
- **deleted:** the 30 recipes with no url (our own code as packages), `libcxx`, `xmake`.

## The products in detail

### legacy-ios-toolchain

What an app needs to be built for an old iOS, and nothing else. It never names revenant.

### How an application is built and why it can run on iOS 6

#### What the SDK gives a build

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

#### What a current SDK lacks for armv7 and iOS 6, and where each lives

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

#### How an app takes the build tools

Inside every product and every app the build tools are a stock xmake addon at a release tag. The toolchain's own
tests install the addon from their checkout into a throwaway xmake folder (`XMAKE_GLOBALDIR` under the build folder)
with stock `xmake addon --install <folder>`, as a library is tested by installing it.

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

#### libc++, OpenSSL and the package's dependencies

- **libc++:** the application compiles against the SDK's libc++ headers and links `/usr/lib/libc++.1.dylib` by its
  system name, as on any iOS. What iOS 6's copy lacks is re-exported by the gateway. No application carries libc++
  and no `revenant@libcxx` exists.
- **OpenSSL** and any other third-party library: an ordinary dependency of the application from its upstream package
  (xmake-repo's `openssl`), built with the build tools. revenant's own TLS (BoringSSL inside the Backports) is
  internal and hidden.
- **`Depends`:** the application's deb names no revenant package. revenant is part of the installed system, like a
  firmware update.

### revenant

The platform on the device and nothing else: the backports, SwiftUI, Combine and WebKit as system frameworks, the
Swift runtime as a system library, and the gateway that lets an app's system imports reach them. It is built with the
toolchain and tested on the emulator and on devices, like any app; it ships as one `.deb`.

### The gateway

The gateway is how an import that names a system install name reaches revenant's implementation on a release that
lacks it, and the system's on a release that has it, with no code in the application.

#### How iOS 6's dyld finds a library and a symbol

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

#### The two cases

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

#### What stays of today's loading

From [loading the backports](backports-loading.md):

- **Stays:** the proxy classes and `REVENANT_ALIAS` (one class named X, registered at run time only when the
  system lacks X), `attach.c` (the proxy's methods, protocols and properties added to a system class that lacks them,
  the reparenting), `REVENANT_ALIAS_WRAP`, and the rules for the Swift overlays.
- **Goes:** the application linking the Backports libraries (`backport_libraries`, `provided_libraries`), the
  Backports ahead of the stock frameworks in the link line, `revenant@backports` and the `Depends` the packaging adds
  for `org.revenant.backports`, the rebind tool, the recompiler's relink against `BACKPORTS_DIR` and its moving of
  class binds, the `BACKPORT_IMPL` forwarders that call the system's symbol through `dlsym` (the loader's order does
  it), and the lowered overlay that marks backported declarations available.

### legacy-ios-emulator

Runs an old iPhone or iPad on a Mac so that any app can be started and checked without the device. It knows nothing
of revenant or backports: an image is a firmware's own system, and whatever packages the user installs into it.

**Why it translates.** Apple Silicon cores run only 64-bit ARM code; they have no AArch32 mode, so the 32-bit
code of an old iPhone cannot run under Hypervisor.framework and is translated to host code (Dynarmic today). The
emulator answers the kernel's system calls, Mach messages and IOKit itself, so the firmware's own launchd, daemons and
frameworks run unchanged ([how it works](emulator/how-it-works.md)).

**Native on macOS** means it behaves like Xcode's Simulator:

- **An app and a command.** A signed `Legacy iOS Emulator.app` with a window per running device (the screen in a
  Metal view, the mouse as touch, the keyboard, the Home and lock buttons in the menu and as shortcuts, audio through
  Core Audio), and a command-line tool inside it, as `simctl` is inside Xcode. It is installed as a Homebrew cask or as
  the `legacy-ios-emulator` xmake package.
- **Devices like simulators.** `legacy-ios-emulator create iPhone4,1 6.1.3` makes a device from the firmware
  packages; `boot`, `shutdown`, `erase`, `delete`, `list`. A device is a folder under
  `~/Library/Developer/LegacyIOSEmulator/Devices/<UUID>`, its disk an APFS clone of the firmware's root filesystem
  (`clonefile`), so a new device costs no copy.
- **Apps in and results out.** `install <device> <app.ipa | package.deb>` installs as the device would (dpkg for a
  `.deb`), `launch <device> <bundle-id>`, `run <device> <command>` for a test program, `screenshot`, `log`,
  `record`. Each command exits with the app's result: passed, failed, crashed with the crash report, timed out.
- **From xmake.** The `legacy-ios-emulator` addon gives the `emulate` plugin (`xmake emulate install|launch|run`) and
  a test runner, so a target's `add_tests` can run on a device image with `xmake test`.
- **Snapshots.** A booted device is saved and restored, so a test starts from the home screen in seconds instead of a
  boot ([snapshot](emulator/snapshot.md)).

**What it needs for speed**, from [where the time goes](emulator/performance.md):

- translate the shared cache once and share it across processes ([shared translation](emulator/shared-translation.md)),
  and keep translations on disk between runs;
- draw OpenGL ES through Metal (ANGLE's Metal back end, BSD-licensed) instead of SwiftShader on the CPU;
- start from a snapshot, not a boot;
- run the guest clock at the device's pace once the speed allows it, so no scaling is needed (today `--scale 10`).

### legacy-ios-recompiler

Turns a finished arm64 iOS app into an armv7 one, without its source ([README](../../recompiler/README.md)): it lifts
each function to LLVM IR with Rellume, rewrites the Objective-C metadata for the 32-bit runtime and emits armv7. Its
output is an ordinary armv7 app that links the system frameworks by their system names, like an app built from
source; on a device with revenant installed it runs as any other app. So it no longer relinks against the backports
(`BACKPORTS_DIR`, `translate.lua`) and no longer moves class binds to them; its support runtime keeps only what the
translation itself needs (the ABI bridges), never a system function, which is revenant's.

### legacy-ios-react-native

React Native is a library inside the app. Its parts:

| Part | Where it lives |
| --- | --- |
| React Native's core (C++ and Objective-C: the renderer, Yoga layout, the bridge), Folly, glog, fmt, double-conversion, the community modules' native code | compiled into the app from upstream sources |
| the JavaScript engine: Hermes | compiled into the app |
| the JavaScript engine: JavaScriptCore | a system framework; its Objective-C API (`JSContext`) appeared in iOS 7, so on iOS 6 it is revenant's, through the gateway (to verify: what the iOS 6 firmware has of `JavaScriptCore.framework`) |
| the app's JavaScript bundle | built by Metro with Node, a build step |
| what the native code calls: UIKit, Foundation, Core Text, AVFoundation, Photos, WebKit (`WKWebView` for `react-native-webview`) | system frameworks; what iOS 6 lacks is revenant's |

So the product is about the build: package recipes of React Native and the modules at their upstream tags with no
patch, and xmake rules for the codegen and the bundle. Today's `frameworks/ReactNative` mixes the two sides: its
host app and shims (`RNHostFoundationShim.m`, `ios6/RCTSwiftUIContainerViewWrapper.m`, `jsc-prelude.js`,
`stubs.json`, `known-gaps.json`) are either system APIs, which become backports in revenant, or workarounds, which
are deleted; each file is decided by what it provides.

## Rules for every product

1. **Stock tools as their authors ship them.** xmake is the released xmake (3.1.3 today, `set_xmakever`), installed
   the way the user installs xmake. There is no `xmakew`, no fork, no patch of xmake. Where xmake lacks something we
   need, the change goes upstream to xmake; the tree never carries it.
2. **Our code is targets.** Every piece of a product's own code is an ordinary target of that product's xmake
   project, and a target that uses another names it with `add_deps`. xmake tracks the files of a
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
5. **Products in their own repositories.** revenant is the platform: the frameworks, classes and symbols an iOS
   release lacks, installed into the device's system by a `.deb` and loaded by the system's own loader. The build
   tools (compiler, linker, start files, packaging, the xmake toolchain and rules, the emulator) are a separate
   repository with its own name and releases, which knows nothing of revenant (see
   [legacy-ios-toolchain](#legacy-ios-toolchain)). revenant builds itself with those tools as any application does.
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

## Inside each product: what is removed

The sections below list what goes from today's code, whichever product it lands in.


#### xmake and the wrapper

Removed: `xmakew`, `packages/x/xmake` and its 26 patches, the store under `~/.revenant/store`, `REVENANT_CACHE`,
`REVENANT_STORE`, the links from `.cache` into the store, the lock check of `revenant@` entries, the scratch sweep,
`toolchain/tools/pin_repository.lua`, `toolchain/modules/generations.lua`. Every patch of the fork serves one of
three needs: pinning an addon taken from a folder (gone: revenant takes the build tools as a stock addon at a
release), sharing installs of our own packages between processes and generations (gone: our code is not a package),
and keying a buildhash by our recipes (gone: no digests). The commands are `xmake f`, `xmake build`, `xmake test`.
Packages install into xmake's own global folder, or wherever the user's `XMAKE_GLOBALDIR` points; the repository
does not choose it.

#### Our code as targets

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

#### Packages that depended on our code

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

#### Firmware and the SDK

Apple's firmware is three packages, `iphoneos-dyld-cache`, `iphoneos-rootfs` and `iphoneos-kernelcache`, by Apple's
url and sha256, read through `package:installdir()`. The firmware module stops keeping folders of its own and stops
cloning between checkouts (`heavy.lua`, `dyld_caches.lua`, `tools/dyld_caches.lua`, `tree_clone`).

#### Generation by reading

The lowered overlay goes with the gateway: the application compiles against Apple's headers. What remains of
`toolchain/modules/apple/lowered.lua` (3,499 lines, which lowers the SDK's headers and lists members by scanning
lines) is the lists the Backports need about themselves;
`BACKPORT_IMPL` is found by a line scan; the member and class lists are committed. In the target, the lowered
overlay and every list are outputs of build rules whose inputs are declared, so `xmake build` makes them and xmake
rebuilds them when an input changes. The headers are read through clang (`-extract-api` symbol graphs and
`-ast-dump=json`), which knows availability, declarations and macros as the compiler does; the result memos
(`sdk_fingerprint`, `input_digest`, `lowering_key`) and `memo.lua` go.

#### Infrastructure of our own

Removed: `memo.lua`, `cache.lua`, `analysis_cache.lua`, `heavy.lua`, `retention.lua`, `store_retention.lua`,
`cleaning.lua`, the scratch helpers of `workspace.lua`, `toolchain/tools/cache_index`, `toolchain/tools/tree_clone`
and its root target, `tools/prepush.lua`, `tools/clean.lua`, `tools/analysis_cache.lua`, `tools/dyld_caches.lua`,
`tools/publish.lua`, and the device claim folders under `~/.revenant/devices` (a lock of our own). The checks a
component has are its `add_tests`; `xmake test` runs them, with groups for the ones that need a device, an emulator
image or firmware. Every remaining tool of `tools/` lives in the component it serves, or becomes a plugin when it is
a repository-wide command.

#### Pins

Per-recipe version pins of host tools (`cmake 4.1.4` written into each recipe) are not used. The versions a build
resolves are in `xmake-requires.lock`, written and read by xmake with `package.requires_lock`; the monthly update of
every pin refreshes that file and the recipes' own `add_versions`.

#### React Native

The environment inputs (`RN_INPUTS`, `RN_SRC`, `RN_DEPS_REPO`) and the tools that copy, isolate or rewrite module
sources (`tools/isolate.lua`, `tools/host_install.lua`, `tools/inputs.lua`) go. React Native and each community
module are packages: an url, an upstream tag and the module's stock build, with no patch, no rewrite, no copied or
skipped source and no list of what is built. Whatever React Native or a module lacks on iOS 6 is provided by the
platform: an API by the Backports, a build need by the toolchain and the rules. The framework's own code is
targets.

#### Names of applications

Telegram-specific documents and tests (the surface surveys under `docs/explanation/backports/`, the TLS probes that
name an application's hosts) leave the tree. What they found stays as tests of the general capability.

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

### How the result is checked, for the platform

- revenant's deb installs through Cydia on an iPhone 4S and an iPad 2 on iOS 6.1.3, and removing it restores the
  original system (the original shared cache in place).
- A test application, in its own repository with no mention of revenant anywhere, built with the build tools
  against Apple's latest SDK for armv7 and iOS 6.0, calls APIs iOS 6 lacks (a class of a framework iOS 6 has, a
  method added to a Foundation class, a C function of libSystem, a framework iOS 6 lacks, Swift with SwiftUI), and
  each call returns the real result on the iPhone 4S.
- The same application on a release that has those APIs gets the system's implementation: the image of each
  method's implementation (`dladdr`) is the system's framework.
- Each case runs on the emulator before the device.

## Order of work

**Now, in this repository, in pull request #312** (nothing here depends on how the products are split):

1. This document.
2. Our own infrastructure goes (`memo`, `cache`, `analysis_cache`, `heavy`, `retention`, `store_retention`,
   `cleaning`, `generations`, `tree_clone`, `cache_index`, `prepush`, `clean`, the device claims); checks become
   `add_tests`; `AGENTS.md` and the docs say the new commands.
3. Names of applications leave the tree; React Native's environment inputs go.
4. The cross-product knowledge is cut inside the tree, so each folder already depends only on another's interface:
   the toolchain's rules stop attaching backports and the lowered overlay goes; the emulator's tests stop reading the
   Backports; the recompiler stops relinking against them; `apple-compat` joins the Backports' libSystem library.
   An `add_tests` check reads every file's imports and include paths and fails when one product's folder reaches
   into another's, so the split in the next step is mechanical.

**After the owner approves the repositories** (they are published from the owner's account):

5. The split: `legacy-ios-toolchain`, `legacy-ios-emulator`, `legacy-ios-recompiler`, `legacy-ios-react-native`
   are made from this repository with their history; revenant keeps the platform. Each has its own `xmake.lua`,
   `AGENTS.md`, docs, skills and first release; revenant takes the toolchain's addon at that release, and `xmakew`,
   the xmake fork and `~/.revenant/store` leave with this step.

**Then, each in its own repository:**

6. revenant: our code as targets, no digests; `swift-runtime` as the system library; firmware as the toolchain's
   packages; the Backports' own lists as build rules over clang's output; the gateway (frameworks at system paths,
   the shared cache with re-exports and its installer) on the emulator, then on the iPhone 4S and the iPad 2.
7. legacy-ios-emulator: the macOS app and the command-line tool, devices like simulators, Metal graphics, shared
   translation.
8. legacy-ios-toolchain: the stock SDK with start files and armv7 stub reading; the import check against a target
   system.
9. legacy-ios-react-native: recipes without patches; the shims become backports in revenant or are deleted.
10. The test application in its own repository; then Classicgram's transition by its own lead.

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

