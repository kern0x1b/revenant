#include "lib/counter.h"

int main(void)
{
    return counter_next() == 1 ? 0 : 1;
}
