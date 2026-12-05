import AppKit
import ExpanderCore
import MacBridge

let usage = localized("""
Usage: Keyfold [command] [--config path]

Commands:
  run          Run in the background with a menu bar icon (default)
  validate     Check the config file and list snippets and warnings
  check        Show permissions, Secure Input, and config file status
  init-config  Write the template if the config file does not exist
  help         Show this help

Default config location: ~/.config/keyfold/config.yaml
The interface follows the system language; to override: -AppleLanguages "(en)" or "(zh-Hant)"
""", """
用法：Keyfold [指令] [--config 路徑]

指令：
  run          常駐執行並顯示 Menu Bar 圖示（預設）
  validate     檢查設定檔，列出片段與警告
  check        顯示權限、安全輸入與設定檔狀態
  init-config  設定檔不存在時寫入範本
  help         顯示這份說明

設定檔預設位置：~/.config/keyfold/config.yaml
介面語言跟隨系統；指定語言：-AppleLanguages "(en)" 或 "(zh-Hant)"
""")

func fail(_ message: String) -> Never {
    log(message)
    exit(1)
}

var arguments = Array(CommandLine.arguments.dropFirst())
var configURL = ConfigStore.defaultURL
if let index = arguments.firstIndex(of: "--config") {
    guard index + 1 < arguments.count else { fail(localized("--config requires a path", "--config 後面要接路徑")) }
    configURL = URL(fileURLWithPath: (arguments[index + 1] as NSString).expandingTildeInPath)
    arguments.removeSubrange(index...(index + 1))
}
// 從 Finder 啟動 .app 時系統可能帶入 -psn 之類的參數，略過。
arguments.removeAll { $0.hasPrefix("-psn") }
// `-AppleLanguages "(en)"` 由 Foundation 處理（指定介面語言），這裡略過它與它的值。
if let index = arguments.firstIndex(of: "-AppleLanguages") {
    arguments.removeSubrange(index...min(index + 1, arguments.count - 1))
}
guard arguments.count <= 1 else { fail(localized("Too many arguments.\n\n\(usage)", "參數太多。\n\n\(usage)")) }
let store = ConfigStore(url: configURL)

switch arguments.first ?? "run" {
case "help", "-h", "--help":
    output(usage)

case "init-config":
    do {
        output(try store.createDefaultIfMissing() ? localized("Created \(store.displayPath)", "已建立 \(store.displayPath)") : localized("\(store.displayPath) already exists; left unchanged", "\(store.displayPath) 已存在，未變更"))
    } catch {
        fail("\(error)")
    }

case "validate":
    do {
        let config = try store.load()
        output(localized("Config file \(store.displayPath) is valid", "設定檔 \(store.displayPath) 正確"))
        output(localized("\(config.snippets.count) snippets, \(config.blacklist.count) blacklisted apps, \(config.overrides.count) app overrides", "片段 \(config.snippets.count) 則、黑名單 \(config.blacklist.count) 筆、App 覆寫 \(config.overrides.count) 筆"))
        for snippet in config.snippets {
            // 與實際展開相同：先代換變數再判斷注入方式（以現在時間代換）。
            let prepared = InjectionPlanner.prepare(
                snippet,
                defaultMode: config.settings.defaultMode,
                keysMaxLength: config.settings.keysMaxLength
            )
            output(localized("  \(snippet.trigger)  →  \(prepared.mode.rawValue), \(prepared.text.count) characters", "  \(snippet.trigger)  →  \(prepared.mode.rawValue)，\(prepared.text.count) 字"))
        }
        config.warnings.forEach { output(localized("Warning: \($0)", "警告：\($0)")) }
    } catch {
        fail("\(error)")
    }

case "check":
    func mark(_ ok: Bool) -> String { ok ? "✓" : "✗" }
    let accessibility = Permissions.accessibilityGranted(prompt: false)
    let inputMonitoring = Permissions.inputMonitoringGranted()
    output(localized("\(mark(accessibility)) Accessibility", "\(mark(accessibility)) 輔助使用（Accessibility）"))
    output(localized("\(mark(inputMonitoring)) Input Monitoring", "\(mark(inputMonitoring)) 輸入監控（Input Monitoring）"))
    output("\(mark(!SecureInput.isEnabled)) " + (SecureInput.isEnabled
        ? localized("Secure Input is on; the event tap is blocked by the system", "安全輸入（Secure Input）開啟中，Event Tap 會被系統遮蔽")
        : localized("Secure Input is off", "安全輸入（Secure Input）未開啟")))
    do {
        let config = try store.load()
        output(localized("✓ Config file \(store.displayPath): \(config.snippets.count) snippets", "✓ 設定檔 \(store.displayPath)：\(config.snippets.count) 則片段"))
    } catch {
        output(localized("✗ Config file: \(error)", "✗ 設定檔：\(error)"))
    }
    if !(accessibility && inputMonitoring) {
        output("\n" + ExpanderController.permissionGuide)
        exit(1)
    }

case "run":
    let instanceLock: InstanceLock?
    do {
        instanceLock = try InstanceLock.acquire(at: InstanceLock.defaultURL)
    } catch {
        fail("\(error)")
    }
    // 同時跑兩份會重複展開，也會互相搶剪貼簿。
    guard let instanceLock else { fail(localized("Keyfold is already running", "Keyfold 已經在執行")) }
    let app = NSApplication.shared
    // 不顯示 Dock 圖示；直接執行裸執行檔時也適用。
    app.setActivationPolicy(.accessory)
    let delegate = StatusItemController(controller: ExpanderController(store: store))
    app.delegate = delegate
    withExtendedLifetime(instanceLock) { app.run() }

default:
    fail(localized("Unknown command \"\(arguments[0])\".\n\n\(usage)", "不認得的指令「\(arguments[0])」。\n\n\(usage)"))
}
