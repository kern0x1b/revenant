#include <errno.h>
#include <mach/mach_time.h>
#include <time.h>

/* The resolution Darwin reports for each clock, read with clock_getres on macOS. The mach-tick clocks report the
 * timebase tick: CLOCK_MONOTONIC_RAW(_APPROX), CLOCK_UPTIME_RAW(_APPROX) and CLOCK_THREAD_CPUTIME_ID. The realtime,
 * monotonic and process CPU clocks report a microsecond. */
__attribute__((visibility("hidden")))
int revenant_clock_getres(clockid_t which, struct timespec *resolution)
{
    long nanoseconds;
    if (which == CLOCK_MONOTONIC_RAW || which == CLOCK_MONOTONIC_RAW_APPROX || which == CLOCK_UPTIME_RAW ||
        which == CLOCK_UPTIME_RAW_APPROX || which == CLOCK_THREAD_CPUTIME_ID) {
        mach_timebase_info_data_t timebase;
        if (mach_timebase_info(&timebase) != KERN_SUCCESS || timebase.denom == 0) {
            errno = EINVAL;
            return -1;
        }
        /* One tick is numer/denom nanoseconds, and a tick is never shorter than that. */
        nanoseconds = (long)((timebase.numer + timebase.denom - 1) / timebase.denom);
    } else if (which == CLOCK_REALTIME || which == CLOCK_MONOTONIC || which == CLOCK_PROCESS_CPUTIME_ID) {
        nanoseconds = 1000;
    } else {
        errno = EINVAL;
        return -1;
    }
    if (resolution) {
        resolution->tv_sec = 0;
        resolution->tv_nsec = nanoseconds;
    }
    return 0;
}
