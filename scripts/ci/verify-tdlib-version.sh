#!/usr/bin/env bash
set -euo pipefail

# Fails when a libtdjson.dylib is not the TDLib revision pinned in
# scripts/ci/tdlib-version.sh. TDLib embeds its version as a plain string, so a
# stale library (for example one taken from the toolchain image) is caught
# before it can be shipped and rejected by Telegram with UPDATE_APP_TO_LOGIN.
lib=${1:?Usage: verify-tdlib-version.sh PATH/TO/libtdjson.dylib}
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=/dev/null
. "$repo_root/scripts/ci/tdlib-version.sh"

if [ ! -f "$lib" ]; then
  echo "TDLib library does not exist: $lib" >&2
  exit 1
fi

if ! LC_ALL=C grep -a -F -q "$TELEGRAM_PPC_TDLIB_VERSION" "$lib"; then
  echo "$lib is not TDLib $TELEGRAM_PPC_TDLIB_VERSION; a stale libtdjson would be rejected by Telegram" >&2
  exit 1
fi

echo "$lib is TDLib $TELEGRAM_PPC_TDLIB_VERSION"
