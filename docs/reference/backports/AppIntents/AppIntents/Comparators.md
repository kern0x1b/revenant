# The comparison operators: the nine fixed equalities and the synthesised ones

Nine types in this module have a hand-written `==` and `hash(into:)` that compare by an `ordinal`, so each case is its own
value and hashes apart from the others. The types, with their case counts:

| type | cases | file |
| --- | --- | --- |
| `HasValueComparisonOperator` | 2 | `frameworks/Backports/src/AppIntents/Queries.swift` |
| `EquatableComparisonOperator` | 2 | `Queries.swift` |
| `OneOfComparisonOperator` | 1 | `Queries.swift` |
| `ComparableComparisonOperator` | 4 | `Queries.swift` |
| `StringComparisonOperator` | 4 | `Queries.swift` |
| `EntityQueryComparatorMode` | 2 | `Queries.swift` |
| `AppShortcutPhraseToken` | 1 | `frameworks/Backports/src/AppIntents/Shortcuts.swift` |
| `ShortcutTileColor` | 16 | `Shortcuts.swift` |
| `SetFocusFilterIntentError` | 2 | `frameworks/Backports/src/AppIntents/SystemIntents.swift` |

The payload enums `IntentFileError`, `EntityQuerySort.Ordering` and the two `StringInterpolation.Token`s are `Equatable` in
Apple's API through a separate conformance, and use the same `ordinal` scheme.

The resolvers (for example `DoubleFromStringResolver`, `IntResolver`, `URLFromStringResolver`, `EmptyResolverSpecification`
and the six in `Values+Foundation.swift`) get their equality and hash from `Resolver: Hashable, Sendable`, which the port's own
`Resolver` in `frameworks/Backports/src/AppIntents/Values.swift` also refines. They have no stored property, so the compiler
synthesises the requirement. They have no hand-written `==` or `hash(into:)`.

Checks: `frameworks/Backports/tests/AppIntents/probe-comparators.swift` holds the call sites. It typechecks against the
host AppIntents SDK and against this module for `armv7-apple-ios6.1.3`. The behaviour of the operators runs only in the
emulator.

The module has no `== { return true }` and no `hash(into:) {}`. A query compares the operator a rule
wrote with the one it runs, so a stub answer would make `lessThan` match as `greaterThan`.
