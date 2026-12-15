# Reuse: what this module takes from other packages

- **`revenant@swift-runtime`**: the runtime a port carries. The recipe declares it, and `toolchain:modules/revenant/apple/swift.lua` supplies the
  compile flags.
- **`revenant@appintents`**: for `WidgetConfigurationIntent`, `AppIntent` and the other AppIntents types that the configurations and the
  two intent providers name. Nothing here re-declares them.
- **`revenant@activitykit`**: for `ActivityConfiguration`, `ActivityViewContext` and the live-activity types. `Configuration.swift` and
  `DynamicIsland.swift` import ActivityKit rather than declaring a second copy.
- **Apple's `.swiftinterface` and the toolchain's `swift-api-digester`**: the reference for the declarations and for the comparison.
  Nothing from either is vendored. The value types are compared with the macOS host's own WidgetKit (see [Values.md](../Values.md)).

No open-source implementation of the framework is taken. SwiftUI is not reused: no release this port builds for has it, and this module
declares no SwiftUI type and imports none. The SwiftUI-typed rows belong to the SwiftUI band.
