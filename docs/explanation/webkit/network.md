# HTTPS on a system whose TLS stopped working

The system TLS stack of iOS 6.1.3 (SecureTransport and OpenSSL 0.9.8) cannot complete a
handshake with a current server. The device trusts the certificate roots that current
servers use, so the failure is in the handshake, not in trust. Trust is judged on the device
with `SecTrustEvaluate`, not from the anchors of an extracted root filesystem.

The port brings its own protocol, over OpenSSL built for armv7, in two places:

| | `frameworks/WebKit/src/platform/safari/tls-openssl.c` | `frameworks/WebKit/examples/webview-host/ModernTLSURLProtocol.m` |
| --- | --- | --- |
| Built as | `rev-TLS.dylib`, installed by the Safari package and inserted by the loader | part of the standalone application |
| Takes over | the SecureTransport entry points that CFNetwork imports | every request that goes through `NSURLConnection` |
| Leaves alone | the socket, its timeouts and proxy handling; the `SecTrust` evaluation, which is CFNetwork's after a break on server auth and the shim's otherwise | nothing above the socket: the exchange is made here and returned as an ordinary `NSURLResponse` |
| Serves | anything that reaches the network below `NSURLConnection`, such as a WebSocket or CFNetwork's own fetches | every page request, through the pool, the cache and the app-shell policy |

## Interposing SecureTransport

CFNetwork records which library each symbol came from, so the replacements are registered
as pairs of (replacement, original) in `__DATA,__interpose`. Some of the original entry
points are missing from the modern SDK headers, and they are declared locally.

Verification stays on:

- The peer chain is handed back as a real `SecTrustRef` built from the certificates the
  server sent. The system evaluates it against its own trust store.
- The evaluation is bound to the host that was asked for. A basic X.509 policy only asks
  whether a chain is valid, so without the host binding a certificate issued to any domain
  would be accepted for any other domain. A missing host name makes the shim refuse to
  evaluate.
- OpenSSL's own verification is off (`SSL_VERIFY_NONE`). `SecTrust` is the verifier in
  both places it runs.
- When the caller asks to break on server auth (`kSSLSessionOptionBreakOnServerAuth`), the
  handshake returns `errSSLPeerAuthCompleted` once. The caller then evaluates the trust
  from `SSLCopyPeerTrust` and handshakes again. Otherwise the shim evaluates the chain before
  the handshake succeeds, and a chain the system does not accept fails with
  `errSSLXCertChainInvalid`.

Rules of this layer:

- One `SSL_CTX` is built for the process, under a lock. The session cache lives in the
  context, so a context per connection makes resumption impossible.
- `SSLGetBufferedReadSize` is answered from `SSL_pending`. OpenSSL has already read those
  bytes off the socket and holds them decrypted, so a socket that will not become readable
  again is the state a large response ends in.
- Sessions are kept per host, because OpenSSL's client cache stores what a server hands out
  but never looks anything up. On TLS 1.3 the ticket arrives after the handshake, so the
  session is taken again on the first read of the connection.

## The protocol that owns the exchange

`NSURLProtocol` takes the requests of `NSURLConnection`, and `ModernTLSURLProtocol` takes
every `https` one.

- Connections are pooled per `host:port`, newest first. A request that fails before any
  byte has been read or handed on is sent again on a new connection. Leftover bytes after a
  response mean the framing is lost, and that connection is dropped.
- A read on a quiet pooled connection lets OpenSSL take the TLS 1.3 session ticket while
  the connection is still owned by the pool, so the first parallel connections to a host
  resume.
- The certificate store is parsed once per process.
- DNS answers are cached for 120 seconds: 16 hosts, 6 addresses each.
- Bodies stream. Content-Encoding is undone as bytes arrive, each chunk is released inside
  its own autorelease pool, and no body is held whole.

`-[NSURL path]` is percent-decoded, so the request line is built from the escaped form in
the absolute string. Header field values are read as UTF-8 and fall back to ISO-8859-1
(RFC 7230). Header lookups are case-insensitive.

## The disk cache

The HTTP cache is the only store of this process that persists across runs.

`NSURLCache` is not read for responses of an `NSURLProtocol` subclass. The cache is kept by
`ModernTLSURLProtocol`.

The rules are RFC 9111's, for a private cache:

- **Stale responses are never served** outside the app-shell policy below. The directives
  `must-revalidate`, `stale-while-revalidate` and `stale-if-error` are not read.
- GET only. A HEAD response is not stored.
- Ranges: a request with a `Range` header is not answered from the cache, and a 206 is never
  stored.
- `s-maxage`, `public`, and `proxy-revalidate` are not read. `private` is honoured by storing
  the response.
- Of the request directives, `no-store`, `no-cache` and `max-age` are honoured. `min-fresh`,
  `max-stale` and `only-if-cached` are not read. `only-if-cached` reaches the code as
  `NSURLRequestReturnCacheDataDontLoad`, which is honoured.
- The qualified forms `no-cache="field"` and `private="field"` are read as the unqualified
  ones.
- One variant is kept per key. A mismatch of the `Vary` selection is a miss.
- Bodies are stored decoded, as WebKit receives them.
- `Set-Cookie` is not stored. Cookies are kept by `NSHTTPCookieStorage`.
- No digest of a stored body is kept. A truncated file is caught by the recorded lengths.
  The body is written under a temporary name, and one `fsync` orders it before the rename
  that publishes it. A lost entry is a miss.
- Dates are parsed without `strptime`, which reads month names through the process locale.
  All three formats of RFC 9110 §5.6.7 are accepted, including the RFC 850 two-digit year.

### The entry file

```
magic | metadata length | body length | metadata | body
```

The two lengths are in the fixed part, so the body length can be written when the body ends
without changing the encoding size. Files are created with mode `0600`.

The store is in the caches directory of the application (`NSCachesDirectory`), so the system
may empty it when space runs short.

| Bound | Value |
| --- | --- |
| Cache size | 20 MB, swept down to a low-water mark |
| One entry | at most one eighth of the cache |
| Heuristic freshness | a tenth of the age since `Last-Modified`, at most one day; no `Last-Modified` means no heuristic freshness |

Eviction is least recently used, by file modification time. A hit updates the time with one
`utimes()` call on a file that is not rewritten. A sweep runs on the thread that committed
the write. Until the first directory walk has finished, the byte total is not known.

## The app-shell policy, which is not RFC 9111

The policy serves a stored shell response that HTTP considers stale. It is **off by default**,
and an embedder turns it on for its own hosts.

A wrapped application has a shell (the document, scripts, styles and fonts) and data. The
shell is served immediately from the store, and a revalidation is queued behind the page.

Constraints:

- **It is off** until the embedder names the hosts.
- **It is narrow.** Only requests classified as shell are served this way. The classifier
  refuses any request it cannot positively identify. Data is never served stale.
- **It is bounded** to seven days (`kShellMaxStale`).
- **It logs.** Every response it serves is logged under `[shell]`, not `[cache]`.

What is stored is not changed by the policy. Turning the policy off restores RFC 9111
behaviour, because the store is the same.

### Telling a shell from data

`Sec-Fetch-Dest`, set by `CachedResourceLoader::updateHTTPRequestHeaders` from the Fetch
destination, gives the kind of request: `document`, `iframe`, `style`, `script`, `font`,
`image`, `json`, or `empty` for `XMLHttpRequest` and `fetch()`. When it is missing, `Accept`
is used for a document and a stylesheet. Scripts and XHR share a catch-all `Accept`, so they
are not guessed at.

Both the destination and the stored content type must agree before anything stale is served.
Images are excluded.

### When the revalidations run

A hit queues its revalidation. The queue drains on one serial background queue, one request
at a time, after the foreground has been quiet for 2 seconds (no request started, finished or
failed). A page that never goes quiet has its queue drained after a longer deadline, still
one at a time, at background priority.

A background revalidation runs the whole ordinary path (the pool, the handshake, the
conditional request, the 304 merge, the store) and discards only the delivery.
`+precache:` warms the store on the same serial queue.

## Trust is never a stub

`SecTrustGetTrustResult` (iOS 7) and `SecTrustEvaluateWithError` (iOS 12) are not in iOS 6.1.3.
They are implemented in `frameworks/WebKit/src/compat/ios6_compat.c` in terms of
`SecTrustEvaluate`. They decide every WebSocket connection and the certificate metadata in
`ResourceResponseCocoa.mm`. See [compatibility.md](../../reference/webkit/compatibility.md)
for the rule that every shim answers to.

## Reading what happened

The protocol logs when logging is on. Each line is tagged with what decided the answer:

| Tag | Meaning |
| --- | --- |
| `[cache]` | the RFC 9111 store |
| `[shell]` | the app-shell policy, and its background revalidations |
| `[net]` | a round trip, with its time from the start of the request |
| `[tls]` | a TLS connection |

## Related

- [architecture.md](architecture.md): how the engine gets underneath Safari
- [compatibility.md](../../reference/webkit/compatibility.md): what this OS does not have, and the rule every shim answers to
- [build-and-test.md](../../guides/webkit/build-and-test.md): building and deploying the compat package
