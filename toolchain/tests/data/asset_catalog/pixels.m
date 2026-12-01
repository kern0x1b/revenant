// pixels FILE [X,Y]...
//
// The width and height of a picture, whether it has an alpha channel, and the red, green, blue and alpha of the pixel at
// each point, given in parts of the width and the height from the top left corner.

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc < 2)
            return 64;
        NSURL *url = [NSURL fileURLWithPath:@(argv[1])];
        CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        CGImageRef image = source ? CGImageSourceCreateImageAtIndex(source, 0, NULL) : NULL;
        if (!image)
            return 1;
        size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
        CGImageAlphaInfo alpha = CGImageGetAlphaInfo(image);
        bool has_alpha = alpha != kCGImageAlphaNone && alpha != kCGImageAlphaNoneSkipFirst && alpha != kCGImageAlphaNoneSkipLast;
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
                                                     kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        if (!context)
            return 1;
        CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
        const unsigned char *data = CGBitmapContextGetData(context);
        printf("%zu %zu %d\n", width, height, has_alpha);
        for (int index = 2; index < argc; index++) {
            double x, y;
            if (sscanf(argv[index], "%lf,%lf", &x, &y) != 2 || x < 0 || x >= 1 || y < 0 || y >= 1)
                return 64;
            const unsigned char *pixel = data + ((size_t)(y * height) * width + (size_t)(x * width)) * 4;
            printf("%d %d %d %d\n", pixel[0], pixel[1], pixel[2], pixel[3]);
        }
        return 0;
    }
}
