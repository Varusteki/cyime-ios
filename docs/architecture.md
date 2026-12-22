# CyIME iOS 版架构设计（路线 B）

> 范围：自研 iOS 主 App + 键盘扩展，复用 librime 与 CyIME 的 Rime 资产/规则数据，Swift/UIKit 重写前端。
> 分发方式：不追求 App Store / TestFlight，只出未签名 IPA，由使用者自行重签安装。
> 适用版本：iOS 17.0+（可下调到 16，代价是失去 `@Observable` 等 API）；arm64 only。
> 编译环境：macOS + Xcode 16+（当前工作区为 Windows，只能编写代码/资源/脚本，编译与真机验证在 Mac 上进行）。

---

## 0. 目标与非目标

**目标（按优先级）**

1. 中文 14 键（双字母合并键，键位与讯飞截图一致）为默认布局，同时提供 26 键、9 键、小鹤双拼等 Rime 方案。
2. 候选栏、工具栏、深色配色、按键角标/手势、按键形状与字号，视觉上对齐 Android 版与参考皮肤。
3. 侧载可用：未签名 IPA + 重签后能在真机正常启用键盘扩展。
4. 内存/冷启动满足 iOS 键盘扩展硬限制。

**非目标（本期明确不做）**

实时字幕、通话字幕、悬浮/分体/旋转键盘、相机 OCR、后台语音、手写板、插件市场、应用内 AI 插件、桌面图标、剪贴板与电脑同步。这些依赖 Android 系统级能力或超出键盘扩展资源限制（见 §8 风险）。

**第一原则**

- **引擎在扩展，重活在主 App**：Rime 部署/方案编译/模型下载/主题图处理全部在主 App 完成，扩展只做只读加载与按键级交互。
- **热路径零 SwiftUI**：键盘扩展内用 UIKit + CALayer 手写键帽和候选栏，SwiftUI 只用于主 App。
- **单一数据流**：事件 → Controller → Rime → Snapshot → 视图，禁止双向绑定。

---

## 1. 总体架构

```
┌───────────────────────────── 主 App  CyIME.app（SwiftUI，iOS 17+）─────────────────────────────┐
│  引导与权限检查 │ 方案与部署 │ 外观与配色 │ 按键/角标/手势编辑 │ 模型(Phase 2) │ 备份恢复 │ 日志诊断 │
└───────────────┬───────────────────────────────────────────────────────────────┬────────────────┘
                │ 写配置、触发 Rime 部署、生成方案产物                                │ App Group 共享容器
                ▼                                                               ▼
        ┌───────────────────────────────────────────────────────────────────────────────┐
        │ Shared Container：group.<team>.cyime                                            │
        │   Preferences/settings.json · Themes/ · Library/Rime/{build,userdb,themes,...}   │
        │   Models/ · Logs/                                                               │
        └───────────────────────────────────────────────────────────────────────────────┘
                ▲  只读 build/ 与配置；少量写：userdb 学习记录、日志
                │
┌───────────────┴──────────────── 键盘扩展  CyIMEKeyboard.appex（UIKit，iOS 17+）───────────────┐
│  KeyboardViewController (UIInputViewController)                                                │
│    ├─ InputController            单向状态机：composing / ascii / 候选页 / 面板                   │
│    ├─ GestureEngine              tap / 上下滑 / 长按 / 左右滑选字母 / 空格移光标                  │
│    ├─ KeyboardRootView           行布局引擎 + KeyButton 复用池 + CandidateBarView + ToolbarView  │
│    ├─ PanelHost                 符号 / 剪贴板 / 编辑（子控制器，纯 UIKit）                        │
│    └─ RimeKit (ObjC++ bridge) ──── librime.xcframework（静态）                                 │
│                                   SharedSupport/（扩展包内只读：方案、词库、字表、默认主题）       │
└───────────────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Target、Bundle 与权限

| Target | Bundle ID（默认） | 类型 | 关键配置 |
|---|---|---|---|
| `CyIME` | `com.cyletix.cyime.ios` | 主 App（SwiftUI） | App Group 容器、文件共享（可选） |
| `CyIMEKeyboard` | `com.cyletix.cyime.ios.keyboard` | App Extension | `NSExtensionPointIdentifier = com.apple.keyboard-service`，`NSExtensionPrincipalClass = $(PRODUCT_MODULE_NAME).KeyboardViewController`，`RequestsOpenAccess = YES`，`IsASCIICapable = NO`，`PrefersRightToLeft = NO` |
| `CoreKitTests` / `RimeKitTests` | — | 单元测试 | macOS 或模拟器 |

- **Entitlements**（两个 target 都要）：
  - `com.apple.security.application-groups = [group.<team>.cyime]`
- **Bundle ID / App Group 统一放在** `ios/Config/Shared.xcconfig`，自签前只改这一处 + 两份 `.entitlements`。
- **开放完全访问**：用户需在 设置 → 通用 → 键盘 → 键盘 → CyIME → 打开「允许完全访问」。这是 App Group 共享、剪贴板、跳主 App 的前提。
- **降级模式（无 App Group，如免费 Apple ID 签名）**：扩展退化为只用自己的沙盒 `Library/Rime`，使用内置默认方案与默认皮肤，不能与主 App 同步设置。详见 §6.3。

---

## 3. 工程结构与模块依赖

```
ios/
├─ CyIME.xcodeproj                      # 2 个 App target + 测试 target，引用本地 SPM 包
├─ Config/
│  ├─ Shared.xcconfig                   # Bundle ID、App Group、Team 占位
│  ├─ CyIME.entitlements
│  └─ CyIMEKeyboard.entitlements
├─ App/                                 # 主 App（SwiftUI）
│  ├─ CyIMEApp.swift
│  ├─ Onboarding/                       # 启用键盘、开启完全访问、首次部署向导
│  ├─ Schemas/                          # 方案启停/排序、部署、导入 .schema.yaml
│  ├─ Appearance/                       # 主题、自定义配色、字号、键形、预览键盘
│  ├─ Keys/                             # 14 键角标、手势、工具栏排列、底栏编辑
│  ├─ Models/                           # Phase 2：ONNX 模型管理
│  ├─ Backup/                           # 导出/导入 .cyimebackup（zip）
│  └─ Diagnostics/                      # 日志查看、内存、重置
├─ KeyboardExtension/                   # 键盘扩展（UIKit，无 storyboard）
│  ├─ KeyboardViewController.swift
│  ├─ Bridge/InputController.swift      # 事件 → 状态 → Rime
│  ├─ Bridge/InputState.swift
│  ├─ Gesture/GestureEngine.swift
│  ├─ Views/KeyboardRootView.swift
│  ├─ Views/KeysCanvasView.swift        # 行布局 + KeyButton 池
│  ├─ Views/CandidateBarView.swift
│  ├─ Views/ToolbarView.swift
│  ├─ Views/Panels/                     # SymbolPanel / ClipboardPanel / EditPanel
│  └─ Info.plist
├─ Packages/
│  ├─ CoreKit/                          # 纯 Swift，无 UIKit，可 macOS 单测
│  │  ├─ Layout/                        # LayoutModel、14 键派生规则、角标表、底栏模型
│  │  ├─ Theme/                         # ThemeSpec、颜色/渐变/键形解析
│  │  ├─ Config/                        # 设置模型 + xime.custom.yaml 子集解析
│  │  └─ Tests/                         # 含 Android 黄金用例对照测试
│  ├─ RimeKit/                          # RimeApi 封装
│  │  ├─ include/RimeKit.h
│  │  ├─ RimeEngine.mm                  # ObjC++ 桥接
│  │  ├─ RimeEngine.swift               # Swift 包装（串行队列约束）
│  │  └─ Vendor/librime.xcframework
│  ├─ StorageKit/                       # SharedStore 协议：AppGroupStore / SandboxStore
│  └─ ModelKit/                         # Phase 2：ONNX Runtime + 模型清单校验（仅主 App）
├─ Resources/
│  ├─ SharedSupport/                    # 从 Android 仓搬运：rime 方案/词库/字表、默认主题、字体
│  └─ Assets.xcassets                   # 仅主 App 使用；扩展内不加载位图
├─ Scripts/
│  ├─ build-librime-ios.sh              # CMake 构建 librime 依赖链 → xcframework
│  ├─ package-unsigned-ipa.sh           # archive + Payload zip
│  └─ export-golden-fixtures.sh         # 从 Android 仓导出对照用例 JSON
└─ docs/（本文件）
```

**依赖规则**

```
CoreKit（纯 Swift，无平台依赖）
   ▲                 ▲
StorageKit        RimeKit（ObjC++ + librime.xcframework）
   ▲                 ▲
   └──── App ────────┴──── KeyboardExtension
ModelKit：只允许 App 引用（Phase 2）
```

- `CoreKit` 不依赖 UIKit/Rime，保证布局与主题算法可在 macOS 快速单测。
- `RimeKit` 只暴露 Swift 值类型（`RimeSnapshot`、`RimeCandidate`），不向 UI 泄露 C 指针。

---

## 4. 核心设计

### 4.1 按键到上屏的数据流

```
触摸(UITouch)
  → GestureEngine：判定 tap / swipeUp / swipeDown / longPress / 14键左右滑 / 长按空格移光标
  → InputController.handle(event)
       ├─ 编码键  → RimeEngine.processKey(keysym, mask)        [串行队列]
       ├─ 候选键  → RimeEngine.selectCandidate(index) → commit
       ├─ 功能键  → 删除/回车/中英/切面板/移光标
       └─ 产出 RimeSnapshot { preedit, candidates[], highlighted, commit, asciiMode }
  → 主线程 render(snapshot)：
       preedit → 候选栏左侧编码标签（或 markedText，二选一）
       candidates → CandidateBarView 刷新
       commit → textDocumentProxy.insertText(...)
```

- **Rime 调用全部在 `rime.queue`（串行）**，UI 主线程只拿不可变快照。
- `processKey` 返回后立即取 `commit`（若 Rime 直接出字，如空格选首候选、标点、回车），由 InputController 统一上屏。
- 删除键：组装阶段发 `XK_BackSpace` 给 Rime（只删编码）；无编码时调 `textDocumentProxy.deleteBackward()`。

### 4.2 RimeKit（librime 桥）

**职责**：librime 初始化/部署/会话/按键/选词/选项/用户词库落盘、日志重定向。

```swift
public final class RimeEngine {
    public init(layout: RimeDirectories, logLevel: Int)
    public func deploy(fullCheck: Bool) async throws          // 主 App 调用；扩展仅降级首启时调用
    public func openSession(schemaId: String?) -> RimeSession
    public func closeSession(_ s: RimeSession)
    public func process(_ s: RimeSession, key: RimeKey) -> RimeSnapshot
    public func selectCandidate(_ s: RimeSession, index: Int) -> String?
    public func setOption(_ s: RimeSession, _ option: RimeOption, _ on: Bool)
    public func commitRaw(_ s: RimeSession) -> String?        // 回车/无编码上屏
    public func clearComposition(_ s: RimeSession)
    public func flushUserData()                                // 键盘收起/失焦时
}
```

要点：

1. **API 使用**：`rime_get_api()` → `RimeApi`（`setup`、`initialize`、`start_maintenance`、`join_maintenance_thread`、`create_session`、`process_key`、`get_context`、`get_commit`、`select_candidate`、`get_candidate`、`set_option`、`free_context`、`destroy_session`）。
2. **目录**：
   - `shared_data_dir`：扩展包内只读 `SharedSupport/`（或主 App bundle 内的同一份，二选一，避免重复占体积）。
   - `user_data_dir`：App Group `Library/Rime`（降级模式为扩展沙盒 `Library/Rime`）。
   - `log_dir`：`Library/Logs/rime`；`staging_dir` 不需要单独设。
   - **禁止把 `build/` 放回扩展包**：`build/` 由主 App 部署或在首次启动时生成到 `user_data_dir/build`。
3. **初始化时机**：扩展进程内 `RimeEngine` 单例，`viewWillAppear` 首次触发 `openSession`，进程存活期间复用；系统回收进程后自然重建。`RimeFinalize` 仅在明显空闲或退出前调用，避免每次弹键盘都冷启动。
4. **部署策略**：
   - 主 App 负责「首次部署 / 方案变更 / 角标与 14 键方案变更」后的 `deploy`，完成后写 `deploy.stamp`（包含配置 hash）。
   - 扩展启动时比对 stamp：一致直接加载；不一致但存在可用 `build/` 时先加载旧产物并提示「请打开 CyIME 完成部署」；完全没有 `build/` 时展示引导页（一个跳转主 App 的按钮，`extensionContext?.open` 需真机验证，失败则提示手动切换）。
5. **线程与内存**：所有 Rime 调用在 `DispatchQueue(label: "rime.session")`；`RimeContext` 取出后立即转成 Swift 值并 `free_context`，不跨队列持有指针。
6. **按键映射**：字母/数字/标点用 ASCII keysym（`'a'`=0x61…），功能键用 X11 keysym（`XK_BackSpace 0xff08`、`XK_Return 0xff0d`、`XK_Escape 0xff1b`、`XK_Left/Right`）；Shift 用 mask `kShiftMask`。空格、逗号、句号、分号交给 Rime 处理，翻页键可用 `,`/`.` 或 `-`/`=` 按方案定义。
7. **方案切换**：`select_schema(session, id)` 前先在主 App 启用并部署；扩展只切换已部署方案。

### 4.3 CoreKit（布局/主题/配置，Android 规则移植）

从 Android 源码直接移植的模块与黄金用例：

| CoreKit 模块 | Android 对应源 | 说明 |
|---|---|---|
| `LayoutModel` | `CustomKeyboardLayouts.kt`、`BuiltinLetterLayouts.kt` | 行结构、合并键分组、键权重（按字母数占格）、side key |
| `FourteenKey` | `FourteenKeySymbols.kt`、`MergedKeySymbols.kt` | 14 键三行 `[qw er ty ui op] [as df gh jk l] [zx cv bn m]`，每键上/下角标、单字母归属 |
| `MergedSchemaBuilder` | `CustomKeyboardLayouts.schema()`、`MergedLetterSpelling` | 由合并键规则生成 Rime `speller/algebra` 与精确拼写规则；**在主 App 部署时生成** `.schema.yaml` |
| `ThemeSpec` | `KeyboardPalette.kt`、`KeyboardTheme.kt`、`TonalThemes.kt` | `primary / keyboardBg / keyBg / specialKeyBg / enterKeyBg / keyText / candidateText / selectedText / divider` + `BackgroundConfig(solid/gradient/image)`，含浅/深两套 |
| `KeyboardLayout` 渲染参数 | `KeysConfigHelper.kt` 的 `keyboard.key` | `corner_radius`、`spacing_x/y`、行高/底部留白 |
| `AppConfig` | `SettingsPreferences` 外观子集 + `xime.custom.yaml` 的 `color_schemes`/`keyboard.*` 子集 | 字段名保持与 Android 兼容，主题/布局 YAML 可在两端复用 |

**对照测试**：写 `Scripts/export-golden-fixtures.sh` 在 Android 仓跑 JVM 单测导出 JSON（14 键 schema 输出、各主题解析后的色值、各布局键宽/角标表），CoreKit XCTest 逐字节/逐字段比对。移植出现偏差立即暴露，不靠肉眼。

### 4.4 键盘扩展 UI 架构（UIKit）

**视图层级**

```
KeyboardViewController.view
└─ KeyboardRootView (UIView, 手动 frame 布局)
   ├─ CandidateBarView       # 固定高 44pt；空闲时同一位置显示 ToolbarView
   │   └─ 候选横向列表（首项为 preedit 编码标签）+ 展开/收起按钮
   ├─ KeysCanvasView         # N 行字母键 + 底栏，KeyButton 复用池
   │   └─ KeyButton × ~40    # CALayer 圆角底 + 主标签 + 角标标签（CATextLayer/UILabel）
   └─ PanelHostView          # 需要时覆盖 KeysCanvasView 区域（符号/剪贴板/编辑）
```

- **布局计算**：CoreKit 根据键盘宽度（`view.bounds.width - 两侧边距`）、行权重、键间距算出每个键的 `CGRect`；`KeysCanvasView.layoutSubviews` 应用 frame，不在按键时重算。
- **KeyButton**：`UIControl` 子类或 `UIView` + 手势；高亮用 `isHighlighted` 改 `backgroundColor`/亮度；角标用次级 label（上/下角标、左右滑字母提示）；**不要每键一个 UIButton 子类承载复杂绘制**，必要时整块 `CALayer` 绘制。
- **手势**：`GestureEngine` 用 `touchesBegan/Moved/Ended` 在键盘根视图统一接管，按触点命中键 + 位移阈值判定 tap/上滑/下滑/长按/左右滑；触摸取消/多指回归 tap 语义。滑块阈值来自 CoreKit 设置（与 Android 的触发距离语义一致）。
- **候选栏**：固定高，最多 6–8 个候选；点击选词；右端箭头展开为列表浮层（覆盖在键盘上部，不改变键盘高度）；首候选高亮用主题 `accent`。
- **工具栏（空闲态）**：与候选栏同一横条；按钮顺序来自 `settings.toolbarOrder`；默认 `设置、输入方式、编辑、剪贴板、语音占位?` → 本期按需给 `设置(打开主App) / 输入方式(切方案) / 编辑 / 剪贴板 / 符号`，**不放收起键盘按钮**（iOS 扩展不能可靠收起自身键盘）。
- **面板**：`SymbolPanel`（常用/全角/半角符号网格）、`ClipboardPanel`（读取 `UIPasteboard.general`，需完全访问；粘贴有系统授权提示需真机适配）、`EditPanel`（左右移光标、删一词、粘贴、清空编码）。手写/OCR/语音面板不做。
- **键盘高度**：`height = 候选/工具栏 44 + 行高 × 行数 + 行距 + 底部安全区`；由根视图高度约束 / `inputView` 尺寸交给系统；`viewDidLayoutSubviews` 中尊重 `safeAreaInsets.bottom`。旋转仅竖屏/横屏自适应宽度，不做分体。
- **状态管理**：`InputState` 为值类型（`asciiMode`、`preedit`、`candidates`、`page`、`activePanel`、`pressedKey`），`InputController` 唯一修改者；视图层 `render(state, snapshot)` 无状态。

### 4.5 与宿主文本输入系统的交互策略

| 场景 | 方案 |
|---|---|
| 编码/preedit 显示 | **默认只显示在候选栏左侧**（对齐 Android「编码显示：候选栏」），不写 markedText，兼容性最好（微信/支付宝/搜索框）。可选设置 `preeditMode = markedText`，用 `textDocumentProxy.setMarkedText(_:selectedRange:)` 写入并 `unmarkText()` 结束 |
| 上屏 | `textDocumentProxy.insertText(text)`；markedText 模式下先 `unmarkText()` 再插入，避免双份 |
| 删除 | 有无编码都由 Rime 先处理 BackSpace；无编码时 `deleteBackward()`。长按连删用节流（约 50–80 ms 一次） |
| 回车 | 有编码：`commitRaw`（上屏原始字母/空）；无编码：`insertText("\n")`；搜索框/聊天框一致 |
| 光标移动 | 长按空格 → 左右滑：连续 `adjustTextPosition(in: ±1)`（按格数节流）；无法做到任意坐标定位 |
| 密码/安全输入框 | 依据 `textDocumentProxy.keyboardType` 与 `isSecureTextEntry` 不可用的事实：进入 `.asciiCapableNumberPad/.numberPad/.phonePad` 自动切数字布局；疑似安全框时关闭联想与用户词学习（Rime 选项/no-learn 会话参数），只给字母/数字 |
| 全选/复制选区 | `UITextDocumentProxy` 没有设置选区/全选 API，不做「选择/全选/剪切」按钮；剪贴板面板只做读取粘贴 |
| 数字/号码框 | `keyboardType` 命中数字类 → 临时数字键盘（复用现有数字布局） |

### 4.6 主 App 职责

1. **引导**：图文步骤（启用键盘 → 完全访问 → 首次部署 → 添加键盘），每步检测真实状态（`UITextInputMode.activeInputModes` 只能辅助判断，需提示手动确认）。
2. **方案与部署**：启用/停用/排序方案（雾凇全拼 26、中文九键、中文 14 键、小鹤双拼、可选五笔/笔画）；`deploy()` 带进度与日志；14 键派生 schema 由 `MergedSchemaBuilder` 生成后写入 `user_data_dir`。
3. **外观**：主题卡片（黑白、柔和蓝、薰衣草紫、iOS 渐变、讯飞深灰等）+ 自定义配色表单（对应 Android `color_schemes` 字段）+ 键形（圆角/方形/直角）、按键字号、角标提示、点按气泡开关；底部嵌入一个只读预览键盘（用 CoreKit + 同一套色值渲染，不启动 Rime）。
4. **按键与手势**：14 键/26 键角标编辑、上滑/下滑/长按动作、14 键左右滑选字母、Shift 分词开关、长按空格移光标、工具栏排列（拖动排序）、底部行显隐。
5. **备份恢复**：`.cyimebackup`（zip：settings.json + Rime user 目录的 yaml/自定义短语 + 主题图），通过 Files App/分享面板导入导出。
6. **模型（Phase 2）**：ONNX 整句模型清单（URL + sha256 + 体积 + 内存档位），下载到 App Group；扩展按「内存档位」决定是否加载，默认关闭。
7. **诊断**：Rime 日志尾部查看、导出日志、清除 build 缓存、部署状态与版本号。

### 4.7 存储布局

```
App Group 容器（group.<team>.cyime）
├─ Library/Preferences/settings.json        # AppConfig（Codable，原子写）
├─ Library/Themes/catalog.json              # 用户主题/自定义配色
├─ Library/Themes/images/…                  # 已压缩到 ≤2048px 的背景图
├─ Library/Rime/                            # user_data_dir
│   ├─ default.custom.yaml / 用户 .custom.yaml
│   ├─ build/                               # 主 App 预构建产物（扩展只读）
│   ├─ *.userdb/                            # 用户词库/学习记录（扩展写）
│   ├─ themes/ · fonts/                     # 主题图、自定义字体
│   └─ deploy.stamp                         # 配置 hash，扩展据此判断是否过期
├─ Library/Models/                          # Phase 2 模型文件
└─ Library/Logs/{rime.log, keyboard.log}
```

- 所有跨进程可见文件写完后使用「临时文件 + `replaceItemAt`」原子替换。
- **降级模式（无 App Group）**：`StorageKit` 切换为 `SandboxStore`，扩展只用自身 `Library/Rime`，初始从 `SharedSupport/default.custom.yaml` 拷贝；主 App 设置无法下发，仅在扩展内保留最近一次默认主题与默认布局。**完全访问关闭但已有 App Group entitlement 时**：扩展读 App Group 可能被系统拒绝，同样走 `SandboxStore` 只读降级，直到用户开启完全访问。

### 4.8 内存与性能预算

| 指标 | 目标 | 手段 |
|---|---|---|
| 扩展峰值内存（RSS） | ≤ 45 MB（设备可用内存足够，但按低内存机型留余量） | 扩展内无 SwiftUI、无位图；Rime 只加载启用的方案；背景图用后即释放；`didReceiveMemoryWarning` 清候选缓存/主题图 |
| 冷启动到首键可用 | ≤ 400 ms | 主 App 预构建 `build/`；会话复用；首帧只画当前页键；Rime 初始化在 `viewWillAppear` 异步触发并先显示骨架 |
| 单键到候选刷新 | p95 ≤ 60 ms | 串行 Rime 队列 + 值快照；候选栏 diff 更新；不在按键时重排布局 |
| 包体积 | 扩展自身 ≤ 25 MB（不含词库与模型） | librime 静态链接 + LTO；词库/字表放 App 侧或按需由主 App 放入共享目录 |

---

## 5. 对齐 Android 版与参考皮肤的可配置项

| 项 | iOS 实现位置 | 数据来源（Android 对应） |
|---|---|---|
| 14 键键位与底栏 | `CoreKit/FourteenKey` → `KeysCanvasView` | `FourteenKeySymbols`（`[qw er ty ui op][as df gh jk l][zx cv bn m]` + 底栏 `123 符 ， 空格 。 中 ↵`） |
| 角标（上/下） | `FourteenKey.symbols`，KeyButton 次级标签 | 同上；可编辑，支持「只显示上角标」 |
| 深色配色 | `ThemeSpec` → `theme_applier` | `KeyboardPalette`/`KeyboardTheme`；参考截图值：底/工具栏 `#1F1F1F`、键帽 `#474747`、主文字 `#FFFFFF`、次文字约 `#C2C2C2` |
| 按键形状与圆角 | `keyboard.key.corner_radius` | `KeysConfigHelper`；圆角 4–8 |
| 字号 | `keyTextSize`（pt） | 截图字母大，字号随键高比例（约键高 ×0.42） |
| Shift 分词 | Rime 层 `'` 分隔 + Shift 键显示「分词」 | Android「Shift 键分词」开关（默认关） |
| 左右滑选字母 | `GestureEngine` 左右滑 → 合并键内第 1/2 个字母 | Android「14 键左右滑选字母」 |
| 工具栏排列 | `settings.toolbarOrder` → `ToolbarView` | Android `ToolbarButton` 子集（设置/输入方式/编辑/剪贴板/符号/表情） |
| 候选栏编码标签 | CandidateBar 首项 | Android「编码显示：候选栏」 |

不做：玻璃/液态玻璃材质（改为不透明深色，省内存）、自定义图片背景（Phase 2 可只给主 App 预览，扩展内默认关闭）、动态莫奈取色。

---

## 6. 打包未签名 IPA 与自签流程

### 6.1 本地构建（Mac）

```bash
# 1) 首次：获取 librime.xcframework（M0 用固定 sha256 的预编译 1.16.1 产物；
#    自编译脚本 build-librime-ios.sh 留待 M1 在 Mac 上补齐并验证）
ios/Scripts/fetch-librime-ios.sh
ios/Scripts/bootstrap.sh          # xcodegen generate

# 2) 归档（不签名）
xcodebuild archive \
  -project ios/CyIME.xcodeproj -scheme CyIME -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/CyIME.xcarchive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# 若 archive 在无签名时报错，退回 build：
# xcodebuild build -project ios/CyIME.xcodeproj -scheme CyIME -configuration Release \
#   -sdk iphoneos -destination 'generic/platform=iOS' \
#   CONFIGURATION_BUILD_DIR=build/Release-iphoneos \
#   CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# 3) 打包 Payload
ios/Scripts/package-unsigned-ipa.sh
# 产出：build/CyIME-unsigned.ipa（内含 Payload/CyIME.app/PlugIns/CyIMEKeyboard.appex）
```

### 6.2 自行重签注意（交给使用者/重签工具）

1. **签名对象是两层**：外层 `CyIME.app` 与内层 `PlugIns/CyIMEKeyboard.appex` 都必须用同一证书、各自匹配的 provisioning profile 签名；只签外层会导致键盘不出现或闪退。
2. **Bundle ID 必须与 profile 一致**：`com.cyletix.cyime.ios` 与 `com.cyletix.cyime.ios.keyboard`，或先改 `Shared.xcconfig` 后重新出包再签。
3. **App Group 必须进 profile**：`group.<team>.cyime` 需在开发者账号的 App Groups 里创建并勾选到两个 App ID，profile 才会带该 entitlement。免费个人团队不支持 App Groups → 自动落入降级模式（无设置同步、固定默认皮肤）。
4. **无需 App Store/TestFlight**：GPLv3 下自用侧载没有问题；若把二进制分发给他人，需要同时提供对应源码（GPLv3 义务）。不分发、仅自用不触发。

---

## 7. 里程碑

| 阶段 | 内容 | 验收标准 |
|---|---|---|
| **M0 骨架/引擎** | Xcode 工程、CoreKit 空壳、RimeKit + librime.xcframework、主 App 能 `deploy()` 雾凇拼音 | macOS 单测：`processKey` 输入 `nihao` 取候选「你好」并 commit；未签名 IPA 能产出且 Payload 结构完整 |
| **M1 MVP 键盘** | 26 键 QWERTY + 候选栏 + 空格/删除/回车 + 中英切换 + 全角/半角标点 + 基础深色主题 | 真机重签安装，备忘录/微信/搜索框连续输入 100 字不崩；扩展峰值内存 ≤ 45 MB |
| **M2 14 键 + 外观** | 14 键布局、角标编辑、左右滑选字母、Shift 分词、主题/键形/字号、主 App 外观预览与配置下发、工具栏排列 | 与 Android 14 键键位/角标一致；参考截图深色配色在真机成立；设置改动重开键盘即生效 |
| **M3 完整输入与数据** | 9 键、小鹤双拼、五笔/笔画（按需）、符号/剪贴板/编辑面板、用户词库落盘、备份恢复、按键音/震动 | 各方案切换正常；词库重启不丢；备份导入后设置与词库恢复 |
| **M4 进阶（可选）** | 整句 ONNX 模型（内存档位控制，默认关）、自定义配色导入、字体、性能调优、诊断日志 | 模型开启时峰值仍 ≤ 60 MB；关闭时与 M2 无差异 |

---

## 8. 风险与对策

| 风险 | 影响 | 对策 |
|---|---|---|
| librime 及依赖（Boost/glog/leveldb/OpenCC/Marisa/yaml-cpp）iOS 交叉编译复杂 | M0 受阻 | 复用 Hamster / Universe Keyboard 等开源 iOS Rime 前端的构建配方与版本组合；产物打成 xcframework 入库，脚本仅开发者偶尔执行 |
| 扩展内存超限被系统杀（jetsam） | 键盘闪退回系统键盘 | 热路径纯 UIKit + 无位图；主 App 预构建；模型默认关；按 §4.8 指标实测（os_proc_available_memory + Instruments） |
| 无 App Group（免费签名/完全访问关闭） | 设置不同步，主题回默认 | `StorageKit` 双后端设计；引导页明确说明需付费开发者账号开启 App Group |
| 宿主 App 输入行为差异（微信/支付宝/搜索/密码框） | markedText 错位、重复上屏 | 默认候选栏内显示编码；只在确认兼容的宿主开启 markedText 选项；维护真机测试矩阵，按 App 记录兼容策略 |
| 部署产物过期（改方案/改 14 键规则后未重新部署） | 打字无候选或键位错位 | `deploy.stamp` hash 校验 + 扩展顶部提示条引导去主 App 部署 |
| UIKit 键盘扩展不支持任意收键盘/跳主 App 行为不一致 | 交互受限 | 不设「收起」按钮；跳主 App 用 `extensionContext?.open` 并准备兜底提示文案 |
| GPLv3 / 模型许可 | 分发合规 | iOS 仓库整体 GPLv3 公开；不引入 MathWriting 等 NC 模型；第三方依赖清单与 LICENSE 随包 |
| 开发机为 Windows | 无法本地编译 | 源码/资源/脚本在 Windows 编写后推到 Mac 或 macOS runner 构建；CoreKit 可先在 Mac 上 `swift test` |

---

## 9. 从 Android 仓到 iOS 的资产搬运清单

| 来源（Android 仓） | 去向（iOS） | 处理方式 |
|---|---|---|
| `resources` 下的 Rime 方案、雾凇词库、双拼、笔画/仓颉（启用项） | `ios/Resources/SharedSupport/` | 直接拷贝；剔除非目标方案与模型 |
| `FourteenKeySymbols.kt` / `MergedKeySymbols.kt` / `CustomKeyboardLayouts.kt` / `BuiltinLetterLayouts.kt` | `CoreKit/Layout` | 手工移植为 Swift + 黄金用例 |
| `KeyboardPalette.kt` / `KeyboardTheme.kt` / `TonalThemes.kt` | `CoreKit/Theme` | 平移数据结构与预设；iOS 侧新增「讯飞深灰」 |
| `KeysConfigHelper.kt`（color_schemes / keyboard.key 子集） | `CoreKit/Config` | 只保留主题/键形/角标/手势需要的字段，保持 YAML 字段名兼容 |
| `SettingsPreferences.kt` 外观与手势字段 | `CoreKit/Config` + 主 App 设置页 | 仅移植 iOS 支持的子集 |
| rime JNI 封装 | `RimeKit` | 依据 `RimeApi` 重新写 ObjC++ 桥接，不照搬 JNI 结构 |
| 所有 Compose Screen | `App/`、`KeyboardExtension/Views` | 重写，不移植代码 |
| 字幕/手写/OCR/语音/悬浮/插件 | — | 不在本期范围 |

---

## 10. 下一步

按 M0 开工顺序：① 建 Xcode 工程与 `Shared.xcconfig` → ② `build-librime-ios.sh` 产出 xcframework（或先接入社区预编译配方验证）→ ③ `RimeKit` 最小可运行单测（`nihao` → 「你好」）→ ④ 主 App 部署页 → ⑤ 键盘扩展首屏。
