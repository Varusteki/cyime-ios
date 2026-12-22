#!/usr/bin/env bash
# =============================================================================
# 测试入口
#   1) CoreKit / StorageKit：宿主机 swift test（macOS 即可，无需模拟器）
#   2) RimeKitTests：iOS 模拟器内跑真实 librime（部署最小方案 → nihao → 你好）
# 用法：
#   Scripts/test.sh [xcodebuild destination]
# 不传 destination 时自动选：优先 "iPhone 16"，本机没有则取第一个可用 iPhone 模拟器。
#   Scripts/test.sh 'platform=iOS Simulator,name=iPhone 16 Pro'
#   xcrun simctl list devices available   # 查看本机可用模拟器
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ "${1:-}" != "" ]; then
  DEST="$1"
else
  DEST="platform=iOS Simulator,name=iPhone 16"
  if ! xcrun simctl list devices available 2>/dev/null | grep -q "iPhone 16 ("; then
    FIRST_IPHONE="$(xcrun simctl list devices available 2>/dev/null \
      | grep -E "^[[:space:]]+iPhone" \
      | head -1 \
      | sed -E 's/^[[:space:]]+//; s/ \([0-9A-F-]{36}\).*$//')"
    if [ -n "${FIRST_IPHONE:-}" ]; then
      DEST="platform=iOS Simulator,name=${FIRST_IPHONE}"
    fi
  fi
fi

echo "== 模拟器 destination: $DEST =="

echo "== [1/3] CoreKit (host swift test) =="
(cd "$IOS_ROOT/Packages/CoreKit" && swift test)

echo "== [2/3] StorageKit (host swift test) =="
(cd "$IOS_ROOT/Packages/StorageKit" && swift test)

if [ ! -d "$IOS_ROOT/Packages/RimeKit/Vendor/librime.xcframework" ]; then
  echo "缺少 Packages/RimeKit/Vendor/librime.xcframework，请先运行：Scripts/fetch-librime-ios.sh" >&2
  exit 1
fi

if [ ! -d "$IOS_ROOT/CyIME.xcodeproj" ]; then
  echo "== 生成 Xcode 工程 =="
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "缺少 XcodeGen，请先执行：brew install xcodegen" >&2
    exit 1
  fi
  (cd "$IOS_ROOT" && xcodegen generate)
fi

echo "== [3/3] RimeKitTests (iOS Simulator) =="
xcodebuild test \
  -project "$IOS_ROOT/CyIME.xcodeproj" \
  -scheme CyIMETests \
  -destination "$DEST"
