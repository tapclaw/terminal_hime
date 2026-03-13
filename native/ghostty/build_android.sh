#!/bin/bash
set -euo pipefail

GHOSTTY_DIR="../../third_party/ghostty"
BUILD_DIR="./build/android"

if [ ! -d "$GHOSTTY_DIR/src" ]; then
  echo "Error: Ghostty source not found at $GHOSTTY_DIR"
  echo "Run: git submodule update --init --recursive"
  exit 1
fi

for ARCH in aarch64 x86_64; do
  TARGET="${ARCH}-linux-android"
  ABI_DIR=$([ "$ARCH" = "aarch64" ] && echo "arm64-v8a" || echo "x86_64")

  mkdir -p "$BUILD_DIR/$ABI_DIR"

  echo "Building libghostty for Android ($ABI_DIR)..."

  cd "$GHOSTTY_DIR"
  zig build \
    -Dtarget="$TARGET" \
    -Doptimize=ReleaseFast
  cd -

  # Copy output
  # cp "$GHOSTTY_DIR/zig-out/lib/libghostty.so" "$BUILD_DIR/$ABI_DIR/"
done

echo "Done. Output: $BUILD_DIR/"
