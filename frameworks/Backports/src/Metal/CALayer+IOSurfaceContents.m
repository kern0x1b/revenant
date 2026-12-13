#import <QuartzCore/QuartzCore.h>
#import <IOSurface/IOSurfaceRef.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#include <math.h>
#include <stdlib.h>

static const char RevenantIOSurfaceContentsKey;
static const OSType RevenantSurfaceFormatBGRA = 0x42475241;
static const OSType RevenantSurfaceFormatRGBA = 0x52474241;
static const OSType RevenantSurfaceFormatHalfRGBA = 0x52476841;
static const OSType RevenantSurfaceFormatGray8 = 0x4C303038;
static NSHashTable *RevenantIOSurfaceLayers;

@interface RevenantIOSurfaceContents : NSObject
@property (nonatomic, readonly) uint32_t seed;
- (instancetype)initWithSurface:(IOSurfaceRef)surface seed:(uint32_t)seed;
- (IOSurfaceRef)surface;
@end

@implementation RevenantIOSurfaceContents {
    IOSurfaceRef _surface;
    uint32_t _seed;
}

- (instancetype)initWithSurface:(IOSurfaceRef)surface seed:(uint32_t)seed
{
    if ((self = [super init])) {
        _surface = (IOSurfaceRef)CFRetain(surface);
        _seed = seed;
    }
    return self;
}

- (void)dealloc
{
    CFRelease(_surface);
}

- (IOSurfaceRef)surface
{
    return _surface;
}

- (uint32_t)seed
{
    return _seed;
}

@end

/* One 16-bit float of a half-float surface, as a byte of a channel in [0, 1], rounded. NaN is 0. */
static uint8_t RevenantHalfToByteValue(uint16_t half)
{
    uint32_t exponent = (half >> 10) & 0x1f, mantissa = half & 0x3ff;
    float value;
    if (exponent == 0)
        value = ldexpf((float)mantissa, -24);
    else if (exponent == 31)
        value = mantissa ? NAN : INFINITY;
    else
        value = ldexpf((float)(mantissa | 0x400), (int)exponent - 25);
    if (half & 0x8000)
        value = -value;
    if (!(value > 0))
        return 0;
    if (value >= 1)
        return 255;
    return (uint8_t)(value * 255 + 0.5f);
}

/* Every 16-bit pattern converted once, so a frame of half-float pixels costs one load per channel. */
static const uint8_t *RevenantHalfToByteTable(void)
{
    static uint8_t *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        uint8_t *built = malloc(65536);
        for (uint32_t half = 0; half < 65536; half++)
            built[half] = RevenantHalfToByteValue((uint16_t)half);
        table = built;
    });
    return table;
}

/* The CGImage of a surface, which holds a copy of its bytes at the time of the call, or NULL for a surface this
 * layer cannot show: a format the table below does not name, or one whose element size is not the format's. */
static CGImageRef RevenantIOSurfaceCreateImage(IOSurfaceRef surface, uint32_t *seed)
{
    size_t width = IOSurfaceGetWidth(surface), height = IOSurfaceGetHeight(surface);
    OSType format = IOSurfaceGetPixelFormat(surface);
    size_t elementBytes = IOSurfaceGetBytesPerElement(surface);
    if (width == 0 || height == 0)
        return NULL;
    CGColorSpaceRef space = NULL;
    CGBitmapInfo info = 0;
    size_t bitsPerPixel = 32;
    BOOL converted = NO;
    if (format == RevenantSurfaceFormatBGRA && elementBytes == 4) {
        space = CGColorSpaceCreateDeviceRGB();
        info = kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst;
    } else if (format == RevenantSurfaceFormatRGBA && elementBytes == 4) {
        space = CGColorSpaceCreateDeviceRGB();
        info = (CGBitmapInfo)kCGImageAlphaPremultipliedLast;
    } else if (format == RevenantSurfaceFormatHalfRGBA && elementBytes == 8) {
        /* Four 16-bit floats per pixel, taken as premultiplied, become four bytes per pixel. */
        space = CGColorSpaceCreateDeviceRGB();
        info = (CGBitmapInfo)kCGImageAlphaPremultipliedLast;
        converted = YES;
    } else if (format == RevenantSurfaceFormatGray8 && elementBytes == 1) {
        space = CGColorSpaceCreateDeviceGray();
        info = (CGBitmapInfo)kCGImageAlphaNone;
        bitsPerPixel = 8;
    } else {
        return NULL;
    }
    IOSurfaceLock(surface, kIOSurfaceLockReadOnly, seed);
    size_t bytesPerRow = IOSurfaceGetBytesPerRow(surface);
    const uint8_t *base = IOSurfaceGetBaseAddress(surface);
    CFDataRef data = NULL;
    size_t imageBytesPerRow = bytesPerRow;
    if (converted) {
        imageBytesPerRow = width * 4;
        uint8_t *pixels = malloc(imageBytesPerRow * height);
        if (pixels) {
            const uint8_t *table = RevenantHalfToByteTable();
            for (size_t y = 0; y < height; y++) {
                const uint16_t *source = (const uint16_t *)(base + y * bytesPerRow);
                uint8_t *target = pixels + y * imageBytesPerRow;
                for (size_t x = 0; x < width * 4; x++)
                    target[x] = table[source[x]];
            }
            data = CFDataCreate(kCFAllocatorDefault, pixels, (CFIndex)(imageBytesPerRow * height));
            free(pixels);
        }
    } else {
        data = CFDataCreate(kCFAllocatorDefault, base, (CFIndex)(bytesPerRow * height));
    }
    IOSurfaceUnlock(surface, kIOSurfaceLockReadOnly, NULL);
    CGImageRef image = NULL;
    if (data) {
        CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
        image = CGImageCreate(width, height, 8, bitsPerPixel, imageBytesPerRow, space, info, provider, NULL, NO, kCGRenderingIntentDefault);
        CGDataProviderRelease(provider);
        CFRelease(data);
    }
    CGColorSpaceRelease(space);
    return image;
}

@implementation CALayer (RevenantIOSurfaceContents)

+ (void)load
{
    RevenantIOSurfaceLayers = [NSHashTable weakObjectsHashTable];
    Method original = class_getInstanceMethod(self, @selector(setContents:));
    Method replacement = class_getInstanceMethod(self, @selector(revenant_setContents:));
    if (original && replacement)
        method_exchangeImplementations(original, replacement);
}

- (void)revenant_setContents:(id)value
{
    if (!value || CFGetTypeID((__bridge CFTypeRef)value) != IOSurfaceGetTypeID()) {
        if (objc_getAssociatedObject(self, &RevenantIOSurfaceContentsKey)) {
            objc_setAssociatedObject(self, &RevenantIOSurfaceContentsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            @synchronized(RevenantIOSurfaceLayers) {
                [RevenantIOSurfaceLayers removeObject:self];
            }
        }
        [self revenant_setContents:value];
        return;
    }
    IOSurfaceRef surface = (__bridge IOSurfaceRef)value;
    if ([NSThread isMainThread]) {
        [self revenantShowIOSurface:surface];
        return;
    }
    CFRetain(surface);
    dispatch_async(dispatch_get_main_queue(), ^{
        [self revenantShowIOSurface:surface];
        CFRelease(surface);
    });
}

- (void)revenantShowIOSurface:(IOSurfaceRef)surface
{
    RevenantIOSurfaceContents *held = objc_getAssociatedObject(self, &RevenantIOSurfaceContentsKey);
    if (held && held.surface == surface && held.seed == IOSurfaceGetSeed(surface))
        return;
    uint32_t seed = 0;
    CGImageRef image = RevenantIOSurfaceCreateImage(surface, &seed);
    if (!image) {
        NSLog(@"CALayer: an IOSurface of format %c%c%c%c with %zu bytes per element cannot be shown: this layer shows "
              @"BGRA, RGBA, RGhA and L008 surfaces, so the contents are cleared",
              (int)(IOSurfaceGetPixelFormat(surface) >> 24), (int)((IOSurfaceGetPixelFormat(surface) >> 16) & 0xff),
              (int)((IOSurfaceGetPixelFormat(surface) >> 8) & 0xff), (int)(IOSurfaceGetPixelFormat(surface) & 0xff),
              IOSurfaceGetBytesPerElement(surface));
        if (held) {
            objc_setAssociatedObject(self, &RevenantIOSurfaceContentsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            @synchronized(RevenantIOSurfaceLayers) {
                [RevenantIOSurfaceLayers removeObject:self];
            }
        }
        [self revenant_setContents:nil];
        return;
    }
    RevenantIOSurfaceContents *state = [[RevenantIOSurfaceContents alloc] initWithSurface:surface seed:seed];
    objc_setAssociatedObject(self, &RevenantIOSurfaceContentsKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @synchronized(RevenantIOSurfaceLayers) {
        [RevenantIOSurfaceLayers addObject:self];
    }
    [self revenant_setContents:(__bridge id)image];
    CGImageRelease(image);
}

- (void)revenantRefreshIOSurface
{
    RevenantIOSurfaceContents *held = objc_getAssociatedObject(self, &RevenantIOSurfaceContentsKey);
    if (held && IOSurfaceGetSeed(held.surface) != held.seed)
        [self revenantShowIOSurface:held.surface];
}

@end

void RevenantIOSurfaceLayersRefresh(void)
{
    NSArray *layers;
    @synchronized(RevenantIOSurfaceLayers) {
        layers = [RevenantIOSurfaceLayers allObjects];
    }
    if (layers.count == 0)
        return;
    if ([NSThread isMainThread]) {
        for (CALayer *layer in layers)
            [layer revenantRefreshIOSurface];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        for (CALayer *layer in layers)
            [layer revenantRefreshIOSurface];
    });
}
