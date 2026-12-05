import CoreGraphics
import ExpanderCore
import XCTest
@testable import MacBridge

final class EventClassifierTests: XCTestCase {
    private let keyL: CGKeyCode = 37
    private let keyLeftArrow: CGKeyCode = 123

    /// 假的鍵盤佈局：L 打出 l，Option+L 打出 @，方向鍵沒有字元。
    private func classify(_ type: CGEventType, _ flags: CGEventFlags = [], key: CGKeyCode = 37) -> InputEvent? {
        EventClassifier.classify(type: type, flags: flags, keyCode: key) { keyCode, flags in
            guard keyCode == 37 else { return nil }
            return flags.contains(.maskAlternate) ? "@" : "l"
        }
    }

    func testPlainKeyIsCharacter() {
        XCTAssertEqual(classify(.keyDown, key: keyL), .character("l"))
    }

    func testOptionCharacterIsKeptForLayoutsThatNeedIt() {
        XCTAssertEqual(classify(.keyDown, .maskAlternate, key: keyL), .character("@"))
    }

    func testCommandOrControlComboResets() {
        XCTAssertEqual(classify(.keyDown, .maskCommand, key: keyL), .reset)
        XCTAssertEqual(classify(.keyDown, .maskControl, key: keyL), .reset)
        XCTAssertEqual(classify(.keyDown, [.maskCommand, .maskAlternate], key: keyL), .reset)
    }

    func testBackspace() {
        XCTAssertEqual(classify(.keyDown, key: SyntheticEvents.backspaceKeyCode), .backspace)
    }

    func testOptionBackspaceDeletesAWordSoResets() {
        XCTAssertEqual(classify(.keyDown, .maskAlternate, key: SyntheticEvents.backspaceKeyCode), .reset)
    }

    func testKeyWithoutCharacterResets() {
        XCTAssertEqual(classify(.keyDown, key: keyLeftArrow), .reset)
        XCTAssertEqual(classify(.keyDown, .maskAlternate, key: keyLeftArrow), .reset)
    }

    func testPressingOptionAloneDoesNotReset() {
        XCTAssertNil(classify(.flagsChanged, .maskAlternate))
        XCTAssertNil(classify(.flagsChanged, .maskShift))
    }

    func testPressingCommandOrControlResets() {
        XCTAssertEqual(classify(.flagsChanged, .maskCommand), .reset)
        XCTAssertEqual(classify(.flagsChanged, .maskControl), .reset)
    }

    func testMouseClickResets() {
        XCTAssertEqual(classify(.leftMouseDown), .reset)
        XCTAssertEqual(classify(.rightMouseDown), .reset)
        XCTAssertEqual(classify(.otherMouseDown), .reset)
    }
}
