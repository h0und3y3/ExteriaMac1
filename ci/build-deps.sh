#!/usr/bin/env bash
# Builds every third party library of tdesktop 1.8.15 on a modern Intel macOS
# runner (macos-15-intel, Xcode 15/16, SDK 14/15) for a macOS 10.8/10.9
# deployment target.
#
# Layout (must match Telegram/gyp):
#   <repo>/../Libraries/{openssl,range-v3,opus,openal-soft,ffmpeg,gyp,...}  sources / in-tree builds
#   /usr/local/libcxx          static libc++/libc++abi 17 (patched for OS X 10.8/10.9)
#   /usr/local/tdeps           zlib, xz, iconv, opus, openal, ffmpeg (private prefix, no Homebrew clash)
#   /usr/local/tdesktop/Qt-5.6.2   static Qt 5.6.2
#
# Every stage is independent, logged to Libraries/logs/<stage>.log and leaves a
# marker in Libraries/.state, so a failed run can be re-run (or cached) per stage.
#
# Usage: ci/build-deps.sh [stage ...]      (default: all stages)
set -uo pipefail

DEPLOY=10.8
CPUS="$(sysctl -n hw.ncpu)"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
LIBS="$(cd "$REPO/.." && pwd)/Libraries"
STATE="$LIBS/.state"
LOGS="$LIBS/logs"
CXXROOT=/usr/local/libcxx
DEPS=/usr/local/tdeps
QT=/usr/local/tdesktop/Qt-5.6.2

export MACOSX_DEPLOYMENT_TARGET=$DEPLOY
export CMAKE_POLICY_VERSION_MINIMUM=3.5
export PATH="$DEPS/bin:$PATH"
export PKG_CONFIG_PATH="$DEPS/lib/pkgconfig"

# Old C code versus modern Clang: implicit declarations & friends are errors
# by default since Clang 16, we only want warnings.
CWARN="-Wno-error -Wno-implicit-function-declaration -Wno-int-conversion \
-Wno-incompatible-pointer-types -Wno-incompatible-function-pointer-types \
-Wno-deprecated-declarations -Wno-return-type -Wno-implicit-int"
export CFLAGS="-mmacosx-version-min=$DEPLOY -O2 -arch x86_64 $CWARN"
export LDFLAGS="-mmacosx-version-min=$DEPLOY -arch x86_64"

mkdir -p "$LIBS" "$STATE" "$LOGS"
for d in "$CXXROOT" "$DEPS" /usr/local/tdesktop; do
  sudo mkdir -p "$d" && sudo chown -R "$(id -u)" "$d"
done

die_with_log() { # name logfile
  echo "::error::stage '$1' failed, see Libraries/logs/$1.log"
  echo "----- first errors -----"
  grep -n -m 40 -E "error:|Error [0-9]|fatal|undefined symbol|ld: " "$2" || true
  echo "----- last 80 lines -----"
  tail -n 80 "$2"
}

# stage <name> <function>
stage() {
  local name="$1" fn="$2"
  if [ -f "$STATE/$name.done" ]; then echo "== stage $name: cached"; return 0; fi
  echo "== stage $name: start $(date +%T)"
  ( set -eo pipefail; cd "$LIBS"; "$fn" ) > "$LOGS/$name.log" 2>&1
  local rc=$?
  if [ $rc -ne 0 ]; then die_with_log "$name" "$LOGS/$name.log"; exit $rc; fi
  touch "$STATE/$name.done"
  echo "== stage $name: ok $(date +%T)"
}

# ------------------------------------------------------------------ libc++
# LLVM 17 libc++/libc++abi, static, built for OS X 10.8. chrono.cpp is patched:
# libc++ 17 calls clock_gettime() (macOS 10.12+) which does not exist on 10.9.
do_libcxx() {
  rm -rf llvm llvm-build
  git clone -q --depth 1 --branch llvmorg-17.0.6 https://github.com/llvm/llvm-project llvm
  git -C llvm apply --check "$REPO/Telegram/Patches/libcxx17_macos10_8.diff"
  git -C llvm apply "$REPO/Telegram/Patches/libcxx17_macos10_8.diff"
  cmake -G Ninja -S llvm/runtimes -B llvm-build \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=$CXXROOT \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=$DEPLOY -DCMAKE_OSX_ARCHITECTURES=x86_64 \
    -DLLVM_ENABLE_RUNTIMES="libcxx;libcxxabi" \
    -DLIBCXX_ENABLE_SHARED=OFF -DLIBCXXABI_ENABLE_SHARED=OFF \
    -DLIBCXX_ENABLE_VENDOR_AVAILABILITY_ANNOTATIONS=OFF \
    -DLIBCXX_ENABLE_FILESYSTEM=OFF -DLIBCXX_ENABLE_EXPERIMENTAL_LIBRARY=OFF \
    -DLIBCXX_INCLUDE_TESTS=OFF -DLIBCXX_INCLUDE_BENCHMARKS=OFF -DLIBCXX_INCLUDE_DOCS=OFF \
    -DLIBCXXABI_INCLUDE_TESTS=OFF -DLIBCXXABI_USE_LLVM_UNWINDER=OFF \
    -DLLVM_INCLUDE_TESTS=OFF
  ninja -C llvm-build cxx cxxabi
  ninja -C llvm-build install-cxx install-cxxabi install-cxx-headers install-cxxabi-headers 2>/dev/null \
    || ninja -C llvm-build install-cxx install-cxxabi
  test -f $CXXROOT/lib/libc++.a && test -f $CXXROOT/lib/libc++abi.a && test -d $CXXROOT/include/c++/v1
  # self test: a tiny C++17 program must build and run against the static libc++
  cat > /tmp/cxxtest.cpp <<'EOT'
#include <chrono>
#include <string>
#include <vector>
#include <thread>
#include <mutex>
#include <optional>
#include <iostream>
int main() {
  auto a = std::chrono::steady_clock::now();
  std::this_thread::sleep_for(std::chrono::milliseconds(5));
  auto b = std::chrono::steady_clock::now();
  std::vector<std::string> v{"ok"}; std::optional<int> o = 1;
  std::cout << v[0] << ' ' << (b > a) << ' ' << *o << std::endl;
  try { throw 1; } catch (int) { std::cout << "exc ok" << std::endl; }
}
EOT
  clang++ -std=c++17 -mmacosx-version-min=$DEPLOY -arch x86_64 -nostdinc++ -isystem $CXXROOT/include/c++/v1 \
    -D_LIBCPP_DISABLE_AVAILABILITY -nostdlib++ /tmp/cxxtest.cpp $CXXROOT/lib/libc++.a $CXXROOT/lib/libc++abi.a -o /tmp/cxxtest
  /tmp/cxxtest
  # nothing newer than 10.9 may be needed at load time
  if nm -u /tmp/cxxtest | grep -E "clock_gettime|ulock|getentropy"; then echo "libc++ needs post-10.9 symbols"; exit 1; fi
  rm -rf llvm llvm-build
}

do_rangev3() { rm -rf range-v3; git clone -q --depth 1 --branch 0.9.1 https://github.com/ericniebler/range-v3; }

do_zlib() {
  rm -rf zlib-1.3.1
  curl -fsSL --retry 5 https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz | tar xz
  cd zlib-1.3.1 && ./configure --static --prefix=$DEPS && make -j$CPUS && make install
  # gyp adds <libs>/zlib to the include path
  rm -rf ../zlib && cp -R ../zlib-1.3.1 ../zlib
}

do_xz() {
  rm -rf xz-5.2.12
  curl -fsSL --retry 5 https://github.com/tukaani-project/xz/releases/download/v5.2.12/xz-5.2.12.tar.gz | tar xz
  cd xz-5.2.12 && ./configure --prefix=$DEPS --disable-shared --enable-static --disable-xz --disable-xzdec \
    --disable-lzmadec --disable-lzmainfo --disable-scripts --disable-doc && make -j$CPUS && make install
}

do_iconv() {
  rm -rf libiconv-1.17
  { curl -fsSL --retry 5 https://ftpmirror.gnu.org/libiconv/libiconv-1.17.tar.gz \
    || curl -fsSL --retry 5 https://ftp.gnu.org/gnu/libiconv/libiconv-1.17.tar.gz; } | tar xz
  cd libiconv-1.17 && ./configure --prefix=$DEPS --enable-static --disable-shared && make -j$CPUS && make install
}

do_opus() {
  rm -rf opus
  git clone -q --depth 1 --branch v1.3 https://github.com/xiph/opus
  cd opus && ./autogen.sh && ./configure --prefix=$DEPS --disable-shared --enable-static --disable-doc \
    --disable-extra-programs && make -j$CPUS && make install
}

do_openssl() {
  rm -rf openssl
  git clone -q --depth 1 --branch OpenSSL_1_0_2u https://github.com/openssl/openssl
  cd openssl
  # 1.0.2 is API compatible with the 1.0.1 the application was written for
  ./Configure darwin64-x86_64-cc no-shared no-asm no-ssl2 no-ssl3 no-comp no-hw no-engine no-dso \
    "-mmacosx-version-min=$DEPLOY" "-Wno-error" "-Wno-implicit-function-declaration" \
    "-Wno-deprecated-declarations"
  make depend >/dev/null 2>&1 || true
  make build_libs -j$CPUS || { make clean || true; make build_libs; }
  test -f libssl.a && test -f libcrypto.a
}

do_openal() {
  rm -rf openal-soft
  git clone -q --depth 1 --branch openal-soft-1.19.0 https://github.com/kcat/openal-soft
  mkdir -p openal-soft/build && cd openal-soft/build
  cmake -G "Unix Makefiles" -DALSOFT_EXAMPLES=OFF -DALSOFT_UTILS=OFF -DALSOFT_TESTS=OFF -DLIBTYPE=STATIC \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=$DEPLOY -DCMAKE_OSX_ARCHITECTURES=x86_64 \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=$DEPS \
    -DCMAKE_C_FLAGS="$CFLAGS" -DALSOFT_REQUIRE_COREAUDIO=ON \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 ..
  make -j$CPUS && make install
}

do_ffmpeg() {
  rm -rf ffmpeg
  git clone -q --depth 1 --branch release/3.4 https://github.com/FFmpeg/FFmpeg.git ffmpeg
  cd ffmpeg
  FLAGS=$(tr '\n' ' ' < "$REPO/ci/ffmpeg-flags.txt")
  # no hardware / system-framework code: it only adds compile risk with new SDKs
  EXTRA="--disable-videotoolbox --disable-audiotoolbox --disable-securetransport --disable-sdl2 \
    --disable-xlib --disable-libxcb --disable-bzlib --disable-lzma --disable-iconv --disable-avdevice \
    --disable-avfilter --disable-postproc --disable-yasm --disable-debug"
  try_build() { # extra configure flags
    make distclean >/dev/null 2>&1 || true
    ./configure --prefix=$DEPS --cc=clang --arch=x86_64 --enable-pic \
      --extra-cflags="-mmacosx-version-min=$DEPLOY $CWARN -I$DEPS/include" \
      --extra-ldflags="-mmacosx-version-min=$DEPLOY -L$DEPS/lib" \
      $FLAGS $EXTRA "$@" && make -j$CPUS && make install
  }
  # first with inline asm (faster decoding); if clang rejects the old asm, without
  try_build || { echo "!!! ffmpeg failed, retrying with --disable-asm"; try_build --disable-asm; }
  test -f $DEPS/lib/libavcodec.a
}

# --------------------------------------------------------------------- Qt
do_qt() {
  export TD_LIBCXX_PREFIX=$CXXROOT
  rm -rf qt5_6_2 && mkdir qt5_6_2 && cd qt5_6_2
  # git checkouts are what tdesktop's patch was made against (and what we test the patches on)
  git clone -q --depth 1 --branch v5.6.2 https://github.com/qt/qtbase.git qtbase
  git clone -q --depth 1 --branch v5.6.2 https://github.com/qt/qtimageformats.git qtimageformats
  cd qtbase
  git apply --check "$REPO/Telegram/Patches/qtbase_5_6_2.diff"
  git apply "$REPO/Telegram/Patches/qtbase_5_6_2.diff"
  git apply --check "$REPO/Telegram/Patches/qtbase_5_6_2_xcode16.diff"
  git apply "$REPO/Telegram/Patches/qtbase_5_6_2_xcode16.diff"
  # the qmake bootstrap and configure tests are built with the host flags
  export CXXFLAGS="-Wno-enum-constexpr-conversion -Wno-deprecated-declarations -Wno-c++11-narrowing"
  ./configure -prefix "$QT" -release -opensource -confirm-license -static -opengl desktop \
    -no-openssl -securetransport -nomake examples -nomake tests -no-warnings-are-errors \
    -platform macx-clang
  # -k: report as many errors as possible in one run
  make -k -j$CPUS || { echo "!!! parallel make failed, finishing serially for a clean error"; make -j1; }
  make install
  cd ../qtimageformats
  "$QT/bin/qmake" && make -j$CPUS && make install
  test -x "$QT/bin/moc" && test -f "$QT/lib/libQt5Core.a" && test -f "$QT/plugins/platforms/libqcocoa.a"
  # the multi GB build tree is not needed any more (keeps the cache small)
  cd "$LIBS" && rm -rf qt5_6_2
}

# --------------------------------------------------------------------- gyp
GYP_NEXT_SHA=fa17b5a778fa10882f2b04f4696f461f3d173629
do_gyp() {
  rm -rf gyp && mkdir gyp && cd gyp
  git init -q && git remote add origin https://github.com/nodejs/gyp-next.git
  git fetch -q --depth 1 origin $GYP_NEXT_SHA && git -c advice.detachedHead=false checkout -q FETCH_HEAD
  python3 -I "$REPO/ci/patch_gyp_xcode.py" .
  printf '#!/bin/sh\nbase=$(dirname "$0")\nexec python3 "$base/gyp_main.py" "$@"\n' > gyp
  chmod +x gyp
}

ALL="libcxx rangev3 zlib xz iconv opus openssl openal ffmpeg qt gyp"
STAGES="${*:-$ALL}"
for s in $STAGES; do stage "$s" "do_$s"; done
echo "deps OK"
