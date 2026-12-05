/// 第一次執行時寫入的設定檔範本；也是設定格式的說明文件。
/// 註解依介面語言提供英文或繁體中文版，設定內容相同。
public enum DefaultConfig {
    /// 目前介面語言的範本。
    public static var yaml: String { yaml(for: Language.current) }

    public static func yaml(for language: Language) -> String {
        language == .traditionalChinese ? traditionalChinese : english
    }

    static let english = #"""
    # Keyfold config file
    # After editing, choose "Reload Config" from the menu bar, or run `Keyfold validate` to check it first.
    # Only a YAML subset is supported: key: value, - lists, quoted strings, | and > block text, # comments.

    settings:
      enabled: true
      # Default injection method: clipboard (paste via the clipboard) or keys (simulate keystrokes).
      # Text with CJK characters, emoji, multiple lines, or longer than keys_max_length always uses clipboard.
      default_mode: clipboard
      keys_max_length: 32
      # How long to wait after writing the clipboard before sending Cmd+V (milliseconds, max 10000).
      pre_paste_delay_ms: 30
      # How long to wait after sending Cmd+V before restoring the clipboard (milliseconds, max 10000).
      restore_delay_ms: 150
      # Whether to expand while an input method (Zhuyin, Cangjie, Pinyin, etc.) is active.
      # Backspace counts are unreliable while composing, so this is off by default.
      expand_when_ime_active: false

    apps:
      # Apps where expansion is disabled (Bundle IDs; a trailing * matches a prefix).
      # Cmd+V does not paste inside remote desktops and virtual machines, so listing them is recommended.
      blacklist:
        - com.parallels.desktop.console
        - com.vmware.fusion
        - com.microsoft.rdc.macos
      # Per-app injection method and delays; omitted fields fall back to settings.
      # Electron / Chromium apps handle paste more slowly; longer delays are more reliable.
      overrides:
        - bundle_id: com.microsoft.VSCode
          pre_paste_delay_ms: 50
          restore_delay_ms: 300
        - bundle_id: com.tinyspeck.slackmacgap
          pre_paste_delay_ms: 50
          restore_delay_ms: 300

    # Start triggers with ; or : to avoid firing them during normal typing.
    # Variables: {{date}}, {{time}}, {{datetime}}, {{date:yyyy/MM/dd HH:mm}}
    snippets:
      - trigger: ";mail"
        replace: someone@example.com
        mode: keys

      - trigger: ";date"
        replace: "{{date}}"

      - trigger: ";now"
        replace: "{{datetime}}"

      - trigger: ";sig"
        # |- keeps line breaks but drops the trailing newline
        replace: |-
          Best regards,
          Someone
    """#

    static let traditionalChinese = #"""
    # Keyfold 設定檔
    # 修改後從 Menu Bar 選「重新載入設定」，或執行 `Keyfold validate` 先檢查。
    # 只支援 YAML 子集：key: value、- 清單、引號字串、| 與 > 區塊文字、# 註解。

    settings:
      enabled: true
      # 預設注入方式：clipboard（剪貼簿貼上）或 keys（逐字模擬按鍵）。
      # 內容含中文、Emoji、多行或超過 keys_max_length 時，一律強制改走 clipboard。
      default_mode: clipboard
      keys_max_length: 32
      # 寫入剪貼簿後等多久才送 Cmd+V（毫秒，上限 10000）。
      pre_paste_delay_ms: 30
      # 送出 Cmd+V 後等多久才還原剪貼簿（毫秒，上限 10000）。
      restore_delay_ms: 150
      # 注音、倉頡、拼音等輸入法啟用時是否仍要展開。組字中回刪的字數對不上，預設不展開。
      expand_when_ime_active: false

    apps:
      # 停用展開的 App（Bundle ID；結尾可用 * 比對前綴）。
      # 遠端桌面與虛擬機裡 Cmd+V 不是貼上，建議列入。
      blacklist:
        - com.parallels.desktop.console
        - com.vmware.fusion
        - com.microsoft.rdc.macos
      # 依 App 覆寫注入方式與延遲；沒寫的欄位沿用 settings。
      # Electron / Chromium 類 App 處理貼上較慢，延遲拉長較穩。
      overrides:
        - bundle_id: com.microsoft.VSCode
          pre_paste_delay_ms: 50
          restore_delay_ms: 300
        - bundle_id: com.tinyspeck.slackmacgap
          pre_paste_delay_ms: 50
          restore_delay_ms: 300

    # 觸發詞建議以 ; 或 : 開頭，避免一般打字誤觸。
    # 可用變數：{{date}}、{{time}}、{{datetime}}、{{date:yyyy/MM/dd HH:mm}}
    snippets:
      - trigger: ";mail"
        replace: someone@example.com
        mode: keys

      - trigger: ";date"
        replace: "{{date}}"

      - trigger: ";now"
        replace: "{{datetime}}"

      - trigger: ";sig"
        # |- 保留換行但不留結尾換行
        replace: |-
          Best regards,
          Someone
    """#
}
