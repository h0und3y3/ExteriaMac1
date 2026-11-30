/* Implementations for the out-of-scope stand-ins declared in exteria_mac_stubs.h.
   See that header for why these exist and what dropping in the real file later
   would restore. */
#import "exteria_mac_stubs.h"

@implementation ExteriaShiro
- (ExteriaShiroRoute)route { return ExteriaShiroRouteDirect; }
@end

@implementation ExteriaLottie
+ (instancetype)animationWithPackedData:(NSData *)data key:(NSString *)key {
    (void)data; (void)key;
    return nil; /* animated stickers are not part of this v1 */
}
@end

@implementation ExteriaReactionArtwork
+ (ExteriaReactionArtwork *)artForEmoji:(NSString *)emoji { (void)emoji; return nil; }
+ (void)setCatalog:(NSArray *)catalog { (void)catalog; }
+ (BOOL)hasCatalog { return NO; }
+ (void)loadWithSession:(ExteriaSession *)session media:(ExteriaMediaCache *)media { (void)session; (void)media; }
+ (void)animationViewForDocument:(ExteriaCustomEmojiDocument *)document media:(ExteriaMediaCache *)media
                      completion:(void (^)(id view))completion {
    (void)document; (void)media;
    if (completion) completion(nil);
}
- (id)initWithEmoji:(NSString *)emoji icon:(ExteriaCustomEmojiDocument *)icon appear:(ExteriaCustomEmojiDocument *)appear
             select:(ExteriaCustomEmojiDocument *)select activate:(ExteriaCustomEmojiDocument *)activate
             effect:(ExteriaCustomEmojiDocument *)effect around:(ExteriaCustomEmojiDocument *)around {
    (void)emoji; (void)icon; (void)appear; (void)select; (void)activate; (void)effect; (void)around;
    self = [super init];
    return self;
}
@end

/* voice/video calls: out of this v1's scope. The server can still push call signaling
   to any signed-in session, so exteria_session.m always owns one of these; it simply
   swallows every event rather than ringing or connecting audio. */
@implementation ExteriaCallEngine
- (id)initWithSession:(ExteriaSession *)session { (void)session; self = [super init]; return self; }
- (void)startCallToDialog:(ExteriaDialog *)dialog { (void)dialog; }
- (void)startCallToDialog:(ExteriaDialog *)dialog video:(BOOL)video { (void)dialog; (void)video; }
- (void)acceptIncoming {}
- (void)declineIncoming {}
- (void)hangUp {}
- (void)setMuted:(BOOL)muted { (void)muted; }
- (void)setCameraOn:(BOOL)on { (void)on; }
- (ExteriaCallVideo *)activeVideo { return nil; }
- (void)handlePhoneCall:(const void *)call { (void)call; }
- (void)handleSignalingData:(const uint8_t *)data callId:(int64_t)callId { (void)data; (void)callId; }
- (void)shutdown {}
@end

@implementation ExteriaGroupCallEngine
- (id)initWithSession:(ExteriaSession *)session { (void)session; self = [super init]; return self; }
- (void)handleUpdate:(const void *)update container:(const void *)container { (void)update; (void)container; }
- (void)shutdown {}
@end
