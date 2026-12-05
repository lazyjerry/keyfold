import ApplicationServices
import Carbon.HIToolbox
import ExpanderCore

/// 用輔助使用 API 查目前的鍵盤焦點。沒有輔助使用權限時 App 與欄位都查不到，只剩 Secure Input。
public enum FocusProbe {
    private static let systemWide: AXUIElement = {
        let element = AXUIElementCreateSystemWide()
        // 預設逾時是 6 秒；前景 App 沒回應時，注入不能跟著卡住。
        AXUIElementSetMessagingTimeout(element, 0.2)
        return element
    }()

    public static func snapshot() -> FocusSnapshot {
        var pid: pid_t = 0
        let processID = element(systemWide, kAXFocusedApplicationAttribute)
            .flatMap { AXUIElementGetPid($0, &pid) == .success ? pid : nil }
        let focused = element(systemWide, kAXFocusedUIElementAttribute)
        let subrole = focused.flatMap { attribute($0, kAXSubroleAttribute) as? String }
        return FocusSnapshot(
            processID: processID,
            secureInput: IsSecureEventInputEnabled(),
            secureTextFieldFocused: subrole == kAXSecureTextFieldSubrole,
            focusedRole: focused.flatMap { attribute($0, kAXRoleAttribute) as? String }
        )
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
