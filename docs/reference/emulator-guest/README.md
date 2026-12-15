# EmulatorGuest

The component is [frameworks/EmulatorGuest](../../../frameworks/EmulatorGuest/README.md).

| Program | What it does |
| --- | --- |
| `revenant-runner` | the runner: looks services up in the device's bootstrap port, spawns programs and reads the device's system information (`sysctl`, `utsname`) |
| `revenant-sblaunch` | launches an application through the launch function of SpringBoardServices, which it loads by `dlopen`, and times the launch |
| `revenant-shot` | takes the device's screen with `UIGetScreenImage` and writes it as a PNG to the path it is given |

Package: `emulator-guest` (`revenant@emulator-guest`), which installs the three programs built from `src/guest/`. The entitlements
of `revenant-sblaunch` are in the same folder. The guest links the platform frameworks of the device (CoreFoundation,
Foundation, UIKit), so it stays in this repository and not in the toolchain.

The emulator that runs the guest is the package `emulator` in [the toolchain](https://github.com/revenant-ios/toolchain). The
emulator include of a project, `--emulate=y`, requires both. See [the emulate guide](https://github.com/revenant-ios/toolchain/blob/main/docs/guides/toolchain/emulate.md).
