#include "RevenantInstalld.h"
#include <stdio.h>
#include <stdlib.h>

static void require(int value, const char *label)
{
    if (!value) {
        fprintf(stderr, "%s\n", label);
        exit(1);
    }
}

int main(void)
{
    const void *keys[] = {CFSTR("ProductVersion"), CFSTR("ProductBuildVersion")};
    const void *values[] = {CFSTR("6.1.3"), CFSTR("10B329")};
    CFDictionaryRef system = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 2,
                                                &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    require(system != NULL, "the system dictionary is created");

    CFDictionaryRef replaced = revenant_installd_version_dictionary(system, "26.2");
    require(replaced != NULL, "a system dictionary is replaced");
    require(CFEqual(CFDictionaryGetValue(replaced, CFSTR("ProductVersion")), CFSTR("26.2")),
            "the replaced dictionary answers the revenant version as ProductVersion");
    require(CFEqual(CFDictionaryGetValue(replaced, CFSTR("ProductBuildVersion")), CFSTR("10B329")),
            "the other keys are kept");
    require(CFEqual(CFDictionaryGetValue(system, CFSTR("ProductVersion")), CFSTR("6.1.3")),
            "the system dictionary is not changed");
    require(revenant_installd_version_dictionary(NULL, "26.2") == NULL, "no system dictionary gives none");
    require(revenant_installd_version_dictionary(system, NULL) == NULL, "no release gives none");

    CFRelease(replaced);
    CFRelease(system);
    return 0;
}
