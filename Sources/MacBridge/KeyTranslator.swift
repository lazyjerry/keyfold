import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// 用目前的鍵盤佈局把硬體 virtual keycode 轉成實際字元（`UCKeyTranslate`），
/// 並追蹤輸入法是否啟用。只能在主執行緒使用（TextInputSources 的要求）。
public final class KeyTranslator {
    /// 輸入來源切換時呼叫（主執行緒）。
    public var onInputSourceChanged: (() -> Void)?

    /// 目前的輸入來源是否為輸入法（注音、倉頡、拼音等），而非單純的鍵盤佈局。
    public private(set) var isIMEActive = false

    private var layoutData: Data?
    private var observer: NSObjectProtocol?

    public init() {
        refresh()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
            self?.onInputSourceChanged?()
        }
    }

    /// 固定使用指定的鍵盤佈局（例如 `com.apple.keylayout.Dvorak`），不追蹤切換。測試用。
    init?(layoutID: String) {
        let filter = [kTISPropertyInputSourceID as String: layoutID] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource],
              let source = list.first
        else { return nil }
        layoutData = Self.layoutData(of: source)
        if layoutData == nil { return nil }
    }

    deinit {
        if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
    }

    private func refresh() {
        // 輸入法啟用時，這個呼叫仍會回傳它底下的鍵盤佈局。
        layoutData = TISCopyCurrentKeyboardLayoutInputSource().flatMap { Self.layoutData(of: $0.takeRetainedValue()) }

        if let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
           let pointer = TISGetInputSourceProperty(current, kTISPropertyInputSourceType) {
            let type = Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
            isIMEActive = type != (kTISTypeKeyboardLayout as String)
        } else {
            isIMEActive = false
        }
    }

    private static func layoutData(of source: TISInputSource) -> Data? {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
    }

    /// 把按鍵轉成字元；考慮 Shift、Caps Lock 與 Option。轉不出可見字元時回傳 nil。
    public func character(forKeyCode keyCode: CGKeyCode, flags: CGEventFlags) -> Character? {
        var modifiers: UInt32 = 0
        if flags.contains(.maskShift) { modifiers |= UInt32(shiftKey >> 8) & 0xFF }
        if flags.contains(.maskAlphaShift) { modifiers |= UInt32(alphaLock >> 8) & 0xFF }
        if flags.contains(.maskAlternate) { modifiers |= UInt32(optionKey >> 8) & 0xFF }
        guard let text = translate(keyCode, modifiers: modifiers), text.count == 1, let character = text.first else {
            return nil
        }
        // 控制字元與功能鍵用的私有區不是使用者打出的文字。
        let isText = character.unicodeScalars.allSatisfy {
            $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value)
        }
        return isText ? character : nil
    }

    /// 目前佈局上 Cmd+V 要送的 keycode。依「按住 Cmd」時的對應查找：
    /// Dvorak 的 V 不在 keycode 9，而「Dvorak – QWERTY ⌘」按住 Cmd 會切回 QWERTY。找不到時退回 9。
    public var pasteKeyCode: CGKeyCode {
        let command = UInt32(cmdKey >> 8) & 0xFF
        return (0..<CGKeyCode(128)).first { translate($0, modifiers: command)?.lowercased() == "v" } ?? 9
    }

    private func translate(_ keyCode: CGKeyCode, modifiers: UInt32) -> String? {
        guard let layoutData else { return nil }
        var deadKeyState: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status = layoutData.withUnsafeBytes { buffer -> OSStatus in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(paramErr) }
            return UCKeyTranslate(
                layout,
                keyCode,
                UInt16(kUCKeyActionDown),
                modifiers,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask),
                &deadKeyState,
                chars.count,
                &length,
                &chars
            )
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }
}
