#import <AVFoundation/AVFoundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>

static BOOL (*revenant_system_can_set_preset)(AVCaptureSession *, SEL, NSString *);
static void (*revenant_system_set_preset)(AVCaptureSession *, SEL, NSString *);

static NSString *revenant_system_preset_for(NSString *preset)
{
    return [preset isEqualToString:@"AVCaptureSessionPresetInputPriority"] ? AVCaptureSessionPresetHigh : preset;
}

static BOOL revenant_can_set_preset(AVCaptureSession *self, SEL _cmd, NSString *preset)
{
    return revenant_system_can_set_preset(self, _cmd, revenant_system_preset_for(preset));
}

static void revenant_set_preset(AVCaptureSession *self, SEL _cmd, NSString *preset)
{
    revenant_system_set_preset(self, _cmd, revenant_system_preset_for(preset));
}

static IMP revenant_replace(SEL selector, IMP replacement)
{
    Method method = class_getInstanceMethod([AVCaptureSession class], selector);
    return method_setImplementation(method, replacement);
}

@interface RevenantInputPriorityInstaller : NSObject
@end

@implementation RevenantInputPriorityInstaller

+ (void)load
{
    void *system = dlopen("/System/Library/Frameworks/AVFoundation.framework/AVFoundation", RTLD_NOLOAD);
    if (!system || dlsym(system, "AVCaptureSessionPresetInputPriority"))
        return;
    revenant_system_can_set_preset = (void *)revenant_replace(@selector(canSetSessionPreset:), (IMP)revenant_can_set_preset);
    revenant_system_set_preset = (void *)revenant_replace(@selector(setSessionPreset:), (IMP)revenant_set_preset);
}

@end
