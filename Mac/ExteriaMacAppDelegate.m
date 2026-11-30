#import "ExteriaMacAppDelegate.h"
#import "ExteriaLoginWindowController.h"
#import "ExteriaMainWindowController.h"
#import "ExteriaProxyWindowController.h"
#import "exteria_session.h"

@interface ExteriaMacAppDelegate () <ExteriaLoginDelegate>
@property (nonatomic, strong) ExteriaSession *session;
@property (nonatomic, strong) ExteriaLoginWindowController *loginController;
@property (nonatomic, strong) ExteriaMainWindowController *mainController;
@property (nonatomic, strong) ExteriaProxyWindowController *proxyController;
@end

@implementation ExteriaMacAppDelegate

- (NSString *)accountDirectory {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *base = [paths.firstObject stringByAppendingPathComponent:@"ExteriaMac"];
    NSString *directory = [base stringByAppendingPathComponent:@"account"];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    return directory;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self buildMainMenu];

    NSString *directory = [self accountDirectory];
    _session = [[ExteriaSession alloc] initWithDirectory:directory];

    if ([ExteriaSession hasAccountInDirectory:directory]) {
        [_session start];
        [self showMainWindow];
    } else {
        [self showLoginWindow];
    }
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app {
    return YES;
}

#pragma mark - window flow

- (void)showLoginWindow {
    _loginController = [[ExteriaLoginWindowController alloc] initWithSession:_session];
    _loginController.delegate = self;
    [_loginController showWindow:nil];
    [_loginController.window makeKeyAndOrderFront:nil];
}

- (void)showMainWindow {
    _loginController = nil;
    _mainController = [[ExteriaMainWindowController alloc] initWithSession:_session];
    [_mainController showWindow:nil];
    [_mainController.window makeKeyAndOrderFront:nil];
}

- (void)loginControllerDidAuthorize:(ExteriaLoginWindowController *)controller {
    [self showMainWindow];
}

#pragma mark - menu

- (void)buildMainMenu {
    NSMenu *mainMenu = [[NSMenu alloc] init];

    NSMenuItem *appMenuItem = [[NSMenuItem alloc] init];
    [mainMenu addItem:appMenuItem];
    NSMenu *appMenu = [[NSMenu alloc] init];
    [appMenu addItemWithTitle:@"About Exteria" action:@selector(showAbout:) keyEquivalent:@""].target = self;
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Local Proxy…" action:@selector(showProxySettings:) keyEquivalent:@","].target = self;
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Log Out" action:@selector(logOut:) keyEquivalent:@""].target = self;
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Quit Exteria" action:@selector(terminate:) keyEquivalent:@"q"].target = NSApp;
    appMenuItem.submenu = appMenu;

    NSMenuItem *editMenuItem = [[NSMenuItem alloc] init];
    [mainMenu addItem:editMenuItem];
    NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"Edit"];
    [editMenu addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [editMenu addItemWithTitle:@"Redo" action:@selector(redo:) keyEquivalent:@"Z"];
    [editMenu addItem:[NSMenuItem separatorItem]];
    [editMenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [editMenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [editMenu addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    editMenuItem.submenu = editMenu;

    NSMenuItem *windowMenuItem = [[NSMenuItem alloc] init];
    [mainMenu addItem:windowMenuItem];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"Window"];
    [windowMenu addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [windowMenu addItemWithTitle:@"Zoom" action:@selector(performZoom:) keyEquivalent:@""];
    windowMenuItem.submenu = windowMenu;
    NSApp.windowsMenu = windowMenu;

    NSApp.mainMenu = mainMenu;
}

- (void)showAbout:(id)sender {
    [NSApp orderFrontStandardAboutPanel:sender];
}

- (void)showProxySettings:(id)sender {
    if (!_proxyController) _proxyController = [[ExteriaProxyWindowController alloc] init];
    [_proxyController showWindow:nil];
    [_proxyController.window makeKeyAndOrderFront:nil];
}

- (void)logOut:(id)sender {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Log out of Telegram?";
    alert.informativeText = @"You can sign back in with your phone number at any time.";
    [alert addButtonWithTitle:@"Log Out"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    [_mainController close];
    _mainController = nil;
    [_session signOut:^(NSString *errorName) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showLoginWindow];
        });
    }];
}

@end
