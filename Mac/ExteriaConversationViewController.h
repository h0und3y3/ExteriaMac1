#import <AppKit/AppKit.h>
#import "exteria_session.h"
#import "exteria_dialog.h"

/* The right-hand pane: real message history (loadHistoryOfDialog), a live feed of new
   messages (watchDialog:peopleHandler:), sending text/photos/documents for real, and
   downloading + opening received files and photos. */
@interface ExteriaConversationViewController : NSViewController <NSTextViewDelegate>

- (id)initWithSession:(ExteriaSession *)session;
- (void)openDialog:(ExteriaDialog *)dialog;

@end
