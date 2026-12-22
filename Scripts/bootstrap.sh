#!/usr/bin/env bash
# 检查前置依赖并通过 XcodeGen 生成 ios/CyIME.xcodeproj
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$IOS_ROOT"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "缺少 XcodeGen。安装：brew install xcodegen" >&2
  exit 1
fi

if [ ! -d "Packages/RimeKit/Vendor/librime.xcframework" ]; then
  echo "缺少预编译 librime。请先运行：Scripts/fetch-librime-ios.sh" >&2
  exit 1
fi

xcodegen generate
echo "已生成：$IOS_ROOT/CyIME.xcodeproj"
echo "可执行：open CyIME.xcodeproj ，或运行 Scripts/package-unsigned-ipa.sh / Scripts/test.sh"
