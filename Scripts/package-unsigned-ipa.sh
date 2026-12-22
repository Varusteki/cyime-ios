#!/usr/bin/env bash
# =============================================================================
# 打包未签名 IPA（不依赖任何签名证书 / 描述文件）
# 产物：build/CyIME-unsigned.ipa
#   Payload/CyIME.app
#   Payload/CyIME.app/PlugIns/CyIMEKeyboard.appex
# 重签提示：外层 App 与内层 appex 都要分别签名，且两者的 Bundle ID / App Group
# 必须与你的 provisioning profile 一致（见 ios/README.md「重签」一节）。
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$IOS_ROOT/build"
ARCHIVE_PATH="$BUILD_DIR/CyIME.xcarchive"
OUT_IPA="$BUILD_DIR/CyIME-unsigned.ipa"

cd "$IOS_ROOT"

if [ ! -d "$IOS_ROOT/CyIME.xcodeproj" ]; then
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "缺少 CyIME.xcodeproj 且未安装 XcodeGen，请先执行 bootstrap.sh（brew install xcodegen）" >&2
    exit 1
  fi
  xcodegen generate
fi

rm -rf "$ARCHIVE_PATH"
mkdir -p "$BUILD_DIR"

echo "== xcodebuild archive（未签名）=="
set +e
xcodebuild archive \
  -project "$IOS_ROOT/CyIME.xcodeproj" \
  -scheme CyIME \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_PATH" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  | tee "$BUILD_DIR/archive.log"
ARCHIVE_STATUS=${PIPESTATUS[0]}
set -e

APP_PATH="$ARCHIVE_PATH/Products/Applications/CyIME.app"

# 某些 Xcode 版本在完全关闭签名时会跳过 archive 产物，回退到 build + 手动组 Payload。
if [ ! -d "$APP_PATH" ]; then
  echo "== archive 未产出 .app（exit=$ARCHIVE_STATUS），回退到 xcodebuild build =="
  BUILD_OUT="$BUILD_DIR/Release-iphoneos"
  rm -rf "$BUILD_OUT"
  xcodebuild build \
    -project "$IOS_ROOT/CyIME.xcodeproj" \
    -scheme CyIME \
    -configuration Release \
    -sdk iphoneos \
    -destination 'generic/platform=iOS' \
    CONFIGURATION_BUILD_DIR="$BUILD_OUT" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    | tee "$BUILD_DIR/build.log"
  APP_PATH="$BUILD_OUT/CyIME.app"
fi

if [ ! -d "$APP_PATH" ]; then
  echo "打包失败：找不到 CyIME.app（请查看 $BUILD_DIR/archive.log 与 build.log）" >&2
  exit 1
fi

if [ ! -d "$APP_PATH/PlugIns/CyIMEKeyboard.appex" ]; then
  echo "打包失败：CyIME.app/PlugIns/CyIMEKeyboard.appex 缺失（扩展未嵌入）" >&2
  exit 1
fi

STAGE_DIR="$BUILD_DIR/ipa-stage"
rm -rf "$STAGE_DIR" "$OUT_IPA"
mkdir -p "$STAGE_DIR/Payload"
cp -R "$APP_PATH" "$STAGE_DIR/Payload/CyIME.app"

(cd "$STAGE_DIR" && zip -qry "$OUT_IPA" Payload)

echo ""
echo "✓ 未签名 IPA：$OUT_IPA"
echo "  结构：Payload/CyIME.app + Payload/CyIME.app/PlugIns/CyIMEKeyboard.appex"
echo "  重签：外层 App 与 appex 都要签名；Bundle ID 默认 com.cyletix.cyime.ios / .keyboard；"
echo "        App Group 默认 group.com.cyletix.cyime（需在 profile 与 entitlements 中一致）。"
