# Guest memory under parallel execution

With more than one guest core (`guest_processor_count > 1`), the address space runs in parallel access mode.
`AddressSpace::set_parallel_access` is called for the initial process and for each forked child, before their CPUs
are created.

## Access tables

The JIT reads and writes guest memory directly through two page tables of host pointers,
`jit_read_page_table` and `jit_write_page_table`. A null entry sends the access to the memory callback.

- Entries are stored with an atomic pointer store (`store_jit_entry`, `std::atomic_ref`). The JIT reads them with
  plain loads, which on arm64 are single-copy atomic for an aligned pointer.
- A read entry is set for a mapped, readable page that is not shared-writable and whose backing does not track
  shared writes.
- A write entry is null for every page that needs each store to reach the emulator: a shared-writable page, a
  file-cached page, a copy-on-write page that is not shared-writable, a page with tracked write ranges, a page with an
  exclusive reservation, and a published code page (`refresh_jit_page_locked`).

An access that the tables do not serve calls the callback. `jit_slow_path_reason` classifies it as one of: `Exclusive`,
`Misaligned`, `TableDisabled`, `Unbacked`, `CodeWrite`, `ReservationWrite`, `FileOrCopyOnWrite`, `SharedWrite`,
`Unmapped`, `ParallelChecked`, `Other`.

## Exclusive monitor

- A load-exclusive (`MemoryReadExclusive`) tracks its granule (`track_exclusive_access`).
- A store-exclusive is a compare-and-exchange against the value its load-exclusive read (`write_exclusive`), so it
  fails when the value differs.
- Writes that reach the address space advance the page's `write_generation`.

Difference from ARM: a direct store (one that goes through the table, not the callback) that writes back the reserved
value inside the reservation window does not fail the store-exclusive. On ARM the same sequence fails it, because
another observer's write to the reserved address clears the monitor whatever value it carries. The runtimes that use
the monitor (libdispatch, OSAtomic, pthread) use value-checked compare-and-swap loops and retry on either result.

## Retirement

Under parallel access, a page backing that is removed (unmapping, a copy-on-write break, file eviction) is not freed at
once. `retire_page_backing_locked` moves it to the retire list. `reclaim_retired_backings` releases the list when a
prepared runtime runs, after every guest core has returned to the host since the retirement (`GuestQuiescence`).

A backing held only by the retire list is not an owner: the copy-on-write decision counts owners without the retire
list's reference (`page_backing_owner_count_locked`), so retirement does not add a copy.

## Code publication

Before a page becomes code, `publish_code_page` nulls its write entry under the write lock and waits until every other
guest core reaches a safe point (a block boundary). The wait runs without the address-space lock, so a core that is
waiting for that lock can still reach its safe point. After publication, stores to the page take the callback, and a
store to translated code is handled there.

## Where it lives

- `src/foundation/address_space.cpp`: `set_parallel_access`, `refresh_jit_page_locked`, `store_jit_entry`,
  `publish_code_page`, `GuestQuiescence`, `retire_page_backing_locked`, `reclaim_retired_backings`.
- `src/foundation/cpu.cpp`: the exclusive callbacks (`MemoryReadExclusive`, `MemoryWriteExclusive*`) and the slice scope
  of `GuestQuiescence`.
- `src/runtime/emulator_session.cpp`: the call to `reclaim_retired_backings`.
