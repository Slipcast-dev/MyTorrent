#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"
mkdir -p build
artifact_dir="$(mktemp -d "$ROOT_DIR/build/ipa.XXXXXX")"
trap 'rm -rf -- "$artifact_dir"' EXIT

if [[ "${1:-}" != "--reuse-core" ]]; then
  ./Scripts/build_core.sh --device-only
fi

product_dir="$artifact_dir/DerivedData/Build/Products/Release-iphoneos"
if [[ "${MYTORRENT_DEVICE_SDK_BUILD:-0}" == "1" ]]; then
  # Xcode 15 on Intel may have a usable device SDK but no eligible generic
  # destination. Build the installed SDK's device target directly.
  xcodebuild -quiet -project MyTorrent.xcodeproj -target MyTorrent -configuration Release \
    -sdk iphoneos -arch arm64 CODE_SIGNING_ALLOWED=NO \
    CONFIGURATION_BUILD_DIR="$product_dir" OBJROOT="$artifact_dir/Intermediates" \
    SYMROOT="$artifact_dir/DerivedData/Build/Products" build
else
  xcodebuild -quiet -project MyTorrent.xcodeproj -scheme MyTorrent -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$artifact_dir/DerivedData" \
    CODE_SIGNING_ALLOWED=NO build
fi

app="$product_dir/MyTorrent.app"
test -f "$app/MyTorrent"
plutil -lint "$app/Info.plist"
mkdir -p "$artifact_dir/Payload"
ditto --norsrc "$app" "$artifact_dir/Payload/MyTorrent.app"
ditto -c -k --norsrc --keepParent "$artifact_dir/Payload" "$artifact_dir/MyTorrent.ipa"
unzip -tq "$artifact_dir/MyTorrent.ipa"
mv -f "$artifact_dir/MyTorrent.ipa" "$ROOT_DIR/MyTorrent.ipa"
shasum -a 256 MyTorrent.ipa > SHA256SUMS.txt
cat SHA256SUMS.txt
