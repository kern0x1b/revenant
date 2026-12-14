# Combine

**Combine for the platforms Apple's framework never reached: one `import Combine`, down to iOS 6, armv7.**

Combine is [OpenCombine], a source-level reimplementation of Apple's [Combine] framework, patched to vend a single module named `Combine`. Code written against the system framework (`ObservableObject`, `@Published`, publishers, subjects, schedulers, `Timer.publish`) builds and runs unchanged on legacy iOS (tested on iOS 6.1.3, armv7). It is the reactive layer under [SwiftUI](../SwiftUI) in the legacy-iOS work of the [toolchain](https://github.com/revenant-ios/toolchain). Combine is not a fork: the code is OpenCombine's, built on one upstream commit, and what is ours is the series of commits on the `patched/2026.10.19` branch of `revenant-ios/OpenCombine`, which the `revenant@combine` recipe pins.

## Build and test

From the top of revenant:

```bash
xmake f -P . -p iphoneos -a armv7
xmake build -P . CombineTests
xmake test -P . CombineGenerated
```

The C helper's locks and the link of a program that names no Combine archive are checked on their own, in the component's configuration:

```bash
xmake f -P . -p iphoneos -a armv7 --component=Combine -y
xmake build -P . CombineHelpersTests
xmake test -P . 'CombineHelpers/*'
```

The build, the emulator and device runs, the gyb check and the helper checks are in [build and test](../../docs/guides/combine/build-and-test.md). The folder's layout is in the [contributor guide](../../docs/guides/combine/contributing.md), and every document is in [the index](../../docs/README.md).

## License

MIT. OpenCombine's notice covers the code this module is built from; the terms of our patches are the same. See the [third-party notice](../../docs/reference/combine/third-party.md).

Built with Claude (Anthropic). This project is developed with AI assistance, openly; see the commit history.

[OpenCombine]: https://github.com/OpenCombine/OpenCombine
[Combine]: https://developer.apple.com/documentation/combine
