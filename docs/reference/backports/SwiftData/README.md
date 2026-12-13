# revenant@swift-data

The SwiftData module for the port's armv7 releases: a Swift module named `SwiftData`, built against the `revenant@swift-runtime` a
port carries, so a program writes `import SwiftData`.

**Status:** `revenant@swift-data` refuses on load, because `DefaultStore.swift` imports
`FoundationEssentials`, which the iOS 6 SDK does not provide.

The storage is the release's own Core Data (`NSPersistentContainer` and `NSPersistentStoreDescription` from iOS 6.0, the backports'
`NSPersistentHistory*`, `NSPersistentCloudKitContainer`, `NSBatchDeleteRequest` and `NSFetchIndexDescription` below them). This package is
the SwiftData API as a layer over it. What the substrate has and does not have is in `docs/reference/backports/SwiftData/Substrate.md`.
Read it first for three constraints: a Swift module cannot be built for the 4.3 band, because the runtime's `Swift` module has a floor of
iOS 6.0; `FetchDescriptor`'s predicate and sort order are `Foundation.Predicate` and `Foundation.SortDescriptor`, which arrive with
`revenant@swift-foundation` and are not on the port yet; and `@Model` needs a macro plugin that is not a package.

## State of the package

- The SwiftData API rows of the corpus are declared, including `ModelContext.fetchHistory(_:)` and `ModelContext.deleteHistory(_:)` over
  the backports' `NSPersistentHistory*` and the `HistoryProviding` conformance of `DefaultStore`.
- The seven macros (`Model()` among them) are declared with the framework's own `@attached` roles and compile with no plugin, because
  `#externalMacro` is only resolved when a macro is used.
- **The expansion is not written.** `SwiftDataMacros`, the host executable that `@Model` and the other macros expand through, is not in a
  package of ours. It waits on `revenant@swift-syntax`, which will publish the host compiler and the swift-syntax build a plugin is compiled
  against. A program that writes `@Model` needs that package.
- Eight rows wait on `Foundation.Predicate` and `Foundation.SortDescriptor` (listed in `Substrate.md`).

## Verifying the module

`swift-data` is in no `LIBRARIES` list and no gate config, so the backports gate does not build it. No check in the tree verifies it.

The module is built against a swift-runtime whose recipe digest must match the tree's; when the digest changes, the module has to be
checked again against the runtime the tree produces.

## Where the module is wired

`DefaultStore` conforms to `HistoryProviding` and holds `fetchHistory` and `deleteHistory`
(`frameworks/Backports/src/SwiftData/DefaultStore.swift`). `ModelContext.fetchHistory` and `deleteHistory` hand the descriptor to the store
(`frameworks/Backports/src/SwiftData/ModelContext.swift`).

The executor of the model actor and the `DefaultHistoryTransaction` name are described in `Substrate.md`.
