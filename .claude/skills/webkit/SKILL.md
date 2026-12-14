---
name: webkit
description: Use when building, deploying, testing or debugging the WebKit port's Safari substitution in frameworks/WebKit (loader, compat dylib, TLS, engine, Settings pane) on a jailbroken iPhone running iOS 6, including a Safari that fell back to the system engine.
---

# WebKit Safari substitution

Project: `frameworks/WebKit/`. Three artifacts: the loader `RevSafari`, the compat dylib `rev-safari-compat` and the
engine package `webkit-engine`. Map: `docs/guides/webkit/contributing.md`. Full sequence:
`docs/guides/webkit/build-and-test.md`. Run from the top of revenant with `xmake`; target armv7, iOS 6.0.

## Build

- `xmake f -P . -p iphoneos -a armv7`, then `xmake -P .`.
- `xmake deb -P .` writes the root package `space.kern0x1b.rev` (compat, TLS, Settings pane).
  `xmake deb -P frameworks/WebKit/src/platform/safari` writes `space.kern0x1b.rev-safari` (loader, engine). Build the root first.
- The engine is upstream WebKit plus the port's commits on branch `patched/2026.09.14` of `revenant-ios/WebKit`. Change a commit on that branch, never the fetched source in the package cache.
- Check a dylib before deploying: `otool -L` and `nm -u FILE | c++filt`. Each install name equals its deployed path.

## Deploy

1. Copy `frameworks/WebKit/tests/data/device.env.example` to `device.env` at the top and set the device's address (gitignored).
2. Take a device window, see `device-session`.
3. `xmake device install -P .`, then `xmake device install -P frameworks/WebKit/src/platform/safari`.

The loader and the compat dylib are different files: copying one over the other drops Safari to the system engine.
Installing keeps no backup, so keep the last good .debs. Settings pane: `xmake device run "killall Preferences; sleep 1; uiopen prefs:root=RevWebKit"`.
No respring is needed; the package's `postinst` kills MobileSafari.

## Test

- Host: `xmake f -P . --webkit_host_tests=y`, then `xmake test -P .`.
- On the device: `xmake l frameworks/WebKit/tests/device/run-batteries.lua [BATTERY...]` (JavaScriptCore batteries) and
  `xmake l frameworks/WebKit/tests/device/run.lua [HOST] [--port N]` (device pages). What each measures: `docs/reference/webkit/tests.md`.
- After a JavaScriptCore patch change, run the batteries too: pages rarely reach DFG.

## Confirm and debug

- The port's engine is active when the user agent reads `AppleWebKit/605`; the stock engine reports `536`.
- Safari on the system engine: `xmake device run "cat /tmp/rev-safari-tweak.log"` must show a `re-exec` line for MobileSafari.
  Then compare `ls -la` of `/Library/MobileSubstrate/DynamicLibraries/RevSafari.dylib` and `/usr/lib/rev-safari-compat.dylib`:
  a swapped pair shows there. dyld refuses a dylib whose linkage differs from the built one, silently.
- Code inserted into Mobile Safari lives under `/usr/lib`, never `/var/mobile`.
- Never delete a log while Safari runs; truncate it with `: > FILE`.
- Suspect the port's own patches before upstream WebKit or the device, and rule each out by measurement.
- Recovery: reinstall the last good .debs. A device that is stuck boots into safe mode with Volume Up (MobileSubstrate is off there).
- Touch and memory tools (`revtouch`, `revmem`): `docs/reference/webkit/tools.md`.
