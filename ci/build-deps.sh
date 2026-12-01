#!/usr/bin/env bash
# Builds all third-party libraries for tdesktop 1.8.15 (OS X 10.8/10.9 target)
# on a modern macOS GitHub runner (Intel, x86_64).
set -euxo pipefail

export MACOSX_DEPLOYMENT_TARGET=10.8
export MAKE_THREADS_CNT="-j$(sysctl -n hw.ncpu)"
MINV="-mmacosx-version-min=10.8"
# Old third-party code vs. modern clang: do not fail on new warnings/errors-as-warnings.
export CFLAGS="$MINV -Wno-error -Wno-implicit-function-declaration -Wno-int-conversion -Wno-incompatible-pointer-types"
export CPPFLAGS="$MINV"
export LDFLAGS="$MINV"

REPO="$(cd "$(dirname "$0")/.." && pwd)"
LIBS="$(cd "$REPO/.." && pwd)/Libraries"   # == <(libs_loc) used by gyp
mkdir -p "$LIBS"
sudo mkdir -p /usr/local/lib /usr/local/include /usr/local/tdesktop
sudo chown -R "$(id -u)" /usr/local/lib /usr/local/include /usr/local/tdesktop
cd "$LIBS"

# ---- libc++ / libc++abi 17 built for OS X 10.8, linked statically into the app ----
if [ ! -f /usr/local/libcxx/lib/libc++.a ]; then
  sudo mkdir -p /usr/local/libcxx && sudo chown -R "$(id -u)" /usr/local/libcxx
  git clone --depth 1 --branch llvmorg-17.0.6 https://github.com/llvm/llvm-project llvm
  cmake -G Ninja -S llvm/runtimes -B llvm-build -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr/local/libcxx -DCMAKE_OSX_DEPLOYMENT_TARGET=10.8 \
    -DLLVM_ENABLE_RUNTIMES="libcxx;libcxxabi" \
    -DLIBCXX_ENABLE_SHARED=OFF -DLIBCXXABI_ENABLE_SHARED=OFF \
    -DLIBCXX_ENABLE_FILESYSTEM=OFF -DLIBCXX_INCLUDE_TESTS=OFF -DLIBCXX_INCLUDE_BENCHMARKS=OFF \
    -DLIBCXXABI_INCLUDE_TESTS=OFF -DLIBCXXABI_USE_LLVM_UNWINDER=OFF
  ninja -C llvm-build cxx cxxabi && ninja -C llvm-build install-cxx install-cxxabi
  rm -rf llvm llvm-build
fi

# ---- range-v3 (header only) ----
[ -d range-v3 ] || git clone --depth 1 --branch 0.9.1 https://github.com/ericniebler/range-v3

# ---- xz ----
if [ ! -f /usr/local/lib/liblzma.a ]; then
  curl -fsSL https://github.com/tukaani-project/xz/releases/download/v5.2.12/xz-5.2.12.tar.gz | tar xz
  (cd xz-5.2.12 && ./configure --disable-shared --enable-static && make $MAKE_THREADS_CNT && make install)
fi

# ---- zlib ----
if [ ! -f /usr/local/lib/libz.a ]; then
  curl -fsSL https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz | tar xz
  (cd zlib-1.3.1 && ./configure --static && make $MAKE_THREADS_CNT && make install)
fi

# ---- OpenSSL 1.0.2u (API compatible with the 1.0.1 the code expects; static, in-tree) ----
if [ ! -f openssl/libssl.a ]; then
  rm -rf openssl
  git clone --depth 1 --branch OpenSSL_1_0_2u https://github.com/openssl/openssl
  (cd openssl && ./Configure darwin64-x86_64-cc -static no-asm $MINV && make build_libs $MAKE_THREADS_CNT)
fi

# ---- opus ----
if [ ! -f /usr/local/lib/libopus.a ]; then
  git clone --depth 1 --branch v1.3 https://github.com/xiph/opus
  (cd opus && ./autogen.sh && ./configure --disable-shared --enable-static && make $MAKE_THREADS_CNT && make install)
fi

# ---- libiconv ----
if [ ! -f /usr/local/lib/libiconv.a ]; then
  curl -fsSL --retry 5 --retry-delay 5 https://ftpmirror.gnu.org/libiconv/libiconv-1.17.tar.gz | tar xz
  (cd libiconv-1.17 && ./configure --enable-static --disable-shared && make $MAKE_THREADS_CNT && make install)
fi

# ---- FFmpeg 3.4 (same minimal codec set as docs/building-xcode.md) ----
if [ ! -f /usr/local/lib/libavcodec.a ]; then
  git clone --depth 1 --branch release/3.4 https://github.com/FFmpeg/FFmpeg.git ffmpeg
  # take the exact --enable-* flag list from the official build instructions
  FFFLAGS=$(awk '/\.\/configure --prefix=\/usr\/local \\$/{f=1;next} f&&/^    --/{gsub(/ *\\$/,"");print $1} f&&!/^    --/{f=0}' "$REPO/docs/building-xcode.md" | grep -v -- '--prefix\|--extra-' | tr '\n' ' ')
  (cd ffmpeg && PKG_CONFIG_PATH=/usr/local/lib/pkgconfig ./configure --prefix=/usr/local \
      --extra-cflags="$MINV -Wno-error" --extra-cxxflags="$MINV" --extra-ldflags="$MINV" \
      --disable-yasm $FFFLAGS && make $MAKE_THREADS_CNT && make install)
fi

# ---- OpenAL Soft 1.19 ----
if [ ! -f /usr/local/lib/libopenal.a ]; then
  git clone --depth 1 --branch openal-soft-1.19.0 https://github.com/kcat/openal-soft
  mkdir -p openal-soft/build && (cd openal-soft/build && \
    LDFLAGS='-stdlib=libc++' cmake -DALSOFT_EXAMPLES=OFF -DALSOFT_UTILS=OFF -DLIBTYPE=STATIC \
      -DCMAKE_OSX_DEPLOYMENT_TARGET=10.8 -DCMAKE_POLICY_VERSION_MINIMUM=3.5 .. && \
    make $MAKE_THREADS_CNT && make install)
fi

# ---- Qt 5.6.2 (qtbase + qtimageformats) with tdesktop's patch ----
QT=/usr/local/tdesktop/Qt-5.6.2
if [ ! -x "$QT/bin/qmake" ]; then
  mkdir -p qt5_6_2 && cd qt5_6_2
  BASE=https://download.qt.io/archive/qt/5.6/5.6.2/submodules
  curl -fsSL $BASE/qtbase-opensource-src-5.6.2.tar.xz | tar xJ
  curl -fsSL $BASE/qtimageformats-opensource-src-5.6.2.tar.xz | tar xJ
  (cd qtbase-opensource-src-5.6.2 && patch -p1 < "$REPO/Telegram/Patches/qtbase_5_6_2.diff" && \
    python3 -c '
p = "src/corelib/tools/qsimd_p.h"
s = open(p).read()
s = s.replace("static inline __attribute__((always_inline))\nunsigned _bit_scan_reverse", "#ifndef _bit_scan_reverse\nstatic inline __attribute__((always_inline))\nunsigned _bit_scan_reverse", 1)
s = s.replace("asm(\"bsf %1, %0\" : \"=r\" (result) : \"r\" (val));\n    return result;\n}", "asm(\"bsf %1, %0\" : \"=r\" (result) : \"r\" (val));\n    return result;\n}\n#endif", 1)
open(p, "w").write(s)
' && \
    ./configure -prefix "$QT" -release -opensource -confirm-license -static -opengl desktop \
      -no-openssl -securetransport -nomake examples -nomake tests -platform macx-clang \
      QMAKE_CFLAGS+="-Wno-everything -Wno-error" \
      QMAKE_CXXFLAGS+="-Wno-everything -Wno-error" \
      QMAKE_OBJECTIVE_CFLAGS+="-Wno-everything -Wno-error" && \
    make $MAKE_THREADS_CNT && make install)
  (cd qtimageformats-opensource-src-5.6.2 && "$QT/bin/qmake" && make $MAKE_THREADS_CNT && make install)
  cd "$LIBS"
fi


# ---- gyp (python3 fork) with tdesktop's xcode generator patch (best effort) ----
if [ ! -x gyp/gyp ]; then
  rm -rf gyp && git clone --depth 1 https://github.com/nodejs/gyp-next gyp
  (cd gyp && git apply --3way --include='pylib/gyp/generator/xcode.py' "$REPO/Telegram/Patches/gyp.diff" || \
     echo "WARNING: xcode.py patch did not apply cleanly; see ci/NOTES.md")
  printf '#!/bin/sh\nexec env PYTHONPATH="%s/gyp/pylib" python3 -m gyp "$@"\n' "$LIBS" > gyp/gyp
  chmod +x gyp/gyp
fi
echo "deps OK"
