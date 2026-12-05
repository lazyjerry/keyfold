import AppKit
import ApplicationServices
import XCTest
@testable import MacBridge

/// 網頁自動移動焦點時沒有任何按鍵或滑鼠事件；要靠 AX 的焦點變化通知清空緩衝區。
final class FocusWatcherTests: XCTestCase {
    func testWatchingAMissingProcessFailsWithoutKeepingState() {
        let watcher = FocusWatcher()
        XCTAssertFalse(watcher.watch(processID: 999_999))
        XCTAssertNil(watcher.watchedProcessID)
    }

    func testWatchesAndStopsARealApp() throws {
        // 需要輔助使用權限（測試程序繼承自啟動它的終端機）；沒有就略過
        try XCTSkipUnless(AXIsProcessTrusted(), "測試程序沒有輔助使用權限")
        let finder = try XCTUnwrap(
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        )
        let watcher = FocusWatcher()
        XCTAssertTrue(watcher.watch(processID: finder.processIdentifier))
        XCTAssertEqual(watcher.watchedProcessID, finder.processIdentifier)
        watcher.stop()
        XCTAssertNil(watcher.watchedProcessID)
    }
}
