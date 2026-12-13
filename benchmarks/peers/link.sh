#!/bin/bash
# Build a named JHChart revision against the exact same adapters and peer binaries.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1; target=$2; sdk=$3; root=$4; version=$5
pn=$PWD/PNChart
lib=$root/JHChartDemo/JHChart
if [[ $version != work ]]; then
    version=$(git -C "$root" rev-parse --verify "$version^{commit}")
    mkdir -p "$out/$version"
    git -C "$root" archive "$version" JHChartDemo/JHChart JHChartDemo/JHChartSwiftUI | tar -xf - -C "$out/$version"
    lib="$out/$version/JHChartDemo/JHChart"
fi
obj=$out/$version/objc
app=$out/$version/PeerBench.app
mkdir -p "$app" "$obj"
cd "$obj"
echo "Building JHChart $version"
cc=(-target "$target" -isysroot "$sdk" -fobjc-arc -O2 -fmodules -fmodules-cache-path="$out/modules" -I "$lib" -I "$pn" -I "$pn/PNChart")
# Reuse objects between small optimizer iterations, invalidating on any public/private header change.
sources=()
objects=()
if [[ ! -e headers.ok ]] || [[ -n $(find "$lib" -name '*.h' -newer headers.ok -print -quit) ]]; then
    touch headers.ok
fi
for src in "$lib/"*.m "$here/Adapters.m"; do
    file=$(basename "$src" .m).o
    objects+=("$file")
    if [[ ! -e $file || $src -nt $file || headers.ok -nt $file || "$here/Adapters.h" -nt $file || "$here/link.sh" -nt $file ]]; then
        sources+=("$src")
    fi
done
if ((${#sources[@]})); then xcrun clang "${cc[@]}" -c "${sources[@]}"; fi
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.jhchart.PeerBench</string>
<key>CFBundleExecutable</key><string>PeerBench</string>
<key>CFBundleName</key><string>PeerBench</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>MinimumOSVersion</key><string>17.0</string>
<key>UILaunchScreen</key><dict/>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string></array>
</dict></plist>
PLIST
swift_sources=("$here"/*.swift)
if [[ -f "$lib/JHCombinedChart.h" ]]; then
    swift_sources+=(-D JH_SWIFTUI -I "$lib" "$lib/../JHChartSwiftUI/JHChartSwiftUI.swift")
fi
SDKROOT="$sdk" xcrun --sdk iphonesimulator swiftc -O -whole-module-optimization -target "$target" -sdk "$sdk" -swift-version 5 -parse-as-library \
    -module-cache-path "$out/modules" -I "$out" -import-objc-header "$here/Adapters.h" "${swift_sources[@]}" \
    "$out"/pn/*.o "${objects[@]}" "$out"/{DGCharts,SwiftUICharts}.o -framework QuartzCore -framework CoreText \
    -framework UIKit -framework Accessibility -o "$app/PeerBench"
codesign -f -s - "$app"
if [[ ${PEER_INSTALL:-1} == 1 ]]; then
    xcrun simctl install "${PEER_DEVICE:-booted}" "$app"
    echo "Installed $app"
fi
