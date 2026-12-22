# CyIME iOS

[![iOS Build, Test & Unsigned IPA](https://github.com/Varusteki/cyime-ios/actions/workflows/ios.yml/badge.svg)](https://github.com/Varusteki/cyime-ios/actions/workflows/ios.yml)

路线 B 的 iOS 移植工程：**双 Target（主 App + 键盘扩展）+ RimeKit（librime 1.16.1）+ 端到端单测**，
当前处于 **M0**：验证「librime 初始化 → 部署最小 Rime 方案 → 输入 `nihao` → 候选「你好」→ 上屏」整条链路，
并通过 **GitHub Actions（macOS arm64 runner）** 自动测试、打包未签名 IPA。

架构设计见 [`docs/architecture.md`](docs/architecture.md)。

> **验证状态**
> - 本机（Windows，Swift 6.4.2）：`CoreKit` 6 个用例、`StorageKit` 2 个用例通过；全部 Swift 源码 `swiftc -parse` 通过。
> - CI（GitHub Actions `macos-15`）：`fetch → xcodegen → test（Core / Storage / RimeKit 模拟器）→ 未签名 IPA`，以 Actions 运行结果为准。
> - `RimeKit` 的编译/单测与 Xcode 构建在本地 Windows 无法执行，首次落地以 CI 日志为准（见第 4 节）。

---

## 1. 目录结构

```
.
├─ .github/workflows/ios.yml         # CI：fetch → xcodegen → test → 未签名 IPA → artifact；v* tag 发 Release
├─ project.yml                       # XcodeGen 工程定义（生成 CyIME.xcodeproj）
├─ Config/
│  ├─ Shared.xcconfig                # Bundle ID、App Group、版本号（自签改这里）
│  ├─ CyIME.entitlements             # App Group
│  └─ CyIMEKeyboard.entitlements     # App Group
├─ App/                              # 主 App（SwiftUI）
│  ├─ CyIMEApp.swift
│  ├─ AppModel.swift                 # M0 自测流程（部署 + nihao → 你好）
│  └─ ContentView.swift
├─ KeyboardExtension/                # 键盘扩展骨架（UIKit）
│  └─ KeyboardViewController.swift   # 仅验证扩展可加载、可 insertText/deleteBackward
├─ Resources/SharedSupport/          # M0 最小测试方案（default.yaml / cyime_test.*）
├─ Packages/
│  ├─ CoreKit/                       # 纯 Swift：14 键布局/角标 + 主题模型 + 单测
│  ├─ StorageKit/                    # 纯 Swift：App Group / 沙盒回退目录 + 单测
│  └─ RimeKit/                       # ObjC++ 桥接 + Swift 包装 + 端到端单测
│     ├─ Sources/CRimeBridge/        # CRimeBridge.h/.mm + rime_api.h(1.16.1)
│     ├─ Sources/RimeKit/            # RimeEngine / RimeSnapshot / RimeKey
│     ├─ Tests/RimeKitTests/         # RimeEngineTests + Fixtures
│     └─ Vendor/                     # 预编译 xcframework（脚本下载）
└─ Scripts/
   ├─ fetch-librime-ios.sh           # 下载并校验 9 个 librime xcframework
   ├─ bootstrap.sh                   # xcodegen generate
   ├─ test.sh                        # CoreKit/StorageKit + 模拟器 RimeKitTests
   └─ package-unsigned-ipa.sh        # 产出 build/CyIME-unsigned.ipa
```

## 1.1 GitHub Actions 自动构建

`.github/workflows/ios.yml` 在 `push`（main / `v*` tag）、`pull_request`、`workflow_dispatch` 时运行：

1. `macos-15` 标准 runner（**Apple Silicon / arm64**；预编译 librime 只含 `ios-arm64-simulator` 切片，Intel runner 会直接报错退出）；
2. `brew install xcodegen`，缓存 `build/vendor-cache`（librime 9 个 xcframework，key 固定 v0.1.0）；
3. `Scripts/fetch-librime-ios.sh`（sha256 校验）→ `Scripts/bootstrap.sh` → `Scripts/test.sh` → `Scripts/package-unsigned-ipa.sh`；
4. 通过后上传 artifact **`CyIME-unsigned-ipa`**（`build/CyIME-unsigned.ipa`，保留 14 天），失败时上传 `archive.log` / `build.log`；
5. 推送 `v*` tag 时自动创建/更新 GitHub Release 并附上该 IPA（`contents: write`）。

下载方式：Actions 页面 → 对应 run → Artifacts → `CyIME-unsigned-ipa`（解压后即 `CyIME-unsigned.ipa`）；
或打 tag：`git tag v0.1.0 && git push origin v0.1.0`，到 Releases 页面直接取。

## 2. 环境要求（macOS）

- macOS + **Xcode 16+**（iOS 17.0 SDK / 模拟器运行时）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)：`brew install xcodegen`
- `curl`、`unzip`、`shasum`（系统自带）

## 3. 快速开始

```bash
cd ios
chmod +x Scripts/*.sh               # 若检出后脚本没有可执行权限

# 1) 下载并校验预编译 librime 1.16.1 xcframework（9 个，约 15 MB）
Scripts/fetch-librime-ios.sh
#    若 GitHub 下载缓慢，可把地址换为可用镜像（保持同一目录结构）：
#    LIRBIME_RELEASE_BASE=https://<mirror>/librimekit/v0.1.0 Scripts/fetch-librime-ios.sh

# 2) 生成 Xcode 工程
Scripts/bootstrap.sh

# 3) 跑测试（CoreKit/StorageKit 用 swift test；RimeKit 在 iOS 模拟器内跑真实 librime）
Scripts/test.sh
#    指定模拟器：Scripts/test.sh 'platform=iOS Simulator,name=iPhone 16 Pro'
#    查看可用模拟器：xcrun simctl list devices available

# 4) 打包未签名 IPA → build/CyIME-unsigned.ipa
Scripts/package-unsigned-ipa.sh
```

## 4. M0 验收标准与预期结果

| 项 | 验收方式 | 预期 |
|---|---|---|
| CoreKit | `cd Packages/CoreKit && swift test` | 6 个用例通过（14 键 5/5/4 行、26 字母不重不漏、默认角标、主题色值） |
| StorageKit | `cd Packages/StorageKit && swift test` | 2 个用例通过（目录准备、回退路径稳定） |
| RimeKit 单测 | `Scripts/test.sh`（iOS 模拟器） | 6 个用例通过，核心用例：部署 `cyime_test` → 输入 `nihao` → 候选「你好」→ 空格上屏「你好」 |
| 主 App 自测 | 真机/模拟器运行 CyIME，点「运行：部署 → 输入 nihao → 上屏」 | 列表出现 `上屏: 你好` 与 `✓ M0 自测通过` |
| 未签名 IPA | `Scripts/package-unsigned-ipa.sh` | 产出 `build/CyIME-unsigned.ipa`，内含 `Payload/CyIME.app/PlugIns/CyIMEKeyboard.appex` |

RimeKit 用例清单（`Packages/RimeKit/Tests/RimeKitTests/RimeEngineTests.swift`）：

1. `testLibrimeVersionIsReported`：版本字符串以 `1.` 开头
2. `testDeployWritesBuildArtifacts`：`user/build/` 存在且含 `cyime_test*` 编译产物
3. `testTypingNihaoOffersHelloAndSpaceCommits`：`nihao` → 首选「你好」→ 空格上屏
4. `testSelectCandidateOnCurrentPageCommitsText`：点选第 0 个候选上屏「你好」
5. `testClearCompositionDropsPreeditAndCandidates`：清空编码
6. `testOptionToggleAndBackspaceWithinComposition`：编码内退格、`ascii_mode` 切换

## 5. 重签与安装注意（未签名 IPA）

1. **两层都要签名**：外层 `CyIME.app` 和内层 `PlugIns/CyIMEKeyboard.appex` 必须用同一证书、各自匹配的
   provisioning profile 签名；只签外层会导致键盘不出现或闪退。多数一键重签工具会自动处理，若没有请手动先签 appex。
2. **Bundle ID 必须与 profile 一致**（默认 `com.cyletix.cyime.ios` / `com.cyletix.cyime.ios.keyboard`）：
   - 要么在开发者后台按默认 ID 建两个 App ID 与 profile；
   - 要么改 `Config/Shared.xcconfig` 的 `CYIME_BUNDLE_ID` / `CYIME_KEYBOARD_BUNDLE_ID`，同步改
     `Config/CyIME.entitlements`、`Config/CyIMEKeyboard.entitlements` 的 App Group 字面量后重新跑
     `Scripts/bootstrap.sh` 与 `Scripts/package-unsigned-ipa.sh`。
3. **App Group**：默认 `group.com.cyletix.cyime`，需在开发者后台创建并勾选到两个 App ID；
   付费账号才支持。免费个人签名账号没有 App Group，齿轮会退回沙盒降级模式（引擎可跑，但与主 App 不共享配置）。
4. **完全访问**：安装后到 设置 → 通用 → 键盘 → 键盘 → 添加 CyIME → 打开「允许完全访问」（M1 起扩展需要它）。
5. 自用侧载无需 App Store / TestFlight；对外分发二进制时按 GPLv3 需同步提供对应源码。

## 6. 关于预编译 librime 与许可证

- `Scripts/fetch-librime-ios.sh` 下载的 xcframework 来自开源打包仓库 **LibrimeKit v0.1.0**
  （`zhanggenlove/LibrimeKit`，BSD-3-Clause），内含 librime 1.16.1（`-DENABLE_LOGGING=OFF`）及
  Boost / LevelDB / Marisa / OpenCC / yaml-cpp 的 iOS 静态库。每个 zip 都按固定 sha256 校验。
- `Packages/RimeKit/Sources/CRimeBridge/private_include/rime_api.h` 取自 librime 1.16.1（BSD License，保留原版权头）。
- **后续计划**：在 Mac 上补齐“从源码构建 librime.xcframework”的可复现脚本，替换第三方预编译产物；
  M0 先采用带校验的固定版本以保证链路可跑通。
- 测试用最小方案（`cyime_test.*`）为自写示例，不含任何第三方词库；雾凇拼音等正式数据在 M1 接入。
- 本仓库新增的 iOS 代码整体沿用 CyIME 的 **GPL-3.0** 许可（与 Android 主仓一致）。

## 7. M0 已知边界

- 键盘扩展只是骨架页（3 个按钮），未接 Rime 引擎、无 14 键建盘；这是 M1 的内容。
- 主 App 仅自测页；方案管理、主题编辑、备份恢复均未实现。
- RimeKit 的 Swift/ObjC++ 代码尚未在 Mac 上编译过，若首次编译出现签名/头文件/链接问题，优先检查：
  1. `Vendor/` 下 9 个 xcframework 是否齐全（`fetch-librime-ios.sh` 是否全部校验通过）；
  2. 是否用 `Scripts/bootstrap.sh` 重新生成工程（不要手改生成的 `.xcodeproj`）；
  3. 模拟器架构：预编译产物只含 `ios-arm64` 与 `ios-arm64-simulator`，**Intel Mac 的 x86_64 模拟器不支持**。
