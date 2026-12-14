#include "../revenant_impl.h"
#include <Availability.h>
#include <stddef.h>

#if __IPHONE_OS_VERSION_MIN_REQUIRED < 70000

// Below iOS 7 the system has no memset_s: apple-compat ships the shim (toolchain/modules/revenant/apple/compat.lua).
#include <revenant/memset_s.h>

__attribute__((visibility("default"))) int BACKPORT_IMPL(memset_s)(void *bytes, size_t capacity, int value, size_t count)
{
    return revenant_memset_s(bytes, capacity, value, count);
}

#else

// From iOS 7 on the system provides memset_s, so the backport forwards to it.
extern int memset_s(void *bytes, size_t capacity, int value, size_t count);

__attribute__((visibility("default"))) int BACKPORT_IMPL(memset_s)(void *bytes, size_t capacity, int value, size_t count)
{
    return memset_s(bytes, capacity, value, count);
}

#endif
