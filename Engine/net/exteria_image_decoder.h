/* ExteriaMac v1: a real macOS reimplementation (ImageIO is the same framework on both
   platforms, so this mirrors the original iOS file almost line for line, just handing
   back NSImage instead of UIImage). */
#import <AppKit/AppKit.h>

NSImage *ExteriaDecodeImage(NSData *data, CGFloat maxSide);
NSImage *ExteriaDecodeImageAtURL(NSURL *url, CGFloat maxSide);
NSImage *ExteriaFitEmojiImage(NSImage *image);
BOOL ExteriaImageIsRound(NSImage *image);
