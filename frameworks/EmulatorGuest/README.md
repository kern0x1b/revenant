# EmulatorGuest

The guest programs that the emulator runs inside an emulated device: `revenant-runner`, `revenant-sblaunch` (which loads
SpringBoardServices and launches an application) and `revenant-shot` (which takes a screenshot). They are built for the
device's own system, so they link the platform frameworks (CoreFoundation, Foundation, UIKit).

- `src/guest/`: the sources and the entitlements of the guest programs. The package `emulator-guest` installs them.

The emulator itself is the package `emulator` in the toolchain. The reference is in
[docs/reference/emulator-guest](../../docs/reference/emulator-guest/README.md).
