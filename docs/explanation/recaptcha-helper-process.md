# The reCAPTCHA SDK in a helper process: design

The translated SDK runs in a helper process that the app starts, not in the app's own process. The helper is
[`recompiler/tests/recaptchahelper/helper.m`](https://github.com/revenant-ios/recompiler/blob/main/tests/recaptchahelper/helper.m); the rules an app keeps towards it are [the contract](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/recaptcha-helper.md),
which is the page for the protocol as built. This page gives the reasons and the rules that follow from them. What is
not established is listed at the end.

## Why a separate process

Loading the library into the app needs a 14 MiB range at a fixed address (`0x2e000000`) inside the app's address space.
The app's heap grows its arenas during a session, and libmalloc does not return them when the view that caused the growth
closes, so the range can be taken by the time the library is loaded, or the library can take the space the app needs
later. A process of its own starts with an empty address space every time. The helper also keeps the SDK's preferences,
caches and cookies out of the app's container (see Identity).

The app spawns the helper with `posix_spawn`. Its sandbox allows `process-fork` and `process-exec` for the app, and a
program placed inside the `.app` runs as the app's user.

## The program

The helper takes the library path and the protocol version as arguments, and its requests on a pipe. It calls `xl_load`
first thing in `main`, with no `xl_reserve` before it and no retry: the address space holds the helper and its libraries
and nothing else, so the fixed range is free or the process cannot run. Then it calls `fetchClientWithSiteKey:completion:`
once per site key (kept, as Telegram's own code keeps it) and `executeWithAction:completion:` per request. The helper keeps
one client per site key.

## Protocol

The app and the helper talk over two pipes with one line per message; the line formats, the failure names and the
exit rules are in [the contract](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/recaptcha-helper.md). The choices that the contract does not
explain:

- Descriptor 2 of the helper is a log file, not `/dev/null`: the last lines of a helper that died are the only account of
  why it died.
- `POSIX_SPAWN_CLOEXEC_DEFAULT` closes every other descriptor, so none of the app's sockets and database files reaches
  the helper.
- The app sets `F_SETNOSIGPIPE` on its write end of the request pipe. Without it, a write to a helper that has exited ends
  the app with signal 13 and no crash report, and with the flag the write fails with `EPIPE`. The helper sets the same flag
  on its answer pipe. Ignoring `SIGPIPE` is not enough there, because the runtime's diagnostics install a handler for it.
- The UUID in `ready` is the library file's `LC_UUID`, not a sha256 of the file, which would read the whole library at
  every start.

## Timeouts

Telegram waits 15 s for a token and then reports `RECAPTCHA_TIMEOUT` (`TelegramCore/Sources/Network/Network.swift`, see
[the SDK page](recaptcha-sdk-on-ios6.md#telegrams-call-pattern)). The app owns the deadline: it answers its caller at 13 s
whatever the helper does, and it writes into each request the time left of 12 s at the moment of writing. The helper
answers `TIMEOUT` itself when the SDK has not called back, so a slow SDK is told apart from a dead helper. A helper that
has not answered by the app's deadline is killed.

A failure reaches Telegram's code as a string, not as `nil`: Telegram's wait drops a `nil`, so a `nil` costs the user the
rest of the 15 s.

## One login

The server's 403 is the only signal that a token is needed; the helper cannot do anything before it except load. So the
app starts the login helper when the login screen appears, so that it has usually said `ready` by the time the 403 comes. A
second request for the same site key costs one `execute`, because the helper keeps the client.

Two rules cover a helper that is not ready or has exited:

- The login helper is started with a long idle time (`--idle-ms 600000`), because a person can stay on the login screen
  longer than the default 120 s.
- When the 403 finds no helper, or one that has not said `ready`, the request waits for `ready`, and the app writes the
  request with what is left of 12 s. The app does not need to know which case it is in.

What ends the wait early: `failed` in place of `ready`, the end of the answer pipe, or a `token ... error` line. In each
case the app answers its caller at once with a string.

## Lifetime

- The app dies or is killed: the write end of the request pipe closes with it, the helper reads end-of-file on descriptor 0
  and exits. `alarm()` is a second bound.
- The helper hangs or crashes: the app sees end-of-file on the answer pipe or its own deadline, sends `SIGKILL`, reaps the
  helper, answers each pending id with `HELPER_DIED`, and starts one new helper for the next request. A second death in a
  row is reported and not retried within that login.
- The app goes to the background: the helper is not an application and keeps running. A pending answer waits in the pipe
  until the app resumes. Whether iOS stops or kills a child of a suspended app is not known.
- Only the app signals the helper. The helper never signals the app.

## Identity

The helper lies at the top of `Telegram.app`, next to `Info.plist`, so `NSBundle.mainBundle` is Telegram's bundle and the
SDK reads Telegram's bundle identifier, version and `infoDictionary`. A helper in a subfolder would have that folder as its
main bundle and no identifier, and the server answers `Invalid Package Name.`. The helper is signed with `ldid -S` and the
entitlements file of Telegram's executable, so that the SDK's keychain calls ask with the same identity as the app.

The SDK's global state would otherwise land in Telegram's container, because its paths derive from the bundle identifier.
The helper therefore moves all of it under a home folder of its own (`--state NAME`, default: the bundle identifier with
`.recaptcha` added):

- Preferences. Before the library is loaded, the helper replaces `+[NSUserDefaults standardUserDefaults]` in its own
  process with a suite of its own (`[[NSUserDefaults alloc] initWithSuiteName:]`, the Foundation backport in
  `frameworks/Backports/src/Foundation/NSUserDefaults+SuiteName.m`). The SDK keeps an event queue under `RCA_client_events`
  and a store of string pairs there, and the helper calls `synchronize` on its domain before it exits, so the file is written.
- URL cache. The helper installs its own `NSURLCache` on a path beside the preferences domain. Without it the SDK would open
  Telegram's `Cache.db` from a second process.
- Cookies. The backport's `NSURLSession` takes cookies from the configuration's store, and the default store is the shared
  one. The helper answers `sharedHTTPCookieStorage` with the store of an ephemeral configuration, which is in memory and
  empty at each start. The store must exist before the replacement is installed, because the backport's configuration
  constructor asks for the shared stores.
- Caches folder. The library writes its own files (`Library/Caches/rcec/`), and its Swift `URL.cachesDirectory` takes the path
  from `NSSearchPathForDirectoriesInDomains`, which no Objective-C replacement reaches. The helper sets `CFFIXED_USER_HOME`
  to its state folder before it loads anything, and stops with `NO_HOME` if the caches folder is not inside it.
- Global preferences. The SDK reads the preferred languages and the locale, and a moved home has no
  `.GlobalPreferences.plist`. The helper compares `AppleLanguages` and `AppleLocale` before and after the move and stops with
  `NO_HOME` if they differ. On the build host they do not differ; on iOS 6 this is not established.

The keychain and the temporary folder are not under the home. Keychain behaviour for a program signed with `ldid` is not
established (see Open).

## Memory

The library file is mapped, not read, so the resident size is what counts. The helper's resident size is small next to
the app's; the size on the path that returns a token is not known, and nor is the size with the media panel open in Telegram.

## What the in-process path keeps

Nothing. The app does not load the library, reserve its range or contain the loader. The retry loop for a busy range
(`RANGE_BUSY`, `DLOPEN_FAILED`) is not needed, because a helper cannot find its own range busy. A failed spawn is answered
as `HELPER_UNAVAILABLE`.

## Signing and install

The helper and the library files are added to the `.app` by the app's install step, and the app's executable does not link
the loader. The helper runs as the app's user from inside the `.app`, signed as described under Identity. A helper at the top
of the `.app` must be linked with `-Wl,-rpath,@executable_path/Frameworks`: dyld resolves `@rpath` in a helper only through
the helper's own `LC_RPATH`.

## Open

Not established on the device or on the path that returns a token:

1. A token from the helper, with a site key the server accepts. Without that key the path to a token (the web view, the
   vendor identifier, the keychain) is not exercised. The key is the owner's choice (see [the SDK page](recaptcha-sdk-on-ios6.md#app-attest-and-the-token)).
2. The helper with the media panel open in Telegram, and the app's own memory in that state.
3. The app killed during a request, sent to the background during a request, and a helper stopped with `SIGSTOP`: the helper
   must go within a second in the first case, and the app's deadline must fire at 13 s in the last.
4. Preferences, cache and cookie files of the helper against Telegram's own before and after a request; the keychain calls
   for an `ldid`-signed program.
5. Times for five requests from a helper started by the request and five from a helper that was ready before it. The
   design holds if both stay under 13 s with room.
6. The language check on the device (see Identity).
