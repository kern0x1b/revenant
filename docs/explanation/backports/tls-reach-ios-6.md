# TLS on iOS 6.1.3

## The system stack

The SecureTransport of iOS 6.1.3 negotiates at most TLS 1.2. Its client contexts accept SSL 3.0 through TLS 1.2
(`printVersions` in `frameworks/Backports/tests/emulate/tlsprobe/main.c`). It offers no AES-GCM suite: the driver
`frameworks/Backports/tests/emulate/tlsprobe/tlsprobe.lua` asserts that the probe's list has none of the GCM suites.

The system stack therefore cannot reach an endpoint that needs TLS 1.3, an AEAD suite, or a root that the device
does not hold. This applies to every app that uses the system TLS.
Certificate evaluation is done by `SecTrust`.

The probe runs against the iPhone4,1 image of iOS 6.1.3, with host networking. Run it with:

    ./xmakew l -P . frameworks/Backports/tests/emulate/tlsprobe/tlsprobe.lua

Its handshake lines depend on the network and are not asserted; only the offline facts above are.

## The backport

- `frameworks/Backports/src/TLS` (library `TLSBackports`, `RevenantTLSEngine.m`) is a TLS engine over the `boringssl`
  package. Its suite list holds the TLS 1.3 suites and the AES-GCM and ChaCha20 suites
  (`kRevenantTLS13Suites` and `kRevenantPFSSuites` in that file).
- `frameworks/Backports/src/Security/SecureTransport/RevenantSecureTransport.m` exports the SSL functions.
  `SSLCreateContext` gives a client stream context to the engine only when `RevenantSystemTransportIsAdequate()` is
  false. That function is true when the system exports the symbol named by `REVENANT_SYSTEM_PROBE`, which defaults to
  `SecTrustGetTrustResult`. Otherwise the call goes to the system function.
- For a context that the system does not own, a function the system does not export returns its unavailable value.
  `SSLSetALPNProtocols` returns `errSecUnimplemented` in that case.
- `frameworks/Backports/tests/security_ssl_test.lua` runs the SecureTransport backport against the engine.
