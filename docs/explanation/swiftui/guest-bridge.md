# The SwiftUI surface an app needs, and how to reproduce it

An app built against the real SwiftUI requires certain symbols and protocol shapes from the framework. The module must
provide the same ones, so the app links against it without changes. The match is checked by building and linking, not by
reading the interfaces.

## The test app

`frameworks/SwiftUI/tests/data/api/app.swift` is an ordinary SwiftUI app: `@main App`, `WindowGroup`, `NavigationView`,
`List`, `ForEach` over `Identifiable`, `NavigationLink`, `Toggle`, `Button`, `Text` with string interpolation, `@State`,
`@StateObject`, `ObservableObject` with `@Published`, `navigationTitle`.

Build: `swiftc -target arm64-apple-ios14.0 -sdk <SDK 16.4> -F fw -O -wmo -parse-as-library`. `fw/SwiftUI.framework` is a
local copy of the framework from the SDK, which `tools/api_surface.lua prepare` makes in the run's folder, with one line of
`swiftinterface` changed (`os_log` with string interpolation does not rebuild with the 6.4 compiler). The copy is only
used to compile the test app; it is not part of the repository.

The app requires 127 symbols: 64 from SwiftUI, 12 from Combine, 14 from the stdlib, and the rest C and ObjC. Of the 64 SwiftUI
symbols, 35 are functions, initializers and accessors, and 29 are metadata records.

The app contains neither a type layout nor the framework's code. SwiftUI is resilient, so the app builds the metadata of
its own types at run time, and the graph and drawing go through three entry points: `View._makeView`, `View._makeViewList`
and `View._viewListCount`. The app does not import the `_ViewInputs`, `_GraphValue` or `_ViewOutputs` symbols: those types
are opaque to it, and it only passes them on.

## The protocol shapes

`View` has six requirements, in this order. The shapes are the same in iOS 16.0 and 18.0.

| slot | requirement |
|---|---|
| 0 | access to the associated conformance `Body: View` |
| 1 | access to the associated type `Body` |
| 2 | `static _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs` (with a default implementation) |
| 3 | `static _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs` (with an implementation) |
| 4 | `static _viewListCount(inputs: _ViewListCountInputs) -> Int?` (with an implementation) |
| 5 | the getter `body` |

`App` has four requirements: the conformance, the associated type, the getter `body`, and `init()`. `Scene` has the
conformance, the associated type, the getter `body`, and one static method with a default implementation.

## Reproducing the match

`frameworks/SwiftUI/src/` is built for `arm64-apple-ios14.0` against the SDK, with `-enable-library-evolution` (without it the
compiler emits no method descriptors for the protocols). `-D REV_NO_FIELD_REFLECTION` replaces `_forEachField`, which the
prebuilt stdlib does not have.

With the module built this way, the test app's 64 SwiftUI symbols all match. The app is then linked against the module:

```
swiftc -target arm64-apple-ios14.0 -sdk $SDK -o demo-arm64 app-nc.o arm64/SwiftUI-evo-nc.o \
  -framework UIKit -framework Foundation -framework Combine
```

The link succeeds, and zero SwiftUI symbols are unresolved.

## What the check shows and what it does not

The check shows that the app does not need Apple's code: it needs the interface, and that interface is provided in full.

It does not show that the app works. Linking checks names and shapes, not behaviour. The module's `_makeView` semantics are its
own: the engine builds the nodes itself and does not use these entry points. The match of resilient type layouts is not
checked at run time.

## Requirements for the module

1. The module must be named `SwiftUI`, because the manglings depend on it.
2. For the guest build, the module is built with `-enable-library-evolution`.
3. Names and argument labels must match Apple's word for word, including `LocalizedStringKey`, the number of generic
   parameters of the generic types, and the level at which each constraint sits. `ForEach` is declared without
   `Content: View`, and the constraint is added in an extension with the `View` conformance.
4. The order of the protocol requirements must match slot for slot (the table above).

The check of the guest build reads the undefined symbols of the test app's object file:

```
nm -u app.o | sort > undef.txt
```
