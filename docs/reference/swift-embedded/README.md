# SwiftEmbedded

The component is [frameworks/SwiftEmbedded](../../../frameworks/SwiftEmbedded/README.md).

| Path | What it is |
| --- | --- |
| `src/swift-embedded/` | the `Swift` module of Embedded Swift and the Unicode data tables it calls (the target `swiftUnicodeDataTables`) |

Package: `swift-embedded` (`revenant@swift-embedded`). A project that requires it compiles its Swift with Embedded Swift and
names no runtime. The `swift` rule refuses a project that requires both `swift-runtime` and `swift-embedded`, or neither. See
[the rules reference](https://github.com/revenant-ios/toolchain/blob/main/docs/reference/toolchain/rules.md) and
[the port tutorial](https://github.com/revenant-ios/toolchain/blob/main/docs/tutorials/toolchain/port.md).
