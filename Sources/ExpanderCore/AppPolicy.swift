import Foundation

/// 針對某個前景 App 實際套用的行為。
public struct AppPolicy: Equatable, Sendable {
    /// false 表示該 App 在黑名單內，不做任何展開。
    public let expansionEnabled: Bool
    public let mode: InjectionMode
    public let prePasteDelayMs: Int
    public let restoreDelayMs: Int

    public init(expansionEnabled: Bool, mode: InjectionMode, prePasteDelayMs: Int, restoreDelayMs: Int) {
        self.expansionEnabled = expansionEnabled
        self.mode = mode
        self.prePasteDelayMs = prePasteDelayMs
        self.restoreDelayMs = restoreDelayMs
    }
}

extension Config {
    /// 依前景 App 的 Bundle ID 算出要套用的行為；取不到 Bundle ID（nil）時用全域預設。
    public func policy(forBundleID bundleID: String?) -> AppPolicy {
        let id = bundleID?.lowercased()
        let matches: (String) -> Bool = { pattern in
            guard let id else { return false }
            let pattern = pattern.lowercased()
            if pattern.hasSuffix("*") { return id.hasPrefix(pattern.dropLast()) }
            return id == pattern
        }
        let override = overrides.first { matches($0.bundleID) }
        return AppPolicy(
            expansionEnabled: !blacklist.contains(where: matches),
            mode: override?.mode ?? settings.defaultMode,
            prePasteDelayMs: override?.prePasteDelayMs ?? settings.prePasteDelayMs,
            restoreDelayMs: override?.restoreDelayMs ?? settings.restoreDelayMs
        )
    }
}

public enum InjectionPlanner {
    /// 決定實際的注入方式。keys 模式只在內容是單行、可列印的純 ASCII 且夠短時才採用；
    /// 其餘（中文、Emoji、多行、過長）一律改走 clipboard，繞過輸入法組字層。
    public static func mode(for text: String, requested: InjectionMode, keysMaxLength: Int) -> InjectionMode {
        guard requested == .keys else { return .clipboard }
        let printableASCII = text.unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) }
        return printableASCII && text.unicodeScalars.count <= keysMaxLength ? .keys : .clipboard
    }

    /// 代換變數後再決定注入方式：`{{date:EEEE}}` 原文是 ASCII，代換後可能是中文。
    /// - Parameter defaultMode: 片段沒指定 `mode` 時採用的方式（App 覆寫或全域預設）。
    public static func prepare(
        _ snippet: Snippet,
        defaultMode: InjectionMode,
        keysMaxLength: Int,
        now: Date = Date(),
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> PreparedInjection {
        let text = VariableRenderer.render(snippet.replace, now: now, timeZone: timeZone, locale: locale)
        let mode = mode(for: text, requested: snippet.mode ?? defaultMode, keysMaxLength: keysMaxLength)
        return PreparedInjection(text: text, mode: mode)
    }
}

/// 實際要注入的文字與方式。
public struct PreparedInjection: Equatable, Sendable {
    public let text: String
    public let mode: InjectionMode

    public init(text: String, mode: InjectionMode) {
        self.text = text
        self.mode = mode
    }
}
