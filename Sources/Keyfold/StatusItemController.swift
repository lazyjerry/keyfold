import AppKit
import ExpanderCore
import MacBridge

/// 極簡 Menu Bar：狀態、啟用開關、重新載入設定、開啟設定檔、結束。
final class StatusItemController: NSObject, NSApplicationDelegate {
    private let controller: ExpanderController
    private var statusItem: NSStatusItem?

    init(controller: ExpanderController) {
        self.controller = controller
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        controller.onStatusChange = { [weak self] status in self?.render(status) }
        controller.start()
        render(controller.status)
    }

    private func render(_ status: ExpanderStatus) {
        guard let statusItem else { return }

        let symbol: String
        if !status.missingPermissions.isEmpty || !status.listening {
            symbol = "exclamationmark.triangle"
        } else if status.secureInput {
            symbol = "lock.fill"
        } else {
            symbol = "keyboard"
        }
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Keyfold") {
            image.isTemplate = true
            statusItem.button?.image = image
            statusItem.button?.title = ""
        } else {
            statusItem.button?.title = "⌨"
        }
        statusItem.button?.appearsDisabled = !status.isActive
        statusItem.button?.toolTip = localized("Keyfold: \(status.summary)", "Keyfold：\(status.summary)")

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(disabledItem(status.summary))
        if let problem = status.configProblem {
            menu.addItem(disabledItem("⚠ " + problem))
        }
        menu.addItem(.separator())

        let toggle = item(localized("Enable Expansion", "啟用展開"), #selector(togglePaused))
        toggle.state = status.paused ? .off : .on
        menu.addItem(toggle)
        menu.addItem(item(localized("Reload Config", "重新載入設定"), #selector(reloadConfig)))
        menu.addItem(item(localized("Open Config File", "開啟設定檔"), #selector(openConfig)))
        if !status.missingPermissions.isEmpty {
            menu.addItem(item(localized("Open Privacy Settings…", "開啟隱私權設定…"), #selector(openPrivacySettings)))
        }
        menu.addItem(.separator())
        if Relauncher.canRelaunch {
            menu.addItem(item(localized("Restart Keyfold", "重新啟動 Keyfold"), #selector(restart)))
        }
        menu.addItem(item(localized("Quit", "結束"), #selector(quit)))
        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func togglePaused() {
        controller.setPaused(!controller.status.paused)
    }

    @objc private func reloadConfig() {
        controller.reloadConfig()
    }

    @objc private func openConfig() {
        NSWorkspace.shared.open(controller.store.url)
    }

    @objc private func openPrivacySettings() {
        // 開啟本機的「系統設定」面板，不是網路連線。
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func restart() {
        Relauncher.relaunch()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
