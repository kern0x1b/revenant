# Snapshot and restore of a booted machine

The emulator saves a running machine to a file and restores it later. The file holds the session state: guest memory,
CPUs, scheduler, kernel tables and the loop state of the run. Translated code is not part of it.

The options are listed in the `emulator boot` usage line (`emulator --help`). The control command `snapshot PATH`
writes one display frame, not a machine snapshot.

## Save and restore

- `--snapshot-out FILE` needs `--ticks`. The tick count must be a multiple of 2^20 (`bounded_tick_alignment` in
  `src/runtime/include/runtime/boot_options.hpp`). The snapshot is written when the run reaches that tick count.
- `--snapshot-in FILE` needs `--ticks`, the total tick count of the restored run. The restored run starts at the saved
  tick count and runs the rest.
- `--census-output FILE` needs `--ticks`. It writes the snapshot members that hold state at that tick.
- Log lines: `[snapshot] written=PATH bytes=N ticks=N` on save; `[snapshot] load-start host-ms=N` and
  `[snapshot] restored=PATH saved-ticks=N remaining-ticks=N host-ms=N` on restore.

The file is written to `FILE.partial` and renamed when complete.

## File format

All integers are little-endian (`src/foundation/include/foundation/snapshot_io.hpp`). The file has, in order:

| field | content |
|---|---|
| magic | 8 bytes, `REVSNAP` and a NUL |
| version | `u32`, `session_snapshot_version` (1) |
| device | the device product type |
| binary | the program that replaces launchd, or empty |
| ticks | the saved tick count |
| rootfs manifest | the content digest of the rootfs |
| body length | `u64` |
| body | the session state |

The body is written by `save_session_state` (`src/runtime/session_state.cpp`): the loop-carried state, the scheduler,
the next pid, the guest thread slot table, the address space, the CPUs and the kernel. Each owner writes its members in
the order of its `snapshot_members()` list (`VirtualClock`, `WifiState`, `DarwinNotifyStateHle`). A section has no
version or length of its own.

## Restore checks

- The magic and the version must match. Another version is refused.
- The rootfs manifest digest in the header must match the rootfs (`require_rootfs_identity`, `RootfsMismatchError`).
  The digests are cached in `rootfs-manifest-digests.bin` in the host cache.
- The header has no emulator build identity, and the restore does not check one.
- The guest thread slot count must match the boot.
- The body must end exactly at the session state; extra bytes are a format error.

Host-side objects (the display presenter, the audio and input objects, the control channel) are created by the normal
boot path before the saved state is loaded.

## Refusal

A save refuses a state that the format does not cover. The refusal is a `snapshot::RefusedError` that names the first
state found, and no file is written. The names are:

| refused name | state |
|---|---|
| `runtime.children` | more than one process |
| `runtime.pending_exec`, `runtime.precompile_tasks`, `runtime.execution_prepare_task` | an exec or a precompile or prepare task in progress |
| `process.exited` | the initial process has exited |
| `run.display_callback_deadline`, `run.display_urgent_callback`, `run.diagnostic_svc_spin` | a display callback or the SVC spin diagnostic in progress |
| `run.stopped_before_ticks` | the run stopped before the tick count |
| `notify.foreign_registration` | a Darwin notify registration of another process |
| `mem.file_mappings`, `memory.file_mapping_unreadable`, `memory.file_writeback` | a file mapping that cannot be saved |
| `memory.tracked_write_ranges`, `memory.write_tracked_pages`, `memory.exclusive_write_tracking` | write tracking in progress |
| `memory.mapping_leases` | a mapping lease is held |
| `memory.shared_writable`, `memory.page_without_backing` | a shared-writable page, or a page without backing |
| `cpu.active_executor` | a CPU is executing |
| `userland.pending_continuations`, `userland.deferred_guest_calls`, `userland.thread_callbacks` | userland HLE work in progress |
| `display.host_surface` | a host display surface |
| `surface.backings`, `surface.shared_objects` | graphics surfaces with host backings |

Coverage is checked before the state is written. `require_covered_members`
(`src/kernel/include/kernel/snapshot_ledger.hpp`) requires that every populated snapshot member has a ledger entry that
is saved or wired. A populated member with no entry is refused by name.

## Not in a snapshot

- Translated code. A restored run translates the code it executes again.
- The device key store. It is `key-store-v1.key` under `.emulator-device-state/<rootfs name>/`, outside the rootfs and
  outside the file (`src/runtime/emulator_session.cpp`).

## Round-trip tool

`tools/snapshot_round_trip.lua` checks that a restore gives the same machine:

    ./xmakew l -P . tools/snapshot_round_trip.lua --rootfs DIR [--emulator EMU] [--binary GUEST] [--ios-build CODE]
                                             [--save-ticks N[,N...]] [--ticks N] [--time-scale S] [--work DIR]

For each save tick N, it saves a snapshot at N, boots a clone of the rootfs cold to `--ticks`, restores the snapshot on
a second clone to `--ticks`, and requires the cold and the restored snapshots to be identical. The save ticks and
`--ticks` are multiples of 2^20, and every save tick is below `--ticks`. Every run takes the key store of the first save,
because the key store is random per device state. The clones use `cp -c`.
