# revenant

revenant builds modern apps for old iOS devices (iPhone 3GS to 4S, iPad 1 and 2, iPod touch) with xmake. Docs:
`docs/README.md`.

## Build and check

- Use the released xmake (`set_xmakever` in `xmake.lua`): `xmake f -P . -p iphoneos -a armv7`, then `xmake build -P . <target>`.
  Packages install where xmake puts them (`~/.xmake`, or `XMAKE_GLOBALDIR`).
- Host tests: `xmake test -P .`. Before them `xmake show -P .` must print `plat: macosx`, else
  `xmake f -P . -c`. `nothing to test` with exit 0 is not a pass.
- Device, emulator or firmware tests: `xmake f -P . --tests=device`.
- Before every push, the host tests pass.

## Layout

- A component holds `xmake.lua`, `README.md`, `src/`, `include/`, `tests/`, `examples/`, `tools/`; its docs are in
  `docs/<tutorials|guides|reference|explanation>/<component>/`, indexed in `docs/README.md`.
- Agent files live only at the top: skills in `.claude/skills/`.
- Components use each other through the build graph, never by a path into the other's folder.
- Third-party code is a package, `packages/<letter>/<name>/`, pinned by url and commit or checksum, never a committed
  copy. Our changes to it are commits on a `patched/<upstream tag>` branch of its fork in the revenant-ios
  organization, and the recipe pins that commit; a package's identity is its pin, so no recipe hashes files of this
  repository.
- Our own tools that are not part of the toolchain (emulator, recompiler, firmware-tools) live in their own
  repositories in revenant-ios; revenant takes each as a package pinned to a commit.
- What takes long to build is built once, published as a release of its fork or repository, and downloaded by its
  recipe (llvm).
- One commit per component a change touches.
- Scratch goes to `.cache/scratch/<task>/`, worktrees to `.claude/worktrees/<task>/`. Tests never use `/tmp`.

## Code

- Speed and memory on the A5 are correctness: a hot-path change carries a before and after measurement.
- Fix the cause where it is: no stubs, hard-coded answers, special cases for one test, silenced errors or loosened checks.
- Before every change, ask whether it is a crutch: a script doing by pattern what needs reading, a workaround, a
  hard-coded value, a special case, a copy of a standard tool, a manual step over a broken one. If it is, find another way.
- A backport implements what iOS 6 lacks with what iOS 6 has. An error, no-op or fixed answer stands only where the
  hardware is missing, and then it is the one Apple gives on that hardware.
- Source files carry no comments, except licence notices and lines a tool reads.
- Applications live outside revenant; an application changes its pin, never its source, to take a new revenant.
- Upstream build scripts run as shipped and are never ported. Every upstream is pinned to an exact version.
- Reuse open-source code only under MIT, BSD, Apache-2.0, zlib or public domain, with its licence in `LICENSES/` and
  `REUSE.toml`. GPL, LGPL and leaked code is read, never copied.

## Git

- No rebase, amend, reset, stash or force push. Commit messages are in English.
- A branch is short-lived: merged or deleted, local and remote, with its worktree, in one step.
- Nothing personal or secret is committed (phone numbers, device identifiers, Wi-Fi names, accounts, keys). Tracked
  files hold no path of this machine.

## Machine and devices

- Stop only processes you started, by pid. Volumes, partitions, quotas and system settings change only after the
  owner's explicit yes.
- Never print a Wi-Fi password or a login number. Never touch the owner's data, photos, files or accounts.
- Remove a test app, probe, its data and any screenshot when its check is done.

## Skills

- `device-session`: a real jailbroken iPhone or iPad.
- `emulator-session`: the emulator and `xmake emulate`.
- `webkit`: the WebKit port's Safari substitution on the phone.
