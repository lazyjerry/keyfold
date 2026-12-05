import CoreGraphics
import Foundation

/// 本程式自己合成的鍵盤事件。每個事件都寫入 `magicTag`，
/// Event Tap 收到帶這個標記的事件就直接放行，不納入緩衝區，避免自我觸發迴圈。
public enum SyntheticEvents {
    /// 寫入 `kCGEventSourceUserData` 的識別碼。每次啟動隨機產生：固定值寫在公開的原始碼裡，
    /// 其他程式就能偽造它，讓本程式忽略真正的按鍵。具「輸入監控」權限的程式仍看得到本次的值。
    public static let magicTag = Int64.random(in: 1...Int64.max)

    /// Backspace 的 virtual keycode。
    public static let backspaceKeyCode: CGKeyCode = 51

    /// 連續合成事件之間的間隔；太密集時部分 App 會掉事件。
    private static let keyGapMicroseconds: useconds_t = 2_000

    private static let source: CGEventSource? = {
        let source = CGEventSource(stateID: .hidSystemState)
        source?.userData = magicTag
        return source
    }()

    public static func isSynthetic(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == magicTag
    }

    /// 送出 `count` 次 Backspace。
    public static func postBackspaces(_ count: Int) {
        for _ in 0..<max(0, count) {
            postKey(backspaceKeyCode, flags: [])
        }
    }

    /// 送出 Cmd+V；`keyCode` 是目前鍵盤佈局上 V 的位置。
    public static func postPaste(keyCode: CGKeyCode) {
        postKey(keyCode, flags: .maskCommand)
    }

    /// 逐字以 Unicode 字串事件輸入，不經過鍵盤佈局轉換。只用於短的純 ASCII 內容。
    public static func typeText(_ text: String) {
        for character in text {
            let units = Array(String(character).utf16)
            for keyDown in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: keyDown) else { continue }
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                post(event, flags: [])
            }
            usleep(keyGapMicroseconds)
        }
    }

    private static func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: keyDown) else { continue }
            post(event, flags: flags)
        }
        usleep(keyGapMicroseconds)
    }

    private static func post(_ event: CGEvent, flags: CGEventFlags) {
        // 明確指定 flags：使用者可能還按著 Shift（例如剛打完「:」），不能讓它混進合成事件。
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: magicTag)
        event.post(tap: .cghidEventTap)
    }
}
