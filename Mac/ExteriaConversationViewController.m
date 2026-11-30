#import "ExteriaConversationViewController.h"
#import "ExteriaMacTheme.h"
#import "ExteriaMessageBubbleView.h"
#import "ExteriaImageViewerWindowController.h"
#import "exteria_message.h"
#import "exteria_remote_file.h"
#import "exteria_random.h"

static NSString *const kBubbleColumn = @"bubble";

@interface ExteriaConversationViewController () <NSTableViewDataSource, NSTableViewDelegate, ExteriaMessageBubbleDelegate>
@property (nonatomic, strong) ExteriaSession *session;
@property (nonatomic, strong) ExteriaDialog *dialog;
@property (nonatomic, strong) NSMutableArray<ExteriaMessage *> *messages; /* oldest first */
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSTextField *subtitleLabel;
@property (nonatomic, strong) NSTextView *inputView;
@property (nonatomic, strong) NSScrollView *inputScroll;
@property (nonatomic, strong) NSButton *sendButton;
@property (nonatomic, strong) NSButton *attachButton;
@property (nonatomic, strong) NSTextField *emptyLabel;
@property (nonatomic, strong) ExteriaImageViewerWindowController *imageViewer;
@property (nonatomic, assign) BOOL loadingOlder;
@end

@implementation ExteriaConversationViewController

- (id)initWithSession:(ExteriaSession *)session {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _session = session;
    _messages = [NSMutableArray array];
    return self;
}

- (void)loadView {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 680, 600)];
    root.wantsLayer = YES;
    root.layer.backgroundColor = [ExteriaMacTheme chatBackground].CGColor;

    /* header */
    NSView *header = [[NSView alloc] initWithFrame:NSMakeRect(0, 560, 680, 40)];
    header.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    header.wantsLayer = YES;
    header.layer.backgroundColor = [NSColor whiteColor].CGColor;
    _titleLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 18, 400, 20)];
    _titleLabel.editable = NO; _titleLabel.bordered = NO; _titleLabel.drawsBackground = NO;
    _titleLabel.font = [NSFont boldSystemFontOfSize:15];
    [header addSubview:_titleLabel];
    _subtitleLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 2, 400, 16)];
    _subtitleLabel.editable = NO; _subtitleLabel.bordered = NO; _subtitleLabel.drawsBackground = NO;
    _subtitleLabel.font = [ExteriaMacTheme metaFont];
    _subtitleLabel.textColor = [ExteriaMacTheme secondaryText];
    [header addSubview:_subtitleLabel];
    NSBox *headerLine = [[NSBox alloc] initWithFrame:NSMakeRect(0, 0, 680, 1)];
    headerLine.autoresizingMask = NSViewWidthSizable;
    headerLine.boxType = NSBoxCustom;
    headerLine.fillColor = [ExteriaMacTheme hairline];
    headerLine.borderWidth = 0;
    [header addSubview:headerLine];
    [root addSubview:header];

    /* message list */
    _scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 56, 680, 504)];
    _scrollView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _scrollView.hasVerticalScroller = YES;
    _scrollView.drawsBackground = NO;

    _tableView = [[NSTableView alloc] initWithFrame:_scrollView.bounds];
    _tableView.headerView = nil;
    _tableView.backgroundColor = [NSColor clearColor];
    _tableView.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.intercellSpacing = NSMakeSize(0, 2);
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:kBubbleColumn];
    column.width = 660;
    [_tableView addTableColumn:column];
    _scrollView.documentView = _tableView;
    [root addSubview:_scrollView];

    _emptyLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 280, 680, 24)];
    _emptyLabel.editable = NO; _emptyLabel.bordered = NO; _emptyLabel.drawsBackground = NO;
    _emptyLabel.alignment = NSTextAlignmentCenter;
    _emptyLabel.textColor = [ExteriaMacTheme secondaryText];
    _emptyLabel.stringValue = @"Select a chat";
    _emptyLabel.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin | NSViewMaxYMargin;
    [root addSubview:_emptyLabel];

    /* input bar */
    NSView *inputBar = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 680, 56)];
    inputBar.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    inputBar.wantsLayer = YES;
    inputBar.layer.backgroundColor = [NSColor whiteColor].CGColor;

    _attachButton = [[NSButton alloc] initWithFrame:NSMakeRect(10, 12, 32, 32)];
    _attachButton.bezelStyle = NSBezelStyleRegularSquare;
    _attachButton.bordered = NO;
    _attachButton.image = [NSImage imageNamed:NSImageNameAddTemplate];
    _attachButton.target = self;
    _attachButton.action = @selector(attachClicked:);
    [inputBar addSubview:_attachButton];

    _inputScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(50, 8, 560, 40)];
    _inputScroll.autoresizingMask = NSViewWidthSizable;
    _inputScroll.borderType = NSBezelBorder;
    _inputScroll.hasVerticalScroller = YES;
    _inputView = [[NSTextView alloc] initWithFrame:_inputScroll.bounds];
    _inputView.font = [ExteriaMacTheme messageFont];
    _inputView.delegate = self;
    _inputView.richText = NO;
    _inputScroll.documentView = _inputView;
    [inputBar addSubview:_inputScroll];

    _sendButton = [[NSButton alloc] initWithFrame:NSMakeRect(618, 12, 52, 32)];
    _sendButton.title = @"Send";
    _sendButton.bezelStyle = NSBezelStyleRounded;
    _sendButton.autoresizingMask = NSViewMinXMargin;
    _sendButton.target = self;
    _sendButton.action = @selector(sendClicked:);
    [inputBar addSubview:_sendButton];

    [root addSubview:inputBar];
    [self setInputEnabled:NO];
    self.view = root;
}

- (void)setInputEnabled:(BOOL)enabled {
    _inputView.editable = enabled;
    _sendButton.enabled = enabled;
    _attachButton.enabled = enabled;
}

#pragma mark - opening a dialog

- (void)openDialog:(ExteriaDialog *)dialog {
    if (_dialog) [_session stopWatchingForOwner:self];
    _dialog = dialog;
    [_messages removeAllObjects];
    [_tableView reloadData];
    _emptyLabel.hidden = YES;
    _titleLabel.stringValue = dialog.title ?: @"";
    _subtitleLabel.stringValue = [self subtitleForDialog:dialog];
    [self setInputEnabled:YES];

    __weak ExteriaConversationViewController *weakSelf = self;
    [_session loadHistoryOfDialog:dialog beforeId:0 limit:40 completion:^(NSArray *messages, NSDictionary *people, NSString *errorName) {
        ExteriaConversationViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.dialog != dialog) return;
        if (messages) {
            NSArray *ascending = [[messages reverseObjectEnumerator] allObjects];
            [strongSelf.messages addObjectsFromArray:ascending];
            [strongSelf.tableView reloadData];
            [strongSelf scrollToBottom];
        }
    }];

    [_session watchDialog:dialog owner:self peopleHandler:^(NSArray *messages, NSDictionary *people) {
        ExteriaConversationViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.dialog != dialog) return;
        [strongSelf mergeIncomingMessages:messages];
    }];

    [_session performAction:ExteriaChatCommandMarkRead onDialog:dialog completion:nil];
}

- (NSString *)subtitleForDialog:(ExteriaDialog *)dialog {
    if (dialog.kind == EXTERIA_DIALOG_CHANNEL || dialog.community) {
        return dialog.participantsCount > 0 ? [NSString stringWithFormat:@"%ld members", (long)dialog.participantsCount] : @"channel";
    }
    switch (dialog.presence) {
        case EXTERIA_PRESENCE_ONLINE: return @"online";
        default: return @"last seen recently";
    }
}

- (void)mergeIncomingMessages:(NSArray<ExteriaMessage *> *)incoming {
    BOOL changed = NO;
    for (ExteriaMessage *message in incoming) {
        NSUInteger existingIndex = NSNotFound;
        for (NSUInteger i = 0; i < _messages.count; i++) {
            if (_messages[i].messageId == message.messageId || (_messages[i].randomId && _messages[i].randomId == message.randomId)) {
                existingIndex = i;
                break;
            }
        }
        if (existingIndex != NSNotFound) {
            _messages[existingIndex] = message;
        } else {
            [_messages addObject:message];
        }
        changed = YES;
    }
    if (changed) {
        [_messages sortUsingComparator:^NSComparisonResult(ExteriaMessage *a, ExteriaMessage *b) {
            return a.date < b.date ? NSOrderedAscending : (a.date > b.date ? NSOrderedDescending : NSOrderedSame);
        }];
        [_tableView reloadData];
        [self scrollToBottom];
        [_session performAction:ExteriaChatCommandMarkRead onDialog:_dialog completion:nil];
    }
}

- (void)scrollToBottom {
    if (_messages.count == 0) return;
    [_tableView scrollRowToVisible:_messages.count - 1];
}

#pragma mark - table view

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return _messages.count;
}

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row {
    return [ExteriaMessageBubbleView heightForMessage:_messages[row] width:tableView.bounds.size.width];
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    ExteriaMessage *message = _messages[row];
    ExteriaMessageBubbleView *bubble = [[ExteriaMessageBubbleView alloc] initWithMessage:message
        outgoing:message.outgoing width:tableColumn.width session:_session];
    bubble.delegate = self;
    return bubble;
}

- (void)tableView:(NSTableView *)tableView didClickTableColumn:(NSTableColumn *)tableColumn {}

#pragma mark - sending

- (IBAction)sendClicked:(id)sender {
    NSString *text = [_inputView.string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!text.length || !_dialog) return;
    _inputView.string = @"";
    int64_t randomId = 0;
    exteria_random((uint8_t *)&randomId, sizeof(randomId));
    int32_t now = (int32_t)[[NSDate date] timeIntervalSince1970];

    ExteriaMessage *pending = [ExteriaMessage pendingText:text entities:@[] randomId:randomId date:now];
    [_messages addObject:pending]; /* optimistic row; merged with the real one once watchDialog echoes it back (matched by randomId) */
    [_tableView reloadData];
    [self scrollToBottom];

    __weak ExteriaConversationViewController *weakSelf = self;
    [_session sendText:text entities:@[] toDialog:_dialog randomId:randomId completion:^(int32_t messageId, NSString *errorName) {
        if (errorName) {
            dispatch_async(dispatch_get_main_queue(), ^{
                NSAlert *alert = [[NSAlert alloc] init];
                alert.messageText = @"Message not sent";
                alert.informativeText = errorName;
                [alert runModal];
            });
        }
        (void)weakSelf;
    }];
}

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    if (commandSelector == @selector(insertNewline:) && !(NSApp.currentEvent.modifierFlags & NSEventModifierFlagShift)) {
        [self sendClicked:nil];
        return YES;
    }
    return NO;
}

- (IBAction)attachClicked:(id)sender {
    if (!_dialog) return;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = NO;
    [panel beginSheetModalForWindow:self.view.window completionHandler:^(NSInteger result) {
        if (result != NSModalResponseOK) return;
        NSURL *url = panel.URLs.firstObject;
        if (!url) return;
        [self sendAttachmentAtURL:url];
    }];
}

- (void)sendAttachmentAtURL:(NSURL *)url {
    int64_t randomId = 0;
    exteria_random((uint8_t *)&randomId, sizeof(randomId));
    NSString *path = url.path;
    NSString *uti = nil;
    [url getResourceValue:&uti forKey:NSURLTypeIdentifierKey error:nil];
    BOOL isImage = [uti containsString:@"image"] ||
        [@[@"jpg", @"jpeg", @"png", @"gif", @"heic", @"bmp"] containsObject:url.pathExtension.lowercaseString];

    void (^completion)(int32_t, NSString *) = ^(int32_t messageId, NSString *errorName) {
        if (errorName) {
            dispatch_async(dispatch_get_main_queue(), ^{
                NSAlert *alert = [[NSAlert alloc] init];
                alert.messageText = @"File not sent";
                alert.informativeText = errorName;
                [alert runModal];
            });
        }
    };

    if (isImage) {
        [_session sendPhotoAtPath:path caption:@"" spoiler:NO toDialog:_dialog randomId:randomId completion:completion];
    } else {
        NSString *mime = @"application/octet-stream";
        CFStringRef cfUti = (__bridge CFStringRef)uti;
        if (cfUti) {
            CFStringRef mimeRef = UTTypeCopyPreferredTagWithClass(cfUti, kUTTagClassMIMEType);
            if (mimeRef) { mime = (__bridge_transfer NSString *)mimeRef; }
        }
        [_session sendDocumentAtPath:path name:url.lastPathComponent mime:mime caption:@"" toDialog:_dialog randomId:randomId completion:completion];
    }
}

#pragma mark - ExteriaMessageBubbleDelegate

- (void)bubble:(ExteriaMessageBubbleView *)bubble didOpenPhoto:(NSImage *)image {
    _imageViewer = [[ExteriaImageViewerWindowController alloc] initWithImage:image title:_dialog.title];
    [_imageViewer showWindow:nil];
    [_imageViewer.window makeKeyAndOrderFront:nil];
}

- (void)bubble:(ExteriaMessageBubbleView *)bubble didRequestFile:(ExteriaMessage *)message {
    ExteriaRemoteFile *file = message.media.file;
    if (!file) return;
    NSString *suggestedName = message.media.name.length ? message.media.name : @"telegram-file";
    __weak ExteriaConversationViewController *weakSelf = self;
    [_session downloadFile:file completion:^(NSData *data, NSString *errorName) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [bubble stopFileSpinner];
            if (!data) {
                NSAlert *alert = [[NSAlert alloc] init];
                alert.messageText = @"Download failed";
                alert.informativeText = errorName ?: @"Unknown error";
                [alert runModal];
                return;
            }
            NSString *downloads = NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES).firstObject;
            NSString *destination = [downloads stringByAppendingPathComponent:suggestedName];
            [data writeToFile:destination atomically:YES];
            (void)weakSelf;
            [[NSWorkspace sharedWorkspace] selectFile:destination inFileViewerRootedAtPath:downloads];
            [[NSWorkspace sharedWorkspace] openFile:destination];
        });
    }];
}

@end
