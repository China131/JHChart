#!/usr/bin/env bash
set -euo pipefail

# Build and launch the Demo on an already booted iPhone simulator.
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
device="${1:-booted}"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/jhchart-gallery.XXXXXX")"
bundle="org.jhchart.gallery"
trap 'rm -rf "$scratch"' EXIT

xcodebuild -project "$repo/JHChartDemo.xcodeproj" -scheme JHChartDemo -configuration Debug \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$scratch/build" \
    CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$bundle" build > "$scratch/build.log" 2>&1 || {
    tail -60 "$scratch/build.log" >&2
    exit 1
}

app="$scratch/build/Build/Products/Debug-iphonesimulator/JHChartDemo.app"
xcrun simctl install "$device" "$app"
container="$(xcrun simctl get_app_container "$device" "$bundle" data)"
gallery="$container/Documents/gallery"
xcrun simctl terminate "$device" "$bundle" >/dev/null 2>&1 || true
# Reset only this export app's previous captures.
rm -rf "$gallery"
SIMCTL_CHILD_TZ=UTC xcrun simctl launch "$device" "$bundle" --export-gallery \
    -AppleLanguages '(en)' -AppleLocale en_US

# Wait for the app to write the marker, then require every README image to exist.
for ((attempt=0; attempt<30; attempt++)); do
    [[ ! -f "$gallery/complete" ]] || break
    sleep 1
done
if [[ ! -f "$gallery/complete" ]]; then
    printf 'The gallery export did not finish. See the simulator log for JHChart gallery errors.\n' >&2
    exit 1
fi
python3 - "$repo" "$gallery" <<'PY'
from pathlib import Path
import re
import shutil
import struct
import sys

repo, export = map(Path, sys.argv[1:])
destination = repo / "docs/previews/en"
readme = (repo / "README.md").read_text()
expected = set(re.findall(r'src="docs/previews/en/([^"]+\.png)"', readme))
actual = {image.name for image in export.glob("*.png")}
if not expected or actual != expected:
    raise SystemExit(f"Capture mismatch. Missing: {expected - actual}. Extra: {actual - expected}.")

for name in sorted(expected):
    image = export / name
    with image.open("rb") as stream:
        header = stream.read(24)
    if len(header) != 24 or header[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit(f"Invalid PNG: {name}")
    width, height = struct.unpack(">II", header[16:24])
    if width != 800 or height < 400:
        raise SystemExit(f"Unexpected dimensions for {name}: {width} × {height}")
destination.mkdir(parents=True, exist_ok=True)
for name in sorted(expected):
    shutil.copyfile(export / name, destination / name)
print(f"Updated {len(expected)} gallery images.")
PY
xcrun simctl terminate "$device" "$bundle"
