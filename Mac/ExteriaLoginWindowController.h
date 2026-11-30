#import <AppKit/AppKit.h>
#import "exteria_session.h"

@class ExteriaLoginWindowController;

@protocol ExteriaLoginDelegate <NSObject>
- (void)loginControllerDidAuthorize:(ExteriaLoginWindowController *)controller;
@end

/* Drives the real Exteria login state machine end to end: phone -> SMS/app code ->
   2FA cloud password (SRP) when the account has one -> authorized. Every step below
   calls straight into ExteriaSession; nothing here is simulated. */
@interface ExteriaLoginWindowController : NSWindowController <ExteriaSessionDelegate, NSTextFieldDelegate>

@property (nonatomic, weak) id<ExteriaLoginDelegate> delegate;

- (id)initWithSession:(ExteriaSession *)session;

@end
