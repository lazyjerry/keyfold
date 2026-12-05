/// 某個時間點的鍵盤焦點狀態。
public struct FocusSnapshot: Equatable, Sendable {
    /// 擁有鍵盤焦點的 App 的 process ID；取不到時為 nil。
    public let processID: Int32?
    /// 系統的 Secure Input 是否開啟。
    public let secureInput: Bool
    /// 焦點是否在密碼欄（AX subrole 為 `AXSecureTextField`）。
    public let secureTextFieldFocused: Bool
    /// 焦點元素的 AX role（例如 `AXTextArea`、`AXTable`）；查不到時為 nil。
    public let focusedRole: String?

    public init(processID: Int32?, secureInput: Bool, secureTextFieldFocused: Bool, focusedRole: String? = nil) {
        self.processID = processID
        self.secureInput = secureInput
        self.secureTextFieldFocused = secureTextFieldFocused
        self.focusedRole = focusedRole
    }
}

/// 回刪、貼上前的最後確認：觸發後到注入之間（含剪貼簿等待）焦點可能已經換到別的 App 或密碼欄。
public enum InjectionGuard {
    /// 確定不是文字輸入的焦點。清單、表格上送 Backspace 會刪掉選取的項目（例如 Mail 的郵件、Finder 的檔案）。
    /// 只列確定的角色：網頁與 Electron 的輸入區常回報 `AXGroup`、`AXWebArea` 等，認不得的一律放行。
    static let nonTextRoles: Set<String> = [
        "AXList", "AXOutline", "AXTable", "AXBrowser", "AXRow", "AXCell", "AXGrid",
        "AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXMenuItem",
    ]

    /// - Parameter triggeredIn: 命中觸發詞當下擁有焦點的 App。
    public static func canInject(at current: FocusSnapshot, triggeredIn processID: Int32?) -> Bool {
        current.processID == processID && !current.secureInput && !current.secureTextFieldFocused
            && !nonTextRoles.contains(current.focusedRole ?? "")
    }
}
