import XCTest
@testable import ExpanderCore

final class MiniYAMLTests: XCTestCase {
    private func parse(_ text: String) throws -> YAMLValue { try MiniYAML.parse(text) }

    func testNestedMappingAndScalars() throws {
        let value = try parse("""
        settings:
          enabled: true
          delay: 30
        name: demo
        """)
        XCTAssertEqual(value["settings"]?["enabled"]?.string, "true")
        XCTAssertEqual(value["settings"]?["delay"]?.string, "30")
        XCTAssertEqual(value["name"]?.string, "demo")
    }

    func testSequenceOfScalarsAndMappings() throws {
        let value = try parse("""
        list:
          - one
          - two
        items:
          - trigger: ";a"
            replace: A
          - trigger: :b
            replace: B
        """)
        XCTAssertEqual(value["list"]?.array?.compactMap(\.string), ["one", "two"])
        let items = try XCTUnwrap(value["items"]?.array)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0]["trigger"]?.string, ";a")
        XCTAssertEqual(items[0]["replace"]?.string, "A")
        XCTAssertEqual(items[1]["trigger"]?.string, ":b")
    }

    func testSequenceAtSameIndentAsParentKey() throws {
        let value = try parse("""
        list:
        - one
        - two
        """)
        XCTAssertEqual(value["list"]?.array?.compactMap(\.string), ["one", "two"])
    }

    func testCommentsAndBlankLinesAreIgnored() throws {
        let value = try parse("""
        # 開頭註解
        ---
        a: 1   # 行尾註解

        b: "x # 不是註解"
        c: a#b
        """)
        XCTAssertEqual(value["a"]?.string, "1")
        XCTAssertEqual(value["b"]?.string, "x # 不是註解")
        XCTAssertEqual(value["c"]?.string, "a#b")
    }

    func testQuotedScalars() throws {
        let value = try parse(#"""
        double: "tab\there\nnew \"q\" \\ \u00e9"
        single: 'it''s: fine'
        empty: ""
        "quoted key": v
        """#)
        XCTAssertEqual(value["double"]?.string, "tab\there\nnew \"q\" \\ é")
        XCTAssertEqual(value["single"]?.string, "it's: fine")
        XCTAssertEqual(value["empty"]?.string, "")
        XCTAssertEqual(value["quoted key"]?.string, "v")
    }

    func testQuotedFlagDistinguishesStringsFromPlainScalars() throws {
        let value = try parse("""
        a: "true"
        b: true
        """)
        XCTAssertEqual(value["a"], .scalar("true", quoted: true))
        XCTAssertEqual(value["b"], .scalar("true", quoted: false))
    }

    func testLiteralBlockScalarKeepsLineBreaksAndInnerIndent() throws {
        let value = try parse("""
        items:
          - replace: |
              line one
                indented # 不是註解

              line three
            trigger: ";x"
        after: ok
        """)
        let item = try XCTUnwrap(value["items"]?.array?.first)
        XCTAssertEqual(item["replace"]?.string, "line one\n  indented # 不是註解\n\nline three\n")
        XCTAssertEqual(item["trigger"]?.string, ";x")
        XCTAssertEqual(value["after"]?.string, "ok")
    }

    func testBlockScalarChompingAndFolding() throws {
        let value = try parse("""
        strip: |-
          a
          b

        keep: |+
          a

        fold: >-
          a
          b

          c
        """)
        XCTAssertEqual(value["strip"]?.string, "a\nb")
        XCTAssertEqual(value["keep"]?.string, "a\n\n")
        XCTAssertEqual(value["fold"]?.string, "a b\nc")
    }

    func testEmptyValueIsNull() throws {
        let value = try parse("""
        a:
        b: 1
        """)
        XCTAssertEqual(value["a"], .null)
    }

    func testEmptyDocumentIsNull() throws {
        XCTAssertEqual(try parse("# 只有註解\n\n"), .null)
    }

    func testCRLFLineEndings() throws {
        let value = try parse("a: 1\r\nb:\r\n  - x\r\n")
        XCTAssertEqual(value["a"]?.string, "1")
        XCTAssertEqual(value["b"]?.array?.compactMap(\.string), ["x"])
    }

    // MARK: 錯誤

    private func assertError(_ text: String, line: Int, file: StaticString = #filePath, at: UInt = #line) {
        XCTAssertThrowsError(try parse(text), file: file, line: at) { error in
            XCTAssertEqual((error as? YAMLError)?.line, line, "\(error)", file: file, line: at)
        }
    }

    func testTabIndentationIsRejected() {
        assertError("a:\n\tb: 1\n", line: 2)
    }

    func testDuplicateKeyIsRejected() {
        assertError("a: 1\nb: 2\na: 3\n", line: 3)
    }

    func testUnterminatedQuoteIsRejected() {
        assertError("a: 1\nb: \"oops\n", line: 2)
    }

    func testUnsupportedFlowSyntaxIsRejected() {
        assertError("a: [1, 2]\n", line: 1)
        assertError("a: {b: 1}\n", line: 1)
    }

    func testBadIndentationIsRejected() {
        assertError("a: 1\n  b: 2\n", line: 2)
        assertError("a:\n    b: 1\n  c: 2\n", line: 3)
    }

    func testNestingDeeperThanLimitIsRejected() {
        // 每層多縮排一格就能無限巢狀；遞迴解析沒有上限會耗盡堆疊
        func nested(_ depth: Int) -> String {
            (0..<depth).map { String(repeating: " ", count: $0) + "k\($0):" }.joined(separator: "\n") + " end\n"
        }
        XCTAssertNoThrow(try parse(nested(MiniYAML.maxDepth)))
        assertError(nested(MiniYAML.maxDepth + 1), line: MiniYAML.maxDepth + 1)
        let deepList = (0...MiniYAML.maxDepth).map { String(repeating: " ", count: $0) + "-" }.joined(separator: "\n") + " x\n"
        XCTAssertThrowsError(try parse(deepList))
    }

    func testLineWithoutKeyIsRejected() {
        assertError("a: 1\njust text\n", line: 2)
    }
}
