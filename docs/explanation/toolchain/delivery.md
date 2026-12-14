# How the toolchain is delivered

The toolchain reaches an application's build in two forms, one for each build system that takes an old iOS target:

- a **Swift SDK bundle** for SwiftPM;
- a **Bazel toolchain repository** for Bazel, with the rule sets patched for iOS 6.

Both are written on the machine that uses them, from the packages installed there. Neither is published, because both hold Apple's SDK. Every upstream tool, rule set and host toolchain is pinned to an exact version; the packages are listed in [packages](../../reference/toolchain/packages.md).

The first target is `armv7-apple-ios6.0`, with the platform `ios_armv7`. The repository delivers no Xcode toolchain and no developer directory. Why Xcode's tools are not used is in [the design](design.md).

## SwiftPM: a Swift SDK bundle

`xmake swift-sdk` writes an `.artifactbundle` in the format of [SE-0387](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0387-cross-compilation-destinations.md), the format the Linux, Android and WebAssembly SDKs use:

- `swift-sdk.json` names the SDK root and the Swift resource directory of `armv7-apple-ios6.0`. The Swift runtime, libc++ and libc++abi are linked dynamically, from the `swift-runtime` and `libcxx` packages' folders under `/private/var/revenant/lib/`; the product carries none of them.
- `toolset.json` names the compilers and the linker of the installed packages, and gives the flags the addon gives the target: the lowered overlay and emulated TLS. It links the packages that `xmake swift-sdk --packages` names, which the writing project requires, by their install names under `/private/var/revenant/lib/`, so the phone must have them installed. It names the Swift runtime after the Backports and before the system frameworks, because the SDK's `Foundation.tbd` declares Swift symbols that iOS 6 does not have. Its `-target` comes after the one SwiftPM derives from the manifest, so the toolset's flags are the ones that count.
- The bundle sets the deployment target and no availability version. The toolchain that builds the application passes the availability version as `-availability-target-version` to Swift and `-mavailability-target-version` to clang; the bundle does not.

The host builds with the swift.org toolchain of the version of revenant's compiler, which cross compilation requires:

    swift sdk install DIRECTORY/revenant-ios.artifactbundle
    swift build --swift-sdk revenant-ios --build-system native

The default build system, swift-build, is not used: it does not take the armv7 target. `native` is marked deprecated in the pinned SwiftPM, so a SwiftPM that removes it breaks this path. A Swift package built this way yields libraries and executables, not an installable application.

## Availability version

An application declares its real minimum (`apple_minimum`), and both of its slices are checked against it: the application's code and the SDK's headers see the APIs of that release, with ordinary `#available` checks above it. Clang takes it as `-mavailability-target-version=<minimum>` and Swift as `-availability-target-version <minimum>`. The deployment target stays per slice: arm64 at the minimum, `arm64-apple-ios<minimum>`, and armv7 at `armv7-apple-ios6.0`, the loader format of iOS 6 that revenant's armv7 devices run.

An application that declares a minimum above the revenant version (the SDK, 26.2 today) is built as arm64 only: the armv7 slice is not built, and the build says so. The application's `Info.plist` gets `MinimumOSVersion` set to its real minimum, and `UIRequiredDeviceCapabilities` naming the one slice it carries; a universal application has none.

## Bazel: a toolchain repository

`xmake bazel-toolchain` writes into a folder outside the application's checkout a Bazel repository and an rc file, `revenant.bazelrc`. The keys and the layout are in [commands](../../reference/toolchain/commands.md#bazel-toolchain).

- The repository holds the `ios_armv7` platform and the C, Objective-C and Swift toolchains for `armv7-apple-ios6.0`. Their Starlark is in `toolchain/src/bazel/` and names no path: the task writes the paths of the installed packages into a generated file of the repository. Bazel takes a toolchain only as Starlark, so these files are the one exception to the Lua-only rule of the toolchain's own code.
- The Lua tools that the actions run are copied into the repository, so an action reads no checkout of revenant.
- The rc file's keys, all under `common:revenant`, inject the repository, put its toolchains ahead of those the workspace registers, override the modules with the patched rule sets, select the platform and give `--ios_multi_cpus=armv7`. They also switch off Bazel's own detection of the C++ and Apple toolchains, and add the import check as an aspect.

Bazel is the `revenant@bazel` package, run with `--nohome_rc` and `--nosystem_rc` ([startup options](../../reference/toolchain/packages.md#build-tools)), so no rc file of the machine takes part. Its output root is `WORKSPACE.out`, a folder beside the workspace, so the outputs go with the worktree. The workspace's own `.bazelrc` is read as the application ships it.

### Why Bazel takes no Xcode

Toolchains from this repository need no Xcode at analysis. Xcode's default configuration does: rules_swift's `system_sdk` runs `xcode-locator`, and the `configure_xcode` tags count only in the root module. So the rc file names an empty Xcode configuration (`--xcode_version_config`) and the SDK version of the iphoneos-sdk package (`--ios_sdk_version`). apple_support is patched to name no SDK version in a build with no Xcode, so no action environment holds `DEVELOPER_DIR`, `XCODE_VERSION_OVERRIDE` or `APPLE_SDK_VERSION_OVERRIDE`, and no action calls `xcrun`.

The tools of the execution platform, such as rules_swift's worker, are built with the host's own developer tools and macOS SDK; their paths are resolved once when the repository is written. The actions for `armv7-apple-ios6.0` use the installed packages alone. The macOS tools that rules_apple calls (`plutil`, `bash`, `zip`, `unzip`, `ditto`) are the machine's, found by name or in `/bin` and `/usr/bin`, and none of them is Xcode's.

### Patches of the rule sets

apple_support, rules_apple and rules_swift are packages at the commit the application pins, with revenant's patches, unpacked outside the application's checkout. A patch exists only where upstream has no setting or hook for what iOS 6 needs.

- apple_support: the `ios_armv7` platform and its CPU cases in the C toolchain configuration; no SDK version named in a build with no Xcode.
- rules_apple: the armv7 transition; the environment `Info.plist` taken from the iphoneos-sdk package; a bundle with no provisioning profile; and each step that calls an Xcode tool given a command instead: the Swift runtime copy, signing, the thinning and bitcode stripping of imported frameworks, the asset catalog, PNG files and Metal. An imported framework is left unsigned for the bundle's own signing.
- rules_swift: the runtime link flags taken from `linkopts`, and a worker that runs a tool named by an absolute path without `xcrun`.

## Actions

The steps the rule sets call for iOS 6 are tools of the toolchain, named for what they do. Each runs a Lua tool through xmake; there is no shell wrapper.

- Asset catalogs become loose files, because iOS 6 has no compiled catalog. PNG files are copied; PDF pages and other bitmaps are drawn through the host's CoreGraphics; SVG files go through the pinned `resvg` package.
- Metal is compiled by Apple's `metal` and `metallib` from the `revenant@metal-toolchain` package, which downloads nothing and takes a toolchain image the user exports from Xcode. `air2es` translates the result into what the Metal backport runs.
- Signing is done with the `ldid` package in place of `codesign`: each library and framework of `Frameworks/`, then the executable. There is no identity and no provisioning profile.

The output of `bazel build` is what gets installed: nothing runs after Bazel. The import check is a validation action of the link itself.

### The check of the imports

The validation action `CheckImports` checks each linked image, and each image of an application's bundle, against the libraries of iOS 6.1.3, as `xmake build` does. A strong import that nothing resolves fails the build and names the image and the symbols. A weak import that would be NULL on the phone is a warning, because the code reaches it only behind a test for it. The libraries come from the `iphoneos-firmware` package of the release, which configuring the project installs.

### Swift symbols the system frameworks also export

A framework of the SDK declares Swift symbols, such as `Data` and the bridges of `String` in `Foundation.tbd`, which on iOS 6 are in a Swift runtime library the application carries. ld64 takes a symbol from the first library of its line that exports it, so those symbols would bind to the system framework. Apple's own `$ld$previous$` markers move a symbol only from iOS 7.0 on, so they do not cover this case.

The addon therefore writes framework stubs beside its flat-class ones. They come from the exports of the installed `swift-runtime` libraries and of the SDK's `.tbd` files, with no list of names. A symbol that both a framework of the SDK and a runtime library export is moved to that library, for each release from the one the library is built for up to the release at which Apple's marker moves it, or up to iOS 12.2 when there is none. The stubs reach every link through the target's flags, so xmake targets, Bazel targets and the Swift SDK bundle take them alike. `toolchain/modules/revenant/apple/overlay_stubs.lua` is the generator.

The suites that check each part of this are listed in [the toolchain's tests](../../reference/toolchain/tests.md).
