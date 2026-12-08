# What the port gives SwiftData

The package sits on the release's own Core Data, so this page records what that substrate has, what the port does not have, and the
constraints the build imposes. The toolchain is `revenant@swift 6.4.0`; the runtime is `revenant@swift-runtime 6.4.0`, plain, without the
backports overlay (see `docs/explanation/backports-loading.md`).

## Macro plugins can be built on this toolchain

The toolchain's `lib/swift/host/plugins` carries `libSwiftMacros.dylib` and `libObservationMacros.dylib`, and `lib/swift/host` carries a host
module for each of the SwiftSyntax family (`SwiftSyntax`, `SwiftSyntaxBuilder`, `SwiftSyntaxMacros`, `SwiftParser` and the rest).

`packages/s/swift/xmake.lua` turns on `SWIFT_BUILD_SWIFT_SYNTAX`; `packages/s/swift-runtime/xmake.lua` hands the plugin directory to a port
as `SWIFT_PLUGIN_PATH`; and `toolchain/rules/swift/xmake.lua` passes each dependency's `REVENANT_SWIFT_PLUGINS` folders to every port
compile as `-plugin-path`, beside the `REVENANT_SWIFT_MODULES` it already reads. So `@Model`, `@Attribute`, `@Relationship`, `@Transient`,
`@Unique`, `@Index` and `@ModelActor` can be implemented, and a `SwiftDataMacros` package that exports `REVENANT_SWIFT_PLUGINS` is found by
a port that uses it. The host plugin itself, built with swift-syntax, is not in a package of ours yet, and the rule that builds a plugin
from sources is `toolchain/rules/macro/xmake.lua`.

## `Foundation.Predicate` and `Foundation.SortDescriptor` are not on the port

`swiftc` with the port's flags, typechecking one file per name, reports `Predicate`, `SortDescriptor` and `SortOrder` as missing, and
`Codable` `URL`, `PartialKeyPath` and `ValueTransformer` as found. The two types belong to `swift-foundation`
(`swiftlang/swift-foundation`, `FoundationEssentials/Predicate` and `FoundationInternationalization/String/SortDescriptor`), and that package
is not in the shared store.

Eight rows depend on them and are not in this delivery: `FetchDescriptor.init(predicate:sortBy:)`, `FetchDescriptor.predicate`,
`FetchDescriptor.sortBy`, `DataStoreBatchDeleteRequest.predicate`, `HistoryDescriptor.predicate`, `HistoryDescriptor.sortBy`,
`HistoryDescriptor.init(predicate:)` and `HistoryDescriptor.init(predicate:sortBy:)`.

The predicate cannot be translated into an `NSPredicate` from outside swift-foundation, because the node types of `PredicateExpression` are
internal to it. The only public way to run one is `Predicate.evaluate(_:)`, so a fetch whose descriptor carries a predicate filters in memory
with `evaluate(_:)`, as `DataStoreError.preferInMemoryFilter` documents.

## What Core Data carries at 6.1.3

A Swift probe against the backports-built runtime at `armv7-apple-ios6.1.3` compiles, so these are callable from Swift at that release:
`NSPersistentStoreDescription`, `NSPersistentCloudKitContainer`, `NSPersistentCloudKitContainerOptions(containerIdentifier:)`,
`NSPersistentHistoryChangeRequest.fetchHistory(after:)`, `NSPersistentHistoryChange`, `NSPersistentHistoryTransaction`,
`NSManagedObjectContext.transactionAuthor`, `-[NSManagedObjectContext executeRequest:error:]`, `NSBatchDeleteRequest`,
`NSFetchIndexDescription`, `NSEntityDescription.indexes`, `NSAttributeDescription.valueTransformerName`,
`NSAttributeDescription.attributeValueClassName`, `allowsExternalBinaryDataStorage`, `NSManagedObjectID.uriRepresentation`,
`NSManagedObjectID.isTemporaryID` and `undoManager`.

`NSManagedObjectContext`'s `insertedObjects`, `updatedObjects`, `deletedObjects` and `registeredObjects` are declared with no availability of
their own, inside a class available from iOS 3.0. `ModelContext.insertedModelsArray` is built on `insertedObjects`.

Three names are not carried by the registry, because the release does not support them:

| name | availability mark in the SDK header | status in the registry |
| --- | --- | --- |
| `NSEntityDescription.uniquenessConstraints` | `macosx(10.11), ios(9.0)` | absent |
| `NSPersistentStoreDescription.cloudKitContainerOptions` | `macosx(10.15), ios(13.0)` | inert |
| `NSPersistentCloudKitContainerOptions.databaseScope` | `macosx(11.0), ios(14.0)` | absent |

A uniqueness constraint that the store of iOS 6 cannot enforce would let in the duplicates the model forbids, and no release this port runs
on has CloudKit, so there is no database for a scope to name. The gap is at a seam: `Schema.Unique` keeps its constraints in the schema,
`ModelContext.save` enforces them, and `ModelConfiguration.cloudKitDatabase` decides the store's kind and is readable, but the mirroring it
asks for is not available.

## `NSUUIDAttributeType` is iOS 11

`NSAttributeDescription.h` of SDK 26.2 declares `NSUUIDAttributeType` with `ios(11.0)`, and no file of the registry carries it. The type-preserving
answer at 6.1.3 is `NSTransformableAttributeType` (`ios(3.0)`) with a value transformer, which is what
`Schema.Attribute.Option.transformable(by:)` is for.

## A Swift module cannot be built for the 4.3 band

Typechecking one file against four runtime and deployment pairs gives:

- deployment 4.3 fails with both runtimes: the `Swift` module of the runtime has a minimum deployment target of iOS 6.0 (`0731ba0a`) or 6.1.3
  (`29dd4454`);
- deployment 6.0 passes with `0731ba0a` and fails with `29dd4454`, whose `Swift` module floor is 6.1.3;
- deployment 6.1.3 passes with `29dd4454`.

The floor is a property of the runtime and of the Core Data backports under it: the backports' Core Data registry entries have
`"minimum": "6.0"`, so there is no Core Data backport for a band below 6.0. A module that imports Core Data, which is all of SwiftData, exists
for the 6.0 and 6.1.3 bands and not for 4.3. Moving that floor is the Core Data band's decision.

## The overlay is keyed by the exact SDK path

The port's headers were a VFS overlay keyed on the SDK's full path. A probe that picked an SDK by hand read unlowered headers and reported
the backports' API as unavailable. A package's own build resolves the SDK from the toolchain, so a store whose SDK differs from the
runtime's would compile the module against unlowered headers. `on_test` should assert that the overlay's root and the build's `sdkdir` are
the same path; it does not do so yet.

## The model executor

`DefaultSerialModelExecutor` enqueues a job with

```swift
let unowned = UnownedJob(job)
let serial = self.asUnownedSerialExecutor()
context.perform { unowned.runSynchronously(on: serial) }
```

`UnownedJob(job)` is the standard library's form of a job that can be captured by an escaping closure. An `ExecutorJob` is noncopyable and
`~Escapable`, so `context.perform { job.runSynchronously(on:) }` is rejected at SILGen with "noncopyable 'job' cannot be consumed when
captured by an escaping closure". A typecheck does not diagnose that, while the compile does, so the compile is the check that matters.

The job runs on `context.perform`, not on a `DispatchQueue` of the executor's own, because the context's queue is what serialises the actor's
work against the context's own operations. A second queue would let a job read a row while the context saves it. The release has no way to
ask an `NSManagedObjectContext` for its queue: `perform` and `performAndWait` are the whole of it.

Apple's executor is declared over the same `ModelContext`, and the interface does not show which queue it uses. This port uses the context's.
A job therefore runs off the caller's thread, and a job that touches the context's rows runs on the queue the context saves on.

Not established: that a job runs on the context's queue in practice. The compile shows the code is well formed; a probe would need an actor
that uses this executor and a way to read the thread back. The run on the 6.1.3 emulator is still to be done. A job on the wrong queue would
show as a Core Data concurrency violation or a hang.

## What the link still wants

`swiftc -c` over the module for `armv7-apple-ios6.1.3` gives a `Mach-O` `arm_v7` object with about 2800 defined and about 430 undefined
symbols. Of the undefined ones, most are the Swift standard library's and the Swift runtime's (both in `libswiftCore`, which a program links),
and the rest are objc classes and C symbols of the frameworks, `Observation`'s, and the port's own `Foundation` overlay.

Exactly ten are swift-foundation's, and `lib_FoundationEssentials.dylib` does not exist in the store, because the swift-foundation run
typechecked the module without linking it:

```
_$s20FoundationEssentials9PredicateV8evaluateySbxxQpKF   ModelContext.fetch
_$s20FoundationEssentials9PredicateVMa / VMn              FetchDescriptor.predicate
_$s20FoundationEssentials4DateVMn                         HistoryTransaction.timestamp
_$s20FoundationEssentials4UUIDVACycfC / UUIDVMn          EditingState
_$s20FoundationEssentials4UUIDVSHAAWP                     EditingState: Identifiable
_$s30FoundationInternationalization14SortDescriptorV7keyPaths...   FetchDescriptor.sortBy
_$s30FoundationInternationalization14SortDescriptorVMa / VMn
```

The package's `on_test` names these, so a change to the list is a failure with a name.

## `DefaultHistoryTransaction` is a public name of Apple's

The host's SwiftData declares `DefaultHistoryTransaction`, and `ModelContext.fetchHistory` answers `[SwiftData.DefaultHistoryTransaction]`
(checked in the macOS SDK's `SwiftData` interface). The port declares the same name with its own members, over Core Data's
`NSPersistentHistoryTransaction` rather than over Apple's store. A program that imports both would see two definitions.

The transaction's identity here is the release's `NSPersistentHistoryTransaction.transactionNumber`, the store identifier is its `storeID`, and
a token is that number per store. A program that only goes through this port's `ModelContext` cannot tell the two apart; one that mixed the
two would see the difference.

The oracle for the history family uses the bare name on purpose: it resolves to whichever module is in scope, so one source can be both Apple's
program and the port's.
