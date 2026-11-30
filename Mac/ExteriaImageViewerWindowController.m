#import "ExteriaImageViewerWindowController.h"

@interface ExteriaImageViewerWindowController ()
@property (nonatomic, strong) NSImage *image;
@end

@implementation ExteriaImageViewerWindowController

- (id)initWithImage:(NSImage *)image title:(NSString *)title {
    NSSize imageSize = image.size.width > 0 ? image.size : NSMakeSize(600, 400);
    CGFloat maxW = 960, maxH = 720;
    CGFloat scale = MIN(1.0, MIN(maxW / imageSize.width, maxH / imageSize.height));
    NSRect frame = NSMakeRect(0, 0, imageSize.width * scale, imageSize.height * scale);

    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
        styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable)
        backing:NSBackingStoreBuffered defer:NO];
    window.title = title.length ? title : @"Photo";
    [window center];

    self = [super initWithWindow:window];
    if (!self) return nil;
    _image = image;

    NSImageView *imageView = [[NSImageView alloc] initWithFrame:[window.contentView bounds]];
    imageView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    imageView.image = image;
    imageView.imageScaling = NSImageScaleProportionallyUpOrDown;
    [window.contentView addSubview:imageView];

    return self;
}

@end
