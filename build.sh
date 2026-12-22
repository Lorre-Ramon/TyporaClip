#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/cache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
swiftc_path="$(xcrun --find swiftc)"
if [[ "${1:-}" == test ]]; then
  "$swiftc_path" -swift-version 5 -O -target "$(uname -m)-apple-macos13.0" Sources/Encoder.swift Tests/main.swift -o .build/test
  .build/test
  exit
fi
app=".build/TyporaClip.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp Info.plist "$app/Contents/"
for arch in arm64 x86_64; do
  "$swiftc_path" -swift-version 5 -O -target "$arch-apple-macos13.0" Sources/*.swift -o ".build/$arch"
done
xcrun lipo -create .build/arm64 .build/x86_64 -output "$app/Contents/MacOS/TyporaClip"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
echo "$app"
