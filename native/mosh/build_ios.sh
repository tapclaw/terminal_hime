#!/bin/bash
set -euo pipefail

MOSH_DIR="../../third_party/mosh"
BUILD_DIR="./build/ios"
IOS_SDK=$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null || echo "")

if [ -z "$IOS_SDK" ]; then
  echo "Error: iOS SDK not found. Xcode required."
  exit 1
fi

if [ ! -d "$MOSH_DIR/src" ]; then
  echo "Error: Mosh source not found at $MOSH_DIR"
  echo "Run: git submodule update --init --recursive"
  exit 1
fi

mkdir -p "$BUILD_DIR"

echo "Building mosh-client for iOS (arm64)..."

cd "$MOSH_DIR"

# Apply mobile patches
for patch in ../../native/mosh/patches/*.patch; do
  [ -f "$patch" ] && git apply "$patch" 2>/dev/null || true
done

./autogen.sh
./configure \
  --host=aarch64-apple-darwin \
  --with-sysroot="$IOS_SDK" \
  CC="xcrun --sdk iphoneos clang" \
  CXX="xcrun --sdk iphoneos clang++" \
  CFLAGS="-arch arm64 -isysroot $IOS_SDK -mios-version-min=16.0" \
  CXXFLAGS="-arch arm64 -isysroot $IOS_SDK -mios-version-min=16.0" \
  --disable-server \
  --enable-client

make -j$(sysctl -n hw.ncpu)

cd -

echo "Done. Output: $BUILD_DIR/"
