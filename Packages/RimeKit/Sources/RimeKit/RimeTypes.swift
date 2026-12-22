import Foundation
import CRimeBridge

/// RimeKit 对外错误。
public enum RimeError: Error, LocalizedError, Equatable, Sendable {
    case engineUnavailable
    case initializationFailed
    case deploymentFailed
    case sessionCreationFailed
    case selectSchemaFailed

    public var errorDescription: String? {
        switch self {
        case .engineUnavailable:
            return "librime 不可用"
        case .initializationFailed:
            return "librime 初始化失败"
        case .deploymentFailed:
            return "Rime 部署失败（start_maintenance 返回 false）"
        case .sessionCreationFailed:
            return "创建 Rime 会话失败"
        case .selectSchemaFailed:
            return "切换 Rime 方案失败"
        }
    }
}

/// librime 运行目录。
///
/// - `sharedDataDir`：只读共享数据（`default.yaml`、`*.schema.yaml`、`*.dict.yaml` 等）。
/// - `userDataDir`：可写的用户目录；部署产物 `build/` 与用户词库写在这里。
/// - `logDir`：librime 日志目录。
public struct RimeDirectories: Equatable, Sendable {
    public var sharedDataDir: URL
    public var userDataDir: URL
    public var logDir: URL
    /// 可选：预构建数据目录（默认 `<sharedDataDir>/build`）。
    public var prebuiltDataDir: URL?
    /// 可选：部署输出目录（默认 `<userDataDir>/build`）。
    public var stagingDir: URL?

    public init(
        sharedDataDir: URL,
        userDataDir: URL,
        logDir: URL,
        prebuiltDataDir: URL? = nil,
        stagingDir: URL? = nil
    ) {
        self.sharedDataDir = sharedDataDir
        self.userDataDir = userDataDir
        self.logDir = logDir
        self.prebuiltDataDir = prebuiltDataDir
        self.stagingDir = stagingDir
    }
}

/// 已打开的 Rime 会话句柄。由 `RimeEngine` 创建与销毁，不要跨引擎实例复用。
public final class RimeSession: @unchecked Sendable {
    internal let handle: CRimeSession

    internal init(handle: CRimeSession) {
        self.handle = handle
    }

    /// RimeSessionId 原值（调试用）。
    public var rawValue: UInt { handle.sessionId }
}

/// 一次按键/选词之后的不可变快照。
public struct RimeSnapshot: Equatable, Sendable {
    /// 当前编码（`composition.preedit`）。
    public var preedit: String
    /// 光标处首选候选的上屏预览（`commit_text_preview`）。
    public var commitPreview: String
    /// 本次操作上屏的文本；没有上屏时为 nil。
    public var commitText: String?
    /// 当前页候选文本。
    public var candidates: [String]
    /// 当前页高亮候选下标，-1 表示无高亮。
    public var highlightedIndex: Int
    public var pageSize: Int
    public var pageNo: Int
    public var isLastPage: Bool
    /// `process_key` 是否返回 handled。
    public var keyHandled: Bool

    public init(
        preedit: String = "",
        commitPreview: String = "",
        commitText: String? = nil,
        candidates: [String] = [],
        highlightedIndex: Int = -1,
        pageSize: Int = 0,
        pageNo: Int = 0,
        isLastPage: Bool = true,
        keyHandled: Bool = false
    ) {
        self.preedit = preedit
        self.commitPreview = commitPreview
        self.commitText = commitText
        self.candidates = candidates
        self.highlightedIndex = highlightedIndex
        self.pageSize = pageSize
        self.pageNo = pageNo
        self.isLastPage = isLastPage
        self.keyHandled = keyHandled
    }

    /// 由 CRimeBridge 快照转换（模块内部使用）。
    init(_ objc: CRimeSnapshot) {
        self.init(
            preedit: objc.preedit,
            commitPreview: objc.commitPreview,
            commitText: objc.commitText,
            candidates: objc.candidates,
            highlightedIndex: objc.highlightedIndex,
            pageSize: objc.pageSize,
            pageNo: objc.pageNo,
            isLastPage: objc.isLastPage,
            keyHandled: objc.keyHandled
        )
    }

    public static let empty = RimeSnapshot()
}

/// Rime 按键常量（X11 keysym 与修饰键掩码）。
///
/// 可打印 ASCII 字符的 keysym 就是其字节值（`'a' == 0x61`），直接用 `RimeKey.character(_:)`。
public enum RimeKey {
    public static let backSpace: Int32 = 0xFF08
    public static let tab: Int32 = 0xFF09
    public static let `return`: Int32 = 0xFF0D
    public static let escape: Int32 = 0xFF1B
    public static let delete: Int32 = 0xFFFF
    public static let space: Int32 = 0x0020
    public static let comma: Int32 = 0x002C
    public static let period: Int32 = 0x002E
    public static let left: Int32 = 0xFF51
    public static let up: Int32 = 0xFF52
    public static let right: Int32 = 0xFF53
    public static let down: Int32 = 0xFF54
    public static let pageUp: Int32 = 0xFF55
    public static let pageDown: Int32 = 0xFF56

    public static let shiftMask: Int32 = 1 << 0
    public static let controlMask: Int32 = 1 << 2
    public static let altMask: Int32 = 1 << 3
    public static let releaseMask: Int32 = 1 << 30

    /// 单字符 ASCII keysym。
    public static func character(_ character: Character) -> Int32 {
        guard let scalar = character.unicodeScalars.first, scalar.isASCII else { return 0 }
        return Int32(scalar.value)
    }
}
