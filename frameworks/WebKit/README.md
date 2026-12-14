# Revenant WebKit

**A current WebKit for hardware the web left for dead.**

A modern WebKit engine, built from source for **armv7**, running today's websites on an **iPhone 4S from 2011**: a dual-core 800 MHz phone with 512 MB of RAM, on **iOS 6.1.3**. The engine is dropped underneath the phone's own **Mobile Safari**, so the stock browser renders the modern web with none of its own UI replaced.

![The new-tab start page, WebKit's own Speedometer benchmark, and the Internet Archive, on a jailbroken iOS 6 device in Mobile Safari](../../docs/reference/webkit/screenshots/browser-modern-web.png)

The engine the phone ships with is WebKit 536 from 2012. It cannot render a page written this decade, and it cannot negotiate TLS with a current server. Each of those is fixed here; the [features](../../docs/reference/webkit/features.md) are listed with the Settings pane.

## Build and deploy

The port is a member of revenant, built from the top of the checkout:

```sh
xmake f -P . -p iphoneos -a armv7
xmake -P .
xmake deb -P .
xmake deb -P frameworks/WebKit/src/platform/safari
```

The root writes the compat dylib, TLS and the Settings pane; the loader project writes the loader and the engine, in a package that depends on the first.

The requirements, the whole sequence and the install on the phone are in [build and test](../../docs/guides/webkit/build-and-test.md). The engine is upstream WebKit at a commit of `main` plus the port's series of commits on branch `patched/2026.09.14` of `revenant-ios/WebKit`. Every document is in [the index](../../docs/README.md).

## License

MIT, see [`LICENSE`](LICENSE), for the code in this repository. The engine keeps WebKit's terms (LGPL-2.1-or-later and BSD-2-Clause), and [third-party](../../docs/reference/webkit/third-party.md) lists every dependency and its licence.

Built with Claude (Anthropic). This project is developed with AI assistance, openly; see the commit history.
