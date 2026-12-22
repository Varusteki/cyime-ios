#!/usr/bin/env bash
# =============================================================================
# 获取预编译的 librime iOS xcframework（共 7 个）
# =============================================================================
# 来源：imfuxiao/Hamster（MIT，仓库 Frameworks/ 目录随源码分发），固定 commit：
#   6fdc80b2bec64dd2f15d29f60e44c78f2b27b571 (2026-12-02)
# 切片：ios-arm64（真机）+ ios-arm64_x86_64-simulator（Apple Silicon 与 Intel 模拟器）
# 组件：librime、boost_filesystem、libglog、libleveldb、libmarisa、libopencc、libyaml-cpp
#
# 通过 sparse checkout 只拉取 Frameworks/ 目录，按固定 commit 校验完整性后拷贝到
# Packages/RimeKit/Vendor/。
#
# 用法：
#   Scripts/fetch-librime-ios.sh
# 网络受限时可覆盖 git 地址（保持同样的仓库结构）：
#   LIRBIME_REPO_URL=https://mirror.example.com/Hamster.git Scripts/fetch-librime-ios.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
VENDOR_DIR="$IOS_ROOT/Packages/RimeKit/Vendor"
CACHE_DIR="$IOS_ROOT/build/vendor-cache"

HAMSTER_COMMIT="6fdc80b2bec64dd2f15d29f60e44c78f2b27b571"
REPO_URL="${LIRBIME_REPO_URL:-https://github.com/imfuxiao/Hamster.git}"
FRAMEWORKS=(librime boost_filesystem libglog libleveldb libmarisa libopencc libyaml-cpp)

mkdir -p "$VENDOR_DIR" "$CACHE_DIR"

missing=0
for name in "${FRAMEWORKS[@]}"; do
  if [ ! -d "$VENDOR_DIR/${name}.xcframework" ]; then
    missing=1
  fi
done
if [ "$missing" -eq 0 ]; then
  echo "✓ 7 个 xcframework 已存在：$VENDOR_DIR"
  exit 0
fi

WORK_DIR="$CACHE_DIR/hamster-${HAMSTER_COMMIT}"
if [ ! -d "$WORK_DIR/Frameworks" ]; then
  echo "↓ 拉取 Hamster Frameworks @ ${HAMSTER_COMMIT:0:12}（sparse checkout）"
  rm -rf "$WORK_DIR"
  mkdir -p "$WORK_DIR"
  (
    cd "$WORK_DIR"
    git init -q
    git remote add origin "$REPO_URL"
    git config core.sparseCheckout true
    printf 'Frameworks/\n' > .git/info/sparse-checkout
    git fetch --depth 1 --filter=blob:none origin "$HAMSTER_COMMIT"
    git checkout -q FETCH_HEAD
  )
fi

if [ ! -d "$WORK_DIR/Frameworks" ]; then
  echo "✗ 拉取失败：$WORK_DIR/Frameworks 不存在" >&2
  exit 1
fi

for name in "${FRAMEWORKS[@]}"; do
  src="$WORK_DIR/Frameworks/${name}.xcframework"
  dest="$VENDOR_DIR/${name}.xcframework"
  if [ ! -d "$src" ]; then
    echo "✗ 缺少 ${name}.xcframework（Hamster @ ${HAMSTER_COMMIT:0:12} 中未找到）" >&2
    exit 1
  fi
  rm -rf "$dest"
  cp -R "$src" "$dest"
  echo "✓ ${name}.xcframework"
done

echo ""
echo "全部 7 个 xcframework 已就绪：$VENDOR_DIR"
echo "下一步：Scripts/bootstrap.sh 生成 Xcode 工程，或直接运行 Scripts/test.sh"
