#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include "../Release/RevenantRelease.h"

@implementation UIDevice (RevenantSystemVersion)

+ (void)load
{
    if (!revenant_process_uses_release())
        return;
    Method inherited = class_getInstanceMethod(self, @selector(systemVersion));
    IMP replacement = imp_implementationWithBlock(^NSString *(UIDevice *device) {
        return [NSString stringWithUTF8String:revenant_process_product()];
    });
    class_replaceMethod(self, @selector(systemVersion), replacement, method_getTypeEncoding(inherited));
}

@end
