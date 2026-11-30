# Exteria for macOS (Mavericks port)

A native macOS client built from the real Exteria Telegram engine, in a window sized
and shaped like the iPad app (1024×768, locked 4:3 aspect ratio, resizable within that
shape) — a split view with the chat list on the left and the conversation on the right,
exactly like Exteria on iPad.

## What's real, what's not

**Real, unmodified engine (`Engine/core/`, 115 files):** the MTProto transport, crypto
(AES‑IGE, RSA, SHA, PFS key exchange), the TL schema, SQLite-backed local storage —
copied byte for byte from the uploaded project. This is pure POSIX C with no UI
framework dependency, so it needed no changes to run on macOS.

**Real, lightly patched session layer (`Engine/net/`, 72 files):** `ExteriaSession` and
its categories — phone login, SMS/app code, 2FA (SRP) cloud password, sign‑up, loading
the dialog list (private chats, groups, supergroups, channels), message history, live
updates, sending text/photos/documents, downloading files. The only changes from the
original iOS files: `UIImage` → `NSImage`, `UIKit` → `AppKit`, and two iOS‑only checks
(`UIDevice`, `UIApplication.applicationState`) replaced with their macOS equivalents.
Everything else — every RPC call, every piece of crypto, the whole state machine — is
the original logic.

**New (`Mac/`, written for this port):** the AppKit UI — login window, the iPad‑shaped
main window, chat list, conversation view with message bubbles, image viewer, and a
local SOCKS5 proxy settings window.

**Real local SOCKS5 proxy support:** the engine already contained a complete SOCKS5
client (`Engine/core/mtproto/exteria_socks.c`) that simply wasn't wired up. It now is:
`Mac` → *Local Proxy…* lets you point the app at a SOCKS5 proxy on this machine (an
`ssh -D` tunnel, a local Shadowsocks or Tor instance, …), and every connection to a
Telegram data center is handshaked through it first.

**Deliberately out of scope for this build** (stubbed so the engine still links, but
inert — see `Engine/net/exteria_mac_stubs.h` for exactly what and why): voice/video
calls, the Shiro anti-censorship VPN tunnel, MTProto proxies (`ee`/`dd` secrets —
SOCKS5 is supported, MTProto proxies are not, yet), animated Lottie stickers, secret
chats, server-drawn reaction artwork, voice notes. None of these were asked for; all of
them are substantial subsystems in their own right, and the stub header explains how to
drop the real original file back in for each one later without touching any call site.

## 1. Get your own API credentials

Telegram requires every client to identify itself with an `api_id`/`api_hash` pair —
there's no shared or universal one, and (as in the original project) this build never
hardcodes one. Get yours free in a couple of minutes:

1. Go to <https://my.telegram.org/apps>, log in with your Telegram account.
2. Fill in the "Create new application" form (any name/description is fine).
3. Copy the `api_id` (a number) and `api_hash` (a 32-character hex string).

## 2. Generate the credentials header

```sh
EXTERIA_API_ID=123456 \
EXTERIA_API_HASH=0123456789abcdef0123456789abcdef \
  ./scripts/gen_credentials.sh build/exteria_credentials.h
```

This writes a two-line header with your `api_id`/`api_hash` under `build/` — the same
mechanism the original project uses, so these values never need to live in source
control.

## 3. Build

```sh
make app
open build/Exteria.app
```

This produces `build/Exteria.app`, a real (if unsigned) macOS app bundle. `make run`
builds and opens it in one step; `make clean` removes the build directory.

### Building on Mavericks itself

Install the Xcode 5.1.1 command line tools (the last version that still runs on
10.9) and `make app` works as-is — its SDK still ships OpenSSL's headers, which
`Engine/core/crypto/exteria_crypto.c` needs.

### Cross-building from a newer Mac

Newer SDKs removed OpenSSL's headers. Install it yourself and point the Makefile at
it, e.g. with Homebrew:

```sh
brew install openssl@1.1
make app CRYPTO_CFLAGS="-I$(brew --prefix openssl@1.1)/include" \
         CRYPTO_LIBS="-L$(brew --prefix openssl@1.1)/lib -lcrypto"
```

### Using Xcode instead of the Makefile

Create a new macOS "Cocoa Application" project (not SwiftUI/Storyboard — an old-style
one with a plain `main.m`), delete its template files, then:

1. Add `Engine/core/`, `Engine/net/`, and `Mac/` as groups (uncheck "copy items" so it
   references these folders in place).
2. In Build Settings, set an additional header search path for every subdirectory of
   `Engine/core` (or just list `Engine/core/**` recursively), plus `Engine/net`, `Mac`,
   and wherever you put `exteria_credentials.h`.
3. In Build Phases → Compile Sources, select every file under `Engine/core` and
   `Engine/net` and give them the compiler flag `-fno-objc-arc` (the `.c` files ignore
   it; it only matters for the `.m` ones). Leave `Mac/*.m` with no flag — ARC is Xcode's
   default for new projects.
4. Link `Security.framework`, `ImageIO.framework`, `libsqlite3.dylib`, and OpenSSL's
   `libcrypto` (see the cross-building note above for where to find it).
5. Set `Info.plist` to `Mac/Info.plist` and the deployment target to 10.9.

## Using the app

- First launch: enter your phone number, the code Telegram sends, and your 2FA
  password if your account has one. A brand-new number is offered sign-up (first/last
  name) automatically.
- The sidebar lists every chat, group, supergroup and channel, with live unread badges.
- Click a chat to load its history and start watching it for new messages in real
  time.
- The 📎 button attaches a photo or any file; images are sent as photos, everything
  else as a document.
- Clicking a received photo opens it full-size; clicking a received file downloads it
  for real through `ExteriaSession downloadFile:` and opens it in Finder/the default
  app.
- `Exteria` menu → *Local Proxy…* to route the connection through a local SOCKS5 proxy;
  → *Log Out* to sign out (asks for confirmation first).

## Building with GitHub Actions

`.github/workflows/build.yml` builds `Exteria.app` on a hosted macOS runner and
uploads it as a workflow artifact — handy for getting a built app without a local Mac,
or for catching compile errors on every push. It does **not** run the app on
Mavericks (the runner is a modern macOS); build on 10.9 itself if you need to verify
that.

Before it will pass: in the repo's **Settings → Secrets and variables → Actions**,
add two repository secrets, `EXTERIA_API_ID` and `EXTERIA_API_HASH`, with the values
from <https://my.telegram.org/apps>. Then push, or run the workflow manually from the
**Actions** tab — the built `.app` (zipped) appears under that run's **Artifacts**.

## Project layout

```
Engine/core/    the untouched MTProto/crypto/TL/storage engine (C)
Engine/net/     ExteriaSession and friends (Objective-C), patched for AppKit
Mac/            the new Cocoa UI layer for this port
scripts/        the credentials-header generator
Makefile        builds build/Exteria.app
```
