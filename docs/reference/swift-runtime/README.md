# SwiftRuntime

The component is [frameworks/SwiftRuntime](../../../frameworks/SwiftRuntime/README.md).

| Path | What it is |
| --- | --- |
| `src/swift-runtime/overlay/` | the overlays: Foundation, os (`RevenantOSLogRender.h`, the log renderer the Backports runtime includes too) and the other overlays of the release |
| `tests/swift-runtime/` | the suites, each a host test: `url_components`, `Foundation`, `symbol_effects` and the rest of the directory |

Package: `swift-runtime` (`revenant@swift-runtime`). The package reads its overlays from this component and takes what the
release lacks from `revenant@apple-compat` ([AppleCompat](../apple-compat/README.md)). A project requires it for the full Swift
language; a project with the language core only requires `swift-embedded` ([SwiftEmbedded](../swift-embedded/README.md)).

Run the suites on the host with `xmake test -P .`. The rules and the frontend flags are in
[the toolchain's rules reference](https://github.com/revenant-ios/toolchain/blob/main/docs/reference/toolchain/rules.md).
