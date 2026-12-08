# AppIntentsMacros: the macro plugins

**Status: not built.** No package `revenant@appintents-macros` is in `packages/`, and no recipe builds the sources in
`frameworks/Backports/src/AppIntentsMacros/` (`main.swift` and `Schema.swift`). This page describes the design and what is
written.

The plugins that `revenant@appintents` and `revenant@tipkit` name, `AppIntentsMacros` and `TipKitMacros`, are host executables
that a device compile loads with `-load-plugin-executable`. Apple's own plugin is not on the build host: the toolchain ships
`libObservationMacros` and `libSwiftMacros` and nothing else. The macro contracts are read from the framework's `@attached`
declarations, and the sixteen AppIntents macro rows and the three TipKit rows wait for the plugins.

The plugin is built against `revenant@swift-syntax`, the Apache-2.0 upstream, and not against the toolchain's copy. The
toolchain's copy exports the macro protocols but no `CompilerPlugin`, which sits behind `@_spi(PluginMessage)`.

## What is written, per macro

| macro | roles | state |
| --- | --- | --- |
| `ComputedProperty()` | peer and accessor | both roles typecheck against the toolchain's swift-syntax. The entry point and the expansion harness are not done, so the entry point asserts nothing |
| `DeferredProperty()` | peer and accessor | not started |
| `AppEntity<T>(schema:)`, `AppIntent<T>(schema:)`, `AppEnum<T>(schema:)` | memberAttribute and extension | not started |
| `AssistantEntity`, `AssistantEnum`, `AssistantIntent<T>(schema:)` | memberAttribute and extension | not started |
| `UnionValue()` | expression | not started |

The plugin is a host package, and the rule that builds it is `toolchain/rules/macro/xmake.lua`, not the Swift rule: a plugin
is compiled for the machine running the compiler and loaded with `-load-plugin-executable`.

## Building it

Use the shared store, `.cache/xmake-global`. A private `XMAKE_GLOBALDIR` makes the project re-resolve the whole dependency
chain from the network into an empty store.

Bound every `xmake` call with a timeout and close stdin (`</dev/null`). Start a heavy build only when the machine is idle.
