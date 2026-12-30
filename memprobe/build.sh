#!/usr/bin/env bash
# Builds out/WispDesk-MemProbe.pkg (title WISD00001). Needs PacBrew's ps4-openorbis, clang 21 and
# ps4-kit at ~/ps4-kit with its libc++ built (.github/workflows/memprobe.yml does all of it).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
source "$HOME/ps4-kit/toolchain/env.sh"
B="$PSB/build/memprobe"
STAGE="$B/stage"
rm -rf "$B"
mkdir -p "$STAGE/sce_sys" "$PSB/out" "$HERE/../out"
ps4_cmake -S "$HERE" -B "$B" -G Ninja
ninja -C "$B" -j"$JOBS"
# ps4_kit_add_eboot writes each target's eboot.bin under <name>_eboot/
eboot() { find "$B" -type f -path "*/$1_eboot/eboot.bin" | head -1; }
cp "$(eboot parent)" "$STAGE/eboot.bin"
for n in ui net web; do cp "$(eboot $n)" "$STAGE/$n.bin"; done
cp "$HERE/sce_sys/icon0.png" "$STAGE/sce_sys/"
PKG="$(NO_RIGHT_SPRX=1 bash "$PS4_KIT/scripts/make-pkg.sh" "$STAGE" WISD00001 "WispDesk MemProbe" 00.01 WISPMEMPROBE "$PSB/out" | tail -1)"
cp "$PKG" "$HERE/../out/WispDesk-MemProbe.pkg"
ls -l "$HERE/../out/WispDesk-MemProbe.pkg"
