# Keeping the engine current

The engine is upstream WebKit at the commit named in `packages/w/webkit/xmake.lua`,
with this port as the ordered series of commits on branch `patched/2026.09.14` of `revenant-ios/WebKit`. The steps
for moving the base are in [maintaining.md](../../guides/webkit/maintaining.md). This
page says what the port changes, and what an update has to keep.

## What the port changes

- **JavaScriptCore.** The 32-bit engine that upstream removed: the ARMv7 LLInt, the
  32-bit JSValue, the ARMv7 and Thumb-2 assembler, the 32-bit baseline JIT and DFG, and
  the ARMv7 Yarr JIT. Commits 4 to 9 of the series carry it, and [armv7-jit.md](armv7-jit.md)
  lists them. Commit 5 also carries the device's runtime tuning.
- **WebKitLegacy.** The WebKit1 API. Upstream keeps it but does not build it for iOS.
  The port reinstates it and adds the build plumbing.
- **bmalloc.** The allocator's iOS 6 variant, self-contained.
- **WebCore and the platform layer.** The adaptations to a 2012 system: the CoreGraphics,
  CoreText and AVFoundation calls that iOS 6 lacks, the 512 MB memory policy, the networking
  and storage, and the WebGL backend on EAGL.

## Two kinds of change

- **Inside the series**: a security or stability fix from upstream on the same base. The
  fix goes into the commit whose concern it touches, or into a new commit on the branch, and the
  branch is pushed to the fork.
- **A base move**: the series is applied to a new upstream commit. Conflicts land where
  upstream changed a file that the port also changed. `frameworks/WebKit/tools/port_delta.lua`
  lists those files. `git rerere` records a resolution, so a merge that is redone
  replays the earlier resolutions.

## Guards

A hunk that is subtle, and sits in code upstream changes actively, carries a
`WEBKIT_IOS6` guard. A reader of a conflict can then tell which side is the port. Whole
files are not wrapped mechanically, because a wrapper can change the meaning of a file
that is not guarded for a reason.

## What an update must keep

These are the places where a carried change is easy to lose or to break. Each one is a
rule for the carried code.

- **LLInt callee saves.** `copyCalleeSavesToBuffer` and `restoreCalleeSavesFromBuffer`
  have an ARMv7 arm. On ARMv7, r10 holds the metadata table and r11 the bytecode
  pointer. The buffer is scanned conservatively by the collector, so both registers must
  be stored and restored. A missing arm stores nothing.
- **LLInt prologue.** On ARMv7 the prologue pushes `lr` and `cfr` separately. The tier-up
  path pops both, in the same order as the push.
- **Cleared 32-bit slots.** A cleared slot must hold the empty tag. `gcSafeZeroMemory`
  writes the 64-bit empty value, so it is not valid for a 32-bit JSValue slot.
- **Yarr.** When upstream's version of a file only deletes the 32-bit arm and adds
  nothing, the port's file is already the superset, and it is kept. When upstream's
  version adds real work and also deletes the 32-bit arm, upstream's file is taken, and
  the 32-bit arm is restored into it.
- **Varargs.** `Options::maximumVarargsForInlining` is set to 0 on the 32-bit engine
  (commit 5 of the series), so a call with spread arguments is not inlined.
- **WebGL.** The framebuffer blit extension is not required. Without it, surface copies
  fall back to reading the pixels back (commit 19 of the series).
- **Reverse-applied removals.** A reverse-applied upstream removal reintroduces
  `#if USE(JSVALUE64)` guards, and trunk no longer defines that macro. See
  [armv7-jit.md](armv7-jit.md).

## Checks after a base move

The device suite is the acceptance test: `frameworks/WebKit/tests/device/run.lua` runs
numeric checks on the phone. An update that touches an area the suite does not cover
adds a check to the suite first.

JSC's own stress directory is run on the phone with `JSC_useDollarVM=true`, one file at a
time, so that each test's exit status is recorded:

```sh
for f in *.js; do jsc $f; echo $?; done
```

An exit status of 137 means the test outlived its slot. Exit status 3 means the test
asks for harness options that the runner does not pass. Any other non-zero status is a
signal or a failure to triage.
