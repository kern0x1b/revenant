# The toolchain's tests

The toolchain's tests are xmake tests. `toolchain/tests/xmake.lua` declares them as targets, which the top-level
`xmake.lua` includes on a host, and `./xmakew test -P .` runs them with the rest of the repository's tests. This
reference says what runs where.

## The targets

| Target | Tests | Needs | Declared |
| --- | --- | --- | --- |
| `toolchain_light` | the suites of `tests/addon/` that need no package builds | the repository | always |
| `toolchain_packages` | the suites of `tests/addon/` that compile with `ld64`, `ldid`, `iphoneos-sdk` and `llvm`, and `bazel_test`, which runs the `bazel` package | the installed packages | always |
| `toolchain_asset_catalog` | `asset_catalog_test` | the packages `render-png` and `resvg`, and the host compiler | always |
| `toolchain_device` | the suites `bazel_imports_test`, `bazel_metal_test`, `callkit_screen_test`, `emulator_test`, `launchd_home_test`, `overlay_enums_test`, `port_test`, `swift_cxx_test`, `swift_cxx_thread_local_test`, `swift_test`, `swift_underlying_module_test` and `tweak_test` | the packages, firmware data and device or emulator state each suite needs (`overlay_enums_test` needs the installed `swift-runtime` for iphoneos and compares each of its overlay modules with the SDK's enumerations) | only with `./xmakew f -P . --tests=device` |
| `recompiler_corpus` | the host suites `jumptable`, `tsdscan`, `tsdguard`, `int128`, `weakimport`, `lse`, `llsc` and `crypto` | the installed packages | always |
| `recompiler_firmware` | the host part of the corpus checks that translate with the iOS 6.0 dyld cache: `library`, `exceptions`, `libexceptions`, `hostbridges`, `libcxxexceptions`, `llscpair`, `switchtail`, `tailcalls` and `systemclasses` | the installed packages and the cache from `xmake firmware --arch=armv7 fetch 6.0`, which a missing cache names | only with `./xmakew f -P . --tests=device` |
| `toolchain_firmware` | `flat_classes_test`, `dependency_images_test`, `bazel_toolchain_test` | the installed packages (the Backports package among them) and the dyld cache and class inventory of the firmware | only with `./xmakew f -P . --tests=device` |
| `backports_firmware` | `device`, `deviceglobals` and `devicereads`: the iOS 6.0 inventory, the iOS 6.1.3 dyld cache and the Backports built for iphoneos | the firmware data and `build/iphoneos/armv7/release`, which a missing one names | only with `./xmakew f -P . --tests=device` |
| `backports_air2es` | `air2es`: the loop limits of the AIR to OpenGL ES 2 translation | `revenant@llvm` with its libraries | only with `./xmakew f -P . --air2es=y` |
| `recompiler_device` | `classpair` and `ordinal` | the installed packages and a claimed device | only with `./xmakew f -P . --tests=device` |
| `packages` | `sdwebimage`, `sdwebimage_webp`, `libwebp` and `zxingobjc`: each a binary of `toolchain/tests/packages/` that links its package for iphoneos armv7, and the test checks the architecture; `libsql`: the `imports` test checks every undefined symbol of the armv7 `liblibsql.a` against the iOS 6.0 dyld cache and the `apple-compat` shims (`libsql_test` of `tests/addon/`); `rnscreens`: a static library of react-native-screens' sources and its codegen output, compiled for armv7 iOS 6 against React Native 0.86.3, with `-Werror=unguarded-availability-new`, and the test checks the archive's architecture; `backports_install`: each package of the `PACKAGES` table of `toolchain/modules/apple/backports.lua` is configured alone for iphoneos armv7 on iOS 6.0 in its own scratch project, and the test checks that it installs a library; a refusal "not yet backported to iOS below N" that points at `frameworks/Backports/README.md` passes only if the same package installs on iOS N | the packages, for iphoneos | only with an iphoneos configure of the whole build or `--component=packages` |
| `codegen` | `rnscreens_headers`: the codegen of react-native-screens writes the Fabric headers of its `rnscreens` component | `node`, `react-native-codegen` and `react-native-screens`, on the host | always |
| `bench` | five workloads of `tests/bench/workloads/` (`msgsend`, `alloc`, `collections`, `strings` and the C `compute`, a package-style kernel of CRC-32, FNV-1a and a matrix product), run as the first process of an iPhone 4S boot of iOS 6.1.3 under the emulator; each one fails when its guest instructions, the calls to its own methods or its resident memory grow beyond the tolerance in `tests/data/bench/baselines.json` | the packages, the emulator built by `./xmakew build -P . emulator`, and the root filesystem from `./xmakew firmware -P . --device=iPhone4,1 rootfs 6.1.3` | only with `./xmakew f -P . --tests=device` |

The `bench` tests measure what the emulator counts: guest instructions are its CPU ticks for the boot, and a call count is the number of runs of the entry block of a method, which the block profile reports for the top 30 blocks of a run. A count is never a time. `REVENANT_BENCH_RECORD=1` records the baselines of the workloads that run, and `REVENANT_BENCH_REPORT=1` prints the counts, the resident size and the size of each binary without comparing them, which is how a compiler setting is measured. `REVENANT_BENCH_FLAGS` replaces the compiler flags of the workloads (default `-Os`).

The `rnscreens` build supplies two things a CocoaPods build gets from its environment rather than from the sources: a
prefix include of `UIKit/UIKit.h`, which makes Foundation visible to `RNSEnums.h` in the translation units that import
it first, and folly's mobile defines with `-faligned-allocation`, as folly's own package compiles. Both are set in
`toolchain/tests/packages/rnscreens.lua`, and the sources are not changed for them.

Each toolchain suite is a module of `tests/addon/` with `failures(options)`, which returns the failures it found. A test
prints each failure and fails. Run one target with `./xmakew test -P . 'toolchain_light/*'`, or one suite with
`./xmakew test -P . 'toolchain_light/compat_test'`.

`toolchain_device` and `recompiler_device` are outside the default run by declaration: without `--tests=device` they
are not in the project, so `./xmakew test -P .` does not see them. `swift_test` reads the system libraries of a firmware
release held under `.cache/dyld`, and when they are not held it fails and names
`./xmakew firmware -P . --arch=<arch> fetch <release>`. `emulator_test` checks its own xmake addon install: the addon lands in
the store the run names, and the machine's own addons are left alone. The `emulate` tests under `toolchain/tests/emulate`
set `REVENANT_EMULATOR_ROOT` to a folder of their run, so they write no golden image to the machine's emulator folder.

`bazel_test` checks the version of the `bazel` package, then reads `output_base`, `repository_cache` and
`max-heap-size` from `bazel info` in an empty workspace, with `HOME` and the output root in a folder of its own: a
`~/.bazelrc` there changes none of them under the startup options of `toolchain/modules/bazel.lua`, a
`--host_jvm_args` on the command line reaches the server, and without `--nohome_rc` the same file does take effect.
The registry is an empty local one, and these keys need no module of it, so Bazel reaches no network.
It stops the server it started with `bazel shutdown`.

`bazel_toolchain_test` writes the toolchain of `tests/data/bazel_toolchain/` with `xmake bazel-toolchain` and builds its
`//lib:all`, a `cc_library`, an `objc_library`, a `swift_library` that imports the `objc_library` and Foundation, and
two `cc_binary`, then reads the architecture and `LC_VERSION_MIN_IPHONEOS` of the products. It then builds
`//lib:app.stripped` with `--stripopt=-x` and checks that a local symbol of the program is gone from it. Every process
of it has the Command Line Tools as `DEVELOPER_DIR`. It checks the refusals of the task and that a root module without
`rules_swift` gets no Swift toolchain, and that a root module with `rules_apple` and no `apple_support` is refused. Last
it builds `//app:app`, an `ios_application` of Objective-C and Swift, unpacks the `.ipa` and reads the architecture and
minimum of its executable and its `Info.plist` (`MinimumOSVersion` 6.0, no Xcode or build machine version, no
`embedded.mobileprovision`). It also checks that `Plain.png`, a plain PNG resource of the fixture, is in the `.ipa` as the
same bytes as the fixture's file, and that `CopyPng` is among the actions of `//app:app`. In `Frameworks/` it finds `libswiftCore`, `libc++` and `libc++abi` and no other library;
every name their load commands and the executable's give is one of them or under `/usr/lib/` or `/System/Library/`,
each is loaded, the executable loads the installed `FoundationBackports`, and it imports `__emutls_get_address`, for
the thread-local variable of the C library it links, which `libc++abi` of the bundle defines. Of the binaries of
`//lib`, C which takes nothing from the C++ runtime loads neither of its two libraries, and C with a thread-local
variable, which binds that symbol to the runtime, and C++ load `libc++` alone. For both builds it checks that no action calls `xcrun`, sets `DEVELOPER_DIR` or names an
Xcode or SDK version in its environment, for which Bazel runs `xcrun` itself; that the files of the target toolchains
and the actions for armv7 iOS name neither Xcode nor a macOS SDK; that where an action of the execution platform names
one of those, it is a path the task wrote to `repository/exec/paths.bzl` or lies inside one; that no link carries a flag
of a GNU linker or `swiftrt.o`; and that `local_config_xcode`, `local_config_apple_cc` and `local_config_cc` are not
loaded. In the `.ipa` it checks that the store's `ldid` reads a signature from every image and that the executable
carries its entitlements. Its builds are run with `--norun_validations`, since the libraries the imports are checked
against come from a firmware. Bazel resolves the fixture's modules from the Bazel Central Registry into the scratch output root, so the suite
needs the network. It stops its server with `bazel shutdown` and removes its scratch folder.

`bazel_toolchain_test` also builds `//assets:catalog_app`, an `ios_application` with the same catalog and an alternate
icon folder, and checks that the catalog is compiled by the `AssetCatalogCompile` action without Xcode, that the `.ipa`
carries the loose images, the icons and the launch images and no `Assets.car`, and that its `Info.plist` names the icons.

`bazel_metal_test` builds `//metal:metal_app` of the same fixture, whose `.metal` resources and `apple_metal_library`
make two libraries. It checks that two `MetalCompile` actions compile them without Xcode, that the `.ipa` carries each
`.metallib` with its `.es2/` folder, and that every function the folder's `library.json` names has the source and the
reflection the Metal port reads; then that a library with a function `air2es` refuses fails the build and names it, that
the same function listed in `expected_refusals` is printed, passes and has no file, and that a list which names a
function `air2es` translates or the library does not have fails. It
needs `REVENANT_METAL_TOOLCHAIN_DMG`, and fails naming it when it is not set. `compile_metal_test`, in the light group,
checks what the action and the `metal-toolchain` package refuse, with stand-in programs and no image.

`asset_catalog_test` compiles the catalog of `tests/data/asset_catalog/`, which holds PNG, PDF and SVG images, with the
installed `render-png` and `resvg`. It checks the exact list of files written, reads the pixel size, the alpha channel
and the pixels of each with a program it builds from `pixels.m`, checks `CFBundleIcons` and `CFBundleIcons~ipad`, and
checks that
colour and data sets are left out with a warning which names them, and that insets, SVG text and what else iOS 6
cannot have are refused.

`bazel_imports_test` fails when the libraries of iOS 6.1.3 are not in revenant's cache folder, naming the file and the
command which makes it. It writes the same toolchain and builds `//lib:all` and `//app:app` with the validation actions
on, and checks that the imports of the application and of the two binaries of `//lib` which do not belong to it were
checked and that the weak imports iOS 6.1.3 does not export are listed. It then links `//unresolved:app`, a C program which calls `SecAccessControlCreateWithFlags` of iOS 8, with
`--norun_validations`, and builds it again with the check, which must fail naming the image and the symbol.

`macho_test` builds its encrypted armv7 image with the packaged ld64 and the packaged iPhone OS SDK, and adds the
`LC_ENCRYPTION_INFO` command itself, in the header's padding, as the system linker of older Xcode versions writes it:
the packaged ld64 writes no such command for armv7, and some Xcode linkers write none either. The reader and otool are
checked against the image in the default run.

The suites that run only for the iPhone OS platform (`SwiftUITypeChecks`, `CombineGenerated`, and the WebKit host
tests behind `webkit_host_tests`) are declared by the platform, not by the default run; they belong to the components
that define them. The fixtures of `tests/emulate/` and `tests/swiftui/` are built for a device and are not xmake tests
yet. Each `tests/emulate/<case>/` runs with `./xmakew l -P . toolchain/tests/emulate/<case>/<case>.lua [DEVICE] [RELEASE]`:
`install` (the install places the build's program in the image), `launchd` (the program runs under launchd and prints
its probe line), `baseline` (a UIKit string, and a CoreText line, run and frame, drawn with and without `NSBaselineOffsetAttributeName`
lands at two heights, and their line metrics and frame origins are read with and without it; the run says whether the system
honours the attribute and what the CoreText backport does with it), `output` (a program's stdout and stderr reach the host, through a run that ends and through one
that hangs), `fontapp` (an app that UIApplicationMain launches through SpringBoard gets its system font and prints `FONT-APP-DONE`), `classpair` (a Swift program makes five subclasses of a Swift class with `objc_allocateClassPair`, and each line says `OK` when the Swift metatype it gets is the class object, not its Objective-C wrapper; the run fails on a `WRONG`, an `ERROR` or a missing line), `nsdata` (a Swift program reads an NSData by position inside the data and past both ends of it, between two runs of a sentinel byte; each line says `OK` when the answer outside is 0 and not the sentinel, which is what the overlay's fallback for a release before iOS 7 must answer; `nsdata_fallback_test` compares the same fallback lines of the patch with and without their bounds check on the host), and `pin-leak` (a guest pins a folder from 600 short-lived threads, more than the emulator's host descriptor
limit, and keeps working; the case runs the emulate command under a limit of 512 descriptors itself). Their scratch folders
are `.cache/scratch/<task>/emulate-<case>/`, where `<task>` is the checkout's folder.

The emulate cases run by hand: each one boots a firmware image on the emulator for minutes, and a cold
emulator store builds the emulator first, so they run with the command above.

## Known gaps

These are open, and a test for each does not yet exist:

- `AXNameFromColor` is not carried. The host answers a curated vocabulary of named colours with the nearest match, not with the components of a colour, so it needs a fit rather than a lookup, and the fit has not been done.
- The AppIntentsMacros expansion check asserts nothing. Its package does not exist yet ([AppIntentsMacros](../backports/AppIntentsMacros/README.md)). `frameworks/Backports/tests/AppIntentsMacros/Expansions.swift` is a hand-written reference expansion, and the harness that would assert it needs `SwiftSyntaxMacrosTestSupport`, which this machine's Command Line Tools do not have. Once the harness exists it must fail on a mutation of the accessor's setter: `set { _rating = self.init() }` in place of `set { _rating = newValue }`.
