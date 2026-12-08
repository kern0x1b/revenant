# How it works

Apple's SwiftUI cannot run on iOS 6. It has no armv7 build, it needs Metal, and it depends on system images the phone
does not have. So this project re-implements the *API* on the UIKit of iOS 6, with
[Combine](../../reference/combine/features.md), a Combine for iOS 6, standing in for Apple's Combine. An app written in
ordinary SwiftUI syntax compiles against it and comes out as a native-looking iOS 6 app.

The module keeps Apple's name: the mangled names of every symbol an app takes from SwiftUI depend on it. The project, its
directory and its build targets carry the same name.

Compatibility is by source and by symbol surface. An app's source compiles without change. The guest build for the
recompiler exposes the SwiftUI symbols of a test app built against Apple's interface, see [the guest bridge](guest-bridge.md).
Binary compatibility with Apple's SwiftUI is not a goal.

- **Node tree.** Every view becomes a node. Primitive views (`Text`, `Button`, stacks) own UIKit views; composite views
  own a child node and re-evaluate `body` when their state changes.
- **Reconciliation.** A node is reused when the type of its view is unchanged, and skipped entirely when the view's bytes
  and the environment are unchanged. `if`/`else` branches are distinct identities, as in SwiftUI.
- **Dependencies.** A view's stored properties are read reflectively once per type, so `@State` and `@ObservedObject`
  find their nodes without code generation.
- **Layout.** Sizes are proposed and reported in points, cached per node, and applied to UIViews by size and centre.
  Only the nodes marked dirty are laid out again.
- **Animation.** Ordinary properties are handed to `UIView.animate`; data that UIKit cannot interpolate is driven frame
  by frame by a display-link animator.
- **Transactions.** A state change marks the node dirty and schedules a flush on the main queue. The flush redraws nodes
  from the root to the leaves and skips descendants of nodes already redrawn.
- **Combine** is the package `combine` (OpenCombine with our patches), built with the same Swift runtime; it is a module
  named `Combine`, so apps write `import Combine`. The component `frameworks/Combine` holds the tests that run against it.
- **Mapping to UIKit.** `Text` is a `UILabel`, `Button` a rounded-rect `UIButton`, `Toggle` a `UISwitch`, `TextField` a
  rounded `UITextField`, `List` a `UITableView` with our own data source, `NavigationView` a `UINavigationController`,
  `UIHostingController` as in Apple's. Maps are an `MKMapView`, see [why MapKit](maps.md).
- **Field reflection checks itself.** The reflection that finds `@State` and the other property wrappers in a view checks
  itself once. If the runtime's entry points disagree with Swift's layout, it falls back to the struct's type metadata and
  a `Mirror`.

## Limits

- `@Observable` and the Observation macros are not supported.
- Apple's SwiftUI is not in the repository. Its interface is the reference, and the tools in `frameworks/SwiftUI/tools/`
  read it from the SDK.
- The API that iOS 6 cannot honour is declared and ignored, or simplified; the ledger lists each one
  ([ledger](../../reference/swiftui/ledger.md)).
