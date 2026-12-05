import Foundation

/// 展開內容裡的 `{{變數}}`。目前只有日期時間；不認得的變數原樣保留。
///
/// - `{{date}}` → `yyyy-MM-dd`
/// - `{{time}}` → `HH:mm`
/// - `{{datetime}}` → `yyyy-MM-dd HH:mm`
/// - `{{date:格式}}` → 自訂 `DateFormatter` 格式，例如 `{{date:yyyy/MM/dd}}`
public enum VariableRenderer {
    public static func render(
        _ template: String,
        now: Date = Date(),
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> String {
        guard template.contains("{{") else { return template }
        var output = ""
        var rest = Substring(template)
        while let open = rest.range(of: "{{") {
            output += rest[..<open.lowerBound]
            guard let close = rest.range(of: "}}", range: open.upperBound..<rest.endIndex) else {
                rest = rest[open.lowerBound...]
                break
            }
            let name = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            if let format = dateFormat(for: name) {
                let formatter = DateFormatter()
                formatter.calendar = Calendar(identifier: .gregorian)
                formatter.locale = locale
                formatter.timeZone = timeZone
                formatter.dateFormat = format
                output += formatter.string(from: now)
            } else {
                output += rest[open.lowerBound..<close.upperBound]
            }
            rest = rest[close.upperBound...]
        }
        return output + rest
    }

    private static func dateFormat(for name: String) -> String? {
        switch name {
        case "date": return "yyyy-MM-dd"
        case "time": return "HH:mm"
        case "datetime": return "yyyy-MM-dd HH:mm"
        default:
            guard name.hasPrefix("date:") else { return nil }
            let format = name.dropFirst("date:".count).trimmingCharacters(in: .whitespaces)
            return format.isEmpty ? nil : format
        }
    }
}
