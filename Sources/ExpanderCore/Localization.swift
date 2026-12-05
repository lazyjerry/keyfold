import Foundation

/// 介面語言。依系統（或 macOS「App 語言」設定）的偏好語言清單決定：
/// 中文一律用繁體中文，其餘用英文。
public enum Language: String, Equatable, Sendable {
    case english = "en"
    case traditionalChinese = "zh-Hant"

    /// 從偏好語言清單（例如 `Locale.preferredLanguages`）挑第一個支援的語言；都不支援時用英文。
    public static func resolve(_ preferred: [String]) -> Language {
        for identifier in preferred {
            let code = identifier.lowercased()
            if code.hasPrefix("zh") { return .traditionalChinese }
            if code.hasPrefix("en") { return .english }
        }
        return .english
    }

    /// 目前使用的語言。程式啟動時決定一次，之後只有測試會改。
    public static var current = resolve(Locale.preferredLanguages)
}

/// 依目前語言回傳英文或繁體中文字串。字串與呼叫處放在一起，零依賴、CLI 與 .app 共用。
public func localized(_ english: String, _ traditionalChinese: String) -> String {
    Language.current == .traditionalChinese ? traditionalChinese : english
}
