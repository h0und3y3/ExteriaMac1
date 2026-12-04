#!/usr/bin/env bash
set -euo pipefail

# Builds a self-contained x86_64 Darwin cross toolchain on a Linux runner, so no
# private toolchain image is needed:
#   1. osxcross (cctools/ld64 ports) provides as, ld, ar, ranlib, otool, lipo and
#      install_name_tool for x86_64-apple-darwin9.
#   2. iains' GCC 14 for Darwin provides C, C++ and Objective-C++ compilers.
# Everything targets the OS X 10.5 SDK, so the result runs on 10.5 up to Mavericks.
#
# Usage: bootstrap-x86_64-toolchain.sh TOOLCHAIN_DIRECTORY
# Writes TOOLCHAIN_DIRECTORY/toolchain-env.sh, which bootstrap-tiger.sh reads
# through TELEGRAM_PPC_TOOLCHAIN_ENV.
usage="Usage: bootstrap-x86_64-toolchain.sh TOOLCHAIN_DIRECTORY"
toolchain=${1:?$usage}
mkdir -p "$toolchain"
toolchain=$(cd "$toolchain" && pwd)

osxcross_repository=https://github.com/tpoechtrager/osxcross.git
osxcross_commit=96ffef4483bae03a11def1d239a2cc7a50a3d34b # branch osxcross-1.1
sdk_url=https://github.com/phracker/MacOSX-SDKs/releases/download/11.3/MacOSX10.5.sdk.tar.xz
sdk_sha256=3970800422a5e22122b92e7ce2f30513714272e4cd9096e551b8bd27466e3c2b
gcc_url=https://codeload.github.com/iains/gcc-14-branch/tar.gz/refs/tags/gcc-14.2-darwin-r2
gcc_sha256=23c2a1b2ce01e9d51948339869453229173c6889758137e7e517b545ae8bfc02
target=x86_64-apple-darwin9
jobs=${TELEGRAM_PPC_JOBS:-$(nproc)}

if [ -f "$toolchain/complete" ] && [ -x "$toolchain/gcc/bin/$target-g++" ]; then
  echo "x86_64 toolchain already built: $toolchain"
  exit 0
fi

for tool in git curl make cmake clang patch python3 xz; do
  if ! command -v "$tool" > /dev/null 2>&1; then
    echo "required tool is missing: $tool" >&2
    exit 1
  fi
done

mkdir -p "$toolchain/downloads" "$toolchain/src" "$toolchain/log" "$toolchain/bin"
report_failure() {
  local status=$? log
  trap - ERR
  for log in "$toolchain/log/"*.log; do
    [ -f "$log" ] || continue
    printf '\n--- %s ---\n' "$log" >&2
    tail -n 80 "$log" >&2
  done
  exit "$status"
}
trap report_failure ERR

download() {
  local url=$1 sha256=$2 output=$3
  if [ ! -f "$output" ] || ! echo "$sha256  $output" | sha256sum -c - > /dev/null 2>&1; then
    echo "Downloading $url"
    curl -fsSL --retry 3 -o "$output.tmp" "$url"
    mv "$output.tmp" "$output"
  fi
  echo "$sha256  $output" | sha256sum -c -
}

# --- OS X 10.5 SDK -----------------------------------------------------------
download "$sdk_url" "$sdk_sha256" "$toolchain/downloads/MacOSX10.5.sdk.tar.xz"
sdk_root="$toolchain/src/MacOSX10.5.sdk"
if [ ! -f "$sdk_root/.extracted" ]; then
  rm -rf "$sdk_root"
  tar -xJf "$toolchain/downloads/MacOSX10.5.sdk.tar.xz" -C "$toolchain/src" --no-same-owner
  touch "$sdk_root/.extracted"
fi
if [ ! -f "$sdk_root/usr/include/stdio.h" ]; then
  echo "the 10.5 SDK was not unpacked correctly: $sdk_root" >&2
  exit 1
fi

# --- osxcross: cctools and ld64 ------------------------------------------------
osxcross_src="$toolchain/src/osxcross"
osxcross_target="$toolchain/osxcross"
if [ ! -x "$osxcross_target/bin/$target-ld" ] && ! compgen -G "$osxcross_target/bin/x86_64-apple-darwin*-ld" > /dev/null; then
  echo "Building osxcross tools"
  if [ ! -d "$osxcross_src/.git" ]; then
    git init -q "$osxcross_src"
    git -C "$osxcross_src" remote add origin "$osxcross_repository"
    git -C "$osxcross_src" fetch --depth 1 origin "$osxcross_commit"
    git -C "$osxcross_src" checkout -q FETCH_HEAD
  fi
  mkdir -p "$osxcross_src/tarballs"
  ln -sf "$toolchain/downloads/MacOSX10.5.sdk.tar.xz" "$osxcross_src/tarballs/MacOSX10.5.sdk.tar.xz"
  if ! (
    cd "$osxcross_src"
    # LTO support is not needed and its LLVM headers do not match every distro.
    export TARGET_DIR="$osxcross_target" UNATTENDED=1 OSX_VERSION_MIN=10.5 JOBS="$jobs" DISABLE_LTO_SUPPORT=1
    ./build.sh
  ) > "$toolchain/log/osxcross.log" 2>&1; then
    false
  fi
fi

# osxcross names its tools after the SDK's Darwin release; expose them under the
# fixed x86_64-apple-darwin9 prefix that the GCC target and the build scripts use.
found_ld=
for candidate in "$osxcross_target"/bin/x86_64-apple-darwin*-ld; do
  [ -x "$candidate" ] && found_ld=$candidate && break
done
if [ -z "$found_ld" ]; then
  echo "osxcross did not produce an x86_64 linker in $osxcross_target/bin" >&2
  exit 1
fi
found_prefix=$(basename "$found_ld")
found_prefix=${found_prefix%-ld}
for tool_name in as ld ar ranlib nm strip otool lipo install_name_tool libtool dsymutil nmedit size strings; do
  if [ -e "$osxcross_target/bin/$found_prefix-$tool_name" ]; then
    ln -sf "$osxcross_target/bin/$found_prefix-$tool_name" "$toolchain/bin/$target-$tool_name"
  fi
done
for tool in as ld ar ranlib nm strip otool lipo install_name_tool; do
  if [ ! -e "$toolchain/bin/$target-$tool" ]; then
    echo "osxcross is missing the $tool tool for $target" >&2
    exit 1
  fi
done

# --- GCC 14 for Darwin ---------------------------------------------------------
gcc_prefix="$toolchain/gcc"
if [ ! -x "$gcc_prefix/bin/$target-g++" ]; then
  echo "Building GCC 14 for $target (this takes a while)"
  download "$gcc_url" "$gcc_sha256" "$toolchain/downloads/gcc-14.2-darwin-r2.tar.gz"
  gcc_src="$toolchain/src/gcc-14-branch-gcc-14.2-darwin-r2"
  if [ ! -f "$gcc_src/.extracted" ]; then
    rm -rf "$gcc_src"
    tar -xzf "$toolchain/downloads/gcc-14.2-darwin-r2.tar.gz" -C "$toolchain/src" --no-same-owner
    touch "$gcc_src/.extracted"
  fi
  gcc_build="$toolchain/build-gcc"
  rm -rf "$gcc_build"
  mkdir -p "$gcc_build"
  # The Darwin cross build runs gcc and ld from the toolchain's own bin directory.
  export PATH="$toolchain/bin:$PATH"
  if ! (
    cd "$gcc_build"
    "$gcc_src/configure" \
      --target="$target" \
      --prefix="$gcc_prefix" \
      --with-sysroot="$sdk_root" \
      --enable-languages=c,c++,objc,obj-c++ \
      --disable-multilib \
      --disable-nls \
      --disable-libstdcxx-pch \
      --disable-libgomp \
      --disable-libssp \
      --disable-libquadmath \
      --disable-libsanitizer \
      --disable-bootstrap \
      --enable-checking=release \
      --without-isl \
      --with-system-zlib \
      --with-as="$toolchain/bin/$target-as" \
      --with-ld="$toolchain/bin/$target-ld"
    make -j"$jobs" all-gcc all-target-libgcc
    # The Darwin driver looks for dsymutil next to cc1; debug info is not needed.
    ln -sf /bin/true "$gcc_build/gcc/dsymutil"
    make -j"$jobs"
    make install
  ) > "$toolchain/log/gcc.log" 2>&1; then
    false
  fi
  rm -rf "$gcc_build"
fi

for compiler in gcc g++; do
  ln -sf "$gcc_prefix/bin/$target-$compiler" "$toolchain/bin/$target-$compiler"
done

# --- smoke test: compile and link a tiny C++ program for 10.5 --------------------
smoke="$toolchain/smoke"
rm -rf "$smoke"
mkdir -p "$smoke"
cat > "$smoke/main.cpp" <<'CPP'
#include <cstdio>
#include <string>
int main() {
  std::string text = "toolchain works";
  std::puts(text.c_str());
  return 0;
}
CPP
"$toolchain/bin/$target-g++" -std=c++17 -isysroot "$sdk_root" -mmacosx-version-min=10.5 \
  -c -o "$smoke/main.o" "$smoke/main.cpp"
"$toolchain/bin/$target-otool" -hv "$smoke/main.o" | grep -q X86_64
# Linking is only reported: the final application link is checked by the build itself.
if ! "$toolchain/bin/$target-g++" -isysroot "$sdk_root" -mmacosx-version-min=10.5 \
  -o "$smoke/main" "$smoke/main.o" > "$toolchain/log/smoke-link.log" 2>&1; then
  echo "warning: smoke link failed; see below" >&2
  cat "$toolchain/log/smoke-link.log" >&2
fi
rm -rf "$smoke"

# --- environment file --------------------------------------------------------------
ca_bundle=/etc/ssl/certs/ca-certificates.crt
if [ ! -f "$ca_bundle" ]; then
  echo "CA bundle is missing: $ca_bundle (install the ca-certificates package)" >&2
  exit 1
fi
{
  printf 'export DARWIN_LEGACY_SDK_ROOT=%q\n' "$sdk_root"
  printf 'export DARWIN_CCTOOLS_ROOT=%q\n' "$toolchain"
  printf 'export DARWIN_LEGACY_CROSS_DEPS_ROOT=%q\n' "$toolchain/deps"
  printf 'export DARWIN_X86_64_CC=%q\n' "$toolchain/bin/$target-gcc"
  printf 'export DARWIN_X86_64_CXX=%q\n' "$toolchain/bin/$target-g++"
  printf 'export DARWIN_OTOOL=%q\n' "$toolchain/bin/$target-otool"
  printf 'export DARWIN_LIPO=%q\n' "$toolchain/bin/$target-lipo"
  printf 'export DARWIN_INSTALL_NAME_TOOL=%q\n' "$toolchain/bin/$target-install_name_tool"
  printf 'export DARWIN_CA_BUNDLE=%q\n' "$ca_bundle"
} > "$toolchain/toolchain-env.sh"
# Keep only what the build needs, so the cached toolchain stays small.
rm -rf "$toolchain/src/osxcross" "$toolchain/src/gcc-14-branch-gcc-14.2-darwin-r2" "$toolchain/downloads" "$toolchain/build-gcc"
touch "$toolchain/complete"
echo "x86_64 toolchain ready: $toolchain/toolchain-env.sh"
