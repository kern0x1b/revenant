---
name: emulator-session
description: Use when a task needs an emulated iOS device instead of a phone: build the emulator from its repository, revenant-ios/emulator, and boot a firmware root filesystem with it, or run a port on the emulator with `xmake emulate`. Says what the emulator can and cannot prove. For real hardware, use device-session.
---

# Emulator

macOS arm64 hosts only. Two things share the name: the emulator program, which is its own repository,
github.com/revenant-ios/emulator, and `xmake emulate`, which runs a port on it (`packages/e/emulator/xmake.lua` pins the
emulator's commit).

## Build and boot

- From a checkout of revenant-ios/emulator: `xmake f -P . -y -m release`, then `xmake build -P . emulator`.
- The program is `build/macosx/arm64/release/emulator` in that checkout (EMU below). `EMU --help` lists the verbs, `EMU profile --list` the devices.
- Root filesystem: the `rootfs` folder of the `iphoneos-firmware` package, e.g. `xmake require -y "toolchain@iphoneos-firmware 6.1.3+iPhone4.1"`, then `xmake require --info` names its install folder.
- Boot a clone, never the shared tree, with `--time-scale 10` (required) and a wall-clock bound such as `perl -e 'alarm 300; exec @ARGV'`.
  Full example: `docs/guides/build-and-test.md` in revenant-ios/emulator.
- Read the boot log: `[cpu] fatal` is a guest crash; a rising `[display] frame=` means it draws; `[process] spawn-setexec` lists what launchd started.

## Port on the emulator: `xmake emulate`

Run from the port's directory after `xmake f -p iphoneos -a armv7 -y`:

- `xmake emulate install`: the port's packages into the emulated image.
- `xmake emulate launch BUNDLE-ID [tap X Y | drag X1 Y1 X2 Y2 | home | until-exit]`: launches the app through SpringBoard and writes `app-N.png`.
  `--emulate_firmware=6.1.3+iPhone4.1` at configure picks the firmware; the default is the one pinned for the architecture and `apple_minimum`.
- `xmake emulate run COMMAND`: for daemons (no `UIApplicationMain`). Verdicts: pass, fail, crash, timeout, boot-blocked.
- `xmake emulate log [TEXT]`, `xmake emulate shot [FILE]`, `xmake emulate clean [--all]`.
- Steps are in points, portrait, status bar included.
- Run folders are under `.cache/emulator/images.noindex/`; copy what you need into `.cache/scratch/<task>/`.

## What it proves

- It draws through SwiftShader, not a device GPU. UIKit text, layout, gestures, timing and GPU behaviour are checked on
  a real device (`device-session`).
- A pass says the app ran and drew, not that it drew the right thing: look at the snapshot. `held: deadline` is not success.
- There is no audio daemon: `kAudioSessionNotInitialized` is the emulator's, not the code's.
- Files in the image are not the bytes `xmake build` wrote (install strips and signs them). Never compare them with `build/` hashes.

## Traps

- `fail(spawn error 2)`: the command is not in the image; run `install` first.
- `checking for Xcode SDK ... no` is xmake's host check, printed on every configure, not a failure.
- `package(...) is being accessed by other processes` is a wait on the shared package store, not a failure.
