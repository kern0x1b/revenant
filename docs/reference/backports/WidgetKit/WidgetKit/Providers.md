# The timeline providers and the spellings they do not share

`TimelineProvider`, `AppIntentTimelineProvider` and `IntentTimelineProvider` are the three providers a configuration names. They are
declared in `frameworks/Backports/src/WidgetKit/Providers.swift`, and each takes the spellings of the framework's own protocol.

| provider | snapshot | timeline | recommendations |
| --- | --- | --- | --- |
| `TimelineProvider` | `getSnapshot(in:completion:)` | `getTimeline(in:completion:)` | none |
| `AppIntentTimelineProvider` | `snapshot(for:in:)`, async | `timeline(for:in:)`, async | `recommendations()` returning `[AppIntentRecommendation<Intent>]` |
| `IntentTimelineProvider` | `getSnapshot(for:in:completion:)` | `getTimeline(for:in:completion:)` | `recommendations()` returning `[IntentRecommendation<Intent>]` |

Each protocol also declares `placeholder(in:)`, and `relevance()`: async for the two intent providers, returning `WidgetRelevance<Intent>`.
The framework's own defaults are in the protocol extensions: `relevance()` answers `.automatic`, and `recommendations()` on
`AppIntentTimelineProvider` answers an empty list.

The two intent providers take the configuration's intent in their `for:` argument. `AppIntentTimelineProvider` is standalone: it does not
refine `TimelineProvider`, so a conformer implements the async shape only. `IntentTimelineProvider`'s `Intent` is constrained to the AppIntents
`AppIntent` type, not to the Objective-C `Intents.INIntent`; the port's own `IntentConfiguration` takes that type.

## Push handler

`WidgetPushHandler` (`frameworks/Backports/src/WidgetKit/Configuration.swift`) is a protocol with `pushTokenDidChange(_:widgets:)`.

## Control value providers

`ControlValueProvider` and `AppIntentControlValueProvider` provide `currentValue` (and, for the app-intent one, `previewValue`), both async
and throwing. The app's surface calls them; nothing on iOS 6.1.3 does.

## Missing values

`TimelineProviderContext.EnvironmentVariants` has a key-path subscript that returns `[Value]?` as the framework's own subscript does. For a
variant the release has no record of it answers `nil`; it does not trap.

## Declarations without a body

`ControlWidgetButton` and `ControlWidgetToggle` keep the constructors that take the app's own label (`init(action:label:)`, and the
`actionLabel:` and `valueLabel:` forms). The constructors whose labels need SwiftUI are not declared, since no release this port builds for
has SwiftUI's `Text` in that role. `AccessoryWidgetBackground` is declared and conforms to `WidgetBody` with `BodyType = Never`; it is the
framework's background type, with no body of its own.

`ActivityViewContextPlaceholder.context(for:)` answers `nil`: a context needs an `Attributes` instance and a `ContentState` instance, and this
release has neither.
