#include "shim_answers.h"

#include <errno.h>
#include <mach/mach_time.h>
#include <stddef.h>
#include <stdint.h>

/* Which clocks answer with the mach tick and which with a microsecond. The split is Darwin's own answer for each
 * clock id, read on macOS with clock_getres: CLOCK_MONOTONIC_RAW(_APPROX) (4, 5), CLOCK_UPTIME_RAW(_APPROX) (8, 9)
 * and CLOCK_THREAD_CPUTIME_ID (16) report the mach tick, while CLOCK_REALTIME (0), CLOCK_MONOTONIC (6) and
 * CLOCK_PROCESS_CPUTIME_ID (12) report a microsecond. */
static int xl_clock_is_mach(int clock_id)
{
    return clock_id == 4 || clock_id == 5 || clock_id == 8 || clock_id == 9 || clock_id == 16;
}

static int xl_clock_is_microsecond(int clock_id)
{
    return clock_id == 0 || clock_id == 6 || clock_id == 12;
}

int xl_answer_clock_resolution(int clock_id, struct timespec *resolution)
{
    long nanoseconds;
    if (xl_clock_is_mach(clock_id)) {
        mach_timebase_info_data_t timebase;
        if (mach_timebase_info(&timebase) != KERN_SUCCESS || timebase.denom == 0) {
            errno = EINVAL;
            return -1;
        }
        /* One tick of mach_absolute_time is numer/denom nanoseconds; a tick is never shorter than that. */
        nanoseconds = (long)((timebase.numer + timebase.denom - 1) / timebase.denom);
    } else if (xl_clock_is_microsecond(clock_id)) {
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

int xl_answer_prepare_flags(unsigned int flags)
{
    return (flags & ~XL_PREPARE_PERSISTENT) == 0 ? 0 : -1;
}
