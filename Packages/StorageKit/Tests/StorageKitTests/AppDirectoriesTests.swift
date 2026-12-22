import XCTest
@testable import StorageKit

final class AppDirectoriesTests: XCTestCase {
    func testPrepareCreatesWritableDirectories() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent(
            "storagekit-tests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let shared = tempRoot.appendingPathComponent("SharedSupport", isDirectory: true)
        try fm.createDirectory(at: shared, withIntermediateDirectories: true)

        // 使用不会被系统占用的无效组名，强制走沙盒回退分支。
        let dirs = try StorageKit.prepare(
            sharedSupport: shared,
            appGroupID: "group.invalid.cyime.tests")

        XCTAssertEqual(dirs.sharedSupport, shared.standardizedFileURL)
        XCTAssertTrue(fm.fileExists(atPath: dirs.rimeUserData.path))
        XCTAssertTrue(fm.fileExists(atPath: dirs.logs.path))
        XCTAssertTrue(dirs.rimeUserData.path.hasSuffix("Library/Rime"))
        XCTAssertTrue(dirs.logs.path.hasSuffix("Library/Logs"))
        XCTAssertTrue(dirs.rimeUserData.path.hasPrefix(dirs.containerRoot.path))
    }

    func testContainerRootIsStable() {
        let first = StorageKit.containerRoot(appGroupID: "group.invalid.cyime.tests")
        let second = StorageKit.containerRoot(appGroupID: "group.invalid.cyime.tests")
        XCTAssertEqual(first, second)
    }
}
