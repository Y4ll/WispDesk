#!/usr/bin/env bash
# Prepares on a clean Ubuntu 24.04 what orbisweb/scripts/build-deps.sh takes from its author's PC
# (source tarballs, an ICU host build, zlib/libpng/OpenSSL in ps4-kit's sysroot, Khronos headers),
# then runs it. Needs PacBrew's ps4-openorbis, clang 21 and ps4-kit at ~/ps4-kit with libc++ built.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ln -sfn "$ROOT/orbisweb" "$HOME/wisp"
export WISP_JOBS="$(nproc)"
source "$HOME/wisp/scripts/env.sh"
S="$WISP_SRC"
mkdir -p "$S" "$PSB/src" "$PS4_SYSROOT/lib/pkgconfig"

get() {  # get <url> [file name]
    local f="$S/${2:-${1##*/}}"
    [ -s "$f" ] || curl -fsSL --retry 4 --retry-all-errors -o "$f.part" "$1"
    [ -s "$f" ] || mv "$f.part" "$f"
}
GH=https://github.com
GNOME=https://download.gnome.org/sources
get $GH/google/brotli/archive/refs/tags/v1.1.0.tar.gz brotli-1.1.0.tar.gz
get $GH/libexpat/libexpat/releases/download/R_2_7_1/expat-2.7.1.tar.xz
get $GH/libffi/libffi/releases/download/v3.4.8/libffi-3.4.8.tar.gz
get $GH/PCRE2Project/pcre2/releases/download/pcre2-10.45/pcre2-10.45.tar.bz2
get $GNOME/glib/2.86/glib-2.86.5.tar.xz
get $GH/rockdaboot/libpsl/releases/download/0.21.5/libpsl-0.21.5.tar.gz
get $GH/nghttp2/nghttp2/releases/download/v1.65.0/nghttp2-1.65.0.tar.xz
get https://sqlite.org/2025/sqlite-autoconf-3500100.tar.gz
get $GNOME/libsoup/3.6/libsoup-3.6.6.tar.xz
get $GNOME/glib-networking/2.80/glib-networking-2.80.1.tar.xz
get $GNOME/libxml2/2.14/libxml2-2.14.4.tar.xz
get https://ftp.gnu.org/gnu/libtasn1/libtasn1-4.21.0.tar.gz
get https://gnupg.org/ftp/gcrypt/libgpg-error/libgpg-error-1.61.tar.bz2
get https://gnupg.org/ftp/gcrypt/libgcrypt/libgcrypt-1.12.4.tar.bz2
get https://downloads.sourceforge.net/project/freetype/freetype2/2.13.3/freetype-2.13.3.tar.xz
get $GH/harfbuzz/harfbuzz/releases/download/11.2.1/harfbuzz-11.2.1.tar.xz
get https://www.freedesktop.org/software/fontconfig/release/fontconfig-2.16.0.tar.xz
get $GH/libjpeg-turbo/libjpeg-turbo/releases/download/3.1.0/libjpeg-turbo-3.1.0.tar.gz
get https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.5.0.tar.gz
get $GH/xkbcommon/libxkbcommon/archive/refs/tags/xkbcommon-1.10.0.tar.gz xkbcommon-1.10.0.tar.gz
get $GH/anholt/libepoxy/archive/refs/tags/1.5.10.tar.gz libepoxy-1.5.10.tar.gz
get $GH/unicode-org/icu/releases/download/release-77-1/icu4c-77_1-src.tgz
get $GH/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz
get $GH/pnggroup/libpng/archive/refs/tags/v1.6.47.tar.gz libpng-1.6.47.tar.gz
get $GH/openssl/openssl/releases/download/openssl-3.0.16/openssl-3.0.16.tar.gz

# Khronos headers (b_base copies them from the kit's Mesa tree)
[ -d "$PSB/src/mesa/include" ] || {
    git clone -q --depth 1 --filter=blob:none --sparse -b mesa-26.0.8 https://gitlab.freedesktop.org/mesa/mesa.git "$PSB/src/mesa"
    git -C "$PSB/src/mesa" sparse-checkout set include
}

# ICU: the source where build-deps.sh looks for it, and a host build for its tools
if [ ! -x "$HOME/pschrome-build/build/icu-host/bin/icupkg" ]; then
    mkdir -p "$HOME/pschrome-build/src" "$HOME/pschrome-build/build/icu-host"
    tar xf "$S/icu4c-77_1-src.tgz" -C "$HOME/pschrome-build/src"
    (cd "$HOME/pschrome-build/build/icu-host" && "$HOME/pschrome-build/src/icu/source/configure" --disable-tests --disable-samples >/dev/null && make -j"$WISP_JOBS" >/dev/null)
fi

bash "$HOME/wisp/scripts/setup-tree.sh"

# zlib, libpng, OpenSSL into ps4-kit's sysroot
T="$WB/build/kitlibs"
mkdir -p "$T"
if [ ! -f "$PS4_SYSROOT/lib/libz.a" ]; then
    tar xf "$S/zlib-1.3.1.tar.gz" -C "$T"
    wisp_cmake -S "$T/zlib-1.3.1" -B "$T/z" -DCMAKE_INSTALL_PREFIX="$PS4_SYSROOT" -DZLIB_BUILD_EXAMPLES=OFF
    ninja -C "$T/z" zlibstatic
    cp "$T"/z/libz*.a "$PS4_SYSROOT/lib/libz.a"
    cp "$T/zlib-1.3.1/zlib.h" "$T/z/zconf.h" "$PS4_SYSROOT/include/"
    printf 'prefix=%s\nlibdir=${prefix}/lib\nincludedir=${prefix}/include\nName: zlib\nDescription: zlib\nVersion: 1.3.1\nLibs: -L${libdir} -lz\nCflags: -I${includedir}\n' "$PS4_SYSROOT" > "$PS4_SYSROOT/lib/pkgconfig/zlib.pc"
fi
if [ ! -f "$PS4_SYSROOT/lib/libpng16.a" ]; then
    tar xf "$S/libpng-1.6.47.tar.gz" -C "$T"
    wisp_cmake -S "$T/libpng-1.6.47" -B "$T/png" -DCMAKE_INSTALL_PREFIX="$PS4_SYSROOT" -DPNG_SHARED=OFF \
        -DPNG_TESTS=OFF -DPNG_TOOLS=OFF -DZLIB_LIBRARY="$PS4_SYSROOT/lib/libz.a" -DZLIB_INCLUDE_DIR="$PS4_SYSROOT/include"
    ninja -C "$T/png" install
fi
if [ ! -f "$PS4_SYSROOT/lib/libssl.a" ]; then
    tar xf "$S/openssl-3.0.16.tar.gz" -C "$T"
    # musl's strerror_r returns int even with _GNU_SOURCE
    sed -i 's/^#elif defined(_GNU_SOURCE)$/#elif defined(_GNU_SOURCE) \&\& !defined(__PS4__)/' "$T/openssl-3.0.16/crypto/o_str.c"
    (cd "$T/openssl-3.0.16" \
        && env CC=ps4-cc AR="llvm-ar-$CLANG_VER" RANLIB="llvm-ranlib-$CLANG_VER" ./Configure BSD-x86_64 \
            no-shared no-asm no-tests no-dso no-engine no-module no-afalgeng no-devcryptoeng \
            --prefix="$PS4_SYSROOT" --libdir=lib \
        && make -j"$WISP_JOBS" build_libs >/dev/null && make install_dev >/dev/null)
fi

bash "$HOME/wisp/scripts/build-deps.sh"
