# 0023: revenant ships as a Swift SDK, and as an Xcode toolchain and SDK

Status: accepted; the Bazel part, the acceptance test and issues 8 to 13 are superseded by
[0025](0025-bazel-toolchain-repository.md)

## Context

An application must build for iOS 6 with its own, unchanged build system. Three build systems are in scope:
SwiftPM, Xcode and Bazel. revenant already has the parts to put behind them, as packages and in the addon.

The stock tools do not target iOS 6. swift-driver rejects an iOS deployment target below 7.0 in
[DarwinToolchain.swift](https://github.com/swiftlang/swift-driver/blob/release/6.4.0/Sources/SwiftDriver/Toolchains/DarwinToolchain.swift),
which revenant patches. So every delivery carries revenant's own compiler.

[theos](https://github.com/theos/theos) builds armv7 programs, Swift included, with its own Makefiles. It is not one
of the three build systems, so it does not answer this.

## Decision

The first target is `armv7-apple-ios6.0`. Another triple is another entry of the same artifacts, added by an issue
that tests it.

There are two deliveries: a Swift SDK bundle for SwiftPM, and one Xcode toolchain with an SDK for both Xcode and
Bazel. xmake makes them from the package store, on the machine that uses them. Neither is published: they hold
Apple's SDK. Both are made of the packages `llvm`, `ld64`, `swift`, `swift-runtime`, `libcxx`, `backports` and
`iphoneos-sdk`, and the lowered SDK overlay (`toolchain/modules/apple/lowered.lua`). Every upstream tool, rule set
and host toolchain is pinned to an exact version.

### SwiftPM: a Swift SDK bundle

The xmake task `swift-sdk`, in `toolchain/plugins/swift-sdk/`, writes an `.artifactbundle` in the format of
[SE-0387](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0387-cross-compilation-destinations.md),
the format of the [Linux](https://github.com/swiftlang/swift-sdk-generator),
[Android](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html) and
[WebAssembly](https://www.swift.org/documentation/articles/wasm-getting-started.html) SDKs:

- `swift-sdk.json` names the SDK root and the Swift resource directory of `armv7-apple-ios6.0`. The Swift runtime,
  libc++ and libc++abi are linked dynamically, as the addon links them by default, and whoever packages the product
  puts their dylibs into it.
- [`toolset.json`](https://github.com/swiftlang/swift-package-manager/blob/release/6.4.0/Sources/PackageModel/Toolset.swift)
  names revenant's compilers and linker (`rootPath` is where SwiftPM looks for `swiftc`) and gives the flags the
  addon gives: the lowered overlay and emulated TLS. It links the backport packages that the project writing the bundle
  requires, by their install names under `/usr/lib/revenant/`, which the phone must have installed. The bundle names
  the copies of the runtime it links against after the Backports and before the system frameworks. It also gives
  `-target armv7-apple-ios6.0`: for Apple platforms
  [SwiftPM takes the version from the manifest](https://github.com/swiftlang/swift-package-manager/blob/release/6.4.0/Sources/Build/BuildPlan/BuildPlan.swift),
  and the toolset's flags come after it.
- The application availability floor is the minimum the application's manifest declares, so it is given on the
  command line (`-Xswiftc` and `-Xfrontend`). The bundle sets none.

The user installs it with `swift sdk install` and runs `swift build --swift-sdk <id> --build-system native`, with
the swift.org toolchain of the version of revenant's compiler as the host, which cross compilation
[requires](https://www.swift.org/documentation/articles/static-linux-getting-started.html). The default build
system, [swift-build](https://github.com/swiftlang/swift-build), cannot be used: it refuses armv7, as below.

The test is a fixture package declaring a current iOS: the suite installs the bundle in a scratch directory, builds
it and reads the architecture and minimum version of the product; a device suite runs the product.

### Xcode and Bazel: a toolchain and a developer directory

The xmake task `xcode-toolchain`, in `toolchain/plugins/xcode-toolchain/`, writes:

- an `.xctoolchain`: `clang`, `swiftc` and `ld` in `usr/bin`, the Swift resources, the runtime and `libarclite`.
  Its identifier is what the standard `TOOLCHAINS` variable
  [selects](https://www.swift.org/install/macos/package_installer/);
- a developer directory: a view of the installed Xcode, made of links, that holds the toolchain and revenant's
  iPhoneOS SDK. `xcrun` and `xcodebuild` take it from the standard `DEVELOPER_DIR` variable; Bazel takes it from
  `--xcode_version`, as below. The installed Xcode is not modified.

An SDK is needed beside the toolchain because `TOOLCHAINS` selects tools only: Bazel asks `xcrun` for the SDK of
[its developer directory](https://github.com/bazelbuild/bazel/blob/9.2.0/src/main/java/com/google/devtools/build/lib/exec/local/XcodeLocalEnvProvider.java).

### Xcode

`xcodebuild` takes both through `TOOLCHAINS` and `DEVELOPER_DIR`. One refusal is expected to remain, and it is in
Xcode itself, not in the toolchain or the SDK. The build system's
[armv7 specification](https://github.com/swiftlang/swift-build/blob/release/6.4.0/Sources/SWBApplePlatform/Specs/iOSDevice.xcspec),
the same in Xcode 27.2, marks the architecture a deprecation error, and
[Settings.swift](https://github.com/swiftlang/swift-build/blob/release/6.4.0/Sources/SWBCore/Settings/Settings.swift)
then removes it from `ARCHS` with:

> The armv7 architecture is deprecated. You should update your ARCHS build setting to remove the armv7 architecture.

The same file checks the deployment target against the range of the SDK and platform. The
[internal diagnostic settings](https://github.com/swiftlang/swift-build/blob/release/6.4.0/Sources/SWBCore/Specs/CoreBuildSystem.xcspec)
that turn these into non-errors are not used: they silence a check and leave its cause. An issue runs `xcodebuild`
with both variables and records what it refuses. Removing a refusal needs a new decision; the candidate is a patched
swift-build, which `xcodebuild`
[can be pointed at](https://github.com/swiftlang/swift-build/blob/release/6.4.0/Plugins/run-xcodebuild/run-xcodebuild.swift).

### Bazel

revenant defines no Bazel toolchain and ships no Bazel module. The rule sets already take an Xcode toolchain:

- apple_support's compiler wrapper
  [finds `clang` with `xcrun --toolchain $TOOLCHAINS`](https://github.com/bazelbuild/apple_support/blob/872de7149cfbcaaf854c7867e98b6d4798ba0d27/crosstool/wrapped_clang.cc);
- rules_swift's
  [`xcode_swift_toolchain`](https://github.com/bazelbuild/rules_swift/blob/dd10a2497a691237eb9716586acee1a9c4fe3e59/swift/toolchains/xcode_swift_toolchain.bzl)
  honours `TOOLCHAINS`. rules_swift also makes a toolchain from an SE-0387 bundle, but
  [only for Android and WebAssembly](https://github.com/bazelbuild/rules_swift/blob/dd10a2497a691237eb9716586acee1a9c4fe3e59/swift/internal/extensions/swift_sdks.bzl).

Bazel does not take the developer directory from `--action_env=DEVELOPER_DIR`: with it, Bazel
[asks `xcrun` for the SDK with an empty environment](https://github.com/bazelbuild/bazel/blob/9.2.0/src/main/java/com/google/devtools/build/lib/exec/local/XcodeLocalEnvProvider.java),
so `SDKROOT` is that of the machine's selected Xcode. The upstream way is a path given as `--xcode_version=<dir>`,
which [Bazel added](https://github.com/bazelbuild/bazel/commit/d2e8c82570). Bazel 9.2.0 still has its part of that
change; the version configuration, which the change also touched, has since moved to apple_support without it.

Two upstream rule sets lack what this needs. Each is a package: the commit the application pins, with patches,
unpacked outside the application's checkout.

- apple_support has no iOS armv7. A patch adds `ios_armv7` to
  [`APPLE_PLATFORMS_CONSTRAINTS` and `CPU_TO_DEFAULT_PLATFORM_NAME`](https://github.com/bazelbuild/apple_support/blob/872de7149cfbcaaf854c7867e98b6d4798ba0d27/configs/platforms.bzl)
  and to the CPU cases of the C toolchain configuration. The platform, the C toolchain and the Swift toolchain are
  generated from these.
- apple_support's
  [`xcode_config`](https://github.com/bazelbuild/apple_support/blob/872de7149cfbcaaf854c7867e98b6d4798ba0d27/xcode/xcode_config.bzl)
  refuses a path. A patch ports that part of the Bazel commit.
- A path is not a version number, and some rules compare the version with one. apple_support
  [already reads a path as the newest Xcode](https://github.com/bazelbuild/apple_support/blob/872de7149cfbcaaf854c7867e98b6d4798ba0d27/lib/xcode_support.bzl),
  and so does rules_swift, which therefore needs no patch. The comparisons of apple_support's C toolchain
  configuration and of rules_apple do not; the patches make them read it the same way.
- rules_apple also [sets the deployment target](https://github.com/ali-fareed/rules_apple/blob/485016eb5b0948cc17307064e7977a6d68e94046/apple/internal/transition_support.bzl)
  from each rule's `minimum_os_version`. A patch adds a setting that sets the deployment target; the declared
  minimum stays the availability floor.

The patches are the only Starlark revenant keeps. An upstream still builds with its own means
([0005](0005-lua-only.md), [0013](0013-upstream-builds-keep-their-python.md)), and revenant's tool is Lua.

The application's workspace is not edited. The same task writes an rc file, passed with `--bazelrc`:

- `common --override_module=apple_support=…` and the same for rules_apple, so that `query` and `build` resolve
  the same modules. They take the place of the workspace's own overrides;
- `--ios_multi_cpus=armv7`. rules_apple's transition derives `--platforms` from it, through the
  `ios_armv7_platform` flag of apple_support, and overwrites any `--platforms` given, so the file gives none;
- `--xcode_version=<dir>`, the developer directory, and `--action_env=TOOLCHAINS=<id>`;
- the deployment target setting, and the compiler and linker flags the addon gives.

Xcode on the host still supplies the tools the rules call for resources. rules_apple, not `swift build`, is what
makes an `.app`.

### The acceptance test

A device suite builds an application with its own Bazel graph and launches it. It calls `bazel build` itself, not
the application's build script: Telegram's script
[passes `--ios_multi_cpus=arm64` on the command line](https://github.com/TelegramMessenger/Telegram-iOS/blob/24638bc69bd083981b178dd1e7f921eebbf7fc46/build-system/Make/Make.py),
which wins over an rc file.

The suite's configuration gives:

- the workspace and the target;
- the Bazel version the application pins; for Telegram, as read from its `versions.json`;
- the directory of any repository the application generates for itself;
- a file of the application's own Bazel arguments.

For Telegram the generated repository is `build_configuration`. Its script's `query` command writes it without
building, but only when given `--configurationPath` and a source of code signing (`--codesigningInformationPath`, a
git repository or `--xcodeManagedCodesigning`), and it exits with status 1 if the profiles carry no
`aps-environment`. It runs in a copy of the checkout outside revenant, and the suite passes the result with
`--override_module=build_configuration=<dir>`.

The arguments are not reassembled from the script by hand, which would port an upstream's script: they are the line
the script prints before it calls Bazel, or else other output of the script itself. The suite passes its own
`--ios_multi_cpus=armv7` and `--xcode_version` after them, so the last value wins. It fails naming what is missing,
so no application code or name enters the repository.

This replaces one clause of [0009](0009-app-under-test.md): the build driver is no longer an overlay outside the
repository but revenant's generic task and suite. The application's source stays outside, read-only, as 0009 says.
When the suite passes, the out-of-repository driver is retired.

### Components

The components are those of [0001](0001-three-layers.md), which `COMPONENTS` in `tools/layout.lua` lists. An
issue belongs to one component and carries its label; one worker works in one component at a time. Work that spans
two is two issues. This is not the project's `component` configuration option, which picks a framework build.

| Label | Paths | Tests (`./xmakew test -P .`) |
|---|---|---|
| `component:toolchain` | `toolchain/`, `packages/`, `addons/`, `neon/` | `toolchain_*`, `codegen`, `libsql`, `packages`, `bench`, `neon_*` |
| `component:frameworks` | `frameworks/` | `backports*` and the other targets of `frameworks/Backports/xmake.lua`, `swift_backports_tests`, `Combine*`, `SwiftUI*`, `frameworks/ReactNative/tests` |
| `component:emulator` | `emulator/` | `emulator_*` |
| `component:recompiler` | `recompiler/` | `recompiler_corpus`, `recompiler_device` |
| `component:agent-skills` | `agent-skills/` | the `repository/*` suites |

`packages/` and `addons/` are the package layer of 0001, not a component; for labels they go to toolchain, the thin
wrappers of other components included.

`tools/`, `docs/`, the root `xmake.lua` and the `repository/*` suites are no component. They change in the issue of
the component they serve; an issue that serves none carries no component label.

Both deliveries belong to the toolchain component and are tested in `toolchain/tests/`.

## Consequences

- `--build-system native` is [marked deprecated](https://github.com/swiftlang/swift-package-manager/blob/release/6.4.0/Sources/SPMBuildCore/BuildSystem/BuildSystem.swift).
  The pinned version has it; an upgrade that removes it needs a new decision.
- A Swift package builds libraries and executables, not an installable application.
- An unchanged build that makes `-Wunguarded-availability` an error fails on its own declarations at the 6.0
  deployment target. The fix is the floor in clang, never a weaker warning: revenant's clang takes
  `-fapplication-availability-floor=<version>`, which checks declarations outside system headers against that
  version. Neither delivery passes it yet.
- With a path as the Xcode version, a rule that reads the build number out of the version fails: rules_apple's App
  Intents processing does. The test application declares none through it.
- The rule set patches follow the commits the application pins; a new pin means a new recipe version.
- Read from sources and specifications, not yet run: that `xcrun` and `xcodebuild` accept the developer directory;
  Xcode's refusals; that no rule needs the SDK version a path does not carry; and that the resource tools of the host
  Xcode accept a minimum of 6.0. An issue below proves each part, and a part that fails gets a new decision.

## Enforced by

`swift_sdk_test`, in `toolchain/tests/addon/`, holds the Swift SDK bundle, and `availability_floor_test` the floor of
clang. Each other suite above arrives with its issue.

## Not enforced

One worker per component. That neither delivery is published.

## Issues, in order

1. `swift build` links a C and Swift package for armv7 iOS 6 with a revenant Swift SDK bundle
2. A program built with the Swift SDK bundle runs on iOS 6
3. The Swift SDK bundle links the Backports into a package that uses a backported system API
4. Clang checks declarations outside system headers against the application availability floor
5. `xcrun` finds the revenant `.xctoolchain` through `TOOLCHAINS` and its compilers build armv7 iOS 6
6. `xcrun` and `xcodebuild` accept the revenant developer directory and find its iOS 6 SDK
7. A test records what `xcodebuild` refuses when building armv7 iOS 6 with the revenant toolchain and SDK
8. Bazel actions get the SDK of the revenant developer directory given as `--xcode_version=<dir>`
9. Bazel builds a C and Objective-C library for armv7 iOS 6 through apple_support with the revenant toolchain
10. Bazel builds a Swift library for armv7 iOS 6 through rules_swift with the revenant toolchain
11. rules_apple builds an armv7 iOS 6 application from an unchanged workspace
12. The acceptance suite builds the test application from unchanged sources and launches it on iOS 6
13. The acceptance suite replaces the out-of-repository build driver

All are `component:toolchain`. A missing backport that one of them finds is its own `component:frameworks` issue.
