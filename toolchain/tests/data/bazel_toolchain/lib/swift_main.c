#include <stdint.h>

int32_t hello_length(void);

int main(void)
{
    return hello_length() > 0 ? 0 : 1;
}
