import XCTest
@testable import ExpanderCore

/// macOS 不會把新授予的權限套用到已在執行的程式；偵測到「執行中才拿到權限」就要重新啟動。
final class PermissionStateTests: XCTestCase {
    private func state(_ accessibility: Bool, _ inputMonitoring: Bool) -> PermissionState {
        PermissionState(accessibility: accessibility, inputMonitoring: inputMonitoring)
    }

    func testGrantingAMissingPermissionNeedsRestart() {
        XCTAssertTrue(state(true, false).needsRestart(since: state(false, false)))
        XCTAssertTrue(state(false, true).needsRestart(since: state(false, false)))
        XCTAssertTrue(state(true, true).needsRestart(since: state(true, false)))
    }

    func testUnchangedPermissionsDoNotRestart() {
        XCTAssertFalse(state(true, true).needsRestart(since: state(true, true)))
        XCTAssertFalse(state(false, false).needsRestart(since: state(false, false)))
    }

    func testRevokingDoesNotRestart() {
        XCTAssertFalse(state(false, true).needsRestart(since: state(true, true)))
    }

    func testAllGranted() {
        XCTAssertTrue(state(true, true).allGranted)
        XCTAssertFalse(state(true, false).allGranted)
    }
}
