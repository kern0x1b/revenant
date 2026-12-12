# Memory and caches on a 512 MB phone

The memory and cache settings of the engine on the device. The values are the ones in
the patched source; the names of the environment overrides are given where they exist.

## The JavaScript heap

WebCore creates its VM with `JSC::HeapType::Large` (`Source/WebCore/bindings/js/CommonVM.cpp`).
The first-collection threshold is `min(Options::largeHeapSize(), ramSize * Options::smallHeapRAMFraction())`.
On the ARMv7 build `largeHeapSize` is `WEBKIT_IOS6_LARGE_HEAP_SIZE`, 4 MB, and
`smallHeapRAMFraction` is 0.8, so the threshold is 4 MB.

Every JSC option can be set from the environment, as `JSC_<option>`, before the first VM
exists. The loader sets the variables of the engine itself, see [architecture.md](architecture.md).

The VM is not in mini mode: the JIT is enabled, so generational collection runs.

### Concurrent collection

Concurrent collection is off on armv7. The C++ fast paths of the runtime write a JSValue
into a live slot as two 32-bit stores, which the concurrent marker does not expect. Turning
it on requires that every such write site first follows the protocol that
`AssemblyHelpers::storeAndFence32` uses.

### Full collections

A collection becomes full while the process footprint is over the critical threshold. The
footprint is the whole process, of which the JavaScript heap is a part, so a full
collection does not always bring the footprint back under the threshold.

Under `WEBKIT_IOS6` a full collection that frees less than the unproductive floor, or less
than the unproductive fraction of the heap, suppresses the next full collection. The
suppression ends when one of these happens:

| Setting | Default | Meaning |
| --- | --- | --- |
| `WEBKIT_IOS6_GC_UNPRODUCTIVE_FLOOR_KB` | 2048 | the unproductive floor, in KB |
| `WEBKIT_IOS6_GC_UNPRODUCTIVE_FRACTION` | 0.02 | the unproductive fraction of the heap |
| `WEBKIT_IOS6_GC_SUPPRESS_RELEASE_GROWTH_FRACTION` | 0.6 | the heap grows by this fraction |
| `WEBKIT_IOS6_GC_SUPPRESS_RELEASE_MS` | 45000 | this many milliseconds pass |
| `JSC_IOS6_GC_ABSOLUTE_MB` | 265 | the footprint passes this many MB |

`WEBKIT_IOS6_GC_SUPPRESS_UNPRODUCTIVE_FULLS=0`, or a file `/tmp/jsc-gc-no-suppress`,
turns the suppression off. `WEBKIT_IOS6_GC_LOG=<path>` writes one line per collection.

### The eden allocation floor

An eden collection requested with less than `WEBKIT_IOS6_GC_EDEN_ALLOC_FLOOR_KB` (96 KB)
allocated since the previous one is skipped, at most `WEBKIT_IOS6_GC_EDEN_ALLOC_FLOOR_MAX_SKIPS`
(8) times in a row. The floor applies to the allocation check in `Heap.cpp`,
`EdenGCActivityCallback`, and the opportunistic collections in `VM.cpp`.

## The cache model

Under `WEBKIT_IOS6` the port clamps the cache model that `+[WebView _setCacheModel:]`
derives (patch 0016):

| Capacity | Value |
| --- | --- |
| MemoryCache total | at most 8 MB |
| MemoryCache max dead | at most 4 MB |
| MemoryCache min dead | 0 |
| dead decoded data deletion interval | 1 s |
| NSURLCache memory | at most 1 MB |
| back-forward cache size | at most 1 page |

The NSURLCache memory capacity is not raised to the existing value of the cache under
`WEBKIT_IOS6`. `+[WebView _setMemoryCacheCapacitiesForLowMemoryDevice]` sets the
memory cache capacities for a low-memory device.

## Tiles

`LegacyTileCache` uses a logical tile of 320 by 320 points (`WebCore/platform/ios/LegacyTileCache.h`,
`m_tileSize`). With `WEBKIT_IOS6_MINIMAL_TILES` set, the tile coverage follows the memory policy
instead of the default coverage (patch 0010). Dropped tile layers go to `LegacyTileLayerPool`. Its capacity is
`maximumLayerPoolBytes()` in `WebCore/platform/graphics/ca/LayerPool.cpp`: 48 MB by
default, and `WEBKIT_IOS6_LAYER_POOL_KB` overrides it in KB, up to 128 MB.

## Encoded image bytes

A cached image of 16 KB or more does not keep its encoded bytes in the heap. When
`CachedImage::finishLoading` completes, `fileBackEncodedDataIfWorthwhile()` hands them to
`fileBackEncodedImageData` (`Source/WebCore/loader/cocoa/DiskCacheMonitorCocoa.mm`). That
writes them to a temporary file on its own work queue, maps the file back with
`MappedFileMode::Shared`, unlinks it, and swaps the mapping in through
`CachedResource::tryReplaceEncodedData` on the web thread.

## Bytecode cache

WebCore's `ScriptBytecodeCache` is enabled when an application sets a directory with
`+[WebView _setJavaScriptBytecodeCacheDirectory:maximumSize:]`. `_flushJavaScriptBytecodeCache`
and `_clearJavaScriptBytecodeCache` flush and clear it. Each entry records the boot session
UUID, so an entry from an earlier boot is rejected and the cache is empty after a reboot.

The in-memory `CodeCacheMap` has a working set of 10 s, 2000000 bytes and 2000 entries
(`JavaScriptCore/runtime/CodeCache.h`). `useCodeCache` and `useSourceProviderCache` stay on.

## Preferences

The defaults of the WebCore preferences are set in `UnifiedWebPreferences.yaml`, which the
port edits. A preference that no header exposes is reached through
`-[WebPreferences _setBoolPreferenceForTestingWithValue:forKey:]` with its key from that file.

## Memory pressure

`WebInstallMemoryPressureHandler()` (`WebView.mm`) gives the handler a process ceiling of
300 MB (`processMemoryCeiling`, patch 0016) with fractions 0.5 and 0.65, and polls every
10 s. A footprint at or above 0.5 of the ceiling is the Conservative policy, and at or
above 0.65 it is Strict. Every poll under either policy releases memory.

The handler reads the system's free-memory level from `kern.memorystatus_level`, polled
on `s_minimumHoldOffTime`, and grades it as critical or warning. `WTF::memoryFootprint()`
and `WTF::memoryStatus()` read the resident size from `MACH_TASK_BASIC_INFO`, which is the
value the kernel judges the process by. `Heap::overCriticalMemoryThreshold()` uses
`memoryStatus()`.

Under `WEBKIT_IOS6`, `TextMeasurementCache::addSlowCase` and
`GlyphDisplayListCache::getDisplayList` keep caching under pressure, because both are
bounded. Dead resources, layer pools, tiles, the back-forward cache and the font cache are
released.

A jetsam kill leaves a `LowMemory-*.plist` in the device's crash-report directory, which
names the process and its resident pages. Counting those files before and after a run shows
whether the process was killed.

## Values set by the port

These are set on purpose. Paths are relative to `Source/` of the patched engine tree.

- **Minimum bytes per collection cycle**: `WEBKIT_IOS6_MIN_BYTES_PER_COLLECTION_CYCLE`
  (`JavaScriptCore/runtime/OptionsList.h`, applied in `JavaScriptCore/heap/Heap.cpp`) is a
  floor under the allocation budget between collections.
- **Code deletion threshold**: `codeDeletionThresholdMegabytes()` is 275 MB
  (`WebCore/page/MemoryRelease.cpp`). It is overridden by `WEBKIT_IOS6_CODE_DELETION_THRESHOLD_MB`.
  Above it a memory release, including the one on each top-level navigation, discards all
  compiled code. Keep it 10 MB above `JSC_IOS6_GC_ABSOLUTE_MB` (265 MB, in
  `JavaScriptCore/heap/Heap.cpp`), so that the collector runs first. Change the two together.
- **Block granules**: the FastMalloc, Gigacage and Structure allocators take their 16 KB
  `MarkedBlock`s from one pool of 2 MB reservations (`JavaScriptCore/heap/Ios6BlockReservationPool.h`).
  Each reservation stays reserved, and its blocks are committed and decommitted per block.
- **DFG precise CSE limit**: `preciseLocalCSEBlockLimit` is 800
  (`JavaScriptCore/dfg/DFGCommon.cpp`), overridden by `WEBKIT_IOS6_DFG_CSE_PRECISE_BLOCK_LIMIT`.
  It caps the precise analysis of a basic block.
- **DFG worklist order**: the worklist is first in, first out
  (`queueOrderingEnabled()` in `JavaScriptCore/jit/JIT.cpp`). Ordering by the hottest function
  first is enabled only when `WEBKIT_IOS6_DFG_QUEUE_HOTTEST_FIRST` is set.
- **Marking**: the marking prefetch of the structure and the butterfly is off unless
  `WEBKIT_IOS6_GC_STRUCTURE_PREFETCH` or `WEBKIT_IOS6_GC_BUTTERFLY_PREFETCH` is set. The mark
  pipeline depth is 0 unless `WEBKIT_IOS6_GC_MARK_PIPELINE_DEPTH` is set. The mark fences are
  on unless `WEBKIT_IOS6_GC_MARK_FENCES` is set (`JavaScriptCore/heap/SlotVisitor.h` and
  `SlotVisitor.cpp`). Marking is limited by memory latency, which a prefetch does not hide.
- **Grid column-axis stretch**: under `WEBKIT_IOS6`, `canSetColumnAxisStretchRequirementForItem`
  returns false (`WebCore/rendering/RenderGrid.cpp`), so a grid item is not laid out a second
  time on every pass.
- **Style caches**: the match-result cache holds 512 entries, or 64 when the file
  `/tmp/native-small-match-cache` exists (`WebCore/style/MatchResultCache.cpp`).
