import Darwin
import ExpanderCore
import Foundation

/// 同一使用者只允許一個常駐實例：同時跑兩份會重複展開，也會互相搶剪貼簿。
///
/// 用 `flock`：.app 與直接執行執行檔都適用；程式結束（含當掉）時系統自動釋放，不會留下過期的鎖。
public final class InstanceLock {
    /// 放在每個使用者各自的暫存資料夾（`$TMPDIR`），不同使用者互不影響。
    public static var defaultURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("keyfold.lock")
    }

    private let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    deinit {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }

    /// 取得鎖；已有其他實例持有時回傳 nil。鎖檔開不起來時丟出錯誤，不誤報成「已在執行」。
    public static func acquire(at url: URL) throws -> InstanceLock? {
        let descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else {
            let reason = String(cString: strerror(errno))
            throw InstanceLockError(message: localized(
                "Cannot open lock file \(url.path): \(reason)",
                "無法開啟鎖定檔 \(url.path)：\(reason)"
            ))
        }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        return InstanceLock(descriptor: descriptor)
    }
}

public struct InstanceLockError: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}
