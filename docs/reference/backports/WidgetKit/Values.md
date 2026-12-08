# WidgetKit value types

What `frameworks/Backports/src/WidgetKit/Values.swift` carries, and where each value's shape comes from.

The ten types below are declared once, here, in the iOS 26.2 SDK's shape: the `Float` score, the `duration` default, `Timeline`'s `let`
members and the two static `let` policies. `Timeline.swift` keeps the provider context, the relevance types, the activity family, and the
texture and push values.

## What is carried

| Type | Source of the shape |
| --- | --- |
| `TimelineEntryRelevance` (score: `Float`, duration with a default of 0, Codable, Hashable) | the framework's declarations |
| `TimelineEntry` (date, relevance with a nil default) | the framework's declarations |
| `Timeline<EntryType>` (entries, policy, init) | the framework's declarations |
| `TimelineReloadPolicy` (atEnd, never, after(_:), ==) | the framework's declarations |
| `WidgetRenderingMode` (fullColor, accented, vibrant, description, ==) | the framework's declarations |
| `WidgetAccentedRenderingMode` (4 cases, ==, Hashable) | the framework's declarations |
| `WidgetFamily` (9 cases, rawValue, init(rawValue:), RawValue) | the framework's declarations, with the case order of the iOS 26.2 SDK |
| `LevelOfDetail` (default, simplified, ==) | the framework's declarations |
| `WidgetLocation` (7 cases, ==, Hashable) | the framework's declarations |
| `WidgetMountingStyle` (elevated, recessed, Hashable) | the framework's declarations |

Not carried here: `WidgetRelevance`, `WidgetRelevanceAttribute`, `WidgetRelevanceGroup`, `WidgetInfo`, `TimelineProvider` and the other
protocols that name AppIntents or Intents types. They belong to `Timeline.swift` and the AppIntents and Intents groups.

## WidgetFamily raw values

The raw value of a case is its position in the iOS 26.2 SDK's declaration order, counting from 0:

    systemSmall 0, systemMedium 1, systemLarge 2, systemExtraLarge 3, systemExtraLargePortrait 4,
    accessoryCorner 5, accessoryCircular 6, accessoryRectangular 7, accessoryInline 8

The macOS host gives 0 to 4 (`systemSmall` through `systemExtraLargePortrait`), and the file agrees. The host has no case from 5:
`WidgetFamily(rawValue: n)` is nil for n = 5 to 12. So 5 to 8 come from the declaration order.

## Checked against the host

The oracle is the macOS host's WidgetKit (macOS 27, Swift 6.4). `frameworks/Backports/tests/SwiftRuntime/WidgetKit/values/main.swift`
prints the same lines for the host's types and for `frameworks/Backports/src/WidgetKit/Values.swift`, and the two outputs are compared
with `diff`. The lines cover the four small and large families (case name, rawValue, description, debugDescription),
`WidgetFamily(rawValue:)` for -1 to 4, the rendering modes' cases and descriptions, the equality of the rendering and accented modes,
`TimelineReloadPolicy` with `after(_:)`, `Timeline`'s entries, dates and policy, the nil default relevance, and the JSON of
`TimelineEntryRelevance` with sorted keys (`{"duration":60,"score":0.5}`) and its round trip.

Three types are unavailable on the macOS host: `LevelOfDetail`, `WidgetLocation` and `WidgetMountingStyle`. They are not in the host
comparison. `frameworks/Backports/tests/SwiftRuntime/WidgetKit/contract/main.swift` is built against the file only and checks its own
declaration order and equality for those three types and for the accessory families. It compares the file with itself, not with Apple's runtime.

`WidgetLocation.watchFace` and `smartStack` are declared unavailable on iOS in the interface table. The file carries them, so the shape is
complete, and an app that uses them is refused by the SDK at compile time.

## Against the skeleton

The conformances and members follow the declarations of the iOS 26.2 interface:

- `WidgetFamily` conforms to Int, CustomDebugStringConvertible, CustomStringConvertible, Equatable, Hashable, RawRepresentable and Sendable;
  `WidgetRenderingMode` to CustomStringConvertible and Equatable; `WidgetLocation` and `WidgetMountingStyle` to Equatable, Hashable and
  Sendable; `TimelineEntryRelevance` to Decodable, Encodable, Equatable and Hashable.
- `WidgetFamily` has all nine cases. The interface table marks `systemExtraLargePortrait` and `accessoryCorner` unavailable on iOS; the raw
  values count them, because a Swift enum's raw values count every declared case, available or not. That is why `accessoryCircular` is 6.
- `WidgetLocation` carries `watchFace` and `smartStack` for the same reason as the two `WidgetFamily` cases above.

## armv7

The file typechecks and compiles to an `arm_v7` object for `armv7-apple-ios6.1.3` with the revenant Swift 6.4.0 toolchain, the iPhoneOS 16.4
SDK and a run-folder resource directory over the runtime's `lib/swift`. The object is not linked and not run on an armv7 image, the emulator or a device.

## Not checked

- The accessory raw values against an iOS 26.2 runtime.
- The load state of `revenant@widgetkit` in this tree (see [the WidgetKit reference](README.md)).
