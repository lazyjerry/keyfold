import AppKit

/// 重新啟動本程式。macOS 不會把新授予的權限套用到已在執行的程式，要重新啟動才會生效。
public enum Relauncher {
    /// 只有以 .app 執行時才能自動重新啟動；直接執行執行檔時由使用者自己重開。
    public static var canRelaunch: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    /// 先啟動一個等待中的 shell，等本程式結束（單一實例鎖釋放）後用 `open` 開啟同一個 .app，再結束本程式。
    /// 路徑與 PID 以參數傳入，不拼進指令字串。
    /// - Returns: false 表示無法自動重新啟動（不是 .app，或等待程序起不來），本程式不會結束。
    @discardableResult
    public static func relaunch() -> Bool {
        guard canRelaunch else { return false }
        let waiter = Process()
        waiter.executableURL = URL(fileURLWithPath: "/bin/sh")
        waiter.arguments = [
            "-c", #"while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open "$2""#,
            "keyfold-relaunch", String(getpid()), Bundle.main.bundleURL.path,
        ]
        do {
            try waiter.run()
        } catch {
            return false
        }
        NSApp.terminate(nil)
        return true
    }
}
