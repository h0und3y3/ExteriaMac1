#import "ExteriaMacTheme.h"

@implementation ExteriaMacTheme

+ (NSColor *)accent {
    return [NSColor colorWithCalibratedRed:0.165 green:0.569 blue:0.863 alpha:1.0]; /* Telegram blue */
}
+ (NSColor *)sidebarBackground {
    return [NSColor colorWithCalibratedWhite:0.965 alpha:1.0];
}
+ (NSColor *)chatBackground {
    return [NSColor colorWithCalibratedRed:0.898 green:0.925 blue:0.945 alpha:1.0];
}
+ (NSColor *)outgoingBubble {
    return [NSColor colorWithCalibratedRed:0.863 green:0.937 blue:0.792 alpha:1.0]; /* soft green */
}
+ (NSColor *)incomingBubble {
    return [NSColor whiteColor];
}
+ (NSColor *)outgoingText {
    return [NSColor colorWithCalibratedWhite:0.08 alpha:1.0];
}
+ (NSColor *)incomingText {
    return [NSColor colorWithCalibratedWhite:0.08 alpha:1.0];
}
+ (NSColor *)secondaryText {
    return [NSColor colorWithCalibratedWhite:0.55 alpha:1.0];
}
+ (NSColor *)hairline {
    return [NSColor colorWithCalibratedWhite:0.82 alpha:1.0];
}
+ (NSFont *)messageFont {
    return [NSFont systemFontOfSize:14];
}
+ (NSFont *)nameFont {
    return [NSFont boldSystemFontOfSize:13];
}
+ (NSFont *)metaFont {
    return [NSFont systemFontOfSize:11];
}

@end
