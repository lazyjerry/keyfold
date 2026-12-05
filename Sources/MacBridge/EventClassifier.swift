import CoreGraphics
import ExpanderCore

/// 把一個系統事件歸類成引擎的 `InputEvent`；nil 表示與緩衝區無關，略過。
public enum EventClassifier {
    /// - Parameter character: 依鍵盤佈局把按鍵轉成字元（含 Shift、Caps Lock、Option）。
    public static func classify(
        type: CGEventType,
        flags: CGEventFlags,
        keyCode: CGKeyCode,
        character: (CGKeyCode, CGEventFlags) -> Character?
    ) -> InputEvent? {
        // Cmd、Ctrl 組合鍵是指令，不是打字。Option 不算：德文等佈局要靠 Option 打出 @、{、| 等字元。
        let isCommand = !flags.intersection([.maskCommand, .maskControl]).isEmpty
        switch type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            return .reset
        case .flagsChanged:
            return isCommand ? .reset : nil
        case .keyDown:
            if isCommand { return .reset }
            if keyCode == SyntheticEvents.backspaceKeyCode {
                // Option+Backspace 是刪除整個字，刪掉幾個字元無從得知。
                return flags.contains(.maskAlternate) ? .reset : .backspace
            }
            // 方向鍵、Esc、Return、Tab、Home/End、功能鍵等沒有字元：游標可能移動，一律重置。
            return character(keyCode, flags).map(InputEvent.character) ?? .reset
        default:
            return nil
        }
    }
}
