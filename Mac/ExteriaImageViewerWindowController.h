#import <AppKit/AppKit.h>

/* A simple full-size image viewer window, opened when the person clicks a photo bubble. */
@interface ExteriaImageViewerWindowController : NSWindowController
- (id)initWithImage:(NSImage *)image title:(NSString *)title;
@end
