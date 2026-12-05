import XCTest
@testable import MacBridge

/// 同時跑兩份會重複展開，也會互相搶剪貼簿；同一使用者只允許一個常駐實例。
final class InstanceLockTests: XCTestCase {
    private var url: URL!

    override func setUp() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("keyfold-lock-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: url)
    }

    func testSecondInstanceIsRefusedWhileFirstHoldsTheLock() throws {
        let first = try InstanceLock.acquire(at: url)
        XCTAssertNotNil(first)
        XCTAssertNil(try InstanceLock.acquire(at: url))
        withExtendedLifetime(first) {}
    }

    func testLockIsReleasedWhenTheHolderGoesAway() throws {
        var first = try InstanceLock.acquire(at: url)
        XCTAssertNotNil(first)
        first = nil
        XCTAssertNotNil(try InstanceLock.acquire(at: url))
    }

    func testUnopenableLockPathThrowsInsteadOfClaimingAnotherInstance() {
        let missingFolder = url.appendingPathComponent("no-such-folder/keyfold.lock")
        XCTAssertThrowsError(try InstanceLock.acquire(at: missingFolder))
    }
}
