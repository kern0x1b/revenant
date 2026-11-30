#include "lib/counter.h"

static __thread int counter;

int counter_next(void)
{
    return ++counter;
}
