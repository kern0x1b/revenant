#include "../revenant_impl.h"
#include "../Release/RevenantRelease.h"
#include <TargetConditionals.h>

#define REVENANT_LIBSYSTEM_EXPORT __attribute__((visibility("default")))

#if TARGET_OS_OSX
#define REVENANT_AVAILABILITY_PLATFORM 1
#elif TARGET_OS_IOS
#define REVENANT_AVAILABILITY_PLATFORM 2
#elif TARGET_OS_TV
#define REVENANT_AVAILABILITY_PLATFORM 3
#elif TARGET_OS_WATCH
#define REVENANT_AVAILABILITY_PLATFORM 4
#elif defined(TARGET_OS_VISION) && TARGET_OS_VISION
#define REVENANT_AVAILABILITY_PLATFORM 11
#else
#define REVENANT_AVAILABILITY_PLATFORM 0
#endif

struct revenant_build_version {
    uint32_t platform;
    uint32_t version;
};

REVENANT_LIBSYSTEM_EXPORT int BACKPORT_IMPL(_availability_version_check)(unsigned count, const struct revenant_build_version versions[])
{
    if (count == 0) {
        return 1;
    }
    uint32_t release = revenant_process_version();
    for (unsigned index = 0; index < count; index++) {
        if (versions[index].platform != REVENANT_AVAILABILITY_PLATFORM) {
            continue;
        }
        return release >= versions[index].version;
    }
    return 1;
}
