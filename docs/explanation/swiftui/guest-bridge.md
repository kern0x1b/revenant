# The SwiftUI surface an app needs, and how to reproduce it

An app built against the real SwiftUI requires certain symbols and protocol shapes from the framework. The module must
provide the same ones, so the app links against it without changes. The match is checked by building and linking, not by
reading the interfaces.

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

With the module built this way, the 64 SwiftUI symbols that the test app used all match (the app is no longer in the tree). The app is then linked against the module:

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

The check of the guest build reads the undefined symbols of an app's object file:

```
nm -u app.o | sort > undef.txt
```
