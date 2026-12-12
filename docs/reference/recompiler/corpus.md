# The corpus and the benchmark

`recompiler/tests/` holds the translator's own regression programs and `recompiler/tests/perf/` its benchmark. Their sources are C,
Objective-C, assembly and Swift. The steps that build, translate and check them are Lua run by xmakew: a `check.lua` or `build.lua`
beside the sources, and the shared parts in `recompiler/tools/` (`env.lua`, `corpus.lua`, `translate.lua`, `macho.lua`).

## Running

From the revenant root, after `./xmakew f -P . -y` and `./xmakew build -P . xlate xlgen`:

```sh
./xmakew test -P . 'recompiler_corpus/*'
./xmakew build -P . recompiler_cxxinit recompiler_refrepro recompiler_blockid recompiler_devtime
```

`recompiler_corpus` runs the host part of every check it declares: jumptable, tsdscan, tsdguard, int128, weakimport, lse, llsc,
crypto, objectsplit, segmentlimit, absolutes, rebasetag, flagflow, checkapi, devicegate, proxytable, sharedtable, statsthreads,
dropkey, recaptchahelper and sjljorder.

With `--tests=device`, two more groups are declared (`recompiler/xmake.lua`):

- `recompiler_firmware` runs the host part of the checks that translate with the iOS 6.0 dyld cache (`xmake firmware --arch=armv7
  fetch 6.0`): library, exceptions, libexceptions, hostbridges, libcxxexceptions, llscpair, switchtail, tailcalls and systemclasses.
- `recompiler_device` runs classpair and ordinal, and the device part of exceptions, libexceptions, libcxxexceptions and hostbridges.

The output of a corpus run goes to the target's build folder (`build/.gens/recompiler_corpus/.../tests/<name>`).

A check that also has a device part is run by hand, with the output folder as its argument:

```sh
./xmakew l -P . recompiler/tests/weakimport/check.lua <out>
./xmakew l -P . recompiler/tests/llscpair/check.lua <out>
./xmakew l -P . recompiler/tests/classpair/check.lua <out>
./xmakew l -P . recompiler/tests/exceptions/check.lua <out>
./xmakew l -P . recompiler/tests/libexceptions/check.lua <out>
./xmakew l -P . recompiler/tests/libcxxexceptions/check.lua <out>
./xmakew l -P . recompiler/tests/hostbridges/check.lua <out>
./xmakew l -P . recompiler/tests/systemclasses/check.lua <out>
./xmakew l -P . recompiler/tests/swiftconformance/check.lua <out>
./xmakew l -P . recompiler/tests/swiftobjc/check.lua <out>
./xmakew l -P . recompiler/tests/libgenerics/check.lua <out>
./xmakew l -P . recompiler/tests/cryptodevice/check.lua <out>
./xmakew l -P . recompiler/tests/cryptoboringssl/check.lua <out>
```

A check translates with the `xlate` and `xlgen` that are in `build/`, and a script run with `./xmakew l -P .` does not build them
(`./xmakew test -P .` does, they are dependencies of the targets). `env.lua` therefore stops a run whose `xlate` or `xlgen` is older
than one of its sources (the files of the target, and for `xlate` the headers of `recompiler/src/xlate`), naming the command to run:
`./xmakew build -P . xlate xlgen`. `toolchain/tests/addon/recompiler_fresh_test.lua` tests the comparison.

The checks that go to the phone need a claimed device (the skill `device-session`) and the claim held. They reach the device through
Revenant's `device` module. Without an argument, output goes to `build/recompiler/corpus/<name>`.

A check that goes to the phone does not start unless its holder has claimed it: `corpus.device()` refuses with "does not hold it" when
`REVENANT_DEVICE_HOLDER` is empty, when nobody has claimed the phone, and when somebody else has. The string `--host-only` and the table
`{host_only = true}` (what `xmake test` passes) mean the same in every check, and so do `--device-only` and `{device_only = true}`:
`corpus.options(...)` reads both.

Every file a check puts on the phone goes into one folder, `/var/root/revenant-scratch/<holder>/`, which `corpus.device()` returns as
`scratch` and creates before the first copy or run. A check deletes its own binaries right after the run, and `xmake device release`
erases the folder. Nothing in the corpus writes to `/var/tmp` or `/tmp` on the phone.

## What each check proves

### jumptable

A control for `JumpTables::Resolve` in `recompiler/src/xlate/xlate.cpp`. At build time, xlate finds where a register-indirect branch can
go: it reads the guest's byte table for every index the branch's guards let through.

The check builds the libc-free driver `main.c`, feeds it to xlate, and requires the exact reported count of four targets. Requiring "not
zero" would let a partial regression pass. The domain of `main.c`'s table dispatch is two ranges with a gap between them (the guards of
Swift's demangler table), and both ranges must be scanned. This is host only.

`dispatch.s` reproduces a table whose guards are written as assembly. `inline.c` with `inline.s` covers a jump table that sits inside
`__text`, where `LC_FUNCTION_STARTS` lists the table's symbol as a function and its words are data: the check requires the exact line
`4 jump table targets, 0 failures, 1 jump table data words`. `hoisted.c` with `hoisted.s` covers a table whose base register is set
before a call and read after it; the check requires exactly `4 jump table targets`.

### switchtail

A control for the lift of the targets of a jump table as entries of the function that holds the table, not as functions of their own.
`main.c` is a `switch` of 24 cases (each calls its own function) followed by a tail of 48 unrolled steps. The check builds it for the Mac
and for iOS, translates the iOS binary and requires at most 80 lifted functions and at most 12,000 lines of IR in them, and, with
`--host-only` left out, that the translated program prints on the phone what the Mac program prints.

### tailcalls

A control for the lift of a branch to the start of another function as a tail call. `main.c` has a chain of 51 functions, each with a
frame of its own, a mark in memory that `main` reads, and a `musttail` call of the next one; two functions that call each other 300,000
times with `musttail` (the host stack must stay constant); and a call through a table of function pointers. The check requires at least
40 `b link<N>` branches in the arm64 code (so the compiler did emit the tail calls), requires that none of the 50 functions that end in a
tail call reaches the next through `xl_tail`, and requires that together they are at most 9,000 lines of IR. With `--host-only` left out,
the translated program must print what the Mac program prints. The exception side is `stepTail` of [libexceptions](#libexceptions).

The tail calls of a function with a landing pad are plain calls, and a function that ends in a tail jump jumps to a constant function
address directly, not through `xl_tail` ([the decoder rule](../../explanation/recompiler/how-it-works.md#what-a-lifted-function-is)).
The `tailchain` kernel of [devtime](#perf-devtime) measures the same thing.

### lse

A control for rellume's lifting of the ARMv8.1 LSE atomics: LDADD, LDCLR, LDEOR, LDSET, LDSMAX, LDSMIN, LDUMAX, LDUMIN, SWP and CAS.
`main.c` defines 200 functions, one per operation, access width (8, 16, 32 and 64 bits) and memory order. It is built for arm64 with
`-march=armv8.1-a`. The check proves on the host that (1) the arm64 binary carries the expected form in every function; (2) xlate lifts
every function, and each lifted function holds exactly one `atomicrmw` or `cmpxchg`, with the operation, width, alignment and LLVM ordering
its instruction asks for (A and L together become `acq_rel`); and (3) the lifted code, compiled for armv7, carries the byte, halfword, word
and doubleword exclusive pairs the atomics are lowered to. The program is libc-free, so the check stops at the lifted object.

### llsc

A control for rellume's lifting of the exclusive loads and stores, the loop clang emits for an atomic when the target has no LSE: `LDXR`,
`LDAXR`, `STXR`, `STLXR` and `CLREX`, in the byte, halfword, word and doubleword forms. `main.c` defines 160 functions (add, and, xor, or,
exchange, signed max, unsigned min and compare-and-swap, in each width and each of the five memory orders), built with `-march=armv8-a`.
The check proves on the host that every function carries the pair its width and order ask for; that xlate leaves no instruction unlifted
(`coverage: 0 of ...`); that the exclusive monitor is part of the state header (`EXCL_ADDR` and `EXCL_VAL`), with every exclusive load an
atomic load of its width and every exclusive store a `cmpxchg` that expects the loaded value, and no `atomicrmw`; and that the lifted code,
compiled for armv7, carries the exclusive pairs.

The monitor remembers the address and the value an exclusive load saw. `STXR` succeeds only when the address is the recorded one and the
`cmpxchg` still finds the recorded value, so a thread that wrote in between makes it fail and the loop retry. A store that finds the same
value written back succeeds, as in a user-mode emulator; the loops compilers emit are value-based and tolerate it. The pair forms have their
own check, `llscpair`.

### llscpair (device part by hand)

A control for the pair forms of the exclusive instructions, `LDXP`, `LDAXP`, `STXP` and `STLXP`: the loop clang emits for a 16-byte atomic
on arm64. The Swift runtime keeps the status of a task, of a default actor and the reference counts of a side table in such atomics
([library mode](library-mode.md#pair-exclusives-ldxp-and-stxp)).

`workers.c` holds the loops, with no library call so that they lift alone: add (`__atomic_fetch_add` of a 128-bit value), compare-and-swap,
exchange, store and load, the 32-bit pair form written in assembly, and small functions for the monitor. `scenarios.h` runs them on one, two
and four threads: two counters that must reach the number of updates in both halves, tokens exchanged between four cells, and readers beside
writers that must never see one half of another store. `main.c` calls the loops directly and is the program for the phone; `lifted.c` calls
the lifted functions, each thread with a state of its own.

The threads of a scenario are made to meet: its rounds are cut into parts, and no thread begins a part before every thread has ended the part
before (a gate that spins, never yields). A scenario with more than one thread whose threads met in no part proved nothing, and says so with a
line that begins with `APART`, which the check reports as that and not as a lost update.

The host part proves, in this order:

1. The scenarios themselves: `main.c` built for this Mac passes, on hardware pairs.
2. The arm64 binary carries a load-pair and a store-pair in every function, the 32-bit form among them; xlate lifts every function.
3. The lifted functions run on this Mac by one, two and four threads and lose no update and read no torn pair. The lifted code is laid out
   for armv7 and cuts a pointer to 32 bits, so the same binary is lifted a second time with `--host-triple` and `--host-datalayout` of the
   Mac, and the state header of the two lifts must be the same file. The run ends with the runtime's own line of the pair stores, and the
   check wants at least four million stored and at least one that failed.
4. The monitor: a store-pair with no load before it, at another address than its load, after a single-word exclusive load, and the second
   of two after one load all answer 1 and store nothing; a single-word exclusive store after a load-pair does the same.
5. Two controls, the same lifted code linked with another pair store (`control.c`): one that stores without comparing, and one that compares
   and stores without the lock. Both must lose updates.
6. The fault: `lifted --fault` calls the pair store on a page that cannot be written. The signal handler must find both words as they were and
   print the line of the pair stores with `1 of 64 locks held now`.
7. The lifted IR: each load-pair is two atomic 64-bit loads, each store-pair one call of `rellume_aarch64_stxp`, the 32-bit pair one 64-bit
   `cmpxchg`, and the state header exports `EXCL_VAL2`.
8. For armv7 the lifted object calls `rellume_aarch64_stxp` and no atomic library function, and `pair.c` (`recompiler/src/runtime/pair.c`)
   takes its lock with `ldrex` and `strex`, imports `thread_switch`, `write` and `abort` and nothing else, and calls them where it may: the pair
   store calls `thread_switch` while it waits, and its refusal calls `write` and `abort`.
9. Two pairs that share a word (`--overlap`: two threads add to a pair at 8 bytes and to one at 16). The program built for this Mac must die of
   `SIGBUS`. The lifted run must stop at the first store with `xlate: a store-pair at 0x... is not aligned to 16 bytes` and `SIGABRT`. A third
   control, the pair store with a lock for each 16 bytes and no look at the alignment, must lose updates of the shared word. Two 32-bit pairs
   that share a word (`--overlap32`) must lose nothing or fault, in the native program and in the lifted one.

The device part runs the translated `main.c` on the phone and prints `hw.ncpu` first; each line carries the time of its scenario. Then it
runs `--overlap`, which must stop with the runtime's line, and `--overlap32`, which must lose nothing or fault.

### crypto

A control for the ARMv8 Crypto extension that BoringSSL, and with it CryptoKit, selects at run time on an Apple arm64 CPU: AESE, AESD, AESMC,
AESIMC, SHA1C, SHA1P, SHA1M, SHA1H, SHA1SU0, SHA1SU1, SHA256H, SHA256H2, SHA256SU0 and SHA256SU1, plus the PMULL and PMULL2 that GHASH uses. The
check also covers the instructions that BoringSSL's kernels use and that rellume lifted wrongly before: TRN1 and TRN2, SLI and SRI, UADDLV and
SADDLV, the conversions between half and single or double precision (`recompiler/src/runtime/half.c`), and ADC, ADCS, SBC, SBCS and NGC.
[Lifted helpers](lifted-helpers.md) is the contract between the two.

`main.c` defines 74 functions, one per instruction and form, a round of AESE with AESMC, a loop of rounds, and the final reduction of Poly1305.
It is built for arm64 with `-march=armv8-a+crypto`. The check is run on an Apple-Silicon Mac, so the oracle is the hardware itself, and proves:

1. The helpers agree with the instructions: `driver.c` includes `crypto.c` and compares each helper with the ACLE intrinsic on random inputs
   (`AESE` and `AESD` also on every byte value in every position). It runs the FIPS 197 AES-128 and AES-256 vectors (decryption with the inverse
   cipher), and one SHA-1 and one SHA-256 block of `abc` from FIPS 180-4, built from the helpers alone. The half-precision helpers are compared
   with the hardware conversion on all 65536 halves and around every half value. `pmull8` is compared with a bit-by-bit product; `pmull64` with
   `vmull_p64`.
2. farmdec decodes what an assembler assembles: a sweep of encodings of each Crypto, PMULL, SLI, SRI, SADDLV, UADDLV and FCVT form, with the
   register combinations and a spread of the SIMD space around them, is assembled with `llvm-objdump` as the oracle, and the operation, registers
   and arrangement must agree. No word that `llvm-objdump` rejects may decode as one of these operations.
3. xlate lifts every function with 0 failures and leaves no instruction of the fixture unlifted, and each lifted function holds the helper calls
   of its instruction and no others. SHA1H is one `llvm.fshl.i32`.
4. The helper buffers are `alloca` instructions of the entry block, not of the loop that uses them.
5. The lifted functions, compiled natively with the helpers and run on the host, give the hardware's result for every function on 4000 states
   each (the all-zero and all-one states first, then random ones), with the callee-saved registers untouched. The carry cases take their operands
   from a list of edge values and a carry in. The lifter's mutants (a mask one bit off in SLI and SRI, the signs of UADDLV swapped, the helper names
   swapped in FCVT) fail this oracle or the IR assertions.
6. The lifted code and the helpers compile for armv7 with the flags `recompiler/tools/translate.lua` uses and link: the prototype of every
   `rellume_aarch64_` function the lifted code declares is the one `crypto.c` and `half.c` define, and no such symbol stays undefined.

`recompiler/tools/coverage.lua` measures the same thing on real images; [Lifted helpers](lifted-helpers.md#what-is-not-covered) lists what
remains unlifted, and why.

### cryptodevice (device part by hand)

The Crypto extension run on a real armv7 phone. `recompiler/tests/cryptodevice/main.c` takes the vectors of the `crypto` check
(`recompiler/tests/crypto/vectors.h`: FIPS 197 AES-128 and AES-256, and one block each of SHA-1 and SHA-256 from FIPS 180-4) with the hardware
intrinsics in place of the helpers, adds known products of PMULL and PMULL2, and times a round of AESE and AESMC, a round of AESD and AESIMC, and
the two PMULL forms. It prints `ok <name>` or `FAIL <name>` for each of its 51 checks, and `done`: the vectors above, SLI, SRI, UADDLV and SADDLV on
known operands, the half-precision conversions at their boundaries, and the flags of `ADCS` and `SBCS` with an all-ones operand and of Poly1305's
final reduction.

`check.lua <out> --host-only` builds it for the Mac (where it must print all 51 `ok` itself), compiles it for arm64 with
`-march=armv8-a+crypto`, and translates it. `check.lua <out> --device-only` copies the translated program to the claimed phone and requires all 51
`ok` and exit 0.

### cryptoboringssl (device part by hand)

BoringSSL's own ARMv8 paths run on a real armv7 phone. `recompiler/tests/cryptoboringssl/main.c` links the `libswiftCryptoKit.dylib` of
`revenant@swift-crypto` and calls the BoringSSL functions that library exports (`CCryptoBoringSSL_SHA256`, `CCryptoBoringSSL_SHA1` and the
`EVP_AEAD` interface of AES-128-GCM, AES-256-GCM and ChaCha20-Poly1305). The library takes its Crypto extension paths on an Apple arm64 CPU without
asking the CPU, which the program shows by printing `OPENSSL_get_armcap()`. It checks:

- SHA-256 of `abc` and of 1000 bytes, and SHA-1 of `abc`, against known digests;
- AES-128-GCM and AES-256-GCM seals of 16 zero bytes under a zero key and nonce (NIST's test cases), and AES-256-GCM of 1000 bytes, each for the
  ciphertext, the tag, the open and the refusal of a tag with a flipped bit;
- ChaCha20-Poly1305 of RFC 8439 section 2.8.2, and of 16 zero bytes and 1000 bytes under a zero key and nonce, each for the ciphertext, the tag,
  the open and the refusal of a flipped tag; for the RFC vector also the refusal of changed associated data (CryptoKit's `ChaChaPoly` on the Mac is
  the oracle for the 1000-byte values);
- the throughput of SHA-256, AES-256-GCM and ChaCha20-Poly1305 over 256 KiB.

The translated program imports `libswiftCryptoKit.dylib`, `libswiftCore.dylib` and the C++ runtime as guest images. The check wants all 28 names
`ok`, `done failures=0`, and exit 0. It needs `XL_SWIFTCRYPTO_LIBS`, the folder with `libswiftCryptoKit.dylib`, `libswiftCore.dylib`,
`libc++.1.dylib` and `libc++abi.1.dylib`, and `XL_BORINGSSL_INCLUDE`, the `Sources/CCryptoBoringSSL/include` folder of the swift-crypto sources.
`check.lua <out> --host-only` stops after the translation, `--device-only` runs the result on the claimed phone.

It runs the C interface of the library, not CryptoKit's Swift API.

### exceptions

A program of Objective-C and C++ (`main.m`, `guarded.mm`) that throws and catches across guest frames. It covers:

- an `NSException` raised in a guest frame (`@throw`) and one raised by the host (`-objectAtIndex:` out of range), both caught by a guest `@try` two
  guest frames up, through a C++ frame whose destructors must run;
- `@catch` of a class the guest defines (a subclass of `NSException`), of `NSException`, of `id` (a thrown string), and `@finally`;
- `@throw;` rethrow, and a C++ `catch (...)` that takes an Objective-C exception;
- an exception raised in a block the host calls (`enumerateObjectsUsingBlock:`), so the unwind crosses host frames;
- callee-saved registers live across a catch, a catch followed by a tail call, a catch on a second thread;
- loops that catch 2000 exceptions, and a loop body with two `@try` regions.

The check builds the program for this Mac and for arm64 iOS. The Mac's output is `recompiler/tests/data/exceptions/expected.txt`. On the host xlate
must report at least 20 call sites unwinding to at least 6 landing pads, with no "left as plain calls" line and no unreadable LSDA, the lifted module
must carry `invoke`, `landingpad` and both the Objective-C and the C++ personality, and the translated binary must import `_Unwind_SjLj_Register`. The
device part runs the translated binary and compares its output with the Mac's. The program takes the number of loop rounds as its argument (2000 by
default).

### libexceptions

The same exception mechanism in a library (`XL_LIBRARY=1`), loaded by a small armv7 host (`host.m`, with the loader) that takes the class and the
method to call, so each step runs in a process of its own. The guest (`fixture.mm`, class `LibExceptions`) has these steps: an `NSException` thrown in a
guest frame and caught three frames up through frames with C++ destructors; one raised by the host (`NSRangeException`); `@catch` of a guest subclass of
`NSException` before `NSException`; `@catch (id)` of a thrown string; a C++ `catch (...)` that takes an Objective-C exception, with its destructors and the
case where nothing is thrown; `stepSwitch`, a `switch` of twelve cases, each a nested `@try` in an `@catch`, followed by a tail shared by all cases that
throws a value that leaves the function; `stepTail`, a function with a landing pad that leaves with a `[[clang::musttail]]` call of a second function with
its own `@try`, which leaves the same way into a third one that throws; and a function with a 20000-byte stack frame, entered through `___chkstk_darwin`.
Each result is checked against a reference function without exceptions in the same file. The twelve cases are the targets of a jump table, so the step is
also the exceptions test of the multi-entry functions described under [switchtail](#switchtail).

The host part builds and translates the library and the host, and requires that the library registers SjLj frames (`_Unwind_SjLj_Register`). The device part
runs each step and requires its `ok` names, `done` and `exit=0`. A C++ `throw` of guest code is the check of [libcxxexceptions](#libcxxexceptions).

### libcxxexceptions

C++ exceptions thrown and caught by guest code in a library (`XL_LIBRARY=1`) that carries the arm64 `libc++` and `libc++abi` of `revenant@libcxx`
(`XL_CXX_LIBS` names another folder of the two) as guest images, loaded by a small armv7 host (`host.mm`, with the loader) that takes the step to run,
so each step runs in a process of its own with `MallocScribble=1 MallocGuardEdges=1`. The guest (`fixture.mm`, class `LibCxxExceptions`) has these steps:

- `stepValue`: `throw` of an `int`, a `const char *`, a `std::string`, a `double`, `char`, `long`, `unsigned short` and `bool`, and a 32-byte struct caught by
  value, by reference and by pointer; `throw 1` meets `catch (long)` before `catch (int)` and must take the second.
- `stepHierarchy`: a class caught by its exact type, a base, a base of a base, a base by value (sliced), each of two bases of multiple inheritance, a virtual
  base, and a `catch` of an unrelated class that must not match.
- `stepStandard`: the standard exception classes, caught as their bases and not by their siblings, from `std::vector::at`, `std::string::at`,
  `std::bad_function_call` and `dynamic_cast`.
- `stepNested`: a handler that throws another type, `throw;` through a function, `catch (...)` with `throw;` twice in a row, a `try` inside a handler, and
  `std::uncaught_exceptions` during and after unwinding.
- `stepUnwind`: destructors run in the order of the frames, the destructors of the members of a constructor that throws, a thrown object copied by a
  `catch` by value, rethrown, and a loop of 200 throws.
- `stepPointer`: `std::current_exception`, `std::rethrow_exception`, copies and assignment of `std::exception_ptr`, and `std::throw_with_nested` with
  `std::rethrow_if_nested`.
- `stepForeign`: the host throws a `std::runtime_error`, an `int`, an `NSException` and a class of its own through guest frames; the guest's `catch (...)`,
  `catch (int)`, `throw;`, destructors and `std::current_exception` handle them.
- `stepRoundTrip`: a guest block that throws, called by the host's `enumerateObjectsUsingBlock:`, caught by the guest that called it.
- `stepEscape`, `stepEscapeInteger`, `stepEscapeStandard`: guest code throws a class, an `int` and a `std::runtime_error` that no guest frame catches; the
  host's `catch (int)` must take the `int`, and for the class and the `std::runtime_error` only the host's `catch (...)` matches (`host.caught.other`).

The host part builds and translates the library and the host and fails if `__cxa_throw` stays a fault in `report.txt`. The fixture is built with
`-mno-outline`, so that the arm64 machine outliner does not hide the exceptions test behind a different problem.

### hostbridges

A program (`main.m`) that calls the host functions whose guest and host layouts differ or whose argument is an `IMP`:

- `sscanf` and `vsscanf` with every conversion that differs in width (`int`, `long`, `long long`, `size_t`, `double`, `float`, `short`, `signed char`,
  `%x`, `%p`, `%c`, `%s`, `%n` and `%ln`), a conversion that fails half way, empty input, and a suppressed conversion;
- `getaddrinfo` for numeric IPv4 and IPv6 hosts with a service, `AI_NUMERICHOST` and `AI_PASSIVE`, walking the list and `freeaddrinfo`;
- `class_copyMethodList` and `class_copyIvarList` of guest classes, sorted by selector;
- `IMP`s both ways: a guest method's `IMP` called by the guest on an instance and on a subclass instance; host `IMP`s called by the guest; `NSObject`'s
  `-isKindOfClass:` `IMP` called on an instance of a guest class that overrides it; `imp_implementationWithBlock` with a captured `__block` variable, added
  with `class_addMethod`; a C function added with `class_addMethod`; `class_replaceMethod` and `method_setImplementation` with the old `IMP` called after;
- the imports of the reCAPTCHA SDK's guest images that had no bridge: `CGColorCreate`, `CGColorGetComponents`, `CGImageCreateWithMaskingColors`,
  `_NSGetArgv` and `__progname`, `getifaddrs` and `freeifaddrs`, `getservbyname`, `localeconv_l`, `sysctl` and `sysctlbyname` (see
  [library mode](library-mode.md#sysctl-and-sysctlbyname)), `malloc_default_zone`, `malloc_zone_from_ptr` and `malloc_zone_malloc`/`malloc_zone_free`,
  `NSDataDeallocatorUnmap`, `NSDataDeallocatorVM` and `NSDataDeallocatorFree`, `catopen` of a catalogue that does not exist (the host's `(nl_catd)-1`
  must reach the guest as `-1`), `swprintf` with several formats, `_dispatch_source_type_vm`, `copyfile_state_alloc`, `fcopyfile` and
  `copyfile_state_free`;
- the lifetime of a block the guest hands to the host (`block sync`, `block async`): an object captured by a block of `dispatch_sync` must be released
  when the call returns, and one captured by a block of `dispatch_async` after the queue has run and dropped it, both with the main pool still open. With
  the generated block bridge keeping its holder until a pool drains (a control), both lines print 0.

Alignment of host constants (the `align` lines): the guest must get a constant string or a `Protocol` of the host at a multiple of 8, the same pointer each
time, and the host must see the original. One line per path that carries a host pointer to the guest or a guest pointer back:

| Path | Line |
| --- | --- |
| data import of an object (`NSDefaultRunLoopMode`, `NSLocaleLanguageCode`) | `data import`, `locale key` |
| data import of a Core Foundation reference (`kCFRunLoopDefaultMode`) | `core foundation data import` |
| message result (`objc_msgSend`, `objectAtIndex:`), the same constant twice | `message return`, `same constant twice` |
| fast enumeration | `fast enumeration` |
| a plain pointer returned by a C function (`CFDictionaryGetValue`) | `core foundation return` |
| the host receives an alias (receiver, argument), the class the host sees | `host sees the constant` |
| a guest method called by the host with a constant (`makeObjectsPerformSelector:`) | `guest method argument` |
| `Protocol` (`NSProtocolFromString`, `protocol_isEqual`, `protocol_getName`) | `protocol` |
| `objc_initWeak`, `objc_loadWeakRetained`, `objc_loadWeak`, `objc_storeWeak` | `weak` |
| `dictionaryWithObjectsAndKeys:`, `arrayWithObjects:`, `initWithObjects:`, `setWithObjects:` | `variadic dictionary`, `variadic array`, `variadic init`, `variadic set` |
| `%@` of a constant (no control: see below) | `format argument` |
| arguments of a guest block the host calls (`enumerateObjectsUsingBlock:`) | `block arguments` |
| result of a guest block the host calls (`imp_implementationWithBlock`) | `block result` |
| a guest category method on `NSString` (`self`, and `objc_msgSendSuper2`) | `category self`, `category super` |
| one constant fetched by 64 threads | `constant across threads` |

The Mac prints 1 everywhere. The device prints the same, because of the aliases. Three controls on the device, each run with one part of
`recompiler/src/runtime/alignment.m` switched off, must change the lines they name: the aliases off (`xl_alias_pointer`, `xl_alias_object` and
`xl_protocol_out` return the host pointer) makes the first value of the lines that carry aliases print 0; the way back off (`xl_alias_resolve` returns
what it gets) makes `host sees the constant` and `category super` name `__NSCFString`; the cache off (`xl_alias_string` makes a new copy at every call)
makes the identity lines print 0.

`format argument` has no control: the alias is a real copy with the same characters, so a `%@` that gets the alias formats the same text as one that
gets the original.

The `enumeration` lines are `for … in` loops of the guest over host collections, which `xl_manual_fast_enumeration` serves
([how](../../explanation/recompiler/how-it-works.md)): an outer loop over 40 strings that runs 40 inner loops
at its first item and still has its 40 items; 41 loops nested in one another; an array, a set and a dictionary of 100, which the guest gets 16 at a time; an
empty array; a guest collection that forwards the call to a host array; and an array, a set and a dictionary of 100 that are each changed at the twenty-first
item of their loop, which must raise `NSGenericException` before the loop has seen 100 items. The array is the case that only the bridge's own comparison can
raise; the set and the dictionary are the case of a new answer, where the bridge writes a new copy. Each of the three lines fails when the mechanism it names
is removed.

The translated program also runs in the emulator, without a phone, as the first process of a copy of the iOS 6.1.3 root filesystem (`cp -c -R` of the
rootfs folder, the program copied to `usr/local/bin`, then `emulator boot --rootfs COPY --device iPhone4,1 --binary /usr/local/bin/HostBridges --host-cache DIR
--display headless --gles-backend software --time-scale 10 --ticks 4000000000`). The emulator's kernel answers two process lines differently from the phone, so
its lines do not stand for `sysctl-unmapped` and `word-overflow`, which are device-only.

`format locale nil`, `format locale posix` and `format locale unicode` call `-[NSString initWithFormat:locale:arguments:]` with a `va_list` the program builds.
That selector has a `va_list` parameter and a format attribute, and `xlgen` sends every method with that shape through `xl_format_marshal`, as it does the
variadic ones. The control is a translation with an `xlgen` without that rule: the program stops with a signal 11. The SDK has two more methods of this
shape, `+[NSException raise:format:arguments:]` and `+[NSPredicate predicateWithFormat:arguments:]`. The `%K` of a predicate format is not a conversion of
`xl_format_marshal` and stops the program with its message.

- A C function pointer the guest passes to the host: forty distinct functions through `dispatch_once_f` (twice each), `dispatch_sync_f` and
  `dispatch_async_f`. The host holds a trampoline per distinct guest function, 32 for each signature. The host part requires that the wrappers of the three
  hold the slot with the life that fits them, and that the two that run the function during the call release it.
- A key built from a 64-bit constant: `objc_setAssociatedObject` and `objc_getAssociatedObject` with a 64-bit constant and a second constant that differs
  in the last byte, and `dispatch_queue_set_specific`, `dispatch_queue_get_specific` and `dispatch_get_specific` with the same constant. Two constants stay
  two keys. The same step stores the plain words 1 and 3 with the policy assign and reads them back; the host part requires that the wrapper of the setter
  takes its value with `xl_object_in_word` and that of the getter gives it back with `xl_object_out_word`.
- The opaque 64-bit words of `recompiler/src/xlate/opaque_words.h`, one check for each position class, with `WORD(n)` = `0x4d4e636572 + n` ("recNM"): the
  contexts of the `dispatch_*_f` functions, `dispatch_set_context` and `dispatch_get_context`, the values of the queue specifics and of the thread functions,
  the thunk of `qsort_r`, the keys, values and contexts of the Foundation and Core Foundation tables, and the `info` of a `CFRunLoopTimer`. The host part
  requires the wrapper of one function of each class to narrow with `xl_narrow_word`, and `report.txt` to hold no line "opaque word table" (a row that does
  not match the SDK). The device part also runs the program with `word-overflow`, which passes 300000 distinct words to `dispatch_sync_f`, and requires that it
  stops with "holds 262144 distinct words and is full" and a non-zero status instead of reusing a slot.

The check builds the program for this Mac and compares its output with `recompiler/tests/data/hostbridges/expected.txt`, translates the arm64 build (which fails
on any import without a bridge) and requires that the program imports each of the bridged functions. The device part runs the translated binary and compares its
output with the Mac's.

### segmentlimit

Seven small arm64 dylibs, each with a function and a global, are the guest images of one executable. An executable has the segments `__PAGEZERO`, `__TEXT` and
`__DATA`, then a text and a data segment for every guest image, and dyld's bind and rebase opcodes name a segment with 4 bits (index 0 to 15). The check lifts the
seven as an executable and requires `xlate` to refuse, naming the 4-bit index, the limit of six images and `--library`; it lifts six and requires that no such
refusal is said, and lifts the seven with `--library` and requires the same. Nothing is run and nothing is compiled past the lift.

### absolutes

A symbol of a dylib can be absolute (`nm -m`: `(absolute) external`): it has a value and no address in any section. libswiftCore has one,
`__swiftImmortalRefCount`. `xlate` must read such symbols too. One dylib defines `absolute_value` as `0x123456789` with `.set`, another holds
`&absolute_value` in a global. The check lifts the second alone and requires the refusal "data bind to unresolved symbol _absolute_value"; lifts both and
requires that no symbol is unresolved and that the data slot of the bind holds `0x123456789`, the value itself.

### rebasetag

dyld adds the slide to the whole 64-bit word at a rebase, so the top byte of the word stays. It is data: the object word of a Swift `String` whose literal
lives in the image is `0x8000000000000000` plus the address of the bytes less `0x20`. The image holds a global
`{marker, (unsigned long long)text + 0x8000000000000000, marker}`, which the linker emits as a rebase with a top byte. The check lifts it with `--library`
and requires the eight bytes of the word in the lifted image to end in `0x80` and not in zero.

### flagflow

The lift gives a call no condition flags (see [Scope and limits](../../explanation/recompiler/how-it-works.md#scope-and-limits)), and xlate refuses an image
where code depends on them: it scans every `bl` and `blr` for a flag read after the call and every callee for a flag read on entry. The check lifts small
dylibs and reads the error and the `report.txt` summary (`--flag-flow-summary`):

- refused, from assembly (`direct.S`, `indirect.S`, `entry.S`): an outlined function that ends in `cmp; ret` and a caller that runs `cset` after `bl`; the same
  after `blr`; a callee that starts with `cset` after the caller's `cmp`. The error names the function, the call, the callee and the reader.
- refused, from the compiler (`notes.c` at `-Oz`): functions that repeat one sequence, which Apple clang 21 outlines into functions that return the result of
  `cmp w9, #0x3f` to a `b.hi`. If a compiler stops making that function, the check fails and the fixture needs a new example.
- translated (`clean.S`, `notes.c` at `-Oz -mno-outline`): a callee that sets the flags and a caller that ignores them and compares again, and a read of the
  flags after a call to a function that is one `brk` (not counted as a site); the summary says that no call passes the flags.

`xlate --flag-flow <file> <image>` lists the sites of an image without lifting it.

### objectsplit

A synthetic module of 6500 functions, each with 120 `invoke`s into one SjLj cleanup landing pad (about 15 MB of bitcode). It is the swiftobjc regression in
miniature: a module split into pieces of 14 to 16 MB of bitcode fails with "can not encode offset ... in resulting scattered relocation", because an armv7 Mach-O
scattered relocation addresses 24 bits of a section. The check compiles the module as one object and requires that to fail with that message, so that the module
keeps being too big. Then `compile_lifted` of `translate.lua` compiles it with its own piece size: at least three objects, each smaller than 16 MB, and every function
defined once across them. The objects are compiled with `-O0` to keep the check short; the limit is on the size of an object.

Its last step splits two small modules at once in one xmake process (`pair.lua`, started as a child with a time limit and killed at it), and requires both to return
with their three objects. The pieces of a split run under a name with their output folder in it, so two runs that split at once do not share a waiter.

### tsdscan

A control for xlate's build-time TSD offset scan (`recompiler/src/xlate/tsd_scan.cpp`). xlate refuses to lift an image that reads `TPIDRRO_EL0` at an offset nobody
has audited. Two builds of `main.c` are fed to xlate directly; neither is run:

1. `TSD_OFFSET=0x358`, Swift's `__PTK_FRAMEWORK_SWIFT_KEY7`. This is the one offset that the runtime's fake TSD block is sized for, so xlate must accept the image.
2. `TSD_OFFSET=0x40`, an offset that no guest has audited. xlate must refuse it. The error must name the offset and each of the three cases by its function:
   `read_tsd_slot` (a straight line), `dead_path_clobber` (a clobber on one arm of a branch), and `callee_reads_tsd` (the base crossing a call in a callee-saved
   register).

The logs and binaries are removed before each run, so a failed build cannot leave the previous run's output in place.

### tsdguard

Proves the page-protection scheme of `recompiler/src/runtime/xl_tsd_guard.h` on the build host. That header is the runtime half of the `TPIDRRO_EL0` workaround. mmap,
mprotect and SIGSEGV are POSIX, so `main.c` is compiled for the host and run directly.

It also checks the guest stack of a thread: `xl_stack_length` (the thread's own stack rounded up to a page, and a guard page) for five sizes, the sizes it refuses,
`xl_stack_map` (the guard page faults and the first byte above it reads; a mapper that refuses everything gives no stack) and `xl_stack_used` (the depth of the
lowest write after writes at five depths). It proves the arithmetic at this machine's page size, which `main.c` prints. Each check in `main.c` forks with its own
`alarm()` and a bounded parent-side wait; the outer 60-second limit in `check.lua` is a second, independent bound.

The lines the crash handler writes without `printf` (`recompiler/src/runtime/xl_budget_lines.h`: the guest stacks, the budget and the pair stores) are compared here
with their `printf` text, a line cut short included.

### int128

Checks `recompiler/src/runtime/int128.c` (`__udivti3`, `__umodti3`, `__divti3`, `__modti3`) against a 128-bit reference in Lua. The inputs are edge values and every
pair of them, and random values of widths 1, 8, 31, 32, 63, 64, 65, 100, 127 and 128 bits, from a fixed seed. `INT128_MIN / -1` is left out, because it overflows in C.
The driver `driver.c` is built for the host and fed the cases on stdin. An optional second argument sets the number of random values (3000 by default).

### ordinal

A guest image that defines a name a host library also has (`NSString`, `getpid`) answers a bind only when the bind names that image. This holds for each kind of
bind: the superclass pointer, a class reference and a call stub.

- The class reference and the stub are not in the manifest. They are resolved when the image is lifted. A bind that a guest image answers leaves no reference to the
  host symbol in the lifted module. A bind that no guest image answers is a passthrough: a declaration of the host symbol in the module.
- A call stub to libSystem's `getpid` has no answer in a guest image that merely defines `getpid`, and `--strict` says so.
- Two images with one file name are told apart by install name. A bind takes the image whose install name it spells.
- Refused, each with both files named: two images that are the same library; one library named twice in `--replaces`; a `--replaces` entry that is an image's own
  install name.
- A bind to a system path is the host's library unless `--replaces` says a guest image stands for it.
- A library that an image re-exports whole (`LC_REEXPORT_DYLIB`) is answered by that image.
- `recompiler/tools/translate.lua` takes the symbols that no host library supplies from xlate's own answers, not from what the images export.

The image indices in xlate's JSON are 1-based in Lua.

### devicegate

No phone. It reads `--host-only`, `--device-only` and the two tables through `corpus.options` and checks six combinations, then points the lease folder at a
temporary one and shows that `corpus.device()` refuses a holder that named nobody, a phone nobody claimed and a phone another holder claimed, and lets the holder of
the claim through with `/var/root/revenant-scratch/<holder>` as its `scratch` folder. The module refuses a holder name that is empty, has a slash, starts with a dot
or holds `..`, and does not erase the folder of a holder without a claim. Two checks (`hostbridges`, `libexceptions`) read only the table before this test.

### checkapi

The check scripts reach the tool modules (`corpus`, `translate`, `env`) through a local alias, and a call to a function the module no longer defines fails only when
that script runs. `checkapi` reads every `tests/*/check.lua`, takes each `local <alias> = import("<module>", {rootdir = <tools>})`, and fails for every
`<alias>.<name>(` that `tools/<module>.lua` does not define as a function. It needs no phone and no build, and fails when it finds no call at all.

### weakimport

Weak imports, judged both by what `--strict` says and by what the translated program does.

1. Host part. A call stub is weak or strong by its own image. A library that checks for `getppid` does not excuse an executable that calls it. An image with bind
   entries for its stubs says whether each stub is weak in two places. Only an image without bind entries depends on the stub's own symbol-table flag alone; such an
   image is one pulled out of a shared cache, and `macho.unbind` makes one by zeroing the bind, weak-bind and lazy-bind ranges of `LC_DYLD_INFO`. The unbound executable
   is refused for its stub's flag alone.
2. Device part. The program runs twice on the iPad 2: once built natively for iOS 6, once translated from arm64. Both must print `expected.txt`.

### classpair

Classes that the Swift runtime lays out, and the calls that hand them to libobjc. `recompiler/tests/classpair/main.c` is the program; the design is in
[how it works](../../explanation/recompiler/how-it-works.md#classes-the-swift-runtime-lays-out).

1. Host part. `main.c` is built for macOS, where objc4 is the real thing, and run. Its output must stay `recompiler/tests/data/classpair/expected.txt`.
2. Host part, from xlate's manifest of the translation itself. `XLPairListedOverClsro` is a `__objc_classlist` class whose immediate superclass is laid out only in
   `__objc_clsrolist`. It must be moved to the guest layout.
3. Device part. The program is translated from arm64 and run on the iPad 2, and must print what macOS printed. iOS 6's libobjc has none of `objc_readClassPair`,
   `_objc_realizeClassFromSwift` and `objc_setHook_lazyClassNamer`, so the macOS run is the oracle.
4. Device part, two cases of a callback into the guest while a message is routed: `XLPairClsroLeaf` is laid out only in `__objc_clsrolist` under the guest root class
   `XLPairRoot`, and its first message must return the class, not what `+class` left in `x0`; `XLPairRoot`'s `+initialize` fills `x0` to `x8` and `d0` to `d7`, and the
   message that runs it has integer, floating-point and structure-result arguments, which must all arrive.
5. Device part, the identity of a host class: the program has Objective-C classes under `NSObject` and no Swift class, so `class_getSuperclass` of `XLPairStatic`
   and `XLPairBuilt`, `object_getClass` of an `NSObject` instance and `[NSObject class]` must all be `&OBJC_CLASS_$_NSObject`, as on macOS.

The arm64 input is linked with Revenant's `ld64`. The linker of Xcode 15 and later drops `__objc_clsrolist`, which Swift binaries carry.

### swiftconformance (device only)

A control for the `_dyld_register_func_for_add_image` bridge in `recompiler/src/runtime/bridge.m`.

In `fixture.swift`, `Widget`'s conformance to `Hashable` is a `__swift5_proto` record in the guest image itself. The Swift runtime can find that record only if the
bridge tells it the image exists and feeds it the image's sections. At run time, `x is Hashable` prints `hashable` or `not-hashable`. The check translates the fixture
twice: the normal build must print `hashable`; the control, built with `-DXL_TEST_NO_DYLD_IMAGE_BRIDGE=1`, must print `not-hashable`.

The fixture is compiled with Revenant's from-source Swift toolchain (`revenant@swift`), not Xcode's Command Line Tools, which cannot cross-compile for
`arm64-apple-ios` without the legacy layout file. Two flags close the gap: `-Xfrontend -read-legacy-type-info-path=<layouts-arm64.yaml>`, a file of the open-source
Swift tree (`stdlib/toolchain/legacy_layouts/iphoneos/layouts-arm64.yaml`) that the install of `revenant@swift` keeps in its source cache, and
`-runtime-compatibility-version none`. The check looks for such an install by what it contains and never takes the first match.

The fixture links only libSystem and `@rpath/libswiftCore.dylib`. libswiftCore reaches into libc++ and libc++abi on the conformance path, so the fixture is translated
with libswiftCore, libc++ and libc++abi from the folder in `XL_SWIFTCONFORMANCE_LIBS`, and with `XL_REPLACES` mapping `/usr/lib/libc++.1.dylib` to the guest libc++.
`XL_SWIFTCONFORMANCE_ALSO_DEMO=1` adds a second confirmation, off by default, that translates the demo `XL_SWIFTCONFORMANCE_DEMO` normally and with the bridge
compiled out: the control must crash with exit 139, and the normal build must not.

### swiftobjc (device only)

A control for the twin scheme of `recompiler/src/runtime/swift_classes.m`: Swift classes that inherit from a class of the host's Objective-C runtime (here `NSObject`),
translated with `XL_SWIFT_HOST_ANCESTORS=1`.

The fixture has three classes: `Client`, an `NSObject` subclass with stored properties (a `String`, an `[String]`, an optional reference, a closure); `Sub`, a final
subclass of `Client` that overrides `bump` and calls `super`; and `Token`, a final `NSObject` subclass whose Swift `deinit` prints; and two subclasses of `NSError`,
`FixtureError` and `Trio`. It prints `ok <name>` or `FAIL <name>` for 37 checks, among them:

- an `Error` that is an `NSError` the host made becomes an `NSError` again (`error.bridge*`), with its code, domain and user info unchanged. The guest runtime reads the
  domain of the error at the offset the Swift error box keeps it; the recipe's patch `a-real-nserror-is-not-read-through-the-layout-of-the-swift-error-box.patch`
  (`packages/s/swift-runtime/patches/`) makes it first ask whether the object is a real `NSError`. The host part reads the disassembly of the runtime that
  `XL_SWIFTOBJC_LIBS` names and requires the class check before the first load-acquire of that function;
- construction through `Client()`, `super` calls through the guest vtable, and an `as?` cast of an `AnyObject`;
- `respondsToSelector:`, `performSelector:` and `isKindOfClass:` from the host side;
- the Swift `deinit` of `Token` reached through the host's `dealloc`, and the release of the stored properties of a `Client` and a `Sub` (the `.cxx_destruct` of the guest class);
- an instance the host allocates with `class_createInstance`, and one made by `NSObject.Type.init()`;
- `_typeName` of the classes, and the stdlib's own statically laid out classes that the host first meets through a message (`AnyCollection` of an array and a `String`,
  the children of a `Mirror`, `String(describing:)` of a struct and of a class);
- a Swift value passed to Core Foundation (`cf.dictionary.*`, `cf.array.count`, `cf.data.length`, `cf.string.length`), which works only when the host got a proxy of the
  object and not its raw pointer.

The groups `error.*` and `cf.*` need the Foundation overlay. The fixture runs those groups only when it is given an argument; the device part gives none and wants
the other 28 names.

The check wants every name `ok`, no `FAIL`, the `deinit` line, and exit 0. The host part also reads the generated `host.m` and requires that the wrappers of
`CFDictionaryGetCount`, `CFDictionaryContainsKey`, `CFDictionaryGetValue`, `CFArrayGetCount`, `CFDataGetLength` and `CFStringGetLength` take their object argument through
`xl_object_in`. It needs `XL_SWIFTOBJC_LIBS`, the folder with `libswiftCore.dylib` (the one that `revenant@swift-runtime` built for arm64), `libc++.1.dylib` and `libc++abi.1.dylib`.
The fixture is compiled for iOS 12.0 with the legacy type info, a target that marks a Swift class with bit 0 of the class data; a class compiled for iOS 12.2 or later
(bit 1) is accepted too.

### sharedtable

Proves the rule of `recompiler/src/runtime/xl_shared_table.h` on the build host: the tables that message routing reads and class registration writes are read by several
threads together and by none while one changes them ([library mode](library-mode.md#two-threads-that-send-at-once)). `main.c` includes the header as the runtime does and
gives its tables a hash function of the test's own, so the test stands inside the lock: it counts the threads that are reading and changing, and stops at the first reader
beside a writer or second writer. Four threads send messages while two threads register 2,000 classes; then four threads race 300 times to put one key, alone and as a pair
of tables. It requires that no reader met a writer, that two readers were inside together at least once, that a class was never seen both built and waiting or neither, that
every thread of a race was told the value that is in the table, and that the table that leads back holds no value of a thread that lost.

Four controls are the same file built with one part of the rule taken out, and each must fail at its own line: `-DCONTROL=1` (no lock, `FAIL shared.exclusion`),
`-DCONTROL=2` (a thread that missed puts its value without looking again, `FAIL shared.claim`), `-DCONTROL=3` (the lookups of one class each in a read section of their own,
`FAIL shared.atomic`), and `-DCONTROL=4` (the table that leads back behind another lock than its pair, which the module itself must refuse with `xlate: the two tables of a
pair are behind different locks`). The check also reads the runtime files: `swift_classes.m` may call no `CFDictionary` function itself, `objc_bridge.m` may reach the variant
cache only through the module, and `runtime.c` and `library.c`, where the crash handler lives, may not use the module at all. The tables are `static` in files that are
compiled one by one. It runs under `MallocScribble` and `MallocGuardEdges`.

### statsthreads

Proves the counters of `xl-stats` (`recompiler/src/runtime/xl_stats_threads.h`) on the build host. A message with a bridge is counted without a lock, in a block of the sending
thread, and the thread that prints adds the blocks up. Twenty waves of four threads send messages over 64 pairs of class and selector while another thread closes a window
at short intervals. It requires the total of messages and of routing time to be exact after the threads have ended, every window to name only pairs that were sent, the windows
together to hold all messages but the ones each thread was counting when a window closed, and no pair to have more messages in the windows than were sent to it. Two threads
then count messages with a time each large enough that the 32-bit counter of a thread passes its end more than once with nobody printing, and the total must still be exact.

Three controls: `-DCONTROL=1` counts in one set of counters without a lock and must fail at `FAIL stats.total`; `-DXL_STATS_FOLD_TICKS=0xffffffffu` never lets a thread add its own
time and must fail at `FAIL stats.wrap`; `-DCONTROL=2` counts one message in a thousand for another pair and must fail at the last requirement. It runs under `MallocScribble`
and `MallocGuardEdges`.

### proxytable

A control for the proxies of guest objects ([how it works](../../explanation/recompiler/how-it-works.md)), run on the Mac: `recompiler/tests/proxytable/main.m` links
`recompiler/src/runtime/proxy.m` as it is, with a shadow class whose memory selectors stop the process, and a guest object that is a counted block. The check builds it with
`MallocScribble` and `MallocGuardEdges` and requires `ok` for each of:

- `proxy.in`, `proxy.shape`: a proxy is made for a noted guest class, its class is `XLProxy.<shadow>`, `-class` is the shadow, and it is a kind of the shadow and of `NSObject`.
- `proxy.roundtrip`, `proxy.identity`: `xl_proxy_out` and `xl_self_out` give the guest pointer, a host object that is not a proxy comes back unchanged, and a second lookup finds the same proxy.
- `proxy.holds-guest`, `proxy.memory-selectors`, `proxy.released`: a live proxy holds one count on its guest object, `retain` and `release` on the proxy leave the guest count alone,
  and the count is back to zero when the pool drains.
- `proxy.renote`, `proxy.unknown`: noting a class again keeps its proxy class, and a pointer of a class that was never noted, a low pointer and `nil` give no proxy.
- `proxy.weak.alive`, `proxy.weak.cleared`, `proxy.weak.recreated`, `proxy.weak.balanced`: a `__weak` reference to a proxy loads while it lives and is `nil` after it died.
- `proxy.race.single`, `proxy.race.balanced`: four threads make, find and drop proxies of eight guest objects for many rounds each. In no round do two threads hold different
  proxies of one guest object at once, and every count taken is given back.

A control with `XL_PROXY=0` must fail at `proxy.in`.

### systemclasses (device part by hand)

A library translated with `BACKPORTS_DIR` binds a class the iOS 6 cache has to the system library, not to the proxy that a Backports library exports under the same symbol
([library mode](library-mode.md#which-class-binds-to-the-proxy-and-which-to-the-system-library)). The fixture is a guest `SCDict : NSMutableDictionary` that implements the five
primitives of the class cluster, and `SCFixture`, whose `+run` reports `ok <name>` or `FAIL <name>` for each of:

- `superclass`: the superclass of `SCDict` is the system `NSMutableDictionary`, not a proxy that stands between them.
- `kind`: an `SCDict` is a kind of `NSMutableDictionary` by the class the guest names and by the class `objc_getClass` finds, and of `NSDictionary`.
- `addEntriesFromDictionary`, `removeAllObjects`, `setDictionary`: the mutators that `NSMutableDictionary` implements and `NSDictionary` does not, on an `SCDict`.
- `absent`, `shadowed`, `dispatch`: the guest still gets a class of its name for `NSURLQueryItem` (which the cache lacks), `CASpringAnimation` (listed in the check's
  `recompiler/tests/data/systemclasses/shadowed-classes.txt`, read through `XL_SHADOWED_CLASSES`), and `OS_dispatch_queue` (which the cache has but its `libSystem` does not export).
- `wide`: the guest sends host class `SCHostWide` messages through a cast `objc_msgSend` whose parameters mix `int` and `long long`, the last on the stack. The armv7 iOS ABI
  does not align a `long long` argument to an even register.
- `native`: the host calls `-[NSObject scNative:]`, a method the fixture adds as a category on the system class `NSObject`, with an `NSInteger`, and checks `-5`,
  `0x40000000` and `-1` (`NSNotFound` is widened to the arm64 `NSNotFound` by design). The stub reads that argument as the armv7 caller passes it, one word
  ([method widths](library-mode.md#the-integer-width-of-a-method-the-sdk-does-not-declare)).
- `blocks`: the guest hands host class `SCHostWide` a block `NSInteger (^)(NSInteger)` and a block `NSUInteger (^)(NSUInteger)`, and the host calls them with negative and
  large values. The signed arguments have to arrive with their sign, and the unsigned ones zero-extended.

The host part needs no Backports build: it compiles stand-in libraries for the armv7 target from the check's own `alias.m` and `shadow.m`, under the install names of the real
ones, and translates the fixture with `BACKPORTS_DIR` naming them. It requires that `_OBJC_CLASS_$_NSMutableDictionary` and `_OBJC_METACLASS_$_NSMutableDictionary` are imported
from a library that is not a Backports library, in every bind entry; that `_OBJC_CLASS_$_NSURLQueryItem`, `_OBJC_CLASS_$_CASpringAnimation` and `_OBJC_CLASS_$_OS_dispatch_queue` stay on their
Backports libraries, with the reason in `proxy-classes.txt`; and that `report.txt` gives the host methods `-[SCNative scNative:]` (`L12@0:4l8` for the guest encoding `Q24@0:8q16`)
and `-[SCGuestWide scBig:]` (`q16@0:4q8` for `q24@0:8q16`).

A translation with `XL_PROXY_CLASSES=1` keeps every class on the Backports and must report `FAIL superclass` on the device. A third translation leaves `BACKPORTS_DIR` out and
checks `uncovered-classes.txt`: it must list exactly `NSURLQueryItem` and `OS_dispatch_queue`. The device part (`--device-only`) translates the fixture against the Backports build that
`REVENANT_ALIAS_LIBRARIES` names, loads it in a small armv7 host with the loader, and requires `ok` for each name above.

```sh
./xmakew l -P . recompiler/tests/systemclasses/check.lua <out>
```

### libgenerics (device part by hand)

The generic classes that the guest Swift runtime instantiates at run time, in a library (`XL_LIBRARY=1`) with the guest `libswiftCore`. The runtime's own metadata is
prespecialized only for the common element types, so `[() -> Int]` or `[String: String]` makes `swift_getGenericMetadata` build a `_ContiguousArrayStorage<T>` or
`_DictionaryStorage<K, V>` class. A small armv7 host (`host.m`, with the loader) takes the class and the method to call, so each step runs in a process of its own. The device
part runs them with `MallocScribble` and `MallocGuardEdges`, and a `malloc:` line from the host's allocator fails the step.

`XL_SWIFTOBJC_LIBS` names the same folder as for swiftobjc:

```sh
XL_SWIFTOBJC_LIBS=<folder> ./xmakew l -P . recompiler/tests/libgenerics/check.lua <out>
```

The steps are `stepDictionary` (`[String: String]`), `stepDictionaryAny` (`[String: Any]`), `stepClosures` (`[() -> Int]`), `stepNested` (`[[Int]]`), `stepSubstring`
(`[Substring]`) and `stepStress` (many appends under `MallocScribble`).

- `stepClassesOfHost` is the control of the two things the guest runtime does with a class of the host ([how it works](../../explanation/recompiler/how-it-works.md)): it does
  not read the class as Swift metadata, and it takes its superclass from the host. Host dictionaries and their immutable copies are cast to guest classes, and a host object is asked
  for a protocol it may conform to; a host object is cast to a host superclass and to a host class it is not; and two generic Swift classes the runtime builds at run time are cast
  and asked for their superclass, which needs the arena the runtime's metadata allocator takes them from.
- `stepSwiftObjectHash` is the case of `-[_SwiftObject hash]`: an object of a Swift class without a superclass of its own is hashed by the Objective-C method of `_SwiftObject`,
  which walks the chain of superclasses to `_SwiftObject`. `stepProxyHash` and `stepPlainHash` ask the host for `hash` of a proxied object and of a plain Swift class.
- `stepVaListBuilder` calls `getVaList([Int32(7), Int32(8)])` of the standard library and reads the two words of the list. `getVaList` autoreleases its builder, an object of
  the static class `__VaListBuilder`, and the host's pool drains after the step. With `XL_PROXY=0` the same library stops with signal 11 at the pool's pop; that is the control.
- The proxy steps (`stepProxyCount`, `stepProxyKind`, `stepProxyDescription`, `stepProxyIdentity`, `stepProxyNested`, `stepProxyMutation`, `stepProxyAny`) bridge a
  `[String: String]` or a `[AnyHashable: Any]` and have the host ask `count`, `isKind(of:)` and `description`. `stepProxyLifetime` and `stepProxyUnique` show the count of +1: an object the
  host keeps is not destroyed when the guest drops it. `stepProxyWeak` and `stepProxyRace` (four host threads asking for the same guest object) end with the guest checking that
  nobody holds the object but its own global.
- `stepProxyObject`, `stepProxyKeys`, `stepProxyValues` and `stepProxyEnumerate` use the same dictionary from the guest's side.
- The `stepHost` steps (`Count`, `Object`, `KeyEnumerator`, `AllKeys`, `AllValues`, `GetObjects`, `Fast`, `Enumerate`) are done by `host.m` itself, in armv7 code, with the
  messages that the host's own code sends to such a dictionary. `stepHostSequence` checks the fast-enumeration path with a guest class that conforms to `NSFastEnumeration`.
- `stepShortString` bridges `"abc"` and reads its length and a character. It runs on two hosts: one with `NSString+TaggedASCII.m` of the Backports compiled in, which must report
  `ok short.string`, and one without it, which must stop with `unrecognized selector sent to class` (a control). The page
  [the tagged ASCII string factory](../backports/Foundation/TaggedASCIIString.md) has the reasoning.
- `stepDlsymFunction` calls two host CoreFoundation functions the way the Swift standard library does, through `dlsym(RTLD_DEFAULT, ...)`. `xlgen` maps `dlsym` to
  `xl_shim_dlsym`, which answers a name that a guest image exports with the guest's address (`stepDlsymGuest`), four runtime names with slots of a table of the runtime,
  and everything else with the host's answer. A call to a slot runs `xl_function_entry`, which narrows the arguments by the shape in `xl_host_functions`. A further host function
  the guest may look up needs a line in that table. The control is a translation without the `dlsym` line of the shim map: the step then stops with the message naming the host symbol.
- `stepDlsymGuest`: a name that a guest image exports is answered with the guest's address. `xlate` writes `xl_dlsym.h`, the exports of every guest image in the order of the
  images, as a sorted pool of names with a table of offsets and addresses. `xl_shim_dlsym` searches it first when the handle is `RTLD_DEFAULT`. A handle that the guest got from a
  host `dlopen` goes to the host. An address the host answers in a code section that has no slot of `xl_host_functions` is not given to the guest, and `dlsym` answers `NULL`; the
  log `xl-dlsym.log` (with `xl-log`) names it. The same step checks the classes: `objc_getClass`, `objc_lookUpClass` and `objc_getMetaClass` answer the guest's class of a name
  that exists in both images.
- `stepExtraInhabitants`, `stepExtraInhabitantsStdlib` and `stepExtraInhabitantsBig` keep the contract of an extra inhabitant of a pointer
  ([extra inhabitants](extra-inhabitants.md)). They round-trip store and get for a struct with a class field in an optional, an enumeration with a class payload and empty
  cases, and an `Optional` of a class, once through code that knows the type and once through a generic function, and each of them consumes the values and counts the deinits.
  `…Big` has 4095 empty cases and the `nil` of the optional as the 4096th, the last index inside the contract. `stepExtraInhabitantsTuple` keeps the count of an extra inhabitant
  for the element of `Mirror.children`. `stepExtraInhabitantsControl` with `XL_XI_EXCEPT="Plain AnyHashable"` must fail (the lift negative control).
- `check.lua` also requires `report.txt` to list the witnesses of `XiBox` and `AncestorRepresentation` as rewritten and `Plain`, `AnyHashable` and `SmallVectorBase` as not.

The host part also reads `report.txt` of the translation. Swift declares the `NSRange` argument of the `NSString` methods that `__SharedStringStorage` overrides as `{?=qq}`,
so the host IMP of `getCharacters:range:` must be built from the SDK declaration and read as `{_NSRange=II}`; the check requires the report to say so.

Each fix has a step that fails without it (one fix taken out at a time): without the image range `stepDictionary` exits 139 (so do `stepClosures`, `stepNested`,
`stepSubstring` and `stepStress`); without the reconciliation the `malloc:` checksum of a freed block fails `stepClosures`, `stepNested`, `stepSubstring` and `stepStress`.

### library (device part by hand)

A control for [library mode](../../explanation/recompiler/library-mode.md): an app that loads a translated library into its own process, next to a heap of its own size.
`recompiler/tests/library/check.lua` has two variants, `objc` (the default) and `swift`, one fixture each with the same public API: `RCFClient` (`+clientWithSeed:`, `-bump`,
`-seed`, `-describedLength`, `-hostBundle`, `-tokenForAction:`, `-executeWithAction:completion:`) and `RCFToken`. Nothing in the API is a string, because a Swift `String` that crosses an
Objective-C signature goes through the Foundation overlay, which the guest does not have yet.

The host part first runs the loader on the Mac (`loader.c`: `xl_loader.c` over a model of a 4S process's address space, with the failure scenarios of the loader, each of which must leave
nothing held that the host did not ask to keep). It then translates the `objc` fixture with `XL_LIBRARY=1` and checks the dylib statically:

- the library has no `__X<n>` segment, has `__XGUEST` and `__LINKEDIT`, and the guest image header (`magic`, `version`, a granule-aligned range not below `XL_BASE`) is right;
- the dylib exports exactly `_xl_library_class`, `_xl_library_diagnostics`, `_xl_library_init` and the `_xl_objc_category_<n>` of the guest's categories;
- the registry `<name>-classes.dylib` has only the `__objc_*` sections, no code and no exports, and a category list entry for each category;
- the armv7 host app (`host.m` with `xl_loader.c`) builds and signs.

The device part copies the dylib and the host to the claimed phone and runs the host. The host first grows its own resident set to the size given as an argument (85 MB by default,
`XL_LIBRARY_RESIDENT_MB`), loads any dylibs named after it the way an app's frameworks are loaded, reserves the guest range, loads the library, and prints `ok <name>` for each check:
`reserve`, `load`, `class` (`NSClassFromString`), `create`, `methods`, `describe` (a string built in the library), `bundle` (the library's `hostBundle` is the app's `mainBundle`),
`bundle.path`, `token` (a value that depends on a static of the library), `category` (a method that a category of the guest adds, found through the registry; the Objective-C variant
only), `completion` and `completion.thread` (a block called on another thread), and the class lookup by name (`find.unloaded`, `find.exact`, `find.unknown`, `find.thread`, and in the
Objective-C variant `find.before`, `hook.absent`, `hook.old`, `hook.guest`, `hook.exact`, `hook.unknown`, `find.hook`; in the Swift variant `find.swift`, `find.host` and `block.generic`).
Four negative controls run first: a held range, a guest image format the loader does not read, a registry that is not next to the library, and an init without a reservation.
Further launches check a host that keeps no reservation (`lazy.free`, then every name but `reserve`; `release.held`, `release.free`, then every name). `XL_LIBRARY_LAUNCHES` repeats the
launch, and `XL_LIBRARY_INSTALL_NAME=executable` names the library by `@executable_path` and starts the host without `DYLD_FALLBACK_LIBRARY_PATH`. It prints
`measure <step> resident=… virtual=… threads=…` after each step and the address map of the process. A watchdog `alarm` ends a hung host after 180 seconds.

`./xmakew l -P . recompiler/tests/library/check.lua <out> [objc|swift] [--host-only]` runs a variant whole. The `swift` variant needs `XL_SWIFTOBJC_LIBS` and takes the translation
of the guest `libswiftCore`, `libc++` and `libc++abi` with it. It also builds the host with Swift code of its own (`hostswift.swift`) and checks that the host's Swift names and
bridging are the same before and after the library loads (`host.bridge.before`, `host.names`, `names.disjoint`, `host.bridge.after`), and that the Objective-C runtime reports no
class implemented twice. Its `block.generic` step sends a private `@objc` method of the Swift class a block and checks the generic block bridge.

Variables of the check's host, read by the device part: `XL_LIBRARY_HOST_RUNTIME` (a folder on the phone with the host's runtime and overlays; unset, the package's armv7
`libswiftCore`, `libc++` and `libc++abi` are copied next to the host), `XL_LIBRARY_HOST_BRIDGING` (the host's Swift imports Foundation, so the `[Any]` and the `String` cross as
`NSArray` and `NSString`), and `XL_LIBRARY_RESIDENT_MB` (the resident size the host grows to, 85 by default).

### recaptchareal (device part by hand; needs the real SDK)

The reCAPTCHA Enterprise SDK is not in the repository. The check runs it when the SDK is at hand and says `skip:` and ends without an error when it is not: `XL_RECAPTCHA_SDK`
names the file; its sha256 is pinned in `recompiler/tools/recaptcha_build.lua` and another file is refused. `XL_SWIFTOBJC_LIBS` names the folder with the arm64 Swift runtime of
`revenant@swift-runtime`, `libc++.1.dylib` and `libc++abi.1.dylib`.

```sh
./xmakew l -P . recompiler/tests/recaptchareal/check.lua <out> [--drop recaptcha-sdk.txt] [--execute] [--rounds N] [--seconds N] [--host-only]
```

The check translates the SDK in library mode (or takes the library of a drop's `recaptcha-sdk.txt`), builds `rcsdk`, a host program of the shape of an app that has its
own armv7 Swift runtime, and runs it on the claimed phone: `xl_reserve`, `xl_load`, `xl_find_class` of `RecaptchaEnterprise.Recaptcha` and `RecaptchaAction`,
`fetchClientWithSiteKey:completion:` with an empty key and no network (the answer is an error, not a crash), and with `--execute` `executeWithAction:completion:`,
`--rounds` times. It prints a line for each step with the resident size. It fails when a step is missing, when the fetch does not answer in `--seconds`, or when the
process does not end with exit 0.

`./xmakew l -P . recompiler/tools/drop.lua NAME [--out DIR]` builds a drop in one command and stops at the first step that fails: it builds `xlate` and `xlgen`, translates the
SDK with the same recipe as the check, and copies the library, its registry, the loader files and the reports to `build/recaptcha-drops/NAME` of the checkout (or DIR), with
the two sources of the helper process, `helper.m` and `protocol.h` of `recompiler/tests/recaptchahelper`. `helper.txt` beside them has `protocol_version` and the sha256 of
each, so that the app's build can show that what it compiled is what the drop carried. It writes `recaptcha-sdk.txt` with the two sha256 of the library, and needs
`XL_RECAPTCHA_SDK`, `XL_SWIFTOBJC_LIBS` and `BACKPORTS_DIR` in the environment (and `REVENANT_CACHE` in a worktree).

The guest Swift runtime of a drop is the install of the current recipe and nothing else. `drop.lua` resolves the real path of every runtime library in `XL_SWIFTOBJC_LIBS` and
stops unless they all lie in one `swift-runtime` install whose `manifest.txt` carries the `recipe` of `packages/s/swift-runtime/port/digest.lua`, or whose build hash is the one
`--runtime-key BUILDHASH` names. After the translation it reads the `revenant_swift_runtime_<hash>` mark the guest `libswiftCore` leaves in the library and stops unless that is the only
mark and the key of the runtime it was given. The drop gets a `runtime.txt` (`runtime_key`, `runtime_recipe`, `libswiftcore_sha256`) and a `source.txt` (`commit`, and
`uncommitted_changes`, `none` or `yes`). The check `dropkey` builds a store of two fake installs and runs every one of those refusals.

The library link takes the runtime objects from the same loop that compiles them (`runtime_objects` in `recompiler/tools/translate.lua`), and a link that fails on an undefined `_xl_*`
symbol is not retried with `-U`. `drop.lua` also reads `nm -u` of the library before it writes the drop and stops on any `_xl_*` import.

### recaptchahelper

Proves the helper process of the reCAPTCHA SDK ([its contract](recaptcha-helper.md)) on the build host. `recompiler/tests/recaptchahelper/helper.m` is the program; built with
`-DRCHELPER_NATIVE` it loads the library with `dlopen` in place of `xl_load` and is otherwise the same code. `fixture.m` is a native library with the three classes the helper calls,
whose answer depends on the site key (a token that repeats key and action, an error, no answer at all, an answer after a delay, two answers, a token of a given size), and which prints
forged protocol lines on descriptor 1, and resets `SIGPIPE` to its default action as the runtime's handler does. `driver.c` is the app side: it starts the helper with `posix_spawn`,
two pipes, `POSIX_SPAWN_CLOEXEC_DEFAULT` and descriptor 2 on a file, and every line it reads must be a line of the protocol. `standin.m` is a native library that stands for one thing
the Foundation backport does on iOS 6: its `+ephemeralSessionConfiguration` asks `+sharedHTTPCookieStorage` before it returns. The driver inserts it into every helper it starts (`RCHELPER_INSERT`).

Fourteen scenarios, each with a helper of its own (the last one has none):

| Scenario | Requires |
|---|---|
| `ready` | the first line is `ready` with the version, the library's UUID and the load's milliseconds; `quit` ends the helper with exit 0 |
| `failed` | a missing library, another version, a library without the classes, no state, no arguments, an unknown option and a wrong idle time each give one `failed` line with its name, then exit 3 |
| `token` | a token for `login`, `signup` and a custom action; two requests for a new key share one fetch and both are answered |
| `errors` | the SDK's error with its domain, code and text, tab, newline and percent sign in them included; a fetch that fails; neither token nor error; `TIMEOUT` after a request that allowed less, for an execute and for a fetch that never answers |
| `unknown` | eight lines that are not requests are each rejected as `UNKNOWN_LINE`, and the next request is served |
| `pending` | a request is answered while an earlier one is pending; a second request with the pending id is rejected and the first still gets its `TIMEOUT`; an answer that comes after `TIMEOUT` and a second answer of the SDK are dropped; an answered id can be used again |
| `closed` | the app closes its request end with a request pending: the answer pipe ends, exit 0, the helper's line of leaving counts the cookie the library set in its own store, and the file the library wrote in its caches folder is in the helper's home; the app closes its answer end: exit 0 and no signal |
| `killed` | `SIGKILL` with a request pending: the pipe ends, the status says the signal; `SIGKILL` while the helper is blocked writing large answers: every line read is whole; a helper started after it serves |
| `long` | a line of exactly 65536 bytes is taken (its answer does not fit and says so); one byte more, and much longer lines, are rejected as `LINE_TOO_LONG` and the next request is served |
| `garbage` | wrong ids are rejected as `BAD_ID`; requests with a valid id and a wrong rest (field count, empty fields, wrong times, wrong escapes, a NUL, bytes that are not UTF-8, an overlong form, a surrogate) each get one `BAD_REQUEST`; requests with escapes and four-byte characters get the token of exactly those bytes |
| `idle` | with `--idle-ms 600` the helper exits after `ready`; with a request pending it stays, answers `TIMEOUT`, then exits; a line that is too long is rejected and keeps the helper alive for the time the idle timer then runs from the rejection |
| `noise` | a token comes although the library prints on descriptor 1, and the file of descriptor 2 holds what it printed, the `NSLog` line and the helper's own two lines |
| `quitclose` | twenty helpers are each sent `quit` and lose their request pipe in the same instant: each exits 0 and writes one line of leaving, not two |
| `trickle` | the reader of `protocol.h` (`rc_read_line`), given a pipe on which a byte comes every 50 ms and no newline, returns `RC_WAIT` when told to wait 300 ms: the time to wait is for the line, not for each byte |

After the run the helper's state folder must hold the key the fixture stored with `standardUserDefaults` and the `Cache.db` of what it stored in the shared URL cache. On the build
host the state is a folder (`--state` with a path); on the phone it is a name. The driver gives every helper a `CFFIXED_USER_HOME` of its own, and the `closed` scenario requires that
the file `rcec/ovk`, which the fixture writes into the caches folder it finds with `NSSearchPathForDirectoriesInDomains`, is in `home/Library/Caches` of the helper's state and that
nothing was made in the home the helper was given.

Thirteen controls, each a build of the helper with one part taken away, must each fail at its own line: descriptor 1 left where the library prints (`noise`), no deadline of the helper's
own (`errors`), an id that stays pending after its answer (`pending`), fields written without escapes (`errors`), the end of the request pipe ignored (`closed`), no idle exit (`idle`), a
pending id taken a second time (`pending`), an answer pipe without `F_SETNOSIGPIPE` (`closed`), two threads free to leave at once (`quitclose`), the shared cookie store pointed at another
store than the one the helper counts (`closed`), the home left where it was given (`closed`), the cookie store made on first use, inside the replacement of `sharedHTTPCookieStorage`
(`ready`), and a line that is too long not counted as a request for the idle time (`idle`).

Four refusals, each a build of the helper in which one system call is made to fail (`CONTROL` 14 to 17: the `dup2` that points descriptor 1 at the log, the `F_SETNOSIGPIPE` on the answer
pipe, the `pthread_create` of the reader, the `setenv` of `CFFIXED_USER_HOME`), run against a scenario of their own (`stdout-refused`, `nosigpipe-refused`, `reader-refused`,
`home-refused`). Each must end with one `failed` line (`STDOUT`, `NOSIGPIPE`, `NO_READER`, `NO_HOME`) as the first line, before any `ready`, and exit 3.

Last, the check builds the helper for armv7 with the loader and requires that it imports none of `posix_spawn`, `fork`, `system` and `popen`.

### cxxinit and refrepro

These build targets each translate an app to an `.app`, for a device or the emulator.

- `recompiler_cxxinit` covers C++ static initialisers in an Objective-C++ app.
- `recompiler_blockid` is a console program that passes Objective-C blocks across the guest boundary: a block stored in an `NSArray` and read back and invoked from the guest, its
  identity kept, a block used as a dictionary key, a block that survives the release of its array, and a block invoked from the host. It prints `PASS` or `FAIL`.
- `recompiler_refrepro` is built with ARC, so ivar stores compile to `objc_storeStrong`. That is the release-of-old-ivar site.

## perf: devtime

`recompiler_devtime` builds the on-device wall-clock benchmark, which compares translated and native code. It is a normal armv7 iOS command-line executable that links libSystem and libm.

1. The arm64 kernels are lifted to armv7.
2. `kernel_addrs.h` is generated: each kernel's guest address is its `_k_<name>` symbol plus `0x10000000`, in `native_run.c`'s order.
3. The native kernels, the dispatch and the timing main are compiled.
4. Everything is linked with the guest segments fixed at their vmaddrs (`-no_pie` and the layout), and with libSystem for `mach_absolute_time`, `task_info`, `printf` and libm.

The ninth kernel, `tailchain`, is a pipeline of eight stages that each hand over to the next with a tail call. The other eight kernels have no jump to the start of another function,
so a change in how the lift treats such jumps leaves their lifted code as it was and can only show in this one.

### Lifted-code mode: Thumb-2 and the outliner

The lifted code is compiled in the mode `XL_LIFTED_MODE` names: `thumb` (default) or `arm`; the benchmark's `./xmakew l -P . recompiler/tests/perf/build.lua <out>` takes the same
variable. Thumb-2 is smaller than ARM mode for the lifted code, and the kernels produce the native results in both modes. The `hostbridges` and `libexceptions` checks pass on the device in both modes.

LLVM's machine outliner (`-mllvm -enable-machine-outliner=always`, Thumb-2 only) makes the lifted code smaller still, but with the LLVM version this project pins it miscompiles the lifted code,
and the translator does not offer it. What the compiler does: a call to an outlined function that needs `lr` saves it with `str lr, [sp, #-8]!` and restores it with `ldr lr, [sp], #4`,
so `sp` is 4 bytes lower after every such call, and the body of the outlined function reads the stack at an offset that does not account for it, so it takes the neighbouring slot. There is no
option that chooses another call construction.

`recompiler/tests/outliner/repro.ll` is one lifted function in which the outliner makes two such calls. One command says whether the compiler still does it:

```sh
./xmakew l -P . recompiler/tests/outliner/check.lua <out>
```

It compiles `repro.ll` with the outliner, writes the assembly to `<out>/repro.s`, and compares the amount `lr` is saved and restored by at each call. It prints the compiler's version and either
that the amounts still differ, or that they agree and the outliner can be tried again. It is not in the corpus's test list, because both of its answers are a pass.

## sjljorder

Proves that the compiler gives the same object for the same bitcode, for the armv7 iOS 6 target whose exceptions are SjLj. LLVM's SjLj preparation demotes the phis of a landing pad
into the stack in the order of a pointer set, which is the order of their addresses once there are more than eight of them; the order is the order of the stack slots, so a function with
such a landing pad would come out with another frame, and another object, from run to run (see "The lift is deterministic" in [how it works](../../explanation/recompiler/how-it-works.md#scope-and-limits)).
The llvm package carries `packages/l/llvm/patches/llvm-sjlj-demote-phis-in-block-order.patch`, which demotes them in block order.

`recompiler/tests/sjljorder/check.lua` writes one function: two chains of two invokes each, every invoke after twelve opaque values, and one landing pad per chain whose twelve phis take
those values from its two invokes. It compiles it once to optimized IR and requires that each landing pad still has its twelve phis, then compiles it six times for `armv7-apple-ios6.0` with
`-O2 -mthumb`, the flags of the lifted code, and requires one object hash. The failure message names the patch. The check runs in `recompiler_corpus`, so a package that loses the patch stops it.
