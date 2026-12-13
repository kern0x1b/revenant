# Contributor guide: the recompiler

The recompiler takes a compiled 64-bit (arm64) iOS application and turns it into a 32-bit (armv7) binary that runs unmodified
on iOS 6, by lifting arm64 machine code to LLVM IR, rewriting the Objective-C metadata and data segments for the 32-bit
runtime, and re-emitting armv7 against a small support runtime plus generated ABI bridges. The repository's root `AGENTS.md`
applies.

[How it works](../../explanation/recompiler/how-it-works.md) describes the pipeline, and
[build and translate](build-and-translate.md) the commands.

## Layout

| Path | What it is |
| --- | --- |
| `recompiler/xmake.lua` | The component's part of the revenant xmake project, included from the top `xmake.lua`: the targets `xlate` and `xlgen`, the corpus and benchmark targets, and the dependencies. |
| `recompiler/src/xlate/` | The lifter: arm64 to LLVM IR, jump-table recovery, Objective-C metadata and data-bind rewriting, and the `lifted.bc` output (target `xlate`). Also `xlgen`, which generates the guest-to-host ABI bridges from the SDK headers (target `xlgen`). |
| `recompiler/src/runtime/` | The armv7 support runtime: message routing, block bridging, weak references, ivar-layout reconciliation, Objective-C compatibility shims. Compiled per translation, because it includes the state header xlate writes for each app. |
| `recompiler/src/loader/`, `recompiler/include/` | The loader that an app links to load a translated library, and the headers shared by the loader, the runtime and the translator. |
| `recompiler/tools/` | `translate.lua` and `ipa.lua`, the pipeline; `env.lua` (tools and paths from the xmake configuration), `macho.lua` (the Mach-O edits), `corpus.lua` (shared by the corpus checks), `imports.lua` and `absent_on_target.lua`, and `coverage.lua`, which lists the instructions xlate leaves unlifted in an image. |
| `recompiler/tests/` | Small self-contained test programs and apps: the translator's regression suite. [The corpus](../../reference/recompiler/corpus.md) says what each check proves. |
| `recompiler/tools/perf/` | The on-device translated-versus-native benchmark. |
| `targets/<app>/` | Not tracked. A real-world app's folder lives only on the disk that builds it. Everything under it (`*-out*`, `*-arm64`, `*.app`, `*.ipa`, `*.log`) is generated or investigative material. Never read it as source, never grep it wholesale, never move it. |

Rellume, farmdec and BlocksRuntime are packages of the package repository, pinned by commit with our changes as patches.

## Conventions

- Keep translator changes **universal**: a fix must work for any input binary, not be special-cased to one app. App-specific
  behaviour belongs in `targets/<app>/`, not in `recompiler/src/xlate/` or `recompiler/src/runtime/`.
- Missing target-OS APIs are **reported, not stubbed** by the translator. They belong to the backports. When a target needs a
  backport that does not exist yet, route the request to the backports and do not write a stub in `recompiler/src/runtime/`.
- Scripts are Lua run by `./xmakew l -P .`. The recompiler has no shell or Python scripts of its own.
- Git is forward only, as the root `AGENTS.md` says.
- **Git holds source only.** Run output (device crash logs and syslogs, screenshots, message traces, script output such as
  `report.txt`, `imports.txt` or `results.txt`, generated tables, survey dumps) goes to `.cache/scratch/<task>/`, never into a
  commit or the revenant tree, and is deleted when the task ends. Record a finding in a commit message, or in a doc. Before
  committing, read `git status` and `git diff --cached --stat`: a new file that a script or a device wrote is not source.
- Device identifiers (UDIDs, crash-log keys) and screenshots do not go even into scratch notes. Delete a screenshot once it has
  verified the state it was taken for.

## The revenant addon

- Check a toolchain version only in an `XMAKE_GLOBALDIR` of your own. An addon install into the shared store becomes the
  machine's `active` version, so it changes it for every project.
- The payload under `.cache/xmake-global/.xmake/addons` is never edited by hand: no copying files into it, no
  `xmake addon --remove`.

## Devices and the emulator

The test devices are a jailbroken iPhone and a jailbroken iPad, both on iOS 6.1.3. A device session follows the skill `device-session`
(`.claude/skills/device-session/SKILL.md`). The emulator is reached through the skill `emulator-session`
(`.claude/skills/emulator-session/SKILL.md`).

A test device may carry a personal account. Never read, log or forward its content, and close any app a check opened on it.
