# MusicKit for a legacy Apple platform

A module named `MusicKit`, for `armv7-apple-ios6.1.3`, so that a program written against MusicKit 26 compiles and runs on a device
this port serves. It does not build today: `revenant@musickit` refuses on load, because `Catalog.swift` uses `URLComponents`, which
the iOS 6 SDK declares for iOS 7, and `URLQueryItem`, which needs iOS 8.

## What it is

The service is Apple's: the catalogue, the search, the previews and the library are requests to `api.music.apple.com` over the
Apple Music API. What this package adds is the surface: the model types, the requests and the decoding, and `MusicAuthorization`.

The declarations are transcribed from `MusicKit.swiftinterface` of the 16.4 SDK.

## What it answers, and how

| | |
| --- | --- |
| `MusicItemID` | the catalogue's own string for an item, wrapped whole |
| `MusicItem` | what every catalogue item has: its identifier, and nothing else |
| `MusicAuthorization.currentStatus` | `.notDetermined` |
| `MusicAuthorization.request()` | `.denied` |
| the catalogue types, the requests, the responses | carried in `Catalog.swift`; not built at this release (see above) |

`MusicAuthorization` is answered as a device with no Apple Music at all, which is every device this port runs on: no Music app, no
Apple Music account, and no way to grant one. A request therefore answers `.denied`. The call neither fails nor blocks. The
interface's four cases are carried with their four raw values, and a string that is not one of the four is not a status.

## The toolchain

The module compiles for `armv7-apple-ios6.1.3`, not for 6.0: the port's Swift standard library declares 6.1.3 as its own minimum.
The compiler comes from `swift-runtime`'s `SWIFT_EXEC`, not from a path. The patch
`packages/s/swift/patches/no-minimum-ios-for-a-bundled-runtime.patch` removes the check that refuses a target below iOS 7.

## `async`

An `async` function compiles for `armv7-apple-ios6.1.3` under the port's flags, with no extra flag. The runtime the port builds carries
`libswift_Concurrency.dylib` and `_Concurrency.swiftmodule` for that release, so the catalogue requests are written with `async`.

Not measured: an `async` call runs on a device at 6.1.3. That needs the emulator or a device.

## Not carried yet

The players and `MusicLibrary` are not carried. The surface is 1316 rows. What is here is the identity every item has, the authorization
a client asks for before it uses any of it, and the catalogue in `Catalog.swift`.

## The catalogue

`Catalog.swift` carries the requests and the types, against the documented Apple Music API. Each URL is composed with `URLComponents` and
`URLQueryItem`, which is the refusal named at the top, so no install builds these files today.

| | the path this sends |
| --- | --- |
| `MusicCatalogSearchRequest` | `GET /v1/catalog/{storefront}/search?term=…&types=…&limit=…&offset=…` |
| `MusicCatalogResourceRequest` | `GET /v1/catalog/{storefront}/{type}/{id}?include=…` |
| `MusicCatalogChartRequest` | `GET /v1/catalog/{storefront}/charts/{type}?limit=…` |
| `MusicDataRequest` | whatever URL the caller built, which is what the interface's own is |

The types the service sends are `Song`, `Album`, `Artist`, `Playlist`, `Artwork`, and `MusicItemCollection` with its `next` URL for the
page after. The storefront is the one the developer registered, and `us` is the default. The release has no way to ask a device its
region (`Locale.current` is iOS 10), so a storefront a caller did not name is the registered default.

Identity, authorization and the token compile for `armv7-apple-ios6.1.3` under the port's flags, and the C shim builds on its own.

### Build notes

**`Sendable` is a warning.** `URL`'s and `Artwork`'s `Sendable` conformances are gated above 6.1.3, so every type that conforms warns
that a stored property is not `Sendable`. The conformances are kept, and the warnings remain at this release.

**The token is minted.** `MusicDeveloperToken.mint` takes the `.p8` key that Apple gives an application (a PEM), reads the 32 private-scalar
bytes out of the DER its body decodes to, signs the base64url of the header and of the payload joined by a dot, and returns the three
base64url parts. The curve is `revenant@micro-ecc` through a shim that calls the same functions as `RevenantCKWebAuth.c`, so the port has
one implementation of the curve. The signature is the raw `r || s` that a JOSE verifier reads, converted from the DER that micro-ecc produces.

The base64 is the module's own in both directions (`RevenantBase64URL`, with a decoder beside the encoder), because
`Data.base64EncodedString(options:)` and its inverse are marked iOS 7 by this release's Swift Foundation overlay.

The host check that signs with a key made by OpenSSL and verifies with OpenSSL is not in the repository. It is the only check of the token:
no device run exists, so the token is verified on a Mac only.
