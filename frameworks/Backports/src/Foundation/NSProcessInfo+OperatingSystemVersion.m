#import <Foundation/Foundation.h>
#include "../Release/RevenantRelease.h"

static NSOperatingSystemVersion revenant_current_version(void)
{
    uint32_t encoded = revenant_process_version();
    NSOperatingSystemVersion version = {(encoded >> 16) & 0xffff, (encoded >> 8) & 0xff, encoded & 0xff};
    return version;
}

@implementation NSProcessInfo (RevenantOperatingSystemVersion)

- (NSOperatingSystemVersion)operatingSystemVersion
{
    return revenant_current_version();
}

- (NSString *)operatingSystemVersionString
{
    return [NSString stringWithFormat:@"Version %s (Build %s)", revenant_process_product(), revenant_process_build()];
}

- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)version
{
    uint32_t required = revenant_encode_version((unsigned)version.majorVersion, (unsigned)version.minorVersion, (unsigned)version.patchVersion);
    return revenant_process_version() >= required;
}

@end
