# The seam: the tip is drawn in the app

A tip is drawn as a popover: a rounded view with the tip's image, title, message and action buttons, anchored to a view of the app's
own and pointing an arrow at it, animated in and dismissed when the owner acts or swipes. On iOS 16 and later that popover is drawn by
the system's TipKit service, which reads the datastore the app's own donations are written to. iOS 6.1.3 has no TipKit, no such
service and no focus-filter-like surface to draw over: there is no Home Screen to anchor to, no Control Centre, no widget host.

So the module splits the two halves and implements each in the place it belongs:

| the framework's half | this module's answer |
| --- | --- |
| **the datastore** - a service that records donations, display counts and invalidations | `Tips.Store`: a plist (`tips.plist`) in the app's own Application Support, read and written through `PropertyListSerialization`; the invalidations survive a relaunch |
| **the rules** - `DonationFilter`, `DonatedWithin`, `LargestSubset`, `SmallestSubset`, combined with `&&` or `\|\|` | real: each condition is evaluated over the donations the app has sent (`frameworks/Backports/src/TipKit/Predicates.swift`), the operators compare as they are named (`equal` ... `greaterThanOrEqual`), and a subset condition counts the groups the donations fall into |
| **the eligibility** - `shouldDisplay`, `status`, the display count, the display duration, the display frequency | real: not invalidated, every rule holds, the frequency has passed, the options' count and duration allow it; `status` is `pending`, `available` or `invalidated` over the same store |
| **the presentation** - a popover the system animates over the app's views | the app's own: `TipUIPopoverViewController` is a real `UIViewController` that loads a `TipUIView` as its view, and the app presents it over its own controller; `TipUIView` is a real `UIView` that sizes itself, rounds its corners and draws with the release's own drawing; the collection view cell and the reusable view are real `UICollectionViewCell` and `UIView` subclasses for an app that draws its tip in a list |
| **the events** - `donate()`, `donate(_:)`, `sendDonation(_:)`, `deleteDonations()` | real: they write to the store, and `Store.values(of:)` reads a donation's own fields into the values a rule reads |
| **the configuration** - `Tips.configure(_:)` with the display frequency, the datastore location and the CloudKit container | real: the frequency and the container are recorded in the store; the location names where the app keeps it |

What is not there, and why:

* **`UIPopoverPresentationController`** - iOS 8's, and the release does not have it. The popover is presented by the app over its own
  controller, which is what the system would have done.
* **the SwiftUI half** - `View.popoverTip(_:arrowEdge:action:)` and its five siblings, `View.tipBackground(_:)`,
  `View.tipBackgroundInteraction(_:)`, `View.tipCornerRadius(_:antialiased:)`, `View.tipImageSize(_:)`, `View.tipImageStyle(_:)`
  (three spellings), `View.tipViewStyle(_:)`, `View.tipAnchor(_:)` and `Image.widgetAccentedRenderingMode(_:)`: extensions on
  `SwiftUI.View` and `SwiftUI.Image`, which no release this port builds for has. They belong to the SwiftUI band; the module declares
  `TipView`, the value such a modifier attaches, and the app's own surface draws it.
* **`Rule(_:_:)` and `Parameter(_:)`** - freestanding and attached **macros** from Apple's `TipKitMacros` plugin. They are not declared
  here.

## The declarations and what they raise

Declarations follow the framework's `TipKit-ios.swiftinterface` where it can be matched:

- **`Tips.Status.invalidated` carries its reason.** `case invalidated(Tips.InvalidationReason)`, as in the framework. The store answers with
  the reason it recorded, and with the option's own reason when the option ended the tip: `.displayCountExceeded` once `MaxDisplayCount`
  is reached, `.displayDurationExceeded` once `MaxDisplayDuration` has passed. A tip that has only been shown is `.available`.
- **`TipKitError`** (`frameworks/Backports/src/TipKit/Errors.swift`) has the cases `invalidPredicateValueType`,
  `missingGroupContainerEntitlements` and `tipsDatastoreAlreadyConfigured`. Its `description` and `errorDescription` are the case name.
  `Tips.configure` takes an array, `throws`, and raises `tipsDatastoreAlreadyConfigured` when the app configures its datastore twice: the
  datastore is one file in the app's own container, so a second call would drop the first configuration.
- **Which cases this module raises.** `configure` raises `tipsDatastoreAlreadyConfigured`. `missingGroupContainerEntitlements` names a
  condition these releases do not have: an app-group container needs an app-group entitlement, and iOS 6 has no facility for one.
  `invalidPredicateValueType` is not raised: the evaluation reads every donated value as text through `RevenantDonationValue`, so a value
  type it does not have cannot arise, and a rule it cannot compare answers `false`. The cases are declared because the framework declares
  them, so a port that catches one compiles.
- **The subset builders** `build_largestSubset` and `build_smallestSubset` take two arguments, as the framework's interface does. The count
  is not an argument of the condition: the condition takes the `DonationFilter` that the rule wrote on the other side (`input.value` is how
  many, `input.op` is which way) and the key path to group by, and `RevenantDonationCompare` answers it.
