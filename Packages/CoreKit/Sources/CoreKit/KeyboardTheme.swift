import Foundation

/// 8 位 sRGB 颜色（仅键盘主题用，不含 alpha）。
public struct RGB: Equatable, Hashable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// 从 `0xRRGGBB` 解析；超出 24 位的部分被忽略。
    public init(hex: UInt32) {
        self.red = UInt8((hex >> 16) & 0xFF)
        self.green = UInt8((hex >> 8) & 0xFF)
        self.blue = UInt8(hex & 0xFF)
    }

    /// 形如 `#1F1F1F` 的大写十六进制表示。
    public var hexString: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }
}

/// 键盘外观参数（CoreKit 侧的最小主题模型，M0 仅收录配色与键形）。
/// 后续将按 Android 端 `KeyboardTheme` / `KeyboardPalette` 的字段继续扩充。
public struct KeyboardTheme: Equatable, Sendable {
    public var name: String
    /// 键盘底色 / 工具栏底色
    public var keyboardBackground: RGB
    /// 字母键键帽
    public var keyBackground: RGB
    /// 功能键键帽（123、符、回车等；参考皮肤中与字母键同色）
    public var functionKeyBackground: RGB
    /// 键面主文字
    public var keyText: RGB
    /// 角标等次级文字
    public var secondaryText: RGB
    /// 强调色（候选选中、高亮）
    public var accent: RGB
    /// 键帽圆角（pt）
    public var cornerRadius: Double

    public init(
        name: String,
        keyboardBackground: RGB,
        keyBackground: RGB,
        functionKeyBackground: RGB,
        keyText: RGB,
        secondaryText: RGB,
        accent: RGB,
        cornerRadius: Double
    ) {
        self.name = name
        self.keyboardBackground = keyboardBackground
        self.keyBackground = keyBackground
        self.functionKeyBackground = functionKeyBackground
        self.keyText = keyText
        self.secondaryText = secondaryText
        self.accent = accent
        self.cornerRadius = cornerRadius
    }

    /// 参考皮肤取样（讯飞深灰）：底/工具栏 `#1F1F1F`、键帽 `#474747`、主文字 `#FFFFFF`。
    public static let iflytekDark = KeyboardTheme(
        name: "讯飞深灰",
        keyboardBackground: RGB(hex: 0x1F1F1F),
        keyBackground: RGB(hex: 0x474747),
        functionKeyBackground: RGB(hex: 0x474747),
        keyText: RGB(hex: 0xFFFFFF),
        secondaryText: RGB(hex: 0xC2C2C2),
        accent: RGB(hex: 0xFFFFFF),
        cornerRadius: 4
    )
}
