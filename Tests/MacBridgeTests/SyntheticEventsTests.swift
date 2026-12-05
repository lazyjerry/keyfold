import CoreGraphics
import XCTest
@testable import MacBridge

/// 本程式合成的事件靠 `kCGEventSourceUserData` 的標記辨識；標記若是公開原始碼裡的固定值，
/// 其他程式就能偽造它，讓本程式忽略真正的按鍵、緩衝區與實際輸入失去同步。
final class SyntheticEventsTests: XCTestCase {
    private func event(tag: Int64) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
        event.setIntegerValueField(.eventSourceUserData, value: tag)
        return event
    }

    func testEventWithThisRunsTagIsSynthetic() throws {
        XCTAssertTrue(SyntheticEvents.isSynthetic(try event(tag: SyntheticEvents.magicTag)))
    }

    func testPublishedFixedTagsAreNotTrusted() throws {
        // 舊版寫死在原始碼裡的值（ASCII "MTXE"、"KYFD"）
        XCTAssertFalse(SyntheticEvents.isSynthetic(try event(tag: 0x4D54_5845)))
        XCTAssertFalse(SyntheticEvents.isSynthetic(try event(tag: 0x4B59_4644)))
    }

    func testUntaggedEventIsNotSynthetic() throws {
        XCTAssertFalse(SyntheticEvents.isSynthetic(try event(tag: 0)))
    }
}
