# Hermes for the React Native host

`packages/h/hermes` is the Hermes engine React Native 0.86.3 runs by default, as `libhermesvm.a` and `libjsi.a` for armv7 iOS 6.0.
How the engine is built and why is in [how Hermes is built](../../explanation/react-native/hermes-engine.md). How to run it is in
[use Hermes](../../guides/react-native/use-hermes.md).

## Source

| Item | Value |
| --- | --- |
| Upstream | `https://github.com/facebook/hermes.git` |
| Version | 250829098.0.17 |
| Commit | `3477757eb2475555cf8d8df24bfb1deb0613880d`, tag `hermes-v250829098.0.17` |
| Pinned by | `sdks/.hermesv1version` of react-native 0.86.3, the default when `RCT_HERMES_V1_ENABLED` is not `0` |
| Companion compiler | `hermes-compiler` 250829098.0.17 of npm, whose bytecode header is identical to the hermesc built from the commit |
| Line not packaged | `hermes-v0.17.0` (`829dcd74f5b774d19a86ab1dc47e3dee9e44d190`), the `sdks/.hermesversion` pin used only with `RCT_HERMES_V1_ENABLED=0` |

The package carries three patches, applied in order:

| Patch | sha256 | Change |
| --- | --- | --- |
| `patches/sysroot-from-toolchain.patch` | `05ad39c3cae3f864853c8da08c7a87bdf016f97012835c1e2cbdc852f3b5cc0b` | `CMAKE_OSX_SYSROOT` is set only when `HERMES_APPLE_TARGET_PLATFORM` is given, so the SDK the toolchain selects is kept. |
| `patches/hermesvalue-align8.patch` | `a51b4cea850c7a6eeba742aca1466dbf39ea1ba61bdfaaeb45434022ac268770` | `HermesValueBase` gets 8-byte alignment. Needed by `HEAP_HV_64` on armv7, see [how Hermes is built](../../explanation/react-native/hermes-engine.md#the-heap-encoding). |
| `patches/truncate-int32-vfp.patch` | `603dcd9761d768ea98f10e28b72d6cb39cec567b500aaaf377255239400902ec` | On armv7, the helper `_sh_ljs_tryfast_truncate_to_int32` converts a number below 2^31 in magnitude with `vcvt` in VFP registers. The helper is used by `ToInt32`, the bitwise and shift operators and `BitNot`. See [how Hermes is built](../../explanation/react-native/hermes-engine.md#interpreter-truncation-to-int32). |

## Build products

Built for `iphoneos` `armv7`, deployment target 6.0, the iPhoneOS 26.2 SDK, and libc++ from `packages/l/libcxx`.

| Path in the package | Contents |
| --- | --- |
| `lib/libhermesvm.a` | the engine, one armv7 slice |
| `lib/libjsi.a` | JSI compiled from react-native's own `ReactCommon/jsi` |
| `include/hermes/` | `API/hermes` headers, `Public`, `cdp`, `inspector` |

The package links `Foundation`, which backs Intl through `PlatformIntlApple.mm`. Intl needs no ICU on Apple.

## Configuration

The cross build runs through `@addon.revenant.apple.cmake`. Its flags, from `packages/h/hermes/xmake.lua`:

| Flag | Value | Reason |
| --- | --- | --- |
| `JSI_DIR` | react-native installdir `src/react-native/ReactCommon/jsi` | the JSI of react-native 0.86.3, which differs from Hermes's bundled `API/jsi` |
| `IMPORT_HOST_COMPILERS` | `ImportHostCompilers.cmake` of a host build of `hermesc` | `lib/InternalJavaScript` compiles the built-in JavaScript with `imported-hermesc` when cross compiling |
| `HERMES_IS_MOBILE_BUILD` | `ON` | the mobile defaults |
| `HERMES_ENABLE_INTL` | `ON` | Intl through Foundation |
| `HERMES_ENABLE_TEST_SUITE` | `OFF` | no test suite is built for the device |
| `HERMES_ENABLE_DEBUGGER` | `OFF` | release configuration |
| `HERMES_BUILD_SHARED_JSI` | `OFF` | `jsi` is a static archive |
| `HERMES_BUILD_APPLE_FRAMEWORK` | `OFF` | a static archive, not `hermesvm.framework` |
| `HERMES_ALLOW_BOOST_CONTEXT` | `0` | Boost.Context has no Mach-O ARM32 assembly. `StackExecutor` takes its thread fallback |
| `HERMESVM_HEAP_HV_MODE` | `HEAP_HV_64` | the 64-bit NaN-boxed `HermesValue`. Needs `hermesvalue-align8.patch` on armv7 |

The host `hermesc` is built with the host compiler from the same source tree, with `JSI_DIR` set and tests off.
The recipe passes no link-time optimisation flag and no `-mfpu` or `-mfloat-abi`, so the armv7 target's defaults apply.
The armv7 target is built in Thumb-2.

Probe and benchmark: [the Hermes probe](../../guides/react-native/hermes-probe.md) and [use Hermes](../../guides/react-native/use-hermes.md#engine-benchmark).
