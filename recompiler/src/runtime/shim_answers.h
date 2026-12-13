#ifndef XL_SHIM_ANSWERS_H
#define XL_SHIM_ANSWERS_H

#include <time.h>

#ifdef __cplusplus
extern "C" {
#endif

/* sqlite3_prepare_v3 flags. Only PERSISTENT is a hint that the older sqlite in the firmware can
 * take and ignore; the others change what the statement means or how it is prepared, so refuse them. */
#define XL_PREPARE_PERSISTENT 0x01u

/* Resolution of a clock the guest asks for, in the form clock_getres returns it: 0 on success, -1 with errno
 * set to EINVAL for an unknown clock. The resolution is what the clock's source can tell apart: the mach
 * clocks (4, 5, 6, 8, 9) tick at the mach timebase, and the realtime and CPU clocks (0, 12, 16) come from
 * gettimeofday and getrusage, which count microseconds. */
int xl_answer_clock_resolution(int clock_id, struct timespec *resolution);

/* 0 when sqlite3_prepare_v3 can honour these flags with an older sqlite, -1 when it must refuse them. */
int xl_answer_prepare_flags(unsigned int flags);

#ifdef __cplusplus
}
#endif

#endif
