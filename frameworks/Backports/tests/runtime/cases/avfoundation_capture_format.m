#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wunguarded-availability-new"

@interface AVCaptureDeviceFormat (RevenantCaseFormat)
- (instancetype)initWithDictionary:(NSDictionary *)dictionary mediaType:(NSString *)mediaType mediaSubType:(FourCharCode)subtype;
@end

static AVCaptureDeviceFormat *revenant_case_format(FourCharCode subtype, int width, int height)
{
    NSDictionary *dictionary = @{ @"Width" : @(width), @"Height" : @(height), @"MinFrameRate" : @1, @"MaxFrameRate" : @20 };
    return [[AVCaptureDeviceFormat alloc] initWithDictionary:dictionary mediaType:AVMediaTypeVideo mediaSubType:subtype];
}

static int revenant_photo_format(FourCharCode subtype, int width, int height)
{
    AVCaptureDeviceFormat *format = revenant_case_format(subtype, width, height);
    @try {
        return [[format valueForKey:@"isPhotoFormat"] boolValue];
    } @catch (NSException *exception) {
        return -1;
    }
}

@interface RevenantPresetObserver : NSObject
@property(nonatomic, strong) NSMutableArray *changes;
@end

@implementation RevenantPresetObserver

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    [self.changes addObject:change[NSKeyValueChangeNewKey] ?: @"nil"];
}

@end

static NSString *revenant_set_session_preset(AVCaptureSession *session, NSString *preset)
{
    @try {
        session.sessionPreset = preset;
    } @catch (NSException *exception) {
        return exception.reason;
    }
    return nil;
}

@interface RevenantCaseCamera : NSObject
@property(nonatomic, strong) AVCaptureDeviceFormat *activeFormat;
@property(nonatomic, copy) NSString *kind;
@end

@implementation RevenantCaseCamera

- (BOOL)hasMediaType:(NSString *)mediaType
{
    return [self.kind isEqualToString:mediaType];
}

@end

@interface RevenantCaseInput : AVCaptureDeviceInput
@property(nonatomic, strong) RevenantCaseCamera *camera;
@end

@implementation RevenantCaseInput

- (AVCaptureDevice *)device
{
    return (AVCaptureDevice *)self.camera;
}

@end

@interface RevenantCaseSession : AVCaptureSession
@property(nonatomic, strong) NSArray *caseInputs;
@end

@implementation RevenantCaseSession

- (NSArray *)inputs
{
    return self.caseInputs ?: @[];
}

- (void)removeInput:(AVCaptureInput *)input
{
    NSMutableArray *left = [self.inputs mutableCopy];
    [left removeObject:input];
    self.caseInputs = left;
    [super removeInput:input];
}

@end

static NSString *revenant_committed_preset(AVCaptureSession *session, RevenantCaseCamera *camera, FourCharCode subtype, int width, int height)
{
    camera.activeFormat = revenant_case_format(subtype, width, height);
    @try {
        [session beginConfiguration];
        [session commitConfiguration];
    } @catch (NSException *exception) {
        return exception.reason;
    }
    return session.sessionPreset;
}

static void revenant_chosen_format(BOOL flip)
{
    FourCharCode full = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
    FourCharCode video = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
    RevenantCaseCamera *camera = [[RevenantCaseCamera alloc] init];
    camera.kind = AVMediaTypeVideo;
    RevenantCaseInput *input = [RevenantCaseInput alloc];
    CFBridgingRetain(input);
    input.camera = camera;
    RevenantCaseSession *session = [[RevenantCaseSession alloc] init];
    session.caseInputs = @[ input ];
    session.sessionPreset = AVCaptureSessionPresetInputPriority;

    camera.activeFormat = revenant_case_format(full, 640, 480);
    [session startRunning];
    revenant_expect_string(@"a format chosen before the session starts is captured at its size", flip ? @"" : session.sessionPreset,
                           AVCaptureSessionPreset640x480);
    [session stopRunning];

    revenant_expect_string(@"one chosen later is taken at the next commit",
                           flip ? @"" : revenant_committed_preset(session, camera, video, 1280, 720), AVCaptureSessionPreset1280x720);
    NSString *sizes = [@[ revenant_committed_preset(session, camera, video, 352, 288), revenant_committed_preset(session, camera, video, 480, 360),
                          revenant_committed_preset(session, camera, video, 960, 540), revenant_committed_preset(session, camera, full, 1920, 1080) ]
        componentsJoinedByString:@" "];
    NSString *presets = [@[ AVCaptureSessionPreset352x288, AVCaptureSessionPresetMedium, AVCaptureSessionPresetiFrame960x540,
                            AVCaptureSessionPreset1920x1080 ] componentsJoinedByString:@" "];
    revenant_expect_string(@"every size a video preset captures has its preset", flip ? @"" : sizes, presets);
    revenant_expect_string(@"a size no video preset captures leaves the session at the best preset",
                           flip ? @"" : revenant_committed_preset(session, camera, video, 2592, 1936), AVCaptureSessionPresetHigh);

    revenant_committed_preset(session, camera, video, 640, 480);
    camera.kind = AVMediaTypeAudio;
    revenant_expect_string(@"a microphone's format chooses nothing",
                           flip ? @"" : revenant_committed_preset(session, camera, video, 1280, 720), AVCaptureSessionPresetHigh);
    camera.kind = AVMediaTypeVideo;
    revenant_committed_preset(session, camera, video, 640, 480);
    [session removeInput:input];
    revenant_expect_string(@"taking the camera away returns the session to the best preset, which the next camera takes",
                           flip ? @"" : session.sessionPreset, AVCaptureSessionPresetHigh);

    session.caseInputs = @[ input ];
    session.sessionPreset = AVCaptureSessionPresetLow;
    revenant_expect_string(@"a preset the application sets afterwards ends the choice",
                           flip ? @"" : revenant_committed_preset(session, camera, video, 640, 480), AVCaptureSessionPresetLow);
}

@interface RevenantCaseLens : NSObject
@property(nonatomic) AVCaptureDevicePosition position;
@property(nonatomic, strong) NSArray *formats;
@end

@implementation RevenantCaseLens
@end

static RevenantCaseLens *revenant_case_lens(AVCaptureDevicePosition position, NSArray *formats)
{
    RevenantCaseLens *lens = [[RevenantCaseLens alloc] init];
    lens.position = position;
    lens.formats = formats;
    return lens;
}

static void revenant_fields_of_view(BOOL flip)
{
    FourCharCode video = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
    NSArray *back = @[ revenant_case_format(video, 640, 480), revenant_case_format(video, 1280, 720), revenant_case_format(video, 1920, 1080),
                       revenant_case_format(video, 2592, 1936), revenant_case_format(video, 1024, 768), revenant_case_format(video, 352, 288) ];
    NSArray *front = @[ revenant_case_format(video, 640, 480), revenant_case_format(video, 352, 288), revenant_case_format(video, 1280, 720) ];
    NSArray *cameras = @[ revenant_case_lens(AVCaptureDevicePositionBack, back), revenant_case_lens(AVCaptureDevicePositionFront, front) ];

    Method listed = class_getClassMethod([AVCaptureDevice class], @selector(devicesWithMediaType:));
    IMP system = method_setImplementation(listed, imp_implementationWithBlock(^NSArray *(id receiver, NSString *kind) {
        return [kind isEqualToString:AVMediaTypeVideo] ? cameras : @[];
    }));
    float angles[9];
    NSUInteger n = 0;
    for (AVCaptureDeviceFormat *format in [back arrayByAddingObjectsFromArray:front])
        angles[n++] = format.videoFieldOfView;
    method_setImplementation(listed, system);

    revenant_expect_real(@"a 4:3 format of the back camera sees the whole width of its sensor", angles[0], flip ? 0 : 56.19, 0.01);
    revenant_expect_real(@"a 16:9 format sees the measured part of it", angles[1], flip ? 0 : 49.22, 0.01);
    revenant_expect_real(@"so does the largest one", angles[2], flip ? 0 : 49.22, 0.01);
    revenant_expect_real(@"the size no preset takes is read as 4:3 of the whole width", angles[3], flip ? 0 : 56.19, 0.01);
    revenant_expect_real(@"a size that camera was not measured with is unknown", angles[4], flip ? 56.19 : 0, 0.01);
    revenant_expect_real(@"each camera answers for its own sizes: the back one has no 352x288", angles[5], flip ? 52.41 : 0, 0.01);
    revenant_expect_real(@"a 4:3 format of the front camera", angles[6], flip ? 0 : 56.19, 0.01);
    revenant_expect_real(@"its 352x288 is cut at the sides", angles[7], flip ? 0 : 52.41, 0.01);
    revenant_expect_real(@"and it has no 1280x720", angles[8], flip ? 49.22 : 0, 0.01);
}

REVENANT_CASE(avfoundation_capture_format)
{
    BOOL flip = (BOOL)negative;
    AVCaptureSession *session = [[AVCaptureSession alloc] init];
    session.sessionPreset = AVCaptureSessionPresetLow;
    RevenantPresetObserver *observer = [[RevenantPresetObserver alloc] init];
    observer.changes = [NSMutableArray array];
    [session addObserver:observer forKeyPath:@"sessionPreset" options:NSKeyValueObservingOptionNew context:NULL];

    BOOL can = [session canSetSessionPreset:AVCaptureSessionPresetInputPriority];
    NSString *raised = revenant_set_session_preset(session, AVCaptureSessionPresetInputPriority);
    revenant_expect_true(@"a session takes the preset an application sets before it chooses a format of its own", (!raised) != flip,
                         raised ?: @"nothing raised");
    revenant_expect_true(@"it says it can take that preset", can != flip, [NSString stringWithFormat:@"can %d", can]);
    revenant_expect_string(@"the session is then at the system's best preset, which its own code knows", flip ? @"" : session.sessionPreset,
                           AVCaptureSessionPresetHigh);
    revenant_expect_true(@"an observer of the preset hears of it once, with that value",
                         [observer.changes isEqualToArray:@[ AVCaptureSessionPresetHigh ]] != flip, observer.changes.description);

    NSString *refused = revenant_set_session_preset(session, @"revenant.no.such.preset");
    revenant_expect_true(@"a preset the system refuses is still refused", (refused != nil) != flip, refused ?: @"nothing raised");
    revenant_expect_string(@"and the session stays at the one it had", flip ? @"" : session.sessionPreset, AVCaptureSessionPresetHigh);

    AVCaptureVideoDataOutput *output = [[AVCaptureVideoDataOutput alloc] init];
    NSString *failed = nil;
    @try {
        [session beginConfiguration];
        [session addOutput:output];
        [session commitConfiguration];
        [session startRunning];
        [session stopRunning];
    } @catch (NSException *exception) {
        failed = exception.reason;
    }
    revenant_expect_true(@"a session set that way is configured, started and stopped", (!failed) != flip, failed ?: @"nothing raised");

    raised = revenant_set_session_preset(session, AVCaptureSessionPresetLow);
    revenant_expect_true(@"the session takes a preset of the system's afterwards", (!raised) != flip, raised ?: @"nothing raised");
    revenant_expect_string(@"which reads back", flip ? @"" : session.sessionPreset, AVCaptureSessionPresetLow);
    [session removeObserver:observer forKeyPath:@"sessionPreset"];

    FourCharCode full = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
    FourCharCode video = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
    NSString *photo = [NSString stringWithFormat:@"%d %d", revenant_photo_format(full, 3264, 2448), revenant_photo_format(full, 2048, 1536)];
    revenant_expect_string(@"the two formats only the photo preset takes are photo formats", flip ? @"" : photo, @"1 1");
    NSString *others = [NSString stringWithFormat:@"%d %d %d %d %d", revenant_photo_format(video, 3264, 2448), revenant_photo_format(video, 2048, 1536),
                                                  revenant_photo_format(full, 2592, 1936), revenant_photo_format(full, 640, 480),
                                                  revenant_photo_format(video, 1920, 1080)];
    revenant_expect_string(@"no other format is one", flip ? @"" : others, @"0 0 0 0 0");

    AVCaptureDeviceFormat *format = [AVCaptureDeviceFormat alloc];
    CFBridgingRetain(format);
    float angle = format.videoFieldOfView;
    revenant_expect_real(@"a format no camera lists says its field of view is unknown, which the SDK writes as 0", angle, flip ? 60 : 0, 0.001);

    revenant_chosen_format(flip);
    revenant_fields_of_view(flip);
}
