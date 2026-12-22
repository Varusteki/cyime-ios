import Foundation
import XCTest
@testable import RimeKit

/// RimeKit 端到端单测：初始化 → 部署最小方案 → 输入 `nihao` → 候选「你好」→ 上屏。
///
/// 需要 `Vendor/librime.xcframework` 等 9 个预编译 xcframework，先运行：
/// `ios/Scripts/fetch-librime-ios.sh`。
final class RimeEngineTests: XCTestCase {
    private var tempRoot: URL!
    private var engine: RimeEngine!
    private var session: RimeSession?

    // MARK: - Setup

    override func setUpWithError() throws {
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
        engine = try RimeEngine(directories: directories, minLogLevel: 1)
    }

    override func tearDownWithError() throws {
        if let session, let engine {
            engine.closeSession(session)
        }
        session = nil
        engine?.shutdown()
        engine = nil
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
        tempRoot = nil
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

    /// 部署最小测试方案并打开 `cyime_test` 会话。
    private func deployAndOpenSession() async throws -> RimeSession {
        try await engine.deploy(fullCheck: true)
        let session = try engine.openSession(schemaId: "cyime_test")
        self.session = session
        return session
    }

    @discardableResult
    private func type(_ text: String, session: RimeSession) -> RimeSnapshot {
        var snapshot = RimeSnapshot.empty
        for character in text {
            snapshot = engine.processCharacter(character, session: session)
        }
        return snapshot
    }

    // MARK: - Tests

    func testLibrimeVersionIsReported() {
        let version = RimeEngine.librimeVersion
        XCTAssertFalse(version.isEmpty, "librime 版本号不应为空")
        XCTAssertTrue(version.hasPrefix("1."), "预期 librime 1.x，实际: \(version)")
    }

    func testDeployWritesBuildArtifacts() async throws {
        let session = try await deployAndOpenSession()
        XCTAssertEqual(engine.currentSchemaId(session: session), "cyime_test")

        let buildDir = tempRoot.appendingPathComponent("user/build", isDirectory: true)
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

    func testTypingNihaoOffersHelloAndSpaceCommits() async throws {
        let session = try await deployAndOpenSession()

        let typed = type("nihao", session: session)
        XCTAssertFalse(typed.preedit.isEmpty, "输入 nihao 后应有编码")
        XCTAssertEqual(typed.candidates.first, "你好", "首选候选应为「你好」，实际: \(typed.candidates)")

        let committed = engine.processKey(RimeKey.space, session: session)
        XCTAssertEqual(committed.commitText, "你好")
        XCTAssertTrue(committed.preedit.isEmpty, "上屏后编码应清空")
        XCTAssertTrue(committed.candidates.isEmpty, "上屏后不应再有候选")
    }

    func testSelectCandidateOnCurrentPageCommitsText() async throws {
        let session = try await deployAndOpenSession()

        let typed = type("nihao", session: session)
        XCTAssertEqual(typed.candidates.first, "你好")

        let selected = engine.selectCandidate(onCurrentPage: 0, session: session)
        XCTAssertNotNil(selected, "选择第 0 个候选应成功")
        XCTAssertEqual(selected?.commitText, "你好")
        XCTAssertEqual(selected?.preedit, "")
    }

    func testClearCompositionDropsPreeditAndCandidates() async throws {
        let session = try await deployAndOpenSession()

        let typed = type("nihao", session: session)
        XCTAssertFalse(typed.candidates.isEmpty)

        let cleared = engine.clearComposition(session: session)
        XCTAssertEqual(cleared.preedit, "")
        XCTAssertTrue(cleared.candidates.isEmpty)
        XCTAssertNil(cleared.commitText)
    }

    func testOptionToggleAndBackspaceWithinComposition() async throws {
        let session = try await deployAndOpenSession()

        type("nih", session: session)
        let afterBackspace = engine.processKey(RimeKey.backSpace, session: session)
        XCTAssertEqual(afterBackspace.preedit, "ni")

        // 清空编码并切到西文模式：后续字母不再进入中文编码（直接上屏或不组成编码）。
        _ = engine.clearComposition(session: session)
        XCTAssertTrue(engine.setOption("ascii_mode", value: true, session: session))
        let ascii = engine.processKey(RimeKey.character("a"), session: session)
        XCTAssertTrue(
            ascii.commitText == "a" || ascii.preedit.isEmpty,
            "西文模式下字母不应形成中文编码，实际: commit=\(ascii.commitText ?? "nil") preedit=\(ascii.preedit)")
        XCTAssertTrue(engine.setOption("ascii_mode", value: false, session: session))
    }
}
