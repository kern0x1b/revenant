# Contributor guide: the emulator

For whoever is changing the emulator, human or AI. The repository-wide rules are in the root `AGENTS.md`.

## What this is

An emulator that boots a legacy iOS firmware's own userland. It does not emulate hardware registers: it emulates an
XNU kernel (system calls, Mach, IOKit) and the devices the firmware asks about, and lets the firmware's real launchd,
daemons and frameworks run on top, on a JIT-translated ARM CPU (Dynarmic: revenant's `dynarmic` package, an upstream
commit with our patches, in `packages/d/dynarmic`).

[How it works](../../explanation/emulator/how-it-works.md) describes the pieces. [Build and test](build-and-test.md)
covers the build, the options and a boot.

## Layout

- `src/app/`: the verbs, the live control channel (`--control-stdin`), the SDL window; its headers are in `include/app/`.
- `src/`: the library. `src/runtime/` is the session, `src/kernel/` the BSD and Mach side of the kernel,
  `src/mach/` Mach messaging, `src/device_state/` what the firmware is told about the device, `src/foundation/` the
  address space and the CPU wrapper, and `src/graphics/`, `src/media/`, `src/network/`, `src/telephony/`,
  `src/bluetooth/`, `src/storage/`, `src/crypto/` the devices and frameworks the guest talks to, with `src/host/`
  for what they use on the Mac.
- `tests/guest/dns-probe/`: the guest DNS probe; `src/glsl/`: the GLSL shader compiler, a host tool.
- Nothing third-party is vendored ([the third-party notices](../../reference/emulator/third-party.md)). A change to
  Dynarmic is a new patch in `packages/d/dynarmic/patches/`, listed in that package.

## Things that bite

- **A guest second is slower than a device's.** Without `--time-scale 10`, the guest's own watchdogs and RPC deadlines
  can expire before a boot finishes.
- **Firmware jobs on iOS 6.1 come from a cache.** A LaunchDaemon plist added to `/System/Library/LaunchDaemons` never
  starts. Start a program from `/etc/launchd.conf` with `bsexec` instead, as described in [iOS 6.1.3](../../explanation/emulator/ios-6.1.3.md).
  `launchctl` waits for that program, so it must fork and let the parent exit.
- **An audio device the firmware needs must be described completely.** The 6.1.3 audio plug-in needs the Voice device's
  input stream (see [iOS 6.1.3](../../explanation/emulator/ios-6.1.3.md)). Describe devices from a registry dump of a
  real one, never from a guess.
- **A range invalidation must reach every block it covers.** Dynarmic's `equal_range` over a Boost interval map stops at
  the first of several overlapping blocks. The fix is in `packages/d/dynarmic/patches/0001-*.patch`. Any new lookup over
  overlapping intervals needs the same care.
- **A CPU fault becomes a guest signal.** `deliver_fault_signal` (`src/kernel/bsd/signal/frame.cpp`) sends SIGSEGV,
  SIGBUS, SIGILL or SIGTRAP to the guest. A process with no handler exits with that signal, which the exit line reports
  as `signal=`. No Mach exception is raised.
- **Names the emulator writes.** `.emulator-device-state` (the device state next to a run), `.emulator-cache`,
  `emulator-shared-cache-<uid>` in the temporary directory, and the label the device's class keys are derived under
  in `src/crypto/host/key_store.cpp`. Changing the last invalidates every saved device state.
- **Logs are the interface.** The toolchain reads the emulator's log lines (`[process] spawn-setexec`, `[cpu] fatal`,
  `[display] frame=`). Do not reword them without changing its reader.

## Conventions

- Every source file starts with the MPL-2.0 notice; keep it on a file you change or add.
- Commits: a plain imperative subject, and a body that says why, with the writing agent's own `Co-Authored-By:`
  trailer.
- No personal data in tracked files: no device addresses, host names or absolute paths.
