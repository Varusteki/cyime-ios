import XCTest
@testable import CoreKit

final class KeyboardThemeTests: XCTestCase {
    func testHexParsingAndFormatting() {
        let color = RGB(hex: 0x1F2A3B)
        XCTAssertEqual(color.red, 0x1F)
        XCTAssertEqual(color.green, 0x2A)
        XCTAssertEqual(color.blue, 0x3B)
        XCTAssertEqual(color.hexString, "#1F2A3B")
        XCTAssertEqual(RGB(hex: 0x000000).hexString, "#000000")
        XCTAssertEqual(RGB(hex: 0xFFFFFF).hexString, "#FFFFFF")
    }

    func testIflytekDarkReferenceValues() {
        let theme = KeyboardTheme.iflytekDark
        XCTAssertEqual(theme.keyboardBackground.hexString, "#1F1F1F")
        XCTAssertEqual(theme.keyBackground.hexString, "#474747")
        XCTAssertEqual(theme.functionKeyBackground.hexString, "#474747")
        XCTAssertEqual(theme.keyText.hexString, "#FFFFFF")
        XCTAssertEqual(theme.secondaryText.hexString, "#C2C2C2")
        XCTAssertEqual(theme.cornerRadius, 4)
    }
}
