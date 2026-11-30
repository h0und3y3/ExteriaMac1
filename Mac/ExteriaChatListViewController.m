#import "ExteriaChatListViewController.h"
#import "ExteriaMacTheme.h"
#import "exteria_avatar_cache.h"
#import "exteria_photo.h"

static NSString *const kColumnId = @"chat";

@interface ExteriaChatListRowView : NSTableCellView
@property (nonatomic, strong) NSImageView *avatarView;
@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSTextField *previewLabel;
@property (nonatomic, strong) NSTextField *badgeLabel;
@property (nonatomic, strong) NSBox *badgeBackground;
@end

@implementation ExteriaChatListRowView
- (id)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    _avatarView = [[NSImageView alloc] initWithFrame:NSMakeRect(10, 8, 44, 44)];
    _avatarView.wantsLayer = YES;
    _avatarView.layer.cornerRadius = 22;
    _avatarView.layer.masksToBounds = YES;
    _avatarView.imageScaling = NSImageScaleAxesIndependently;
    [self addSubview:_avatarView];

    _titleLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(64, 32, 190, 18)];
    _titleLabel.editable = NO;
    _titleLabel.bordered = NO;
    _titleLabel.drawsBackground = NO;
    _titleLabel.font = [ExteriaMacTheme nameFont];
    _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_titleLabel];

    _previewLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(64, 10, 190, 18)];
    _previewLabel.editable = NO;
    _previewLabel.bordered = NO;
    _previewLabel.drawsBackground = NO;
    _previewLabel.font = [ExteriaMacTheme messageFont];
    _previewLabel.textColor = [ExteriaMacTheme secondaryText];
    _previewLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_previewLabel];

    _badgeBackground = [[NSBox alloc] initWithFrame:NSMakeRect(260, 16, 22, 18)];
    _badgeBackground.boxType = NSBoxCustom;
    _badgeBackground.fillColor = [ExteriaMacTheme accent];
    _badgeBackground.borderWidth = 0;
    _badgeBackground.cornerRadius = 9;
    _badgeBackground.hidden = YES;
    [self addSubview:_badgeBackground];

    _badgeLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(260, 17, 22, 16)];
    _badgeLabel.editable = NO;
    _badgeLabel.bordered = NO;
    _badgeLabel.drawsBackground = NO;
    _badgeLabel.alignment = NSTextAlignmentCenter;
    _badgeLabel.textColor = [NSColor whiteColor];
    _badgeLabel.font = [NSFont boldSystemFontOfSize:11];
    _badgeLabel.hidden = YES;
    [self addSubview:_badgeLabel];

    return self;
}
@end

@interface ExteriaChatListViewController ()
@property (nonatomic, strong) ExteriaSession *session;
@property (nonatomic, strong) ExteriaAvatarCache *avatarCache;
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) NSArray<ExteriaDialog *> *dialogs;
@end

@implementation ExteriaChatListViewController

- (id)initWithSession:(ExteriaSession *)session {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _session = session;
    _dialogs = @[];
    NSString *avatarDir = [session.directory stringByAppendingPathComponent:@"avatars"];
    _avatarCache = [[ExteriaAvatarCache alloc] initWithSession:session directory:avatarDir];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(dialogsUpdated:)
        name:ExteriaSessionDialogsUpdatedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(dialogsUpdated:)
        name:ExteriaNewMessageDidArriveNotification object:nil];
    return self;
}

- (void)loadView {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 600)];
    root.wantsLayer = YES;
    root.layer.backgroundColor = [ExteriaMacTheme sidebarBackground].CGColor;

    _scrollView = [[NSScrollView alloc] initWithFrame:root.bounds];
    _scrollView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _scrollView.hasVerticalScroller = YES;
    _scrollView.drawsBackground = NO;

    _tableView = [[NSTableView alloc] initWithFrame:_scrollView.bounds];
    _tableView.headerView = nil;
    _tableView.rowHeight = 60;
    _tableView.backgroundColor = [NSColor clearColor];
    _tableView.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
    _tableView.dataSource = self;
    _tableView.delegate = self;

    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:kColumnId];
    column.width = 300;
    [_tableView addTableColumn:column];

    _scrollView.documentView = _tableView;
    [root addSubview:_scrollView];
    self.view = root;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self reload];
}

- (void)reload {
    [_session loadDialogs:^(NSArray *items, NSString *errorName) {
        if (items) {
            self.dialogs = items;
            [self.tableView reloadData];
        }
    }];
}

- (void)dialogsUpdated:(NSNotification *)note {
    [self reload];
}

#pragma mark - NSTableViewDataSource / Delegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return _dialogs.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    ExteriaChatListRowView *rowView = [tableView makeViewWithIdentifier:kColumnId owner:self];
    if (!rowView) {
        rowView = [[ExteriaChatListRowView alloc] initWithFrame:NSMakeRect(0, 0, tableColumn.width, 60)];
        rowView.identifier = kColumnId;
    }
    ExteriaDialog *dialog = _dialogs[row];
    rowView.titleLabel.stringValue = dialog.title ?: @"";
    rowView.previewLabel.stringValue = dialog.preview ?: @"";

    if (dialog.unreadCount > 0) {
        rowView.badgeLabel.hidden = NO;
        rowView.badgeBackground.hidden = NO;
        rowView.badgeBackground.fillColor = dialog.muted ? [ExteriaMacTheme secondaryText] : [ExteriaMacTheme accent];
        rowView.badgeLabel.stringValue = dialog.unreadCount > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)dialog.unreadCount];
    } else {
        rowView.badgeLabel.hidden = YES;
        rowView.badgeBackground.hidden = YES;
    }

    rowView.avatarView.image = [self placeholderAvatarForDialog:dialog];
    if (dialog.photo) {
        NSImage *cached = [_avatarCache cachedImageForPhoto:dialog.photo];
        if (cached) {
            rowView.avatarView.image = cached;
        } else {
            __weak ExteriaChatListRowView *weakRow = rowView;
            [_avatarCache loadImageForPhoto:dialog.photo completion:^(NSImage *image) {
                if (image) weakRow.avatarView.image = image;
            }];
        }
    }
    return rowView;
}

- (NSImage *)placeholderAvatarForDialog:(ExteriaDialog *)dialog {
    NSSize size = NSMakeSize(44, 44);
    NSImage *image = [[NSImage alloc] initWithSize:size];
    [image lockFocus];
    NSUInteger seed = dialog.avatarSeed;
    NSColor *colors[6] = {
        [NSColor colorWithCalibratedRed:0.94 green:0.35 blue:0.41 alpha:1],
        [NSColor colorWithCalibratedRed:0.96 green:0.62 blue:0.19 alpha:1],
        [NSColor colorWithCalibratedRed:0.30 green:0.69 blue:0.31 alpha:1],
        [NSColor colorWithCalibratedRed:0.20 green:0.60 blue:0.86 alpha:1],
        [NSColor colorWithCalibratedRed:0.55 green:0.42 blue:0.86 alpha:1],
        [NSColor colorWithCalibratedRed:0.0  green:0.68 blue:0.65 alpha:1]
    };
    [colors[seed % 6] set];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(0, 0, size.width, size.height)] fill];
    NSString *initials = dialog.initials.length ? dialog.initials : @"?";
    NSDictionary *attrs = @{ NSFontAttributeName: [NSFont boldSystemFontOfSize:18],
                             NSForegroundColorAttributeName: [NSColor whiteColor] };
    NSSize textSize = [initials sizeWithAttributes:attrs];
    [initials drawAtPoint:NSMakePoint((size.width - textSize.width) / 2, (size.height - textSize.height) / 2) withAttributes:attrs];
    [image unlockFocus];
    return image;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    NSInteger row = _tableView.selectedRow;
    if (row < 0 || row >= (NSInteger)_dialogs.count) return;
    [self.delegate chatList:self didSelectDialog:_dialogs[row]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
