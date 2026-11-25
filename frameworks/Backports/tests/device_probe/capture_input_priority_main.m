#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

@interface RevenantFrameCounter : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@property int frames;
@property size_t width;
@property size_t height;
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
    }
}

@end

static void revenant_report(const char *what, RevenantFrameCounter *counter, AVCaptureSession *session)
{
    @synchronized (counter) {
        double span = counter.last - counter.first;
        printf("%s: frames=%d size=%zux%zu rate=%.1f preset=%s\n", what, counter.frames, counter.width, counter.height,
               counter.frames > 1 && span > 0 ? (counter.frames - 1) / span : 0, session.sessionPreset.UTF8String);
        counter.frames = 0;
    }
    fflush(stdout);
}

static CMVideoDimensions revenant_dimensions(AVCaptureDeviceFormat *format)
{
    CMVideoDimensions none = {0, 0};
    return [format respondsToSelector:@selector(formatDescription)] ? CMVideoFormatDescriptionGetDimensions(format.formatDescription) : none;
}

static AVCaptureDeviceFormat *revenant_describe_formats(AVCaptureDevice *camera)
{
    BOOL listed = [camera respondsToSelector:@selector(formats)];
    BOOL read = [camera respondsToSelector:@selector(activeFormat)];
    BOOL set = [camera respondsToSelector:@selector(setActiveFormat:)];
    printf("device answers: formats=%d activeFormat=%d setActiveFormat=%d\n", listed, read, set);
    if (!listed || !read || !set)
        return nil;
    AVCaptureDeviceFormat *wanted = nil;
    for (AVCaptureDeviceFormat *format in camera.formats) {
        NSString *photo = nil;
        @try {
            photo = [[format valueForKey:@"isPhotoFormat"] description];
        } @catch (NSException *exception) {
            photo = exception.name;
        }
        BOOL media = [format respondsToSelector:@selector(mediaType)];
        BOOL rated = [format respondsToSelector:@selector(videoSupportedFrameRateRanges)];
        FourCharCode kind = [format respondsToSelector:@selector(formatDescription)] ? CMFormatDescriptionGetMediaSubType(format.formatDescription) : 0;
        CMVideoDimensions size = revenant_dimensions(format);
        double rate = 0;
        for (AVFrameRateRange *range in rated ? format.videoSupportedFrameRateRanges : @[])
            rate = MAX(rate, range.maxFrameRate);
        printf("format: media=%s kind=%c%c%c%c size=%dx%d answersRates=%d maxRate=%.0f isPhotoFormat=%s\n",
               media ? format.mediaType.UTF8String : "no answer", (char)(kind >> 24), (char)(kind >> 16), (char)(kind >> 8), (char)kind,
               size.width, size.height, rated, rate, photo.UTF8String);
        if (size.width == 640 && size.height == 480 && kind == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
            wanted = format;
    }
    return wanted;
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
            AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:camera error:&error];
            if (!input || ![session canAddInput:input]) {
                printf("no input: %s\n", error.description.UTF8String ?: "the session refuses it");
                return 1;
            }
            [session addInput:input];
            RevenantFrameCounter *counter = [[RevenantFrameCounter alloc] init];
            AVCaptureVideoDataOutput *output = [[AVCaptureVideoDataOutput alloc] init];
            [output setSampleBufferDelegate:counter queue:dispatch_queue_create("revenant.probe", NULL)];
            [session addOutput:output];

            AVCaptureDeviceFormat *wanted = revenant_describe_formats(camera);
            if (wanted && [camera lockForConfiguration:&error]) {
                camera.activeFormat = wanted;
                [camera unlockForConfiguration];
                CMVideoDimensions chosen = revenant_dimensions(camera.activeFormat);
                printf("chosen before the start: active=%dx%d\n", chosen.width, chosen.height);
            }
            fflush(stdout);
            if (argc > 1 && !strcmp(argv[1], "formats"))
                return 0;

            [session startRunning];
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
            printf("running=%d interrupted=%d\n", session.isRunning, session.isInterrupted);
            revenant_report("one second", counter, session);
            if (wanted) {
                CMVideoDimensions after = revenant_dimensions(camera.activeFormat);
                printf("while running: active=%dx%d\n", after.width, after.height);
            }
            [session stopRunning];
        } @catch (NSException *exception) {
            printf("exception: %s: %s\n", exception.name.UTF8String, exception.reason.UTF8String);
            return 1;
        }
    }
    return 0;
}
