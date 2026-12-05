import Foundation
import XCTest
@testable import ExpanderCore

/// 設定檔決定要注入什麼文字；別人改得到它，就能借本程式的權限打字。
final class ConfigFileTests: XCTestCase {
    private var dir: URL!
    private let manager = FileManager.default

    override func setUpWithError() throws {
        dir = manager.temporaryDirectory.appendingPathComponent("keyfold-tests-\(UUID().uuidString)")
        try manager.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    override func tearDownWithError() throws {
        try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        try manager.removeItem(at: dir)
    }

    private func file(_ name: String, mode: Int, in folder: URL? = nil) throws -> URL {
        let url = (folder ?? dir).appendingPathComponent(name)
        try "snippets:\n".write(to: url, atomically: false, encoding: .utf8)
        try manager.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
        return url
    }

    private func assertRejected(_ url: URL, userID: uid_t = getuid(), contains fragment: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        let saved = Language.current
        Language.current = .english
        defer { Language.current = saved }
        XCTAssertThrowsError(try ConfigFile.read(url, userID: userID), file: file, line: line) { error in
            let message = (error as? ConfigError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(fragment), "實際訊息：\(message)", file: file, line: line)
        }
    }

    func testOwnerOnlyFileIsRead() throws {
        XCTAssertEqual(try ConfigFile.read(try file("config.yaml", mode: 0o600)), "snippets:\n")
    }

    func testFileReadableByOthersIsAccepted() throws {
        XCTAssertNoThrow(try ConfigFile.read(try file("config.yaml", mode: 0o644)))
    }

    func testFileWritableByOthersIsRejected() throws {
        assertRejected(try file("config.yaml", mode: 0o666), contains: "chmod go-w")
        assertRejected(try file("group.yaml", mode: 0o620), contains: "chmod go-w")
    }

    func testFolderWritableByOthersIsRejected() throws {
        let url = try file("config.yaml", mode: 0o600)
        try manager.setAttributes([.posixPermissions: 0o777], ofItemAtPath: dir.path)
        assertRejected(url, contains: "chmod go-w")
    }

    func testFileOwnedBySomeoneElseIsRejected() throws {
        assertRejected(try file("config.yaml", mode: 0o600), userID: getuid() + 1, contains: "not owned by you")
    }

    func testOversizedFileIsRejected() throws {
        let url = try file("config.yaml", mode: 0o600)
        try Data(count: ConfigFile.maxBytes + 1).write(to: url)
        assertRejected(url, contains: "larger than")
        try Data(count: ConfigFile.maxBytes).write(to: url)
        XCTAssertNoThrow(try ConfigFile.read(url))
    }

    func testDirectoryIsNotAConfigFile() throws {
        let folder = dir.appendingPathComponent("config.yaml")
        try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        assertRejected(folder, contains: "not a regular file")
    }

    func testSymlinkIsCheckedAtItsTarget() throws {
        // dotfiles 管理工具常把設定檔做成 symlink：允許，但檢查的是實際檔案
        let target = try file("real.yaml", mode: 0o600)
        let link = dir.appendingPathComponent("config.yaml")
        try manager.createSymbolicLink(at: link, withDestinationURL: target)
        XCTAssertEqual(try ConfigFile.read(link), "snippets:\n")

        try manager.setAttributes([.posixPermissions: 0o666], ofItemAtPath: target.path)
        assertRejected(link, contains: "real.yaml")
    }
}
