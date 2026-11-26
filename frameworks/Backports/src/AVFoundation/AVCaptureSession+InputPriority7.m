#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <dlfcn.h>
#import <objc/runtime.h>

static BOOL (*revenant_system_can_set_preset)(AVCaptureSession *, SEL, NSString *);
static void (*revenant_system_set_preset)(AVCaptureSession *, SEL, NSString *);
static void (*revenant_system_start_running)(AVCaptureSession *, SEL);
static void (*revenant_system_commit_configuration)(AVCaptureSession *, SEL);
static void (*revenant_system_remove_input)(AVCaptureSession *, SEL, AVCaptureInput *);

static void (*revenant_system_dealloc)(__unsafe_unretained AVCaptureSession *, SEL);

static const char revenant_input_priority_key;

static const struct {
    int32_t width;
    int32_t height;
    NSString *const *preset;
} revenant_video_presets[] = {
    {352, 288, &AVCaptureSessionPreset352x288},
    {480, 360, &AVCaptureSessionPresetMedium},
    {640, 480, &AVCaptureSessionPreset640x480},
    {960, 540, &AVCaptureSessionPresetiFrame960x540},
    {1280, 720, &AVCaptureSessionPreset1280x720},
    {1920, 1080, &AVCaptureSessionPreset1920x1080},
};

static BOOL revenant_has_input_priority(AVCaptureSession *session)
{
    return objc_getAssociatedObject(session, &revenant_input_priority_key) != nil;
}

static void revenant_set_input_priority(AVCaptureSession *session, BOOL priority)
{
    objc_setAssociatedObject(session, &revenant_input_priority_key, priority ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static NSString *revenant_preset_of_format(AVCaptureDeviceFormat *format)
{
    if (!format)
        return nil;
    CMVideoDimensions size = CMVideoFormatDescriptionGetDimensions(format.formatDescription);
    for (size_t i = 0; i < sizeof(revenant_video_presets) / sizeof(revenant_video_presets[0]); i++)
        if (revenant_video_presets[i].width == size.width && revenant_video_presets[i].height == size.height)
            return *revenant_video_presets[i].preset;
    return nil;
}

static NSString *revenant_preset_of_camera(AVCaptureSession *session)
{
    for (AVCaptureInput *input in session.inputs) {
        if (![input isKindOfClass:[AVCaptureDeviceInput class]])
            continue;
        AVCaptureDevice *device = ((AVCaptureDeviceInput *)input).device;
        if (![device hasMediaType:AVMediaTypeVideo])
            continue;
        NSString *preset = revenant_preset_of_format(device.activeFormat);
        return preset && [session canSetSessionPreset:preset] ? preset : AVCaptureSessionPresetHigh;
    }
    return AVCaptureSessionPresetHigh;
}

static void revenant_follow_format(AVCaptureSession *session)
{
    if (!revenant_has_input_priority(session))
        return;
    NSString *preset = revenant_preset_of_camera(session);
    if ([session.sessionPreset isEqualToString:preset])
        return;
    revenant_set_input_priority(session, NO);
    session.sessionPreset = preset;
    revenant_set_input_priority(session, YES);
}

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
    revenant_set_input_priority(self, [preset isEqualToString:@"AVCaptureSessionPresetInputPriority"]);
}

static void revenant_start_running(AVCaptureSession *self, SEL _cmd)
{
    revenant_follow_format(self);
    revenant_system_start_running(self, _cmd);
}

static void revenant_commit_configuration(AVCaptureSession *self, SEL _cmd)
{
    revenant_follow_format(self);
    revenant_system_commit_configuration(self, _cmd);
}

static void revenant_remove_input(AVCaptureSession *self, SEL _cmd, AVCaptureInput *input)
{
    revenant_system_remove_input(self, _cmd, input);
    revenant_follow_format(self);
}

static void revenant_dealloc(__unsafe_unretained AVCaptureSession *self, SEL _cmd)
{
    objc_setAssociatedObject(self, &revenant_input_priority_key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    revenant_system_dealloc(self, _cmd);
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
    revenant_system_start_running = (void *)revenant_replace(@selector(startRunning), (IMP)revenant_start_running);
    revenant_system_commit_configuration = (void *)revenant_replace(@selector(commitConfiguration), (IMP)revenant_commit_configuration);
    revenant_system_remove_input = (void *)revenant_replace(@selector(removeInput:), (IMP)revenant_remove_input);
    revenant_system_dealloc = (void *)revenant_replace(NSSelectorFromString(@"dealloc"), (IMP)revenant_dealloc);
}

@end
