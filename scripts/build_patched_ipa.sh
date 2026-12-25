#!/usr/bin/env bash
# Build a re-packaged copy of the original P4Bluetooth v3.17.1 app with the
# Wi-Fi hybrid bridge injected. The original binary code is NOT reimplemented:
# only one LC_LOAD_DYLIB command, the HTML additions and Info.plist keys change.
#
# Usage: scripts/build_patched_ipa.sh ["/path/to/P4-CAN-v3.17.1.ipa"]
# Output: dist/P4CAN-v3.17.2-wifi-hybrid-unsigned.ipa (+ .sha256)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IPA="${1:-$HOME/Downloads/P4-CAN-v3.17.1 (1).ipa}"
OUTDIR="$ROOT/dist"
WORK="$ROOT/build/work"
APP="$WORK/Payload/P4Bluetooth.app"
OUT="$OUTDIR/P4CAN-v3.17.2-wifi-hybrid-unsigned.ipa"

if [[ ! -f "$IPA" ]]; then
  echo "original IPA not found: $IPA" >&2
  exit 1
fi

echo "== compile the WiFi bridge framework =="
"$ROOT/scripts/build_framework.sh"

echo "== regenerate the patched HTML from the untouched original =="
python3 "$ROOT/scripts/patch_html.py" "$ROOT/src/index.original.html" "$ROOT/web/index.html" >/dev/null

echo "== clean and extract =="
rm -rf "$WORK"
mkdir -p "$WORK" "$OUTDIR"
/usr/bin/unzip -q "$IPA" -d "$WORK"
[[ -f "$APP/index.html" && -f "$APP/P4Bluetooth" && -f "$APP/Info.plist" ]] || {
  echo "unexpected IPA structure" >&2; exit 1;
}

echo "== check the source matches the expected v3.17.1 =="
source_now="$(shasum -a 256 "$APP/index.html" | awk '{print $1}')"
[[ "$source_now" == "9aa5c347e0e3fb746c9fa1678d866acbbd2438477b3b33f9278308e64e55a0b6" ]] || {
  echo "index.html hash differs from v3.17.1 baseline: $source_now" >&2; exit 1;
}
plutil -extract CFBundleShortVersionString raw "$APP/Info.plist" | grep -qx '3.17.1' || {
  echo "unexpected source version" >&2; exit 1;
}
binary_now="$(shasum -a 256 "$APP/P4Bluetooth" | awk '{print $1}')"
if [[ "$binary_now" != "2a351d74ccddbba54568c5cc5eeeba87d0c7fe91f63e2e2d7ad7aa73d41bcc0d" ]]; then
  echo "WARNING: P4Bluetooth binary differs from the v3.17.1 baseline ($binary_now)" >&2
fi

echo "== replace the page with the patched original HTML =="
cp "$ROOT/web/index.html" "$APP/index.html"

echo "== add the Wi-Fi framework =="
mkdir -p "$APP/Frameworks"
rm -rf "$APP/Frameworks/P4WiFiBridge.framework"
cp -R "$ROOT/build/P4WiFiBridge.framework" "$APP/Frameworks/P4WiFiBridge.framework"
chmod +x "$APP/Frameworks/P4WiFiBridge.framework/P4WiFiBridge"

echo "== extend Info.plist =="
PB=/usr/libexec/PlistBuddy
$PB -c "Set :CFBundleShortVersionString 3.17.2" "$APP/Info.plist"
$PB -c "Set :CFBundleVersion 44" "$APP/Info.plist"
$PB -c "Add :NSAppTransportSecurity dict" "$APP/Info.plist"
$PB -c "Add :NSAppTransportSecurity:NSAllowsArbitraryLoads bool true" "$APP/Info.plist"
$PB -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$APP/Info.plist"
$PB -c "Add :NSLocalNetworkUsageDescription string 通过 P4-CAN 的 Wi-Fi 局域网 API 发送车控请求；可与蓝牙同时连接，两者都可用时优先走 Wi-Fi。" "$APP/Info.plist"
$PB -c "Add :P4WiFiBridgeVersion string 1" "$APP/Info.plist"
plutil -lint "$APP/Info.plist" >/dev/null

echo "== add one LC_LOAD_DYLIB (LIEF) =="
cp "$APP/P4Bluetooth" "$ROOT/build/P4Bluetooth.original"
python3 - "$APP/P4Bluetooth" <<'PY'
import sys
import lief
path = sys.argv[1]
binary = lief.MachO.parse(path).at(0)
load_path = "@executable_path/Frameworks/P4WiFiBridge.framework/P4WiFiBridge"
if load_path not in [lib.name for lib in binary.libraries]:
    binary.add_library(load_path)
    binary.write(path)
    print("added", load_path)
else:
    print("already present")
PY

echo "== verify binary structure =="
/usr/bin/otool -L "$APP/P4Bluetooth" | grep -q '@executable_path/Frameworks/P4WiFiBridge.framework/P4WiFiBridge'
/usr/bin/dyld_info -dependents "$APP/P4Bluetooth" | grep -q 'P4WiFiBridge.framework/P4WiFiBridge'
/usr/bin/otool -L "$APP/Frameworks/P4WiFiBridge.framework/P4WiFiBridge" | grep -q 'Foundation.framework/Foundation'
file "$APP/P4Bluetooth" "$APP/Frameworks/P4WiFiBridge.framework/P4WiFiBridge" | tee /tmp/p4wifi-file-check.txt

echo "== package =="
rm -f "$OUT" "$OUT.sha256"
python3 - "$WORK" "$OUT" <<'PY'
import sys, os, zipfile
from pathlib import Path
work, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
    for p in sorted(Path(work, "Payload").rglob("*")):
        if not p.is_file():
            continue
        zf.write(p, p.relative_to(work).as_posix())
PY
/usr/bin/unzip -tq "$OUT" >/dev/null
HASH="$(shasum -a 256 "$OUT" | awk '{print $1}')"
printf '%s  %s\n' "$HASH" "$(basename "$OUT")" > "$OUT.sha256"
echo "IPA:   $OUT"
echo "SHA256: $HASH"
ls -lh "$OUT"
