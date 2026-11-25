#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <ImageIO/ImageIO.h>
#import <math.h>

typedef struct {
    uint8_t *luma;
    int width;
    int height;
} RevenantImage;

@interface RevenantLastFrame : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@property int frames;
@property RevenantImage image;
@property(strong) NSDictionary *exif;
@end

@implementation RevenantLastFrame

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)buffer fromConnection:(AVCaptureConnection *)connection
{
    CVImageBufferRef pixels = CMSampleBufferGetImageBuffer(buffer);
    CFTypeRef exif = CMGetAttachment(buffer, kCGImagePropertyExifDictionary, NULL);
    CVPixelBufferLockBaseAddress(pixels, 1);
    @synchronized (self) {
        RevenantImage image = self.image;
        int width = (int)CVPixelBufferGetWidthOfPlane(pixels, 0);
        int height = (int)CVPixelBufferGetHeightOfPlane(pixels, 0);
        size_t row = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0);
        const uint8_t *base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0);
        if (image.width != width || image.height != height) {
            free(image.luma);
            image = (RevenantImage){malloc((size_t)width * height), width, height};
        }
        for (int y = 0; y < height; y++)
            memcpy(image.luma + (size_t)y * width, base + y * row, width);
        self.image = image;
        self.frames += 1;
        if (exif)
            self.exif = [(__bridge NSDictionary *)exif copy];
    }
    CVPixelBufferUnlockBaseAddress(pixels, 1);
}

@end

#define REVENANT_ACROSS 40
#define REVENANT_DOWN 24
#define REVENANT_POINTS (REVENANT_ACROSS * REVENANT_DOWN)

static float revenant_sample(RevenantImage image, float x, float y)
{
    int left = (int)x, top = (int)y;
    float fx = x - left, fy = y - top;
    const uint8_t *at = image.luma + (size_t)top * image.width + left;
    return (at[0] * (1 - fx) + at[1] * fx) * (1 - fy) + (at[image.width] * (1 - fx) + at[image.width + 1] * fx) * fy;
}

static float revenant_correlation(RevenantImage whole, const float *part, const float *u, const float *v, float scale, float dx, float dy)
{
    float values[REVENANT_POINTS];
    float mean = 0;
    for (int i = 0; i < REVENANT_POINTS; i++) {
        float x = whole.width / 2.0f + u[i] * scale + dx;
        float y = whole.height / 2.0f + v[i] * scale + dy;
        if (x < 0 || y < 0 || x >= whole.width - 1 || y >= whole.height - 1)
            return -2;
        values[i] = revenant_sample(whole, x, y);
        mean += values[i];
    }
    mean /= REVENANT_POINTS;
    float product = 0, left = 0, right = 0;
    for (int i = 0; i < REVENANT_POINTS; i++) {
        float a = values[i] - mean;
        product += a * part[i];
        left += a * a;
        right += part[i] * part[i];
    }
    return left > 0 && right > 0 ? product / sqrtf(left * right) : -2;
}

static void revenant_compare(const char *what, RevenantImage whole, RevenantImage part)
{
    float values[REVENANT_POINTS], u[REVENANT_POINTS], v[REVENANT_POINTS];
    float mean = 0;
    for (int row = 0; row < REVENANT_DOWN; row++) {
        for (int column = 0; column < REVENANT_ACROSS; column++) {
            int i = row * REVENANT_ACROSS + column;
            float x = part.width * (0.08f + 0.84f * column / (REVENANT_ACROSS - 1));
            float y = part.height * (0.08f + 0.84f * row / (REVENANT_DOWN - 1));
            int radius = part.width / 200;
            float sum = 0;
            int taken = 0;
            for (int j = -radius; j <= radius; j++)
                for (int k = -radius; k <= radius; k++, taken++)
                    sum += part.luma[((int)y + j) * (size_t)part.width + (int)x + k];
            values[i] = sum / taken;
            u[i] = (x - part.width / 2.0f) / part.width;
            v[i] = (y - part.height / 2.0f) / part.width;
            mean += values[i];
        }
    }
    mean /= REVENANT_POINTS;
    float spread = 0;
    for (int i = 0; i < REVENANT_POINTS; i++) {
        values[i] -= mean;
        spread += values[i] * values[i];
    }

    float best = -2, fraction = 0, bx = 0, by = 0;
    for (float c = 0.70f; c <= 1.1001f; c += 0.005f)
        for (int dx = -18; dx <= 18; dx += 3)
            for (int dy = -18; dy <= 18; dy += 3) {
                float found = revenant_correlation(whole, values, u, v, c * whole.width, dx, dy);
                if (found > best)
                    best = found, fraction = c, bx = dx, by = dy;
            }
    float coarse = fraction, cx = bx, cy = by;
    for (float c = coarse - 0.006f; c <= coarse + 0.0061f; c += 0.001f)
        for (float dx = cx - 3; dx <= cx + 3; dx += 0.5f)
            for (float dy = cy - 3; dy <= cy + 3; dy += 0.5f) {
                float found = revenant_correlation(whole, values, u, v, c * whole.width, dx, dy);
                if (found > best)
                    best = found, fraction = c, bx = dx, by = dy;
            }
    printf("%s: %dx%d in %dx%d: width fraction=%.3f factor=%.3f correlation=%.3f shift=%.1f,%.1f contrast=%.1f\n", what, part.width, part.height,
           whole.width, whole.height, fraction, fraction > 0 ? 1 / fraction : 0, best, bx, by, sqrtf(spread / REVENANT_POINTS));
    fflush(stdout);
}

static RevenantImage revenant_take(AVCaptureSession *session, RevenantLastFrame *last, NSString *preset, const char *camera, double seconds)
{
    RevenantImage image = {NULL, 0, 0};
    if (![session canSetSessionPreset:preset])
        return image;
    session.sessionPreset = preset;
    @synchronized (last) {
        last.frames = 0;
        last.exif = nil;
    }
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
    @synchronized (last) {
        RevenantImage taken = last.image;
        if (last.frames && taken.luma) {
            image = (RevenantImage){malloc((size_t)taken.width * taken.height), taken.width, taken.height};
            memcpy(image.luma, taken.luma, (size_t)taken.width * taken.height);
        }
        printf("%s %s: %d frames of %dx%d focal=%s focal35=%s\n", camera, preset.UTF8String, last.frames, taken.width, taken.height,
               [[last.exif[@"FocalLength"] description] UTF8String], [[last.exif[@"FocalLenIn35mmFilm"] description] UTF8String]);
    }
    fflush(stdout);
    return image;
}

static AVCaptureSession *revenant_session(AVCaptureDevice *camera, RevenantLastFrame *last)
{
    NSError *error = nil;
    AVCaptureSession *session = [[AVCaptureSession alloc] init];
    [session addInput:[AVCaptureDeviceInput deviceInputWithDevice:camera error:&error]];
    AVCaptureVideoDataOutput *video = [[AVCaptureVideoDataOutput alloc] init];
    [video setSampleBufferDelegate:last queue:dispatch_queue_create("revenant.probe", NULL)];
    [session addOutput:video];
    return session;
}

int main(void)
{
    @autoreleasepool {
        AVCaptureDevice *back = nil, *front = nil;
        for (AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo]) {
            if (device.position == AVCaptureDevicePositionBack)
                back = device;
            if (device.position == AVCaptureDevicePositionFront)
                front = device;
        }
        NSArray *first = back.formats, *second = back.formats;
        printf("the same format objects at every call: back %d front %d\n", [first indexOfObjectIdenticalTo:second[0]] == 0,
               [front.formats indexOfObjectIdenticalTo:front.formats[0]] == 0);

        RevenantLastFrame *last = [[RevenantLastFrame alloc] init];
        AVCaptureSession *session = revenant_session(back, last);
        session.sessionPreset = AVCaptureSessionPresetPhoto;
        [session startRunning];
        RevenantImage photo = revenant_take(session, last, AVCaptureSessionPresetPhoto, "back", 1.2);
        printf("the active format is one of the formats: %d\n", [back.formats indexOfObjectIdenticalTo:back.activeFormat] != NSNotFound);
        RevenantImage vga = revenant_take(session, last, AVCaptureSessionPreset640x480, "back", 0.8);
        RevenantImage small = revenant_take(session, last, AVCaptureSessionPreset1280x720, "back", 0.8);
        RevenantImage large = revenant_take(session, last, AVCaptureSessionPreset1920x1080, "back", 0.8);
        [session stopRunning];

        RevenantLastFrame *face = [[RevenantLastFrame alloc] init];
        AVCaptureSession *other = revenant_session(front, face);
        other.sessionPreset = AVCaptureSessionPresetPhoto;
        [other startRunning];
        RevenantImage portrait = revenant_take(other, face, AVCaptureSessionPresetPhoto, "front", 0.9);
        RevenantImage wide = revenant_take(other, face, AVCaptureSessionPreset640x480, "front", 0.5);
        RevenantImage medium = revenant_take(other, face, AVCaptureSessionPresetMedium, "front", 0.5);
        RevenantImage cif = revenant_take(other, face, AVCaptureSessionPreset352x288, "front", 0.5);
        [other stopRunning];

        if (photo.luma && vga.luma)
            revenant_compare("back 640x480 against Photo (the control)", photo, vga);
        if (photo.luma && small.luma)
            revenant_compare("back 1280x720 against Photo", photo, small);
        if (photo.luma && large.luma)
            revenant_compare("back 1920x1080 against Photo", photo, large);
        if (portrait.luma && wide.luma)
            revenant_compare("front 640x480 against Photo", portrait, wide);
        if (portrait.luma && medium.luma)
            revenant_compare("front Medium against Photo", portrait, medium);
        if (portrait.luma && cif.luma)
            revenant_compare("front 352x288 against Photo", portrait, cif);
    }
    return 0;
}
