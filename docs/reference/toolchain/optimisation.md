# Optimisation reference

The methods and the artifacts behind [the optimisation explanation](../../explanation/toolchain/optimisation.md). Every
figure is a guest count from the emulator, not a time on an A5.

## Methods

- **Emulator run**: `emulator boot` with `--device iPhone4,1`, `--binary` set to the program, `--ticks` for a deterministic
  clock and `--perf-summary` for the counts, on a clone of the device's root file system for `6.1.3`. The guest runs the
  program as pid 1, so no launchd or SpringBoard work is in the count.
- **cpu-ticks**: the guest instruction count of the whole run. The same binary gives the same count on every run.
- **page-misses**: the emulator's guest page-miss counter. It does not reflect the layout of an image's own text, so layout
  is compared with the block profile instead.
- **Distinct text pages**: counted from `perf/block-profile.tsv` (written by `--perf-block-profile`): the 4 KB pages of the
  image that hold an executed block, with the image's `__TEXT` at `0x4000`. The block profile itself slows a run and changes
  the page-miss count, so it is used only for the set of pages an execution touches.
- **Text size**: the `__text` section of the binary, from `size -m`.
- **Toolchain**: the `llvm` package (clang 23.1.3) and the iPhoneOS SDK from the store. The iOS profile runtime is not part
  of the `llvm` package; the profile runtime is built from compiler-rt sources of the same release.

## Profile-guided optimisation on zlib

Not adopted. On the zlib benchmark (`packages/z/zlib`, built for armv7 iOS 6.0 with `-O2 -mcpu=cortex-a9 -mfpu=neon`,
`compress2` at level 6 and `uncompress` over compressible data) the instrumented build executes more guest instructions
than the plain `-O2` build (about 6% more) and is smaller in `__text` (about 16% less). A training profile is not
evaluated on separate data, and no block profile of either build was obtained within the emulator's time budget. The
instruction count is not a time, so the decision needs a device measurement.

## Order file on libopus

`toolchain/tools/order_file/order_file.lua` builds the order file from the block profile of an emulated run of `bench`
(libopus 1.5.1, encode and decode of VoIP frames). Measured with that order:

- on the full `bench` run the instruction count and the checksum are unchanged, and the text is about 570 bytes larger;
- on `startup` (one frame of the same path, with an order made from the full run), the instruction count and the checksum
  are unchanged, and the run touches 8 fewer distinct text pages (59 to 51).

No port ships an order file yet.

## Codegen reproducers

`toolchain/tests/data/optimisation/codegen.c` holds four functions that the packaged clang compiles for
`armv7-apple-ios6.0` at `-O2 -mcpu=cortex-a9 -mfpu=neon`, in Thumb-2 mode (the ARM mode gives the same result).
`toolchain/tests/addon/optimisation_test.lua` checks each function's assembly.

| function | role | what the code does |
| --- | --- | --- |
| `xor16_alias` | missed | a scalar loop of loads, `eor` and stores, with no `veor` |
| `xor16_restrict` | control | `vld1.8`, `veor`, `vst1.8` |
| `mul_add_words_carry64` | missed | `umlal` and `adc` per word, with no `umaal` |
| `mul_add_words_carry32` | control | `umaal` per word |

`xor16_alias` stays scalar because the function is straight-line code after unrolling: the loop vectoriser never sees a
loop, and the SLP vectoriser emits nothing for it. With `-mllvm -unroll-full-max-count=0` the loop vectoriser versions the
loop with an overlap check and emits NEON, so the miss is in the backend's unrolling choice.

Two ARM backend patches (a known-zero check in `PerformUMLALCombine`, and a cap on full unrolling of single-block NEON
loops) were built and measured. Neither was adopted: the first does not change `mul_add_words_carry64`, and the second
changes `xor16_alias` but not the codec's speed. A refined cap is the candidate to measure next.

## BoringSSL bignum baseline

`bn_mul_add_words` and `bn_mul_words` from BoringSSL's generic C (built with `-DOPENSSL_NO_ASM`), run by a driver over
64 words for 4000 rounds, give a fixed guest instruction count for the packaged compiler in ARM mode. The count is the
baseline for comparing compiler changes.

## Emulator notes

- A Thumb `main` given with `--binary` faults at the third Thumb instruction, with the CPSR's Thumb bit clear: the entry is
  taken in ARM state, since `LC_MAIN` carries no Thumb bit. The same program built with `-marm` runs. The `emulate` path,
  which starts `main` through dyld, does not show this.

## Not measured

- A time on an A5, for any row. That is a device run on the same build.
- The effect of PGO on the TLS and crypto code of boringssl, the decoders of libwebp and dav1d, or a consumer's own code.
- `objc_direct` and the launch cost of the Backports.
</content>
