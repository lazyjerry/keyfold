import Foundation

/// 讀取設定檔，並確認只有目前使用者改得到它。
///
/// 設定檔決定本程式要注入什麼文字；其他使用者若能改寫它，就能借本程式的輔助使用權限打字。
/// 檢查的是 symlink 指向的實際檔案與所在資料夾：擁有者須為目前使用者，群組與其他人不可寫入。
/// 同一個使用者帳號下的其他程式仍改得到，這是 macOS 檔案權限做不到的範圍。
public enum ConfigFile {
    /// 設定檔大小上限。一般設定只有幾 KB；過大的檔案會在主執行緒解析很久或耗盡記憶體。
    public static let maxBytes = 1_048_576

    public static func read(_ url: URL, userID: uid_t = getuid()) throws -> String {
        let file = url.resolvingSymlinksInPath()
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        let shown = (file.path as NSString).abbreviatingWithTildeInPath
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw ConfigError(message: localized("\(shown) is not a regular file", "\(shown) 不是一般檔案"))
        }
        guard ((attributes[.size] as? NSNumber)?.intValue ?? 0) <= maxBytes else {
            throw ConfigError(message: localized("\(shown) is larger than 1 MB", "\(shown) 超過 1 MB"))
        }
        try checkOwnership(of: file, attributes: attributes, userID: userID)
        let folder = file.deletingLastPathComponent()
        try checkOwnership(of: folder, attributes: FileManager.default.attributesOfItem(atPath: folder.path), userID: userID)
        return try String(contentsOf: file, encoding: .utf8)
    }

    private static func checkOwnership(of url: URL, attributes: [FileAttributeKey: Any], userID: uid_t) throws {
        let shown = (url.path as NSString).abbreviatingWithTildeInPath
        guard (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == userID else {
            throw ConfigError(message: localized("\(shown) is not owned by you", "\(shown) 的擁有者不是你"))
        }
        let mode = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
        guard mode & 0o022 == 0 else {
            throw ConfigError(message: localized(
                "\(shown) can be modified by other users; fix it with: chmod go-w \(shown)",
                "\(shown) 其他使用者也能修改；請執行：chmod go-w \(shown)"
            ))
        }
    }
}
