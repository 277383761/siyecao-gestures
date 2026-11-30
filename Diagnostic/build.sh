#!/bin/bash
# 构建 TrackpadDiag.app：双击运行后在桌面生成诊断报告
set -e
cd "$(dirname "$0")"

APP="../TrackpadDiag.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.local.trackpaddiag</string>
  <key>CFBundleName</key><string>TrackpadDiag</string>
  <key>CFBundleDisplayName</key><string>触摸板诊断</string>
  <key>CFBundleExecutable</key><string>TrackpadDiag</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>27.2</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

clang -fobjc-arc -o "$APP/Contents/MacOS/TrackpadDiag" TrackpadDiag.m \
  -framework Cocoa -framework ApplicationServices -framework IOKit -framework CoreFoundation \
  -Wno-deprecated-declarations

codesign --force --deep -s - "$APP"
xattr -cr "$APP" 2>/dev/null || true

echo "✅ 构建完成: $PWD/../TrackpadDiag.app"
