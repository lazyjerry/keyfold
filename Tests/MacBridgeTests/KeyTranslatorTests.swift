import XCTest
@testable import MacBridge

/// 用 macOS 內建的鍵盤佈局驗證，不依賴目前選用的輸入來源。
final class KeyTranslatorTests: XCTestCase {
    private func translator(_ layoutID: String) throws -> KeyTranslator {
        try XCTUnwrap(KeyTranslator(layoutID: layoutID), "系統找不到佈局 \(layoutID)")
    }

    func testPasteKeyOnQWERTYIsV() throws {
        XCTAssertEqual(try translator("com.apple.keylayout.US").pasteKeyCode, 9)
    }

    func testPasteKeyOnDvorakFollowsTheLayout() throws {
        // Dvorak 的 V 在 QWERTY「.」的位置
        XCTAssertEqual(try translator("com.apple.keylayout.Dvorak").pasteKeyCode, 47)
    }

    func testPasteKeyOnDvorakQWERTYCommandUsesTheCommandLayout() throws {
        // 按住 Cmd 時切回 QWERTY，Cmd+V 要送 QWERTY 的 V
        XCTAssertEqual(try translator("com.apple.keylayout.DVORAK-QWERTYCMD").pasteKeyCode, 9)
    }

    func testOptionProducesLayoutCharacters() throws {
        // 德文佈局的 @ 是 Option+L（keycode 37）
        XCTAssertEqual(try translator("com.apple.keylayout.German").character(forKeyCode: 37, flags: .maskAlternate), "@")
    }
}
