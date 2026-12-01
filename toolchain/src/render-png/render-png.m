// render-png (--scale S | --size WIDTHxHEIGHT) INPUT OUTPUT
//
// Draws the first page of a PDF document, or the first picture of a bitmap file ImageIO reads, into an 8 bit sRGB PNG
// with an alpha channel. --scale multiplies the size of the page in points or of the bitmap in pixels; --size names the
// pixels of the output. The orientation a bitmap carries is applied.

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

static int fail(NSString *message)
{
    fprintf(stderr, "render-png: %s\n", message.UTF8String);
    return 1;
}

static CGContextRef new_context(size_t width, size_t height)
{
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, space,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context)
        CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    return context;
}

static int write_png(CGContextRef context, NSString *path)
{
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGImageDestinationRef destination = image ? CGImageDestinationCreateWithURL(
        (__bridge CFURLRef)[NSURL fileURLWithPath:path], CFSTR("public.png"), 1, NULL) : NULL;
    bool wrote = false;
    if (destination) {
        CGImageDestinationAddImage(destination, image, NULL);
        wrote = CGImageDestinationFinalize(destination);
        CFRelease(destination);
    }
    CGImageRelease(image);
    return wrote ? 0 : fail([NSString stringWithFormat:@"cannot write %@", path]);
}

// The pixels of the output for a source of this size.
static CGSize output_size(CGSize source, double scale, CGSize size)
{
    return scale > 0 ? CGSizeMake(ceil(source.width * scale), ceil(source.height * scale)) : size;
}

// Whether a source fills pixels of a named size without being stretched, to the rounding of a pixel.
static bool same_shape(CGSize source, CGSize pixels)
{
    return fabs(source.width / source.height * pixels.height - pixels.width) < 0.5;
}

static NSString *other_shape(CGSize source, CGSize pixels)
{
    return [NSString stringWithFormat:@"a source of %gx%g does not have the shape of %gx%g pixels", source.width,
                                      source.height, pixels.width, pixels.height];
}

static int render_pdf(CGPDFDocumentRef document, double scale, CGSize size, NSString *output)
{
    CGPDFPageRef page = CGPDFDocumentGetPage(document, 1);
    if (!page)
        return fail(@"the PDF document has no page");
    CGRect box = CGPDFPageGetBoxRect(page, kCGPDFCropBox);
    bool turned = CGPDFPageGetRotationAngle(page) % 180 != 0;
    CGSize points = turned ? CGSizeMake(box.size.height, box.size.width) : box.size;
    CGSize pixels = output_size(points, scale, size);
    if (scale <= 0 && !same_shape(points, pixels))
        return fail(other_shape(points, pixels));
    CGContextRef context = pixels.width >= 1 && pixels.height >= 1 ? new_context(pixels.width, pixels.height) : NULL;
    if (!context)
        return fail(@"the PDF page has no size to draw");
    // CGPDFPageGetDrawingTransform scales down only, so the scaling is done here and the transform places the page.
    CGContextScaleCTM(context, pixels.width / points.width, pixels.height / points.height);
    CGContextConcatCTM(context, CGPDFPageGetDrawingTransform(page, kCGPDFCropBox,
                                                             CGRectMake(0, 0, points.width, points.height), 0, true));
    CGContextClipToRect(context, box);
    CGContextDrawPDFPage(context, page);
    int result = write_png(context, output);
    CGContextRelease(context);
    return result;
}

static int render_bitmap(CGImageSourceRef source, double scale, CGSize size, NSString *output)
{
    NSDictionary *options = @{
        (__bridge id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (__bridge id)kCGImageSourceCreateThumbnailWithTransform: @YES,
    };
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    if (!image)
        return fail(@"the file is not a picture ImageIO reads");
    CGSize original = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
    CGSize pixels = output_size(original, scale, size);
    CGContextRef context = new_context(pixels.width, pixels.height);
    int result = 1;
    if (scale <= 0 && !same_shape(original, pixels)) {
        fail(other_shape(original, pixels));
        CGContextRelease(context);
    } else if (context) {
        CGContextDrawImage(context, CGRectMake(0, 0, pixels.width, pixels.height), image);
        result = write_png(context, output);
        CGContextRelease(context);
    } else {
        fail(@"cannot make a bitmap of the picture's size");
    }
    CGImageRelease(image);
    return result;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        double scale = 0;
        unsigned width = 0, height = 0;
        char rest;
        bool known = argc == 5;
        if (known && !strcmp(argv[1], "--scale"))
            known = sscanf(argv[2], "%lf%c", &scale, &rest) == 1 && scale > 0;
        else if (known && !strcmp(argv[1], "--size"))
            known = sscanf(argv[2], "%ux%u%c", &width, &height, &rest) == 2 && width && height;
        else
            known = false;
        if (!known) {
            fprintf(stderr, "usage: render-png (--scale S | --size WIDTHxHEIGHT) INPUT OUTPUT\n");
            return 64;
        }
        NSString *input = @(argv[3]), *output = @(argv[4]);
        NSData *data = [NSData dataWithContentsOfFile:input];
        if (!data)
            return fail([NSString stringWithFormat:@"cannot read %@", input]);
        CGSize size = CGSizeMake(width, height);
        if (data.length > 4 && !memcmp(data.bytes, "%PDF", 4)) {
            CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
            CGPDFDocumentRef document = CGPDFDocumentCreateWithProvider(provider);
            CGDataProviderRelease(provider);
            if (!document)
                return fail([NSString stringWithFormat:@"%@ is not a PDF document", input]);
            int result = render_pdf(document, scale, size, output);
            CGPDFDocumentRelease(document);
            return result;
        }
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
        if (!source)
            return fail([NSString stringWithFormat:@"%@ is not a picture ImageIO reads", input]);
        int result = render_bitmap(source, scale, size, output);
        CFRelease(source);
        return result;
    }
}
