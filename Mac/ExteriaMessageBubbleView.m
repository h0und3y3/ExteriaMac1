#import "ExteriaMessageBubbleView.h"
#import "ExteriaMacTheme.h"
#import "exteria_remote_file.h"
#import "exteria_image_decoder.h"

#define BUBBLE_MAX_WIDTH_FRACTION 0.72
#define BUBBLE_PADDING 12
#define BUBBLE_CORNER 14

static NSString *ExteriaFormatBytes(long long bytes) {
    double value = bytes;
    NSArray *units = @[@"B", @"KB", @"MB", @"GB"];
    NSUInteger i = 0;
    while (value >= 1024 && i < units.count - 1) { value /= 1024; i++; }
    return [NSString stringWithFormat:@"%.1f %@", value, units[i]];
}

@interface ExteriaMessageBubbleView ()
@property (nonatomic, strong) ExteriaMessage *message;
@property (nonatomic, assign) BOOL outgoing;
@property (nonatomic, weak) ExteriaSession *session;
@property (nonatomic, strong) NSImageView *photoView;
@property (nonatomic, strong) NSButton *fileButton;
@property (nonatomic, strong) NSTextField *fileNameLabel;
@property (nonatomic, strong) NSTextField *fileSizeLabel;
@property (nonatomic, strong) NSProgressIndicator *fileSpinner;
@end

@implementation ExteriaMessageBubbleView

+ (CGFloat)heightForMessage:(ExteriaMessage *)message width:(CGFloat)width {
    CGFloat maxWidth = width * BUBBLE_MAX_WIDTH_FRACTION - 2 * BUBBLE_PADDING;
    exteria_preview_kind kind = message.media ? message.media.kind : EXTERIA_PREVIEW_NONE;
    if (kind == EXTERIA_PREVIEW_PHOTO) {
        CGFloat photoHeight = 220;
        CGFloat captionHeight = message.text.length ? [self heightForText:message.text width:maxWidth] + 8 : 0;
        return photoHeight + captionHeight + 2 * BUBBLE_PADDING + 18;
    }
    if (kind == EXTERIA_PREVIEW_FILE || kind == EXTERIA_PREVIEW_AUDIO) {
        return 64 + 18;
    }
    CGFloat textHeight = [self heightForText:message.text.length ? message.text : @" " width:maxWidth];
    return textHeight + 2 * BUBBLE_PADDING + 18;
}

+ (CGFloat)heightForText:(NSString *)text width:(CGFloat)width {
    NSDictionary *attrs = @{ NSFontAttributeName: [ExteriaMacTheme messageFont] };
    NSRect bound = [text boundingRectWithSize:NSMakeSize(width, CGFLOAT_MAX)
                                      options:NSStringDrawingUsesLineFragmentOrigin
                                   attributes:attrs];
    return ceil(bound.size.height) + 4;
}

- (id)initWithMessage:(ExteriaMessage *)message outgoing:(BOOL)outgoing width:(CGFloat)width session:(ExteriaSession *)session {
    CGFloat height = [[self class] heightForMessage:message width:width];
    self = [super initWithFrame:NSMakeRect(0, 0, width, height)];
    if (!self) return nil;
    _message = message;
    _outgoing = outgoing;
    _session = session;
    [self buildContent];
    return self;
}

- (CGFloat)bubbleWidth {
    return self.bounds.size.width * BUBBLE_MAX_WIDTH_FRACTION;
}

- (NSRect)bubbleFrame {
    CGFloat w = [self bubbleWidth];
    CGFloat h = self.bounds.size.height - 18;
    CGFloat x = _outgoing ? self.bounds.size.width - w - 8 : 8;
    return NSMakeRect(x, 0, w, h);
}

- (void)buildContent {
    exteria_preview_kind kind = _message.media ? _message.media.kind : EXTERIA_PREVIEW_NONE;
    NSRect bubble = [self bubbleFrame];

    if (kind == EXTERIA_PREVIEW_PHOTO) {
        [self buildPhotoBubbleInFrame:bubble];
    } else if (kind == EXTERIA_PREVIEW_FILE || kind == EXTERIA_PREVIEW_AUDIO) {
        [self buildFileBubbleInFrame:bubble];
    } else {
        [self buildTextBubbleInFrame:bubble];
    }

    NSTextField *meta = [[NSTextField alloc] initWithFrame:NSMakeRect(NSMaxX(bubble) - 70, 0, 62, 14)];
    meta.editable = NO;
    meta.bordered = NO;
    meta.drawsBackground = NO;
    meta.alignment = NSTextAlignmentRight;
    meta.font = [ExteriaMacTheme metaFont];
    meta.textColor = [ExteriaMacTheme secondaryText];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:_message.date];
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"HH:mm";
    NSString *status = @"";
    if (_outgoing) {
        if (_message.state == ExteriaMessageStateSending) status = @" \u25CB";
        else if (_message.state == ExteriaMessageStateFailed) status = @" !";
        else status = @" \u2713";
    }
    meta.stringValue = [[formatter stringFromDate:date] stringByAppendingString:status];
    [self addSubview:meta];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    [self drawBubbleBackgroundInFrame:[self bubbleFrame]];
}

- (void)buildTextBubbleInFrame:(NSRect)bubble {
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSInsetRect(bubble, BUBBLE_PADDING, BUBBLE_PADDING)];
    label.editable = NO;
    label.bordered = NO;
    label.drawsBackground = NO;
    label.font = [ExteriaMacTheme messageFont];
    label.textColor = _outgoing ? [ExteriaMacTheme outgoingText] : [ExteriaMacTheme incomingText];
    label.stringValue = _message.text ?: @"";
    label.cell.wraps = YES;
    label.cell.lineBreakMode = NSLineBreakByWordWrapping;
    [self addSubview:label];
}

- (void)buildPhotoBubbleInFrame:(NSRect)bubble {
    NSRect photoFrame = NSMakeRect(NSMinX(bubble) + 4, NSMaxY(bubble) - 224, bubble.size.width - 8, 220);
    _photoView = [[NSImageView alloc] initWithFrame:photoFrame];
    _photoView.wantsLayer = YES;
    _photoView.layer.cornerRadius = 10;
    _photoView.layer.masksToBounds = YES;
    _photoView.imageScaling = NSImageScaleProportionallyUpOrDown;
    _photoView.image = [NSImage imageNamed:NSImageNameFolder];
    [self addSubview:_photoView];

    NSClickGestureRecognizer *click = [[NSClickGestureRecognizer alloc] initWithTarget:self action:@selector(photoClicked:)];
    [_photoView addGestureRecognizer:click];

    [self loadPhotoThumbnail];

    if (_message.text.length) {
        NSTextField *caption = [[NSTextField alloc] initWithFrame:NSMakeRect(NSMinX(bubble) + BUBBLE_PADDING, 4, bubble.size.width - 2 * BUBBLE_PADDING, photoFrame.origin.y - 8)];
        caption.editable = NO;
        caption.bordered = NO;
        caption.drawsBackground = NO;
        caption.font = [ExteriaMacTheme messageFont];
        caption.stringValue = _message.text;
        caption.cell.wraps = YES;
        [self addSubview:caption];
    }
}

- (void)loadPhotoThumbnail {
    ExteriaRemoteFile *file = _message.media.previewFile ?: _message.media.fullPhotoFile;
    if (!file || !_session) return;
    __weak ExteriaMessageBubbleView *weakSelf = self;
    [_session downloadFile:file completion:^(NSData *data, NSString *errorName) {
        if (!data) return;
        NSImage *image = ExteriaDecodeImage(data, 900);
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.photoView.image = image;
        });
    }];
}

- (void)photoClicked:(id)sender {
    if (_photoView.image) [self.delegate bubble:self didOpenPhoto:_photoView.image];
}

- (void)buildFileBubbleInFrame:(NSRect)bubble {
    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(NSMinX(bubble) + BUBBLE_PADDING, bubble.size.height / 2 - 16, 32, 32)];
    icon.image = [NSImage imageNamed:NSImageNameMultipleDocuments];
    [self addSubview:icon];

    _fileNameLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(NSMinX(bubble) + BUBBLE_PADDING + 42, bubble.size.height / 2 + 2, bubble.size.width - 90, 18)];
    _fileNameLabel.editable = NO;
    _fileNameLabel.bordered = NO;
    _fileNameLabel.drawsBackground = NO;
    _fileNameLabel.font = [ExteriaMacTheme nameFont];
    _fileNameLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _fileNameLabel.stringValue = _message.media.name.length ? _message.media.name : @"File";
    [self addSubview:_fileNameLabel];

    _fileSizeLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(NSMinX(bubble) + BUBBLE_PADDING + 42, bubble.size.height / 2 - 16, bubble.size.width - 90, 16)];
    _fileSizeLabel.editable = NO;
    _fileSizeLabel.bordered = NO;
    _fileSizeLabel.drawsBackground = NO;
    _fileSizeLabel.font = [ExteriaMacTheme metaFont];
    _fileSizeLabel.textColor = [ExteriaMacTheme secondaryText];
    _fileSizeLabel.stringValue = ExteriaFormatBytes(_message.media.size);
    [self addSubview:_fileSizeLabel];

    _fileSpinner = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(NSMaxX(bubble) - BUBBLE_PADDING - 20, bubble.size.height / 2 - 10, 20, 20)];
    _fileSpinner.style = NSProgressIndicatorStyleSpinning;
    _fileSpinner.displayedWhenStopped = NO;
    [self addSubview:_fileSpinner];

    NSButton *overlay = [[NSButton alloc] initWithFrame:bubble];
    overlay.bordered = NO;
    overlay.title = @"";
    overlay.target = self;
    overlay.action = @selector(fileClicked:);
    [self addSubview:overlay positioned:NSWindowAbove relativeTo:nil];
}

- (void)fileClicked:(id)sender {
    [_fileSpinner startAnimation:nil];
    [self.delegate bubble:self didRequestFile:_message];
}

- (void)stopFileSpinner {
    [_fileSpinner stopAnimation:nil];
}

- (void)drawBubbleBackgroundInFrame:(NSRect)bubble {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:bubble xRadius:BUBBLE_CORNER yRadius:BUBBLE_CORNER];
    [(_outgoing ? [ExteriaMacTheme outgoingBubble] : [ExteriaMacTheme incomingBubble]) set];
    [path fill];
}

@end
