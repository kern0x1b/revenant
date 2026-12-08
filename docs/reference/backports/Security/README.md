# Security on iOS 6: access control, keys and shared credentials

What the Security backport answers, where each answer comes from, and what no test in the tree covers on a device. The backport is
`frameworks/Backports/src/Security`. Its host tests are `tests/security_access_control_test.lua`, `tests/security_shared_web_test.lua`,
`tests/security_item_test.lua` and `tests/security_key_test.lua`.

## Sources of the answers

- **macOS 27 Command Line Tools SDK.** The oracle for the shared parts: SecAccessControl, SecKey export and key operations, and the shared
  web credential calls. The access-control and shared-credential parity tests compile one fixture against the system's Security framework and
  against the backport source, and require identical output.
- **iOS 6.1.3 image.** The release itself, for what iOS 6 has: the keychain and SecKey, and the MobileKeyBag and
  ManagedConfiguration images read from the 6.1.3 image. Keychain calls on iOS 6 are blocked (see "Keychain on iOS 6").
- **No iOS 8+ test.** No test runs on iOS 8 or later. The iOS 8+ answers for SecAccessControl error paths, Secure Enclave keys and valid
  shared web credential requests are not verified on iOS. The backport follows the macOS answers where they exist.

## Access control (`SecAccessControlCreateWithFlags`)

- The protection must be one of `kSecAttrAccessibleWhenUnlocked`, `AfterFirstUnlock`, `Always`, `WhenUnlockedThisDeviceOnly`,
  `AfterFirstUnlockThisDeviceOnly`, `AlwaysThisDeviceOnly` or `WhenPasscodeSetThisDeviceOnly`. A NULL protection, a non-string and any other
  string give `errSecParam` (-50).
- These flag sets give -50: `Or` with `And`; `biometryAny` with `biometryCurrentSet`; `userPresence` with `biometryAny`,
  `biometryCurrentSet`, `devicePasscode`, `companion`, `Or`, `And`, or the reserved bit 2 (`1 << 2`).
- These are accepted: any single flag; `biometryAny` with `devicePasscode`, `companion` or `Or`; `devicePasscode` with `companion` or `Or`;
  `userPresence` with `privateKeyUsage` or `applicationPassword`; `Or` with `privateKeyUsage`, `applicationPassword` or `devicePasscode`;
  and unknown bits above bit 2.
- The type name is `SecAccessControl`. `CFEqual` holds when protection and flags are both equal. macOS's `CFHash` is identity-based; the
  backport's hash agrees with its equality, which is the contract the release keeps.

## Secure Enclave keys

On macOS, the oracle for the public API:

- An ephemeral key with `kSecAttrTokenIDSecureEnclave`, `ECSECPrimeRandom`, 256 bits and `privateKeyUsage` is created without an entitlement.
  Its token reads `com.apple.setoken`.
- `SecKeyCopyExternalRepresentation` on the private half gives NULL with `NSOSStatusErrorDomain` -4 and the text "export not implemented for
  key". The backport gives the same answer.
- The public half exports as 65 bytes beginning `04`.
- ECDSA signing (X9.62, SHA-256) with `privateKeyUsage` alone verifies, and `ECDHKeyExchangeStandard` gives 32 bytes. Neither asks for user
  presence.
- Permanent Secure Enclave keys are not covered by the macOS oracle; only ephemeral ones are.

### The representation on iOS 6

iOS 6 has no Secure Enclave, and the calls that take an EC key (`SecKeyCreateRandomKey` with `kSecAttrTokenIDSecureEnclave`,
`SecKeyCreateSignature`, `SecKeyCopyKeyExchangeResult`) are iOS 8 and later. The key the backport returns is a genuine `SecKeyRef` on the
device, so `CFGetTypeID(key) == SecKeyGetTypeID()` and the system's SecKey calls work on it. The backport makes it with `SecKeyCreate`, which is in
the 6.1.3 Security image. The call is looked up with `dlsym` and passed a descriptor of the backport's own
(`frameworks/Backports/src/Security/SecureEnclaveKey9.m`, the `TARGET_OS_IPHONE` branch). The descriptor is the version 2 `SecKeyDescriptor` of
Apple's open source Security (Security-55179.13, `sec/Security/SecKeyPriv.h`):

- `version` 2 and `extraBytes` 0, so the system leaves `key` NULL. The descriptor's `init` stores a pointer to the backport's state there, and
  `destroy` frees it.
- `rawSign` (private keys only), `rawVerify`, `blockSize` (32), `copyDictionary`, `getAlgorithmID` (3, ECDSA) and `copyPublic` (the 65-byte point)
  do the work through micro-ecc. `encrypt`, `decrypt` and `compute` are NULL. The system checks `encrypt` and `decrypt` for NULL before it calls
  them, and nothing in 55179.13 calls `compute`, so key agreement goes through the backport's exchange path (`RevenantSecKeyECExchange`).
- The state holds the tag, the 65-byte point, the scalar of an ephemeral key, and the flags. A permanent key keeps its scalar in the keychain.

The layout matches the 6.1.3 Security image: `SecKeyCopyPublicBytes` reads the descriptor's `version` at offset 0 and returns -4 below 2, and
the release reads `rawSign` at +0x14, `blockSize` at +0x28, `copyDictionary` at +0x2c and `copyPublic` at +0x34, which is the open source v2
layout on armv7 (`key_class` at +0x8, `key` at +0xC). The constants are `kSecKeyEncodingBytes` 7 and `kSecECDSAAlgorithmID` 3.

On the host, macOS has no `SecKeyCreate`, so the host build keeps the backport's own CoreFoundation type `RevenantSecKey` with the same state
(the `#else` branch). That type is only the host's fallback. Its `CFGetTypeID` is not `SecKeyGetTypeID()`, and the host parity test covers the
backport's public API (`SecKeyCopyPublicKey`, `SecKeyCopyExternalRepresentation`, sign, verify, key agreement), not the system's SecKey accessors
on the key.

### Keychain material for permanent keys

- The private scalar: service `org.revenant.secure-enclave.private`, account the hex of the application tag, stored with the key's protection
  class and its `SecAccessControl`. Every read goes through `SecItemCopyMatching`, so the SecItem gate applies to each signature and exchange.
- The public point (65 bytes): service `org.revenant.secure-enclave.public`, `AfterFirstUnlockThisDeviceOnly`, so a lookup of the public key
  needs no gate.

Permanent keys keep the material in the keychain: an in-memory key does not outlive the process, and a scalar stored without access control
would be readable by anything under the app's access group without the gate.

### What the key answers

- Create: P-256 only, 256 bits. A permanent key needs an application tag, and the tag must be free.
- Export: the private half returns -4 with "export not implemented for key". The public half returns the 65-byte point beginning `04`.
- Sign and verify: ECDSA, X9.62, SHA-256, through micro-ecc. The signature is DER.
- Key exchange: raw ECDH, `kSecKeyAlgorithmECDHKeyExchangeStandard` and `kSecKeyAlgorithmECDHKeyExchangeCofactor`. P-256 has cofactor 1, so the
  two agree. The X9.63 KDF variants return -50, because the backport does not derive keys.
- Lookup: `SecItemCopyMatching` with `kSecClassKey` and an application tag returns the key when the system does not enforce access control.
  Delete removes both items.

### Limits

1. No test on a device covers the genuine `SecKeyRef` with the system's SecKey accessors (`SecKeyGetBlockSize`, `SecKeyGetAlgorithmID`,
   `SecKeyCopyPublicBytes`, `SecKeyRawSign`, type identity). The check needs an armv7 build and an iphoneos configuration.
2. On iOS 6 a key whose access control asks for user presence or a passcode fails closed. No test on a device runs the passcode prompt.
3. Ephemeral keys live in memory. Permanent keys need the keychain, which returns -25308 on iOS 6 (see "Keychain on iOS 6"), so the
   permanent path is not exercised on iOS 6.

### Host verification

`tests/security_key_test.lua` runs one fixture against macOS's Security framework and against the backport with the emulation on. The outputs
must equal each other and a literal contract: create, the export length and prefix, the export refusal -4, sign and verify (own key, other key,
tampered message), and the ECDH length and symmetry. The backport's DER signature and public point verify with `openssl dgst -sha256 -verify`,
and a changed message fails. micro-ecc is fetched at its pinned commit by `tests/Security/micro_ecc.lua`.

## Keys made from data (`SecKeyCreateWithData`)

A prebuilt SDK (reCAPTCHA Enterprise) calls `SecKeyCreateWithData` for an RSA public key (`kSecAttrKeyClassPublic`, `kSecAttrKeyTypeRSA`) and
`SecKeyVerifySignature` with `kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA256`. The backport covers more than that, because the call is one
API: RSA public and private, and EC public and private.

Oracle: macOS's Security, through `tests/Security/keydata/main.c` (`rsa` and `ec` modes, fixtures made with openssl in `fixtures.h`). The recorded
outputs are `keydata/rsa.txt` and `keydata/ec.txt`. macOS behaves as follows:

- A missing dictionary, or a missing `kSecAttrKeyType` or `kSecAttrKeyClass`, fails with `errSecParam`. The symmetric class is
  `errSecUnimplemented`; any other class is `errSecParam`. A type other than RSA and EC is `errSecParam`.
- RSA public data is PKCS#1 `RSAPublicKey` or an SPKI with the `rsaEncryption` OID; bytes after the DER value are accepted. RSA private data is
  PKCS#1 `RSAPrivateKey` (nine integers, version 0). Private data with the public class, public data with the private class, garbage and empty
  data fail.
- EC public data is 65 bytes `04 || X || Y`; EC private data is 97 bytes `04 || X || Y || K`. A hybrid prefix (`06` or `07`) is accepted when its
  parity matches Y; a point off the curve fails.
- The public key of a private key made from data signs and verifies, and a private EC key made from data exchanges.

How the backport does it:

- RSA does not use the keychain. The iOS 6 Security exports `SecKeyCreateRSAPublicKey` and `SecKeyCreateRSAPrivateKey(allocator, bytes, length,
  encoding)`, which build an in-memory key; encoding 1 is PKCS#1. The backport cuts the PKCS#1 value out of an SPKI or out of trailing bytes first.
- EC goes to the Secure Enclave emulation with an imported flag (`RevenantSecureEnclaveKeyCreateImported`): the key has no token id, exports as
  the data it was made from (65 or 97 bytes), and signs and exchanges with micro-ecc.
- `SecKeyCopyAttributes` on a key that is not in the keychain falls back to the key's own `SecKeyCopyAttributeDictionary` (on iOS 6: `type` `42`
  for RSA, `kcls` `0` public and `1` private, `bsiz`), which gives `kSecAttrKeyType` and `kSecAttrKeyClass`. Without it the backport could not tell
  the type of a key made from data.
- `SecKeyVerifySignature` and `SecKeyCreateSignature` carry the ten RSA PKCS#1 v1.5 algorithms (Digest and Message for SHA-1, -224, -256, -384,
  -512). The release's `SecKeyRawSign` and `SecKeyRawVerify` with `kSecPaddingPKCS1SHAx` take a digest, not a message: a Message algorithm is
  hashed first, and a Digest algorithm must receive exactly the digest length.

Boundary: the export of a private RSA key made from data (`SecKeyCopyExternalRepresentation`) is not implemented. The iOS 6 SPI gives no
private bytes back (`SecKeyCopyPublicBytes` returns the public key for both classes; the attribute dictionary's `v_Data` is empty for a private
key), so the backport fails with -4. macOS returns the PKCS#1 DER. The SDK does not call it.

Verification: `tests/security_key_test.lua` runs the `keydata` program on macOS and on the emulation (EC lines must equal `ec.txt`, the macOS RSA
lines must equal `rsa.txt`). The device check, `SecurityKeyDataProbe`, compiles the backport sources into one armv7 program, runs it in `rsa`
and `ec` modes on iOS 6.1.3, and its output matches both files line by line.

## Keychain on iOS 6

- The iOS 6.1.3 `Security.framework` does not export `kSecAttrKeyTypeECSECPrimeRandom`. A binary that references it fails at launch with
  `Symbol not found`. The backport defines the constant as `"73"`.
- `SecKeyGeneratePair` with the EC key type returns -4 (`errSecUnimplemented`).
- On iOS 6 hardware every keychain call tested returns -25308 (`errSecInteractionNotAllowed`): a lookup of an absent item, a generic password added
  with each accessibility class, and key generation. The result is the same for root, for `mobile`, and for an app with
  `keychain-access-groups`. The cause is not identified. Because of it, the persistent-reference read of a private key and the storage of an
  emulated key are not exercised on iOS 6.
- The probe is `tests/Security/device/probe.c`, built by the `SecurityProbe` target. It also reads the MobileKeyBag lock state. On iOS 6.1.3 without
  a passcode, `MKBGetDeviceLockState(NULL)` returns 3, `MKBDeviceUnlockedSinceBoot()` returns 1, and `MKBUnlockDevice` is exported (checked with
  `dlsym`, not called).

## SecItem access control on iOS 6

- `SecItemAdd`, `SecItemCopyMatching`, `SecItemUpdate` and `SecItemDelete` are defined by the backport and forwarded to the system's Security
  image through `dlsym`, as the IOSurface wrapper does. On a system that enforces access control (iOS 8 and later, detected by
  `SecAccessControlGetTypeID`) the forwarders pass every call through unchanged.
- On iOS 6 an item that carries `kSecAttrAccessControl` with a user-authentication flag is gated in the backport. A query that forbids UI gets
  `errSecInteractionNotAllowed` (-25308). A query that allows UI runs the LocalAuthentication device-owner evaluation first and fails when that
  evaluation is refused, so with no passcode set the gate fails closed. The gate's state is a sidecar generic-password item keyed by the SHA-256
  of the item's persistent reference.
- The host test (`tests/Security/items/contract.c`) checks a literal contract: add ok, copy and update without UI -25308, cleanup ok. It is
  not a macOS oracle: macOS refuses to add an access-control item from a command-line process (-34018, `errSecMissingEntitlement`). No test on a
  device covers this path.

## Shared web credentials

macOS answers (the oracle):

- `SecAddSharedWebCredential` with a NULL or empty fqdn: callback with `errSecParam` (-50), asynchronously.
- `SecAddSharedWebCredential` with a valid fqdn, with or without a password: callback with -4, "SecAddSharedWebCredentialSync not supported on
  this platform". The backport gives the same, because writing into Safari's group is not implemented.
- `SecRequestSharedWebCredential` with a NULL or empty fqdn: callback with NULL credentials and -50.
- `SecRequestSharedWebCredential` with a valid fqdn: on a headless macOS host it gives no callback, so its answer is not taken from macOS. The
  backport answers by the iOS 8+ rules below.
- `SecCreateSharedWebCredentialPassword` gives 15 characters in four groups of three separated by hyphens, with a digit, an upper-case and a
  lower-case letter.
- The SDK constants: `kSecSharedPassword` is `spwd`, `kSecAttrServer` is `srvr`, `kSecAttrPort` is `port`. The credential dictionary of
  `SecRequestSharedWebCredential` has `kSecAttrServer`, `kSecAttrAccount` and `kSecSharedPassword`, plus `kSecAttrPort` when the port is not 443
  (`SecSharedCredential.h`).

### `SecRequestSharedWebCredential` on iOS 8+, from the rules

For a valid fqdn the backport answers by the rules iOS 8+ states in `SecSharedCredential.h`: the request must match an entry in the calling app's
`com.apple.developer.associated-domains` entitlement. The backport checks, in this order:

1. The app's own entitlements, read from the embedded signature of its main executable (`LC_CODE_SIGNATURE`, the `CSSLOT_ENTITLEMENTS` blob of the
   superblob, an XML plist). `com.apple.developer.associated-domains` must contain `webcredentials:<fqdn>`. Otherwise the callback gets
   `errSecMissingEntitlement` (-34018).
2. `https://<fqdn>/apple-app-site-association` is fetched (15 s timeout, status 200). Its `webcredentials.apps` must list the app's
   `application-identifier`. Otherwise, or when the file cannot be read, the callback gets `errSecAuthFailed` (-25293).
3. The internet passwords of keychain group `com.apple.cfnetwork` with `kSecAttrServer` equal to the fqdn are returned, with the account when one
   was asked for. An empty match gives an empty array and `errSecItemNotFound` (-25300), as the header says. Any other keychain status gives NULL
   and that status.

Facts behind the choices:

- The group is the one MobileSafari holds: on the 6.1.3 image its `keychain-access-groups` entitlement is `com.apple.cfnetwork`,
  `com.apple.identities`, `com.apple.mobilesafari` and `com.apple.certificates`. The iOS 6.1.3 keychain database holds items in
  `com.apple.cfnetwork`; their server values are not listed here.
- The codes of steps 1 and 2 are the backport's own choice; the iOS 8+ answers for them are not known. The 6.1.3 image has none of the strings
  `apple-app-site-association`, `webcredentials`, `associated-domains`, `SharedWebCredential`, `kSecSharedPassword`, `swcd` or
  `site-association`, in its rootfs or its dyld cache, so the association check is an iOS 8+ mechanism the release does not contain. The codes
  stay as chosen until an iOS 8+ image is read.
- On macOS 27 an ad-hoc signed copy that carries `com.apple.developer.associated-domains` (or `application-identifier`) is killed at launch
  (exit 137), so the positive path cannot run on the host. `tests/security_shared_web_test.lua` runs an unentitled binary and checks -34018, which
  also walks its real signature. No test on a device covers steps 2 and 3; they need an app bundle that carries the entitlements.

## LocalAuthentication

- `tests/LocalAuthentication/device/probe.m` compiles the backport's `LAContext.m` and `LAErrorDomain.m` into a binary and runs it on iOS 6.1.3
  without a passcode.
- Biometrics policy: `canEvaluatePolicy` NO, code -6, and `evaluatePolicy` the same. On iOS 6.1.3 devices without Touch ID this is
  `kLAErrorTouchIDNotAvailable`, which is `kLAErrorBiometryNotAvailable` in the macOS 27 SDK (`LAPublicDefines.h`).
- Device-owner policy: `canEvaluatePolicy` NO, code -5 (`Passcode not set.`), and `evaluatePolicy` the same. -5 is `kLAErrorPasscodeNotSet`. The
  answer follows the MobileKeyBag lock state 3, which is the no-passcode state.
- iOS 6 has no LocalAuthentication framework, so the answers follow the iOS 8+ contract. The iOS 8+ values are not verified on iOS.
- With a passcode set (any lock state other than 3) `canEvaluatePolicy` answers YES, and `evaluatePolicy` shows the backport's passcode prompt
  (`frameworks/Backports/src/LocalAuthentication/RevenantPasscode.m`, an alert with a secure field; the number pad for the simple form). The reply
  is YES only when `MKBUnlockDevice` accepts the entry. Any other answer is NO: a refused check (`RevenantPasscodeUnavailable`) gives
  `LAErrorNotInteractive`, a wrong entry gives `LAErrorAuthenticationFailed`, and Cancel gives `LAErrorUserCancel`. The prompt makes one attempt
  per call and refuses a second prompt while one is showing.
- The form of the prompt comes from the system's own record, `-[MCPasscodeManager currentUnlockScreenType]` (see "Passcode form"): the number pad
  when the stored form is numeric, the full keyboard when it is alphanumeric, and the full keyboard when the framework cannot be read. The simple
  form accepts four or more digits. The entry is sent to `MKBUnlockDevice` as its UTF-8 bytes, the encoding the 6.1.3 caller uses (see
  "MobileKeyBag and the passcode").
- On the Mac the MobileKeyBag path resolves through the system's dyld cache and `MKBGetDeviceLockState` returns a state other than 3, so the host
  cannot stand in for the no-passcode device. `tests/localauth_passcode_test.lua` replaces `RevenantPasscodeUnlockDevice` and checks the mapping,
  the validation, the outcome, and that evaluation fails closed (-1004) when the prompt is not available.
- No test on a device runs the prompt. Lock states other than 3 are read as "passcode set"; only the no-passcode state (3) has been observed on a
  device.

## Passcode form (ManagedConfiguration, 6.1.3 image)

Read from the iOS 6.1.3 ManagedConfiguration image (`/System/Library/PrivateFrameworks/ManagedConfiguration.framework/ManagedConfiguration`,
extracted from the dyld cache with `xmake firmware --library=... extract 6.1.3` and disassembled with `llvm-objdump --triple=thumbv7-apple-ios6.1
--mcpu=cortex-a8`; selectors and key strings resolved from `__objc_selrefs` and the CFString literals). The framework's own files on the rootfs
are `defaultRestrictions.plist`, `defaultSettings.plist` and `publicRestrictionKeys.plist`. No test on a device calls these methods.

- `-[MCPasscodeManager currentUnlockScreenType]` returns the `keyboardType` value of the stored passcode characteristics, or 2 when that value is
  absent. The characteristics are `-[MCPasscodeManager _passcodeCharacteristics]`, the `characteristics` entry of `_publicPasscodeDict`. The
  public record lives under `Library/ConfigurationProfiles/PublicInfo`; its file name is not a literal string in the image.
- `-[MCPasscodeManager changePasscodeFrom:to:outError:]` writes that value when a passcode is set: it calls
  `+[MCPasscodeManager unlockScreenTypeForPasscodeCharacteristics:]` on the new passcode's characteristics and stores the NSNumber under
  `keyboardType`.
- `+[MCPasscodeManager unlockScreenTypeForPasscodeCharacteristics:]` reads `length` and `allDigits`: length 0 gives 0; `allDigits` NO gives 2;
  `allDigits` YES with length 4 gives 0; `allDigits` YES with any other length gives 1. Read as a form: 0 and 1 are numeric entries, 2 is
  alphanumeric. The number-pad mapping in SpringBoard is not read.
- `+[MCPasscodeManager unlockScreenTypeForRestrictions:]` gives the form for a new passcode under the restrictions `allowSimple`,
  `requireAlphanumeric` and `forcePIN`. It is not used for unlocking. The defaults in `defaultRestrictions.plist` are `allowSimple` false,
  `requireAlphanumeric` true and `forcePIN` true. How they combine with the Settings switch is not established.
- `-[MCPasscodeManager isPasscodeSet]` is `MKBGetDeviceLockState(NULL) != 3`. The device-owner check reads the same lock state, so the form is read
  only when a passcode is set.
- No device with a passcode record has been read, so the stored-form path is not verified on hardware.
- The backport reads the form with `-[MCPasscodeManager currentUnlockScreenType]` through `dlopen` of the framework and `objc_msgSend`. Whether an
  application may read `Library/ConfigurationProfiles` is not known; when the read fails the form is the full keyboard, which accepts every
  passcode.

## MobileKeyBag and the passcode

Read from the iOS 6.1.3 MobileKeyBag image (`/System/Library/PrivateFrameworks/MobileKeyBag.framework/MobileKeyBag`, taken with
`xmake firmware --library=... extract 6.1.3` and disassembled with `llvm-objdump --triple=thumbv7-apple-ios6.1`).

- `MKBUnlockDevice` takes one argument, in r0. The wrapper reads it as a `CFDataRef`: `CFDataGetBytePtr` and `CFDataGetLength` give the bytes and
  their length, and `_AppleKeyStoreUnlockDevice` sends them to the kernel as the input struct of selector 9 of the AppleKeyStore user client. The
  caller passes NULL as r1, and the backport passes NULL too.
- The caller is `-[MCPasscodeManager unlockDeviceWithPasscode:outError:]` in ManagedConfiguration. SpringBoard reaches the unlock through that
  method and imports no MKB symbol. The method:
  1. If `MKBGetDeviceLockState(NULL)` is 3 (no passcode), it returns YES without calling MKB.
  2. Otherwise it calls `MKBUnlockDevice([passcode dataUsingEncoding:NSUTF8StringEncoding], NULL)`. The bytes are the passcode as typed, in UTF-8.
  3. Zero gives YES. Any other value gives NO with `-[MCPasscodeManager _wrongPasscodeError]` as the error. A nil error object makes the method
     return YES; the backport does not reproduce that.
- The return value is the wrapper's status. The kernel's codes map as follows: 0 gives 0; 0xE00002E2 gives -2; 0xE00002F0 gives -8; 0xE00002CE
  gives -3; 0xE00002C9 gives -9. Any other non-zero code gives -1 and writes a log line.
- Before the call the wrapper connects to the AppleKeyStore user client (`_connect_to_service`). With no connection it returns 0xE00002BC. The
  privilege that decides whether the call is allowed is in the kernel, which this image does not contain. The only service name in MobileKeyBag
  is `com.apple.mobile.keybagd`, which is not the AppleKeyStore path.
- The lock state is `MKBGetDeviceLockState`, with `MKBDeviceUnlockedSinceBoot` beside it.

Not established:

- Whether the kernel accepts those bytes from an app's process, and what each refusal means for the passcode attempts. Whether a wrong argument
  counts against the attempts, or locks the device for a while, is not established.
- The status with an empty argument on a phone with no passcode, and the status from a process that runs as `mobile` rather than root.

No test calls `MKBUnlockDevice` on a device. The unlock path is verified from the 6.1.3 image only, and the user-presence gate fails closed until
a passcode can be verified.

## What is implemented, and how far it is checked

- **Implemented, checked against macOS:** the SecAccessControl type, its creation rules and equality; the shared credential calls' validation and
  completion; the shared password's shape; the Secure Enclave key's public API (create, copy public, export refusal, sign, verify, key agreement).
- **Implemented, checked only against the literal contract on the host:** the SecItem forwarders and the access-control gate; the Secure Enclave
  key lookup and delete that `SecItemCopyMatching` and `SecItemDelete` reach for an application tag.
- **Implemented, not verified on iOS 6 hardware:** the genuine `SecKeyRef` of the device branch (type identity and the system's SecKey calls on it);
  the permanent keys and their keychain lookups, which wait for a working keychain on iOS 6; `SecKeyCopyExternalRepresentation` on a private
  software key, which reads the stored data through the key's persistent reference (`kSecValueRef` with `kSecReturnPersistentRef`, then
  `kSecValuePersistentRef` with `kSecReturnData`) and returns it when it is a PKCS#1 private key.
- **Implemented, checked against macOS and on iOS 6.1.3 hardware:** `SecKeyCreateWithData` for RSA and EC keys, and the RSA PKCS#1 v1.5 Digest and
  Message algorithms of `SecKeyVerifySignature` and `SecKeyCreateSignature`. Not implemented: the export of a private RSA key made from data.
- **Implemented, checked on iOS 6.1.3 hardware:** the LocalAuthentication answers (no YES for device-owner without a passcode).
- **Implemented, checked with the unlock call replaced, not run on a device:** the passcode prompt and its verification path
  (`frameworks/Backports/src/LocalAuthentication/RevenantPasscode.m`), and the device-owner answers built on them. The one call to `MKBUnlockDevice`
  is in `frameworks/Backports/src/LocalAuthentication/RevenantPasscodeKeyBag.m`.
- **Implemented, checked for the unentitled answer, not run on a device:** `SecRequestSharedWebCredential` with a valid fqdn, by the iOS 8+ rules
  above. The positive path needs a device with app-bundle entitlements.
- **Open:** device-owner authentication with a passcode set, and whether an app can verify a passcode through `MKBUnlockDevice`. The
  user-presence gate fails closed until that is known.
