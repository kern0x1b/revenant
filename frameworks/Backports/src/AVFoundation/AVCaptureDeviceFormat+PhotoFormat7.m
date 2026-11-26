#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation AVCaptureDeviceFormat (RevenantPhotoFormat)

- (BOOL)isPhotoFormat
{
    CMFormatDescriptionRef description = self.formatDescription;
    CMVideoDimensions size = CMVideoFormatDescriptionGetDimensions(description);
    return CMFormatDescriptionGetMediaSubType(description) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange &&
           ((size.width == 3264 && size.height == 2448) || (size.width == 2048 && size.height == 1536));
}

@end
