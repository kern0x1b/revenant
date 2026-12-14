# Rust on iOS 6: target and shims

Rust static libraries of an app are built for the iPhone 4S (Apple A5, armv7, not armv7s) on iOS 6.1.3. The how-to is
[build a Rust crate](../../guides/toolchain/rust.md).

## The target

The stock targets do not fit: rustc has no `armv7-apple-ios`, and `armv7s-apple-ios` needs iOS 10. The
`armv7-apple-ios6` spec in `toolchain/src/rust/` starts from rustc's `armv7s-apple-ios` spec and changes:

- `llvm-target` is `thumbv7-apple-ios`. Apple's clang compiles armv7 as Thumb-2, and the Rust objects are Thumb as well.
- `cpu` is `generic` and the features are `+v7,+vfp3,+neon`, the set clang gives the same triple.
- The float ABI is soft with VFP instructions: `llvm-floatabi` `soft` and `abi` `eabi`, as clang's `-mfloat-abi=soft`.
- `has-thread-local` is `false`. iOS 6's dyld does not read thread-local descriptors, so std keeps thread-locals on
  pthread keys, and no `_tlv_bootstrap` import appears.
- `panic-strategy` is `abort`, and the build uses `-Zbuild-std=core,alloc,std,panic_abort`, so std is compiled for this
  target from the nightly's source.

`-Zbuild-std` needs a nightly, because the build-std and JSON target specs are unstable.

## What the armv7 target builds

The rule makes staticlibs. The pinned nightly cannot link a dylib or a binary for the spec: both stop in rustc's Apple
linker with `unsupported architecture in Apple target: thumbv7-apple-ios`. So a program that runs on the Mac is never
built for this target. A build script, a proc-macro, a process wrapper and a host cdylib are built for the host. A
library crate builds for armv7 as an rlib, with its build script run on the host. The package's test checks both
results: the staticlib builds, and the dylib and the binary stop at this panic. If a nightly links them, that test
fails.

## The toolchain

The package pins `nightly-2026-10-22` with its `rust-src`, installed by rustup, whose installer is pinned by checksum.
Crates that pin stable `rust-version = "1.96.1"` build with the pinned nightly. To use the nearest nightly of the 1.96
line (`nightly-2026-04-21`), change the package's `channel` and `add_versions` key; the spec test and the package's
on-test then run against the new compiler.

## What iOS 6 lacks

Checked against the iOS 6.0 armv7 dyld cache (of the `iphoneos-firmware` package of that release), a staticlib that uses `std::thread`, `HashMap`,
`SystemTime`, `Instant`, a `thread_local!`, `sin` and `cos` has 13 non-weak imports missing:

| Symbol | First release | Shim |
| --- | --- | --- |
| `clock_gettime` | iOS 10.0 | the apple-compat shim, also under its plain name |
| `openat`, `fstatat`, `unlinkat`, `fdopendir` | iOS 8.0 | the apple-compat shims, also under their plain names; a descriptor names the folder a call works in, pinned for that call |
| `linkat`, `mkdirat`, `renameat` | iOS 8.0 | a descriptor, `AT_FDCWD` and absolute paths; two folders in one call pin one and rebuild the other's path; `linkat` refuses a symbolic link unless `AT_SYMLINK_FOLLOW` |
| `CCRandomGenerateBytes` | iOS 8.0 | `arc4random_buf` |
| `renamex_np` | iOS 10.0 | `rename` for no flags; `RENAME_EXCL` and the other flags answer `ENOTSUP` |
| `fclonefileat` | iOS 10.0 | `ENOTSUP`, so std copies with `fcopyfile` |
| `sysdir_start_search_path_enumeration`, `sysdir_get_next_search_path_enumeration` | iOS 10.0 | the user domain's directories, from the SDK's `sysdir.h` |

The first release of a symbol is the first held release whose cache exports it. The SDK's availability macros
agree for `sysdir_*` and `fclonefileat`.

The shims use only what the release can do. iOS 6 has no descriptor-relative system call, and rebuilding a path from a
descriptor (`F_GETPATH`) is not race-safe. iOS 6 has a per-thread working directory: `__pthread_fchdir` (system call
349) pins a descriptor's folder for the calling thread alone, and `__pthread_fchdir(-1)` returns the thread to the
process's working directory. A call that takes a descriptor pins that folder for its one system call, runs with the
name relative to it, and unpins. Two different folders in one call (`renameat`, `linkat`) pin one of them, and the
other's path is rebuilt before the call, from `F_GETPATH` for a descriptor or from the working directory for
`AT_FDCWD`; that leaves a race on the second folder only. `linkat` with `AT_SYMLINK_FOLLOW` links the resolved path, which
is racy between resolving and linking, because `link()` takes no descriptor on this release. `linkat` without
`AT_SYMLINK_FOLLOW` refuses a symbolic link, because `link()` follows it. The emulator's system-call dispatch has no
entry for 348 or 349, so a descriptor call under the emulator fails.

`sysdir` answers only the user domain, and the documented paths; a port that asks another domain gets no path. The
plain-name definitions are hidden, so an image exports no libc name it lacks, and each is linked only into images
whose deployment target is below its release.

Tests: `toolchain/tests/addon/compat/named.c` compares the shims with the documented behaviour on the host;
`at-race.c` renames the folder a descriptor names between calls and checks each call still works in it, and that a
relative path on another thread stays in the process's working directory; `remove-tree.c` empties a nested tree through
descriptors. The `named_failures` check in `toolchain/tests/addon/compat_test.lua` compiles each shim for armv7 iOS 6
and checks that it is a hidden definition that calls nothing by its own name.

## The minimum stamped in the objects

rustc raises the iOS deployment target to a floor of 10.0 for armv7, and the floor cannot be lowered: the target spec
cannot carry a version, and the environment's `IPHONEOS_DEPLOYMENT_TARGET` below 10.0 only prints a warning. The
objects therefore record `LC_VERSION_MIN_IPHONEOS 10.0`, the linker warns about it, and the binary records the target
it is linked for. Rewriting the objects' load commands after the build is not done, because the objects were compiled
for the 10.0 triple.

This matters in two places. dyld checks the minimum of the image, not of its objects. LLVM chooses some library calls
by the triple's version, so a call it emits for iOS 10 is an import the import check sees and names when iOS 6 lacks
it; `__sincosf_stret` is one, and the apple-compat table shims it.

## Embedded bitcode and LTO

With LTO on, rustc keeps LLVM bitcode in the archive's objects, and the toolchain's linker rejects bitcode members. The
rule therefore passes `--config profile.release.lto=false` and `-Cembed-bitcode=no` for every crate, so the archives
hold only Mach-O members.

## Thread-locals and other OS-dependent parts

The 10.0 floor could make LLVM emit native thread-locals, which iOS 6's dyld cannot load. The spec already has
`has-thread-local` false, and std's `thread_local!` resolves to pthread keys, so no `__thread_vars`, `__thread_data`,
`__thread_bss` section or `__tlv_bootstrap` import is expected. The sections of the archives are the ordinary ones and
none depends on the OS. The undefined symbols that need an OS above 6.0 are the table's entries, each provided by
apple-compat.

## Packaging

The rule and package are `revenant::rust` and `revenant@rust`. The rule builds the crate with the package's cargo,
through `REVENANT_RUST_BIN` and `REVENANT_RUST_CARGO_HOME`, which the package exports, and takes C flags and the
deployment target from the apple-ios toolchain, so cargo's build scripts compile for the device with the same clang.
Each build has its own cargo home in its build folder, which links only the downloaded crate archives, the index and
cargo's locks from the package's home; the shared package folder keeps no unpacked crate. The crate's sources are tracked
through a stamp of their hashes, because xmake's own Rust language support looks for `rustc` on the path for `.rs`
files. The package's test runs `rustc --print cfg` on the spec under the pinned nightly, builds the probe as a
staticlib, and checks that the dylib and the binary stop at the link panic.

Not run: a Rust program built by this rule has not been run on iOS 6, on a device or in the emulator; the static
import check is the only verification.
