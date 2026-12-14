---
name: device-session
description: Use when a task has to run on a real jailbroken legacy iPhone or iPad (iOS 6) instead of the emulator: claim the device, run a command, copy files, read its log, take a screenshot.
---

# Real device

Run from the top of the checkout with `./xmakew`. The device's address is in `device.env` (or `device.NAME.env` with
several devices); git ignores both. Template: `frameworks/WebKit/tests/data/device.env.example`. A new worktree has
none: copy the main checkout's, never commit one. Variables: `DEVICE_HOST`, `DEVICE_PORT`, `DEVICE_UDID` (USB tunnel
and claims), `DEVICE_PASSWORD` (unset for an SSH key).

## Claim first

Every device action refuses a device another holder has claimed.

- `export REVENANT_DEVICE_HOLDER=<your name>` for the shell.
- `./xmakew device list`: devices, UDIDs, tunnel ports, claims.
- `./xmakew device --minutes=30 claim`: check its exit code before a run. `-d NAME` picks `device.NAME.env`.
- `./xmakew device release`: erases `/var/root/revenant-scratch/<holder>/` on the device, then drops the claim.

Claims live in `~/.revenant/devices`, shared by every worktree.

## Lock again

A session that unlocked the device locks it before it ends, in the same turn that releases the claim, even when the
run failed: `./xmakew device run '/private/var/revenant/libexec/revenant-unlock lock'`. `revenant-unlock status` prints `locked`,
`unlocked` or `passcode`.

## Run, log, copy

- `./xmakew device run "<command>"`: as root over ssh; `-s SECONDS` raises the limit. The device has no `ps`, `head`,
  `tail` or `wc`: trim on the host with `| tail`.
- `./xmakew device log [TEXT]`: syslog for `-s` seconds (default 15), filtered to TEXT.
- `./xmakew device install`: builds the package and runs `dpkg -i` on the device.
- Copy: `./xmakew l frameworks/SwiftUI/tools/device.lua copy LOCAL REMOTE` and `fetch REMOTE LOCAL`. Local files go
  under `.cache/scratch/<task>/`.
- Files on the device go only in the holder's folder `/var/root/revenant-scratch/<holder>/`, never `/tmp`, `/var/tmp`
  or `/var/mobile`. Remove big files right after the run.

## Screenshots and SwiftUI demo

- Screen: `./xmakew device run 'sleep 8; /private/var/revenant/libexec/revenant-shot /var/root/revenant-scratch/<holder>/screen.png'`, then fetch the PNG.
  A slow page needs 15 to 30 s.
- SwiftUI demo: `./xmakew build SwiftUIDemo`, then `./xmakew l frameworks/SwiftUI/tools/device.lua shots [--live | --gesture] SCENARIO...`.
  Pictures go to `.cache/scratch/<task>/swiftui/device-shots/`. Crash report: `... device.lua crash [REPORT.plist]`.
- The demo needs the platform package `org.revenant.backports` on the device: `dpkg -l | grep revenant` shows it.

## Is it alive, and which device

- `./xmakew device run 'launchctl list | grep com.apple.SpringBoard'`: a line means SpringBoard runs.
- `kex_exchange_identification: Connection reset` while the tunnel listens is USB rate-limiting, not a crash: slow down.
- "Permission denied" usually means the wrong device: `device run` raises `port P tunnels to X, not to Y`. Find the
  binding with `pgrep -fl iproxy` or `device list`. Never guess a port.
