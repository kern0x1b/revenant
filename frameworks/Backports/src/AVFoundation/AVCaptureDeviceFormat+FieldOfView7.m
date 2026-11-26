#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <math.h>
#import <sys/sysctl.h>

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

static const double revenant_full_width_millimetres = 3264 * 0.0014;
static const double revenant_focal_length_millimetres = 4.28;

static const struct {
    AVCaptureDevicePosition position;
    int32_t width;
    int32_t height;
    double part_of_full_width;
} revenant_measured_formats[] = {
    {AVCaptureDevicePositionBack, 480, 360, 1},
    {AVCaptureDevicePositionBack, 640, 480, 1},
    {AVCaptureDevicePositionBack, 960, 540, 0.858},
    {AVCaptureDevicePositionBack, 1280, 720, 0.858},
    {AVCaptureDevicePositionBack, 1920, 1080, 0.858},
    {AVCaptureDevicePositionBack, 2048, 1536, 1},
    {AVCaptureDevicePositionBack, 2592, 1936, 1},
    {AVCaptureDevicePositionBack, 3264, 2448, 1},
    {AVCaptureDevicePositionFront, 320, 240, 1},
    {AVCaptureDevicePositionFront, 352, 288, 0.922},
    {AVCaptureDevicePositionFront, 480, 360, 1},
    {AVCaptureDevicePositionFront, 640, 480, 1},
};

static BOOL revenant_is_measured_model(void)
{
    char machine[32] = {0};
    size_t size = sizeof(machine) - 1;
    return sysctlbyname("hw.machine", machine, &size, NULL, 0) == 0 && strcmp(machine, "iPhone4,1") == 0;
}

static AVCaptureDevicePosition revenant_camera_of_format(AVCaptureDeviceFormat *format)
{
    for (AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo])
        if ([device.formats indexOfObjectIdenticalTo:format] != NSNotFound)
            return device.position;
    return AVCaptureDevicePositionUnspecified;
}

@implementation AVCaptureDeviceFormat (RevenantFieldOfView)

- (float)videoFieldOfView
{
    AVCaptureDevicePosition position = revenant_is_measured_model() ? revenant_camera_of_format(self) : AVCaptureDevicePositionUnspecified;
    if (position == AVCaptureDevicePositionUnspecified)
        return 0;
    CMVideoDimensions size = CMVideoFormatDescriptionGetDimensions(self.formatDescription);
    for (size_t i = 0; i < sizeof(revenant_measured_formats) / sizeof(revenant_measured_formats[0]); i++) {
        if (revenant_measured_formats[i].position != position || revenant_measured_formats[i].width != size.width ||
            revenant_measured_formats[i].height != size.height)
            continue;
        double half = revenant_full_width_millimetres * revenant_measured_formats[i].part_of_full_width / (2 * revenant_focal_length_millimetres);
        return (float)(2 * atan(half) * 180 / M_PI);
    }
    return 0;
}

@end
