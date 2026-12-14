# Emulator performance: counters and tuning

The emulator prints its counters with `--perf-summary`, at exit, on one `[perf]` line made of `name=value` pairs
(`src/foundation/performance.cpp`). In a running boot, `perf-begin LABEL` and `perf-end` mark a window of the control
channel (see [the control surface](control-surface.md)). The reasons for the costs are in
[where the time goes](../../explanation/emulator/performance.md).

## Counters

| counter | meaning |
|---|---|
| `cpu-ticks` | guest CPU ticks executed |
| `svc` | system calls |
| `translation-blocks` | blocks translated by the JIT |
| `translation-blocks-shared-region` | blocks first read from the shared region |
| `translation-compile-ns` | time spent translating (frontend and emit) |
| `jit-rsb` | `hits/misses` of the return-stack counter; entries into `Run()` are counted as misses, and no hit is counted |
| `jit-host-yield-checks`, `jit-host-yields` | per-block host-yield checks and the yields they caused |
| `jit-range-invalidations`, `jit-invalidated-descriptors` | range invalidation requests, and the blocks they dropped |
| `jit-full-generation-clears` | full clears of the code cache generation |
| `jit-shared-used` | bytes of code cache in use |
| `jit-demand-artifact` | demand artifact probes |
| `memory-callbacks` | guest loads and stores that reached the memory callback |
| `code-publications`, `code-publication-wait-ns` | pages published as code, and the time spent waiting for the other cores |
| `copy-on-write-detaches` | copy-on-write detaches of guest pages |
| `page-misses`, `page-faults` | guest page misses and faults |

## Options

| option | range or default | effect |
|---|---|---|
| `--cores N` | | guest cores |
| `--jit-cache-mib N` | 8 to 512; adaptive by default | size of the JIT code cache of each process (`adaptive_jit_code_cache_size` in `src/runtime/resource_policy.cpp`) |
| `--jit-cache-budget-mib N` | 256 up to the adaptive maximum | total budget of the JIT code cache governor |
| `--jit-artifact-disk-mib N` | 0 to 4096; 256 by default | disk budget for persisted translations; 0 turns persistence off |
| `--jit-artifact-min-free-mib N` | 0 to 16384; 1024 by default | free disk that must remain |
| `--jit-profile-mode MODE` | `off` by default | `adaptive`, `off`, `record-only`, `load-only`, `idle`, `startup` |
| `--no-shared-image-slab` | shared image slab on by default | turns the machine-wide image slab off |
| `--image-slab-mib N` | 8 up to the native slab maximum | size of the image slab; needs the image slab |
| `--time-scale F` | 1 to 1000; 1 by default | the guest clock runs at 1/F of the host clock |
| `--disable-scheduler-preemption` | off by default | turns scheduler preemption off |

## Run profile

`xmake emulate run` boots without SpringBoard. Its action removes `System/Library/LaunchDaemons/com.apple.SpringBoard.plist`
from the clone of the image (`lean_run` in `toolchain/modules/revenant/emulator.lua`, called by `run` in
`toolchain/plugins/emulate/main.lua`). The verdict does not need SpringBoard. Other actions keep it.

## Emulator slots

Each emulator start takes a slot (`acquire` in `toolchain/modules/revenant/emulator.lua`). The slot files are in the `emulator-slots`
folder next to the dyld root (`slots_folder`). A start waits while every slot is taken. The number of slots is
`capacity_of(cores, megabytes)`, the smaller of two limits, and at least one:

| constant | value | meaning |
|---|---|---|
| `CORES_PER_EMULATOR` | 1 | cores per emulator |
| `RESERVED_CORES` | 2 | cores kept for the system and builds |
| `MB_PER_EMULATOR` | 4800 | memory per emulator, in MB |
| `RESERVED_MB` | 4096 | memory kept for the system and builds, in MB |

## Tests and tools

- `emulator/src/filesystem/test/metadata_cache_test.cpp`: the cache of host extended attributes.
- `emulator/src/network/test/host_readiness_test.cpp`: the batched host readiness probe.
- `emulator/src/network/test/host_readiness_bench.cpp`: a native loop that counts `poll` calls per pass.
