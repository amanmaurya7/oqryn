#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$ROOT/Models"
swift build -c release --disable-sandbox
BIN="$(swift build -c release --show-bin-path)"
APP="$ROOT/dist/Oqryn.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Oqryn" "$BIN/OqrynEngine" "$APP/Contents/MacOS/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Oqryn</string>
<key>CFBundleIdentifier</key><string>com.aura.private-assistant</string>
<key>CFBundleName</key><string>Oqryn</string>
<key>CFBundleDisplayName</key><string>Oqryn</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleIconFile</key><string>Oqryn</string>
<key>AURAModelDirectory</key><string>$ROOT/Models</string>
</dict></plist>
PLIST
if [[ -f "$ROOT/Resources/Oqryn.icns" ]]; then cp "$ROOT/Resources/Oqryn.icns" "$APP/Contents/Resources/"; fi
codesign --force --sign - "$APP/Contents/MacOS/OqrynEngine"
codesign --force --sign - "$APP"
echo "$APP"
