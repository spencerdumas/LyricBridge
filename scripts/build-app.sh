#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/LyricBridge.app"
ICON_PNG="$ROOT/.build/AppIcon.png"
ICON_ICNS="$ROOT/.build/LyricBridge.icns"

cd "$ROOT"
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$ROOT/.build/ModuleCache"
swift build --disable-sandbox -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/LyricBridge" "$APP/Contents/MacOS/LyricBridge"

swift scripts/generate-icon.swift "$ICON_PNG"
swift scripts/package-icon.swift "$ICON_PNG" "$ICON_ICNS"
cp "$ICON_ICNS" "$APP/Contents/Resources/LyricBridge.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key>
    <string>LyricBridge</string>
    <key>CFBundleExecutable</key>
    <string>LyricBridge</string>
    <key>CFBundleIdentifier</key>
    <string>local.lyricbridge.app</string>
    <key>CFBundleIconFile</key>
    <string>LyricBridge.icns</string>
    <key>CFBundleName</key>
    <string>LyricBridge</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>LyricBridge reads track metadata and writes reviewed lyrics to Music.</string>
    <key>NSAppleMusicUsageDescription</key>
    <string>LyricBridge reads your local Music library so you can select tracks for lyric matching.</string>
    <key>NSHumanReadableCopyright</key>
    <string>Built for local music libraries.</string>
</dict>
</plist>
PLIST

xattr -cr "$APP"
xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
xattr -d 'com.apple.fileprovider.fpfs#P' "$APP" 2>/dev/null || true
codesign --force --deep --sign - "$APP"
xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
xattr -d 'com.apple.fileprovider.fpfs#P' "$APP" 2>/dev/null || true
echo "$APP"
