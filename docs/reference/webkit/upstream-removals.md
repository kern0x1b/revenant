# Upstream removals the series depends on

This is the first step of moving the WebKit port from its base to a newer upstream
`main`. It lists what upstream removed or moved between the base the series is pinned
to and the target it must move to, which of the 34 patches break, and the upstream
commit that did it.

- **Base:** `c70a794b03410d0a7e8e134d35441139dfc5d502` (`main`, 2026-09-14), the commit in
  `packages/w/webkit/xmake.lua`.
- **Target:** `c8e53758f49d2e1afc4a28530275eba68f1c0649` (`main`, committed 2026-12-05).

The series is `packages/w/webkit/patches/`, 34 patches applied in order.

## Method

Both commits were fetched from upstream and checked out sparse, with the folders the
recipe checks out and nothing else. Each patch was applied with `git apply`:

1. **On the base, in order:** all 34 apply, with no conflict. This confirms the series is
   consistent with the pinned base.
2. **On the target, in order:** each patch goes through `git apply --check` on the tree
   the earlier patches left. A patch that fails leaves its files unchanged, so later
   patches are tested against that state.
3. **On the target, alone:** each (patch, file) pair is checked on the clean target tree
   with `git apply --check --include=<file>`. A pair that fails alone is a real break. A
   pair that applies alone is not, even if the patch fails in order.
4. **Classification:** each failing pair is classified by where its file is. In both
   trees and modified upstream: `M`. Only in the base: `R` if git's rename detection
   (raised so no rename is missed) pairs it with a new path, otherwise `D`. Only in the
   target: `A`, added upstream. In neither tree: `NEW`, created by an earlier patch.
5. **Commits:** for a removed or moved file, the commit is the last commit in the range
   that touched its old path, which is the removal or the move. For a modified file, the
   commit shown is the last commit that touched it. That is not always the commit that
   changed the lines the patch needs, so it is a pointer and not a proof.

Patch 0027 has no `---`/`+++` lines, only `diff --git` headers, so its file list comes
from those headers. Pairs were taken from the `+++ b/` lines and the `diff --git` lines
together.

Nothing was built, and no test was run. These are results of applying the patches.

## Result of applying the series

| Result | Base `c70a794b` | Target `c8e53758` |
| --- | --- | --- |
| Patches that apply in order | 34 of 34 | 5 of 34 (0023, 0026, 0028, 0030, 0034) |
| Patches that conflict in order | 0 | 29 |
| (patch, file) pairs that apply alone | — | 1019 of 1576 |
| (patch, file) pairs that fail alone | — | 557 of 1576 |

The 1576 pairs cover 1570 unique paths. Of the 557 failing pairs:

| Class | Pairs | Meaning |
| --- | --- | --- |
| `M` | 534 | the file is in both trees and upstream changed it, so the patch's context no longer matches |
| `R` | 12 | the file was renamed or moved upstream |
| `D` | 8 | the file was deleted upstream |
| `A` | 2 | upstream added a file the patch also creates |
| `NEW` | 1 | the file is created by an earlier patch (`Source/cmake/OptionsIOS6.cmake`, created by 0001 and named again by 0025) |

534 + 12 + 8 + 2 + 1 = 557.

## Each patch

The first conflicting file is the one git reports first when the patch is applied in order
on the target. Its commit is the last upstream commit that touched it in the range.

| Patch | Target in order | Pairs failing alone / pairs | First conflicting file | Upstream commit |
| --- | --- | --- | --- | --- |
| 0001 Configure the Cocoa port | conflict | 25 / 53 | `Source/JavaScriptCore/PlatformCocoa.cmake` | c58570300db |
| 0002 bmalloc allocator variant | conflict | 3 / 54 | `Source/bmalloc/CMakeLists.txt` | 1dc41a5f8b8 |
| 0003 WTF on the iOS 6 libSystem | conflict | 21 / 50 | `Source/WTF/wtf/Atomics.h` | 70078cdc74a |
| 0004 ARMv7 LLInt | conflict | 3 / 10 | `Source/JavaScriptCore/llint/LLIntOfflineAsmConfig.h` | f59345e04a8 |
| 0005 32-bit JSValue | conflict | 55 / 154 | `Source/JavaScriptCore/bytecode/AccessCase.h` | e1eeeb06cfb |
| 0006 ARMv7 assembler and baseline | conflict | 34 / 124 | `Source/JavaScriptCore/assembler/ARM64Assembler.h` (also deletes `jit/JITWorklistThread.*`) | 7738c799c1d |
| 0007 32-bit DFG | conflict | 33 / 63 | `Source/JavaScriptCore/dfg/DFGAbstractInterpreterInlines.h` | c2f2f8ec028 |
| 0008 B3, Air, FTL, Wasm build | conflict | 31 / 63 | `Source/JavaScriptCore/b3/B3LowerMacros.cpp` | 7738c799c1d |
| 0009 ARMv7 Yarr JIT | conflict | 1 / 5 | `Source/JavaScriptCore/yarr/YarrJIT.cpp` | c2f2f8ec028 |
| 0010 WebCore platform drawing and text | conflict | 45 / 110 | `Source/WebCore/PAL/pal/text/TextCodecASCIIFastPath.h` (deleted) | 7499dee756e |
| 0011 WebCore engine above the platform | conflict | 177 / 340 | `Source/WebCore/Modules/ShapeDetection/Implementation/Cocoa/VisionUtilities.mm` | cffbf66d63e |
| 0012 CoreGraphics colour | conflict | 4 / 16 | `Source/WebCore/platform/graphics/cg/GraphicsContextCG.cpp` | 5781aceeb23 |
| 0013 CoreText fonts and shaping | conflict | 3 / 14 | `Source/WebCore/platform/graphics/Font.h` | 2ec25130044 |
| 0014 Image formats | conflict | 6 / 14 | `Source/WebCore/loader/cache/CachedImage.h` | 5c7b00dba60 |
| 0015 AVFoundation media and capture | conflict | 12 / 38 | `Source/WTF/Scripts/Preferences/UnifiedWebPreferences.yaml` | 09acb8470ce |
| 0016 512 MB phone | conflict | 5 / 9 | `Source/WebCore/html/canvas/CanvasRenderingContext.h` | db5fbd107bc |
| 0017 Network and storage | conflict | 4 / 7 | `Source/WebCore/loader/mac/ResourceLoaderMac.mm` (moved) | bded892d33f |
| 0018 Web Crypto through OpenSSL | conflict | 5 / 11 | `Source/WebCore/PAL/pal/SourcesCocoa.txt` | 497d66b4675 |
| 0019 WebGL through ANGLE on EAGL | conflict | 9 / 27 | `Source/ThirdParty/ANGLE/src/libANGLE/renderer/gl/SurfaceGL.cpp` | a8180a263d1 |
| 0020 Scroll and touches | conflict | 6 / 10 | `Source/WebCore/dom/Document.cpp` | b37d97d8d45 |
| 0021 Mobile Safari embedder | conflict | 3 / 6 | `Source/WebCore/platform/ios/PlatformPasteboardIOS.mm` | cffbf66d63e |
| 0022 WebKit1 API links | conflict | 56 / 368 | `Source/WebKitLegacy/ios/WebCoreSupport/WebFixedPositionContent.mm` | c95c0ba164f |
| 0023 One-page description | applies | 0 / 1 | — | — |
| 0024 webkitglib 2.54 state | conflict | 10 / 18 | `Source/JavaScriptCore/b3/B3ReduceStrength.cpp`; 2 files upstream already added | c2f2f8ec028 |
| 0025 Keep the compiler | conflict | 1 / 1 | `Source/cmake/OptionsIOS6.cmake` (created by 0001, so a dependency) | — |
| 0026 XPC declarations | applies | 0 / 1 | — | — |
| 0027 XPC entitlement checks | conflict | 1 / 2 | `Source/WTF/wtf/cocoa/Entitlements.mm` | 0dea5ba29ec |
| 0028 WebKit1 headers | applies | 0 / 1 | — | — |
| 0029 WebCore headers by name | conflict | 1 / 1 | `Source/WebCore/PlatformCocoa.cmake` | c58570300db |
| 0030 ARKit | applies | 0 / 1 | — | — |
| 0031 Accessibility importance | conflict | 1 / 1 | `Source/WebCore/accessibility/cocoa/WebAccessibilityObjectWrapperBase.mm` | c02c914160d |
| 0032 libtool archive | conflict | 1 / 1 | `Source/cmake/OptionsCocoa.cmake` | f4d5529033d |
| 0033 CoreLocation cast | conflict | 1 / 1 | `Source/WebKitLegacy/ios/Misc/WebGeolocationCoreLocationProvider.mm` | 118667ff828 |
| 0034 Objective-C before compile flags | applies | 0 / 1 | — | — |

Patches 0025, 0029, 0031, 0032 and 0033 fail on one pair each. For 0025 that pair is a
dependency on 0001. For the others it is one hunk in a file upstream changed.

## Removals, moves and additions

These are the files the series touches that upstream removed, moved or added in the range,
with the commit that did it. Each was checked against the trees.

| Upstream commit | Date | Change | Files | Patches |
| --- | --- | --- | --- | --- |
| 6a719e0b40d | 2026-11-27 | Remove legacy worklists when HelperThreadPool is enabled by default (bug 331018) | `Source/JavaScriptCore/jit/JITWorklistThread.cpp`, `.h` deleted | 0006 |
| 7499dee756e | 2026-12-02 | TextCodecLatin1 decodes one byte at a time (bug 333914) | `Source/WebCore/PAL/pal/text/TextCodecASCIIFastPath.h` deleted | 0010 |
| 119dfcf94b3 | 2026-09-29 | Remove the PlatformCALayer LayerPool in favor of a more tuned IOSurfacePool (bug 296891) | `platform/graphics/ca/LayerPool.cpp` deleted | 0010 |
| ffa9df184d8 | 2026-09-22 | Move files not depending on the texture mapper to `platform/graphics/coordinated` (bug 324815) | `texmap/coordinated/CoordinatedPlatformLayer.cpp` and `.h`, `CoordinatedPlatformLayerBufferProxy.cpp`, `CoordinatedPlatformLayerBufferVideo.cpp` moved to `platform/graphics/coordinated/` (listed as renames at 100% similarity in this commit; the base-to-target diff shows the old `.h` path as deleted) | 0010 |
| f928aa6c324 | 2026-11-16 | Split `CoordinatedPlatformLayer.cpp`, adding a TextureMapper-only implementation (bug 331793) | adds `texmap/coordinated/CoordinatedPlatformLayerTextureMapper.cpp`; changes `platform/graphics/coordinated/CoordinatedPlatformLayer.cpp` | 0010 (see below) |
| d1ee989f735 | 2026-11-03 | Remove support for building with TextureMapper on GTK and WPE (bug 329558) | `texmap/coordinated/CoordinatedPlatformLayerBufferExternalOES.cpp`, `...BufferYUV.cpp` deleted | 0010 |
| 322caa92c88 | 2026-10-03 | Address Safer C++ static analysis warnings in WebCore/platform | `platform/graphics/ca/TileController.cpp` moved to `TileController.mm` | 0010 |
| 6725217f71d | 2026-10-29 | Move the Image family of classes out of platform (bug 329364) | `ImageFrameAnimator.cpp`, `BitmapImage.cpp`, `BitmapImageDescriptor.cpp`, `BitmapImageSource.cpp` moved to `loader/images/bitmap/` | 0010, 0014 |
| 21a41d91194 | 2026-10-27 | IFC cannot compute intrinsic widths for images in quirks-mode table cells (bug 328551) | `layout/integration/LayoutIntegrationCoverage.cpp` deleted | 0011 |
| c35ab44b35f | 2026-11-16 | Move painting classes to `rendering/paint` (bug 331790) | `rendering/TextPainter.cpp` moved to `rendering/paint/TextPainter.cpp` | 0011 |
| 5bf5d8de94b | 2026-10-18 | Move shared AVKit playback session files from `platform/ios` to `cocoa` (bug 327934) | `platform/ios/WebAVPlayerController.mm` moved to `platform/cocoa/` | 0015 |
| 118667ff828 | 2026-10-04 | Address Safer C++ static analysis warnings in WebKitLegacy folders (bug 326034) | `ios/DefaultDelegates/WebDefaultUIKitDelegate.m` renamed to `.mm` | 0015 |
| bded892d33f | 2026-10-17 | Move remaining shared WebCore mac files to `../cocoa` (bug 327831) | `loader/mac/ResourceLoaderMac.mm` moved to `loader/cocoa/ResourceLoaderCocoa.mm` | 0017 |
| 49740e93394 | 2026-10-15 | Cherry-pick 3cbf2f5adfe0 (rdar://184747619) | adds `bindings/js/JSHTMLMediaElementCustom.cpp` and `html/track/TrackOpaqueRoot.h` | 0024 |
| 0ac37768ce3 | 2026-11-02 | [WPE] Fix building WPE without multimedia support | modifies `bindings/js/JSHTMLMediaElementCustom.cpp` only | — |

About `f928aa6c324`: git's base-to-target diff pairs the old `texmap/.../CoordinatedPlatformLayer.cpp`
with the new `CoordinatedPlatformLayerTextureMapper.cpp` as a rename (67% similarity),
and that pairing is the one the 0010 row above reports. The file is not a rename in
the commit that made it. `f928aa6c324` creates it as a split of the `coordinated/`
file that `ffa9df184d8` moved.

The 20 files that are in the base and gone from the target are all in the table
above. The other 117 unique paths are new files the series creates. Source/cmake/OptionsIOS6.cmake
is among the 118 (patch, file) pairs, because 0001 creates it and 0025 names it too.

## ARMv7 and the 32-bit JIT

Under `Source/JavaScriptCore` and `Source/WTF` there is no file with ARMv7 in its name, in
the base or in the target, and no such file was added, deleted or renamed between them.
The check covers those two trees only. Across the whole checkout the base and the target
each contain 23 files with ARMv7 in the name: 8 in `JSTests/wasm/stress`, 2 in
`LayoutTests/imported/w3c`, 12 in `Source/ThirdParty/libwebrtc` and 1 in `Source/WebCore/PAL`.
Those are outside the JIT and the assembler and were not checked further.

The series creates the ARMv7 assembler and disassembler files itself
(`Source/JavaScriptCore/assembler/ARMv7Assembler.h`, `MacroAssemblerARMv7.cpp/.h`,
`ARMv7Registers.h`, and `disassembler/ARMv7*`). So the 32-bit JIT is restored by the
series, not carried over from the target.

`docs/reference/webkit/upstream.md` dates a removal to 2026-08-01, which is before the
base. That date is taken from that document and was not checked here.

ShadowRealm (d5f13fa851d) and the JSON cache (f62059d5478) are removed upstream in the
range, but no patch touches their files, so they break no patch.

## What this does not show

- Whether any patch compiles, links or runs on the target. Nothing was built.
- Whether a modified file's change is harmless. A failing context hunk can be a moved
  line, a renamed symbol, or a real semantic change, and this document does not decide
  which.
- The commit for each of the 534 modified pairs. The per-pair pass produces them, and the
  table above gives the first one per patch.
