# Carrying this port against a moving engine

The engine under this port is upstream WebKit's `main` at one commit. Upstream has
removed the ARMv7 JIT and the 32-bit JSValue representation: `main` has no
`LowLevelInterpreter32_64.asm`, no `ARMv7Assembler.h`, and no `USE(JSVALUE32_64)`
in `Source/JavaScriptCore/runtime`. The port carries that code itself; see
[armv7-jit.md](../../explanation/webkit/armv7-jit.md).

The port has to **own** that code rather than inherit it, and it has to **detect
early** when an upstream change breaks it, because upstream does not report it.

## The shape of the carry

| | |
| --- | --- |
| `packages/w/webkit/xmake.lua` | the pin: one commit of the fork, fetched by hash, whose history holds the base, one commit of upstream `WebKit/WebKit` `main` |
| branch `patched/2026.09.14` of `revenant-ios/WebKit` | the product: this port as an ordered series of commits, one per concern, each explaining in its message what it changes and why |
| the recipe's pin | the branch's head commit, so the series that builds is the series that was reviewed |

Base plus series is the whole engine. Applying the series to its base reproduces the
tree the port builds from. Split the series by concern, so that a conflict lands in one
subject at a time.

Two rules:

- **Upstream first for anything generic.** A fix that is not port-specific goes
  upstream, and the port stops carrying it.
- **Every carried change justifies itself in its commit message.**

The build runs WebKit's own Python generators as WebKit ships them, through
`-DPython_EXECUTABLE` that `frameworks/WebKit/src/modules/engine.lua` passes to CMake.

## What "owning" means: the carry manifest

An upstream change can break this port in three ways, and only one of them is loud:

1. **It stops compiling.** The build catches it.
2. **Something the port carries disappears silently**: a file upstream deleted, a
   feature flag that changed, a symbol that stopped being exported. Nothing catches
   this until the device behaves strangely or a page renders blank.
3. **Behaviour changes** under the same code. Only tests catch it.

For (2) a declarative manifest is checked before anything is built:

```sh
xmake l -P . frameworks/WebKit/tools/carry_check.lua [--tree DIR]   # reads carry-manifest.txt, fails with a list
xmake l -P . frameworks/WebKit/tools/carry_check.lua --paths        # the engine paths it reads, for a sparse checkout
```

Every engine build runs the same check on the patched tree before it compiles anything.
The manifest is `frameworks/WebKit/tests/data/carry-manifest.txt`.

What it asserts about a merged tree:

- **Files that must exist**, because the port cannot run without them:
  `assembler/{ARMv7Assembler,ARMv7Registers,MacroAssemblerARMv7}.h`,
  `MacroAssemblerARMv7.cpp`, `llint/LowLevelInterpreter32_64.asm`,
  `dfg/DFGSpeculativeJIT32_64.cpp`, `jit/JITOpcodes32_64.cpp`,
  `jit/CallFrameShuffler32_64.cpp`, `offlineasm/arm.rb`, the `bmalloc` iOS 6
  variant, the WebKitLegacy tree, the ANGLE EAGL backend the port carries.
- **Build facts that must hold**: `ENABLE_JIT` on and `ENABLE_C_LOOP` off for
  armv7, `USE(JSVALUE32_64)` reached by the armv7 configuration, the CMake
  entries that name the files above.
- **The symbol surface**, in `frameworks/WebKit/tests/data/carry-symbols.txt` and
  checked by `frameworks/WebKit/src/modules/symbols.lua` as a step of the system variant's engine
  build: every symbol the three frameworks leave undefined, and every Objective-C
  class they export by name. A *new* undefined symbol means an upstream change reached
  for API this system may not have, and dyld ends the process at load with no crash
  log. A lost exported class is the same failure from the other side, since UIKit and
  Safari link `WebView` and its siblings by name.
- **The guard census**: how many files carry `WEBKIT_IOS6`, by area. A merge that
  reverts a hunk of the port usually shows up here first, as a drop in one directory.

The manifest needs no compiler and no phone, and it answers "what did this merge
quietly take away".

### When the symbol gate fires

The gate is a question, not a verdict. It prints every new undefined import and judges
each one against the iOS 6.0 armv7 cache (the `iphoneos-firmware` package `6.0+iPod4.1`,
which the WebKit project requires). An import is accepted when the library its binary names for it, by the
two-level ordinal, exports the symbol in that cache. It is rejected otherwise, with the
reason. A flat-namespace import, an ordinal that names no library, or a library the
cache does not hold is rejected too. Only a rejected import needs a decision: a device
check that shows the device resolves it, then `frameworks/WebKit/tools/symbol_check.lua --pin`,
so the baseline records it. The judgement is `import_verdicts` in
`toolchain:modules/revenant/apple/dyld.lua`. `xmake l -P . frameworks/WebKit/tests/gate/symbols_test.lua`
tests it on fixtures and needs `REVENANT_LD64` set to the `bin/ld` of the
`revenant@ld64` package.

### The C++ library

The engine binds its C++ library as `@rpath/libc++.1.dylib`, while the iOS 6.0 cache
holds that library as `/usr/lib/libc++.1.dylib`. The gate therefore judges an import
bound to the `@rpath` name against the cache's `libc++.1` (`LIBRARY_ALIASES` in
`dyld.lua`). No other `@rpath` name is remapped, and an `@rpath` library the cache does
not hold is rejected. On the phone the name resolves to the carried `librev-c++` or to
the system `libc++.1`. The rule holds while `librev-c++` exports what the cache's
`libc++.1` exports for the engine's imports. For a new C++ import, check it with
`nm -gU` on the `librev-c++` build as well before pinning it.

A dependency on a library symbol newer than the system's version is refused at load
on the device, with no crash log and no output, and no build reports it. For example,
`crc32_z` comes from zlib 1.2.9, and the system's zlib is 1.2.5.

## The test pyramid, and what needs a device

| Tier | Needs | Cost | What it catches |
| --- | --- | --- | --- |
| 1. Carry manifest | nothing | seconds | our code deleted, a flag flipped, a guard reverted |
| 2. Host checks | Mac | seconds | ICU data damage, the CA bundle's pin, generated encoding lists |
| 3. armv7 build, then the symbol check | Mac | minutes | every API change upstream made to code we touch, and any new dependency on API iOS 6 may not have |
| 4. Device suite | the iPhone | minutes | UIKit, CoreText, CoreGraphics, the GPU, and whether pages actually paint |
| 5. Device long runs | the iPhone | tens of minutes | WebGL conformance, memory bands over cold launches, a crash sweep |

Tiers 1 to 3 test without a phone. The 32-bit JSValue representation and the ARMv7 JIT
have no host tier: a 32-bit ARM Linux JSCOnly build aborts during
`JSGlobalObject::init` under emulation.

The device is irreplaceable for what the manifest cannot describe and a Linux container
does not have: iOS 6 UIKit, this CoreText, this CoreGraphics, the PowerVR driver,
jetsam, and whether a real page paints. `tests/device/` measures that, and reports
numbers rather than screenshots.

## How an update runs

Moving the base happens in a clone of the fork, never in the package cache. A new upstream base is a new `patched/<date>` branch with the commits carried over, as the swift and llvm-project forks do:

```sh
git clone --filter=blob:none https://github.com/revenant-ios/WebKit.git webkit && cd webkit
git switch -c patched/<date> <new base commit>
git cherry-pick c70a794b03410d0a7e8e134d35441139dfc5d502..origin/patched/2026.09.14
git push -u origin patched/<date>
```

In order, stopping at the first failure that matters:

1. Cherry-pick the series onto the new base, one commit at a time, so each conflict lands in
   the concern its commit is about.
2. Push the branch, and put the branch's head commit in the recipe.
3. `frameworks/WebKit/tools/carry_check.lua` on the rebased tree, before a single file is compiled.
4. `frameworks/WebKit/tools/port_delta.lua` and `frameworks/WebKit/tools/carry_audit.lua` against the old tree: the delta,
   the guard census, and the files whose port markers thinned out in the move.
5. The armv7 builds against the pin. The prefixed variant, which the root project requires, runs the carry check,
   the export check and the compat audit. The loader project's build (`xmake deb -P frameworks/WebKit/src/platform/safari`)
   builds the system variant, which also runs the symbol check.
6. Host tests.
7. Deploy, then the device suite. If the phone does not answer, the move is unverified
   and must not ship.

Only a series that reached the end green replaces the one in the recipe. The scratch
branch may stay red while the work is in progress.

For triage during a merge, `port_delta.lua --unguarded` lists the changed files of an
area that carry no `WEBKIT_IOS6` guard, largest diff first:

```sh
xmake l -P . frameworks/WebKit/tools/port_delta.lua --unguarded Source/WebCore/platform
```

`carry_audit.lua REFERENCE [PATH ...]` compares, per file, the number of port markers
against a reference tree.

### Cadence

- **Per upstream release or release candidate**: move the base, tiers 1 to 4. Move at
  release points and keep each commit narrow, so that it moves independently.
- **Weekly**: upstream security fixes picked onto the series, then the full pyramid,
  with the device.
- **Before anything is published**: tier 5 as well.

How far the series is from upstream can be measured without moving it: cherry-pick each commit
in turn to a tree of the current `main` with `git cherry-pick --no-commit`, and count the files
each commit would conflict in.

A change that moves the base does not push on its own. Nobody has read a series that
has not been read, and only a device check makes it shippable.

## Tracking `main`

`git merge-tree` computes a merge without touching a working tree, so the cost of a
merge can be read before it is committed to. The base is one commit named in the
recipe, fetched from upstream. Every piece of the port, the 32-bit engine world
included, is a commit on the fork's branch. What a base change costs and the traps it
hits are in [core-update.md](../../explanation/webkit/core-update.md).
