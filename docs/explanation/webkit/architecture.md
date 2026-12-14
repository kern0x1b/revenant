# How the engine gets underneath Safari

Mobile Safari renders the modern web because the engine below it is replaced at
launch. Nothing of Safari's interface is reimplemented: every gesture, scroll,
text selection and keyboard behaviour is UIKit's.

With the port loaded, the browser's user agent is:

    Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X)
    AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148

## The three artifacts

The system engine is in the dyld shared cache and is not replaced on disk. A
loader is injected into the launching app, points `DYLD_FRAMEWORK_PATH` and
`DYLD_INSERT_LIBRARIES` at the port's build, and re-execs. The second launch loads
the new engine first.

| Artifact | On device | Built by | Role |
| --- | --- | --- | --- |
| Loader | `/Library/MobileSubstrate/DynamicLibraries/RevSafari.dylib` | `frameworks/WebKit/src/platform/safari/rev-safari-tweak.c`, the `RevSafari` target in `frameworks/WebKit/src/platform/safari/xmake.lua` | Re-execs an enabled app with the engine's `DYLD_*` set, skips SpringBoard |
| Engine | `/private/var/revenant/lib/rev-fw/{JavaScriptCore,WebCore,WebKit}.framework` | the `webkit-engine` package, which lays it out under the system's names | The WebKit build itself |
| Compat | `/private/var/revenant/lib/rev-safari/rev-safari-compat.dylib` | `frameworks/WebKit/src/platform/safari/safari-compat.mm`, the `rev-safari-compat` target in `frameworks/WebKit/xmake.lua` | The ABI iOS 6 predates, the bookmarks start page, WebAssembly, preference reads |

The WKWebView host loads a separate, prefixed build of the same engine, described in
[The WKWebView host](#the-wkwebview-host).

### Framework names are the system's

UIKit asks for the frameworks by their system install names, so the build is laid
out under those names:

| built as | installed as | install name |
|---|---|---|
| `WebKitLegacy.framework/WebKitLegacy` | `WebKit.framework/WebKit` | `/System/Library/PrivateFrameworks/WebKit.framework/WebKit` |
| `WebCore.framework/WebCore` | same | `/System/Library/PrivateFrameworks/WebCore.framework/WebCore` |
| `JavaScriptCore.framework/JavaScriptCore` | same | unchanged |

Cross-references between the three use those same system paths, not
`@executable_path`, so that the substitution catches them too.

### The process sets its own environment

The loader sets the variables itself and re-executes, because the platform's dyld
ignores `LC_DYLD_ENVIRONMENT` and SpringBoard passes no environment through. The
re-exec keeps the pid, so the launch handshake with SpringBoard still holds.

The loader's constructor sets, in order:

```c
setenv("REV_SAFARI_ACTIVE", "1", 1);          /* guards the second pass */
setenv("DYLD_FORCE_FLAT_NAMESPACE", "1", 1);
setenv("DYLD_INSERT_LIBRARIES", "/private/var/revenant/lib/rev-fw/JavaScriptCore.framework/JavaScriptCore:/private/var/revenant/lib/rev-fw/WebCore.framework/WebCore:/private/var/revenant/lib/rev-fw/WebKit.framework/WebKit:/private/var/revenant/lib/rev-safari/rev-safari-compat.dylib:/private/var/revenant/lib/rev-safari/rev-TLS.dylib", 1);
setenv("DYLD_FRAMEWORK_PATH", "/private/var/revenant/lib/rev-fw", 1);
execv(path, *_NSGetArgv());                    /* path: the current executable */
```

The loader also sets `JSC_forceRAMSize` and `JSC_numberOfGCMarkers`.

### The namespace is flat

UIKit's undefined symbols expect the Objective-C DOM classes (`DOMElement` and 16
siblings) to come from WebCore, while the engine defines them in WebKitLegacy.
Under the normal two-level namespace dyld does not find them. The loader sets
`DYLD_FORCE_FLAT_NAMESPACE=1`, which drops the library ordinal, so any loaded image
can satisfy the symbol.

## Class prefix for builds that share a process with the system engine

Under substitution the system engine is never loaded, so the shipped build uses the
real class names; UIKit links `_OBJC_CLASS_$_WebView`, not a prefixed spelling.

The prefix header `frameworks/WebKit/src/compat/stubs/ios6_class_prefix.h` renames
the colliding `Web*` and `DOM*` classes. It is force-included only by builds that
must share a process with the system engine. Four places look a class up by name, and
use `IOS6_CLASS_NAME(x)` instead of a plain identifier:

- `WebCore/bridge/objc/objc_runtime.mm` — `WebScriptObject`, `WebUndefined`
- `WebCore/accessibility/ios/WebAccessibilityObjectWrapperIOS.mm` — `WebView`
- `WebCore/testing/Internals.mm` — `WebCoreBundleFinder`

The prefix renames classes, not the selectors of categories. In a prefixed build,
`WebNSStringExtrasIOS6.mm` renames its drawing and measuring selectors (`_web_draw…`,
`_web_size…`) to `Rev…` when `IOS6_CLASS_PREFIX_H` is defined, so a category loaded
from the port does not replace UIKit's methods process-wide. Under substitution the
real names stay. A new category method on a system class in a prefixed build needs the
same treatment.

## The WKWebView host

Apps that use `WKWebView` do not go through the Safari substitution. The backport's
`WKWebView` runs its own host on the same engine: a prefixed (`Rev*`) WebKit1 build
that the `org.revenant.webkit-engine` package installs under
`/private/var/revenant/lib/webkit-engine/`. `RevenantWebEngine` opens each framework with
`dlopen`, resolves the C symbols with `dlsym` and looks classes up by name, so the
backport links no engine symbol. `REVENANT_WEBKIT_ENGINE` names another folder. When
the engine is missing, the host raises an error that names the folder it expected.

`RevenantEngineHost` owns the engine's view and window, and a scroll view that
scrolls the page. The host connects to the engine in four places:

- **Screen.** `RevenantUIKitDelegate` is the engine's UIKit delegate. The engine calls it on its web thread; the root layer and content size reach the host on the main thread. The other callbacks are declared and do nothing.
- **Scrolling.** The scroll view's offset becomes the window's exposed rect, set on the web thread. The document's height sets the scroll content size. Once the page has grown past the viewport, its tallest height is kept, so a page that shrinks during loading does not move back.
- **Touch.** `RevenantContentScrollView` passes each touch phase to the host after UIKit has seen it. The host sends a touch event to the engine's window on the web thread. A touch the page does not handle becomes a mouse click.
- **Keyboard.** The host is the engine's form delegate. A focused field raises the keyboard through `RevenantKeyInputView`, a view that is never shown and takes the keyboard's input. Typing sets the field's value and fires `input`, and return fires `change`, both on the web thread.

**Threads.** The engine runs the page on its web thread. The navigation policy and
frame-load delegate calls are made from WebCore on that thread, with no hop to the
main thread. The web thread holds the engine's recursive lock (`webLock`,
`WebCoreThread.mm`) while it runs them. The host takes the same lock on the main
thread through `RevenantWithWebLock`, around each synchronous engine call and around
the state a navigation changes. On the main thread the take is released at the end of
the run loop turn (`MainRunLoopAutoUnlock`), so `WebThreadUnlock` does nothing. A
navigation decision that the app makes synchronously runs under the lock, as WebKit's
own delegate calls do; a decision that waits on the web thread deadlocks.

These paths compile and link into `libWebKitBackports.dylib` for armv7. They have not
been run against a built engine on a device.

## What UIKit needs from an engine

The 18 system libraries that import from WebKit, WebCore and JavaScriptCore import
147 symbols in total, and UIKit alone uses 80. `xmake firmware classes RELEASE` of the toolchain lists the
classes the shared cache holds, and `xmake firmware --library=INSTALL extract RELEASE` takes one library out of it.

One thing is not a symbol: UIKit gets its `WKWindowRef` by sending
`-[WAKWindow _windowRef]`. The port provides that accessor.

## Related

- [compatibility.md](../../reference/webkit/compatibility.md) — the API this OS does not have, how each gap is answered, and the rule every shim answers to
- [memory-and-caches.md](memory-and-caches.md) — what 512 MB forces
- [core-update.md](core-update.md) — moving the port to a newer engine branch
- [network.md](network.md) — the TLS and HTTP layers this port brings with it
