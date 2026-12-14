# Contributor guide

Orientation for anyone working on this repository. Read it before making changes.
The task playbooks are the skills under revenant's `.claude/skills/` (`webkit` and
`device-session`). This guide is the map.

## What this is

A modern WebKit engine built from source for **armv7 / iOS 6.1.3** (iPhone 4S), and the
machinery that runs it. The engine is used in two ways:

1. **Standalone app**: the engine hosted in `frameworks/WebKit/examples/webview-host/`. Built by
   `xmake build -P . RevWebViewHost`, against the prefixed variant of `webkit-engine`.
2. **Safari substitution**: the engine dropped underneath the phone's Mobile Safari by a
   MobileSubstrate tweak.

## The Safari substitution: three artifacts

The engine lives in the dyld shared cache and is not replaced on disk. A loader is injected into
the launching app, sets `DYLD_FRAMEWORK_PATH` and `DYLD_INSERT_LIBRARIES`, and re-execs. The second
launch loads the port's engine.

| Source | Built by | On device | Job |
| --- | --- | --- | --- |
| `src/platform/safari/rev-safari-tweak.c` | target `RevSafari`, in `src/platform/safari/xmake.lua` | `/Library/MobileSubstrate/DynamicLibraries/RevSafari.dylib` | The **loader**: re-execs enabled apps, skips SpringBoard. |
| `src/platform/safari/safari-compat.mm` | target `rev-safari-compat` | `/private/var/revenant/lib/rev-safari/rev-safari-compat.dylib` | **Compat and hooks**: iOS 6 ABI stubs, bookmarks start page, WebAssembly, preference reads. Inserted by the loader. |
| `packages/w/webkit` and the fork's patched branch | package `webkit-engine`, its `stage/private/var/revenant/lib/rev-fw` | `/private/var/revenant/lib/rev-fw/*.framework` | The WebKit engine. |

The loader and the compat dylib are different files, and the package installs each in its own
place. Installing the compat dylib under the loader's name, or the reverse, makes Safari use the
system engine.

Paths in this table are relative to `frameworks/WebKit/`, except `packages/w/webkit`, which is at the top of revenant.

## The Settings pane

`src/platform/prefs/` builds `RevPrefs.bundle`, a PreferenceBundle built by the `RevPrefs` target in
`xmake.lua`. It writes the `space.kern0x1b.rev` preferences domain that the engine reads
(`NewTabStartPage`, `CustomURLEnabled`, `CustomURL`, `InjectedApps`). The cells are loaded from
`src/platform/prefs/Resources/Root.plist`.

## Rules

- **A header change needs a full build.** `ninja WebCore` builds one target, but `WebKit.framework`
  and `WebKitLegacy.framework` embed WebCore types by value. A class whose size changed in a WebCore
  header, deployed with only the rebuilt WebCore, makes those two frameworks read the old layout.
  The symptom is not a crash log: the engine initialises, Safari's chrome draws without text, and the
  process ends with no `REVCRASH` line and no crash report. After any header change, rebuild the
  whole `webkit-engine` package, which a change to the series of commits also does, then deploy.
- **Check load-time undefined symbols.** A dylib that links cleanly can still fail to load on iOS 6,
  silently: dyld stops, and in the Safari case Safari falls back to the system engine. After building
  an injected dylib, run `nm -u <dylib> | c++filt` and compare the linkage with the copy proven on
  the device (`otool -L`). The compat dylib framework-links Foundation, CoreFoundation, objc and
  sqlite. The loader links only libSystem and CoreFoundation.
- **An excluded engine source needs its feature gate off.** Do not drop a file from the build (a
  `// ios6:` line in `Source/WebCore/SourcesCocoa.txt`) and alias its symbols to
  `webkitIOS6MediaEngineUnavailable` in `src/compat/ios6_media_stubs.cpp` while the `HAVE_*` or
  `ENABLE_*` gate that calls it stays on. Turn the gate off under `WEBKIT_IOS6` as well, as
  `HAVE_AVASSETREADER` is in `Source/WTF/wtf/PlatformHave.h`. An alias that returns in a register and
  never writes a C++ return slot makes a live caller read garbage.
- **A new UIKit delegate selector needs a default.** Send it through `_UIKitDelegateForwarder` only if
  `WebDefaultUIKitDelegate` (`Source/WebKitLegacy/ios/DefaultDelegates/`) also implements it, empty.
  `_WebSafeForwarder` answers `respondsToSelector:` and `methodSignatureForSelector:` from its default
  target only, so without the default the send raises an unrecognized selector.
- **SpringBoard is boot-critical.** The Substrate filter is `Filter { Classes = UIApplication }`
  (`src/platform/safari/rev-safari.plist`), so the loader reaches every app. The loader returns
  at once for SpringBoard (`getprogname`), and does nothing for an app that is not in `InjectedApps`.
  Injection never touches SpringBoard.
- **Checking whether SpringBoard is alive**: `launchctl list | grep com.apple.SpringBoard`, or
  `killall -0 <process>`. The device has no `ps`, `head`, `tail`, `wc`, `uptime`, `nohup` or
  `timeout`, so trim output on the host. `/usr/bin/shot` confirms the UI.
- **Iterating on the Settings pane** needs no respring: redeploy the bundle, then `killall Preferences`
  and reopen it. A respring re-locks the device.
- **`/usr/bin/shot` always writes `/tmp/screenshot.png`** and ignores any path argument.
- **The engine is upstream plus a series of commits** (`packages/w/webkit`). A change to the engine is a commit
  on branch `patched/2026.09.14` of `revenant-ios/WebKit`. Make it in a clone of that fork on the branch,
  push the branch, and update the head commit in the recipe. Never edit the
  fetched source in the package cache: the next fetch discards it.

## Conventions

- **No personal data in the repo.** The device address and password live only in `device.env`, which
  is gitignored. Do not commit device credentials, IP addresses, hostnames, or absolute
  `/Users/<name>/...` paths. Use `$HOME` or placeholders in scripts and docs.
- **Commit messages** are plain, imperative, and describe the change. Keep the agent's
  `Co-Authored-By:` trailer.
- **Build artifacts** (`build/`, `*.dylib`, `*.a`, `*.log`) are gitignored and reproducible from the
  packages. Do not commit them.
- **Fixes for WebKit** are collected in [upstream.md](../../reference/webkit/upstream.md). They are
  sent upstream as one batch, after the engine is fully tested and when the owner says so.

## Where to look

- Build: `xmake f -P . -p iphoneos -a armv7 && xmake -P .` at the top of revenant. See
  [build-and-test.md](build-and-test.md). The engine's device filesystem tree is the `stage/` folder of the
  `webkit-engine` package.
- Packages: `xmake deb -P .` writes the root package, with the compat dylib, TLS and the Settings
  pane. `xmake deb -P frameworks/WebKit/src/platform/safari` writes the loader package, with the
  loader and the engine frameworks. The loader package depends on the root package. The two
  `control` files are in `frameworks/WebKit/src/packaging/` (`safari/control` for the loader). Both
  packages declare `revenant.restart` for MobileSafari and Preferences, and the packaging tool writes
  the `postinst` that kills them. The versions are `version` in `frameworks/WebKit/xmake.lua` and in
  the loader's `xmake.lua`.
- Deploy: `xmake device install -P .`, then `xmake device install -P frameworks/WebKit/src/platform/safari`.
  Each builds its package, runs `dpkg -i` on the phone that `device.env` names, and refuses a `.deb`
  whose app would replace another bundle identifier. The root goes first.
  The `postinst` kills MobileSafari and
  Preferences. The engine loads when an injected app launches, so a new one needs the browser restarted.
  A respring would re-lock the phone.
- Tests: `frameworks/WebKit/tests/device/run-batteries.lua` and `frameworks/WebKit/tests/device/*.lua`, run with
  `xmake l -P .`. The host tests are `xmake test -P .`; the ICU checks need `xmake f -P . --webkit_host_tests=y` first, and `frameworks/WebKit/tests/packaging` runs in every host configure.
- Documentation: the guides beside this file, the explanations in [`docs/explanation/webkit/`](../../explanation/webkit/),
  and the reference in [`docs/reference/webkit/`](../../reference/webkit/). The index is in
  [`docs/README.md`](../../README.md).
- Playbooks: `.claude/skills/webkit/SKILL.md` and `.claude/skills/device-session/SKILL.md`.

## Repository layout

Paths are relative to `frameworks/WebKit/`.

```
examples/webview-host/  The standalone application: the embeddable host for the web view
src/                    The port's code: its packages, modules, compat library, platform targets and licence
  compat/       Symbols iOS 6 does not have, built into libios6compat.a
  device-tools/ The webkit-device-tools package: the phone's probes, their C sources and entitlements
  modules/      What the engine package does: options, checks, staging, the carry manifest
  packaging/    The package's control file; the postinst is generated from revenant.restart
  platform/     The tweak, compat and TLS dylibs and the Settings bundle, xmake targets
    safari/     The Safari substitution: the loader, the compat/hooks, WebAssembly and TLS sources
    prefs/      The RevWebKit Settings PreferenceBundle
    device/     What is installed on the phone beside the engine
  LICENSE       The licence of the port's code, shipped in its packages
tests/          The numeric device suite and JS conformance checks (device/), the ICU host checks (host/),
                the webkit-engine package test (packaging/), and the symbol gate's fixture test (gate/)
  data/         Reference data the checks read: carry-manifest.txt, carry-symbols.txt, device.env.example
tools/          The maintenance scripts on the host; the device probes are in device-tools/
xmake.lua       The member: its packages, targets, checks and host tests
```

The documentation is in `docs/`, at the top of revenant. The engine is `packages/w/webkit`: an
upstream commit and the series of commits. The libraries that iOS 6 cannot supply are packages beside it.
