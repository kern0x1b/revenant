# CKError

`frameworks/Backports/src/CloudKit/CKError.swift` carries the `CKError` struct and its `CKError.Code` container.

| Rows | Carried | Not carried |
| --- | --- | --- |
| `CKError` struct, `_nsError`, `init(_nsError:)`, `errorDomain`, `partialErrorsByItemID`, `retryAfterSeconds` | all | - |
| `CKError` static constants, one per code (37) | all | - |
| `CKError.Code` enum, its 37 cases, `rawValue`, `init(rawValue:)`, `RawValue`, `_ErrorType` | all | - |
| `serverRecord`, `clientRecord`, `ancestorRecord` | - | their type is `CloudKit.CKRecord`, which is not visible to Swift on armv7 (see [CKRecord](CKRecord.md)) |

The file is built into the `swiftCloudKit` overlay in `frameworks/Backports/src/Swift/xmake.lua`, which `revenant@cloudkit` links.

## Constants

- Codes: 1 to 37, one per case.
- Domain and keys: `CKErrorDomain`, `CKPartialErrorsByItemIDKey` = "CKPartialErrors", `CKErrorRetryAfterKey` = "CKRetryAfter".
  The backports define the same strings in `frameworks/Backports/src/CloudKit/CKConstants8.m`.

## Shape of `CKError.Code`

The file follows the iOS 26.2 declaration: `Code` is a failable enum whose description is the case name (`unknownItem`).
On the macOS host, `CKError.Code` is not a Swift enum: `Code(rawValue:)` is not failable and its description is
`CKErrorCode(rawValue: n)`. The domain, the keys, the user info and the constant values match the host. No test on a device covers
the shape.

## Checks

`frameworks/Backports/tests/SwiftRuntime/CloudKit/main.swift` is the probe. It builds once against the macOS host CloudKit and
once against `frameworks/Backports/src/CloudKit/CKError.swift` with `-DOURS`, and the outputs are compared.

Typecheck for armv7: `swiftc -target armv7-apple-ios6.1.3 -sdk iPhoneOS16.4.sdk` with the installed swift-runtime resource
directory and its `share/lift/vfs.yaml` exits 0. This is a typecheck only. No armv7 object is linked, and nothing runs on
the emulator or a device.
