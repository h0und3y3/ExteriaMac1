/* A small, original Mac color/metrics palette for the iPad-style window. Not a port of
   exteria_theme.h (that file is UIKit-specific and theme-switching is out of this v1's
   scope) - just enough to give the chat a clean Telegram-blue look. */
#import <AppKit/AppKit.h>

@interface ExteriaMacTheme : NSObject
+ (NSColor *)accent;
+ (NSColor *)sidebarBackground;
+ (NSColor *)chatBackground;
+ (NSColor *)outgoingBubble;
+ (NSColor *)incomingBubble;
+ (NSColor *)outgoingText;
+ (NSColor *)incomingText;
+ (NSColor *)secondaryText;
+ (NSColor *)hairline;
+ (NSFont *)messageFont;
+ (NSFont *)nameFont;
+ (NSFont *)metaFont;
@end
