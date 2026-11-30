#import "ExteriaMainWindowController.h"
#import "ExteriaChatListViewController.h"
#import "ExteriaConversationViewController.h"
#import "ExteriaMacTheme.h"

/* iPad (4th generation and similar) landscape point size: this is what makes the
   window feel like "the iPad app, just on the Mac" rather than an arbitrary Mac
   window. The aspect ratio is locked so resizing keeps the same iPad-like proportions. */
#define IPAD_WIDTH 1024
#define IPAD_HEIGHT 768
#define SIDEBAR_WIDTH 320

@interface ExteriaMainWindowController () <NSSplitViewDelegate, ExteriaChatListDelegate>
@property (nonatomic, strong) ExteriaSession *session;
@property (nonatomic, strong) NSSplitView *splitView;
@property (nonatomic, strong) ExteriaChatListViewController *chatList;
@property (nonatomic, strong) ExteriaConversationViewController *conversation;
@end

@implementation ExteriaMainWindowController

- (id)initWithSession:(ExteriaSession *)session {
    NSRect frame = NSMakeRect(0, 0, IPAD_WIDTH, IPAD_HEIGHT);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
        styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
        backing:NSBackingStoreBuffered defer:NO];
    window.title = @"Exteria";
    window.minSize = NSMakeSize(IPAD_WIDTH * 0.6, IPAD_HEIGHT * 0.6);
    /* lock the content to the iPad's 4:3 aspect ratio while still letting the person resize the window */
    [window setContentAspectRatio:NSMakeSize(IPAD_WIDTH, IPAD_HEIGHT)];
    [window center];

    self = [super initWithWindow:window];
    if (!self) return nil;
    _session = session;

    _chatList = [[ExteriaChatListViewController alloc] initWithSession:session];
    _chatList.delegate = self;
    _conversation = [[ExteriaConversationViewController alloc] initWithSession:session];

    _splitView = [[NSSplitView alloc] initWithFrame:[window.contentView bounds]];
    _splitView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _splitView.vertical = YES;
    _splitView.dividerStyle = NSSplitViewDividerStyleThin;
    _splitView.delegate = self;

    _chatList.view.frame = NSMakeRect(0, 0, SIDEBAR_WIDTH, IPAD_HEIGHT);
    _conversation.view.frame = NSMakeRect(SIDEBAR_WIDTH, 0, IPAD_WIDTH - SIDEBAR_WIDTH, IPAD_HEIGHT);

    [_splitView addSubview:_chatList.view];
    [_splitView addSubview:_conversation.view];
    [window.contentView addSubview:_splitView];

    return self;
}

- (void)windowDidLoad {
    [super windowDidLoad];
    [_splitView setPosition:SIDEBAR_WIDTH ofDividerAtIndex:0];
}

#pragma mark - NSSplitViewDelegate

- (CGFloat)splitView:(NSSplitView *)splitView constrainMinCoordinate:(CGFloat)proposedMinimumPosition ofSubviewAt:(NSInteger)dividerIndex {
    return 240;
}

- (CGFloat)splitView:(NSSplitView *)splitView constrainMaxCoordinate:(CGFloat)proposedMaximumPosition ofSubviewAt:(NSInteger)dividerIndex {
    return 420;
}

- (BOOL)splitView:(NSSplitView *)splitView shouldAdjustSizeOfSubview:(NSView *)view {
    return view == _conversation.view;
}

#pragma mark - ExteriaChatListDelegate

- (void)chatList:(ExteriaChatListViewController *)list didSelectDialog:(ExteriaDialog *)dialog {
    [_conversation openDialog:dialog];
}

@end
