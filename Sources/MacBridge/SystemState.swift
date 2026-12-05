import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// TCC 權限檢查。
public enum Permissions {
    /// 「輔助使用」：合成按鍵需要。`prompt` 為 true 時，未授權會跳出系統提示。
    public static func accessibilityGranted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    /// 「輸入監控」：Event Tap 監聽鍵盤需要。
    public static func inputMonitoringGranted() -> Bool {
        CGPreflightListenEventAccess()
    }

    /// 要求「輸入監控」權限；未授權時系統會跳出提示並把本程式加入清單。
    @discardableResult
    public static func requestInputMonitoring() -> Bool {
        CGRequestListenEventAccess()
    }
}

public enum SecureInput {
    /// 密碼框、sudo 提示等開啟安全輸入時，系統會遮蔽所有 Event Tap。
    public static var isEnabled: Bool { IsSecureEventInputEnabled() }
}

/// 追蹤前景 App 的 Bundle ID。
public final class FrontmostApp {
    /// 前景 App 切換時呼叫（主執行緒），參數為新的 Bundle ID。
    public var onChange: ((String?) -> Void)?

    private var observer: NSObjectProtocol?

    public init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.onChange?(app?.bundleIdentifier)
        }
    }

    deinit {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }

    public var bundleID: String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }

    public var processID: pid_t? {
        NSWorkspace.shared.frontmostApplication?.processIdentifier
    }
}
