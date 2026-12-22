import Foundation
import SwiftUI

import CoreKit
import RimeKit
import StorageKit

/// M0 自测：在真机/模拟器里走通「初始化 → 部署最小方案 → nihao → 你好」。
/// 真正的方案/外观管理界面在 M1–M3 中实现。
@MainActor
final class AppModel: ObservableObject {
    @Published var librimeVersion: String = RimeEngine.librimeVersion
    @Published var containerPath: String
    @Published var lines: [String] = []
    @Published var isRunning = false

    init() {
        containerPath = StorageKit.containerRoot().path
    }

    func runSelfTest() {
        guard !isRunning else { return }
        isRunning = true
        lines = []
        Task {
            await performSelfTest()
        }
    }

    private func append(_ line: String) {
        lines.append(line)
    }

    private func performSelfTest() async {
        defer { isRunning = false }
        append("librime \(RimeEngine.librimeVersion)")
        do {
            guard let supportURL = Bundle.main.url(forResource: "SharedSupport", withExtension: nil) else {
                append("✗ 主 App 包内缺少 SharedSupport 资源")
                return
            }
            let dirs = try StorageKit.prepare(sharedSupport: supportURL)
            containerPath = dirs.containerRoot.path
            append("容器: \(dirs.containerRoot.path)")
            append("用户目录: \(dirs.rimeUserData.path)")

            let directories = RimeDirectories(
                sharedDataDir: dirs.sharedSupport,
                userDataDir: dirs.rimeUserData,
                logDir: dirs.logs
            )
            let engine = try RimeEngine(directories: directories)
            append("✓ 引擎初始化")

            try await engine.deploy(fullCheck: true)
            append("✓ 部署完成（build 已生成）")

            let session = try engine.openSession(schemaId: "cyime_test")
            append("✓ 打开会话，方案: \(engine.currentSchemaId(session: session) ?? "nil")")

            var typed = RimeSnapshot.empty
            for character in "nihao" {
                typed = engine.processCharacter(character, session: session)
            }
            let candidatesPreview = typed.candidates.prefix(5).joined(separator: " / ")
            append("编码: \(typed.preedit)　候选: \(candidatesPreview)")

            let committed = engine.processKey(RimeKey.space, session: session)
            let committedText = committed.commitText ?? "nil"
            append("上屏: \(committedText)")
            if committed.commitText == "你好" {
                append("✓ M0 自测通过")
            } else {
                append("✗ 期望上屏「你好」，实际: \(committedText)")
            }

            engine.closeSession(session)
            // 不调用 engine.shutdown()：librime/glog 每个进程只能初始化一次，
            // finalize 后再次初始会失败；保持进程级初始化，重复点击自测可复用同一引擎状态。
        } catch {
            append("✗ 自测失败: \(error.localizedDescription)")
        }
    }
}
