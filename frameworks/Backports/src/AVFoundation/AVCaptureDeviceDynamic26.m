#import "RevenantAVCaptureDeviceDynamic26.h"

@implementation AVCaptureDevice (RevenantCaptureDeviceDynamic26)

- (AVCaptureAspectRatio)dynamicAspectRatio
{
    return nil;
}

- (CMVideoDimensions)dynamicDimensions
{
    CMVideoDimensions dimensions;
    dimensions.width = 0;
    dimensions.height = 0;
    return dimensions;
}

- (void)setDynamicAspectRatio:(AVCaptureAspectRatio)dynamicAspectRatio
            completionHandler:(void (^)(CMTime syncTime, NSError *error))handler API_AVAILABLE(ios(26.0))
{
    [NSException raise:NSInvalidArgumentException
                format:@"*** -[AVCaptureDevice %@] Dynamic Aspect Ratio not supported by this device",
                       NSStringFromSelector(_cmd)];
}

- (void)setCameraLensSmudgeDetectionEnabled:(BOOL)cameraLensSmudgeDetectionEnabled
                           detectionInterval:(CMTime)detectionInterval API_AVAILABLE(ios(26.0))
{
    [NSException raise:NSInvalidArgumentException
                format:@"*** -[AVCaptureDevice %@] Not supported - use"
                       @" -activeFormat.isCameraLensSmudgeDetectionSupported",
                       NSStringFromSelector(_cmd)];
}

- (BOOL)isCameraLensSmudgeDetectionEnabled
{
    return NO;
}

- (CMTime)cameraLensSmudgeDetectionInterval
{
    return kCMTimeInvalid;
}

- (AVCaptureCameraLensSmudgeDetectionStatus)cameraLensSmudgeDetectionStatus
{
    return AVCaptureCameraLensSmudgeDetectionStatusDisabled;
}

@end

@implementation AVCaptureDeviceFormat (RevenantCaptureDeviceFormatDynamic26)

- (BOOL)isCameraLensSmudgeDetectionSupported
{
    return NO;
}

- (float)defaultSimulatedAperture
{
    return 0.0f;
}

- (float)minSimulatedAperture
{
    return 0.0f;
}

- (float)maxSimulatedAperture
{
    return 0.0f;
}

- (NSArray<AVCaptureAspectRatio> *)supportedDynamicAspectRatios
{
    return [NSArray array];
}

@end

@implementation AVCaptureDeviceInput (RevenantCaptureDeviceInputDynamic26)

- (float)simulatedAperture
{
    return 0.0f;
}

- (void)setSimulatedAperture:(float)simulatedAperture API_AVAILABLE(ios(26.0))
{
    [NSException raise:NSInvalidArgumentException
                format:@"*** -[AVCaptureDeviceInput %@] Not supported - the source device must have an"
                       @" activeFormat.minSimulatedAperture greater than 0.",
                       NSStringFromSelector(_cmd)];
}

@end
