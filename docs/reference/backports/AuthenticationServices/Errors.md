# AuthenticationServices error structs

`frameworks/Backports/src/AuthenticationServices/Errors.swift` carries four error structs and their `Code` containers:

| Type | Carried |
| --- | --- |
| `ASAuthorizationError` (`_nsError`, `init(_nsError:)`, `errorDomain`, 11 static constants, `Code`) | all |
| `ASCredentialIdentityStoreError` (3 constants, `Code`) | all |
| `ASExtensionError` (5 constants, `Code`) | all |
| `ASWebAuthenticationSessionError` (3 constants, `Code`) | all |

Conformances follow the `_BridgedStoredNSError` shape that CloudKit's `CKError` uses, so each struct conforms to
`CustomNSError`, `Hashable`, `Error` and `Sendable`, and each `Code` to `_ErrorCodeProtocol`.

## Domains and codes

- Domains: `com.apple.AuthenticationServices.AuthorizationError` (`ASAuthorizationErrorDomain`, in
  `frameworks/Backports/src/AuthenticationServices/ASConstants13_0.m`), `ASCredentialIdentityStoreErrorDomain` and
  `ASExtensionErrorDomain` (`ASConstants12_0.m`), and `com.apple.AuthenticationServices.WebAuthenticationSession`
  (`ASWebAuthenticationSession.m`).
- Codes: `ASAuthorizationError` 1000 to 1010, `ASCredentialIdentityStoreError` 0 to 2, `ASExtensionError` 0, 1, 100, 101,
  102, `ASWebAuthenticationSessionError` 1 to 3.

## Shape of `Code`

The file declares each `Code` as a failable Swift enum with cases, following the iOS 26.2 SDK. Its description is the case
name, and a raw value outside the cases gives `none`. The macOS host's AuthenticationServices instead answers
`Code(rawValue:)` for every value and prints it as `...(rawValue: n)`. The domain strings, the user info and the constants
match the host. The shape of `Code` on the device is not measured.

## Checks

`frameworks/Backports/tests/SwiftRuntime/AuthenticationServices/errors/main.swift` is the probe. It builds once against the
macOS host framework and once against `files/AuthenticationServices/Errors.swift` with `-DOURS`, and the two outputs are
compared. The domain lines are checked by a planted wrong domain, which the diff reports.

Build for armv7: `swiftc -target armv7-apple-ios6.1.3` with the `revenant@swift` 6.4 runtime and the iPhoneOS 16.4 SDK
typechecks the file. With `-wmo -O -module-name AuthenticationServices -c` it writes an armv7 object. The file is not
wired into `xmake.lua`, so the swift-runtime recipe does not build it. The object is not linked and not run on an armv7
image or a device.
