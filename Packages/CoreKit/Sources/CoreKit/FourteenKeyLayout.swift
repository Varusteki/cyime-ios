import Foundation

/// 一个可合并的双字母键（如 `qw`）或单字母键（如 `l`）。
public struct MergedKey: Equatable, Hashable, Sendable {
    /// 键 id：合并键为两个小写字母拼接（`"qw"`），单字母键为一个字母（`"l"`）。
    public let id: String

    public init(id: String) {
        self.id = id
    }

    /// 键所代表的字母，按顺序拆分。
    public var letters: [Character] { Array(id) }

    /// 合并键内第 `index` 个字母（0 起）；越界返回 nil。
    public func letter(at index: Int) -> Character? {
        let chars = Array(id)
        guard chars.indices.contains(index) else { return nil }
        return chars[index]
    }
}

/// 一行按键。
public struct KeyRow: Equatable, Sendable {
    public let keys: [MergedKey]

    public init(keys: [MergedKey]) {
        self.keys = keys
    }
}

/// CyIME 中文 14 键布局（规则移植自 Android 仓 `FourteenKeySymbols.kt` / `CustomKeyboardLayouts.kt`）。
///
/// 字母排布：
/// ```
/// [qw] [er] [ty] [ui] [op]
/// [as] [df] [gh] [jk] [l]
/// [zx] [cv] [bn] [m]
/// ```
/// 键宽权重按字母数占格（双字母键 2 份、单字母键 1 份）；底栏功能键与分词键由输入层另行定义，
/// 不属于本结构。
public struct FourteenKeyLayout: Equatable, Sendable {
    public let rows: [KeyRow]

    public init(rows: [KeyRow]) {
        self.rows = rows
    }

    /// 内置 14 键字母排列。
    public static let builtin = FourteenKeyLayout(rows: [
        KeyRow(keys: ["qw", "er", "ty", "ui", "op"].map(MergedKey.init(id:))),
        KeyRow(keys: ["as", "df", "gh", "jk", "l"].map(MergedKey.init(id:))),
        KeyRow(keys: ["zx", "cv", "bn", "m"].map(MergedKey.init(id:))),
    ])

    /// 全部 14 个字母键，按行展开顺序。
    public var allKeys: [MergedKey] { rows.flatMap(\.keys) }

    /// 全部 26 个字母，按键盘顺序（不是字母表顺序）。
    public var allLetters: [Character] { allKeys.flatMap(\.letters) }

    /// 某个字母所在的键；非 a-z 返回 nil。
    public func key(containing letter: Character) -> MergedKey? {
        let lowered = Character(letter.lowercased())
        return allKeys.first { $0.id.contains(lowered) }
    }

    /// 按键的横向宽度权重：一个字母占 1 份。
    public func widthWeight(of key: MergedKey) -> Double {
        Double(max(key.id.count, 1))
    }

    /// 三行键数：应为 `[5, 5, 4]`。
    public var rowKeyCounts: [Int] { rows.map(\.keys.count) }

    // MARK: - 14 键默认角标（上/下滑）

    /// 默认上方角标：第一排 1–5，第二排 6–0，第三排 `、：！？`。
    /// 与 Android 端 `FourteenKeySymbols.up` 一致。
    public static let defaultUpSymbols: [String: String] = [
        "qw": "1", "er": "2", "ty": "3", "ui": "4", "op": "5",
        "as": "6", "df": "7", "gh": "8", "jk": "9", "l": "0",
        "zx": "、", "cv": "：", "bn": "！", "m": "？",
    ]

    /// 默认下方角标：与 Android 端 `FourteenKeySymbols.down` 一致。
    public static let defaultDownSymbols: [String: String] = [
        "qw": "+", "er": "@", "ty": "#", "ui": "/", "op": "%",
        "as": "-", "df": "_", "gh": "*", "jk": "（", "l": "）",
        "zx": "……", "cv": "～", "bn": "《", "m": "》",
    ]
}
