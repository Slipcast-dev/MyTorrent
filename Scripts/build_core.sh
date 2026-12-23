#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR/CoreRust"

export IPHONEOS_DEPLOYMENT_TARGET=17.0

echo "Building mytorrent_core for aarch64-apple-ios..."
cargo build --release --target aarch64-apple-ios

echo "Building mytorrent_core for aarch64-apple-ios-sim..."
cargo build --release --target aarch64-apple-ios-sim

rm -rf "$ROOT_DIR/Frameworks/MyTorrentCore.xcframework"
mkdir -p "$ROOT_DIR/Frameworks"

xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/release/libmytorrent_core.a \
  -headers include \
  -library target/aarch64-apple-ios-sim/release/libmytorrent_core.a \
  -headers include \
  -output "$ROOT_DIR/Frameworks/MyTorrentCore.xcframework"

echo "MyTorrentCore.xcframework built successfully."
