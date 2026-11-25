#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

@interface RevenantFrameCounter : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@property int frames;
@property size_t width;
@property size_t height;
@property OSType kind;
@property double first;
@property double last;
@end

@implementation RevenantFrameCounter

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)buffer fromConnection:(AVCaptureConnection *)connection
{
    CVImageBufferRef image = CMSampleBufferGetImageBuffer(buffer);
    double time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(buffer));
    @synchronized (self) {
        if (!self.frames)
            self.first = time;
        self.last = time;
        self.frames += 1;
        self.width = CVPixelBufferGetWidth(image);
        self.height = CVPixelBufferGetHeight(image);
        self.kind = CVPixelBufferGetPixelFormatType(image);
    }
}

@end

static const char *revenant_name(AVCaptureDeviceFormat *format)
{
    if (!format)
        return "nil";
    FourCharCode kind = CMFormatDescriptionGetMediaSubType(format.formatDescription);
    CMVideoDimensions size = CMVideoFormatDescriptionGetDimensions(format.formatDescription);
    return [NSString stringWithFormat:@"%c%c%c%c %dx%d", (char)(kind >> 24), (char)(kind >> 16), (char)(kind >> 8), (char)kind, size.width, size.height]
        .UTF8String;
}

static void revenant_report(const char *what, RevenantFrameCounter *counter, AVCaptureSession *session, AVCaptureDevice *camera)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
    @synchronized (counter) {
        double span = counter.last - counter.first;
        printf("%s: running=%d interrupted=%d preset=%s active=%s frames=%d size=%zux%zu buffer=%c%c%c%c rate=%.1f\n", what, session.isRunning,
               session.isInterrupted, session.sessionPreset.UTF8String, revenant_name(camera.activeFormat), counter.frames, counter.width,
               counter.height, (char)(counter.kind >> 24), (char)(counter.kind >> 16), (char)(counter.kind >> 8), (char)counter.kind,
               counter.frames > 1 && span > 0 ? (counter.frames - 1) / span : 0);
        counter.frames = 0;
    }
    fflush(stdout);
}

static CMVideoDimensions revenant_dimensions(
AVCaptureDeviceFormat *format)
{
    CMVideoDimensions none = {0, 0};
    return [format respondsToSelector:@selector(formatDescription)] ? CMVideoFormatDescriptionGetDimensions(format.formatDescription) : none;
}

static void revenant_describe_formats(AVCaptureDevice *camera)
{
    for (AVCaptureDeviceFormat *format in camera.formats) {
        NSString *photo = nil;
        @try {
            photo = [[format valueForKey:@"isPhotoFormat"] description];
        } @catch (NSException *exception) {
            photo = exception.name;
        }
        double rate = 0;
        for (AVFrameRateRange *range in format.videoSupportedFrameRateRanges)
            rate = MAX(rate, range.maxFrameRate);
        printf("format: %s maxRate=%.0f isPhotoFormat=%s videoFieldOfView=%.2f\n", revenant_name(format), rate, photo.UTF8String,
               format.videoFieldOfView);
    }
}

static AVCaptureDeviceFormat *revenant_format(AVCaptureDevice *camera, FourCharCode kind, int width, int height)
{
    for (AVCaptureDeviceFormat *format in camera.formats) {
        CMVideoDimensions size = revenant_dimensions(format);
        if (CMFormatDescriptionGetMediaSubType(format.formatDescription) == kind && size.width == width && size.height == height)
            return format;
    }
    return nil;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        AVCaptureDevice *camera = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
        if (!camera) {
            printf("no camera\n");
            return 1;
        }
        @try {
            NSError *error = nil;
            AVCaptureSession *session = [[AVCaptureSession alloc] init];
            NSString *priority = @"AVCaptureSessionPresetInputPriority";
            printf("canSetSessionPreset=%d", [session canSetSessionPreset:priority]);
            session.sessionPreset = priority;
            printf(" preset=%s\n", session.sessionPreset.UTF8String);
            RevenantFrameCounter *counter = [[RevenantFrameCounter alloc] init];
            AVCaptureVideoDataOutput *output = [[AVCaptureVideoDataOutput alloc] init];
            [output setSampleBufferDelegate:counter queue:dispatch_queue_create("revenant.probe", NULL)];
            [session addOutput:output];
            for (AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo]) {
                printf("camera position %d\n", (int)device.position);
                revenant_describe_formats(device);
            }
            fflush(stdout);
            if (argc > 1 && !strcmp(argv[1], "formats"))
                return 0;

            AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:camera error:&error];
            if (!input || ![camera lockForConfiguration:&error]) {
                printf("no input: %s\n", error.description.UTF8String);
                return 1;
            }
            [session beginConfiguration];
            [session addInput:input];
            [session commitConfiguration];
            camera.activeFormat = revenant_format(camera, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, 640, 480);
            printf("chosen before the start: %s\n", revenant_name(camera.activeFormat));
            [session startRunning];
            [camera unlockForConfiguration];
            revenant_report("started with 420f 640x480 chosen", counter, session, camera);

            [session beginConfiguration];
            session.sessionPreset = priority;
            [camera lockForConfiguration:&error];
            camera.activeFormat = revenant_format(camera, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, 1280, 720);
            [camera unlockForConfiguration];
            [session commitConfiguration];
            revenant_report("420v 1280x720 chosen while running", counter, session, camera);
            [session stopRunning];

            [session removeInput:input];
            for (AVCaptureDevice *other in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo]) {
                if (other.position != AVCaptureDevicePositionFront)
                    continue;
                AVCaptureDeviceInput *front = [AVCaptureDeviceInput deviceInputWithDevice:other error:&error];
                printf("after the camera is taken away: preset=%s, the front camera can be added: %d\n", session.sessionPreset.UTF8String,
                       [session canAddInput:front]);
            }
        } @catch (NSException *exception) {
            printf("exception: %s: %s\n", exception.name.UTF8String, exception.reason.UTF8String);
            return 1;
        }
    }
    return 0;
}
