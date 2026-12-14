# The ARMv7 JIT

The port runs JavaScriptCore with the 32-bit JSValue representation and the ARMv7
interpreter, baseline JIT, 32-bit DFG and Yarr JIT. Upstream WebKit removed all of
them, so the port carries them as commits on top of its upstream base.

## What is carried

The base is upstream WebKit at commit `c70a794`, with the commits of branch
`patched/2026.09.14` of `revenant-ios/WebKit`, which `packages/w/webkit/xmake.lua` pins. These commits restore the 32-bit code:

| Commit | Carries |
| --- | --- |
| `JavaScriptCore: restore the ARMv7 LLInt and offlineasm backend` | the ARMv7 LLInt (`LowLevelInterpreter32_64.asm`), the 32-bit offlineasm dialect and the ARM arms of the shared interpreter files |
| `JavaScriptCore: carry the 32-bit JSValue and this device's runtime tuning` | the 32-bit JSValue across the runtime, heap, bytecode, interpreter, parser and API, and the device's runtime tuning |
| `JavaScriptCore: restore the ARMv7 assembler and baseline JIT` | the ARMv7 and Thumb-2 macro assemblers, registers and disassembler, the 32-bit baseline JIT (`*32_64.cpp` and the call frame shuffler), and `JSValueRegs` |
| `JavaScriptCore: restore the 32-bit DFG` | `SpeculativeJIT32_64` and the 32-bit arms of the shared DFG files |
| `JavaScriptCore: keep B3, Air, FTL and WebAssembly building on 32-bit` | the B3, Air, FTL and WebAssembly code, kept building on the 32-bit engine |
| `JavaScriptCore: put ARMv7 back into the Yarr JIT` | the ARMv7 register set and code paths of the Yarr JIT |

`frameworks/WebKit/src/modules/engine.lua` sets the JIT configuration:

| Option | Value |
| --- | --- |
| `ENABLE_JIT` | `ON` |
| `ENABLE_DFG_JIT` | `ON` |
| `ENABLE_C_LOOP` | `OFF` |

Varargs calls are not inlined by the 32-bit DFG.

## Upstream removal

Upstream disabled the 32-bit JIT in commit `653075383222` and deleted it in
`857bd4334690`. A base that includes the deletion has none of the code above, so the
carried code must be applied to a base that predates it. The deletion is
readable as a diff of a WebKit clone:

```sh
git -C <a full WebKit clone> show 857bd4334690 > remove-armv7-jit.patch
```

Do not reverse-apply `857bd4334690` onto a newer base. Reversing it reintroduces
`#if USE(JSVALUE64)` guards around code that must always be live, and trunk no longer
defines that macro, so the guards evaluate to false and remove the code they wrap.
The carried code comes from the series of commits. The update procedure is in
[core-update.md](core-update.md).
