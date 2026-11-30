# revenant

## Build and check

- Use `./xmakew`, never the system `xmake`: `./xmakew f -p iphoneos -a armv7`, then `./xmakew build <target>`.
- Host tests: `./xmakew test -P .` with `REVENANT_PREBUILT=kern0x1b/revenant` and
  `REVENANT_PREBUILT_ONLY=llvm,swift,ld64`; one component: `./xmakew test -P . 'toolchain_*/*'`.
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
