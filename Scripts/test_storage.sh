#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf -- "$temp"' EXIT
swiftc -module-cache-path "$temp/cache" \
  "$ROOT_DIR/MyTorrent/Core/StorageManager.swift" "$ROOT_DIR/Tests/StorageTests.swift" -o "$temp/storage-tests"
"$temp/storage-tests"
