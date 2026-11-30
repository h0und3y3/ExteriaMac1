#import "ExteriaLoginWindowController.h"
#import "ExteriaMacTheme.h"

typedef NS_ENUM(NSInteger, ExteriaLoginStep) {
    ExteriaLoginStepPhone,
    ExteriaLoginStepCode,
    ExteriaLoginStepPassword,
    ExteriaLoginStepWorking
};

@interface ExteriaLoginWindowController ()
@property (nonatomic, strong) ExteriaSession *session;
@property (nonatomic, assign) ExteriaLoginStep step;

@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSTextField *subtitleLabel;
@property (nonatomic, strong) NSTextField *phoneField;
@property (nonatomic, strong) NSTextField *codeField;
@property (nonatomic, strong) NSSecureTextField *passwordField;
@property (nonatomic, strong) NSTextField *hintLabel;
@property (nonatomic, strong) NSTextField *errorLabel;
@property (nonatomic, strong) NSButton *actionButton;
@property (nonatomic, strong) NSProgressIndicator *spinner;
@end

@implementation ExteriaLoginWindowController

- (id)initWithSession:(ExteriaSession *)session {
    NSRect frame = NSMakeRect(0, 0, 420, 340);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
        styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
        backing:NSBackingStoreBuffered defer:NO];
    window.title = @"Sign in to Telegram";
    [window center];
    self = [super initWithWindow:window];
    if (!self) return nil;
    _session = session;
    _step = ExteriaLoginStepPhone;
    [self buildUI];
    session.delegate = self;
    return self;
}

- (void)buildUI {
    NSView *content = self.window.contentView;

    _titleLabel = [self labelWithFrame:NSMakeRect(32, 280, 356, 28) bold:YES size:20];
    _titleLabel.stringValue = @"Enter your phone number";
    [content addSubview:_titleLabel];

    _subtitleLabel = [self labelWithFrame:NSMakeRect(32, 250, 356, 20) bold:NO size:12];
    _subtitleLabel.textColor = [ExteriaMacTheme secondaryText];
    _subtitleLabel.stringValue = @"Include the country code, e.g. +1 650 555 0100";
    [content addSubview:_subtitleLabel];

    _phoneField = [[NSTextField alloc] initWithFrame:NSMakeRect(32, 210, 356, 28)];
    _phoneField.placeholderString = @"+1 650 555 0100";
    _phoneField.delegate = self;
    [content addSubview:_phoneField];

    _codeField = [[NSTextField alloc] initWithFrame:NSMakeRect(32, 210, 356, 28)];
    _codeField.placeholderString = @"Code";
    _codeField.hidden = YES;
    _codeField.delegate = self;
    [content addSubview:_codeField];

    _passwordField = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(32, 210, 356, 28)];
    _passwordField.placeholderString = @"Password";
    _passwordField.hidden = YES;
    _passwordField.delegate = self;
    [content addSubview:_passwordField];

    _hintLabel = [self labelWithFrame:NSMakeRect(32, 184, 356, 18) bold:NO size:11];
    _hintLabel.textColor = [ExteriaMacTheme secondaryText];
    _hintLabel.hidden = YES;
    [content addSubview:_hintLabel];

    _errorLabel = [self labelWithFrame:NSMakeRect(32, 160, 356, 18) bold:NO size:11];
    _errorLabel.textColor = [NSColor systemRedColor];
    _errorLabel.hidden = YES;
    [content addSubview:_errorLabel];

    _actionButton = [[NSButton alloc] initWithFrame:NSMakeRect(248, 24, 140, 32)];
    _actionButton.title = @"Next";
    _actionButton.bezelStyle = NSBezelStyleRounded;
    _actionButton.keyEquivalent = @"\r";
    _actionButton.target = self;
    _actionButton.action = @selector(primaryAction:);
    [content addSubview:_actionButton];

    _spinner = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(32, 28, 20, 20)];
    _spinner.style = NSProgressIndicatorStyleSpinning;
    _spinner.displayedWhenStopped = NO;
    [content addSubview:_spinner];
}

- (NSTextField *)labelWithFrame:(NSRect)frame bold:(BOOL)bold size:(CGFloat)size {
    NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
    label.editable = NO;
    label.bordered = NO;
    label.drawsBackground = NO;
    label.font = bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
    return label;
}

- (void)windowDidLoad {
    [super windowDidLoad];
    [self.window makeFirstResponder:_phoneField];
}

#pragma mark - actions

- (IBAction)primaryAction:(id)sender {
    _errorLabel.hidden = YES;
    switch (_step) {
        case ExteriaLoginStepPhone: {
            NSString *phone = _phoneField.stringValue;
            if (phone.length < 5) { [self showError:@"Enter a valid phone number"]; return; }
            [self setWorking:YES];
            [_session start];
            [_session requestCodeForNumber:phone];
            break;
        }
        case ExteriaLoginStepCode: {
            NSString *code = _codeField.stringValue;
            if (code.length == 0) { [self showError:@"Enter the code"]; return; }
            [self setWorking:YES];
            [_session submitCode:code];
            break;
        }
        case ExteriaLoginStepPassword: {
            NSString *password = _passwordField.stringValue;
            if (password.length == 0) { [self showError:@"Enter your password"]; return; }
            [self setWorking:YES];
            [_session submitPassword:password];
            break;
        }
        case ExteriaLoginStepWorking:
            break;
    }
}

- (void)setWorking:(BOOL)working {
    _step = working ? ExteriaLoginStepWorking : _step;
    if (working) { [_spinner startAnimation:nil]; } else { [_spinner stopAnimation:nil]; }
    _actionButton.enabled = !working;
    _phoneField.enabled = !working;
    _codeField.enabled = !working;
    _passwordField.enabled = !working;
}

- (void)showError:(NSString *)message {
    _errorLabel.stringValue = message;
    _errorLabel.hidden = NO;
}

- (void)showCodeStep:(ExteriaAuthEvent *)event {
    _step = ExteriaLoginStepCode;
    [self setWorking:NO];
    _titleLabel.stringValue = @"Enter the code";
    NSString *source = @"Telegram";
    if (event.codeKind == ExteriaCodeKindSms) source = @"SMS";
    else if (event.codeKind == ExteriaCodeKindCall) source = @"a phone call";
    _subtitleLabel.stringValue = [NSString stringWithFormat:@"We sent a code via %@", source];
    _phoneField.hidden = YES;
    _codeField.hidden = NO;
    _passwordField.hidden = YES;
    _actionButton.title = @"Sign in";
    [self.window makeFirstResponder:_codeField];
}

- (void)showPasswordStep:(ExteriaAuthEvent *)event {
    _step = ExteriaLoginStepPassword;
    [self setWorking:NO];
    _titleLabel.stringValue = @"Two-step verification";
    _subtitleLabel.stringValue = @"Enter the password for your account";
    _phoneField.hidden = YES;
    _codeField.hidden = YES;
    _passwordField.hidden = NO;
    if (event.hint.length) {
        _hintLabel.stringValue = [NSString stringWithFormat:@"Hint: %@", event.hint];
        _hintLabel.hidden = NO;
    }
    _actionButton.title = @"Sign in";
    [self.window makeFirstResponder:_passwordField];
}

#pragma mark - ExteriaSessionDelegate

- (void)session:(ExteriaSession *)session didReceiveAuthEvent:(ExteriaAuthEvent *)event {
    switch (event.kind) {
        case ExteriaAuthEventCode:
            [self showCodeStep:event];
            break;
        case ExteriaAuthEventPassword:
            [self showPasswordStep:event];
            break;
        case ExteriaAuthEventSignUp:
            /* a brand-new number: ask for first/last name, then the server finishes sign-up */
            [self promptForNewAccountName];
            break;
        case ExteriaAuthEventAuthorized:
            [self setWorking:NO];
            [self.delegate loginControllerDidAuthorize:self];
            break;
        case ExteriaAuthEventFailed:
            [self setWorking:NO];
            [self showError:event.errorName.length ? event.errorName : @"Sign-in failed"];
            break;
        case ExteriaAuthEventUnsupported:
            [self setWorking:NO];
            [self showError:@"This account requires a login step not supported here (e.g. e-mail verification)"];
            break;
        case ExteriaAuthEventOffline:
            [self setWorking:NO];
            [self showError:@"No connection to Telegram. Check your network and try again."];
            break;
        case ExteriaAuthEventLoggedOut:
            [self setWorking:NO];
            _step = ExteriaLoginStepPhone;
            break;
        case ExteriaAuthEventQr:
        case ExteriaAuthEventRecovery:
            /* QR login and password recovery by e-mail are not wired into this v1's UI;
               phone + code + password covers the requested flow end to end. */
            break;
    }
}

- (void)promptForNewAccountName {
    [self setWorking:NO];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Create your Telegram account";
    alert.informativeText = @"This phone number is not registered yet. Enter your name to sign up.";
    NSTextField *first = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 28, 240, 24)];
    first.placeholderString = @"First name";
    NSTextField *last = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 240, 24)];
    last.placeholderString = @"Last name (optional)";
    NSView *accessory = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 240, 56)];
    [accessory addSubview:first];
    [accessory addSubview:last];
    alert.accessoryView = accessory;
    [alert addButtonWithTitle:@"Sign Up"];
    [alert addButtonWithTitle:@"Cancel"];
    NSModalResponse response = [alert runModal];
    if (response == NSAlertFirstButtonReturn && first.stringValue.length) {
        [self setWorking:YES];
        [_session submitFirstName:first.stringValue lastName:last.stringValue];
    }
}

#pragma mark - NSTextFieldDelegate

- (void)controlTextDidEndEditing:(NSNotification *)notification {
    /* enter already triggers the default button; nothing extra needed */
}

@end
