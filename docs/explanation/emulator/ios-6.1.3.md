# iOS 6.1.3 under the emulator

Three parts of the emulator exist for iOS 6.1.3 and must stay in step with it. None of them patches a guest binary.

## Dynamic linker and invalidation

backboardd loads its HID plug-ins in sequence. MultitouchHID is unmapped and AutoBrightness is mapped at the same base,
so a range invalidation must reach every translated block that covers it. Dynarmic's `equal_range` over its block map
returns only the first of several overlapping blocks. The fix is in `packages/d/dynarmic/patches/0001-*.patch`: the
lookup walks the map from the start of the range. The same lookup applies wherever Dynarmic invalidates a range that
holds more than one block: `dlclose` and `dlopen` at one address, and self-modifying code that rewrites a page.

## Voice audio device

The VirtualAudio plug-in of 6.1.3 opens a route only after it finds an input stream on the Voice IOAudio2 device. Without
one, it throws inside `ProcessRouteConfigurationChange` while holding its state lock, and the lock is leaked, so
mediaserverd deadlocks. The emulator therefore publishes Voice as the iPhone 4S on 6.1.3 does, from a registry dump of
a real device (`src/kernel/iokit/audio/device_catalog.cpp`, `iphone_4s_device_catalog`):

- input stream 100 and output stream 200;
- 8 kHz, stereo, 16-bit as the current format, with the other formats listed;
- an I/O buffer of 3072 frames;
- input and output latencies 12 and 13, and safety offsets 48;
- selectors 300 (data source), 301 (destination) and 302 (clock).

The iPhone 4S profile (`AudioHardwareProfile::CodecBasebandVoiceRouting`) uses this catalog; the other profiles keep
their own. Not modelled: the buffer mapping options on every stream, the empty controls of Baseband and USB, the
exclusive access owner, and the registry order. The codec's input multi-selector (control 350) is not set during boot.

## Test runner

On 6.1.3 a LaunchDaemon added to `/System/Library/LaunchDaemons` is never started. launchd takes the system jobs from
the cache inside the dyld shared cache (`xpcd_cache.dylib`) and only stats the plists that cache lists. A device behaves
the same. `/etc/launchd.conf` is read at boot, and its `bsexec` line starts a program without a job plist:

    bsexec .. /private/var/revenant/libexec/revenant-runner --job /private/var/revenant/job

The toolchain's emulator module writes this line (`toolchain/modules/revenant/emulator.lua`). The runner forks, and its parent exits
so that `launchctl` returns.

## Tools for this target

- The `threads` control command prints each thread's `tid=` (what `thread_selfid` returns, the owner of a mutex) and
  r0 to r3 (`src/runtime/session_diagnostics.cpp`).
- `--watch-address ADDR` prints the frame chain of the writer of a guest address (`src/app/main.cpp`).
