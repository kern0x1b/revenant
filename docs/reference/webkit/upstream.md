# Fixes that belong upstream

A fix that is not about iOS 6 is carried by this port until it is merged into WebKit. The test is:
would this be a bug for someone with no interest in iOS 6? If yes, the fix goes upstream.

A fix that is carried in the patch series and is not an iOS 6 change has no upstream target at
the current base:

| Carried in | Change | Upstream |
| --- | --- | --- |
| `packages/w/webkit/patches/0007-JavaScriptCore-restore-the-32-bit-DFG.patch` | `DFGSpeculativeJIT32_64.cpp` includes `JSSet.h` | none: upstream deleted the 32-bit JIT, which contains this file |
