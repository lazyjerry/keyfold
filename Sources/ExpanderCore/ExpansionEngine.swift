/// 文字注入方式。
public enum InjectionMode: String, Equatable, Sendable {
    /// 寫入剪貼簿後合成 Cmd+V 貼上（預設主力）。
    case clipboard
    /// 逐字模擬按鍵輸入，不動剪貼簿；只適用極短的純 ASCII 內容。
    case keys
}

/// 一組觸發詞與展開內容。
public struct Snippet: Equatable, Sendable {
    public let trigger: String
    public let replace: String
    /// 指定注入方式；nil 表示沿用 App 或全域預設。
    public let mode: InjectionMode?

    public init(trigger: String, replace: String, mode: InjectionMode? = nil) {
        self.trigger = trigger
        self.replace = replace
        self.mode = mode
    }
}

/// 送進引擎的輸入事件。系統橋接層負責把鍵盤、滑鼠、焦點變化轉成這三種。
public enum InputEvent: Equatable, Sendable {
    /// 使用者實際打出的一個字元。
    case character(Character)
    /// 回刪一個字元。
    case backspace
    /// 游標位置可能已改變（滑鼠點擊、切換 App、方向鍵、Esc、組合鍵、Secure Input 切換等）。
    case reset
}

/// 命中觸發詞的結果：先回刪 `deleteCount` 個字元，再注入 `snippet.replace`。
public struct Match: Equatable, Sendable {
    public let deleteCount: Int
    public let snippet: Snippet

    public init(deleteCount: Int, snippet: Snippet) {
        self.deleteCount = deleteCount
        self.snippet = snippet
    }
}

/// 滾動緩衝區 + 後綴比對。只保留最長觸發詞長度的字元，不留存更早的輸入。
public struct ExpansionEngine: Sendable {
    /// 依觸發詞長度由長到短排序，讓最長的優先命中。
    private let snippets: [(trigger: [Character], snippet: Snippet)]
    private let capacity: Int
    private var buffer: [Character] = []

    public init(snippets: [Snippet]) {
        self.snippets = snippets
            .filter { !$0.trigger.isEmpty }
            .map { (trigger: Array($0.trigger), snippet: $0) }
            .sorted { $0.trigger.count > $1.trigger.count }
        self.capacity = self.snippets.first?.trigger.count ?? 0
        buffer.reserveCapacity(capacity)
    }

    public mutating func handle(_ event: InputEvent) -> Match? {
        switch event {
        case .reset:
            buffer.removeAll(keepingCapacity: true)
            return nil
        case .backspace:
            if !buffer.isEmpty { buffer.removeLast() }
            return nil
        case .character(let ch):
            // 換行與 Tab 會移動游標或送出內容，視為邊界。
            if ch.isNewline || ch == "\t" {
                buffer.removeAll(keepingCapacity: true)
                return nil
            }
            guard capacity > 0 else { return nil }
            if buffer.count == capacity { buffer.removeFirst() }
            buffer.append(ch)
            for entry in snippets where buffer.count >= entry.trigger.count {
                if buffer.suffix(entry.trigger.count).elementsEqual(entry.trigger) {
                    buffer.removeAll(keepingCapacity: true)
                    return Match(deleteCount: entry.trigger.count, snippet: entry.snippet)
                }
            }
            return nil
        }
    }
}
