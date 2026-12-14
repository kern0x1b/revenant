# AppleCompat

What a current library calls and an iOS 6 system does not have: the `apple-compat` shims, hidden definitions linked into
each image that calls them. Where a header can rename the call, the shim has a renamed name, so the call reaches the shim
and not the system's symbol.

- `src/apple-compat/`: the shims, their headers in `include/revenant/`, and their own tests in `tests/`. The package
  `apple-compat` builds the shim library from here.
- `tests/`: the suites that check the shims on the host (`compat_test`) and against the packaged SDK (`sincospi_test`).

The reference is in [docs/reference/apple-compat](../../docs/reference/apple-compat/README.md).
