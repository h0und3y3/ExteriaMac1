#!/usr/bin/env bash
set -euo pipefail

# Rebuilds the whole dependency stack (C++ runtime, zlib, OpenSSL, curl, FFmpeg,
# TDLib). ppc and i386 build against the Tiger 10.4u SDK. x86_64 builds against
# the 10.5 SDK of its toolchain, so the 64-bit slice keeps its OS X 10.5
# (Mavericks and later) support. The compilers come from the environment file
# named by TELEGRAM_PPC_TOOLCHAIN_ENV (bootstrap-x86_64-toolchain.sh writes one)
# or, by default, from the legacy toolchain image.
arch=${1:?Usage: bootstrap-tiger.sh ppc|i386|x86_64 OUTPUT_DIRECTORY}
tiger_root=${2:?An output directory is required}
repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
# shellcheck source=/dev/null
. "$repo_root/scripts/ci/tdlib-version.sh"
own_sdk=1
deployment=10.4
tiger_defines='-D__DARWIN_UNIX03=0 -D_DARWIN_NO_64_BIT_INODE=1'
case "$arch" in
  ppc) triple=powerpc-apple-darwin9; openssl_target=darwin-ppc-cc; cpu_flags='-mcpu=powerpc -mno-altivec' ;;
  i386) triple=i686-apple-darwin9; openssl_target=darwin-i386-cc; cpu_flags='-msse2 -mfpmath=sse' ;;
  x86_64)
    triple=x86_64-apple-darwin9; openssl_target=darwin64-x86_64-cc; cpu_flags='-mtune=generic'
    own_sdk=0; deployment=10.5; tiger_defines=
    ;;
  *) echo "unsupported legacy architecture: $arch" >&2; exit 2 ;;
esac
mkdir -p "$tiger_root"
tiger_root=$(cd "$tiger_root" && pwd)
upper=$(printf '%s' "$arch" | tr '[:lower:]' '[:upper:]')
prefix="TELEGRAM_PPC_$upper"
signature=$(cat "$repo_root/scripts/ci/bootstrap-tiger.sh" \
  "$repo_root/scripts/ci/fetch-tiger-sources.py" "$repo_root/scripts/ci/tdlib-version.sh" \
  "$repo_root/scripts/ci/patches/"*.diff \
  "$repo_root/scripts/build-ffmpeg-static.sh" | sha256sum | cut -d' ' -f1)
if [ -f "$tiger_root/build-id" ] && [ "$(cat "$tiger_root/build-id")" != "$signature" ]; then
  echo "Tiger build inputs changed; use a fresh output directory: $tiger_root" >&2
  exit 1
fi

# shellcheck source=/dev/null
. "${TELEGRAM_PPC_TOOLCHAIN_ENV:-/opt/darwin-legacy-cross/bin/darwin-legacy-cross-env}"

write_environment() {
  local startup_flags= environment_sdk=$tiger_root/src/MacOSX10.4u.sdk
  [ "$own_sdk" = 1 ] || environment_sdk=${DARWIN_LEGACY_SDK_ROOT:-}
  if [ "$arch" = ppc ]; then
    startup_flags=" -DCMAKE_EXE_LINKER_FLAGS=-L$tiger_root/deps/startfiles"
  fi
  {
    printf 'export TELEGRAM_PPC_SDK_ROOT=%q\n' "$environment_sdk"
    printf 'export %s_FFMPEG_ROOT=%q\n' "$prefix" "$tiger_root/deps/ffmpeg"
    printf 'export %s_CURL_ROOT=%q\n' "$prefix" "$tiger_root/deps/curl"
    printf 'export %s_OPENSSL_ROOT=%q\n' "$prefix" "$tiger_root/deps/openssl"
    printf 'export %s_ZLIB_ROOT=%q\n' "$prefix" "$tiger_root/deps/zlib"
    printf 'export %s_TDLIB_LIBRARY=%q\n' "$prefix" "$tiger_root/deps/tdlib/lib/libtdjson.dylib"
    printf 'export %s_BUNDLE_LIBS=""\n' "$prefix"
    printf 'export TELEGRAM_PPC_CMAKE_ARGS=%q\n' "${TELEGRAM_PPC_CMAKE_ARGS:-} -DTELEGRAM_PPC_STATIC_CXX_RUNTIME_ROOT=$tiger_root/deps/runtime$startup_flags"
  } > "$tiger_root/environment.sh"
}

if [ -f "$tiger_root/complete" ] && [ -f "$tiger_root/deps/tdlib/lib/libtdjson.dylib" ]; then
  write_environment
  exit 0
fi
command -v patch >/dev/null
command -v gperf >/dev/null
printf '%s\n' "$signature" > "$tiger_root/build-id"
mkdir -p "$tiger_root/build" "$tiger_root/deps"
report_failure() {
  local status=$? log
  trap - ERR
  for log in "$tiger_root/build/"*.log; do
    [ -f "$log" ] || continue
    printf '\n--- %s ---\n' "$log" >&2
    tail -n 80 "$log" >&2
  done
  exit "$status"
}
trap report_failure ERR
python3 "$repo_root/scripts/ci/fetch-tiger-sources.py" "$tiger_root" "$arch"

if [ "$own_sdk" = 1 ]; then
  export DARWIN_LEGACY_SDK_ROOT="$tiger_root/src/MacOSX10.4u.sdk"
  export TELEGRAM_PPC_SDK_ROOT="$DARWIN_LEGACY_SDK_ROOT"
fi
sdk_root=$DARWIN_LEGACY_SDK_ROOT
if [ ! -d "$sdk_root" ]; then
  echo "SDK for $arch does not exist: $sdk_root" >&2
  exit 1
fi
cc_var="DARWIN_${upper}_CC"
cxx_var="DARWIN_${upper}_CXX"
export CC="${!cc_var}" CXX="${!cxx_var}"
tool_arch=$arch
[ "$arch" != ppc ] || tool_arch=powerpc
find_cctools() {
  local candidate="$DARWIN_CCTOOLS_ROOT/bin/$tool_arch-apple-darwin9-$1"
  if [ -x "$candidate" ]; then
    printf '%s\n' "$candidate"
  elif command -v "$triple-$1" > /dev/null 2>&1; then
    command -v "$triple-$1"
  else
    echo "missing cctools $1 for $arch: $candidate" >&2
    return 1
  fi
}
AR=$(find_cctools ar)
RANLIB=$(find_cctools ranlib)
export AR RANLIB
export CFLAGS="-O2 -isysroot $sdk_root -mmacosx-version-min=$deployment $tiger_defines $cpu_flags"
export CXXFLAGS="$CFLAGS"
export LDFLAGS="-isysroot $sdk_root -mmacosx-version-min=$deployment -static-libgcc"
jobs=${TELEGRAM_PPC_JOBS:-2}
gcc_source="$tiger_root/src/gcc-14-branch-gcc-14.2-darwin-r2"

if [ "$arch" = ppc ]; then
  mkdir -p "$tiger_root/deps/startfiles"
  if [ ! -f "$tiger_root/deps/startfiles/crt1.o" ]; then
    csu="$tiger_root/src/Csu-Csu-58"
    for source in start.s crt.c dyld.s; do
      language=c
      [[ "$source" != *.s ]] || language=assembler-with-cpp
      # shellcheck disable=SC2086
      "$CC" $CFLAGS -Os -dynamic -DCRT1 '-D__private_extern__=__attribute__((visibility("hidden")))' \
        -x "$language" -c "$csu/$source" -o "$tiger_root/deps/startfiles/$source.o"
    done
    "$CC" -mmacosx-version-min=10.4 -r -nostdlib -Wl,-keep_private_externs \
      "$tiger_root/deps/startfiles/"{start.s,crt.c,dyld.s}.o -o "$tiger_root/deps/startfiles/crt1.o"
  fi
  export LDFLAGS="$LDFLAGS -L$tiger_root/deps/startfiles"
fi

if [ ! -f "$tiger_root/deps/runtime/lib/libstdc++.a" ]; then
  echo "Building Tiger $arch C++ runtime"
  mkdir -p "$tiger_root/build/runtime" "$tiger_root/build/libgcc"
  ln -sf "$gcc_source/libgcc/gthr-posix.h" "$tiger_root/build/libgcc/gthr-default.h"
  (
    cd "$tiger_root/build/runtime"
    "$gcc_source/libstdc++-v3/configure" --build=x86_64-pc-linux-gnu --host="$triple" --target="$triple" \
      --prefix="$tiger_root/deps/runtime" --disable-shared --enable-static --with-pic --disable-multilib \
      --disable-nls --disable-libstdcxx-pch --enable-libstdcxx-threads
    make -j"$jobs"
    make install
  ) > "$tiger_root/build/runtime.log" 2>&1
fi

if [ ! -f "$tiger_root/deps/zlib/lib/libz.a" ]; then
  echo "Building Tiger $arch zlib"
  (
    cd "$tiger_root/src/zlib-1.3.1"
    ./configure --static --prefix="$tiger_root/deps/zlib"
    make -j"$jobs"
    make install
  ) > "$tiger_root/build/zlib.log" 2>&1
fi
if [ ! -f "$tiger_root/deps/openssl/lib/libssl.a" ]; then
  echo "Building Tiger $arch OpenSSL"
  (
    cd "$tiger_root/src/openssl-1.1.1w"
    # OpenSSL's Configure expects individual compiler arguments.
    # shellcheck disable=SC2086
    ./Configure "$openssl_target" no-shared no-tests no-async --prefix="$tiger_root/deps/openssl" \
      --openssldir="$tiger_root/deps/openssl/ssl" -DOPENSSL_NO_APPLE_CRYPTO_RANDOM $CFLAGS
    make -j"$jobs"
    make install_sw
  ) > "$tiger_root/build/openssl.log" 2>&1
fi
if [ ! -f "$tiger_root/deps/curl/lib/libcurl.a" ]; then
  echo "Building Tiger $arch curl"
  (
    cd "$tiger_root/src/curl-8.13.0"
    ./configure --host="$triple" --prefix="$tiger_root/deps/curl" --disable-shared --enable-static \
      --with-openssl="$tiger_root/deps/openssl" --with-zlib="$tiger_root/deps/zlib" \
      --without-libpsl --without-libidn2 --without-brotli --without-zstd --without-nghttp2 \
      --disable-ldap --disable-ldaps --disable-rtsp --disable-dict --disable-telnet --disable-tftp \
      --disable-pop3 --disable-imap --disable-smtp --disable-gopher --disable-smb --without-secure-transport
    make -j"$jobs"
    make install
  ) > "$tiger_root/build/curl.log" 2>&1
fi
if [ ! -f "$tiger_root/deps/ffmpeg/lib/libavcodec.a" ]; then
  echo "Building Tiger $arch FFmpeg"
  (
    export TELEGRAM_PPC_BUILD_ROOT="$tiger_root/build"
    export TELEGRAM_PPC_DIST_DIR="$tiger_root/dist"
    export TELEGRAM_PPC_SDK_ROOT="$sdk_root"
    export TELEGRAM_PPC_INSTALL_NAME_TOOL="$DARWIN_INSTALL_NAME_TOOL"
    export TELEGRAM_PPC_OTOOL="$DARWIN_OTOOL"
    export TELEGRAM_PPC_LIPO="$DARWIN_LIPO"
    export "TELEGRAM_PPC_${upper}_CC=$CC"
    export TELEGRAM_PPC_FFMPEG_SOURCE="$tiger_root/src/ffmpeg-8.0"
    export TELEGRAM_PPC_FFMPEG_HOST_CC='/usr/bin/gcc -B/usr/bin/'
    export "${prefix}_STATIC_FFMPEG_ROOT=$tiger_root/deps/ffmpeg"
    export "${prefix}_STATIC_FFMPEG_EXTRA_CFLAGS=$tiger_defines $cpu_flags"
    bash "$repo_root/scripts/ci/write-build-config.sh" "$tiger_root/build/ffmpeg-config.sh"
    {
      printf 'export TELEGRAM_PPC_FFMPEG_SOURCE=%q\n' "$TELEGRAM_PPC_FFMPEG_SOURCE"
      printf 'export TELEGRAM_PPC_FFMPEG_HOST_CC=%q\n' "$TELEGRAM_PPC_FFMPEG_HOST_CC"
      printf 'export %s_STATIC_FFMPEG_ROOT=%q\n' "$prefix" "$tiger_root/deps/ffmpeg"
      printf 'export %s_STATIC_FFMPEG_EXTRA_CFLAGS=%q\n' "$prefix" "$tiger_defines $cpu_flags"
      printf 'export %s_STATIC_FFMPEG_EXTRA_LDFLAGS=%q\n' "$prefix" "$LDFLAGS"
    } >> "$tiger_root/build/ffmpeg-config.sh"
    bash "$repo_root/scripts/build-ffmpeg-static.sh" --config "$tiger_root/build/ffmpeg-config.sh" --arch "$arch"
  ) > "$tiger_root/build/ffmpeg.log" 2>&1
fi

td_source="$tiger_root/src/td-$TELEGRAM_PPC_TDLIB_COMMIT"
if [ ! -f "$td_source/.patched" ]; then
  if [ "$arch" = ppc ]; then
    patch -d "$td_source" -p0 < "$repo_root/scripts/ci/patches/tdlib-ppc-bigendian.diff"
  fi
  patch -d "$td_source" -p0 < "$repo_root/scripts/ci/patches/tdlib-legacy-darwin-clocks.diff"
  touch "$td_source/.patched"
fi
if [ ! -f "$td_source/.generated" ]; then
  echo 'Generating TDLib sources'
  native_env=(env CC=/usr/bin/gcc CXX=/usr/bin/g++ CFLAGS= CXXFLAGS= LDFLAGS= PATH=/usr/bin:/bin)
  {
    "${native_env[@]}" cmake -S "$td_source" -B "$tiger_root/build/td-native" -DTD_GENERATE_SOURCE_FILES=ON -DCMAKE_BUILD_TYPE=Release
    "${native_env[@]}" cmake --build "$tiger_root/build/td-native" --target prepare_cross_compiling -- -j"$jobs"
  } > "$tiger_root/build/td-native.log" 2>&1
  touch "$td_source/.generated"
fi
echo "Building Tiger $arch TDLib"
link_flags="$LDFLAGS -B$tiger_root/deps/runtime/lib/ -static-libstdc++ -static-libgcc"
# TDLib needs libatomic for 64-bit atomics on the 32-bit slices. The x86_64 slice
# uses inline atomics, so it works without the library.
atomics_args=(-DATOMICS_FOUND=TRUE)
atomics_library="$DARWIN_LEGACY_CROSS_DEPS_ROOT/libatomic-$arch/lib/libatomic.a"
if [ -f "$atomics_library" ]; then
  atomics_args+=("-DATOMICS_LIBRARIES=$atomics_library")
elif [ "$arch" != x86_64 ]; then
  echo "missing libatomic for $arch: $atomics_library" >&2
  exit 1
fi
cmake -S "$td_source" -B "$tiger_root/build/td" -DCMAKE_SYSTEM_NAME=Darwin \
  -DCMAKE_C_COMPILER="$CC" -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_OSX_SYSROOT="$sdk_root" -DCMAKE_OSX_DEPLOYMENT_TARGET="$deployment" \
  -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS="$CFLAGS" -DCMAKE_CXX_FLAGS="$CXXFLAGS" \
  -DCMAKE_SHARED_LINKER_FLAGS="$link_flags" -DCMAKE_EXE_LINKER_FLAGS="$link_flags" \
  -DZLIB_LIBRARY="$tiger_root/deps/zlib/lib/libz.a" -DZLIB_INCLUDE_DIR="$tiger_root/deps/zlib/include" \
  -DOPENSSL_SSL_LIBRARY="$tiger_root/deps/openssl/lib/libssl.a" \
  -DOPENSSL_CRYPTO_LIBRARY="$tiger_root/deps/openssl/lib/libcrypto.a" \
  -DOPENSSL_INCLUDE_DIR="$tiger_root/deps/openssl/include" -DOPENSSL_USE_STATIC_LIBS=TRUE \
  "${atomics_args[@]}" -DTD_GIT_COMMIT_HASH="$TELEGRAM_PPC_TDLIB_COMMIT" \
  -DTD_ENABLE_LTO=OFF -DTD_ENABLE_JNI=OFF -DTD_ENABLE_DOTNET=OFF > "$tiger_root/build/td-configure.log" 2>&1
cmake --build "$tiger_root/build/td" --target tdjson -- -j"$jobs" > "$tiger_root/build/td.log" 2>&1
mkdir -p "$tiger_root/deps/tdlib/lib"
cp -L "$tiger_root/build/td/libtdjson.dylib" "$tiger_root/deps/tdlib/lib/libtdjson.dylib"
bash "$repo_root/scripts/ci/verify-tdlib-version.sh" "$tiger_root/deps/tdlib/lib/libtdjson.dylib"
"$DARWIN_OTOOL" -L "$tiger_root/deps/tdlib/lib/libtdjson.dylib" || true
write_environment
touch "$tiger_root/complete"
echo "Tiger $arch dependencies ready: $tiger_root/environment.sh"
