import CoreGraphics
import ExpanderCore
import Foundation

/// 全域鍵盤與滑鼠監聽。把系統事件轉成引擎看得懂的 `InputEvent`。
///
/// 回呼在主執行緒的 run loop 上同步執行，裡面只做按鍵轉換並呼叫 `onEvent`；
/// `onEvent` 的實作必須立刻返回（把事件丟到背景佇列），不可 sleep、不可做 I/O，
/// 否則系統會以 `tapDisabledByTimeout` 停用監聽。
public final class EventTap {
    /// 每個輸入事件呼叫一次（主執行緒）。
    public var onEvent: ((InputEvent) -> Void)?

    private let translator: KeyTranslator
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    public init(translator: KeyTranslator) {
        self.translator = translator
    }

    public var isRunning: Bool { tap != nil }

    /// 建立並啟用 Event Tap。缺少「輸入監控」權限時建立失敗，回傳 false。
    @discardableResult
    public func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        // 只監聽、不改寫事件：即使回呼變慢也不會卡住使用者的輸入。
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                if let userInfo {
                    Unmanaged<EventTap>.fromOpaque(userInfo).takeUnretainedValue().handle(type: type, event: event)
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = source
        return true
    }

    public func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        self.runLoopSource = nil
    }

    private func handle(type: CGEventType, event: CGEvent) {
        // 被系統停用（回呼逾時或使用者輸入觸發）：重新啟用，並清空緩衝區，因為中間漏了事件。
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            onEvent?(.reset)
            return
        }
        // 自己合成的 Backspace、Cmd+V、模擬字元：直接放行。
        if SyntheticEvents.isSynthetic(event) { return }

        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let input = EventClassifier.classify(type: type, flags: event.flags, keyCode: keyCode) { [translator] in
            translator.character(forKeyCode: $0, flags: $1)
        }
        if let input { onEvent?(input) }
    }
}
