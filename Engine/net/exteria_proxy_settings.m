/* ExteriaMac v1+proxy: real local SOCKS5 proxy support.
   The MTProto-proxy / Shiro VPN tunnel path is still out of this build's scope (see
   exteria_mac_stubs.h), so shiro is always nil here - but SOCKS5 is wired for real:
   when a local proxy is configured and enabled, every data-center connection first
   completes a real SOCKS5 handshake (core/mtproto/exteria_socks.c, via
   exteria_mt_socket_connect_socks5) against that proxy, then talks MTProto through it.
   This is exactly what a local SOCKS5 proxy on the same Mac - an SSH `-D` tunnel, a
   Shadowsocks/Tor local proxy, etc. - expects.

   Settings persist in NSUserDefaults under the "ExteriaMacProxy*" keys; the username/
   password (most local proxies need neither) are kept there too for simplicity. Move
   them into the Keychain (see exteria_session_key.m for the pattern already in this
   project) if you plan to store a sensitive remote proxy credential instead. */
#import "exteria_proxy_settings.h"

#include "exteria_mt_socket.h"

NSString *const ExteriaProxyDidChangeNotification = @"ExteriaProxyDidChangeNotification";

static NSString *const kHostKey = @"ExteriaMacProxyHost";
static NSString *const kPortKey = @"ExteriaMacProxyPort";
static NSString *const kUserKey = @"ExteriaMacProxyUser";
static NSString *const kPassKey = @"ExteriaMacProxyPass";
static NSString *const kEnabledKey = @"ExteriaMacProxyEnabled";

exteria_status ExteriaProxyRead(exteria_proxy *proxy, BOOL *enabled) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *host = [defaults stringForKey:kHostKey];
    BOOL on = [defaults boolForKey:kEnabledKey];
    if (enabled) *enabled = on;
    if (!host.length) return EXTERIA_E_NOTFOUND;
    if (proxy) {
        memset(proxy, 0, sizeof(*proxy));
        proxy->kind = EXTERIA_PROXY_SOCKS5;
        strlcpy(proxy->server, host.UTF8String, sizeof(proxy->server));
        proxy->port = (uint16_t)[defaults integerForKey:kPortKey];
        NSString *user = [defaults stringForKey:kUserKey];
        NSString *pass = [defaults stringForKey:kPassKey];
        if (user.length) strlcpy(proxy->user, user.UTF8String, sizeof(proxy->user));
        if (pass.length) strlcpy(proxy->password, pass.UTF8String, sizeof(proxy->password));
    }
    return EXTERIA_OK;
}

exteria_status ExteriaProxyStore(NSString *host, uint16_t port, NSString *user, NSString *password, BOOL enabled) {
    if (host.length && !exteria_proxy_server_valid(host.UTF8String)) return EXTERIA_E_MALFORMED;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (host.length) [defaults setObject:host forKey:kHostKey]; else [defaults removeObjectForKey:kHostKey];
    [defaults setInteger:port forKey:kPortKey];
    if (user.length) [defaults setObject:user forKey:kUserKey]; else [defaults removeObjectForKey:kUserKey];
    if (password.length) [defaults setObject:password forKey:kPassKey]; else [defaults removeObjectForKey:kPassKey];
    [defaults setBool:enabled forKey:kEnabledKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:ExteriaProxyDidChangeNotification object:nil];
    return EXTERIA_OK;
}

/* kept for API compatibility with the public header; this build manages one local
   proxy entry rather than a stored list */
exteria_status ExteriaProxyStoreLink(NSString *link) { (void)link; return EXTERIA_E_UNSUPPORTED; }
exteria_status ExteriaProxyList(NSArray **entries) {
    exteria_proxy proxy; BOOL enabled;
    if (entries) *entries = (ExteriaProxyRead(&proxy, &enabled) == EXTERIA_OK) ? @[ExteriaProxyDisplay() ?: @""] : @[];
    return EXTERIA_OK;
}
exteria_status ExteriaProxySelect(NSUInteger index) { (void)index; return EXTERIA_OK; }
exteria_status ExteriaProxyRemove(NSUInteger index) {
    (void)index;
    return ExteriaProxyStore(nil, 0, nil, nil, NO);
}
exteria_status ExteriaProxySetEnabled(BOOL enabled) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:kEnabledKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:ExteriaProxyDidChangeNotification object:nil];
    return EXTERIA_OK;
}

NSString *ExteriaProxyDisplay(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *host = [defaults stringForKey:kHostKey];
    if (!host.length) return nil;
    NSInteger port = [defaults integerForKey:kPortKey];
    BOOL on = [defaults boolForKey:kEnabledKey];
    return [NSString stringWithFormat:@"%@:%ld (SOCKS5)%@", host, (long)port, on ? @"" : @" — off"];
}

exteria_status ExteriaProxyConnect(ExteriaShiro *shiro, exteria_mt_socket *socket, const char *host, uint16_t port,
                                   int timeout, exteria_mt_client_config *config, BOOL *tunneled) {
    (void)shiro;
    (void)config;
    if (tunneled) *tunneled = NO;

    exteria_proxy proxy;
    BOOL enabled = NO;
    exteria_status read_status = ExteriaProxyRead(&proxy, &enabled);
    if (read_status == EXTERIA_OK && enabled && proxy.kind == EXTERIA_PROXY_SOCKS5 && proxy.server[0]) {
        const char *user = proxy.user[0] ? proxy.user : NULL;
        const char *pass = proxy.password[0] ? proxy.password : NULL;
        return exteria_mt_socket_connect_socks5(socket, proxy.server, proxy.port, user, pass, host, port, timeout);
    }

    return exteria_mt_socket_connect(socket, host, port, timeout);
}
