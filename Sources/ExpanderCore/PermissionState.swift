/// 兩項 TCC 權限的狀態。
public struct PermissionState: Equatable, Sendable {
    /// 輔助使用：送出回刪與貼上。
    public let accessibility: Bool
    /// 輸入監控：偵測觸發詞。
    public let inputMonitoring: Bool

    public init(accessibility: Bool, inputMonitoring: Bool) {
        self.accessibility = accessibility
        self.inputMonitoring = inputMonitoring
    }

    public var allGranted: Bool { accessibility && inputMonitoring }

    /// macOS 不會把新授予的權限套用到已在執行的程式（合成按鍵會被默默丟掉），
    /// 任一項由「沒有」變成「有」就要重新啟動才生效。
    public func needsRestart(since previous: PermissionState) -> Bool {
        (accessibility && !previous.accessibility) || (inputMonitoring && !previous.inputMonitoring)
    }
}
