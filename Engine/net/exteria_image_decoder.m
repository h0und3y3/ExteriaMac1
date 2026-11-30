#import "exteria_image_decoder.h"

#import <ImageIO/ImageIO.h>

static NSImage *ExteriaDecodeWithImageIO(NSData *data, CGFloat maxSide) {
    CGImageSourceRef source = CGImageSourceCreateWithData((CFDataRef)data, NULL);
    if (!source) return nil;
    NSImage *result = nil;
    if (CGImageSourceGetCount(source) > 0) {
        NSDictionary *options = @{
            (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
            (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
            (id)kCGImageSourceThumbnailMaxPixelSize: @(maxSide >= 1 ? maxSide : 2048)
        };
        CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)options);
        if (image) {
            NSSize size = NSMakeSize(CGImageGetWidth(image), CGImageGetHeight(image));
            result = [[NSImage alloc] initWithCGImage:image size:size];
            CGImageRelease(image);
        }
    }
    CFRelease(source);
    return result;
}

NSImage *ExteriaDecodeImage(NSData *data, CGFloat maxSide) {
    if (!data.length) return nil;
    return ExteriaDecodeWithImageIO(data, maxSide);
}

NSImage *ExteriaDecodeImageAtURL(NSURL *url, CGFloat maxSide) {
    if (!url) return nil;
    NSData *data = [NSData dataWithContentsOfURL:url];
    return ExteriaDecodeImage(data, maxSide);
}

NSImage *ExteriaFitEmojiImage(NSImage *image) {
    return image;
}

BOOL ExteriaImageIsRound(NSImage *image) {
    (void)image;
    return NO;
}
