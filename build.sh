#!/bin/bash
# 构建 TrackpadGestures.app（菜单栏手势工具）与单元测试
set -e
cd "$(dirname "$0")"

APP_NAME="TrackpadGestures"
BUNDLE_NAME="四叶草手势"
APP="build/${BUNDLE_NAME}.app"
BIN_SRC="Sources"

mkdir -p build
rm -rf "$APP" "build/${APP_NAME}.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.local.trackpadgestures</string>
  <key>CFBundleName</key><string>四叶草手势</string>
  <key>CFBundleDisplayName</key><string>四叶草手势</string>
  <key>CFBundleExecutable</key><string>TrackpadGestures</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.2.0</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>LSUIElement</key><true/>
  <key>LSMultipleInstancesProhibited</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if [ -f assets/AppIcon.icns ]; then
  cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

echo "== 编译主程序 =="
clang -fobjc-arc -O2 -Wall -Wno-unused-parameter -mmacosx-version-min=13.0 \
  -o "$APP/Contents/MacOS/${APP_NAME}" \
  "$BIN_SRC"/main.m "$BIN_SRC"/TGGestureRecognizer.m "$BIN_SRC"/TGRule.m \
  "$BIN_SRC"/TGAppContext.m "$BIN_SRC"/TGConfig.m "$BIN_SRC"/TGActions.m \
  "$BIN_SRC"/TGPanelController.m "$BIN_SRC"/TGRuleEditorController.m \
  "$BIN_SRC"/TGKeyRecorderView.m "$BIN_SRC"/TGPresets.m \
  -F/System/Library/PrivateFrameworks \
  -framework Cocoa -framework ApplicationServices -framework CoreFoundation \
  -framework UniformTypeIdentifiers -framework MultitouchSupport

SIGN_ID="TrackpadGestures Local"
if security find-identity -v -p codesigning 2>/dev/null | grep -q "$SIGN_ID"; then
  echo "签名身份: $SIGN_ID（固定证书，重编译后权限不失效）"
  if ! codesign --force --deep -s "$SIGN_ID" "$APP" >/dev/null 2>&1; then
    echo "⚠️ 当前环境无法访问钥匙串，先用 ad-hoc 占位；安装脚本会重新用固定证书签名"
    codesign --force --deep -s - "$APP" >/dev/null 2>&1 || true
  fi
else
  echo "⚠️ 未找到固定证书，回退 ad-hoc 签名（重编译后需重新授权）"
  codesign --force --deep -s - "$APP" >/dev/null 2>&1 || true
fi
xattr -cr "$APP" 2>/dev/null || true

echo "== 编译单元测试 =="
clang -fobjc-arc -O1 -mmacosx-version-min=13.0 -o build/recognizer_test \
  -ISources \
  Tests/recognizer_test.m "$BIN_SRC"/TGGestureRecognizer.m "$BIN_SRC"/TGRule.m \
  "$BIN_SRC"/TGAppContext.m "$BIN_SRC"/TGConfig.m \
  -framework Foundation -framework ApplicationServices

echo "== 运行单元测试 =="
./build/recognizer_test

echo
echo "✅ 构建完成: $PWD/$APP"

if [ -n "$TG_SKIP_INSTALL" ]; then
  echo "⏭  已设置 TG_SKIP_INSTALL，跳过安装（应用包：$PWD/$APP）"
  exit 0
fi

# 安装到 /Applications（不可写时回退 ~/Applications）
INSTALL_DIR="${TG_INSTALL_DIR:-/Applications}"
if [ ! -w "$INSTALL_DIR" ]; then
  INSTALL_DIR="$HOME/Applications"
fi
mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/${APP_NAME}.app"
INSTALLED_APP="$INSTALL_DIR/${BUNDLE_NAME}.app"
if [ -d "$INSTALLED_APP" ] &&
   pgrep -f "$INSTALLED_APP/Contents/MacOS/${APP_NAME}" >/dev/null; then
  echo "⚠️ 旧版本正在运行，已跳过安装（避免打断当前手势）"
  echo "   请从菜单栏退出「四叶草手势」后，重新运行 ./build.sh"
  echo "   本次构建产物：$PWD/$APP"
  exit 0
fi
rm -rf "$INSTALLED_APP"
ditto "$APP" "$INSTALLED_APP"
echo "📦 已安装到: $INSTALLED_APP"
