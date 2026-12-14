# Device codegen settings

This reference lists every place that sets code generation for the device (the iPhone OS slices, armv7 on the A5), and
what each sets. The device settings are chosen by measurement on the A5, not inherited
([the design](../../explanation/toolchain/design.md#speed-and-memory)). The measurement method is the `bench/*` group of
`xmake test -P .`, declared once `xmake f -P . --tests=device` is set (see [the toolchain's tests](tests.md)). Its emulator counts compare versions of the same code and
are never times.

## Settings

| Setting | Value | Where it is set |
| --- | --- | --- |
| CPU tuning, `-mcpu=cortex-a9` | WebKit only. The toolchain sets no `-mcpu`, so the other device targets get clang's default for `armv7-apple-ios6.0`, `-target-cpu generic` | `frameworks/WebKit/xmake.lua` (`add_cxflags`), `frameworks/WebKit/src/modules/engine.lua` |
| `-mfpu=neon` | WebKit only; the default of the target already includes `+neon` and `+vfp3`, so the flag adds nothing | `frameworks/WebKit/xmake.lua`, `frameworks/WebKit/src/modules/engine.lua` |
| `-O` of packages | `-Os` when the `optimize` config is `packages` | `toolchain/toolchains/apple-ios/xmake.lua` |
| `-O` of app and library targets in release | `smallest` (`-Os` for C and Objective-C, `-Osize` for Swift). xmake's `mode.release` sets it on iphoneos; the toolchain does not change it | xmake's `share/xmake/rules/mode/xmake.lua`, `toolchain/modules/revenant/apple/swift.lua` |
| `-O` of Swift in the runtime and the stdlib | `-O -wmo`; the stdlib core also builds with `-enforce-exclusivity=unchecked` | `packages/s/swift-runtime/xmake.lua`, `toolchain/modules/revenant/apple/swift.lua` |
| Swift exclusivity, user code | checked (the default); `-enforce-exclusivity=unchecked` is set only for the stdlib build | `toolchain/modules/revenant/apple/swift.lua` |
| Swift whole-module | `-wmo` on every user Swift compile and on the stdlib | `toolchain/modules/revenant/apple/swift.lua` (`compile_flags`, `runtime_flags`, `build_module`) |
| Backports | `set_optimize("smallest")`, `-Os -fvisibility=hidden`, ARC on the Objective-C libraries | `frameworks/Backports/xmake.lua` |
| Combine | `set_optimize("fastest")` for C and `-O` for Swift | `frameworks/Combine/xmake.lua`, `packages/c/combine/xmake.lua` |
| WebKit | `faster` (`-O2`) and `smallest` per target; WebCore `-Oz` behind `WEBKIT_IOS6_SIZE_OPTIMIZED`; the interpreter `-O3` | `frameworks/WebKit/xmake.lua` |
| llvm, the compiler (host) | not built here: the release archive of revenant-ios/llvm-project, built by that fork's own workflow with its own flags | `packages/l/llvm/xmake.lua` (`add_urls`, `add_versions`) |
| libcxx | `-mllvm -hot-cold-split=false`, `-D_LIBCPP_NO_UTIMENSAT`, CMake Release | `packages/l/libcxx/xmake.lua` |
| ICU | `-O2`, with `-femulated-tls` where the toolchain asks for emulated TLS | `packages/i/icu/xmake.lua` |
| libvpx | `-O2` | `packages/v/vpx/xmake.lua` |
| Packages with `-Os` | zlib, xz, lz4, lzfse, ggml, box2d, monocypher, micro-ecc, suitesparse-ordering, swift-crypto, apple-compat (`-Os -fno-builtin`), the swift-runtime's C shims | the `FLAGS` of each `packages/<letter>/<name>/xmake.lua`, `toolchain/src/apple-compat/xmake.lua` |
| CMake packages | `CMAKE_BUILD_TYPE=Release` (`-O3 -DNDEBUG`) with the toolchain's flags: opus, mozjpeg, TDLib, libcxx, swift-runtime | `toolchain/modules/revenant/apple/cmake.lua` |
| dav1d | Meson, with the recipe's options and no buildtype; xmake's Meson default applies | `packages/d/dav1d/xmake.lua` |
| LTO, device code | none in the toolchain or the app rules; thin LTO only in WebKit's engine (`-flto=thin`) | `frameworks/WebKit/src/modules/engine.lua` |
| LTO, emulator | `--emulator_lto` of the emulator's own project, host only, release only | the emulator's `xmake.lua`, [build and test](https://github.com/revenant-ios/emulator/blob/main/docs/guides/build-and-test.md) |
| Dead stripping | `-Wl,-dead_strip` on release binaries and shared libraries; the rule then sets `strip` to `none` | `toolchain/rules/apple-ios/xmake.lua`, `frameworks/WebKit/xmake.lua` |
| Hot-cold splitting | off in libcxx and WebKit | `packages/l/libcxx/xmake.lua` |
| `-fomit-frame-pointer` | not set; clang's default for the target applies | none |
| `-mthumb`, `-marm` | not set by the toolchain. The recompiler compiles the lifted code in the mode `XL_LIFTED_MODE` names (`arm` or `thumb`, default `thumb`); its runtime and helpers stay `-marm` | [`recompiler/tools/env.lua`](https://github.com/revenant-ios/recompiler/blob/main/tools/env.lua), [`recompiler/tools/translate.lua`](https://github.com/revenant-ios/recompiler/blob/main/tools/translate.lua), [`recompiler/tools/perf/build.lua`](https://github.com/revenant-ios/recompiler/blob/main/tools/perf/build.lua) |
| ARC | per target (`-fobjc-arc` in the Backports rows); no toolchain flag | `frameworks/Backports/xmake.lua` |
| Objective-C `BOOL` | `-D__OBJC_BOOL_IS_BOOL=1` when a target names `apple.objc_bool` | `toolchain/rules/apple-ios/xmake.lua` |

The default for `armv7-apple-ios6.0`, read from `clang -###` of the packaged llvm: `-target-cpu generic`, `-mfloat-abi soft`,
and the features `+neon`, `+vfp2`, `+vfp3` and `-vfp4`.

## Measurements

The workloads are in `toolchain/tests/bench/workloads/` (`msgsend`, `alloc`, `collections`, `strings`, and the C `compute`, a
package-style kernel). The bench builds them for armv7 iOS 6.0 and runs them in the emulator. Its numbers are guest
instructions and code sizes, not times. The bench compares each setting with the default `-Os` in report mode
(`REVENANT_BENCH_REPORT=1`, `REVENANT_BENCH_FLAGS`).

What the bench shows:

- On the Objective-C workloads `-O2` and `-O3` save at most a fraction of a percent of the instructions and add
  roughly 30% to 60% to the code; `-Oz` cuts the code by about 5% to 12% and costs more instructions on some workloads.
- On the compute kernel `-O2` and `-O3` save under 0.3% of the instructions, and `-O3` roughly triples the code.
- `-mcpu=cortex-a9` changes the instruction count by at most one tick. The emulator counts instructions and does not
  model the cycles a CPU model changes, so it cannot show a gain or a loss from it.

## Current choices

- Apps and libraries use `-Os`. No level is adopted that loses speed.
- Packages use `-Os` under the `packages` optimize config (see the table).
- `-mcpu=cortex-a9` is not set. Whether it helps the A5 is a question of cycles, which only a timing on the device answers.
  Until then the default (`generic`, which includes NEON) applies.
- `-mfpu=neon` is redundant on this target and is not set.

## Not covered by the bench

- Swift `-O` against `-Osize`, and `-enforce-exclusivity=unchecked` in user code: the bench has no Swift workload.
- Dead stripping on and off: the workloads are linked without `-dead_strip`.
- The Backports hot paths and the `*at` shims.
- Allocation counts: the group reports resident size only.
- Peak resident size: the emulator does not answer `TASK_VM_INFO` ([guest memory](guest-memory.md)).
- Calls to `objc_msgSend` and the runtime's retain and release: the block profile does not give `objc_msgSend` a block of
  its own, so those calls are not counted.
- Any setting on a device: every number here is an instruction count from the emulator.
</content>
