#!/usr/bin/env bash
set -euo pipefail

# Builds the pinned TDLib natively for arm64 on a macOS runner and writes
# OUTPUT_DIRECTORY/libtdjson.dylib. OpenSSL is built from the same checksum-pinned
# source as the legacy slices and linked statically against macOS 11.0, so the
# library only depends on system libraries and can be copied into the app bundle.
usage="Usage: build-tdlib-macos-arm64.sh OUTPUT_DIRECTORY"
output=${1:?$usage}
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=/dev/null
. "$repo_root/scripts/ci/tdlib-version.sh"

openssl_url=https://github.com/openssl/openssl/releases/download/OpenSSL_1_1_1w/openssl-1.1.1w.tar.gz
openssl_sha256=cf3098950cb4d853ad95c0841f1f9c6d3dc102dccfcacd521d93925208b76ac8
jobs="${TELEGRAM_PPC_JOBS:-2}"

for tool in cmake gperf git curl; do
  if ! command -v "$tool" > /dev/null 2>&1; then
    echo "required tool is missing: $tool" >&2
    exit 1
  fi
done

mkdir -p "$output"
output="$(cd "$output" && pwd)"
work="$output/work"
rm -rf "$work"
mkdir -p "$work"

echo "Building OpenSSL for arm64"
curl -fsSL --retry 3 -o "$work/openssl.tar.gz" "$openssl_url"
echo "$openssl_sha256  $work/openssl.tar.gz" | shasum -a 256 -c -
tar -xzf "$work/openssl.tar.gz" -C "$work"
openssl_prefix="$work/openssl"
if ! (
  cd "$work/openssl-1.1.1w" &&
    ./Configure darwin64-arm64-cc no-shared no-tests -mmacosx-version-min=11.0 \
      --prefix="$openssl_prefix" --openssldir="$openssl_prefix/ssl" &&
    make -j"$jobs" &&
    make install_sw
) > "$work/openssl.log" 2>&1; then
  tail -n 80 "$work/openssl.log" >&2
  exit 1
fi

# TDLib publishes no release tags after v1.8.0, so the revision is pinned by commit.
echo "Fetching TDLib $TELEGRAM_PPC_TDLIB_VERSION"
src="$work/td"
git init -q "$src"
git -C "$src" remote add origin https://github.com/tdlib/td.git
git -C "$src" fetch --depth 1 origin "$TELEGRAM_PPC_TDLIB_COMMIT"
git -C "$src" checkout -q FETCH_HEAD
python3 - "$src" "$TELEGRAM_PPC_TDLIB_VERSION" "$TELEGRAM_PPC_TDLIB_LAYER" <<'PY'
import pathlib
import re
import sys

src, version, layer = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
cmake = re.search(r"project\(TDLib\s+VERSION\s+([0-9.]+)", (src / "CMakeLists.txt").read_text())
header = re.search(r"MTPROTO_LAYER\s*=\s*([0-9]+)", (src / "td/telegram/Version.h").read_text())
if not cmake or cmake.group(1) != version or not header or header.group(1) != layer:
    sys.exit("fetched TDLib does not match scripts/ci/tdlib-version.sh")
PY

echo "Building TDLib for arm64"
cmake -S "$src" -B "$work/build" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0 \
  -DOPENSSL_ROOT_DIR="$openssl_prefix" \
  -DOPENSSL_USE_STATIC_LIBS=TRUE \
  -DTD_GIT_COMMIT_HASH="$TELEGRAM_PPC_TDLIB_COMMIT" \
  -DTD_ENABLE_LTO=OFF \
  -DTD_ENABLE_JNI=OFF \
  -DTD_ENABLE_DOTNET=OFF
# TDLib needs several GB of RAM per compiler process, so keep the job count low.
cmake --build "$work/build" --target tdjson --parallel "$jobs"

cp -L "$work/build/libtdjson.dylib" "$output/libtdjson.dylib"
rm -rf "$work"

lipo "$output/libtdjson.dylib" -verify_arch arm64
bash "$repo_root/scripts/ci/verify-tdlib-version.sh" "$output/libtdjson.dylib"

otool -L "$output/libtdjson.dylib"
unexpected="$(otool -L "$output/libtdjson.dylib" | awk 'NR > 1 {print $1}' | grep -vE '^(/usr/lib/|/System/Library/|@rpath/libtdjson)' || true)"
if [ -n "$unexpected" ]; then
  echo "libtdjson.dylib depends on libraries outside the system:" >&2
  echo "$unexpected" >&2
  exit 1
fi
