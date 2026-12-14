# Reuse: what this module takes from other packages

- **`revenant@swift-runtime`**: the runtime a port carries. Every recipe that builds this module declares it, and
  `toolchain/modules/revenant/apple/swift.lua` supplies the compile flags.
- **`revenant@appintents`**: for `LocalizedStringResource`, which the recipe probes for and this release's Foundation does not have.
  The type comes from the AppIntents module, not from this one.
- **SwiftUI**: the ten `View.tip*` rows are not declared here. SwiftUI sources in `frameworks/SwiftUI/src/` are compiled only into the
  SwiftUI targets of the revenant project, and there is no `revenant@swiftui` package to depend on. The rows belong to the SwiftUI band;
  see `docs/reference/backports/TipKit/TipKit/Rendering.md`.
- **Apple's `TipKit-ios.swiftinterface`** and the toolchain's `swift-api-digester`: the reference for the declarations and for the
  comparison. Nothing from either is vendored; the comparison runs against Apple's own `TipKit` in the macOS SDK.
