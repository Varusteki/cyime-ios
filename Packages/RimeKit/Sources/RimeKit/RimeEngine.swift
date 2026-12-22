import Foundation
import CRimeBridge

/// librime 的 Swift 包装。
///
/// 线程模型：所有 librime 调用都经由内部串行队列 `queue` 执行，对外暴露的方法可安全地从
/// 任意线程调用；不要在本引擎的调用栈里再次调用本引擎（避免死锁）。
///
/// 进程级限制：librime（带 glog）每个进程只能初始化一次，`shutdown()` 调用 `RimeFinalize()`
/// 之后无法在同一进程内再次初始化（会抛 `RimeError.initializationFailed`，不会崩溃）。
/// 因此整个进程应只保留一个 `RimeEngine` 实例；测试等场景请共享同一实例。
///
/// 生命周期：
/// ```swift
/// let engine = try RimeEngine(directories: dirs)
/// try await engine.deploy(fullCheck: true)
/// let session = try engine.openSession(schemaId: "cyime_test")
/// let snap = engine.processKey(RimeKey.character("a"), session: session)
/// engine.closeSession(session)
/// engine.shutdown()
/// ```
///
/// 部署（`deploy`）耗时较长，按架构约定只在主 App 或测试里调用；键盘扩展只加载已部署产物。
public final class RimeEngine: @unchecked Sendable {
    public static var librimeVersion: String {
        CRimeEngine.librimeVersion()
    }

    private let queue = DispatchQueue(label: "im.cyime.rime.engine", qos: .userInitiated)
    private let bridge: CRimeEngine
    private var isShutdown = false

    /// 初始化并启动 librime（RimeSetup + RimeInitialize）。
    ///
    /// - Parameters:
    ///   - directories: 共享/用户/日志目录。
    ///   - minLogLevel: 0=INFO 1=WARNING 2=ERROR 3=FATAL，默认 1。
    ///   - distributionVersion: 写入 RimeTraits 的发行版本号。
    public init(
        directories: RimeDirectories,
        minLogLevel: Int32 = 1,
        distributionVersion: String = "0.1.0"
    ) throws {
        let traits = CRimeTraits(
            sharedDataDir: directories.sharedDataDir.path,
            userDataDir: directories.userDataDir.path,
            logDir: directories.logDir.path
        )
        traits.minLogLevel = minLogLevel
        traits.distributionVersion = distributionVersion
        if let prebuilt = directories.prebuiltDataDir {
            traits.prebuiltDataDir = prebuilt.path
        }
        if let staging = directories.stagingDir {
            traits.stagingDir = staging.path
        }

        let bridge = CRimeEngine(traits: traits)
        self.bridge = bridge

        let initialized: Bool = queue.sync { bridge.initializeEngine() }
        guard initialized else {
            throw RimeError.initializationFailed
        }
    }

    // MARK: - Deployment

    /// 触发 Rime 部署（维护线程）并等待完成。
    public func deploy(fullCheck: Bool = true) async throws {
        let bridge = self.bridge
        let queue = self.queue
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                if bridge.deploy(fullCheck: fullCheck) {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: RimeError.deploymentFailed)
                }
            }
        }
    }

    // MARK: - Sessions

    /// 打开会话；`schemaId` 非空时立即切换方案（方案必须已部署）。
    public func openSession(schemaId: String? = nil) throws -> RimeSession {
        try queue.sync {
            guard !isShutdown, let handle = bridge.createSession() else {
                throw RimeError.sessionCreationFailed
            }
            if let schemaId, !schemaId.isEmpty {
                guard bridge.selectSchema(schemaId, session: handle) else {
                    bridge.destroySession(handle)
                    throw RimeError.selectSchemaFailed
                }
            }
            return RimeSession(handle: handle)
        }
    }

    public func closeSession(_ session: RimeSession) {
        queue.sync {
            bridge.destroySession(session.handle)
        }
    }

    /// 当前会话使用的方案 id。
    public func currentSchemaId(session: RimeSession) -> String? {
        queue.sync {
            bridge.currentSchemaId(session: session.handle)
        }
    }

    public func selectSchema(_ schemaId: String, session: RimeSession) -> Bool {
        queue.sync {
            bridge.selectSchema(schemaId, session: session.handle)
        }
    }

    // MARK: - Input

    /// 处理一次按键（含取 commit 与 context）。
    public func processKey(_ keycode: Int32, mask: Int32 = 0, session: RimeSession) -> RimeSnapshot {
        queue.sync {
            guard let objc = bridge.processKey(keycode, mask: mask, session: session.handle) else {
                return .empty
            }
            return RimeSnapshot(objc)
        }
    }

    /// 便捷重载：输入单个字符。
    public func processCharacter(_ character: Character, session: RimeSession) -> RimeSnapshot {
        processKey(RimeKey.character(character), session: session)
    }

    /// 选择当前页第 `index` 个候选。索引无效返回 nil。
    public func selectCandidate(onCurrentPage index: Int, session: RimeSession) -> RimeSnapshot? {
        queue.sync {
            guard let objc = bridge.selectCandidate(onCurrentPage: index, session: session.handle) else {
                return nil
            }
            return RimeSnapshot(objc)
        }
    }

    /// 清空当前编码。
    public func clearComposition(session: RimeSession) -> RimeSnapshot {
        queue.sync {
            guard let objc = bridge.clearComposition(session: session.handle) else {
                return .empty
            }
            return RimeSnapshot(objc)
        }
    }

    /// 设置运行时选项，例如 `ascii_mode`、`ascii_punct`、`full_shape`。
    @discardableResult
    public func setOption(_ option: String, value: Bool, session: RimeSession) -> Bool {
        queue.sync {
            bridge.setOption(option, value: value, session: session.handle)
        }
    }

    /// 同步用户数据（用户词库落盘）。
    @discardableResult
    public func syncUserData() -> Bool {
        queue.sync {
            bridge.syncUserData()
        }
    }

    // MARK: - Shutdown

    /// 调用 RimeFinalize。幂等；调用后引擎不可再使用。
    public func shutdown() {
        queue.sync {
            guard !isShutdown else { return }
            isShutdown = true
            bridge.finalizeEngine()
        }
    }
}
