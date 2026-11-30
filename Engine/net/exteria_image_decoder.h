/* ExteriaMac v1: a real macOS reimplementation (ImageIO is the same framework on both
   platforms, so this mirrors the original iOS file almost line for line, just handing
   back NSImage instead of UIImage). */
#import <AppKit/AppKit.h>

NSImage *ExteriaDecodeImage(NSData *data, CGFloat maxSide);
NSImage *ExteriaDecodeImageAtURL(NSURL *url, CGFloat maxSide);
NSImage *ExteriaFitEmojiImage(NSImage *image);
BOOL ExteriaImageIsRound(NSImage *image);

/* NSImage has no CGImage property on macOS 10.9. Ask AppKit for the
   representation using the public API available on the deployment target.
   The returned CGImageRef is borrowed from the NSImage; do not release it. */
static inline CGImageRef ExteriaCGImageFromNSImage(NSImage *image) {
    if (!image) return NULL;
    NSRect proposedRect = NSZeroRect;
    return [image CGImageForProposedRect:&proposedRect context:nil hints:nil];
}
