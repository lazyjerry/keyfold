/// 全域設定；預設值即設定檔省略時的行為。
public struct Settings: Equatable, Sendable {
    public var enabled: Bool
    public var defaultMode: InjectionMode
    /// keys 模式可接受的最長字元數，超過改走 clipboard。
    public var keysMaxLength: Int
    /// 寫入剪貼簿後，送出 Cmd+V 前的等待毫秒數。
    public var prePasteDelayMs: Int
    /// 送出 Cmd+V 後，還原剪貼簿前的等待毫秒數。
    public var restoreDelayMs: Int
    /// 輸入法（注音、倉頡、拼音等）啟用時是否仍要展開。
    public var expandWhenIMEActive: Bool

    public init(
        enabled: Bool = true,
        defaultMode: InjectionMode = .clipboard,
        keysMaxLength: Int = 32,
        prePasteDelayMs: Int = 30,
        restoreDelayMs: Int = 150,
        expandWhenIMEActive: Bool = false
    ) {
        self.enabled = enabled
        self.defaultMode = defaultMode
        self.keysMaxLength = keysMaxLength
        self.prePasteDelayMs = prePasteDelayMs
        self.restoreDelayMs = restoreDelayMs
        self.expandWhenIMEActive = expandWhenIMEActive
    }
}

/// 依 Bundle ID 覆寫注入模式與延遲；nil 的欄位沿用全域設定。
public struct AppOverride: Equatable, Sendable {
    public let bundleID: String
    public let mode: InjectionMode?
    public let prePasteDelayMs: Int?
    public let restoreDelayMs: Int?

    public init(bundleID: String, mode: InjectionMode? = nil, prePasteDelayMs: Int? = nil, restoreDelayMs: Int? = nil) {
        self.bundleID = bundleID
        self.mode = mode
        self.prePasteDelayMs = prePasteDelayMs
        self.restoreDelayMs = restoreDelayMs
    }
}

public struct ConfigError: Error, Equatable, CustomStringConvertible {
    public let message: String
    public var description: String { message }

    public init(message: String) {
        self.message = message
    }
}

public struct Config: Equatable, Sendable {
    public var settings = Settings()
    /// 停用展開的 Bundle ID；結尾可用 `*` 比對前綴。
    public var blacklist: [String] = []
    public var overrides: [AppOverride] = []
    public var snippets: [Snippet] = []
    /// 不致命但值得提醒的問題（例如被較短觸發詞遮蔽）。
    public var warnings: [String] = []

    public init() {}

    /// 觸發詞長度上限。引擎的緩衝區等於最長觸發詞，過長會保留更多近期輸入。
    public static let maxTriggerLength = 64

    public static func parse(yaml: String) throws -> Config {
        let root: YAMLValue
        do {
            root = try MiniYAML.parse(yaml)
        } catch let error as YAMLError {
            throw ConfigError(message: localized("Invalid YAML: \(error.description)", "YAML 語法錯誤，\(error.description)"))
        }
        var config = Config()
        guard let top = try Decoder.mapping(root, path: "", allowed: ["settings", "apps", "snippets"]) else {
            return config
        }

        if let node = top["settings"],
           let map = try Decoder.mapping(node, path: "settings", allowed: [
               "enabled", "default_mode", "keys_max_length",
               "pre_paste_delay_ms", "restore_delay_ms", "expand_when_ime_active",
           ]) {
            var s = Settings()
            s.enabled = try Decoder.bool(map["enabled"], path: "settings.enabled") ?? s.enabled
            s.defaultMode = try Decoder.mode(map["default_mode"], path: "settings.default_mode") ?? s.defaultMode
            s.keysMaxLength = try Decoder.int(map["keys_max_length"], path: "settings.keys_max_length") ?? s.keysMaxLength
            s.prePasteDelayMs = try Decoder.delay(map["pre_paste_delay_ms"], path: "settings.pre_paste_delay_ms") ?? s.prePasteDelayMs
            s.restoreDelayMs = try Decoder.delay(map["restore_delay_ms"], path: "settings.restore_delay_ms") ?? s.restoreDelayMs
            s.expandWhenIMEActive = try Decoder.bool(map["expand_when_ime_active"], path: "settings.expand_when_ime_active") ?? s.expandWhenIMEActive
            config.settings = s
        }

        if let node = top["apps"],
           let map = try Decoder.mapping(node, path: "apps", allowed: ["blacklist", "overrides"]) {
            for (i, item) in try Decoder.sequence(map["blacklist"], path: "apps.blacklist").enumerated() {
                config.blacklist.append(try Decoder.requiredString(item, path: "apps.blacklist[\(i)]"))
            }
            for (i, item) in try Decoder.sequence(map["overrides"], path: "apps.overrides").enumerated() {
                let path = "apps.overrides[\(i)]"
                let entry = try Decoder.mapping(item, path: path, allowed: [
                    "bundle_id", "mode", "pre_paste_delay_ms", "restore_delay_ms",
                ]) ?? [:]
                config.overrides.append(AppOverride(
                    bundleID: try Decoder.requiredString(entry["bundle_id"], path: "\(path).bundle_id"),
                    mode: try Decoder.mode(entry["mode"], path: "\(path).mode"),
                    prePasteDelayMs: try Decoder.delay(entry["pre_paste_delay_ms"], path: "\(path).pre_paste_delay_ms"),
                    restoreDelayMs: try Decoder.delay(entry["restore_delay_ms"], path: "\(path).restore_delay_ms")
                ))
            }
        }

        var seenTriggers = Set<String>()
        for (i, item) in try Decoder.sequence(top["snippets"], path: "snippets").enumerated() {
            let path = "snippets[\(i)]"
            let entry = try Decoder.mapping(item, path: path, allowed: ["trigger", "replace", "mode"]) ?? [:]
            let trigger = try Decoder.requiredString(entry["trigger"], path: "\(path).trigger")
            guard trigger.count <= maxTriggerLength else {
                throw ConfigError(message: localized(
                    "\(path).trigger must be at most \(maxTriggerLength) characters",
                    "\(path).trigger 不可超過 \(maxTriggerLength) 個字元"
                ))
            }
            // 換行與 Tab 會重置緩衝區；其他控制字元鍵盤打不出來。兩者都永遠不會命中。
            if trigger.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) {
                throw ConfigError(message: localized(
                    "\(path).trigger must not contain line breaks, tabs, or other control characters",
                    "\(path).trigger 不可包含換行、Tab 或其他控制字元"
                ))
            }
            guard seenTriggers.insert(trigger).inserted else {
                throw ConfigError(message: localized("\(path).trigger \"\(trigger)\" is a duplicate", "\(path).trigger「\(trigger)」重複"))
            }
            guard let replace = entry["replace"]?.string else {
                throw ConfigError(message: localized("\(path).replace is required and must be text", "\(path).replace 必填，且必須是文字"))
            }
            config.snippets.append(Snippet(
                trigger: trigger,
                replace: replace,
                mode: try Decoder.mode(entry["mode"], path: "\(path).mode")
            ))
        }

        config.warnings = shadowWarnings(config.snippets.map(\.trigger))
        return config
    }

    /// 打某個觸發詞的途中，若較短的觸發詞先命中，較長的那個永遠展開不了。
    /// 逐一檢查「還沒打完」時已輸入部分的每個結尾，用雜湊查找：O(片段數 × 觸發詞長度²)，
    /// 不隨片段數平方成長，大型設定檔也不會卡住主執行緒。
    private static func shadowWarnings(_ triggers: [String]) -> [String] {
        let known = Set(triggers)
        return triggers.compactMap { long in
            let chars = Array(long)
            // end 是已輸入的字元數，不含打完整個觸發詞的那一刻；start 由小到大，與引擎「最長優先」一致。
            for end in chars.indices.dropFirst() {
                for start in 0..<end where known.contains(String(chars[start..<end])) {
                    let other = String(chars[start..<end])
                    return localized("Trigger \"\(long)\" is always pre-empted by \"\(other)\" and will never match", "觸發詞「\(long)」會被「\(other)」搶先展開，永遠不會命中")
                }
            }
            return nil
        }
    }
}

/// YAML 節點 → 具型別的值；型別不符或有未知欄位時丟出帶路徑的錯誤。
private enum Decoder {
    static func mapping(_ value: YAMLValue, path: String, allowed: Set<String>) throws -> [String: YAMLValue]? {
        if value == .null { return nil }
        guard let entries = value.entries else {
            let name = path.isEmpty ? localized("The config file", "設定檔") : path
            throw ConfigError(message: localized("\(name) must be a key: value mapping", "\(name) 必須是 key: value 的結構"))
        }
        var result: [String: YAMLValue] = [:]
        for entry in entries {
            guard allowed.contains(entry.key) else {
                let prefix = path.isEmpty ? "" : "\(path)."
                throw ConfigError(message: localized(
                    "Unknown field \(prefix)\(entry.key) (allowed: \(allowed.sorted().joined(separator: ", ")))",
                    "不認得的欄位 \(prefix)\(entry.key)（可用：\(allowed.sorted().joined(separator: "、"))）"
                ))
            }
            result[entry.key] = entry.value
        }
        return result
    }

    static func sequence(_ value: YAMLValue?, path: String) throws -> [YAMLValue] {
        guard let value, value != .null else { return [] }
        guard let items = value.array else {
            throw ConfigError(message: localized("\(path) must be a list of \"- item\" entries", "\(path) 必須是「- 項目」的清單"))
        }
        return items
    }

    static func bool(_ value: YAMLValue?, path: String) throws -> Bool? {
        guard let value else { return nil }
        switch value {
        case .scalar("true", quoted: false): return true
        case .scalar("false", quoted: false): return false
        default: throw ConfigError(message: localized("\(path) must be true or false", "\(path) 必須是 true 或 false"))
        }
    }

    static func int(_ value: YAMLValue?, path: String) throws -> Int? {
        guard let value else { return nil }
        guard case .scalar(let text, quoted: false) = value, let number = Int(text), number >= 0 else {
            throw ConfigError(message: localized("\(path) must be a whole number of 0 or more", "\(path) 必須是 0 以上的整數"))
        }
        return number
    }

    /// 延遲毫秒數的上限；注入時會換算成 `useconds_t`（UInt32 微秒），過大會溢位。
    static let maxDelayMs = 10_000

    static func delay(_ value: YAMLValue?, path: String) throws -> Int? {
        guard let number = try int(value, path: path) else { return nil }
        guard number <= maxDelayMs else {
            throw ConfigError(message: localized("\(path) must not exceed \(maxDelayMs) ms", "\(path) 不可超過 \(maxDelayMs) 毫秒"))
        }
        return number
    }

    static func mode(_ value: YAMLValue?, path: String) throws -> InjectionMode? {
        guard let value else { return nil }
        guard let text = value.string, let mode = InjectionMode(rawValue: text) else {
            throw ConfigError(message: localized("\(path) must be clipboard or keys", "\(path) 必須是 clipboard 或 keys"))
        }
        return mode
    }

    static func requiredString(_ value: YAMLValue?, path: String) throws -> String {
        guard let text = value?.string, !text.isEmpty else {
            throw ConfigError(message: localized("\(path) is required and must be non-empty text", "\(path) 必填，且必須是非空文字"))
        }
        return text
    }
}
