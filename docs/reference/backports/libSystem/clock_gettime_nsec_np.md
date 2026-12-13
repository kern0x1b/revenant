# clock_gettime_nsec_np on iOS 6

`clock_gettime_nsec_np(clockid_t)` returns a clock reading as one 64-bit count of nanoseconds, and 0 for an identifier it does not know. It
arrived in iOS 10 with `clock_gettime`. The iOS 6.1.3 cache exports neither, and a prebuilt SDK (reCAPTCHA Enterprise) imports it weakly
without a guard.

`libSystemBackports.dylib` exports `_clock_gettime_nsec_np` (`src/libSystem/RevenantClockGettimeNsecNp.c`) as `BACKPORT_IMPL`: the trampoline
calls the release's function where it exists and the library's elsewhere. The body is `revenant_clock_gettime_nsec_np` of `apple-compat`
(`toolchain/src/apple-compat/src/clock_gettime_nsec_np.c`) over the same `revenant_clock_gettime` that backs `clock_gettime` and
`clock_getres`, so there is one implementation.

## The clocks

| identifier | answer on iOS 6.1.3 |
|---|---|
| `CLOCK_REALTIME` | `gettimeofday`, microseconds in nanoseconds |
| `CLOCK_MONOTONIC`, `CLOCK_MONOTONIC_RAW`, `CLOCK_MONOTONIC_RAW_APPROX` | time since boot by the calendar (`gettimeofday` less `kern.boottime`, read twice to check that the boot time did not change), so it counts the time asleep |
| `CLOCK_UPTIME_RAW`, `CLOCK_UPTIME_RAW_APPROX` | `mach_absolute_time` in nanoseconds, which stops while asleep |
| `CLOCK_PROCESS_CPUTIME_ID` | user and system time of `getrusage(RUSAGE_SELF)` |
| `CLOCK_THREAD_CPUTIME_ID` | user and system time of `thread_info(THREAD_BASIC_INFO)` of the calling thread |
| any other value | 0, with `errno` set to `EINVAL` (macOS does the same for 1, 7 and 100) |

## What differs from macOS

`CLOCK_MONOTONIC_RAW` and `CLOCK_MONOTONIC_RAW_APPROX` are the clock of the hardware that counts sleep, which macOS reads from
`mach_continuous_time`. iOS 6 has no such call, so the library answers them as `CLOCK_MONOTONIC`, a count since boot by the calendar. The two
clocks run at the same rate over an interval, and the host test checks that. Their absolute values differ: the calendar is slewed since boot,
so a long-running host differs from the library by seconds. Code that takes differences is unaffected, and code that compares a raw reading
with another clock's, or stores one across a reboot, is not. `CLOCK_MONOTONIC` agrees with macOS within the tolerances of the test below.

## Scope and cost

Every process that loads `libSystemBackports.dylib` on a release before iOS 10, by link order or `revenant.rebind`. On iOS 10 and later nothing
is replaced. A call is the trampoline's check and one system call or one `mach_absolute_time`.

## Tests

`frameworks/Backports/tests/libsystem_unfair/main.c` checks that each of the eight clocks answers, does not run backwards, and gains what a 30 ms
sleep and 60 ms of work should (the sleep for the wall clocks, the work and not the sleep for the two CPU clocks). Every clock but the raw pair
agrees with the macOS function within 50 ms (20 ms for the CPU clocks). The twelve invalid identifiers answer 0, as on macOS, and
`CLOCK_REALTIME` agrees with `gettimeofday`. The same fixture runs on a jailbroken iOS 6.1.3 device through the device test, with the lock checks
of [os_unfair_lock](os_unfair_lock.md).
