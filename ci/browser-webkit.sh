#!/usr/bin/env bash
# The trimmed browser's WebKit: no JIT, media, WebGL or WebGPU. Run after ci/browser-deps.sh's results
# are in place (the workflow restores them from the cache).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ln -sfn "$ROOT/orbisweb" "$HOME/wisp"
export WISP_JOBS="$(nproc)"
source "$HOME/wisp/scripts/env.sh"
bash "$HOME/wisp/scripts/setup-tree.sh"
ln -sf "$(command -v glib-compile-resources)" "$WB/host/bin/glib-compile-resources"

W="$WISP_SRC/WebKit"
if [ ! -d "$W/.git" ]; then
    mkdir -p "$W"
    curl -fsSL --retry 4 https://wpewebkit.org/releases/wpewebkit-2.54.2.tar.xz | tar xJ -C "$W" --strip-components=1
    cd "$W"
    git init -q -b wisp
    git config user.name ci
    git config user.email ci@localhost
    git add -A -f
    git commit -qm "wpewebkit 2.54.2"
    git am -q "$ROOT"/orbisweb/patches/webkit/*.patch
    cd "$ROOT"
    rm -rf "$W/.git/objects"   # disk space; nothing commits after this
fi

# the workflow restores a finished build folder when nothing that shapes it changed
if [ -f "$WB/build/webkit-wasm/libwisp-webkit.a" ]; then
    echo "WebKit: build folder from the cache"
    exit 0
fi

export WISP_WEBKIT_MEDIA=0 WISP_WEBKIT_JIT=0 WISP_WEBKIT_WEBGL=0 WISP_WEBKIT_WEBGPU=0
# (stops in time for the workflow to save ccache; the next run goes on from there)
if ! timeout 310m bash "$HOME/wisp/scripts/build-webkit.sh"; then
    echo "---- last errors"
    grep -hE -A6 "error:|^FAILED|CMake Error" "$WISP_LOGS"/webkit-wasm-*.log | cut -c1-400 | head -80 || true
    tail -5 "$WISP_LOGS"/webkit-wasm-build.log 2>/dev/null | cut -c1-200 || true
    exit 1
fi
bash "$HOME/wisp/scripts/pack-webkit.sh"
