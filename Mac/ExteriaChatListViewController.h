#import <AppKit/AppKit.h>
#import "exteria_session.h"
#import "exteria_dialog.h"

@class ExteriaChatListViewController;

@protocol ExteriaChatListDelegate <NSObject>
- (void)chatList:(ExteriaChatListViewController *)list didSelectDialog:(ExteriaDialog *)dialog;
@end

/* The sidebar: the real dialog list (private chats, basic groups, supergroups and
   channels together), loaded with ExteriaSession's loadDialogs and kept live via
   ExteriaSessionDialogsUpdatedNotification. */
@interface ExteriaChatListViewController : NSViewController <NSTableViewDataSource, NSTableViewDelegate>

@property (nonatomic, weak) id<ExteriaChatListDelegate> delegate;

- (id)initWithSession:(ExteriaSession *)session;
- (void)reload;

@end
