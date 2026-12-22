#!/usr/bin/env bash
# =============================================================================
# 下载并校验预编译的 librime 1.16.1 iOS xcframework（共 9 个）
# =============================================================================
# 产物来源：https://github.com/zhanggenlove/LibrimeKit （BSD-3-Clause，release v0.1.0）
#   - librime 1.16.1，构建参数含 -DENABLE_LOGGING=OFF（无 glog 依赖）
#   - 切片：ios-arm64（真机）+ ios-arm64-simulator（Apple Silicon 模拟器）
# 每个 zip 下载后按固定 sha256 校验，校验通过才解压到 Packages/RimeKit/Vendor/。
#
# 用法：
#   Scripts/fetch-librime-ios.sh
# 网络受限时可覆盖下载地址（镜像需保持相同的 release 目录结构）：
#   LIRBIME_RELEASE_BASE=https://mirror.example.com/librimekit/v0.1.0 Scripts/fetch-librime-ios.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
VENDOR_DIR="$IOS_ROOT/Packages/RimeKit/Vendor"
CACHE_DIR="$IOS_ROOT/build/vendor-cache"

RELEASE_TAG="v0.1.0"
BASE_URL="${LIRBIME_RELEASE_BASE:-https://github.com/zhanggenlove/LibrimeKit/releases/download/${RELEASE_TAG}}"

# 名称|sha256（与 LibrimeKit v0.1.0 Package.swift 中的 checksum 一致）
ARTIFACTS=(
  "librime|869ad448db92be5855e239f6f61a87d87e84974a4668509a3cbe4d766f294a54"
  "boost_atomic|4db32b1015c0b2df5b55042e5ec2cced674f8e54e083f7d4aeb1e7db3a6c6925"
  "boost_filesystem|d22bfd6aa9dd37333710aa5cea19fb065ab270bf2e55551841193bfac5b52af1"
  "boost_regex|8b13fb6da177e777b76cc9e02d1aed342f922cb3c24f3029e3879f3c2f82fe33"
  "boost_system|cb3a7cb48499686024923eef902c4327bb021eb8ef25da602a713b9108f56365"
  "libleveldb|147cd30ee8763ccea573ca9778a5b2ed420c3adf5c91fe1b171fd1799422d103"
  "libmarisa|cf66bb44fe11d5bc9ce39d61212e5f269bc4cc5045250bc79d62e34205bfc3bb"
  "libopencc|715f2a323cc3f2b5aaeb3158533fc52ede265dbb54b07ea82f586c68604fe914"
  "libyaml-cpp|4c277cc6fa3f7330200f16d4454cd77c43c495714465bcb0d506d07d5fcdcc4c"
)

sha256_file() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    echo "错误：找不到 shasum 或 sha256sum" >&2
    exit 1
  fi
}

mkdir -p "$VENDOR_DIR" "$CACHE_DIR"

for item in "${ARTIFACTS[@]}"; do
  name="${item%%|*}"
  expected="${item##*|}"
  dest="$VENDOR_DIR/${name}.xcframework"

  if [ -d "$dest" ]; then
    echo "✓ 已存在 ${name}.xcframework，跳过"
    continue
  fi

  zip="$CACHE_DIR/${name}.xcframework.zip"
  actual=""
  if [ -f "$zip" ]; then
    actual="$(sha256_file "$zip")"
  fi

  if [ "$actual" != "$expected" ]; then
    echo "↓ 下载 ${name}.xcframework.zip"
    rm -f "$zip"
    curl --fail --location --retry 3 --retry-delay 2 --connect-timeout 20 \
      --progress-bar -o "$zip" "${BASE_URL}/${name}.xcframework.zip"
    actual="$(sha256_file "$zip")"
  fi

  if [ "$actual" != "$expected" ]; then
    echo "✗ ${name} 校验失败" >&2
    echo "  期望: $expected" >&2
    echo "  实际: $actual" >&2
    rm -f "$zip"
    exit 1
  fi
  echo "✓ ${name} sha256 校验通过"

  unzip -q -o "$zip" -d "$VENDOR_DIR"
  if [ ! -d "$dest" ]; then
    echo "✗ 解压后未找到目录：$dest（请检查压缩包内容）" >&2
    exit 1
  fi
done

echo ""
echo "全部 9 个 xcframework 已就绪：$VENDOR_DIR"
echo "下一步：Scripts/bootstrap.sh 生成 Xcode 工程，或直接运行 Scripts/test.sh"
