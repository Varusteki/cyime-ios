import SwiftUI

import CoreKit

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        NavigationStack {
            List {
                Section("M0 骨架") {
                    LabeledContent("librime", value: model.librimeVersion)
                    LabeledContent("App Group 容器", value: model.containerPath)
                    LabeledContent(
                        "参考主题",
                        value: "\(KeyboardTheme.iflytekDark.name) · 底 \(KeyboardTheme.iflytekDark.keyboardBackground.hexString) · 键 \(KeyboardTheme.iflytekDark.keyBackground.hexString)"
                    )
                    LabeledContent(
                        "14 键布局",
                        value: "\(FourteenKeyLayout.builtin.rowKeyCounts.map(String.init).joined(separator: "/")) · \(FourteenKeyLayout.builtin.allKeys.count) 键"
                    )
                }

                Section {
                    Button {
                        model.runSelfTest()
                    } label: {
                        Label("运行：部署 → 输入 nihao → 上屏", systemImage: "play.fill")
                    }
                    .disabled(model.isRunning)

                    if model.isRunning {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("执行中…")
                                .foregroundStyle(.secondary)
                        }
                    }

                    ForEach(Array(model.lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                    }
                } header: {
                    Text("RimeKit 自测（最小方案 cyime_test）")
                } footer: {
                    Text("这是 M0 的引擎链路验证入口；键盘扩展目前只提供骨架按钮，完整键盘在 M1 接入。")
                }
            }
            .navigationTitle("CyIME · M0")
        }
    }
}

#Preview {
    ContentView()
}
