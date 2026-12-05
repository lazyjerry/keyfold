import XCTest
@testable import ExpanderCore

/// 暫時切換介面語言，結束後還原。
func withLanguage<T>(_ language: Language, _ body: () throws -> T) rethrows -> T {
    let saved = Language.current
    Language.current = language
    defer { Language.current = saved }
    return try body()
}

final class LocalizationTests: XCTestCase {
    func testChineseVariantsUseTraditionalChinese() {
        XCTAssertEqual(Language.resolve(["zh-Hant-TW"]), .traditionalChinese)
        XCTAssertEqual(Language.resolve(["zh-Hant-HK"]), .traditionalChinese)
        XCTAssertEqual(Language.resolve(["zh-Hans-CN"]), .traditionalChinese)
    }

    func testEnglishAndUnsupportedLanguagesUseEnglish() {
        XCTAssertEqual(Language.resolve(["en-US"]), .english)
        XCTAssertEqual(Language.resolve(["fr-FR"]), .english)
        XCTAssertEqual(Language.resolve([]), .english)
    }

    func testFirstSupportedPreferenceWins() {
        XCTAssertEqual(Language.resolve(["ja-JP", "zh-Hant-TW", "en-US"]), .traditionalChinese)
        XCTAssertEqual(Language.resolve(["ja-JP", "en-US", "zh-Hant-TW"]), .english)
    }

    func testConfigErrorsFollowLanguage() {
        let yaml = "settings:\n  enabled: maybe\n"
        func message() -> String {
            do { _ = try Config.parse(yaml: yaml); return "" } catch { return "\(error)" }
        }
        XCTAssertEqual(withLanguage(.english, message), "settings.enabled must be true or false")
        XCTAssertEqual(withLanguage(.traditionalChinese, message), "settings.enabled 必須是 true 或 false")
    }

    func testYAMLErrorsFollowLanguage() {
        let error = YAMLError(line: 3, message: "x")
        XCTAssertEqual(withLanguage(.english) { error.description }, "Line 3: x")
        XCTAssertEqual(withLanguage(.traditionalChinese) { error.description }, "第 3 行：x")
    }

    func testShadowWarningFollowsLanguage() throws {
        let yaml = "snippets:\n  - trigger: \";mail\"\n    replace: a\n  - trigger: \";m\"\n    replace: b\n"
        let warning = try withLanguage(.english) { try Config.parse(yaml: yaml).warnings.first }
        XCTAssertEqual(warning, "Trigger \";mail\" is always pre-empted by \";m\" and will never match")
    }

    func testDefaultConfigInBothLanguagesHasTheSameContent() throws {
        let english = try Config.parse(yaml: DefaultConfig.yaml(for: .english))
        let chinese = try Config.parse(yaml: DefaultConfig.yaml(for: .traditionalChinese))
        XCTAssertEqual(english, chinese)
        XCTAssertEqual(english.warnings, [])
        XCTAssertTrue(DefaultConfig.yaml(for: .english).contains("# Default injection method"))
        XCTAssertTrue(DefaultConfig.yaml(for: .traditionalChinese).contains("# 預設注入方式"))
    }
}
