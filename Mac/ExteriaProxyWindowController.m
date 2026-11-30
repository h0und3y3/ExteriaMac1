#import "ExteriaProxyWindowController.h"
#import "ExteriaMacTheme.h"
#import "exteria_proxy_settings.h"
#include "exteria_proxy.h"

@interface ExteriaProxyWindowController ()
@property (nonatomic, strong) NSButton *enabledCheckbox;
@property (nonatomic, strong) NSTextField *hostField;
@property (nonatomic, strong) NSTextField *portField;
@property (nonatomic, strong) NSTextField *userField;
@property (nonatomic, strong) NSSecureTextField *passField;
@property (nonatomic, strong) NSTextField *statusLabel;
@end

@implementation ExteriaProxyWindowController

- (id)init {
    NSRect frame = NSMakeRect(0, 0, 360, 260);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
        styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
        backing:NSBackingStoreBuffered defer:NO];
    window.title = @"Local Proxy (SOCKS5)";
    [window center];
    self = [super initWithWindow:window];
    if (!self) return nil;
    [self buildUI];
    [self loadCurrentSettings];
    return self;
}

- (void)buildUI {
    NSView *content = self.window.contentView;

    NSTextField *intro = [self labelAt:NSMakeRect(20, 220, 320, 30)];
    intro.font = [NSFont systemFontOfSize:11];
    intro.textColor = [ExteriaMacTheme secondaryText];
    intro.stringValue = @"Route the connection to Telegram through a local SOCKS5 proxy, such as an SSH tunnel (ssh -D 1080 ...) or Shadowsocks/Tor running on this Mac.";
    intro.cell.wraps = YES;
    [content addSubview:intro];

    _enabledCheckbox = [[NSButton alloc] initWithFrame:NSMakeRect(20, 190, 300, 24)];
    _enabledCheckbox.buttonType = NSButtonTypeSwitch;
    _enabledCheckbox.title = @"Use local SOCKS5 proxy";
    [content addSubview:_enabledCheckbox];

    NSTextField *hostLabel = [self labelAt:NSMakeRect(20, 160, 60, 20)];
    hostLabel.stringValue = @"Host:";
    [content addSubview:hostLabel];
    _hostField = [[NSTextField alloc] initWithFrame:NSMakeRect(84, 158, 160, 24)];
    _hostField.placeholderString = @"127.0.0.1";
    [content addSubview:_hostField];

    NSTextField *portLabel = [self labelAt:NSMakeRect(250, 160, 30, 20)];
    portLabel.stringValue = @"Port:";
    [content addSubview:portLabel];
    _portField = [[NSTextField alloc] initWithFrame:NSMakeRect(284, 158, 56, 24)];
    _portField.placeholderString = @"1080";
    [content addSubview:_portField];

    NSTextField *userLabel = [self labelAt:NSMakeRect(20, 124, 60, 20)];
    userLabel.stringValue = @"User:";
    [content addSubview:userLabel];
    _userField = [[NSTextField alloc] initWithFrame:NSMakeRect(84, 122, 256, 24)];
    _userField.placeholderString = @"optional";
    [content addSubview:_userField];

    NSTextField *passLabel = [self labelAt:NSMakeRect(20, 92, 60, 20)];
    passLabel.stringValue = @"Password:";
    [content addSubview:passLabel];
    _passField = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(84, 90, 256, 24)];
    _passField.placeholderString = @"optional";
    [content addSubview:_passField];

    _statusLabel = [self labelAt:NSMakeRect(20, 60, 320, 18)];
    _statusLabel.font = [NSFont systemFontOfSize:11];
    _statusLabel.textColor = [ExteriaMacTheme secondaryText];
    [content addSubview:_statusLabel];

    NSButton *save = [[NSButton alloc] initWithFrame:NSMakeRect(248, 20, 92, 32)];
    save.title = @"Save";
    save.bezelStyle = NSBezelStyleRounded;
    save.keyEquivalent = @"\r";
    save.target = self;
    save.action = @selector(saveClicked:);
    [content addSubview:save];

    NSButton *clear = [[NSButton alloc] initWithFrame:NSMakeRect(20, 20, 92, 32)];
    clear.title = @"Remove";
    clear.bezelStyle = NSBezelStyleRounded;
    clear.target = self;
    clear.action = @selector(removeClicked:);
    [content addSubview:clear];
}

- (NSTextField *)labelAt:(NSRect)frame {
    NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
    label.editable = NO;
    label.bordered = NO;
    label.drawsBackground = NO;
    return label;
}

- (void)loadCurrentSettings {
    exteria_proxy proxy;
    BOOL enabled = NO;
    if (ExteriaProxyRead(&proxy, &enabled) == EXTERIA_OK) {
        _hostField.stringValue = [NSString stringWithUTF8String:proxy.server];
        _portField.stringValue = [NSString stringWithFormat:@"%d", proxy.port];
        _userField.stringValue = proxy.user[0] ? [NSString stringWithUTF8String:proxy.user] : @"";
        _passField.stringValue = proxy.password[0] ? [NSString stringWithUTF8String:proxy.password] : @"";
    }
    _enabledCheckbox.state = enabled ? NSControlStateValueOn : NSControlStateValueOff;
    [self refreshStatus];
}

- (void)refreshStatus {
    NSString *display = ExteriaProxyDisplay();
    _statusLabel.stringValue = display.length ? [@"Current: " stringByAppendingString:display] : @"No proxy configured — connecting directly.";
}

- (IBAction)saveClicked:(id)sender {
    NSString *host = [_hostField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSInteger port = _portField.stringValue.integerValue;
    BOOL enabled = (_enabledCheckbox.state == NSControlStateValueOn);

    if (enabled && (!host.length || port <= 0 || port > 65535)) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Enter a valid host and port";
        alert.informativeText = @"e.g. 127.0.0.1 and 1080 for a local SOCKS5 proxy.";
        [alert runModal];
        return;
    }

    exteria_status status = ExteriaProxyStore(host, (uint16_t)port, _userField.stringValue, _passField.stringValue, enabled);
    if (status != EXTERIA_OK) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Could not save the proxy";
        alert.informativeText = @"Check that the host is a plain address or hostname.";
        [alert runModal];
        return;
    }
    [self refreshStatus];
    [self.window close];
}

- (IBAction)removeClicked:(id)sender {
    ExteriaProxyStore(nil, 0, nil, nil, NO);
    _hostField.stringValue = @"";
    _portField.stringValue = @"";
    _userField.stringValue = @"";
    _passField.stringValue = @"";
    _enabledCheckbox.state = NSControlStateValueOff;
    [self refreshStatus];
}

@end
