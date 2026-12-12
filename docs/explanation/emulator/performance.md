# Where the emulator's time and memory go

The counters that `--perf-summary` prints and the tuning options are in [the performance reference](../../reference/emulator/performance.md).
This page says what the costs are and which parts of the code address them.

## Translation is repeated per process

Each `CpuExecutionPool` builds its own `ExecutionContext` (`src/foundation/cpu.cpp`), and an `ExecutionContext` owns its
native code slab. The dyld shared cache is the same read-only code at the same guest addresses in every process, so most
translated blocks are translated again for each process that runs them. The `translation-blocks-shared-region` counter
counts the blocks first read from that region.

Sharing across processes is limited to the shared region, where the mapping is the same in every process. See
[shared translation](shared-translation.md).

## Return path

The `jit-rsb` counter counts entries into `Run()`, not return predictions, and no hit is counted. Returns that stay in native code are not measured. `FastDispatchHint` takes `ReturnToDispatcher` in the
backend patch.

## Persisted translations

The artifact store (`publish_artifact`, `import_artifact`, `src/foundation/jit_artifact.cpp`) exists. Demand translation
does not publish artifacts: the publication gate is `explicit_artifact_publication_` in `src/foundation/cpu.cpp`. The
profile modes run their precompile work only in the startup and idle phases (`jit_profile_startup_work` and
`jit_profile_idle_work` in `src/runtime/jit_policy.hpp`).

## Code cache footprint

Dynarmic's code cache was invalidated whole when a process created it. On macOS, invalidating a `MAP_JIT` range touches
every page of it, so the whole reservation became resident in every process. The Dynarmic patch
`packages/d/dynarmic/patches/0004-*.patch` invalidates only the emitted prelude. Block emission already invalidates the
range it emits into.

The JIT cache size is chosen adaptively (`adaptive_jit_code_cache_size` in `src/runtime/resource_policy.cpp`), and
`--jit-cache-mib` overrides it.

The translation bookkeeping is compact: patch `0010-*.patch` stores block info without the emit-time relocation list
and keeps the reference and relocation containers as vectors. Patch `0011-*.patch` keeps the reverse block index as a
sorted vector.

## Shared image slab

The machine-wide image slab holds translations of the shared region and of dyld's `__TEXT`, and it is on by default
(`--no-shared-image-slab` turns it off). Its layout and its private-context rule are in
[shared translation](shared-translation.md).

## Host calls

- Guest `stat` calls read host extended attributes. `hfs::MetadataProvider` keeps the results per host path and name,
  and drops them when the emulator writes under the rootfs (a link, a create, a symlink, a directory, a rename, a
  removal). The cache assumes the emulator owns the rootfs while it runs; a host write by another process is seen only
  after the emulator writes the same path (`src/filesystem/hfs_metadata.cpp`).
- While a thread waits in `kevent` on host-backed sockets, the session probes the host every 1 ms. `HostReadinessProbe`
  (`src/network/host_readiness.cpp`) asks the host for all registrations of a queue in one `poll(2)` with a zero timeout,
  and `descriptor_readable` and `descriptor_writable` take its answer. A socket that `readable()` would not poll gets the
  same answer as before.

## Not implemented

- Demand translation does not use the artifact store (see above).
- Snapshots of a running machine are limited to single-process states (see [snapshot](snapshot.md)).
