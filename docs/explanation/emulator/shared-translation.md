# Shared image slab: translating the shared region once

## Why it is safe to share

Emitted code is state-relative, not address-baked. A native code slab is refused unless the runtime state it must not
bake in is handed over as link cells (`a32_interface.cpp` in Dynarmic: "shared native code slab requires linked runtime
state"). The emitted code loads those pointers from the JitState: the callbacks, the lookup function, the page tables and
the exclusive monitor. So the CPUs of one process share one slab, and processes can share one too.

Blocks are keyed by guest address. Two processes can hold different code at the same address, so one slab for all of
memory is not valid. Sharing is therefore restricted to the shared cache, which the kernel maps from one file at a
fixed address in every process.

## Layout

- One machine-wide image slab, a `Dynarmic::A32::NativeCodeSlab` (`machine_image_slab` in `src/foundation/jit_artifact.cpp`),
  is created when the image region is set (`set_machine_image_code_region`, called from `src/runtime/emulator_session.cpp`).
- The image region has two ranges: the shared region from the Darwin address layout, and the `__TEXT` of the system
  dynamic linker `usr/lib/dyld` in the rootfs (`dynamic_linker_text_range`).
- Each `Jit` keeps its own process slab and takes the image slab beside it (`config.image_native_code_slab` in
  `src/foundation/cpu.cpp`).
- A range invalidation inside the image region is machine-wide: `request_machine_image_cache_range` invalidates the
  image slab, so every process drops the block.

## Private contexts

An `ExecutionContext` that invalidates a range inside the image region becomes private (`image_private_`). A private
context gets no image slab (`machine_image_code_slab_for` returns null), and its `Jit` is rebuilt at the next run
boundary (`service_pending_shared_invalidation`). Clean processes keep the slab. This rule keeps a process that writes
its private copy of a shared page from publishing that code to other processes. The copy-on-write detach and the
userland HLE trampolines (`src/foundation/userland_hle.cpp`) both write guest memory, so both are covered by it.

## Dynamic linker

While the image slab is on, an executable whose dynamic linker is not `rootfs/usr/lib/dyld` is refused at load
(`src/foundation/process_loader.cpp`), with the error that names `--no-shared-image-slab`.

## Options

- `--shared-image-slab` is the default. `--no-shared-image-slab` turns the image slab off.
- `--image-slab-mib N` sets the slab size, from 8 MiB up to the native slab maximum. It needs the image slab.
- The boot prints `[jit] image-slab-mib=` with the size, or `shared` when no size is given.

## Tests

The unmapping and protection paths of the kernel (`src/kernel/kernel.cpp`) call `Cpu::invalidate_cache_range`, which
reaches the image slab in the same way as a write. `emulator/tests/unit/image_slab_test.cpp` calls
`ExecutionContext::request_cache_range` directly, not through those kernel paths.
