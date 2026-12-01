#!/usr/bin/env bash
# The source archive has no .git, so the git submodules of tdesktop are empty.
# Fetch them at the exact commits pinned by upstream tdesktop v1.8.15.
# Usage: ci/fetch-submodules.sh <repo root>
set -euo pipefail
ROOT="${1:-.}"
TP="$ROOT/Telegram/ThirdParty"
mkdir -p "$TP"

fetch() { # name url sha
  local dir="$TP/$1"
  if [ -f "$dir/.pinned-$3" ]; then echo "== $1 already at $3"; return; fi
  rm -rf "$dir"; mkdir -p "$dir"
  echo "== $1 @ $3"
  git -C "$dir" init -q
  git -C "$dir" remote add origin "$2"
  local n=0
  until git -C "$dir" fetch -q --depth 1 origin "$3"; do
    n=$((n+1)); [ $n -ge 3 ] && { echo "failed to fetch $1"; exit 1; }; sleep 5
  done
  git -C "$dir" -c advice.detachedHead=false checkout -q FETCH_HEAD
  rm -rf "$dir/.git"
  touch "$dir/.pinned-$3"
}

fetch libtgvoip https://github.com/telegramdesktop/libtgvoip d4a0f719ffd8d29e88474f67abc9fc862661c3b9
fetch variant   https://github.com/mapbox/variant            550ac2f159ca883d360c196149b466955c77a573
fetch GSL       https://github.com/Microsoft/GSL.git         d846fe50a3f0bb7767c7e087a05f4be95f4da0ec
fetch Catch     https://github.com/philsquared/Catch         5ca44b68721833ae3731802ed99af67c6f38a53a
fetch crl       https://github.com/telegramdesktop/crl.git   52baf11aaeb7f5ea6955a438abaa1aee4c4308d8
fetch xxHash    https://github.com/Cyan4973/xxHash.git       7cc9639699f64b750c0b82333dced9ea77e8436e
fetch rlottie   https://github.com/john-preston/rlottie      589db026ec211bc4979e3bffe074f6e48ce7cedc
fetch lz4       https://github.com/lz4/lz4.git               9a2a9f2d0f38a39c5ec9b329042ca5f060b058e0
echo "submodules ready"
