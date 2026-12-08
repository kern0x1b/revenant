# StoreKit on iOS 6: manage subscriptions

`AppStore.showManageSubscriptions(in:)` is the call that Telegram makes for "Manage Subscriptions". Apple's `AppStore` enum is StoreKit 2,
which is Swift only and has no Objective-C header, so the SDK declares it in a Swift module that iOS 6 does not have. The package
`revenant@storekit` is the Swift overlay `swiftStoreKit` that carries it (`frameworks/Backports/src/StoreKit/AppStore.swift`).

## What the overlay is

- It is built with `-import-underlying-module`, like the SceneKit, Vision and AuthenticationServices overlays. A Swift module named
  `StoreKit` would otherwise shadow the SDK's clang module of the same name. With the flag it re-exports it, so `SKPaymentQueue`,
  `SKProductsRequest`, `SKMutablePayment` and the rest are the SDK's, and iOS 6 has all of them.
- A consumer takes `StoreKit.swiftmodule` and `libswiftStoreKit.dylib` from the package, puts the module folder on `-I` and links the dylib.
- `showManageSubscriptions(in:)` is `@MainActor`, `async` and `throws`, like the system one. It calls `-[UIApplication openURL:]` for
  `prefs:root=STORE` and throws `URLError(.unsupportedURL)` when the system refuses the URL. It does not use the scene, because iOS 6 has
  no scenes.

## Target page

iOS 6.1.3 has no page for subscriptions that an app can open:

- The App Store app registers the schemes `itms-apps`, `itms-appss` and `itms-services`. The strings the iOS 6.1.3 shared cache holds for
  `itms-apps:` are the actions `?action=software`, `?action=updates`, `?action=newsstand` and `?action=passbook`. The cache has no
  `manageSubscriptions`, `wa/manage` or `wa/subscriptions` string.
- The web page `https://apps.apple.com/account/subscriptions` is for a browser and does not manage a subscription on iOS 6.
- Settings registers the scheme `prefs`. `uiopen "prefs:root=STORE"` opens Settings' "iTunes & App Stores" pane, which shows the
  signed-in Apple ID at the top. The Apple ID leads to the account page where subscriptions are managed.

No test in the tree covers the account page behind the Apple ID, or the call from an app that has a window scene.

## Tests

- `frameworks/Backports/tests/storekit_test.lua`: the URL the overlay opens, and that the compiled `SKPayment+ApplicationUsername.o`
  implements the two members it adds.
- `frameworks/Backports/tests/framework_overlay_test.lua`: the overlay builds for armv7 iOS 6.0 against the lowered SDK, and Telegram's
  lines (`AppStore.showManageSubscriptions(in:)` and the `SKPaymentQueue` observer in `InAppPurchaseManager`) typecheck with it. The same
  fixture fails with `cannot find 'AppStore' in scope` without it.
