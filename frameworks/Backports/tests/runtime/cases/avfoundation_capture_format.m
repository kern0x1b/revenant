#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>

#pragma clang diagnostic ignored "-Wunguarded-availability-new"

@interface AVCaptureDeviceFormat (RevenantCaseFormat)
- (instancetype)initWithDictionary:(NSDictionary *)dictionary mediaType:(NSString *)mediaType mediaSubType:(FourCharCode)subtype;
@end

static int revenant_photo_format(FourCharCode subtype, int width, int height)
{
    NSDictionary *dictionary = @{ @"Width" : @(width), @"Height" : @(height), @"MinFrameRate" : @1, @"MaxFrameRate" : @20 };
    AVCaptureDeviceFormat *format = [[AVCaptureDeviceFormat alloc] initWithDictionary:dictionary mediaType:AVMediaTypeVideo mediaSubType:subtype];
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
    revenant_expect_real(@"a format of iOS 6 says its field of view is unknown, which the SDK writes as 0", angle, flip ? 60 : 0, 0.001);
}
