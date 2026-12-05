import XCTest
@testable import ExpanderCore

final class ExpansionEngineTests: XCTestCase {
    private let mail = Snippet(trigger: ";mail", replace: "someone@example.com")
    private let sig = Snippet(trigger: ";sig", replace: "Best regards")

    private func makeEngine(_ snippets: [Snippet]? = nil) -> ExpansionEngine {
        ExpansionEngine(snippets: snippets ?? [mail, sig])
    }

    /// 逐字送入，回傳最後一個字元的結果。
    @discardableResult
    private func type(_ text: String, into engine: inout ExpansionEngine) -> Match? {
        var last: Match?
        for ch in text { last = engine.handle(.character(ch)) }
        return last
    }

    func testTypingFullTriggerProducesMatch() {
        var engine = makeEngine()
        let match = type(";mail", into: &engine)
        XCTAssertEqual(match, Match(deleteCount: 5, snippet: mail))
    }

    func testPartialTriggerDoesNotMatch() {
        var engine = makeEngine()
        XCTAssertNil(type(";mai", into: &engine))
    }

    func testTriggerMatchesAsSuffixOfLongerInput() {
        var engine = makeEngine()
        XCTAssertEqual(type("hello world;sig", into: &engine)?.snippet, sig)
    }

    func testResetClearsBufferSoSplitInputDoesNotMatch() {
        var engine = makeEngine()
        type(";ma", into: &engine)
        XCTAssertNil(engine.handle(.reset))
        XCTAssertNil(type("il", into: &engine))
    }

    func testBackspaceRemovesLastCharacter() {
        var engine = makeEngine()
        type(";maa", into: &engine)
        XCTAssertNil(engine.handle(.backspace))
        XCTAssertEqual(type("il", into: &engine)?.snippet, mail)
    }

    func testBackspaceOnEmptyBufferIsHarmless() {
        var engine = makeEngine()
        XCTAssertNil(engine.handle(.backspace))
        XCTAssertEqual(type(";sig", into: &engine)?.snippet, sig)
    }

    func testNewlineAndTabActAsBoundary() {
        for boundary in ["\n", "\r", "\t"] {
            var engine = makeEngine()
            type(";ma", into: &engine)
            type(boundary, into: &engine)
            XCTAssertNil(type("il", into: &engine), "boundary \(boundary.debugDescription)")
        }
    }

    func testSpaceBreaksTrigger() {
        var engine = makeEngine()
        XCTAssertNil(type(";ma il", into: &engine))
    }

    func testBufferIsClearedAfterMatch() {
        var engine = makeEngine()
        XCTAssertNotNil(type(";mail", into: &engine))
        // 剛展開完，殘留的緩衝區不該讓 "l" 之類的後續輸入再次命中
        XCTAssertNil(type("l", into: &engine))
        XCTAssertEqual(type(";mail", into: &engine)?.snippet, mail)
    }

    func testLongestTriggerWinsWhenSeveralMatch() {
        let short = Snippet(trigger: "sig", replace: "short")
        var engine = makeEngine([short, sig])
        XCTAssertEqual(type(";sig", into: &engine), Match(deleteCount: 4, snippet: sig))
    }

    func testDeleteCountCountsCharactersNotBytes() {
        let cjk = Snippet(trigger: "；地址", replace: "某市某路 1 號")
        var engine = makeEngine([cjk])
        XCTAssertEqual(type("；地址", into: &engine)?.deleteCount, 3)
    }

    func testLongInputBeforeTriggerStillMatches() {
        var engine = makeEngine()
        type(String(repeating: "x", count: 500), into: &engine)
        XCTAssertEqual(type(";mail", into: &engine)?.snippet, mail)
    }

    func testEngineWithoutSnippetsNeverMatches() {
        var engine = makeEngine([])
        XCTAssertNil(type(";mail", into: &engine))
    }
}
