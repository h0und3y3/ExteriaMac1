#import <AppKit/AppKit.h>
#import "exteria_message.h"
#import "exteria_session.h"

@class ExteriaMessageBubbleView;

@protocol ExteriaMessageBubbleDelegate <NSObject>
/* the person clicked a photo bubble: open the full image viewer */
- (void)bubble:(ExteriaMessageBubbleView *)bubble didOpenPhoto:(NSImage *)image;
/* the person clicked a document bubble: download (if needed) then reveal/open it */
- (void)bubble:(ExteriaMessageBubbleView *)bubble didRequestFile:(ExteriaMessage *)message;
@end

/* One chat bubble: plain text, a photo (downloaded and shown inline), or a document
   (name, size, and a button that downloads it through ExteriaSession then opens it in
   Finder/the default app - this is the real file-download path, not a placeholder). */
@interface ExteriaMessageBubbleView : NSView

@property (nonatomic, weak) id<ExteriaMessageBubbleDelegate> delegate;

- (id)initWithMessage:(ExteriaMessage *)message outgoing:(BOOL)outgoing width:(CGFloat)width session:(ExteriaSession *)session;
- (void)stopFileSpinner;
+ (CGFloat)heightForMessage:(ExteriaMessage *)message width:(CGFloat)width;

@end
