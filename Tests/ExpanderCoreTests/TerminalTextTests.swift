import XCTest
@testable import ExpanderCore

/// 寫到終端機的文字（log、validate、check）可能含設定檔裡的內容；控制字元要跳脫，避免被當成終端機指令。
final class TerminalTextTests: XCTestCase {
    func testPlainTextIsUnchanged() {
        XCTAssertEqual(TerminalText.escape("觸發詞 ;mail → keys"), "觸發詞 ;mail → keys")
    }

    func testLineBreaksAndTabsAreKept() {
        XCTAssertEqual(TerminalText.escape("a\nb\tc"), "a\nb\tc")
    }

    func testControlCharactersAreEscaped() {
        XCTAssertEqual(TerminalText.escape("a\u{1B}[2Jb"), "a\\u{1B}[2Jb")
        XCTAssertEqual(TerminalText.escape("bell\u{07}"), "bell\\u{7}")
        XCTAssertEqual(TerminalText.escape("del\u{7F}"), "del\\u{7F}")
        XCTAssertEqual(TerminalText.escape("csi\u{9B}31m"), "csi\\u{9B}31m")
        XCTAssertEqual(TerminalText.escape("cr\r"), "cr\\u{D}")
    }
}
