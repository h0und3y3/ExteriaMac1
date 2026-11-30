/* ExteriaMac v1 scope note
   ------------------------
   This build ports the real Exteria MTProto engine (core/) and the real
   Objective-C session layer (exteria_session.m and friends) to macOS, to give
   genuine registration + 2FA + chats + channels + groups + text/photo/document
   messaging + file download + image viewing, as requested.

   Voice/video calls, the Shiro anti-censorship tunnel, animated Lottie
   stickers, server-drawn reaction artwork and the gift-screen UI are
   deliberately OUT of this v1's scope (they belong to iOS-only subsystems:
   CallKit-style audio sessions, a custom VPN tunnel, a vector animation
   player, etc. - each a project of its own). The real engine still expects
   their symbols to exist so the rest of exteria_session.m links, so this
   single header gives tiny, honest no-op stand-ins instead of silently
   dropping features. Nothing here fakes a real capability: calls simply do
   nothing, stickers/reactions never populate, the tunnel is never used.

   Extending any of these later means dropping in the real Exteria file for
   it (app/net/exteria_call_engine.m, exteria_shiro.m, exteria_lottie.m, ...)
   and removing the matching stub below - the public call sites already match.
*/
#import <Foundation/Foundation.h>

@class ExteriaSession;
@class ExteriaDialog;
@class ExteriaCustomEmojiDocument;
@class ExteriaMediaCache;

/* ---- exteria_notifier.h / background link ---- */
static inline BOOL ExteriaBackgroundLinkWanted(void) { return NO; }

/* ---- exteria_voip_socket.h ---- */
static inline void *ExteriaVoipSocketAttach(int fd) { (void)fd; return NULL; }
static inline void ExteriaVoipSocketDetach(void *handle) { (void)handle; }

/* ---- exteria_shiro.h: the anti-censorship tunnel is never configured in this build,
   so this is only ever nil; the type must exist for exteria_session.h to compile. ---- */
typedef enum { ExteriaShiroRouteDirect = 0, ExteriaShiroRouteBlocked } ExteriaShiroRoute;
@interface ExteriaShiro : NSObject
@property (nonatomic, readonly) ExteriaShiroRoute route;
@end

/* ---- exteria_platform.h: iOS idiom / status-bar queries have no meaning on the Mac ---- */
static inline BOOL ExteriaIsPad(void) { return YES; } /* the Mac window is always the iPad-style layout here */

/* ---- exteria_chat_settings.h subset actually used by exteria_session_chat.m ---- */
typedef enum {
    ExteriaChatFlagGhostNoRead = 0,
    ExteriaChatFlagNoLinkPreview,
    ExteriaChatFlagFilterZalgo,
    ExteriaChatFlagHidePhone,
    ExteriaChatFlagShowIds
} ExteriaChatFlag;
static inline BOOL ExteriaChatFlagGet(ExteriaChatFlag flag) { (void)flag; return NO; }

/* ---- exteria_lottie.h: animated sticker playback is not part of this v1 ---- */
@interface ExteriaLottie : NSObject
+ (instancetype)animationWithPackedData:(NSData *)data key:(NSString *)key;
@end

/* ---- exteria_image_decoder.h is implemented for real in exteria_mac_image.m;
   declared in exteria_mac_image.h, not here. ---- */

/* ---- exteria_reaction_artwork.h: no server-drawn reaction art in this v1;
   the chat simply shows the plain emoji, which already works without this class. ---- */
@interface ExteriaReactionArtwork : NSObject
+ (ExteriaReactionArtwork *)artForEmoji:(NSString *)emoji;
+ (void)setCatalog:(NSArray *)catalog;
+ (BOOL)hasCatalog;
+ (void)loadWithSession:(ExteriaSession *)session media:(ExteriaMediaCache *)media;
+ (void)animationViewForDocument:(ExteriaCustomEmojiDocument *)document media:(ExteriaMediaCache *)media completion:(void (^)(id view))completion;
- (id)initWithEmoji:(NSString *)emoji icon:(ExteriaCustomEmojiDocument *)icon appear:(ExteriaCustomEmojiDocument *)appear
             select:(ExteriaCustomEmojiDocument *)select activate:(ExteriaCustomEmojiDocument *)activate
             effect:(ExteriaCustomEmojiDocument *)effect around:(ExteriaCustomEmojiDocument *)around;
@end

/* ---- exteria_call_engine.h / exteria_group_call_engine.h: calls are out of v1 scope.
   The server can still push updatePhoneCall / updateGroupCall events at any signed-in
   session, so exteria_session.m always creates one of these and forwards events to it;
   this stand-in simply swallows them. ---- */
@class ExteriaCallVideo;
@interface ExteriaCallEngine : NSObject
- (id)initWithSession:(ExteriaSession *)session;
- (void)startCallToDialog:(ExteriaDialog *)dialog;
- (void)startCallToDialog:(ExteriaDialog *)dialog video:(BOOL)video;
- (void)acceptIncoming;
- (void)declineIncoming;
- (void)hangUp;
- (void)setMuted:(BOOL)muted;
- (void)setCameraOn:(BOOL)on;
- (ExteriaCallVideo *)activeVideo;
- (void)handlePhoneCall:(const void *)call;
- (void)handleSignalingData:(const uint8_t *)data callId:(int64_t)callId;
- (void)shutdown;
@end

@interface ExteriaGroupCallEngine : NSObject
- (id)initWithSession:(ExteriaSession *)session;
- (void)handleUpdate:(const void *)update container:(const void *)container;
- (void)shutdown;
@end
