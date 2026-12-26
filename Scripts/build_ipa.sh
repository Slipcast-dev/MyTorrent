#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"
mkdir -p build
artifact_dir="$(mktemp -d "$ROOT_DIR/build/ipa.XXXXXX")"
trap 'rm -rf -- "$artifact_dir"' EXIT

if [[ "${1:-}" != "--reuse-core" ]]; then
  ./Scripts/build_core.sh
fi

xcodebuild -quiet -project MyTorrent.xcodeproj -scheme MyTorrent -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$artifact_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO build

app="$artifact_dir/DerivedData/Build/Products/Release-iphoneos/MyTorrent.app"
test -f "$app/MyTorrent"
plutil -lint "$app/Info.plist"
mkdir -p "$artifact_dir/Payload"
ditto --norsrc "$app" "$artifact_dir/Payload/MyTorrent.app"
ditto -c -k --norsrc --keepParent "$artifact_dir/Payload" "$artifact_dir/MyTorrent.ipa"
unzip -tq "$artifact_dir/MyTorrent.ipa"
mv -f "$artifact_dir/MyTorrent.ipa" "$ROOT_DIR/MyTorrent.ipa"
shasum -a 256 "$ROOT_DIR/MyTorrent.ipa"
