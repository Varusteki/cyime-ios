import UIKit

/// M0 键盘扩展骨架。
///
/// 目的只有一个：验证扩展能被系统加载、能嵌入主 App、能通过 `textDocumentProxy` 上屏/删除。
/// M1 起由 `KeyboardRootView` + `InputController` + `RimeEngine` 接管（见 docs/ios/architecture.md）。
final class KeyboardViewController: UIInputViewController {
    private let titleLabel = UILabel()
    private let hintLabel = UILabel()
    private let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = UIColor(
            red: 0x1F / 255.0,
            green: 0x1F / 255.0,
            blue: 0x1F / 255.0,
            alpha: 1.0
        )

        titleLabel.text = "CyIME 键盘 · M0 骨架"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textAlignment = .center

        hintLabel.text = "系统键盘扩展已加载；完整 14 键键盘在 M1 接入。"
        hintLabel.textColor = UIColor(white: 0.76, alpha: 1.0)
        hintLabel.font = .systemFont(ofSize: 12)
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0

        stack.axis = .vertical
        stack.spacing = 10
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(hintLabel)
        stack.addArrangedSubview(makeButton(title: "插入「你好」", action: #selector(insertHello)))
        stack.addArrangedSubview(makeButton(title: "删除一格", action: #selector(deleteOne)))
        stack.addArrangedSubview(makeButton(title: "切换下一个输入法", action: #selector(nextKeyboard)))

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        // 键盘扩展高度：由系统最终决定，这里给一个低优先级的建议值。
        let height = view.heightAnchor.constraint(equalToConstant: 220)
        height.priority = UILayoutPriority(999)
        height.isActive = true
    }

    // MARK: - Actions

    @objc private func insertHello() {
        textDocumentProxy.insertText("你好")
    }

    @objc private func deleteOne() {
        textDocumentProxy.deleteBackward()
    }

    @objc private func nextKeyboard() {
        advanceToNextInputMode()
    }

    // MARK: - UI helpers

    private func makeButton(title: String, action: Selector) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.baseBackgroundColor = UIColor(
            red: 0x47 / 255.0,
            green: 0x47 / 255.0,
            blue: 0x47 / 255.0,
            alpha: 1.0
        )
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = 6

        let button = UIButton(configuration: configuration)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }
}
