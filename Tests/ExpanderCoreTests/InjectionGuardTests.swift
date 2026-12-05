import XCTest
@testable import ExpanderCore

/// 觸發後到真正注入之間（回刪、等待、貼上），焦點可能已經換了地方。
final class InjectionGuardTests: XCTestCase {
    private func focus(pid: Int32?, secureInput: Bool = false, secureField: Bool = false, role: String? = nil) -> FocusSnapshot {
        FocusSnapshot(processID: pid, secureInput: secureInput, secureTextFieldFocused: secureField, focusedRole: role)
    }

    func testSameAppWithoutSecureInputCanInject() {
        XCTAssertTrue(InjectionGuard.canInject(at: focus(pid: 42), triggeredIn: 42))
    }

    func testSwitchedToAnotherAppBlocksInjection() {
        XCTAssertFalse(InjectionGuard.canInject(at: focus(pid: 7), triggeredIn: 42))
        XCTAssertFalse(InjectionGuard.canInject(at: focus(pid: nil), triggeredIn: 42))
    }

    func testSecureInputBlocksInjection() {
        XCTAssertFalse(InjectionGuard.canInject(at: focus(pid: 42, secureInput: true), triggeredIn: 42))
    }

    func testFocusedPasswordFieldBlocksInjection() {
        // Electron、網頁等自繪的密碼欄不一定開 Secure Input
        XCTAssertFalse(InjectionGuard.canInject(at: focus(pid: 42, secureField: true), triggeredIn: 42))
    }

    func testListOrButtonFocusBlocksInjection() {
        // Mail 的郵件清單、Finder 的檔案清單：合成的 Backspace 會刪掉選取的項目
        for role in ["AXTable", "AXOutline", "AXList", "AXBrowser", "AXRow", "AXCell", "AXButton", "AXCheckBox"] {
            XCTAssertFalse(InjectionGuard.canInject(at: focus(pid: 42, role: role), triggeredIn: 42), role)
        }
    }

    func testTextAndUnknownRolesCanInject() {
        // 網頁編輯器、Electron 的輸入區常回報 AXGroup、AXWebArea 等；認不得的角色不擋，避免誤殺
        for role in ["AXTextField", "AXTextArea", "AXComboBox", "AXGroup", "AXWebArea", "AXScrollArea"] {
            XCTAssertTrue(InjectionGuard.canInject(at: focus(pid: 42, role: role), triggeredIn: 42), role)
        }
        XCTAssertTrue(InjectionGuard.canInject(at: focus(pid: 42, role: nil), triggeredIn: 42))
    }

    func testUnknownFocusedAppStaysUnknownCanInject() {
        // 取不到焦點 App（例如 AX 查詢失敗）且觸發時也取不到：無從比較，不擋
        XCTAssertTrue(InjectionGuard.canInject(at: focus(pid: nil), triggeredIn: nil))
    }
}
