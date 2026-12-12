# Optimisation beyond flags

[The design](design.md#speed-and-memory) makes speed and memory on the iPhone 4S and the iPad 2 part of correctness. The build
settings (CPU tuning, optimisation level, LTO, dead-stripping) are one half of that. This page is the other half: what the
toolchain does on top of the flags, and what is not built.

The app's source is never changed, so the levers are the code of the Backports and runtimes the app links, and the toolchain
that compiles and links the app. The numbers are in the [optimisation reference](../../reference/toolchain/optimisation.md).

## Measures used

- **Guest instructions** (`cpu-ticks` of the emulator's `--perf-summary`, with `--ticks` for a deterministic clock) compare two
  versions of the same code on the same workload. They are not times: an A9 stalls on branches and cache misses that an
  instruction count does not show.
- **Page misses** (`page-misses`), the guest's file-backed page faults, stand in for page-ins from NAND, which the emulator
  does not time.
- **Text size** comes from the Mach-O segments.

Times come only from the device.

## Current state

- **Profile-guided optimisation is not in the toolchain.** The iOS profile runtime is not part of the `llvm` package
  (`COMPILER_RT_BUILD_PROFILE` is off for iOS), so no instrumented build is made.
- **Order files are supported.** The `order_file` tool (see [Tools](../../reference/toolchain/tools.md)) takes the executed blocks
  of an emulated run and writes the list that `ld64 -order_file` reads. No port ships one yet.
- **Codegen reproducers are pinned.** `toolchain/tests/data/optimisation/codegen.c` holds two cases where the A9 code is worse
  than it could be: a 64-bit carry chain that misses `umaal`, and a 16-byte byte loop that is not vectorised because its stores
  may alias. Two controls beside them (a `restrict` loop and a 32-bit carry chain) show the code the backend does produce.
  `toolchain/tests/addon/optimisation_test.lua` checks each case against its current code. A case fails when its code changes, so the pin is moved when a fix lands.

## Open work

1. Profile-guided optimisation: the `llvm` package needs the iOS profile runtime, a training harness, and a merge with a matching
   `llvm-profdata`. It is accepted only when a device measurement of the A5 shows the profiled build faster.
2. Order files for the ports: a checked-in list per port, built from an emulated launch, and a device measurement of the ordered
   build on an iPhone 4S.
3. LLVM codegen for the two reproducers in `codegen.c`. Each fix is upstreamable and needs a before and after measurement.
4. Launch cost of the Backports (image count, binding, Objective-C registration) and of the Swift metadata at launch. Neither is
   measured.
