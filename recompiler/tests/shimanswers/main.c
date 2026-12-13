#include <errno.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <time.h>
#include "shim_answers.h"

static int fails;

static void expect(int holds, const char *what)
{
    if (!holds) {
        printf("FAIL %s\n", what);
        fails++;
    }
}

int main(void)
{
    static const int accepted[] = {0, 4, 5, 6, 8, 9, 12, 16};
    static const int refused[] = {1, 2, 3, 7, 10, 11, 13, 14, 15, 17, 99, -1};
    for (unsigned i = 0; i < sizeof accepted / sizeof accepted[0]; i++) {
        struct timespec ts = {-1, -1};
        int got = xl_answer_clock_resolution(accepted[i], &ts);
        char what[96];
        snprintf(what, sizeof what, "clock %d has a resolution", accepted[i]);
        expect(got == 0 && ts.tv_sec == 0 && ts.tv_nsec > 0, what);
    }
    for (unsigned i = 0; i < sizeof refused / sizeof refused[0]; i++) {
        errno = 0;
        struct timespec ts = {-1, -1};
        int got = xl_answer_clock_resolution(refused[i], &ts);
        char what[96];
        snprintf(what, sizeof what, "clock %d is refused with EINVAL", refused[i]);
        expect(got == -1 && errno == EINVAL, what);
    }

    /* The mach clocks take their resolution from the timebase, not from a fixed figure. On Apple silicon the
     * timebase is 125/3, so a tick is 42 ns, and a fixed 1000 ns answer would be wrong here. */
    mach_timebase_info_data_t timebase;
    expect(mach_timebase_info(&timebase) == KERN_SUCCESS && timebase.denom != 0, "the host has a mach timebase");
    long want = (long)((timebase.numer + timebase.denom - 1) / timebase.denom);
    struct timespec mach = {0, 0};
    expect(xl_answer_clock_resolution(4, &mach) == 0 && mach.tv_nsec == want,
           "the mach clock resolution is the timebase tick, rounded up to nanoseconds");

    struct timespec realtime = {0, 0};
    expect(xl_answer_clock_resolution(0, &realtime) == 0 && realtime.tv_nsec == 1000,
           "the realtime resolution is a microsecond, the precision of gettimeofday");
    expect(xl_answer_clock_resolution(4, NULL) == 0, "a NULL resolution is accepted");

    /* The per-clock split is Darwin's own answer on macOS (clock_getres, read for each id): these are the ids
     * whose answers the old fixed figure got wrong, so each one is checked against its own answer. */
    struct { int clock; long nanoseconds; } darwin[] = {{0, 1000}, {6, 1000}, {12, 1000}, {4, want}, {5, want}, {8, want}, {9, want}, {16, want}};
    for (unsigned i = 0; i < sizeof darwin / sizeof darwin[0]; i++) {
        struct timespec ts = {0, 0};
        char what[96];
        snprintf(what, sizeof what, "clock %d answers the resolution Darwin gives it", darwin[i].clock);
        expect(xl_answer_clock_resolution(darwin[i].clock, &ts) == 0 && ts.tv_nsec == darwin[i].nanoseconds, what);
    }

    expect(xl_answer_prepare_flags(0) == 0, "prepare_v3 accepts no flags");
    expect(xl_answer_prepare_flags(XL_PREPARE_PERSISTENT) == 0, "prepare_v3 accepts PERSISTENT, a hint");
    expect(xl_answer_prepare_flags(0x02) == -1, "prepare_v3 refuses NORMALIZE, which the older sqlite cannot honour");
    expect(xl_answer_prepare_flags(0x04) == -1, "prepare_v3 refuses NO_VTAB, which the older sqlite cannot honour");
    expect(xl_answer_prepare_flags(0x01 | 0x04) == -1, "prepare_v3 refuses PERSISTENT with NO_VTAB");
    expect(xl_answer_prepare_flags(0x80) == -1, "prepare_v3 refuses an unknown flag");

    if (fails) {
        return 1;
    }
    printf("ok: clocks answer with their resolution, unknown clocks are EINVAL, prepare_v3 refuses flags older sqlite cannot honour\n");
    return 0;
}
