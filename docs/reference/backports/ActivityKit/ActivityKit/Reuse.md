# Reuse: what this module takes from other packages

No open-source implementation of the framework is taken.

**What this module reuses:**

* **`revenant@swift-runtime`**: the runtime a port carries; the recipe declares it, and
  `toolchain:modules/revenant/apple/swift.lua` supplies the compile flags rather than this package re-deriving them.
* **`revenant@appintents`**: for `LocalizedStringResource`, which the Swift target probes for and this
  release's Foundation does not have, and which therefore comes from the AppIntents module. Nothing
  here reimplements it.
* **Apple's `.swiftinterface` and the toolchain's `swift-api-digester`**: the reference for the declarations and the
  comparison. Nothing from either is vendored. ActivityKit exists on iOS only, so there is no host comparison; the
  declarations are compared with the digester's dump of the module built for `armv7-apple-ios6.1.3`.
