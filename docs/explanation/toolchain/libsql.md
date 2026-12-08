# libsql on iOS 6: design

libSQL is a fork of SQLite by Turso with replication, encryption and remote access, compatible with SQLite. The
`revenant@libsql` package builds it for iOS 6; how to use it is in [the libsql guide](../../guides/toolchain/libsql.md).

## Target selection

The armv7-apple-ios6 target is the one used for the other Rust crates of revenant. It uses:

- LLVM target: `thumbv7-apple-ios`
- CPU: `generic` with `+v7,+vfp3,+neon`
- Float ABI: soft with VFP instructions (`eabi`)
- Thread-local: false (iOS 6 dyld lacks TLS descriptors)
- Panic strategy: abort

The target is described in [Rust on iOS 6](rust.md#the-target).

## Build configuration

The package builds the `libsql` crate from the libsql-rs workspace at version 0.5.0 (tag `libsql-rs-v0.5.0`, commit
`97652c12fe8bb215fe51b5370b46f27c0bc9d6e1`), with:

- Rust nightly-2026-10-22 with rust-src, `-Zbuild-std=core,alloc,std,panic_abort`, and `--crate-type staticlib`;
- `--config profile.release.lto=false` and `-Cembed-bitcode=no`, as for every Rust crate of the toolchain;
- default feature `core` (local SQLite engine). `tokio`, `hyper`, `tower`, `rustls` and `getrandom` are optional
  dependencies that the `core` feature set leaves out.

The `libsql-ffi` crate builds SQLite from the amalgamation with the apple-ios toolchain's clang, for
`armv7-apple-ios6.0` with the same deployment target, so the C code uses the same shims as the Rust code.

## iOS 6 compatibility

The libc shims of `apple-compat` that cover the other Rust crates cover libsql as well: `clock_gettime`,
`openat`, `fstatat`, `unlinkat`, `fdopendir`, `linkat`, `mkdirat`, `renameat`, `CCRandomGenerateBytes`, `renamex_np`,
`fclonefileat` and the two `sysdir_*` enumeration calls. The table and the shim behaviour are in
[Rust on iOS 6](rust.md#what-ios-6-lacks). libsql needs no shim of its own.

## Thread-local storage and atomics

The target has `has-thread-local = false`, so std uses pthread keys for thread-local storage, which avoids
`__tlv_bootstrap` imports. The target has `max-atomic-width = 64`; 64-bit atomics on armv7 use the libcalls
(`__atomic_load_8` and the others), which compiler-rt provides.

## Verification

The package's on_test:

1. checks that `liblibsql.a` exists;
2. runs dyld.check against the iOS 6.0 armv7 dyld cache with apple-compat as the provider;
3. confirms that all non-weak imports are satisfied.

## Limits

- The `remote` and `hrana` features need TLS (rustls) and an async runtime (tokio), which increase the binary size and
  may need more shims.
- The encryption feature needs the `sqlcipher` bundle, which is not included.
- Only static verification is done; the library has not run on iOS 6 hardware.
