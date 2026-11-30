#include "cadd.h"

#include <arm_neon.h>

int cadd(int left, int right) { return vaddvq_s32((int32x4_t){left, right, 0, 0}); }
