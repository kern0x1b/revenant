# The CoreSpotlight classes AppIntents extends

The five members this module adds to CoreSpotlight are AppIntents' own extensions on the three classes the CoreSpotlight
backports carry: `CSSearchableIndex.indexAppEntities(_:priority:)`, `.deleteAppEntities(ofType:)`,
`.deleteAppEntities(identifiedBy:ofType:)`, `CSSearchableItem.init(appEntity:)` and `.init(appEntity:priority:)`, plus
`associateAppEntity(_:priority:)` on the item and its attribute set. They are compiled only when the Swift rule's probe
defines `REVENANT_APPINTENTS_CORESPOTLIGHT` (`frameworks/Backports/src/Swift/xmake.lua`), and the file is
`frameworks/Backports/src/AppIntents/Spotlight.swift`.

## Why the classes need the port's headers

The SDK marks the three classes iOS 9 (`CS_CLASS_AVAILABLE(10_13, 9_0)`). The port's headers lower the mark to the port's
release, as they do for every declaration the registry implements. AppIntents reaches CoreSpotlight through them by the
runtime's port overlay. Without the overlay, a Swift file naming `CSSearchableIndex` at
`armv7-apple-ios6.1.3` fails with "'CSSearchableIndex' is only available in iOS 9.0 or newer".

## What the extensions do

`indexAppEntities` builds a `CSSearchableItem` per entity and hands them to `indexSearchableItems`, the same call any other
caller of CoreSpotlight makes, so an entity indexed here is found by the port's search as well. The entry's content type is
the entity type's name, its title and description are the entity's own display representation, and its keywords are the
entity's synonyms. The entity's identifier is written under `appEntityIdentifier`, the key the framework's search result reads.

`deleteAppEntities(ofType:)` and `deleteAppEntities(identifiedBy:ofType:)` read the plists the backports keep, for the identifiers of one content type, and hand them to `deleteSearchableItems`. With no
CoreSpotlight backports there is no index and nothing is removed.

`NSUserActivity.appEntityIdentifier` compiles against the iPhoneOS 26.2 SDK at deployment 6.0 in the `AppIntents` build,
with no port headers. `NSUserActivity.widgetConfigurationIntent(of:)` is not in the module, because its body reads
`NSUserActivity.intent`, which the 26.2 SDK does not declare (see [the services](Services.md)).
