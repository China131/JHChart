#!/bin/bash
# Build one optimized, offline-capable simulator host with all four libraries.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
cache=${PEER_CACHE:-"$HOME/Library/Caches/JHChartPeers"}
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
arch=${PEER_ARCH:-$(uname -m)}
target="$arch-apple-ios17.0-simulator"
out="$cache/build-$arch-$(xcrun --sdk iphonesimulator --show-sdk-version)"
mkdir -p "$out"
cd "$cache"

# Fetch source at an immutable revision, never run third-party build scripts.
source_at() {
    local name=${1##*/}
    if [[ ! -d "$name/.git" ]]; then
        git init -q "$name"
        git -C "$name" fetch --depth 1 "https://github.com/$1.git" "$2"
        git -C "$name" checkout --quiet --detach FETCH_HEAD
    fi
    [[ $(git -C "$name" rev-parse HEAD) == "$2" && -z $(git -C "$name" status --porcelain) ]] || {
        echo "Unexpected source at $cache/$name" >&2; exit 1;
    }
}
source_at ChartsOrg/Charts 1bad5469f57628782110b05996d4fa00473abf06
source_at kevinzhow/PNChart 75e54fe69609f3c2e446e6d8ff995977a273098a
source_at AppPear/ChartView df0b2641132b916fafe81b0c899014c01c7f98e8

swift=(-target "$target" -sdk "$sdk" -O -whole-module-optimization -swift-version 5 -module-cache-path "$out/modules")
objc=(-target "$target" -isysroot "$sdk" -O2 -fobjc-arc -fmodules -fmodules-cache-path="$out/modules")
# Compile directly from the SPM source roots. Neither library has another package dependency.
compile_swift() {
    local module=$1 dir=$2
    [[ -s "$out/$module.o" && -s "$out/$module.swiftmodule" && "$out/$module.o" -nt "$here/build.sh" ]] && return 0
    echo "Building $module"
    local sources=()
    while IFS= read -r -d '' file; do sources+=("$file"); done < <(find "$dir" -name '*.swift' -print0)
    xcrun swiftc "${swift[@]}" -parse-as-library -module-name "$module" -emit-module -emit-module-path "$out/$module.swiftmodule" -emit-object -o "$out/$module.o" "${sources[@]}"
}
compile_swift DGCharts Charts/Source/Charts
compile_swift SwiftUICharts ChartView/Sources/SwiftUICharts
echo "Building PNChart"
pn="$cache/PNChart"
mkdir -p "$out/pn"
if [[ ! -f "$out/pn.ready" || "$here/build.sh" -nt "$out/pn.ready" ]]; then
    (cd "$out/pn"; xcrun clang "${objc[@]}" -I "$pn" -I "$pn/PNChart" -c "$pn/PNChart/"*.m "$pn/UICountingLabel.m")
    touch "$out/pn.ready"
fi
if [[ ${1:-} = peers ]]; then exit 0; fi
bash "$here/link.sh" "$out" "$target" "$sdk" "$root" "${1:-work}"
