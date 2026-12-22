import Foundation
import XCTest
@testable import RimeKit

/// 记录 Task 内的部署错误（跨并发域传递用）。
private final class DeployErrorBox: @unchecked Sendable {
    var error: Error?
}

/// RimeKit 端到端单测：初始化 → 部署最小方案 → 输入 `nihao` → 候选「你好」→ 上屏。
///
/// 重要：librime（带 glog 日志）每个进程只能初始化一次，`RimeFinalize` 之后再次 `RimeInitialize`
/// 会触发 `InitGoogleLogging() twice` 崩溃。因此整个测试类共享同一个 `RimeEngine` 实例与一次部署，
/// 每个用例只新建/销毁自己的 Rime 会话（与真实 App 中"一个进程一个引擎"的用法一致）。
///
/// 需要 `Vendor/` 下的预编译 xcframework，先运行：`Scripts/fetch-librime-ios.sh`。
final class RimeEngineTests: XCTestCase {
    private static var tempRoot: URL!
    private static var engine: RimeEngine!
    private var session: RimeSession?

    // MARK: - Shared lifecycle

    override class func setUp() {
        super.setUp()
        do {
            let fm = FileManager.default
            let root = fm.temporaryDirectory.appendingPathComponent(
                "rimekit-tests-\(UUID().uuidString)", isDirectory: true)
            let shared = root.appendingPathComponent("shared", isDirectory: true)
            let user = root.appendingPathComponent("user", isDirectory: true)
            let logs = root.appendingPathComponent("logs", isDirectory: true)
            try fm.createDirectory(at: shared, withIntermediateDirectories: true)
            try fm.createDirectory(at: user, withIntermediateDirectories: true)
            try fm.createDirectory(at: logs, withIntermediateDirectories: true)

            let fixtures = try Self.fixtureDirectory()
            for item in try fm.contentsOfDirectory(at: fixtures, includingPropertiesForKeys: nil) {
                try fm.copyItem(at: item, to: shared.appendingPathComponent(item.lastPathComponent))
            }
            tempRoot = root

            let directories = RimeDirectories(sharedDataDir: shared, userDataDir: user, logDir: logs)
            let engine = try RimeEngine(directories: directories, minLogLevel: 1)
            Self.engine = engine

            // class setUp 是同步方法，用信号量等待 async deploy 完成。
            let box = DeployErrorBox()
            let semaphore = DispatchSemaphore(value: 0)
            Task {
                do {
                    try await engine.deploy(fullCheck: true)
                } catch {
                    box.error = error
                }
                semaphore.signal()
            }
            semaphore.wait()
            if let error = box.error {
                fatalError("Rime 部署失败: \(error.localizedDescription)")
            }
        } catch {
            fatalError("RimeEngineTests 初始化失败: \(error.localizedDescription)")
        }
    }

    override class func tearDown() {
        engine?.shutdown()
        engine = nil
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
        tempRoot = nil
        super.tearDown()
    }

    override func setUpWithError() throws {
        session = try Self.engine.openSession(schemaId: "cyime_test")
    }

    override func tearDownWithError() throws {
        if let session {
            Self.engine.closeSession(session)
        }
        session = nil
    }

    // MARK: - Helpers

    private static func fixtureDirectory() throws -> URL {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: RimeEngineTests.self)
        #endif
        guard let url = bundle.url(forResource: "Fixtures", withExtension: nil) else {
            throw XCTSkip("Fixtures 资源未打包进测试 bundle")
        }
        return url
    }

    @discardableResult
    private func type(_ text: String, session: RimeSession) -> RimeSnapshot {
        var snapshot = RimeSnapshot.empty
        for character in text {
            snapshot = Self.engine.processCharacter(character, session: session)
        }
        return snapshot
    }

    // MARK: - Tests

    func testLibrimeVersionIsReported() {
        let version = RimeEngine.librimeVersion
        XCTAssertFalse(version.isEmpty, "librime 版本号不应为空")
        XCTAssertTrue(version.hasPrefix("1."), "预期 librime 1.x，实际: \(version)")
    }

    func testDeployWritesBuildArtifacts() throws {
        let session = try XCTUnwrap(self.session)
        XCTAssertEqual(Self.engine.currentSchemaId(session: session), "cyime_test")

        let buildDir = Self.tempRoot.appendingPathComponent("user/build", isDirectory: true)
        var isDirectory: ObjCBool = false
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: buildDir.path, isDirectory: &isDirectory),
            "部署后应存在 user/build 目录")
        XCTAssertTrue(isDirectory.boolValue)

        let files = try FileManager.default.contentsOfDirectory(atPath: buildDir.path)
        XCTAssertTrue(
            files.contains { $0.hasPrefix("cyime_test") },
            "build 目录应包含 cyime_test 的编译产物，实际: \(files)")
    }

    func testTypingNihaoOffersHelloAndSpaceCommits() throws {
        let session = try XCTUnwrap(self.session)

        let typed = type("nihao", session: session)
        XCTAssertFalse(typed.preedit.isEmpty, "输入 nihao 后应有编码")
        XCTAssertEqual(typed.candidates.first, "你好", "首选候选应为「你好」，实际: \(typed.candidates)")

        let committed = Self.engine.processKey(RimeKey.space, session: session)
        XCTAssertEqual(committed.commitText, "你好")
        XCTAssertTrue(committed.preedit.isEmpty, "上屏后编码应清空")
        XCTAssertTrue(committed.candidates.isEmpty, "上屏后不应再有候选")
    }

    func testSelectCandidateOnCurrentPageCommitsText() throws {
        let session = try XCTUnwrap(self.session)

        let typed = type("nihao", session: session)
        XCTAssertEqual(typed.candidates.first, "你好")

        let selected = Self.engine.selectCandidate(onCurrentPage: 0, session: session)
        XCTAssertNotNil(selected, "选择第 0 个候选应成功")
        XCTAssertEqual(selected?.commitText, "你好")
        XCTAssertEqual(selected?.preedit, "")
    }

    func testClearCompositionDropsPreeditAndCandidates() throws {
        let session = try XCTUnwrap(self.session)

        let typed = type("nihao", session: session)
        XCTAssertFalse(typed.candidates.isEmpty)

        let cleared = Self.engine.clearComposition(session: session)
        XCTAssertEqual(cleared.preedit, "")
        XCTAssertTrue(cleared.candidates.isEmpty)
        XCTAssertNil(cleared.commitText)
    }

    func testOptionToggleAndBackspaceWithinComposition() throws {
        let session = try XCTUnwrap(self.session)

        type("nih", session: session)
        let afterBackspace = Self.engine.processKey(RimeKey.backSpace, session: session)
        XCTAssertEqual(afterBackspace.preedit, "ni")

        // 清空编码并切到西文模式：后续字母不再进入中文编码（直接上屏或不组成编码）。
        _ = Self.engine.clearComposition(session: session)
        XCTAssertTrue(Self.engine.setOption("ascii_mode", value: true, session: session))
        let ascii = Self.engine.processKey(RimeKey.character("a"), session: session)
        XCTAssertTrue(
            ascii.commitText == "a" || ascii.preedit.isEmpty,
            "西文模式下字母不应形成中文编码，实际: commit=\(ascii.commitText ?? "nil") preedit=\(ascii.preedit)")
        XCTAssertTrue(Self.engine.setOption("ascii_mode", value: false, session: session))
    }
}
