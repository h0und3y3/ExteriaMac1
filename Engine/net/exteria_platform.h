/* macOS v1 stand-in: see exteria_mac_stubs.h for why and what this covers. */
#import "exteria_mac_stubs.h"
#import <AppKit/AppKit.h>

/* Return the backing scale of the main display.  A scale of 1.0 is the
   correct fallback for headless builds or systems without a backing-scale API. */
static inline CGFloat ExteriaScreenScale(void) {
    NSScreen *screen = [NSScreen mainScreen];
    if (screen && [screen respondsToSelector:@selector(backingScaleFactor)]) {
        return [screen backingScaleFactor];
    }
    return 1.0;
}
