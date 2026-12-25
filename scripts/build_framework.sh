#!/usr/bin/env bash
# Compile the ObjC Wi-Fi bridge framework for the original P4Bluetooth app.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/build/P4WiFiBridge.framework"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"

mkdir -p "$OUT"
xcrun --sdk iphoneos clang \
  -fobjc-arc -dynamiclib -arch arm64 -miphoneos-version-min=15.0 \
  -isysroot "$SDK" -I"$ROOT/src" \
  "$ROOT/src/P4WiFiTransport.m" "$ROOT/src/P4WiFiInjector.m" \
  -framework Foundation -framework WebKit \
  -Wl,-install_name,@executable_path/Frameworks/P4WiFiBridge.framework/P4WiFiBridge \
  -o "$OUT/P4WiFiBridge"
cp "$ROOT/src/P4WiFiBridge-Info.plist" "$OUT/Info.plist"
chmod +x "$OUT/P4WiFiBridge"
plutil -lint "$OUT/Info.plist" >/dev/null
file "$OUT/P4WiFiBridge"
