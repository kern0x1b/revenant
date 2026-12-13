#include "shim_answers.h"

#include <errno.h>
#include <mach/mach_time.h>
#include <stddef.h>
#include <stdint.h>

static int xl_clock_is_mach(int clock_id)
{
    return clock_id == 4 || clock_id == 5 || clock_id == 6 || clock_id == 8 || clock_id == 9;
}

static int xl_clock_is_microsecond(int clock_id)
{
    return clock_id == 0 || clock_id == 12 || clock_id == 16;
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
