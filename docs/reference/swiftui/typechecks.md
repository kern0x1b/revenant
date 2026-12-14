# Builder typechecks

`frameworks/SwiftUI/tests/typechecks/` holds snippets the result builders must accept or refuse, each one a test of the
`SwiftUITypeChecks` target: `xmake test -P . SwiftUITypeChecks/*` from the top of revenant, after the `SwiftUI`
target is built. A positive snippet passes when it compiles with nothing said; a negative one passes when the
compiler refuses it and its first error names the reason the snippet exists. Each test's compiler output is in
the target's autogen folder, `<name>.log`.

| test | snippet | refused for |
| --- | --- | --- |
| `tables-positive` | `frameworks/SwiftUI/tests/typechecks/tables/positive.swift` | compiles: a table over a collection of rows, the row value reaching through `ForEach` and `Group` as the element's own type |
| `tables-negative` | `frameworks/SwiftUI/tests/typechecks/tables/negative.swift` | `conform to 'TableRowContent'`: a `Text` is not table content |
| `maps-positive` | `frameworks/SwiftUI/tests/typechecks/maps/positive.swift` | compiles: the `Map`, marker, annotation, overlay, control, camera, style and look-around calls that `expo-maps` makes |
| `maps-negative` | `frameworks/SwiftUI/tests/typechecks/maps/negative.swift` | `conform to 'View'`: a `Marker` is map content, not a view |
| `tables-negative-widget-bundle` | `frameworks/SwiftUI/tests/typechecks/tables/negative-widget-bundle.swift` | `could not be inferred`: a bare `if` in a widget bundle |
| `tables-negative-widget-concrete` | `frameworks/SwiftUI/tests/typechecks/tables/negative-widget-concrete.swift` | `could not be inferred`: the same with a named widget type |
| `tabs-positive` | `frameworks/SwiftUI/tests/typechecks/tabs/positive.swift` | compiles |
| `tabs-negative` | `frameworks/SwiftUI/tests/typechecks/tabs/negative.swift` | `conform to specified type 'TabContent'` |
| `geometry-positive` | `frameworks/SwiftUI/tests/typechecks/geometry/positive.swift` | compiles |
| `hosting-positive` | `frameworks/SwiftUI/tests/typechecks/hosting/positive.swift` | compiles |
| `combine-positive` | `frameworks/SwiftUI/tests/typechecks/combine/positive.swift` | compiles |
| `combine-negative` | `frameworks/SwiftUI/tests/typechecks/combine/negative.swift` | `cannot find type 'AnyCancellable' in scope` |

The widget-bundle tests guard the bundle against a bare `if`. To check that they catch a regression, add the mutant:

The mutant is `static func buildOptional(_ widget: (any Widget)?) -> some Widget` in
`frameworks/SwiftUI/src/Widgets.swift`, which 26.2 does not have. Add it, build the module, run the two widget-bundle tests,
and they turn red; that is what the case is for.
