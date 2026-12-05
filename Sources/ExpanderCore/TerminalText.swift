/// 要寫到終端機的文字。log、validate、check 的訊息可能含設定檔內容（觸發詞、欄位名稱、路徑），
/// 控制字元會被終端機當成指令（例如 ESC 開頭的序列可清畫面、改標題），一律改成可見的跳脫形式。
public enum TerminalText {
    public static func escape(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            if scalar.properties.generalCategory == .control, scalar != "\n", scalar != "\t" {
                result += "\\u{\(String(scalar.value, radix: 16, uppercase: true))}"
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
