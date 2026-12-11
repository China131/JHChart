#!/bin/sh
# Compare UIKit rendering times for the current code and any Git ref on the same Mac. Write results as CSV.
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
build=$(mktemp -d "${TMPDIR:-/tmp}/jhchart-benchmark.XXXXXX")
trap 'rm -rf "$build"' EXIT HUP INT TERM

source="$root/JHChartDemo/JHChart"
if [ "${1:-}" = "--ref" ]; then
  ref=${2:?Specify a Git ref after --ref}
  git -C "$root" archive --format=tar "$ref" JHChartDemo/JHChart > "$build/source.tar"
  tar -xf "$build/source.tar" -C "$build"
  source="$build/JHChartDemo/JHChart"
  shift 2
fi

sdk=$(xcrun --sdk macosx --show-sdk-path)
catalyst="$sdk/System/iOSSupport"
arch=$(uname -m)
benchmark="$build/benchmark"
if [ "${2:-}" = frame-callbacks ]; then
  bundle="$build/JHChartBenchmark.app"
  mkdir -p "$bundle/Contents/MacOS"
  benchmark="$bundle/Contents/MacOS/JHChartBenchmark"
  cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>JHChartBenchmark</string>
<key>CFBundleIdentifier</key><string>com.jhchart.benchmark</string>
<key>CFBundleName</key><string>JHChart Benchmark</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
fi
xcrun clang -O2 -fobjc-arc -target "$arch-apple-ios14.0-macabi" -isysroot "$sdk" \
  -isystem "$catalyst/usr/include" -iframework "$catalyst/System/Library/Frameworks" \
  -F"$catalyst/System/Library/Frameworks" -L"$catalyst/usr/lib" \
  -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -weak_framework Accessibility \
  -I "$source" "$root/benchmarks/JHChartBenchmark.m" "$source"/*.m -o "$benchmark"
if [ "${JHCHART_BENCHMARK_MEMORY:-0}" = 1 ]; then
  /usr/bin/time -l "$benchmark" "$@"
else
  "$benchmark" "$@"
fi
