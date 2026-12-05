import Foundation

/// 解析後的 YAML 節點。
public indirect enum YAMLValue: Equatable, Sendable {
    case null
    /// `quoted` 為 true 表示原文有加引號或是區塊純量，一律視為字串。
    case scalar(String, quoted: Bool)
    case sequence([YAMLValue])
    case mapping([YAMLEntry])

    public subscript(key: String) -> YAMLValue? {
        guard case .mapping(let entries) = self else { return nil }
        return entries.first { $0.key == key }?.value
    }

    public var string: String? {
        if case .scalar(let text, _) = self { return text }
        return nil
    }

    public var array: [YAMLValue]? {
        if case .sequence(let items) = self { return items }
        return nil
    }

    public var entries: [YAMLEntry]? {
        if case .mapping(let entries) = self { return entries }
        return nil
    }
}

public struct YAMLEntry: Equatable, Sendable {
    public let key: String
    public let value: YAMLValue
}

public struct YAMLError: Error, Equatable, CustomStringConvertible {
    public let line: Int
    public let message: String

    public var description: String { localized("Line \(line): \(message)", "第 \(line) 行：\(message)") }
}

/// 只支援本工具設定檔需要的 YAML 子集，換取零外部依賴：
/// mapping、sequence、純量（plain／單引號／雙引號）、區塊純量（`|`、`>` 與 `-`／`+`）、註解。
/// 不支援 flow 語法（`[a, b]`、`{a: 1}`）、anchor、tag、多文件；遇到時回報錯誤，不默默略過。
public enum MiniYAML {
    /// mapping、sequence 的巢狀層數上限。解析是遞迴的，沒有上限時極深的巢狀會耗盡堆疊。
    public static let maxDepth = 32

    public static func parse(_ text: String) throws -> YAMLValue {
        var parser = Parser(text: text)
        return try parser.parseDocument()
    }
}

private struct Line {
    var indent: Int
    /// 去掉縮排與行尾空白後的內容。
    var content: String
    /// 原始整行，區塊純量用。
    let raw: String
    let number: Int
    let tabIndented: Bool

    var isBlank: Bool { content.isEmpty }
    var isComment: Bool { content.hasPrefix("#") }
}

private struct Parser {
    private var lines: [Line] = []
    private var pos = 0
    private var depth = 0

    init(text: String) {
        var normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if normalized.hasPrefix("\u{FEFF}") { normalized.removeFirst() }
        for (index, rawLine) in normalized.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let raw = String(rawLine)
            let leading = raw.prefix { $0 == " " || $0 == "\t" }
            var content = String(raw.dropFirst(leading.count))
            while let last = content.last, last == " " || last == "\t" { content.removeLast() }
            lines.append(Line(
                indent: leading.prefix { $0 == " " }.count,
                content: content,
                raw: raw,
                number: index + 1,
                tabIndented: leading.contains("\t") && !content.isEmpty
            ))
        }
    }

    // MARK: 結構

    mutating func parseDocument() throws -> YAMLValue {
        if let first = try peek(), first.content == "---" { pos += 1 }
        guard let first = try peek() else { return .null }
        let value = try parseNode(indent: first.indent)
        if let extra = try peek() {
            throw YAMLError(line: extra.number, message: localized("Indentation does not match the enclosing block", "縮排與上層不一致"))
        }
        return value
    }

    /// 下一個有內容的行（略過空行與註解行），不前進。
    private mutating func peek() throws -> Line? {
        while pos < lines.count, lines[pos].isBlank || lines[pos].isComment { pos += 1 }
        guard pos < lines.count else { return nil }
        let line = lines[pos]
        if line.tabIndented {
            throw YAMLError(line: line.number, message: localized("Indent with spaces, not tabs", "縮排請用空白，不要用 Tab"))
        }
        return line
    }

    private func isSequenceItem(_ content: String) -> Bool {
        content == "-" || content.hasPrefix("- ")
    }

    private mutating func parseNode(indent: Int) throws -> YAMLValue {
        guard let line = try peek() else { return .null }
        return isSequenceItem(line.content)
            ? try parseSequence(indent: indent)
            : try parseMapping(indent: indent)
    }

    /// 進入一層 mapping 或 sequence；超過 `MiniYAML.maxDepth` 時丟出錯誤。
    private mutating func enterCollection() throws {
        depth += 1
        guard depth <= MiniYAML.maxDepth else {
            let line = try peek()?.number ?? lines.count
            throw YAMLError(line: line, message: localized(
                "Nesting is too deep (more than \(MiniYAML.maxDepth) levels)",
                "巢狀層數過深（超過 \(MiniYAML.maxDepth) 層）"
            ))
        }
    }

    private mutating func parseMapping(indent: Int) throws -> YAMLValue {
        try enterCollection()
        defer { depth -= 1 }
        var entries: [YAMLEntry] = []
        var seen = Set<String>()
        while let line = try peek() {
            if line.indent < indent { break }
            if line.indent > indent {
                throw YAMLError(line: line.number, message: localized("Indentation does not match the enclosing block", "縮排與上層不一致"))
            }
            if isSequenceItem(line.content) { break }
            let (key, rest) = try splitKey(Array(line.content), line: line.number)
            guard seen.insert(key).inserted else {
                throw YAMLError(line: line.number, message: localized("Duplicate key \"\(key)\"", "重複的 key「\(key)」"))
            }
            pos += 1
            let value = try parseValue(rest, parentIndent: indent, allowSameIndentSequence: true, line: line.number)
            entries.append(YAMLEntry(key: key, value: value))
        }
        return .mapping(entries)
    }

    private mutating func parseSequence(indent: Int) throws -> YAMLValue {
        try enterCollection()
        defer { depth -= 1 }
        var items: [YAMLValue] = []
        while let line = try peek() {
            if line.indent < indent { break }
            if line.indent > indent {
                throw YAMLError(line: line.number, message: localized("Indentation does not match the enclosing block", "縮排與上層不一致"))
            }
            guard isSequenceItem(line.content) else { break }
            let afterDash = line.content.dropFirst()
            let rest = String(afterDash.drop { $0 == " " })
            let offset = 1 + (afterDash.count - rest.count)
            if isSequenceItem(rest) {
                throw YAMLError(line: line.number, message: localized("Nested lists on one line are not supported; put the inner list on its own indented line", "不支援同一行的巢狀清單，請換行縮排"))
            }
            if (try? splitKey(Array(rest), line: line.number)) != nil {
                // 「- key: value」：把這行改寫成縮排較深的 mapping 第一行，交給 parseMapping。
                lines[pos].indent = indent + offset
                lines[pos].content = rest
                items.append(try parseMapping(indent: indent + offset))
            } else {
                pos += 1
                items.append(try parseValue(rest, parentIndent: indent, allowSameIndentSequence: false, line: line.number))
            }
        }
        return .sequence(items)
    }

    /// 解析「key:」或「-」後面的值；`rest` 為同一行剩下的文字。
    private mutating func parseValue(
        _ rest: String, parentIndent: Int, allowSameIndentSequence: Bool, line: Int
    ) throws -> YAMLValue {
        if rest.isEmpty || rest.hasPrefix("#") {
            guard let next = try peek() else { return .null }
            if next.indent > parentIndent { return try parseNode(indent: next.indent) }
            if allowSameIndentSequence, next.indent == parentIndent, isSequenceItem(next.content) {
                return try parseSequence(indent: parentIndent)
            }
            return .null
        }
        if rest.hasPrefix("|") || rest.hasPrefix(">") {
            return try parseBlockScalar(header: rest, parentIndent: parentIndent, line: line)
        }
        return try parseInlineScalar(Array(rest), line: line)
    }

    // MARK: 純量

    private func parseInlineScalar(_ chars: [Character], line: Int) throws -> YAMLValue {
        guard let first = chars.first else { return .null }
        if first == "\"" || first == "'" {
            let (text, end) = try parseQuoted(chars, line: line)
            let remainder = chars[end...].drop { $0 == " " || $0 == "\t" }
            guard remainder.isEmpty || remainder.first == "#" else {
                throw YAMLError(line: line, message: localized("Unexpected content after the closing quote", "引號結束後有多餘的內容"))
            }
            return .scalar(text, quoted: true)
        }
        if "[{&*!%@`".contains(first) {
            throw YAMLError(line: line, message: localized("Syntax starting with \"\(first)\" is not supported; quote the value if it is text", "不支援以「\(first)」開頭的語法；若是文字內容請加引號"))
        }
        let plain = stripTrailingComment(chars)
        if plain == "~" || plain == "null" { return .null }
        return .scalar(plain, quoted: false)
    }

    /// plain 純量：「空白 + #」之後視為註解。
    private func stripTrailingComment(_ chars: [Character]) -> String {
        var end = chars.count
        for i in chars.indices.dropFirst() where chars[i] == "#" && (chars[i - 1] == " " || chars[i - 1] == "\t") {
            end = i
            break
        }
        var text = String(chars[..<end])
        while let last = text.last, last == " " || last == "\t" { text.removeLast() }
        return text
    }

    /// 從 `chars[0]` 的引號開始解析，回傳內容與結束引號之後的位置。
    private func parseQuoted(_ chars: [Character], line: Int) throws -> (String, Int) {
        let quote = chars[0]
        var result = ""
        var i = 1
        while i < chars.count {
            let ch = chars[i]
            if quote == "'" {
                if ch == "'" {
                    if i + 1 < chars.count, chars[i + 1] == "'" {
                        result.append("'")
                        i += 2
                        continue
                    }
                    return (result, i + 1)
                }
                result.append(ch)
                i += 1
                continue
            }
            if ch == "\"" { return (result, i + 1) }
            guard ch == "\\" else {
                result.append(ch)
                i += 1
                continue
            }
            guard i + 1 < chars.count else { break }
            let escape = chars[i + 1]
            i += 2
            switch escape {
            case "n": result.append("\n")
            case "t": result.append("\t")
            case "r": result.append("\r")
            case "0": result.append("\0")
            case "\"", "\\", "/", " ": result.append(escape)
            case "x", "u", "U":
                let length = escape == "x" ? 2 : (escape == "u" ? 4 : 8)
                guard i + length <= chars.count,
                      let code = UInt32(String(chars[i..<(i + length)]), radix: 16),
                      let scalar = Unicode.Scalar(code)
                else {
                    throw YAMLError(line: line, message: localized("Invalid \\\(escape) escape sequence", "無效的 \\\(escape) 跳脫序列"))
                }
                result.unicodeScalars.append(scalar)
                i += length
            default:
                throw YAMLError(line: line, message: localized("Unsupported escape sequence \"\\\(escape)\"", "不支援的跳脫序列「\\\(escape)」"))
            }
        }
        throw YAMLError(line: line, message: localized("Unterminated quote", "引號沒有結束"))
    }

    /// 把「key: rest」拆開；不是 mapping 項目時丟出錯誤。
    private func splitKey(_ chars: [Character], line: Int) throws -> (key: String, rest: String) {
        func rest(after colon: Int) -> String {
            String(chars[(colon + 1)...].drop { $0 == " " || $0 == "\t" })
        }
        func isKeyColon(_ i: Int) -> Bool {
            chars[i] == ":" && (i + 1 == chars.count || chars[i + 1] == " " || chars[i + 1] == "\t")
        }
        guard let first = chars.first else {
            throw YAMLError(line: line, message: localized("Expected \"key:\"", "缺少「key:」"))
        }
        if first == "\"" || first == "'" {
            let (key, end) = try parseQuoted(chars, line: line)
            var i = end
            while i < chars.count, chars[i] == " " { i += 1 }
            guard i < chars.count, isKeyColon(i) else {
                throw YAMLError(line: line, message: localized("Expected \"key:\"", "缺少「key:」"))
            }
            return (key, rest(after: i))
        }
        for i in chars.indices {
            // 註解開始之後的冒號不算
            if chars[i] == "#", i == 0 || chars[i - 1] == " " { break }
            if isKeyColon(i) {
                var key = String(chars[..<i])
                while key.last == " " { key.removeLast() }
                guard !key.isEmpty else { break }
                return (key, rest(after: i))
            }
        }
        throw YAMLError(line: line, message: localized("Expected \"key:\" (a space is required after the colon)", "缺少「key:」（冒號後需要空白）"))
    }

    // MARK: 區塊純量

    private mutating func parseBlockScalar(header: String, parentIndent: Int, line: Int) throws -> YAMLValue {
        var chars = Array(header)
        let folded = chars.removeFirst() == ">"
        var chomp: Character = " "
        if let next = chars.first, next == "-" || next == "+" {
            chomp = next
            chars.removeFirst()
        }
        let remainder = chars.drop { $0 == " " }
        guard remainder.isEmpty || remainder.first == "#" else {
            throw YAMLError(line: line, message: localized("Block scalar header \"\(header)\" is not supported; use |, |-, |+, >, >-, or >+", "區塊純量的「\(header)」不支援；只支援 |、|-、|+、>、>-、>+"))
        }

        var body: [String] = []
        var blockIndent: Int?
        while pos < lines.count {
            let current = lines[pos]
            if current.raw.allSatisfy({ $0 == " " || $0 == "\t" }) {
                body.append("")
                pos += 1
                continue
            }
            if current.indent <= parentIndent { break }
            let indent = blockIndent ?? current.indent
            blockIndent = indent
            guard current.indent >= indent else {
                throw YAMLError(line: current.number, message: localized("Lines in a block scalar must be indented at least as much as the first line", "區塊純量內的縮排不可少於第一行"))
            }
            body.append(String(current.raw.dropFirst(indent)))
            pos += 1
        }

        var trailingBlank = 0
        while body.last == "" {
            body.removeLast()
            trailingBlank += 1
        }

        var text = ""
        if folded {
            var blanks = 0
            for piece in body {
                if piece.isEmpty {
                    blanks += 1
                    continue
                }
                if !text.isEmpty {
                    text += blanks > 0 ? String(repeating: "\n", count: blanks) : " "
                }
                text += piece
                blanks = 0
            }
        } else {
            text = body.joined(separator: "\n")
        }

        switch chomp {
        case "-": break
        case "+": text += String(repeating: "\n", count: (body.isEmpty ? 0 : 1) + trailingBlank)
        default: if !body.isEmpty { text += "\n" }
        }
        return .scalar(text, quoted: true)
    }
}
