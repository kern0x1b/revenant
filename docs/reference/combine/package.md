# Combine for the port's armv7 releases

One Swift module, built for armv7 by `packages/c/combine/xmake.lua` against the
`revenant@swift-runtime` a port carries. A port takes it with
`add_requires("revenant@combine", {alias = "combine"})` and `add_packages("combine")`
beside the runtime and libcxx, and writes `import Combine`.

## Where the module comes from

| | |
| --- | --- |
| Upstream | [OpenCombine](https://github.com/OpenCombine/OpenCombine), MIT — the reimplementation of Apple's Combine |
| Base commit | `1c6f02c7ed8140c0ba7a783aaddb6e0685a0037b`, the upstream commit the series is built on |
| Pinned archive | `revenant-ios/OpenCombine` at `213cfaee90b9e45b3f9c40cc73d5011726ca400b`, the head of its `patched/2026.10.19` branch, nine commits above the base; version `2026.10.19` |
| Our patches | the nine commits of that branch, in order (below): the three modules made one named `Combine`, the iOS 6 adaptations, what OpenCombine lacks and Apple declares, and the helper archive named in the C module's map |
| The licence | the upstream's `LICENSE`, installed with the package under `licenses/LICENSE`: MIT License, Copyright (c) 2019 Sergej Jaskiewicz |
| Our terms | the patches claim no new licence over Sergej Jaskiewicz's work, and the upstream's copyright and permission notice travel with the code unchanged |

The recipe downloads that archive by its URL and sha256, keeps the licence beside the install,
and builds the library. The package is identified by its pin, so a changed pin is a different
package with its own install path.

## How the tree is laid out

The commits carry only content edits; they rename no file. The recipe lays the patched tree
out as the one module under `src/` of the install: `Sources/OpenCombine` as `src/Combine`,
`OpenCombineDispatch` as `src/Combine/Schedulers`, `OpenCombineFoundation` as
`src/Combine/Foundation` less the helper files the core's `Helpers` has under the same name,
`COpenCombineHelpers` as `src/CombineHelpers`, upstream's `Tests` as `src/Tests`, and the
header of its gyb templates with the Python module they import as `src/utils`.

It then compiles `src/Combine` into `libCombine.a` and its module, and the C++ helper into
`libCombineHelpers.a`. With `sources = true` it installs the tree alone and compiles nothing,
for a project that builds the module itself. No target in the repository sets that option; the
`frameworks/Combine` component compiles upstream's own tests out of the installed tree either way.

## How a link finds the archives

`libCombine.a` is one object, and it calls the lock and identifier functions of the C++ helper:
`opencombine_unfair_lock_*`, `opencombine_unfair_recursive_lock_*`, `opencombine_stop_in_debugger`
and `opencombine_next_combine_identifier`, defined in `libCombineHelpers.a`. The C module's map
names its archive with `link "CombineHelpers"` (the last commit of the series), so the compiler records
`-lCombineHelpers` in `Combine.o` itself, and the `-module-link-name Combine` the recipe passes makes
every Swift object that imports Combine record `-lCombine`. A link that names no archive, as
Telegram's Bazel link does, needs only the package's `lib` folder on its `-L` path: ld64 loads
`libCombine.a` because an object references it, reads `-lCombineHelpers` from that member, and
finds `libCombineHelpers.a` in the same folder. Without the `link` line the helper archive is
never asked for, and the link ends with the `_opencombine_*` symbols undefined. With the line
and a folder that lacks the archive, ld64 warns
`Could not find or use auto-linked library 'CombineHelpers'` before it reports the same symbols.

A target that takes the package with `add_packages("combine")` also lists both archives, so it
does not show whether the autolink records are right. `CombineHelpers/autolink` in
`frameworks/Combine` links a target that does not take the package, for that reason
([build and test](../../guides/combine/build-and-test.md)).

## The series

The series is the commits of `patched/2026.10.19` in the fork, in order. Each row is a commit (its short hash) and what it carries.

| Commit | Carries |
| --- | --- |
| `089516d543` | the imports between the three folders gone, the module named `Combine`, and the `OCombine` namespaces' declarations at Apple's level |
| `1106078677` | `DispatchTime` distances from the scheduler's own arithmetic: the runtime's Dispatch overlay has no `DispatchTime.distance(to:)` |
| `054ea6f707` | the run loop timer's tolerance read and set only behind `#available` (iOS 7) |
| `0b2156fd17` | `URLSession.dataTaskPublisher(for:)` on `URLSession` itself, marked iOS 7 |
| `faed32edcc` | `Publishers.Merge` through `Merge8`, `MergeMany`, the `merge(with:)` operators, their equality, and `MergeKit.swift`, the behaviour the merge and combineLatest families share |
| `5d2e5b807f` | `Publishers.CombineLatest`, `CombineLatest3`, `CombineLatest4`, the `combineLatest` operators, their equality |
| `fca9a7b917` | `Publishers.TimeGroupingStrategy`, `Publishers.CollectByTime`, `collect(_:options:)` |
| `4f5d732c7b` | the `==`, `hash(into:)` and `hashValue` Apple's interface declares in the open, and `Publishers.MapError`'s labelled initializer |
| `213cfaee90` | the C module's map names its archive, `link "CombineHelpers"`, so a link that takes its archives from the objects' records finds the helper |

## Equality

Each publisher's `==` compares what Apple's declaration constrains, and no more.
`Publishers.Drop`, `CollectByCount`, `Retry` and `Output` compare every stored property, so
publishers that differ only in their count, retries or range are not equal. `Output.range`
(a `CountableRange<Int>`) is compared by its two bounds. `ReplaceEmpty`, `ReplaceError`,
`DropUntilOutput` and `Concatenate` follow Apple's declaration for their other properties.

## What is not in the module

- The Foundation integration (`NotificationCenter.Publisher`, `Timer.publish`, the run loop and
  operation queue schedulers, `KeyValueObservingPublisher`) is covered by the device run only,
  not by the host build ([test results](test-results.md)).
- The four `__AsyncSequence_Failure` / `__AsyncIteratorProtocol_Failure` typealiases the corpus
  lists: these are the names the compiler synthesises when a type conforms to `AsyncSequence`, and
  it prints them in a framework's interface but not in the interface synthesised out of a module
  built for a target. The conformances themselves are there.
