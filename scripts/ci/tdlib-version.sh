# Pinned TDLib revision shared by every CI script and by fetch-tiger-sources.py.
# This file is both sourced by bash and parsed (KEY=VALUE lines) by Python, so
# keep it to plain assignments.
#
# To update TDLib: pick the commit titled "Update version to X.Y.Z" in
# https://github.com/tdlib/td, then change the three values below. The layer is
# MTPROTO_LAYER in td/telegram/Version.h; a TDLib whose layer is too old is
# rejected by Telegram with "406 UPDATE_APP_TO_LOGIN".
#
# TELEGRAM_PPC_TDLIB_SHA256 is optional. When it is empty the fetch script
# still verifies the version and layer of the downloaded source and prints the
# archive digest so that it can be pinned here.
TELEGRAM_PPC_TDLIB_VERSION=1.8.71
TELEGRAM_PPC_TDLIB_COMMIT=f10611ee1f03f91ddae8185483a1ccfd3d664668
TELEGRAM_PPC_TDLIB_LAYER=234
TELEGRAM_PPC_TDLIB_SHA256=
