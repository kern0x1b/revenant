#include "RevenantInstalld.h"

CFDictionaryRef revenant_installd_version_dictionary(CFDictionaryRef system, const char *release)
{
    if (!system || !release)
        return NULL;
    CFMutableDictionaryRef copy = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, system);
    if (!copy)
        return NULL;
    CFStringRef product = CFStringCreateWithCString(kCFAllocatorDefault, release, kCFStringEncodingUTF8);
    if (!product) {
        CFRelease(copy);
        return NULL;
    }
    CFDictionarySetValue(copy, CFSTR("ProductVersion"), product);
    CFRelease(product);
    return copy;
}
