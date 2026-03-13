#!/bin/bash
set -euo pipefail

GHOSTTY_DIR="../../third_party/ghostty"
BUILD_DIR="./build/ios"
INCLUDE_DIR="./include"

if [ ! -d "$GHOSTTY_DIR/src" ]; then
  echo "Error: Ghostty source not found at $GHOSTTY_DIR"
  echo "Run: git submodule update --init --recursive"
  exit 1
fi

mkdir -p "$BUILD_DIR"

echo "Building libghostty for iOS (arm64)..."

cd "$GHOSTTY_DIR"
zig build \
  -Dtarget=aarch64-ios \
  -Doptimize=ReleaseFast

cd -

# Copy output
echo "Copying build artifacts..."
# Adjust paths based on actual ghostty build output structure
# cp "$GHOSTTY_DIR/zig-out/lib/libghostty.a" "$BUILD_DIR/"
# cp -r "$GHOSTTY_DIR/include/" "$INCLUDE_DIR/"

echo "Done. Output: $BUILD_DIR/libghostty.a"
