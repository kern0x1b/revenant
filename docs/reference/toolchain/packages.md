# Packages

The packages the toolchain defines, filed under `packages/<letter>/<name>/`, with the versions they pin, the configs that choose what a package builds, and the layout of the backports package. Licences and the upstream of each third-party piece are in [third-party](third-party.md). How to write one is in [write a package](../../guides/toolchain/packages.md).

A port requires a package by its name, and a package is built for the port's architecture and oldest release. The default `apple-ios` toolchain is pinned by `includes("@addon/revenant/apple-ios")`, which requires the SDK, `ld64` and `ldid` at the versions below and hands every other package the same toolchain.

## Build tools

These run on the build machine. Only the compiler runtimes reach the device.

| Package | Version | What it is |
| --- | --- | --- |
| `llvm` | clang 23.1.3 | the compilers and the runtime that every architecture is built with, without Xcode |
| `swift` | 6.4.0 | the Swift compiler, built from the sources of its own tag |
| `swift-bootstrap` | 6.4.0 | the swift.org release that builds the compiler, cut to the driver and frontend |
| `swift-syntax` | | the SwiftSyntax library for a port's macro plugin |
| `ld64` | 956.6 | the linker, from cctools-port with libtapi; reads `LLVM_PREFIX` |
| `cctools-strip` | 1030.6.3 | Apple's `strip`, from the same cctools-port commit as `ld64`, for linked images: it does not strip object files, which it would hand to an `ld` the package does not carry. It signs nothing: the signature cctools-port adds with a `codesign` from `PATH` is patched out. `bazel-toolchain` gives it to Bazel's `strip` action |
| `cctools-lipo` | 1030.6.3 | Apple's `lipo` and `bitcode_strip`, from the same cctools-port commit, which thin a linked image and take its bitcode out. `bazel-toolchain` gives them to rules_apple for an imported dynamic framework |
| `render-png` | | draws a PDF page or a bitmap file into a PNG with an alpha channel through the host's CoreGraphics and ImageIO, built by the machine's own `cc` from the project of `toolchain/src/render-png`. `bazel-toolchain` gives it to the compilation of asset catalogs |
| `resvg` | 0.50.0 | the SVG renderer, the `resvg` binary of the official darwin-arm64 release, for Apple Silicon alone. `bazel-toolchain` gives it to the compilation of asset catalogs. A project requires it with `system = false` |
| `7zip` | 25.01 | the `7zz` archiver of the official macOS release, which `metal-toolchain` unpacks its image with, mounting nothing |
| `metal-toolchain` | 27B47 | Apple's `metal` and `metallib`, unpacked from the exported toolchain image which `REVENANT_METAL_TOOLCHAIN_DMG` names and checked against the pinned checksum; nothing is downloaded. `bazel-toolchain` installs it when the variable is set |
| `air2es` | | the translator of a Metal render library into the GLSL ES 1.00 folder the Metal port loads, built for the build machine from `frameworks/Backports/src/air2es` |
| `ldid` | 2.1.5-procursus7+23.gaf86971 | the signer. Signing runs the binary of this package, never one found on `PATH` |
| `libplist` | | the plist library `ldid` and the emulator use |
| `iphoneos-sdk` | 26.2 (16.4 with `apple_sdk`) | the iOS SDK from theos/sdks, laid out as Xcode lays it out, with the `crt1` and `libgcc_s` files of iPhone OS 2 to iOS 6 and the library stubs of older releases |
| `rust` | nightly-2026-10-22 | the Rust toolchain of that nightly (rustc 1.101.0-nightly) with rust-src, installed for the host by rustup 1.29.2, whose installer is pinned by checksum. The `channel` config names it; it exports `REVENANT_RUST_BIN` and `REVENANT_RUST_CARGO_HOME` |
| `node` | 26.13.0 | the JavaScript runtime the build's JavaScript tools run under, the node binary of the official darwin-arm64 release; `react-native-codegen` runs its codegen with it |
| `bazel` | 9.2.0, 9.3.3 | the build tool of an application that ships its own Bazel graph, the bazel binary of the official darwin-arm64 release with its embedded JDK, with no `bazelisk`. Bazel is distributed under Apache-2.0, and the repository holds no code of it. The toolchain starts it with the startup options of `toolchain/modules/bazel.lua`: `--nohome_rc`, `--nosystem_rc` and `--output_user_root`, so no rc file of the machine takes part. A version the package does not list is added by an issue. A project requires it with `system = false`, so a `bazel` found on the machine is not taken |
| `rules-swift` | 2026.09.09 | rules_swift at the commit `dd10a2497a691237eb9716586acee1a9c4fe3e59` (Apache-2.0), with patches for what it gives no setting or hook for, each saying why in its header. `bazel-toolchain` gives it to Bazel with `--override_module` |
| `apple-support` | 2026.08.21 | apple_support at the commit `872de7149cfbcaaf854c7867e98b6d4798ba0d27` (Apache-2.0), with patches for what it gives no setting or hook for, each saying why in its header. `bazel-toolchain` gives it to Bazel with `--override_module` |
| `rules-apple` | 2026.09.14 | rules_apple at the commit `485016eb5b0948cc17307064e7977a6d68e94046` of the fork `ali-fareed/rules_apple` (Apache-2.0), patched and given to Bazel in the same way |

## Runtimes

| Package | Version | What it is |
| --- | --- | --- |
| `libcxx` | 23.1.1 | libc++ and libc++abi as a shared pair an application bundles, checked against devices from iPhone OS 2.2.1 to iOS 6.1.3 |
| `apple-compat` | | the shims for what an old release lacks, linked hidden into each image that calls them |
| `swift-runtime` | 6.4.0 | the Swift standard library, runtime, concurrency and overlays, built for the port's architecture and oldest release |
| `swift-embedded` | | Embedded Swift's `Swift` module and the Unicode tables it calls |

`swift-runtime` takes the configs below. `shared` installs under absolute install names for a Debian package; `library_evolution` builds the resilient runtime and is a different package; `recipe` is the digest of the recipe and its changes. There is no `backports` config: the overlays see the SDK's headers lowered by the `apple-ios` toolchain (`modules/apple/lowered.lua`), so a program that uses a Backports API links the library by `add_deps` against the plain runtime.

## Frameworks

The `frameworks/Backports` targets carry the Objective-C APIs later releases added. See [Backports](#backports). The other packages are frameworks written in this repository, each named for the framework it provides:

| Package | What it is |
| --- | --- |
| `combine` | Combine on OpenCombine with the patches of this repository, one module named `Combine` |
| `activitykit`, `appintents`, `createml`, `musickit`, `swift-data`, `swift-system`, `tipkit`, `widgetkit` | the other frameworks of the repository |
| `swift-crypto` | swift-crypto's `Crypto` module over BoringSSL, one dylib `libswiftCrypto.dylib`. Its arm64-only config `evolution` compiles the same sources as the module `CryptoKit` with library evolution, against the `swift-runtime` built with `library_evolution`, and installs `libswiftCryptoKit.dylib` and `CryptoKit.swiftmodule` instead (no `CryptoExtras`): the mangled names of an SDK's CryptoKit carry the module name, and its protocol requirements and enums are resilient, so a guest image compiled by the SDK's Swift binds to this module's names. The recipe makes the sources take their own implementation (`canImport(CryptoKit)` is false there), assembles BoringSSL's arm64 `gen/**-apple.S`, and defines the `__swift_FORCE_LOAD_$_swiftXPC` and `__swift_FORCE_LOAD_$_swift_Builtin_float` markers the SDK's modules autolink |
| `cryptokit` | the CryptoKit module of the iOS 26.2 SDK over `swift-crypto`, one dylib and one Swift module, built against `swift-runtime` and `swift-crypto`; the names it does not cover, the Secure Enclave among them, are listed in [the Backports README](../../../frameworks/Backports/README.md) |
| `realityfoundation`, `realitykit`, `spatial`, `cloudkit`, `weatherkit`, `network`, `uniformtypeidentifiers`, `iosurface` | the overlays of Apple's frameworks, one dylib and one Swift module each, built against `swift-runtime`; `iosurface` spells the IOSurface type as `IOSurfaceRef`, which the iOS 6 SDK declares, and `import IOSurface` resolves to it through `toolchain/modules/apple/backports.lua`; the first two overlay SceneKit, whose part below iOS 8 is not yet backported, and `network` is the Network framework's overlay, whose part below iOS 12 is not yet backported (its arm64-only config `evolution` builds just the path monitor, `NWPathMonitor` and the types it names, with swiftc and library evolution against the `swift-runtime` built with `library_evolution`, for the names a guest image compiled by the SDK's Swift binds to; connections and listeners are left out, because the arm64 Darwin overlay and the SDK's `_DarwinFoundation1` both define `POSIXErrorCode`, `errno` and `stderr`); the open gaps are listed in [the Backports README](../../../frameworks/Backports/README.md) |

SwiftUI, the coding library `RevenantCoding`, the CloudKit wrapper `RevenantCKWebAuth` and the CallKit tweak `revenant-callkit-screen` are targets of their components, not packages: their sources are ours, and the components' `xmake.lua` files define them. The `SwiftUI` target is installed for a port by a thin wrapper package of its own, `revenant@swiftui`. See [the architecture](../../explanation/architecture.md).

## Libraries and emulator

| Package | What it is |
| --- | --- |
| `box2d`, `ggml`, `lz4`, `lzfse`, `micro-ecc`, `monocypher`, `openssl`, `suitesparse-ordering`, `xz`, `zlib`, `zxing-cpp` | libraries a port links, each built for the target and carried into its program |
| `folly`, `glog`, `fmt`, `double-conversion`, `fast_float`, `boost` | the C++ dependencies React Native 0.86 pins, at its versions: folly's `RCT-Folly` subset with its flags, and the libraries it uses, each built for armv7 and linked against `libcxx`; `boost` is the headers React Native ships, beside the release archive `dynarmic` takes |
| `socketrocket` | the WebSocket client React Native 0.86 pins, as static `libSocketRocket` built with ARC for armv7, which names `CFNetwork` and `Security` as the frameworks it links |
| `yoga` | the flexbox layout engine React Native 0.86 ships, at its 0.86.3 release, as static `libyoga` built for armv7 and linked against `libcxx`, its headers under `include/yoga`; a port requires it as `revenant@yoga` |
| `react-native` | the headers of React Native 0.86.3, with no code compiled or linked: React's Objective-C headers flattened under `include/React` as CocoaPods exposes them, the `ReactCommon` tree under `include/` with its `<ReactCommon/...>` spellings as symlinks, and `jsi` under `include/jsi`; `yoga` is the `yoga` package's, and the generated Fabric and codegen headers are not in it. The iOS and C++ platform headers of `ReactCommon` are also placed under the paths they are included by, as CocoaPods' search path finds them, and the sub-pod headers `RCTDeprecation`, `RCTRequired`, `RCTTypeSafety` and `FBLazyVector` are flattened under their folder names. A port requires it as `revenant@react-native` |
| `libwebp` | libwebp 1.6.0, the WebP decoder, demuxer and muxer, as static `libwebp`, `libwebpdemux`, `libwebpmux` and `libsharpyuv` built for armv7 with CMake, its headers under `include/webp`; a port requires it as `revenant@libwebp` |
| `react-native-codegen` | the React Native 0.86.3 codegen as a host tool: the runner of the react-native npm package with `@react-native/codegen` and the 64 npm packages they load, pinned by the integrity of the Paseo app's lock. The `rn-codegen` rule runs it under `node` from a copy, so the installed tree is never written. A port requires it as `revenant@react-native-codegen` |
| `react-native-screens` | react-native-screens 4.26.2, the upstream source tree of its npm package, which the codegen of its Fabric components reads and the RNScreens module builds from. The `rnscreens` consumer test in `toolchain/tests/packages/` compiles its `ios` sources (without the gamma project, as CocoaPods builds it by default) and its common C++ subspec for armv7 iOS 6. Three assumptions stand in for the pod environment and are named here: the `UIKit/UIKit.h` prefix include, which makes Foundation visible to `RNSEnums.h`; folly's mobile defines with `-faligned-allocation`, as folly's package compiles; and the `RNSDefines.h` include path, since the 4.26.2 tarball keeps that header under `ios/utils/` and the consumer adds every non-gamma `ios/` directory. A port requires it as `revenant@react-native-screens` |
| `sdwebimage` | SDWebImage 5.21.7, the image loader and cache expo-image draws with, as static `libSDWebImage` built with ARC for armv7 from its `Core` and `Private` sources, its headers flattened under `include/SDWebImage`; it links the frameworks of its sources and needs `revenant@libwebp` only through `sdwebimage-webp`. A port requires it as `revenant@sdwebimage` |
| `sdwebimage-webp` | SDWebImageWebPCoder 0.14.6, the WebP coder SDWebImage decodes WebP with for expo-image, as static `libSDWebImageWebPCoder` built with ARC for armv7 against `sdwebimage` and `libwebp`, its headers flattened under `include/SDWebImageWebPCoder`; a port requires it as `revenant@sdwebimage-webp` |
| `zxingobjc` | ZXingObjC 3.6.4, the Objective-C port of ZXing that expo-camera reads PDF417 and one-dimensional codes with, as static `libZXingObjC` built with ARC for armv7 from its Core, OneD and PDF417 subspecs, its headers flattened under `include/ZXingObjC`; a consumer defines `ZXINGOBJC_USE_SUBSPECS`, `ZXINGOBJC_ONED` and `ZXINGOBJC_PDF417` as expo-camera's podspec does, since the umbrella header imports the other subspecs; a port requires it as `revenant@zxingobjc` |
| `emulator` | the emulator, which boots a firmware's userland on macOS arm64 |
| `emulator-guest` | the guest programs, `revenant-runner` and `revenant-sblaunch` |
| `firmware-tools` | `revenant-firmware`, which decrypts the FileVault root filesystems and the Apple Encrypted Archives of firmware |
| `swiftshader` | the CPU Vulkan driver OpenGL ES is drawn through in the emulator |

## Backports

The `frameworks/Backports` component builds one shared library per framework it backports. Each target is
named `<Name>Backports` and listed in `frameworks/Backports/xmake.lua`, with the frameworks it weakly imports
and the other Backports libraries it depends on. Each library installs under
`/usr/lib/revenant/org.revenant.backports/`.

Inside the project a target depends on a library with `add_deps`. The configure and build commands are in
[the component's README](../../../frameworks/Backports/README.md).

### Packaging

`./xmakew deb -P .` writes one package for them, `org.revenant.backports_<version>_iphoneos-arm.deb`: every Backports
library built for the configured architecture, installed under `/usr/lib/revenant/org.revenant.backports/`, and the Vision text
models under `/var/lib/revenant/tessdata/{fast,best}`. The FFmpeg HEVC decoder those libraries link is a package of its own,
`org.revenant.ffmpeg-hevc-<build>`, installed under `/usr/lib/revenant/org.revenant.ffmpeg-hevc-<build>/`, which the Backports
package names in `Depends` at its exact version; `./xmakew deb -P .` writes it beside the Backports package. Its documents are the
licences of the tessdata models and of the decoder, under `/usr/share/doc/org.revenant.backports/licenses/`.
The CI check of the package, `./xmakew l -P . toolchain/tools/deb_check.lua build <demo> org.revenant.backports`, accepts
exactly these files and no others, and refuses any other by name: the Backports libraries under
`/usr/lib/revenant/org.revenant.backports/`; the C++ runtime, `libc++.1.dylib` and `libc++abi.1.dylib`, both or neither;
the FFmpeg decoder is not carried: the package must depend on an `org.revenant.ffmpeg-hevc-*` package at its exact version, and
that package must carry `libavcodec.62.dylib` and `libavutil.60.dylib` under its own folder; the Vision text models
that `toolchain/modules/apple/vision_text.lua` lists, 28 language codes at each of the `fast` and `best` levels, under
`/var/lib/revenant/tessdata/{fast,best}`; and the two licences, `licenses/tessdata/LICENSE` and `licenses/ffmpeg-hevc/LICENSE.md`.
The sonames of the decoder are the ones of FFmpeg 8.1.2 and change with it, so a new FFmpeg changes that list in `deb_check.lua`.
It is signed with the `ldid` of an application of the project. Its version is the addon's release and a hash of the
libraries, the models and their dependencies, and its `Depends` names, at their exact versions, the shared packages (the
Swift runtime, libc++) that its libraries name. A target that links a Backports library depends on the package in its own
`Depends`, so an application built here or outside this repository requires that one package. What is measured on a device is in
[the backports loading note](../../explanation/backports-loading.md).

## Swift runtime notes

`swift-runtime` is built with the Objective-C floor of iOS 6.0. Its Swift classes mark themselves in the low bit of the `data` word, which iOS 6.0's Objective-C runtime masks off and iOS 5.1.1's does not, so older releases would follow a wild pointer. Embedded Swift registers nothing with Objective-C and is not bound by the floor.

Without `library_evolution` the runtime is compiled without resilient layouts. A resilient layout makes a client's class need `_objc_realizeClassFromSwift`, which only iOS 12 and later have, and the runtime stops with "class ... does not have a fragile layout" where it is missing. The `.swiftinterface` of these modules is not a stable contract, and `libswiftCore` carries a mark naming the build it is; a program links only against the build that compiled it.

With `library_evolution` the runtime is the one Apple builds, for programs an SDK's Swift compiled. Its arm64 install carries the overlays `ObjectiveC`, `Dispatch`, `CoreFoundation`, `CoreGraphics` and `Foundation`, compiled with library evolution too (fourteen dylibs in all), so an arm64 consumer that expects `libswiftFoundation` from this package finds this package's, and a module that imports Foundation names `-I <runtime>/lib/swift/iphoneos` before the SDK's. The arm64 and armv7 installs both carry the `library_evolution` build; only armv7 has the build without it. The one-line description of the `library_evolution` config in `packages/s/swift-runtime/xmake.lua` is shorter than this paragraph, which describes what the recipe installs.

## Recipe shapes

Each `packages/<letter>/<name>/` is one of three things:

- **An upstream.** Its `xmake.lua` names the source by `add_urls` and `add_versions`. Our changes are `patches/NNNN-name.patch`, applied in the order of their names. The build glue of an upstream without build files is in `port/` (`project.lua`, `config.h`, generated Lua, `.exp` lists). `port/` holds build files only; the sources a package builds are in its component's `src/`.
- **A thin wrapper.** It holds no sources. It includes one component's build and installs that component's targets. It is recognised by `@addon.revenant.apple.wrapper`, or by an `includes` of the component followed by `install`. The component's sources are the sources of the wrapper.
- **A file the user names.** An upstream that nothing may download for the user, such as Apple's Metal toolchain (`metal-toolchain`). The recipe installs from the file that the environment variable `REVENANT_METAL_TOOLCHAIN_DMG` names, accepts only the one checksum it pins, and is listed in `FROM_THE_USER` in `tools/layout.lua`.

A package with none of these shapes fails the layout check (`tools/layout.lua`), unless it is listed in `UNCONVERTED`. That list is the packages which have none of the shapes yet; it holds `webkit-engine` today. The check also fails a listed package that gains a url or becomes a thin wrapper, so the list shrinks as packages are converted.

`REACHING` in the same file lists the packages that reach into a component folder by a relative path (`swift-runtime` today). The check fails a reach that is not listed, and a listed package that no longer reaches.

## The build hash

A package's key is xmake's build hash. It holds the platform, the architecture, the configs and the toolchain names, and four terms that revenant's xmake patches add:

- **Sorting.** The strings of the hash are sorted by their bytes, not by the locale's collation (xmake patch `0025`, which is in `packages/x/xmake/patches/` and declares `Changes-build-output: yes`). The key is therefore the same under any locale, and `./xmakew` sets no `LC_COLLATE`. A recipe or a module of ours that sorts strings which are hashed or compared across machines uses `byteorder.sort` and `byteorder.keys` (`toolchain/modules/byteorder.lua`); `table.sort` with `<` compares by the locale.
- **The xmake patch set.** `xmakew` writes `share/xmake/revenant-patch-set` beside the binary. It is a digest of the xmake commit and of the patches that declare `Changes-build-output: yes` (patch `0020`). A binary without that file refuses to compute a build hash. Only patch `0025` is marked.
- **The addons a project pins** (patch `0022`). Each installed addon that the process pins adds `name@version`. An addon from a folder of the project has no version and adds nothing, and a process that pins nothing keeps its keys.
- **The package's patches** (patch `0021`). The sha256 of each patch the package applies at its version, in order, is part of the hash. A package without patches adds nothing. At the latest version the packages with patches are `boringssl`, `combine`, `dynarmic`, `farmdec`, `ffmpeg`, `ldid`, `openssl`, `rellume`, `swiftshader`, `webkit` and `xmake`; `iphoneos-sdk`'s patch applies to 16.4 only, and `llvm`, `swift`, `swift-runtime` and `libcxx` declare no patches.

The recipe digest (`port/digest.lua`) is a separate input for the large packages, described in [Build each package once](../../guides/machine.md#build-each-package-once).

## Sources and build folders

The source of a package is a pinned archive: `add_urls` with `add_versions(version, sha256)`, and `add_resources` for each further upstream. Two packages pin a git repository by commit instead: `webkit`, a partial checkout of the trees it names, and `xmake`, with its submodules. Either way xmake's cache folder for a build holds the source, and the folder goes with the build as described in [the package store](store.md#what-is-kept).

The recipe helpers in `toolchain/modules/package_recipes.lua` shape the folders:

- `own_cache(package)`, called from `on_source`, gives a request of the recipe a cache folder of its own. The folder is named by a hash of the platform, the architecture, the requested version, the configs and every file of the recipe's folder. `llvm`, `libcxx`, `swift-runtime` and `swift` call it, because they patch their sources. Requests that differ only in the version of a dependency share the folder, since the folder is named before the dependencies are resolved.
- Every other recipe works in the folder xmake gives it.
- `place_resource(package, name, folder)` moves the one folder of a resource's archive to `folder`, where a build looks for its source tree.
- `take_resource(package, name)` moves a resource into the build tree.
- `build_folder(package)` names a folder outside the unpacked source, `build_<buildhash>`, which xmake removes when the install succeeds. A failed install keeps it, and the next attempt of the same build works in it.

A recipe copies no source tree of its own. `swift-runtime` copies the `share/swift-source` of the installed compiler into its build tree, so that it can patch the copy; the copy goes with that tree. The policy `package.keeps_cache` keeps a package's cache folder after its install, and no recipe sets it.

Two builds of one build hash never run at once: xmake holds `<installdir>.lock` from the download through the install. Builds of one version with different hashes run at once when they use their own folders, which the `own_cache` and `build_folder` helpers give them.

## Strict dependencies

A dependency with the policy `package.strict_compatibility` (the libraries of this repository set it) makes its dependents be installed again when it changes. The hash of a dependent therefore holds, for each strict library dependency, the configurations that differ from their declared defaults, and the term that dependency has itself, so a difference reaches every dependent above it.

These configurations do not count:

- a configuration the dependent sets for the dependency in its own `add_deps`, which its recipe and its own configuration already stand for;
- a configuration that xmake hands down from the dependent: `runtimes` and `pic` to a dependency that is not shared, and `lto` and `asan`. A configuration of the same name and value as the dependent's own counts, since it is the project's choice;
- a configuration with no declared default, such as `apple_sdk`. It differs from nothing, so it is not in the term.

A boolean configuration declared with `images_only = true` matters only to what links an image or records where the dependency is. Such a configuration is in the hash of a dependent only when the dependent is a binary, has the configuration `shared`, or declares the policy `package.links_dependencies`. The declaration is made by `libcxx`'s `packaged`. Five packages declare `package.links_dependencies`: `boringssl`, `swift-runtime`, `webkit-engine`, `tesseract` and `zxing-cpp`. Every other dependent keeps one key under both values.

The two declarations change no build output, so the recipe digest (`toolchain/modules/digest.lua`) leaves them out, as it leaves out comments. A package whose dependencies are built as it asks keeps the key it had, and its patch declares `Changes-build-output: no`.

The patch fails the install of a package that installs an image which loads a library of a dependency with an `images_only` configuration, when the package declares nothing.

Limits, which are not implemented:

- A recipe that records a dependency's path in a file, and links no image, must declare `package.links_dependencies` itself. Nothing checks it, and without it the two configurations share its folder.
- A recipe that reads `package:buildhash()`, `package:installdir()` or `package:manifest_load()` in `on_load` sees the value without the strict-dependency term. `swift-runtime` takes its link mark in `on_load`, so a runtime built against a `libcxx` other than the one it asks for can carry the mark of the plain one.
- Two projects that name different iPhoneOS SDKs share the keys of what depends on `apple-compat`, since `apple_sdk` has no default. A machine builds with one SDK today.

The tests are `toolchain/tests/addon/dependency_keys_test.lua` (keys of the dependents that differ and that do not), `digest_test.lua` (the declarations leave the digest alone) and `dependency_images_test.lua` (the five keys of `libcxx`'s two values differ, and the static libraries share one key).
