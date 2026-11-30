# 0023: revenant ships as a Swift SDK and as Bazel toolchains

Status: accepted

## Context

An application must build for iOS 6 with its own, unchanged build system. Three build systems are in scope:
SwiftPM, Xcode and Bazel. Each has its own format for a cross toolchain, and revenant already has the parts to
put behind them: the patched `swift` compiler, `ld64`, `llvm`, `libcxx`, `swift-runtime`, the Backports, the
SDK with its armv7 stubs, and the lowered SDK overlay (`toolchain/modules/apple/lowered.lua`).

The stock tools do not target iOS 6. swift-driver rejects an iOS deployment target below 7.0 in
[DarwinToolchain.swift](https://github.com/swiftlang/swift-driver/blob/release/6.4.0/Sources/SwiftDriver/Toolchains/DarwinToolchain.swift),
which revenant patches. So every delivery carries revenant's own compiler.

## Decision

The first target is `armv7-apple-ios6.0`. Another triple is another entry of the same artifact, added by an
issue that tests it.

Both deliveries are made by xmake from the package store, on the machine that uses them. Neither is published:
they hold Apple's SDK. Every upstream tool, rule set and host toolchain is pinned to an exact version.

### SwiftPM: a Swift SDK bundle

The artifact is a `.artifactbundle` in the format of
[SE-0387](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0387-cross-compilation-destinations.md),
the format of the [Linux](https://github.com/swiftlang/swift-sdk-generator),
[Android](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html) and
[WebAssembly](https://www.swift.org/documentation/articles/wasm-getting-started.html) SDKs:

- `swift-sdk.json` names the SDK root and the Swift resource directory of `armv7-apple-ios6.0`. The static Swift
  runtime and libc++ are linked into the program.
- [`toolset.json`](https://github.com/swiftlang/swift-package-manager/blob/release/6.4.0/Sources/PackageModel/Toolset.swift)
  names revenant's compilers and linker (`rootPath` is where SwiftPM looks for `swiftc`) and gives the flags the
  addon gives today: the lowered overlay, emulated TLS, the Backports to link. It also gives
  `-target armv7-apple-ios6.0`: for Apple platforms
  [SwiftPM takes the version from the manifest](https://github.com/swiftlang/swift-package-manager/blob/release/6.4.0/Sources/Build/BuildPlan/BuildPlan.swift),
  and the toolset's flags come after it.
- The application availability floor is the minimum the application's manifest declares, so it is given on the
  command line (`-Xswiftc` and `-Xfrontend`). The bundle sets none.

The user installs it with `swift sdk install` and runs `swift build --swift-sdk <id> --build-system native`, with
the swift.org toolchain of the version of revenant's compiler as the host, which cross compilation
[requires](https://www.swift.org/documentation/articles/static-linux-getting-started.html). The default build
system, [swift-build](https://github.com/swiftlang/swift-build), cannot be used: it treats an Apple iOS triple as
the `iphoneos` platform, whose
[armv7 specification](https://github.com/swiftlang/swift-build/blob/release/6.4.0/Sources/SWBApplePlatform/Specs/iOSDevice.xcspec)
makes the architecture a deprecation error.

The test is a fixture package declaring a current iOS: the suite installs the bundle in a scratch directory,
builds it and reads the architecture and minimum version of the product; a device suite runs the product.

### Xcode: not supported

revenant ships no `.xctoolchain` and no SDK for Xcode. Xcode takes a
[custom toolchain](https://www.swift.org/install/macos/package_installer/), but the compiler is not what refuses:

- Xcode [supports deployment targets from iOS 15](https://developer.apple.com/support/xcode/), and its build
  system makes a target outside the platform's range an error.
- armv7 is dropped from `ARCHS` with an error
  ([Settings.swift](https://github.com/swiftlang/swift-build/blob/release/6.4.0/Sources/SWBCore/Settings/Settings.swift)).

Both can be turned into non-errors only by
[internal diagnostic settings](https://github.com/swiftlang/swift-build/blob/release/6.4.0/Sources/SWBCore/Specs/CoreBuildSystem.xcspec),
which silences the check instead of removing its cause. What is chosen instead: code builds as a Swift package
with the bundle, or through Bazel. An Xcode project that is neither is not covered.

### Bazel: registered toolchains

The artifact is a Bazel module in `toolchain/src/bazel/`: an `ios` armv7 platform and C and Swift
[toolchains](https://bazel.build/extending/toolchains) for it, the Swift one on rules_swift's
[`swift_toolchain`](https://github.com/bazelbuild/rules_swift/blob/master/swift/toolchains/swift_toolchain.bzl),
as its [standalone toolchains](https://github.com/bazelbuild/rules_swift/blob/master/swift/internal/extensions/toolchains.bzl)
for other targets are. Toolchains registered this way are the usual shape of a cross target
([hermetic_cc_toolchain](https://github.com/uber/hermetic_cc_toolchain) is one example).

The application's workspace is not edited. xmake writes an rc file, passed with `--bazelrc`, that adds the module,
selects the platform with `--platforms` and the toolchains with `--extra_toolchains`, and replaces rule sets with
[`--override_module`](https://bazel.build/reference/command-line-reference). Two rule sets need patches, kept in
revenant against the upstream commit the application pins, applied to a copy outside its checkout:

- [apple_support](https://github.com/bazelbuild/apple_support/blob/master/configs/platforms.bzl) has no iOS armv7
  platform.
- [rules_apple](https://github.com/bazelbuild/rules_apple) takes the deployment target from each rule's
  `minimum_os_version`, which no flag overrides. The patch adds a setting that sets the deployment target; the
  declared minimum stays the availability floor.

Xcode on the host still supplies the tools the rules call for resources. rules_apple, not `swift build`, is what
makes an `.app`.

The acceptance test is a device suite that builds an application with its own Bazel graph and launches it. The
workspace and the target are given by configuration and the suite fails naming what is missing, so no application
code or name enters the repository. This replaces one clause of
[0009](0009-app-under-test.md): the build driver is no longer an overlay outside the repository but this
generic module. The application's source stays outside, read-only, as 0009 says. When the suite passes, the
out-of-repository driver is retired.

### Components

One repository, four components. An issue belongs to one component and carries its label; one worker works in
one component at a time. Work that spans two is two issues.

| Label | Paths | Tests (`./xmakew test -P .`) |
|---|---|---|
| `component:toolchain` | `toolchain/`, `packages/`, `addons/`, `neon/` | `'toolchain_*/*'` |
| `component:frameworks` | `frameworks/`, the recipes in `packages/` that wrap it | targets of `frameworks/*/xmake.lua` |
| `component:emulator` | `emulator/` | `'emulator_*/*'` |
| `component:recompiler` | `recompiler/` | `'recompiler_corpus/*'` |

The Swift SDK writer is a task in `toolchain/plugins/swift-sdk/`; its sources and the Bazel module are under
`toolchain/src/`. Both consumers are tested in `toolchain/tests/`.

## Consequences

- `--build-system native` is [marked deprecated](https://github.com/swiftlang/swift-package-manager/blob/release/6.4.0/Sources/SPMBuildCore/BuildSystem/BuildSystem.swift).
  The pinned version has it; an upgrade that removes it needs a new decision.
- A Swift package builds libraries and executables, not an installable application.
- Clang has no availability floor: an unchanged build that makes `-Wunguarded-availability` an error fails on its
  own declarations. The fix is the floor in clang, never a weaker warning.
- Read from sources and specifications, not yet run: that the toolset's `-target` and `rootPath` win in a Swift
  SDK build, Xcode's refusals, and that the resource tools of the host Xcode accept a minimum of 6.0. The first
  issue of each consumer proves its part, and a part that fails gets a new decision.

## Enforced by

Nothing yet. Each consumer's suite above arrives with its issue.

## Not enforced

One worker per component. That neither delivery is published.

## Issues, in order

1. `swift build` links a C and Swift package for armv7 iOS 6 with a revenant Swift SDK bundle
2. A program built with the Swift SDK bundle runs on iOS 6
3. A Swift package that uses a backported system API builds unchanged and runs on iOS 6
4. Clang checks declarations outside system headers against the application availability floor
5. Bazel builds a C and Objective-C library for armv7 iOS 6 with a registered revenant toolchain
6. Bazel builds a Swift library for armv7 iOS 6 with a registered revenant Swift toolchain
7. rules_apple builds an armv7 iOS 6 application from an unchanged workspace
8. The acceptance suite builds the test application from unchanged sources and launches it on iOS 6
9. The acceptance suite replaces the out-of-repository build driver
