# SwiftRuntime

The Swift runtime's overlays for iOS 6: the Foundation, os and related overlays that the `swift-runtime` package installs
beside the Swift libraries of the system, so that Swift code of this release runs on armv7 iOS 6.

- `src/swift-runtime/`: the overlays. The package `swift-runtime` reads them from here.
- `tests/swift-runtime/`: the suites, which check the overlays on the host (`xmake test -P .`).

The reference is in [docs/reference/swift-runtime](../../docs/reference/swift-runtime/README.md).
