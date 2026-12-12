# ASCredentialUpdater on iOS 6

`ASCredentialUpdater` (iOS 26) is a Swift-only class in the SDK. The backport
(`frameworks/Backports/src/AuthenticationServices/Updater/ASCredentialUpdater.swift`) declares the four reporting methods
with the SDK's labels, each `async throws`. Each one throws an `NSError` with code 1004 in the domain
`com.apple.AuthenticationServices.AuthorizationError`. iOS 6 has no passkeys and no credential store to report to, so a
caller sees a failure and no report is made.

It is a dylib overlay (`swiftAuthenticationServices`), not a static module. A consumer takes its module and its
`libswiftAuthenticationServices.dylib` from the `revenant@authenticationservices` package, as it takes the other store
dylibs, and needs no `-I` of a built target.

The module is named `AuthenticationServices`, as the SDK framework is. It is compiled with `-Xfrontend
-import-underlying-module` and does not import itself, so it carries the SDK's Objective-C declarations together with
`ASCredentialUpdater`.

## Checks

`frameworks/Backports/tests/framework_overlay_test.lua` builds the overlay for armv7 at iOS 6.0 and typechecks
`frameworks/Backports/tests/AuthenticationServices/updater.swift`. The fixture uses the reporting calls of
`ASCredentialUpdater` and the passkey registration calls of `ASAuthorizationController` with its delegate and presentation
protocols.
