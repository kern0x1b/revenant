# AppleCompat

The component is [frameworks/AppleCompat](../../../frameworks/AppleCompat/README.md).

| Path | What it is |
| --- | --- |
| `src/apple-compat/src/` | the shims, one file each: the libc calls the release lacks (`clock_gettime`, `aligned_alloc`, `openat`, `arc4random_buf`), the sincospi family (`__sincospi`), the dispatch block functions (`dispatch_block_create`) and the atomics (`OSAtomicIncrement32`) |
| `src/apple-compat/include/revenant/` | the headers that name the renamed shims |
| `src/apple-compat/tests/` | the shim suites, `dirstat_np` and `os_unfair_lock` |
| `tests/` | `compat_test` (host, from the sources of this checkout) and `sincospi_test` (against the packaged SDK) |

Package: `apple-compat` (`revenant@apple-compat`). Its recipe configures `src/apple-compat` as its own project for the
device's SDK and installs the library and the headers. The shims are the ones the packages `swift-runtime` and `libcxx`
and the Backports libraries link, and the ones a Rust crate reaches through the same names. The objects of the shim
library are built `-Os -fno-builtin`.

The toolchain's `apple.compat` module reads which symbols the release needs. The module knows the symbols, and this
component owns their sources.
