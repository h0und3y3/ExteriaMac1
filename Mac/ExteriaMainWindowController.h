#import <AppKit/AppKit.h>
#import "exteria_session.h"

/* The main window: a fixed iPad (4:3) aspect ratio, split into the chat list sidebar
   and the conversation pane - the same layout Exteria uses on iPad, just in a Mac
   window instead of a touch screen. */
@interface ExteriaMainWindowController : NSWindowController

- (id)initWithSession:(ExteriaSession *)session;

@end
