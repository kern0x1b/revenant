# The macro rows

Nineteen rows name a macro the framework's compiler expands: sixteen use `AppIntentsMacros` (`AppEntity`, `AppEnum`,
`AppIntent`, `AssistantEntity`, `AssistantEnum`, `AssistantIntent`, `ComputedProperty`, `DeferredProperty`, `UnionValue`) and
three use `TipKitMacros` (`Rule` and `Parameter`). `frameworks/Backports/src/AppIntents/Remaining.swift` declares the AppIntents
macros with the framework's own `@attached` attributes. The TipKit macros are declared nowhere in the tree.

The expansion plugin is Apple's and is not in the repository. The toolchain that the packages build against (`revenant@swift`,
6.4) ships only `libObservationMacros` and `libSwiftMacros` as host plugins, so `#externalMacro(module: "AppIntentsMacros", ...)`
cannot resolve, and the declarations cannot be expanded on the build host. The plugin sources in
`frameworks/Backports/src/AppIntentsMacros/` are not built (see [AppIntentsMacros](../../AppIntentsMacros/README.md)).

The reference for the macros is the interface of the SDK. Each macro's attachments there:

| macro | the interface's attachments |
| --- | --- |
| `ComputedProperty()` | `@attached(peer, names: prefixed(`$`), prefixed(`_`))` and `@attached(accessor, names: named(get), named(set))` |
| `AppEntity<T>(schema:)` | `@attached(memberAttribute)` and `@attached(extension, conformances: AppEntity, AssistantSchemaEntity, names: named(__assistantSchemaEntity))` |
| `AssistantIntent<T>(schema:)` | `@attached(memberAttribute)` and `@attached(extension, conformances: AssistantSchemaIntent, ShowInAppSearchResultsIntent, names: named(__assistantSchemaIntent))` |
| `AppIntent<T>(schema:)` | `@attached(memberAttribute)` and `@attached(extension, conformances: AppIntent, names: named(perform))` |

The dependency loader is in place: `toolchain:modules/revenant/apple/swift_search.lua` passes each dependency's `REVENANT_SWIFT_PLUGINS`
folders as `-plugin-path`, so a package that ships a plugin can be used by a port.

Four schema macros declare a `memberAttribute` role that the plugin does not implement. The interface names the role and not
the attribute it adds, so the expansion is not known. A declared attribute guessed from another source would put code into a
port that the framework may not have there. The rows that depend on them are not implemented:

| row | the role | status |
| --- | --- | --- |
| `AppEntity(schema:)` | `@attached(memberAttribute)` | not implemented |
| `AppIntent(schema:)` | `@attached(memberAttribute)` | not implemented |
| `AssistantEntity<T>(schema:)` | `@attached(memberAttribute)` | not implemented |
| `AssistantIntent<T>(schema:)` | `@attached(memberAttribute)` | not implemented |
| `AppEnum<T>(schema:)` | none | the extension role is implemented |

A port that writes `@AppEntity(schema:)` compiles the declaration and fails at the use, because the plugin does not provide the
role. The declaration is not removed, so the failure happens at the use and not silently.
