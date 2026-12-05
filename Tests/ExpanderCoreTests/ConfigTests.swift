import XCTest
@testable import ExpanderCore

final class ConfigTests: XCTestCase {
    private func assertConfigError(
        _ yaml: String, contains fragment: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertThrowsError(try Config.parse(yaml: yaml), file: file, line: line) { error in
            let message = (error as? ConfigError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(fragment), "實際訊息：\(message)", file: file, line: line)
        }
    }

    // MARK: 解析

    func testMinimalConfigUsesDefaults() throws {
        let config = try Config.parse(yaml: """
        snippets:
          - trigger: ";mail"
            replace: someone@example.com
        """)
        XCTAssertEqual(config.settings, Settings())
        XCTAssertEqual(config.settings.defaultMode, .clipboard)
        XCTAssertEqual(config.settings.prePasteDelayMs, 30)
        XCTAssertEqual(config.settings.restoreDelayMs, 150)
        XCTAssertEqual(config.snippets, [Snippet(trigger: ";mail", replace: "someone@example.com")])
        XCTAssertTrue(config.blacklist.isEmpty)
        XCTAssertTrue(config.overrides.isEmpty)
    }

    func testFullConfig() throws {
        let config = try Config.parse(yaml: """
        settings:
          enabled: false
          default_mode: keys
          keys_max_length: 10
          pre_paste_delay_ms: 40
          restore_delay_ms: 200
          expand_when_ime_active: true
        apps:
          blacklist:
            - com.example.remote
            - com.example.vm.*
          overrides:
            - bundle_id: com.example.editor
              mode: clipboard
              pre_paste_delay_ms: 60
              restore_delay_ms: 300
        snippets:
          - trigger: ":sig"
            replace: |-
              Best regards,
              Someone
            mode: clipboard
        """)
        XCTAssertEqual(config.settings, Settings(
            enabled: false, defaultMode: .keys, keysMaxLength: 10,
            prePasteDelayMs: 40, restoreDelayMs: 200, expandWhenIMEActive: true
        ))
        XCTAssertEqual(config.blacklist, ["com.example.remote", "com.example.vm.*"])
        XCTAssertEqual(config.overrides, [AppOverride(
            bundleID: "com.example.editor", mode: .clipboard, prePasteDelayMs: 60, restoreDelayMs: 300
        )])
        XCTAssertEqual(config.snippets, [
            Snippet(trigger: ":sig", replace: "Best regards,\nSomeone", mode: .clipboard),
        ])
    }

    func testEmptyDocumentIsValidAndHasNoSnippets() throws {
        XCTAssertEqual(try Config.parse(yaml: "# 空的\n").snippets, [])
    }

    func testBuiltInDefaultConfigParsesWithoutWarnings() throws {
        let config = try Config.parse(yaml: DefaultConfig.yaml)
        XCTAssertFalse(config.snippets.isEmpty)
        XCTAssertEqual(config.warnings, [])
    }

    // MARK: 錯誤

    func testYAMLSyntaxErrorIsReportedWithLine() {
        withLanguage(.traditionalChinese) {
            assertConfigError("snippets:\n\t- trigger: a\n", contains: "第 2 行")
        }
        withLanguage(.english) {
            assertConfigError("snippets:\n\t- trigger: a\n", contains: "Line 2")
        }
    }

    func testUnknownKeysAreRejected() {
        assertConfigError("setings:\n  enabled: true\n", contains: "setings")
        assertConfigError("settings:\n  enbled: true\n", contains: "settings.enbled")
        assertConfigError("snippets:\n  - trigger: a\n    replace: b\n    foo: 1\n", contains: "snippets[0].foo")
    }

    func testWrongTypesAreRejected() {
        assertConfigError("settings:\n  enabled: yes please\n", contains: "settings.enabled")
        assertConfigError("settings:\n  enabled: \"true\"\n", contains: "settings.enabled")
        assertConfigError("settings:\n  pre_paste_delay_ms: -1\n", contains: "settings.pre_paste_delay_ms")
        assertConfigError("settings:\n  restore_delay_ms: fast\n", contains: "settings.restore_delay_ms")
        assertConfigError("settings:\n  default_mode: paste\n", contains: "settings.default_mode")
        assertConfigError("snippets:\n  trigger: a\n", contains: "snippets")
    }

    func testDelaysAboveLimitAreRejected() throws {
        // 延遲換算成微秒時會超出 UInt32，注入時直接當掉；在讀設定時就擋下
        assertConfigError("settings:\n  pre_paste_delay_ms: 5000000\n", contains: "settings.pre_paste_delay_ms")
        assertConfigError("settings:\n  restore_delay_ms: 10001\n", contains: "settings.restore_delay_ms")
        assertConfigError(
            "apps:\n  overrides:\n    - bundle_id: a.b\n      restore_delay_ms: 99999\n",
            contains: "apps.overrides[0].restore_delay_ms"
        )
        XCTAssertEqual(try Config.parse(yaml: "settings:\n  restore_delay_ms: 10000\n").settings.restoreDelayMs, 10000)
    }

    func testSnippetRequiresTriggerAndReplace() {
        assertConfigError("snippets:\n  - replace: b\n", contains: "snippets[0].trigger")
        assertConfigError("snippets:\n  - trigger: a\n", contains: "snippets[0].replace")
        assertConfigError("snippets:\n  - trigger: \"\"\n    replace: b\n", contains: "snippets[0].trigger")
    }

    func testTriggerWithWhitespaceBoundaryIsRejected() {
        // 換行與 Tab 會重置緩衝區，含這些字元的觸發詞永遠不會命中
        assertConfigError("snippets:\n  - trigger: \"a\\tb\"\n    replace: b\n", contains: "snippets[0].trigger")
    }

    func testTriggerWithControlCharacterIsRejected() {
        // 鍵盤打不出控制字元；放進觸發詞只會在 validate、log 時把跳脫序列送進終端機
        assertConfigError("snippets:\n  - trigger: \"a\\x1b[2J\"\n    replace: b\n", contains: "snippets[0].trigger")
        assertConfigError("snippets:\n  - trigger: \"a\\u009bb\"\n    replace: b\n", contains: "snippets[0].trigger")
        assertConfigError("snippets:\n  - trigger: \"a\\x7f\"\n    replace: b\n", contains: "snippets[0].trigger")
    }

    func testDuplicateTriggerIsRejected() {
        assertConfigError("""
        snippets:
          - trigger: ";a"
            replace: one
          - trigger: ";a"
            replace: two
        """, contains: "snippets[1].trigger")
    }

    func testOverlongTriggerIsRejected() {
        // 緩衝區長度等於最長觸發詞；觸發詞過長會讓程式保留更多近期輸入
        let limit = String(repeating: "a", count: Config.maxTriggerLength)
        XCTAssertNoThrow(try Config.parse(yaml: "snippets:\n  - trigger: \(limit)\n    replace: b\n"))
        assertConfigError("snippets:\n  - trigger: \(limit)a\n    replace: b\n", contains: "snippets[0].trigger")
    }

    func testOverrideRequiresBundleID() {
        assertConfigError("apps:\n  overrides:\n    - mode: keys\n", contains: "apps.overrides[0].bundle_id")
    }

    // MARK: 警告

    func testShadowedTriggerProducesWarning() throws {
        // 打到 ";m" 就會先展開，";mail" 永遠輪不到
        let config = try Config.parse(yaml: """
        snippets:
          - trigger: ";mail"
            replace: long
          - trigger: ";m"
            replace: short
        """)
        XCTAssertEqual(config.warnings.count, 1)
        XCTAssertTrue(config.warnings[0].contains(";mail"))
        XCTAssertTrue(config.warnings[0].contains(";m"))
    }

    func testSuffixOverlapDoesNotWarn() throws {
        // "sig" 是 ";sig" 的結尾：最長者優先，兩者都還打得出來的那個會命中，不算被遮蔽
        let config = try Config.parse(yaml: """
        snippets:
          - trigger: ";sig"
            replace: long
          - trigger: "xsig"
            replace: other
        """)
        XCTAssertEqual(config.warnings, [])
    }
}

final class AppPolicyTests: XCTestCase {
    private let config = try! Config.parse(yaml: """
    settings:
      default_mode: clipboard
      pre_paste_delay_ms: 30
      restore_delay_ms: 150
    apps:
      blacklist:
        - com.example.remote
        - com.example.vm.*
      overrides:
        - bundle_id: com.example.editor
          pre_paste_delay_ms: 60
        - bundle_id: com.example.term.*
          mode: keys
          restore_delay_ms: 400
    """)

    func testUnlistedAppGetsGlobalDefaults() {
        XCTAssertEqual(config.policy(forBundleID: "com.example.notes"), AppPolicy(
            expansionEnabled: true, mode: .clipboard, prePasteDelayMs: 30, restoreDelayMs: 150
        ))
    }

    func testUnknownFrontmostAppGetsGlobalDefaults() {
        XCTAssertTrue(config.policy(forBundleID: nil).expansionEnabled)
    }

    func testBlacklistedAppIsDisabled() {
        XCTAssertFalse(config.policy(forBundleID: "com.example.remote").expansionEnabled)
    }

    func testBlacklistWildcardMatchesPrefixOnly() {
        XCTAssertFalse(config.policy(forBundleID: "com.example.vm.fusion").expansionEnabled)
        XCTAssertTrue(config.policy(forBundleID: "com.example.vmx").expansionEnabled)
        XCTAssertTrue(config.policy(forBundleID: "com.example.remote.helper").expansionEnabled)
    }

    func testOverrideReplacesOnlySpecifiedFields() {
        XCTAssertEqual(config.policy(forBundleID: "com.example.editor"), AppPolicy(
            expansionEnabled: true, mode: .clipboard, prePasteDelayMs: 60, restoreDelayMs: 150
        ))
        XCTAssertEqual(config.policy(forBundleID: "com.example.term.pro"), AppPolicy(
            expansionEnabled: true, mode: .keys, prePasteDelayMs: 30, restoreDelayMs: 400
        ))
    }

    func testBundleIDMatchIsCaseInsensitive() {
        XCTAssertFalse(config.policy(forBundleID: "com.Example.Remote").expansionEnabled)
    }
}

final class InjectionPlannerTests: XCTestCase {
    private func plan(_ text: String, _ requested: InjectionMode, max: Int = 32) -> InjectionMode {
        InjectionPlanner.mode(for: text, requested: requested, keysMaxLength: max)
    }

    func testClipboardRequestStaysClipboard() {
        XCTAssertEqual(plan("hi", .clipboard), .clipboard)
    }

    func testShortASCIIHonoursKeysRequest() {
        XCTAssertEqual(plan("someone@example.com", .keys), .keys)
    }

    func testNonASCIIForcesClipboard() {
        XCTAssertEqual(plan("你好", .keys), .clipboard)
        XCTAssertEqual(plan("ok 👍", .keys), .clipboard)
        XCTAssertEqual(plan("café", .keys), .clipboard)
    }

    func testMultilineOrControlCharactersForceClipboard() {
        XCTAssertEqual(plan("a\nb", .keys), .clipboard)
        XCTAssertEqual(plan("a\tb", .keys), .clipboard)
    }

    func testTextLongerThanLimitForcesClipboard() {
        XCTAssertEqual(plan("12345", .keys, max: 5), .keys)
        XCTAssertEqual(plan("123456", .keys, max: 5), .clipboard)
    }

    func testEmptyTextNeedsNoClipboard() {
        XCTAssertEqual(plan("", .keys), .keys)
    }

    // MARK: prepare：先代換變數再決定注入方式

    /// 2026-03-07（星期六）08:05:09 UTC
    private let now = Date(timeIntervalSince1970: 1_772_870_709)

    private func prepare(_ replace: String, _ mode: InjectionMode?, default defaultMode: InjectionMode = .clipboard) -> PreparedInjection {
        InjectionPlanner.prepare(
            Snippet(trigger: ";x", replace: replace, mode: mode),
            defaultMode: defaultMode, keysMaxLength: 32,
            now: now, timeZone: TimeZone(identifier: "UTC")!, locale: Locale(identifier: "zh_TW")
        )
    }

    func testPrepareDecidesModeFromRenderedText() {
        // 原文 {{date:EEEE}} 是 ASCII，代換後是中文，必須改走 clipboard
        XCTAssertEqual(prepare("{{date:EEEE}}", .keys), PreparedInjection(text: "星期六", mode: .clipboard))
        XCTAssertEqual(prepare("{{date}}", .keys), PreparedInjection(text: "2026-03-07", mode: .keys))
    }

    func testPrepareFallsBackToDefaultMode() {
        XCTAssertEqual(prepare("hi", nil, default: .keys).mode, .keys)
        XCTAssertEqual(prepare("hi", nil, default: .clipboard).mode, .clipboard)
    }
}

final class VariableRendererTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    /// 2026-03-07 08:05:09 UTC
    private let now = Date(timeIntervalSince1970: 1_772_870_709)

    private func render(_ template: String, zone: TimeZone? = nil) -> String {
        VariableRenderer.render(template, now: now, timeZone: zone ?? utc)
    }

    func testPlainTextIsUnchanged() {
        XCTAssertEqual(render("no variables here"), "no variables here")
    }

    func testBuiltInVariables() {
        XCTAssertEqual(render("{{date}}"), "2026-03-07")
        XCTAssertEqual(render("{{time}}"), "08:05")
        XCTAssertEqual(render("{{datetime}}"), "2026-03-07 08:05")
    }

    func testVariablesInsideText() {
        XCTAssertEqual(render("今天是 {{date}}，現在 {{ time }}。"), "今天是 2026-03-07，現在 08:05。")
    }

    func testCustomDateFormat() {
        XCTAssertEqual(render("{{date:yyyy/MM/dd HH:mm:ss}}"), "2026/03/07 08:05:09")
        XCTAssertEqual(render("{{date:yyyyMMdd}}"), "20260307")
    }

    func testTimeZoneIsApplied() {
        XCTAssertEqual(render("{{datetime}}", zone: TimeZone(identifier: "Asia/Taipei")), "2026-03-07 16:05")
    }

    func testUnknownVariableIsLeftAsIs() {
        XCTAssertEqual(render("{{shell:whoami}} {{nope}}"), "{{shell:whoami}} {{nope}}")
    }

    func testUnclosedBracesAreLeftAsIs() {
        XCTAssertEqual(render("a {{date"), "a {{date")
    }
}
