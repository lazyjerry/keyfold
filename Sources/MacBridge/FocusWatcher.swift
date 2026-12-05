import ApplicationServices
import Foundation

/// 監看某個 App 內的焦點元素變化（`kAXFocusedUIElementChangedNotification`）。
///
/// 網頁自動把焦點移到別的欄位時沒有任何按鍵或滑鼠事件，緩衝區殘留的字會讓下一次命中
/// 多刪新欄位的字；收到通知就該清空緩衝區。需要輔助使用權限，沒有權限時 `watch` 回傳 false。
/// 通知在主執行緒的 run loop 上送達，本類別只能在主執行緒使用。
public final class FocusWatcher {
    /// 焦點元素改變時呼叫（主執行緒）。
    public var onFocusChanged: (() -> Void)?
    /// 目前監看中的 App；沒有監看時為 nil。
    public private(set) var watchedProcessID: pid_t?

    private var observer: AXObserver?
    private var appElement: AXUIElement?
    private let notification = kAXFocusedUIElementChangedNotification as CFString

    public init() {}

    deinit {
        stop()
    }

    /// 改為監看指定的 App；失敗時（沒有權限、App 不支援）回傳 false，且不留任何監看。
    @discardableResult
    public func watch(processID: pid_t) -> Bool {
        if watchedProcessID == processID { return true }
        stop()
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            Unmanaged<FocusWatcher>.fromOpaque(refcon).takeUnretainedValue().onFocusChanged?()
        }
        guard AXObserverCreate(processID, callback, &created) == .success, let created else { return false }
        let element = AXUIElementCreateApplication(processID)
        // 預設逾時 6 秒；App 沒回應時不能卡住主執行緒（Event Tap 回呼也在主執行緒）。
        AXUIElementSetMessagingTimeout(element, 0.2)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard AXObserverAddNotification(created, element, notification, refcon) == .success else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created
        appElement = element
        watchedProcessID = processID
        return true
    }

    public func stop() {
        if let observer, let appElement {
            AXObserverRemoveNotification(observer, appElement, notification)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        appElement = nil
        watchedProcessID = nil
    }
}
