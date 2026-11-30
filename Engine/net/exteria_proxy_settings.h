#import <Foundation/Foundation.h>
#import "exteria_proxy.h"
#import "exteria_shiro.h"
#include "exteria_mt_socket.h"
#include "exteria_mt_client.h"

extern NSString *const ExteriaProxyDidChangeNotification;

/* the selected proxy is stored in the keychain; reads are safe on the link workers */
exteria_status ExteriaProxyRead(exteria_proxy *proxy, BOOL *enabled);
/* ExteriaMac addition: store the one local SOCKS5 proxy this build manages. port 0 or
   a nil host clears it; user/password may be nil for an unauthenticated local proxy. */
exteria_status ExteriaProxyStore(NSString *host, uint16_t port, NSString *user, NSString *password, BOOL enabled);
exteria_status ExteriaProxyStoreLink(NSString *link);
/* entries expose only the address and selection, never proxy credentials */
exteria_status ExteriaProxyList(NSArray **entries);
exteria_status ExteriaProxySelect(NSUInteger index);
exteria_status ExteriaProxyRemove(NSUInteger index);
exteria_status ExteriaProxySetEnabled(BOOL enabled);
NSString *ExteriaProxyDisplay(void);
exteria_status ExteriaProxyConnect(ExteriaShiro *shiro, exteria_mt_socket *socket, const char *host, uint16_t port,
                                   int timeout, exteria_mt_client_config *config, BOOL *tunneled);
