# revenant

## Build and check

- Use `./xmakew`, never the system `xmake`: `./xmakew f -p iphoneos -a armv7`, then `./xmakew build <target>`.
- Host tests: `./xmakew test -P .`; one component: `./xmakew test -P . 'toolchain_*/*'`.
- A device configure stays in the checkout, and then the test run prints `nothing to test` and exits 0, which is not a
  pass: `./xmakew show -P .` must print `plat: macosx`, else run `./xmakew f -P . -c`.
- Tests that need a device, an emulator image or firmware are declared only by `./xmakew f -P . --tests=device`, and
  fail naming what is missing.
- Before every push `./xmakew l -P . tools/prepush.lua` passes.

## Where things go

- A component holds `xmake.lua`, `README.md`, `src/`, `include/`, `tests/` (data in `tests/data/`), `examples/`,
  `tools/`; its documents are in `docs/<tutorials|guides|reference|explanation>/<component>/`, indexed in
  `docs/README.md`. `./xmakew test -P . repository/layout` checks it.
- No component has agent files of its own; skills live in the top `.agents/skills/`.
- A component uses another through the build graph (`add_deps` or the package name), never by a path into its folder.
- A framework target globs only `src/<Framework>/` itself: put tweaks and separately built sources in a subfolder.
- Third-party code is a package, `packages/<letter>/<name>/`: upstream by url and commit or checksum, our changes as
  `git format-patch` files in `patches/`, never a committed copy. Require it as `revenant@<name>`, or another
  repository's package of that name may be taken.
- One commit per component a change touches.
- Scratch goes to `.cache/scratch/<task>/`, worktrees to `.claude/worktrees/<task>/`. Tests use `fixtures.scratch()` or
  `workspace.fresh(name)`, never `/tmp`, `os.tmpdir()` or `os.tmpfile()`.

## Performance

A5 speed and memory are part of correctness: a change on a hot path carries a before and after measurement.

## Platform and applications

- revenant is the platform of applications that live outside it and are not named in it. What an application
  needs from revenant is an issue here; an application takes a new revenant by moving its own pin.
- An application's own source is never changed to fit revenant; the levers are the backport libraries and the
  toolchain.
- An upstream's own build and scripts (its Python, shell or perl, `gyb.py`) run as the upstream ships them and are never
  ported.
- The cause is fixed where it is: no stubs, hard-coded answers or special cases for one test, no silenced error or
  loosened check.
- Before writing an API or a tool, look for an open-source implementation. MIT, BSD, Apache-2.0, zlib or public-domain
  code is used with its licence in `LICENSES/` and `REUSE.toml`; GPL, LGPL and leaked code is read, never copied.
- Every upstream is pinned to an exact version; a build never fetches a newer one by itself.

## Git, the machine and devices

- No rebase, amend, reset, stash or force push. Commit messages are in English.
- A branch is short-lived: it is merged or deleted. Merging deletes it, local and remote, and removes its worktree in
  the same step; nothing is left that no running task uses.
- The repository is public: nothing personal or secret is committed (phone numbers, device identifiers, Wi-Fi names,
  account data, keys).
- Stop only processes you started, by pid. Volumes, partitions, quotas and system settings (`diskutil`, `mdutil`,
  `tmutil` and the like) change only after the owner's explicit yes; nothing temporary is left at the system level.
- Caches live once, in the shared cache (`REVENANT_CACHE`, by default `~/.revenant/cache`). A checkout's build folder
  is its own, `<cache>/build/<name>-<key of its absolute path>`, and lives as long as its checkout: it goes with the
  worktree, and a folder whose checkout is gone is found by `own_folders`. A checkout keeps only `.cache/scratch/<task>/`.
  `./xmakew test -P . repository/own_folders` refuses a checkout that holds a `build/` folder or a cache of its own, and
  a build folder whose checkout is gone. Never delete a cache a build will use again.
- Tracked files hold no path of this machine and no link to a file outside the repository; an upstream is named by
  its version or commit. Describing where a tool keeps its cache (`~/.revenant`, `~/.xmake`) is fine.
- Never print the Wi-Fi password or the login number; never touch the owner's personal data, photos, files or accounts.
- Remove a test app or probe and its data, and any screenshot, when its check is done; rnhost and the owner's
  apps stay installed.
