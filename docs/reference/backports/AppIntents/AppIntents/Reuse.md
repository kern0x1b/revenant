# Reuse: what this package takes from other packages

`revenant@appintents` and the three kits (`revenant@activitykit`, `revenant@widgetkit`, `revenant@tipkit`) take the following
from other packages.

No open-source implementation of the framework is taken.

**What is reused:**

* **`revenant@swift-runtime`**: the port's own Swift runtime, a package, declared as every recipe's dependency.
  Nothing in the four modules reimplements it.
* **SwiftUI's `SwiftUI`**: the view rows are routed to the SwiftUI band, `frameworks/SwiftUI`, and are not declared here.
  That source is compiled only into the SwiftUI targets of the revenant project, with no `revenant@swiftui` package to
  depend on.
* **Apple's `.swiftinterface` files and `swift-api-digester`**: references for the declarations and for the comparison.
  Nothing from them is vendored.

**Not reused:** `swift-foundation`. The `AttributedString`, `Measurement` and `Calendar.RecurrenceRule` rows are gated on it
(`frameworks/Backports/src/AppIntents/Gated.swift`). This module carries the conformances AppIntents adds to those types and
takes the types themselves from the runtime, which is the Foundation band's to carry. A second copy would duplicate an
existing type.
