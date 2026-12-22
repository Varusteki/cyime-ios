import XCTest
@testable import CoreKit

final class FourteenKeyLayoutTests: XCTestCase {
    func testRowStructureMatchesFourteenKeyLayout() {
        let layout = FourteenKeyLayout.builtin
        XCTAssertEqual(layout.rowKeyCounts, [5, 5, 4])
        XCTAssertEqual(layout.allKeys.count, 14)
        XCTAssertEqual(
            layout.rows.map { $0.keys.map(\.id) },
            [
                ["qw", "er", "ty", "ui", "op"],
                ["as", "df", "gh", "jk", "l"],
                ["zx", "cv", "bn", "m"],
            ]
        )
    }

    func testAllTwentySixLettersAppearExactlyOnce() {
        let letters = FourteenKeyLayout.builtin.allLetters
        XCTAssertEqual(letters.count, 26)
        XCTAssertEqual(Set(letters), Set("abcdefghijklmnopqrstuvwxyz".map { $0 }))
    }

    func testLetterLookupAndWidthWeights() {
        let layout = FourteenKeyLayout.builtin
        XCTAssertEqual(layout.key(containing: "q")?.id, "qw")
        XCTAssertEqual(layout.key(containing: "w")?.id, "qw")
        XCTAssertEqual(layout.key(containing: "l")?.id, "l")
        XCTAssertEqual(layout.key(containing: "M")?.id, "m")
        XCTAssertNil(layout.key(containing: "1"))

        let qw = MergedKey(id: "qw")
        let m = MergedKey(id: "m")
        XCTAssertEqual(layout.widthWeight(of: qw), 2)
        XCTAssertEqual(layout.widthWeight(of: m), 1)
        XCTAssertEqual(qw.letter(at: 0), "q")
        XCTAssertEqual(qw.letter(at: 1), "w")
        XCTAssertNil(qw.letter(at: 2))
    }

    func testDefaultSymbolsCoverAllKeysAndMatchAndroidPreset() {
        let layout = FourteenKeyLayout.builtin
        let keyIDs = Set(layout.allKeys.map(\.id))
        XCTAssertEqual(Set(FourteenKeyLayout.defaultUpSymbols.keys), keyIDs)
        XCTAssertEqual(Set(FourteenKeyLayout.defaultDownSymbols.keys), keyIDs)

        XCTAssertEqual(FourteenKeyLayout.defaultUpSymbols["qw"], "1")
        XCTAssertEqual(FourteenKeyLayout.defaultUpSymbols["op"], "5")
        XCTAssertEqual(FourteenKeyLayout.defaultUpSymbols["as"], "6")
        XCTAssertEqual(FourteenKeyLayout.defaultUpSymbols["l"], "0")
        XCTAssertEqual(FourteenKeyLayout.defaultUpSymbols["zx"], "、")
        XCTAssertEqual(FourteenKeyLayout.defaultUpSymbols["m"], "？")

        XCTAssertEqual(FourteenKeyLayout.defaultDownSymbols["qw"], "+")
        XCTAssertEqual(FourteenKeyLayout.defaultDownSymbols["zx"], "……")
        XCTAssertEqual(FourteenKeyLayout.defaultDownSymbols["m"], "》")
    }
}
