import Foundation

/// 应用运行所需的目录集合。Rime 的 `shared_data_dir` 只读、`user_data_dir` 可写。
public struct AppDirectories: Equatable, Sendable {
    /// App Group 容器根目录（不可用时为应用沙盒内的回退目录）。
    public let containerRoot: URL
    /// Rime 只读共享数据目录（M0：主 App 包内的 `SharedSupport/`）。
    public let sharedSupport: URL
    /// Rime 用户数据目录：`<containerRoot>/Library/Rime`。
    public let rimeUserData: URL
    /// 日志目录：`<containerRoot>/Library/Logs`。
    public let logs: URL

    public init(containerRoot: URL, sharedSupport: URL, rimeUserData: URL, logs: URL) {
        self.containerRoot = containerRoot
        self.sharedSupport = sharedSupport
        self.rimeUserData = rimeUserData
        self.logs = logs
    }
}

public enum StorageKit {
    /// 默认 App Group ID，与 `ios/Config/*.entitlements` 保持一致。
    public static let defaultAppGroupID = "group.com.cyletix.cyime"

    /// 返回 App Group 容器 URL。
    ///
    /// 当 App Group entitlement 缺失（免费 Apple ID 签名、重签时未注入 entitlement、或
    /// 键盘扩展未获得完全访问）时，`containerURL` 返回 nil 或不可用，此时回退到应用沙盒的
    /// `Application Support/CyIME`，保证引擎仍可初始化（对应架构文档的降级模式）。
    public static func containerRoot(
        appGroupID: String = defaultAppGroupID,
        fileManager: FileManager = .default
    ) -> URL {
        #if os(iOS) || os(macOS)
        if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return groupURL.standardizedFileURL
        }
        #endif
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("CyIME", isDirectory: true).standardizedFileURL
    }

    /// 计算目录结构并创建可写目录（`Library/Rime`、`Library/Logs`）。
    ///
    /// - Parameters:
    ///   - sharedSupport: Rime 只读共享数据目录（通常来自 App/扩展包内 `SharedSupport/`）。
    ///   - appGroupID: App Group ID；自签后若改了组名需要传入新值。
    public static func prepare(
        sharedSupport: URL,
        appGroupID: String = defaultAppGroupID,
        fileManager: FileManager = .default
    ) throws -> AppDirectories {
        let root = containerRoot(appGroupID: appGroupID, fileManager: fileManager)
        let rime = root.appendingPathComponent("Library/Rime", isDirectory: true)
        let logs = root.appendingPathComponent("Library/Logs", isDirectory: true)
        try fileManager.createDirectory(at: rime, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: logs, withIntermediateDirectories: true)
        return AppDirectories(
            containerRoot: root,
            sharedSupport: sharedSupport.standardizedFileURL,
            rimeUserData: rime.standardizedFileURL,
            logs: logs.standardizedFileURL
        )
    }
}
