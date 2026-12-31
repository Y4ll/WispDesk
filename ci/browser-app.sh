#!/usr/bin/env bash
# The trimmed browser's app and PKG. Run after ci/browser-webkit.sh in the same job (it links the WebKit
# build folder). Output: orbisweb/out/OrbisWeb-vXX.YY.pkg and out/tamanos.md (the processes' sizes).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ln -sfn "$ROOT/orbisweb" "$HOME/wisp"
export WISP_JOBS="$(nproc)"
source "$HOME/wisp/scripts/env.sh"
# the kit's functions OrbisWeb adds (the patch was made against an unpublished kit commit: 3way)
if ! git -C "$HOME/ps4-kit" apply --reverse --check "$ROOT/orbisweb/patches/ps4-kit/ps4-kit-wisp.patch" 2>/dev/null; then
    git -C "$HOME/ps4-kit" apply --3way "$ROOT/orbisweb/patches/ps4-kit/ps4-kit-wisp.patch"
fi
# (without its link test: it links without the kit's runtime, which is where getentropy comes from)
bash "$HOME/wisp/scripts/build-archive.sh" bzip2 xz zstd lz4 libarchive
bash "$HOME/wisp/scripts/build-aria2.sh"
bash "$HOME/wisp/scripts/get-noto-fonts.sh"
# RapidJSON and fmt (used header-only: extensions.cpp, FMT_HEADER_ONLY)
cp -r /usr/include/rapidjson /usr/include/fmt "$WISP_SYSROOT/include/"
# RapidJSON 1.1.0 assigns to a const member, which clang refuses: take that operator out
sed -i '/GenericStringRef& operator=(const GenericStringRef& rhs) { s = rhs.s; length = rhs.length; }/d' \
    "$WISP_SYSROOT/include/rapidjson/document.h"
# libpng installs as liblibpng16_static.a here; the link line asks for -lpng16
ln -sf liblibpng16_static.a "$PS4_SYSROOT/lib/libpng16.a"
# libgcrypt (McEliece) and OpenSSL (curve448) both define a global gf_mul: rename libgcrypt's (its own uses
# are all inside the archive, and are renamed with it)
objcopy --redefine-sym gf_mul=wisp_gcry_gf_mul "$WISP_SYSROOT/lib/libgcrypt.a"
WISP_VERSION="${WISP_VERSION:-00.01}" bash "$HOME/wisp/app/build.sh"

# Program image of each process (the PT_LOAD segments' size in memory): what it takes from the shared pool
{
    echo "| Proceso | Imagen en memoria (MiB) | eboot (MiB) |"
    echo "|---|---|---|"
    total=0
    for t in wisp wisp_web wisp_net; do
        b=0
        for s in $(readelf -lW "$WB/build/app/$t" | awk '$1 == "LOAD" { print $6 }'); do b=$((b + s)); done
        total=$((total + b))
        e=$(stat -c %s "$WB/build/app/${t}_eboot/eboot.bin")
        awk -v n="$t" -v b="$b" -v e="$e" 'BEGIN { printf "| %s | %.1f | %.1f |\n", n, b/1048576, e/1048576 }'
    done
    awk -v b="$total" 'BEGIN { printf "| total | %.1f | |\n", b/1048576 }'
} > "$ROOT/orbisweb/out/tamanos.md"
cat "$ROOT/orbisweb/out/tamanos.md"
