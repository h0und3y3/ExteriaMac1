#import <AppKit/AppKit.h>

/* Settings for a local SOCKS5 proxy (e.g. an SSH `-D` tunnel, a Shadowsocks or Tor
   local proxy running on this Mac). Backed for real by ExteriaProxyStore/ExteriaProxyRead
   in exteria_proxy_settings.m, which core/mtproto/exteria_socks.c then speaks to on
   every connection attempt - this is not a cosmetic settings panel. */
@interface ExteriaProxyWindowController : NSWindowController
@end
