#!/usr/bin/env bash
# Builds out/WispDesk-Mem<size>.pkg for each flexible pool size. Needs PacBrew's ps4-openorbis, clang 21
# and ps4-kit at ~/ps4-kit with its libc++ built (.github/workflows/memprobe.yml does all of it).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HOME/ps4-kit/toolchain/env.sh"
mkdir -p "$PSB/out" "$HERE/../out"
n=2
for mib in 512 640 768; do
    B="$PSB/build/memprobe-$mib"
    STAGE="$B/stage"
    rm -rf "$B"
    mkdir -p "$STAGE/sce_sys"
    ps4_cmake -S "$HERE" -B "$B" -G Ninja -DFLEX_MIB="$mib"
    ninja -C "$B" -j"$JOBS"
    # the parent's own parameters must have replaced the kit's weak ones
    llvm-nm-"$CLANG_VER" "$B/parent/parent" | grep -E ' [Dd] _sceKernelMemParam$'
    eboot() { find "$B" -type f -path "*/$1_eboot/eboot.bin" | head -1; }
    cp "$(eboot parent)" "$STAGE/eboot.bin"
    for p in ui net web win; do cp "$(eboot $p)" "$STAGE/$p.bin"; done
    cp "$HERE/sce_sys/icon0.png" "$STAGE/sce_sys/"
    PKG="$(NO_RIGHT_SPRX=1 bash "$PS4_KIT/scripts/make-pkg.sh" "$STAGE" "WISD0000$n" "WispDesk Mem $mib" 00.02 "WISPMEM$mib" "$PSB/out" | tail -1)"
    cp "$PKG" "$HERE/../out/WispDesk-Mem$mib.pkg"
    n=$((n + 1))
done
ls -l "$HERE"/../out/
