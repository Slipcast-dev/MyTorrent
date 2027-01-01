#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR/CoreRust"

export IPHONEOS_DEPLOYMENT_TARGET=17.0

echo "Building mytorrent_core for aarch64-apple-ios..."
cargo build --locked --release --target aarch64-apple-ios

if [[ "${1:-}" != "--device-only" ]]; then
  echo "Building mytorrent_core for aarch64-apple-ios-sim..."
  cargo build --locked --release --target aarch64-apple-ios-sim
fi

mkdir -p "$ROOT_DIR/Frameworks"
framework="$ROOT_DIR/Frameworks/MyTorrentCore.xcframework"
staging="$(mktemp -d "$ROOT_DIR/Frameworks/.stage.XXXXXX")"
trap 'rm -rf -- "$staging"' EXIT

args=(-library target/aarch64-apple-ios/release/libmytorrent_core.a -headers include)
if [[ "${1:-}" != "--device-only" ]]; then
  args+=(-library target/aarch64-apple-ios-sim/release/libmytorrent_core.a -headers include)
fi
xcodebuild -create-xcframework "${args[@]}" -output "$staging/MyTorrentCore.xcframework"

if [[ -e "$framework" ]]; then
  mv "$framework" "$staging/previous"
fi
if ! mv "$staging/MyTorrentCore.xcframework" "$framework"; then
  if [[ -e "$staging/previous" ]]; then
    mv "$staging/previous" "$framework"
  fi
  exit 1
fi

echo "MyTorrentCore.xcframework built successfully."
