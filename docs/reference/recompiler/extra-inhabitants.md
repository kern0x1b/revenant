# Extra inhabitants of a pointer

arm64 Darwin reserves the low 4 GB of the address space, so the Swift compiler for it treats every value below `0xFFFFFFFF`
in the place of a pointer as an *extra inhabitant* (XI): the empty cases of an enumeration with a class payload, the `nil` of
an optional struct with a class field. The code it emits tells the two apart by one compare with 4 GB. A translated program
runs as 32-bit ARM code, whose pointers all lie below 4 GB, so every valid pointer looks like an extra inhabitant to that code.
This page is the contract of an extra inhabitant on this port, and the rewrite the lift applies to make the compiled code agree.

## The contract

Three things must agree for a pointer type:

| Part | What it is | Where | On this port |
| --- | --- | --- | --- |
| **get** | the index of the extra inhabitant a word holds, or "not one" | the runtime's `swift_getHeapObjectExtraInhabitantIndex`, and the compiled `Vwet`, `Owxx` and `WOe` witnesses and outlined copies | a word below `0x1000` (the first page) is an extra inhabitant; anything else is a pointer |
| **store** | writes the index of an extra inhabitant | the runtime's `swift_storeHeapObjectExtraInhabitant`, the compiled `Vwst` | the index itself, as the word; no threshold |
| **count** | how many extra inhabitants the type has | `numExtraInhabitants` of the value witness table, `swift_getHeapObjectExtraInhabitantCount` | `0x7FFFFFFF` for a pointer, as the compiler writes it |

- The runtime is built with `LeastValidPointerValue = 0x1000`
  (`packages/s/swift-runtime/patches/the-least-valid-pointer-of-the-arm64-guest-is-the-first-page.patch`). That changes the XI
  test of the runtime's own witnesses and `_isValidAddress` of the standard library.
- The count is not that value. The runtime reports `0x7FFFFFFF` for a heap object pointer and a function pointer, as the compiler
  does (`packages/s/swift-runtime/patches/the-extra-inhabitant-count-of-a-pointer-is-the-compilers-not-the-first-pages.patch`). The
  count decides which element of a tuple, which payload of an optional, which field of a structure provides the extra inhabitants,
  and the compiled code and the runtime must make the same choice.
- The lift (`xlate`) rewrites the compare of the *compiled* code from `0xFFFFFFFF` to `0x1000`, below.
- Only the first 4096 indices are told from a pointer. **An enumeration with a class payload and more than 4095 empty cases (4096
  with the `nil` of its optional) is outside the contract**: the index 4096 would be read as a pointer. No type of the standard
  library, the overlays, CryptoKit, Network or the SDK is near that. The test `stepExtraInhabitantsBig` keeps the boundary: 4095 empty
  cases and the `nil` of the optional as the 4096th.

## The idiom

A compare of a value with 4 GB, in the code the compiler generates for the witnesses:

```
ldr   x8, [x0]              ; the word
mov   w9, #-1               ; 0xFFFFFFFF
cmp   x8, x9
csel  x8, x8, x9, lo        ; the index, clamped: min(word, 0xFFFFFFFF)
add   w0, w8, #1            ; the tag: index + 1, 0 for a pointer (the payload)
```

and a second shape in the copy, destroy and take witnesses of an enumeration (`Owxx`, `Owcp`, `Owca`, `OwCP`, `Owta`) and the
outlined copies (`WOe`, `WOy`, `WOh`):

```
ldr   x8, [x0]
mov   w9, #-1
cmp   x8, x9
b.lo  not_a_pointer
```

A valid pointer of the host is below 4 GB, so both treat it as an extra inhabitant.

## What the lift does

`xlate` reads the code of the guest through `ReadCode`, the hook that feeds rellume. A `cmp xN, xM` whose `xM` was just set by
`mov wM, #-1`, and that the idiom's `csel`, `add`/`sub` of one, or `b.lo`/`b.hs` follows, is replaced by `cmp xN, #1, lsl #12`,
a word of the same size. The else value of the `csel` stays `0xFFFFFFFF`, so a pointer still gives the tag of the payload. The
rewrite is at the word, so it applies to every lift path (function lifts, entries of jump tables, retries of a lift) in the same way.

The same two instructions clamp an integer in other code (`SmallVectorBase::grow_pod`, the size of a signature in BoringSSL's
`EVP_SignFinal`), and those keep their meaning. A compare is rewritten only when

- its function has a name and the name is a witness: `$s…Vwet`, `…Vwst`, `…Owxx`, `…Owcp`, `…Owca`, `…OwCP`, `…Owta`, `…Owug`,
  `…WOe`, with the suffix `Tm` of a merged function; or
- its function has no name (a stripped image) and the compare is the whole idiom: the `csel` is followed by the `add` or `sub` of
  one that turns the clamped value into the tag, or the branch is preceded by a 64-bit load of the compared register in the function.

`--xi-threshold` (`XL_XI_THRESHOLD`) sets the value, `0` leaves the compares; `--xi-except` (`XL_XI_EXCEPT`) leaves the functions
whose name has a given text, for a negative control. Every rewritten compare is listed in `report.txt` of the translation, one
`xi-compare:` line each: image, address, function, shape and how it was recognised.

## Where the constants occur

The constants of the 4 GB rule occur in the value witnesses and outlined copies of the guest images, and in a few integer clamps
and masks that are not extra inhabitants. The compares in the witnesses are the ones the rewrite changes. Inline code of a type the
compiler knows compares with the number of its empty cases (`cmp x8, #10`), a value below 4096 for every enumeration inside the
contract. The checks `stepExtraInhabitants`, `stepExtraInhabitantsStdlib` and `stepExtraInhabitantsBig` of the
[libgenerics check](corpus.md#libgenerics-device-part-by-hand) prove the contract on the device.

A third shape appears only in code built without optimisation:

```
mov   x10, #0x100000000     ; 4 GB
subs  x9, x9, x10           ; the word minus 4 GB
b.hs  a_pointer
```

It is rewritten to `mov x10, #0x1000` under the same gate (a witness name, or a 64-bit load of the compared register).
