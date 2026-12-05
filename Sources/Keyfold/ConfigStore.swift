import ExpanderCore
import Foundation

/// 設定檔的位置與讀寫。
struct ConfigStore {
    let url: URL

    static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/keyfold/config.yaml")
    }

    /// 顯示用路徑：家目錄縮寫成 `~`。
    var displayPath: String {
        (url.path as NSString).abbreviatingWithTildeInPath
    }

    func load() throws -> Config {
        let text: String
        do {
            text = try ConfigFile.read(url)
        } catch let error as ConfigError {
            throw error
        } catch {
            throw ConfigError(message: localized("Cannot read config file \(displayPath): \(error.localizedDescription)", "讀不到設定檔 \(displayPath)：\(error.localizedDescription)"))
        }
        return try Config.parse(yaml: text)
    }

    /// 設定檔不存在時寫入內建範本。回傳是否有新建。
    @discardableResult
    func createDefaultIfMissing() throws -> Bool {
        let manager = FileManager.default
        if manager.fileExists(atPath: url.path) { return false }
        // 資料夾只給擁有者：載入時會拒絕其他人可寫入的資料夾。
        try manager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        // 展開內容可能含個人資料，只給擁有者讀寫。
        let created = manager.createFile(
            atPath: url.path,
            contents: Data(DefaultConfig.yaml.utf8),
            attributes: [.posixPermissions: 0o600]
        )
        if !created { throw ConfigError(message: localized("Cannot create config file \(displayPath)", "無法建立設定檔 \(displayPath)")) }
        return true
    }
}

/// 輸出到 stderr。不記錄使用者打的字與展開內容；訊息可能含設定檔內容，控制字元一律跳脫。
func log(_ message: String) {
    FileHandle.standardError.write(Data("[keyfold] \(TerminalText.escape(message))\n".utf8))
}

/// 輸出到 stdout，控制字元一律跳脫（同 `log`）。
func output(_ message: String) {
    print(TerminalText.escape(message))
}
