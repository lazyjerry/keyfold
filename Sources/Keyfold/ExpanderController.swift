import CoreGraphics
import ExpanderCore
import Foundation
import MacBridge

/// 給 Menu Bar 顯示的狀態快照。
struct ExpanderStatus: Equatable {
    var missingPermissions: [String] = []
    var listening = false
    var paused = false
    var secureInput = false
    var enabledInConfig = true
    var snippetCount = 0
    var configProblem: String?
    /// 執行中才取得權限、又無法自動重新啟動（直接執行執行檔時）。
    var restartRequired = false

    var summary: String {
        if restartRequired {
            return localized("Permissions granted; quit and reopen Keyfold to apply them", "已取得權限，請結束並重新開啟 Keyfold 才會生效")
        }
        if !missingPermissions.isEmpty {
            return localized("Missing permissions: ", "缺少權限：") + missingPermissions.joined(separator: localized(", ", "、"))
        }
        if !listening { return localized("Not listening to the keyboard yet", "尚未開始監聽鍵盤") }
        if paused { return localized("Paused", "已暫停") }
        if !enabledInConfig { return localized("Disabled in config (settings.enabled: false)", "設定檔已停用（settings.enabled: false）") }
        if secureInput { return localized("Secure Input is on; expansion is unavailable for now", "安全輸入開啟中，暫時無法展開") }
        return localized("Running (\(snippetCount) snippets)", "執行中（\(snippetCount) 則片段）")
    }

    var isActive: Bool {
        !restartRequired && missingPermissions.isEmpty && listening && !paused && enabledInConfig && !secureInput
    }
}

/// 串接各模組：Event Tap → 引擎 → 注入器。
///
/// 執行緒分工：
/// - 主執行緒：Event Tap 回呼、系統通知、計時器、Menu Bar。回呼只把事件丟進 `work` 就返回。
/// - `work` 序列佇列：引擎比對與文字注入（注入會 sleep，所以不能在主執行緒做）。
/// 主執行緒永遠不對 `work` 做同步等待，注入器才能安全地切回主執行緒讀寫剪貼簿。
final class ExpanderController {
    /// 狀態改變時呼叫（主執行緒）。
    var onStatusChange: ((ExpanderStatus) -> Void)?
    private(set) var status = ExpanderStatus() {
        didSet { if status != oldValue { onStatusChange?(status) } }
    }

    let store: ConfigStore

    // 主執行緒
    private let translator = KeyTranslator()
    private lazy var tap = EventTap(translator: translator)
    private let frontmost = FrontmostApp()
    private let focusWatcher = FocusWatcher()
    private var lastPermissions: PermissionState?
    private var pollTimer: Timer?

    // 只在 work 佇列存取
    private let work = DispatchQueue(label: "keyfold.work", qos: .userInteractive)
    private var config = Config()
    private var engine = ExpansionEngine(snippets: [])
    private var policy = Config().policy(forBundleID: nil)
    private var paused = false
    private var secureInput = false
    private var imeActive = false
    private var pasteKeyCode: CGKeyCode = 9
    private let clipboard = ClipboardInjector()

    init(store: ConfigStore) {
        self.store = store
    }

    // MARK: 主執行緒

    func start() {
        reloadConfig()

        tap.onEvent = { [weak self] event in
            // Event Tap 回呼：不做任何阻塞操作，丟給背景佇列就返回。
            self?.work.async { self?.process(event) }
        }
        frontmost.onChange = { [weak self] bundleID in self?.frontmostChanged(bundleID) }
        translator.onInputSourceChanged = { [weak self] in self?.inputSourceChanged() }
        focusWatcher.onFocusChanged = { [weak self] in
            // 焦點元素換了（含網頁自動聚焦）：已輸入的字不在新欄位裡，清空緩衝區。
            guard let self else { return }
            self.work.async { _ = self.engine.handle(.reset) }
        }
        frontmostChanged(frontmost.bundleID)
        inputSourceChanged()

        // 未授權時跳出系統提示。
        _ = Permissions.accessibilityGranted(prompt: true)
        if !Permissions.inputMonitoringGranted() { Permissions.requestInputMonitoring() }

        poll()
        if !status.missingPermissions.isEmpty { log(Self.permissionGuide) }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
    }

    /// 重新讀取設定檔。失敗時保留原本的設定。
    func reloadConfig() {
        do {
            if try store.createDefaultIfMissing() { log(localized("Created default config file \(store.displayPath)", "已建立預設設定檔 \(store.displayPath)")) }
            let loaded = try store.load()
            loaded.warnings.forEach { log(localized("Config warning: \($0)", "設定警告：\($0)")) }
            status.configProblem = loaded.warnings.first
            status.enabledInConfig = loaded.settings.enabled
            status.snippetCount = loaded.snippets.count
            let bundleID = frontmost.bundleID
            work.async {
                self.config = loaded
                self.engine = ExpansionEngine(snippets: loaded.snippets)
                self.policy = loaded.policy(forBundleID: bundleID)
            }
            log(localized("Loaded config: \(loaded.snippets.count) snippets", "已載入設定：\(loaded.snippets.count) 則片段"))
        } catch {
            status.configProblem = localized("Config file has errors; keeping the previous one: \(error)", "設定檔有誤，沿用前一份：\(error)")
            log(localized("Config file has errors; keeping the previous one: \(error)", "設定檔有誤，沿用前一份：\(error)"))
        }
    }

    func setPaused(_ paused: Bool) {
        status.paused = paused
        work.async {
            self.paused = paused
            _ = self.engine.handle(.reset)
        }
    }

    private func frontmostChanged(_ bundleID: String?) {
        watchFocus()
        work.async {
            self.policy = self.config.policy(forBundleID: bundleID)
            _ = self.engine.handle(.reset)
        }
    }

    /// 改為監看前景 App 的焦點變化。沒有輔助使用權限時會失敗，取得權限時由 `poll` 再試一次。
    private func watchFocus() {
        guard let processID = frontmost.processID, processID != getpid() else {
            focusWatcher.stop()
            return
        }
        focusWatcher.watch(processID: processID)
    }

    private func inputSourceChanged() {
        let imeActive = translator.isIMEActive
        let pasteKeyCode = translator.pasteKeyCode
        work.async {
            self.imeActive = imeActive
            self.pasteKeyCode = pasteKeyCode
            _ = self.engine.handle(.reset)
        }
    }

    /// 每秒檢查：權限、Event Tap 是否已建立、安全輸入狀態。
    private func poll() {
        let permissions = PermissionState(
            accessibility: Permissions.accessibilityGranted(prompt: false),
            inputMonitoring: Permissions.inputMonitoringGranted()
        )
        let previous = lastPermissions
        lastPermissions = permissions
        if let previous, permissions.needsRestart(since: previous) {
            restartToApplyPermissions()
        }
        // 只在剛取得權限時補做一次；不支援 AX 通知的 App 會一直失敗，每秒重試會在主執行緒反覆等逾時。
        if permissions.accessibility, previous?.accessibility != true { watchFocus() }

        var missing: [String] = []
        if !permissions.accessibility { missing.append(localized("Accessibility", "輔助使用")) }
        if !permissions.inputMonitoring { missing.append(localized("Input Monitoring", "輸入監控")) }
        status.missingPermissions = missing

        if !tap.isRunning, permissions.inputMonitoring, tap.start() {
            log(localized("Started listening to the keyboard", "已開始監聽鍵盤"))
        }
        status.listening = tap.isRunning

        let secure = SecureInput.isEnabled
        if secure != status.secureInput {
            status.secureInput = secure
            log(secure ? localized("Secure Input turned on; pausing expansion", "偵測到安全輸入（Secure Input）開啟，暫停展開") : localized("Secure Input turned off; resuming expansion", "安全輸入已關閉，恢復展開"))
            work.async {
                self.secureInput = secure
                _ = self.engine.handle(.reset)
            }
        }
    }

    /// 執行中才取得權限：macOS 要重新啟動才會套用（合成按鍵會被默默丟掉）。
    /// 以 .app 執行時自動重新啟動；直接執行執行檔時在選單提示使用者自己重開。
    private func restartToApplyPermissions() {
        log(localized("Permissions granted; restarting to apply them", "已取得權限，重新啟動以套用"))
        if !Relauncher.relaunch() { status.restartRequired = true }
    }

    static var permissionGuide: String { localized("""
    Two permissions are required. Enable them in System Settings → Privacy & Security:
      1. Accessibility: to send the backspace and paste keystrokes
      2. Input Monitoring: to detect triggers
    If a permission still shows as missing after granting it, quit and reopen the app.
    If permissions stop working after a rebuild, sign with a fixed certificate (see README),
    or remove the app from the list and add it again.
    """, """
    需要兩項權限才能運作，請到「系統設定 → 隱私權與安全性」開啟：
      1. 輔助使用（Accessibility）：用來送出回刪與貼上按鍵
      2. 輸入監控（Input Monitoring）：用來偵測觸發詞
    授權後若仍顯示缺少權限，請結束並重新開啟本程式。
    重新編譯後權限失效時，用固定憑證簽章（見 README），或在清單中移除本程式後重新加入。
    """) }

    // MARK: work 佇列

    private func process(_ event: InputEvent) {
        let active = config.settings.enabled && !paused && !secureInput && policy.expansionEnabled
            && (config.settings.expandWhenIMEActive || !imeActive)
        guard active else {
            _ = engine.handle(.reset)
            return
        }
        guard let match = engine.handle(event) else { return }
        expand(match)
    }

    private func expand(_ match: Match) {
        let prepared = InjectionPlanner.prepare(
            match.snippet,
            defaultMode: policy.mode,
            keysMaxLength: config.settings.keysMaxLength
        )
        let text = prepared.text
        // 每秒輪詢之間可能剛好進了密碼欄；回刪與貼上之前都要確認焦點還在觸發時的 App、不是密碼欄。
        let triggeredIn = FocusProbe.snapshot().processID
        let stillFocused = { InjectionGuard.canInject(at: FocusProbe.snapshot(), triggeredIn: triggeredIn) }
        guard stillFocused() else { return }
        SyntheticEvents.postBackspaces(match.deleteCount)
        guard !text.isEmpty else { return }
        let injected: Bool
        switch prepared.mode {
        case .keys:
            injected = stillFocused()
            if injected { KeysInjector.inject(text) }
        case .clipboard:
            injected = clipboard.inject(
                text,
                pasteKeyCode: pasteKeyCode,
                prePasteDelayMs: policy.prePasteDelayMs,
                restoreDelayMs: policy.restoreDelayMs,
                canPaste: stillFocused
            )
        }
        if !injected {
            log(localized("Focus moved before pasting; expansion cancelled", "貼上前焦點已移動，取消展開"))
        }
    }
}
