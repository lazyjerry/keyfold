# Keyfold

Keyfold 是 macOS 上的輕量級全域文字展開工具。在任何輸入框打出觸發詞（例如 `;mail`、`;sig`），程式會回刪觸發詞並換成預設的文字。

- 純 Swift，只用系統框架，**沒有任何外部套件**
- **不連網**：建置不下載任何東西，執行時不發出任何網路連線，沒有更新檢查與遙測
- 常駐在 Menu Bar，沒有 Dock 圖示
- 介面支援英文與繁體中文，跟隨系統語言

介紹頁與下載：https://keyfold.jlab-app.cloud

## 安裝

以下的 `<owner>` 換成這個 repo 所在的 GitHub 帳號。

### 透過 AI 安裝

把下面這段提示詞貼給 Claude Code、Codex 這類可以執行指令的 AI 工具。它會下載安裝腳本、先讀過內容、檢查需求、在需要時問你，再只執行這個腳本安裝。更新到新版時，同一段提示詞再貼一次即可。

```text
請幫我在這台 Mac 安裝 Keyfold（macOS 全域文字展開工具），照下列步驟做：

1. 下載安裝腳本：curl -fsSL https://keyfold.jlab-app.cloud/install.sh -o /tmp/keyfold-install.sh
   先讀過腳本內容，確認它只做檔頭說明的事（下載 DMG、確認 Apple 公證、複製到「應用程式」並開啟），再繼續。
2. 檢查需求：macOS 13 以上（sw_vers -productVersion）。不符合就停下來告訴我，不要自行安裝其他東西或略過檢查。
3. 問我：用 pgrep -x Keyfold 看 Keyfold 是否正在執行；正在執行就先問我能不能結束它，我同意才在下一步加 --yes。
4. 執行：bash /tmp/keyfold-install.sh（我同意結束時加 --yes）。只執行這個腳本，不要修改它，也不要改動下載的 DMG 或 App。
5. 驗證並回報：執行 spctl -a -vv /Applications/Keyfold.app、pgrep -x Keyfold、ls -l ~/.config/keyfold/config.yaml，回報是否經 Apple 公證、是否正在執行、設定檔是否已建立。
6. 提醒我：到「系統設定 → 隱私權與安全性」開啟「輔助使用」與「輸入監控」，這一步要我自己操作；Keyfold 偵測到後會自動重新啟動。
```

不透過 AI 也可以自己跑同一個腳本：

```sh
curl -fsSL https://keyfold.jlab-app.cloud/install.sh -o /tmp/keyfold-install.sh
bash /tmp/keyfold-install.sh
```

### 下載已公證的版本

1. 到[介紹頁](https://keyfold.jlab-app.cloud)按「下載 DMG」，或到 [Releases](https://github.com/<owner>/keyfold/releases) 下載最新的 `Keyfold-<版本>.dmg`；也可以用 `gh release download --repo <owner>/keyfold --pattern '*.dmg'`
2. 打開 DMG，把 `Keyfold.app` 拖到「應用程式」資料夾
3. 開啟 App：Menu Bar 出現鍵盤圖示，並跳出權限提示
4. 到「系統設定 → 隱私權與安全性」開啟「輔助使用」與「輸入監控」（見[權限](#權限)）；Keyfold 偵測到權限後會自動重新啟動
5. Menu Bar →「開啟設定檔」編輯 `~/.config/keyfold/config.yaml`，存檔後選「重新載入設定」
6. 要登入時自動啟動：「系統設定 → 一般 → 登入項目」加入 Keyfold

發布的版本用 Developer ID 簽章並經 Apple 公證，下載後可直接開啟。Universal 執行檔，Apple 晶片與 Intel 都能跑。

### 從原始碼建置

```sh
git clone https://github.com/<owner>/keyfold.git
cd keyfold
make app
cp -R build/Keyfold.app /Applications/
open /Applications/Keyfold.app
```

自行建置預設是 Ad-hoc 簽章，重新編譯後權限會失效，見[簽章與權限失效](#簽章與權限失效)。

## 解除安裝

Keyfold 不建快取、沒有背景服務、不連網，留在系統裡的只有下列項目：

| 項目 | 位置 |
|---|---|
| App | `/Applications/Keyfold.app` |
| 權限 | 「輔助使用」與「輸入監控」清單裡的 Keyfold |
| 設定檔（你的片段） | `~/.config/keyfold/` |
| Menu Bar 圖示位置（macOS 自動記錄） | `~/Library/Preferences/local.keyfold.plist` |
| 防止重複啟動的鎖定檔 | `$TMPDIR/keyfold.lock` |

在終端機依序執行。設定檔裡是你的片段，要保留就先備份：

```sh
osascript -e 'quit app "Keyfold"'           # 結束 Keyfold
rm -rf /Applications/Keyfold.app            # 刪除 App
tccutil reset Accessibility local.keyfold   # 移除「輔助使用」權限
tccutil reset ListenEvent local.keyfold     # 移除「輸入監控」權限
rm -rf ~/.config/keyfold                    # 刪除設定檔
defaults delete local.keyfold               # 刪除 Menu Bar 圖示位置
rm -f ~/Library/Preferences/local.keyfold.plist   # defaults delete 後會留下空檔
rm -f "$TMPDIR/keyfold.lock"                # 刪除鎖定檔
```

- 不用終端機的話：從 Menu Bar 選「結束」，把 App 丟到垃圾桶，再到「系統設定 → 隱私權與安全性」的「輔助使用」與「輸入監控」選取 Keyfold 按「－」。
- 有加到「系統設定 → 一般 → 登入項目」的話，也從那裡移除。
- 自行建置時改過 `BUNDLE_ID` 的話，把指令裡的 `local.keyfold` 換成你的 Bundle ID。

## 需求

- macOS 13 以上
- Xcode 或 Command Line Tools（提供 `swift`、`codesign`）

## 建置與執行

```sh
make test            # 單元測試
make app             # 編譯 Universal 版並打包成 build/Keyfold.app（Ad-hoc 簽章）
make notarize        # 送交 Apple 公證並產出可散佈的 zip（見「發布」）
make run             # 打包後啟動
make check-offline   # 確認沒有連網需求
```

第一次啟動會在 `~/.config/keyfold/config.yaml` 寫入範本設定檔，並跳出權限提示。

### 權限

需要到「系統設定 → 隱私權與安全性」開啟兩項權限：

| 權限 | 用途 |
|---|---|
| 輔助使用（Accessibility） | 送出回刪與貼上按鍵 |
| 輸入監控（Input Monitoring） | 偵測觸發詞 |

macOS 不會把新授予的權限套用到已在執行的程式；Keyfold 偵測到執行中才取得權限時會自動重新啟動。仍顯示缺少權限時，從 Menu Bar 選「重新啟動 Keyfold」。

### 簽章與權限失效

macOS 以簽章辨識程式。Ad-hoc 簽章每次重新編譯都算不同的程式，先前授予的權限會失效，要到清單裡移除舊項目再重新加入。

要讓權限跨版本保留，用固定憑證簽章。自簽憑證即可：開啟「鑰匙圈存取 → 憑證輔助程式 → 製作憑證」，類型選「程式碼簽章」，然後：

```sh
make app CODESIGN_IDENTITY="憑證名稱"
```

`BUNDLE_ID`、`VERSION`、`ARCHS` 也可以用環境變數覆寫，見 `scripts/build-app.sh`。`BUNDLE_ID` 只能含英數字、點與連字號，`VERSION` 須為 1 到 3 段數字。

### 發布（Developer ID 簽章與公證）

給別人安裝的版本要用 Developer ID 簽章並經 Apple 公證，下載後才不會被 Gatekeeper 擋下。需要 Apple Developer Program 會員資格，鑰匙圈裡要有「Developer ID Application」憑證。

1. 一次性存好公證用的憑證（App 專用密碼在 account.apple.com 產生）：

   ```sh
   xcrun notarytool store-credentials <設定檔名> --apple-id <Apple ID> --team-id <Team ID>
   ```

2. 打包、公證，產出 `build/Keyfold-<版本>.zip` 與 DMG 安裝檔 `build/Keyfold-<版本>.dmg`（App 與 DMG 各送一次公證並裝訂票證，最後印出 SHA-256）：

   ```sh
   make app CODESIGN_IDENTITY="Developer ID Application" VERSION=0.1.0
   make notarize NOTARY_PROFILE=<設定檔名>
   ```

   `CODESIGN_IDENTITY` 寫憑證名稱的開頭即可，鑰匙圈裡只有一張相符時 `codesign` 會自動選用。Developer ID 簽章會加上安全時間戳，這是公證的要求；Hardened Runtime 則不論哪種簽章都會開啟，避免別的程式注入本程式、借用它的權限。

3. 上傳到 GitHub Release：

   ```sh
   gh release create v0.1.0 build/Keyfold-0.1.0.dmg build/Keyfold-0.1.0.zip --title v0.1.0 --notes "<更新內容>"
   ```

### 介紹頁

`site/` 是發布到 Cloudflare Pages 的介紹頁（https://keyfold.jlab-app.cloud ，繁中首頁與 `en/` 英文頁），用 Jerry UI 元件庫產生，提供公證過的 DMG 下載。

```sh
make site                                              # 依 scripts/build-site.py 重新產生頁面並檢查
make deploy-site CLOUDFLARE_ACCOUNT_ID=<帳號 ID> PAGES_DOMAIN=<自訂網域>   # 附上公證過的 DMG 一起發布，並掛上自訂網域
```

改文案改 `scripts/build-site.py` 再 `make site`，不直接改 HTML。`deploy-site` 只接受已公證、已裝訂票證的 DMG，未公證的安裝檔不會被發布出去。

## 指令

執行檔在 `build/Keyfold.app/Contents/MacOS/Keyfold`。

| 指令 | 說明 |
|---|---|
| `run` | 常駐執行並顯示 Menu Bar 圖示（預設） |
| `validate` | 檢查設定檔，列出每則片段實際會用的注入方式 |
| `check` | 顯示權限、安全輸入與設定檔狀態 |
| `init-config` | 設定檔不存在時寫入範本 |

每個指令都可以加 `--config 路徑` 指定設定檔。

Menu Bar 選單：目前狀態、啟用展開（開關）、重新載入設定、開啟設定檔、重新啟動 Keyfold、結束。

## 介面語言

Menu Bar、CLI 輸出、錯誤訊息與預設設定檔的註解都有英文與繁體中文版，跟隨系統的偏好語言：中文顯示繁體中文，其餘顯示英文。

- 只改這個 App：「系統設定 → 一般 → 語言與地區 → App」加入 Keyfold 並選擇語言
- CLI 臨時指定：`Keyfold validate -AppleLanguages "(en)"`，或 `"(zh-Hant)"`

## 設定檔

位置：`~/.config/keyfold/config.yaml`。修改後從 Menu Bar 選「重新載入設定」；設定檔有誤時沿用前一份，錯誤顯示在選單裡。

設定檔決定要注入的文字，所以只接受你自己擁有、其他使用者不能寫入的檔案與資料夾（可以是 symlink，檢查的是實際檔案）。權限不符時會拒絕載入，並提示 `chmod go-w` 修正指令。

上限：檔案 1 MB、巢狀 32 層、每個觸發詞 64 個字元；觸發詞不可含控制字元。log 與 CLI 輸出裡的控制字元一律轉成 `\u{XX}`，設定檔內容無法藉此對終端機下指令。

從舊名 mac-text-expander 升級時設定檔不會自動搬移，請手動搬過去：`mv ~/.config/mac-text-expander ~/.config/keyfold`。

```yaml
settings:
  enabled: true
  default_mode: clipboard        # clipboard 或 keys
  keys_max_length: 32            # keys 模式可接受的最長字元數
  pre_paste_delay_ms: 30         # 寫入剪貼簿後，送 Cmd+V 前的等待（毫秒，上限 10000）
  restore_delay_ms: 150          # 送 Cmd+V 後，還原剪貼簿前的等待（毫秒，上限 10000）
  expand_when_ime_active: false  # 輸入法啟用時是否仍要展開

apps:
  blacklist:                     # 停用展開的 App；結尾可用 * 比對前綴
    - com.parallels.desktop.console
    - com.vmware.*
  overrides:                     # 依 App 覆寫；沒寫的欄位沿用 settings
    - bundle_id: com.microsoft.VSCode
      pre_paste_delay_ms: 50
      restore_delay_ms: 300

snippets:
  - trigger: ";mail"
    replace: someone@example.com
    mode: keys                   # 選填；省略時用 App 或全域設定
  - trigger: ";date"
    replace: "{{date}}"
  - trigger: ";sig"
    replace: |-
      Best regards,
      Someone
```

查 App 的 Bundle ID：`osascript -e 'id of app "App 名稱"'`。

### 變數

| 寫法 | 結果 |
|---|---|
| `{{date}}` | `2026-03-07` |
| `{{time}}` | `08:05` |
| `{{datetime}}` | `2026-03-07 08:05` |
| `{{date:格式}}` | 自訂格式，例如 `{{date:yyyy/MM/dd HH:mm:ss}}` |

不認得的變數會原樣輸出。目前不支援執行 Shell 指令。

### 注入方式

| 方式 | 做法 | 適用 |
|---|---|---|
| `clipboard` | 備份剪貼簿 → 寫入文字 → Cmd+V → 還原 | 預設；任何內容 |
| `keys` | 逐字模擬按鍵，不動剪貼簿 | 短的單行純 ASCII |

指定 `keys` 但內容含中文、Emoji、換行或超過 `keys_max_length` 時，一律改走 `clipboard`。`validate` 指令會列出每則片段實際採用的方式。

### 支援的 YAML 語法

為了不依賴外部套件，設定檔由內建的解析器處理，只支援這個子集：

- `key: value`、巢狀結構、`- 項目` 清單
- 純量：不加引號、單引號、雙引號（支援 `\n`、`\t`、`\"`、`\\`、`\uXXXX`）
- 區塊文字：`|`、`|-`、`|+`、`>`、`>-`、`>+`
- `#` 註解

不支援 `[a, b]`、`{a: 1}`、anchor（`&`、`*`）、tag（`!`）。遇到時會回報錯誤與行號，不會默默略過。觸發詞以 `!`、`@`、`*`、`&`、`[`、`{`、`%` 開頭時要加引號。

## 架構

```
Sources/
├── ExpanderCore/          純邏輯，不依賴 AppKit，有單元測試
│   ├── ExpansionEngine    滾動緩衝區與後綴比對
│   ├── MiniYAML           YAML 子集解析器
│   ├── Config             設定解析與驗證
│   ├── AppPolicy          App 黑名單與覆寫、注入方式判定
│   ├── VariableRenderer   日期時間變數
│   ├── DefaultConfig      範本設定檔（英文、繁體中文）
│   └── Localization       介面語言（英文、繁體中文）
├── MacBridge/             macOS 系統橋接層
│   ├── EventTap           CGEventTap 監聽鍵盤與滑鼠
│   ├── EventClassifier    系統事件 → 引擎輸入事件
│   ├── KeyTranslator      UCKeyTranslate 轉字元、輸入法偵測
│   ├── SyntheticEvents    合成 Backspace、Cmd+V、模擬字元
│   ├── Injectors          Clipboard 與 Keys 注入器
│   └── SystemState        TCC 權限、Secure Input、前景 App
└── Keyfold/               執行檔
    ├── main               CLI
    ├── ExpanderController 串接各模組
    ├── StatusItemController  Menu Bar
    └── ConfigStore        設定檔位置與讀寫
```

執行緒分工：Event Tap 回呼在主執行緒，只把按鍵轉成 `InputEvent` 丟進背景序列佇列就返回；比對與注入（含延遲等待）都在背景佇列。

## 邊界情境的處理

| 情境 | 處理方式 |
|---|---|
| 合成事件自我觸發 | 合成的事件都寫入識別碼（`kCGEventSourceUserData`），Event Tap 看到就略過；識別碼每次啟動隨機產生，其他程式無法從原始碼得知 |
| 網頁自動移動焦點 | 監看前景 App 的焦點變化（AX 通知），焦點元素一換就清空緩衝區，即使中間沒有任何按鍵或點擊 |
| Event Tap 被系統停用 | 回呼不做阻塞操作，且 Tap 為 listen-only；收到 `tapDisabledByTimeout`、`tapDisabledByUserInput` 時重新啟用並清空緩衝區 |
| 游標位置改變 | 滑鼠點擊、切換 App、方向鍵、Esc、Return、Tab、含 Cmd / Ctrl 的組合鍵、Option+Backspace 都會清空緩衝區；Option 打出的字元（例如德文佈局的 `@`）照常比對 |
| 中文輸入法 | 輸入法啟用時預設不展開（`expand_when_ime_active`）；非 ASCII 或多行內容強制走剪貼簿 |
| Electron 類 App 的剪貼簿競爭 | 兩段可調延遲，可依 App 覆寫；還原前比對 `changeCount`，期間使用者複製了新內容就不覆蓋 |
| 剪貼簿歷史工具 | 寫入時加上 `org.nspasteboard.TransientType`、`org.nspasteboard.AutoGeneratedType` 標記 |
| 密碼框與安全輸入 | 每秒檢查 `IsSecureEventInputEnabled()`，開啟時停止展開並在 Menu Bar 顯示鎖頭；回刪前、貼上前再確認一次，焦點在密碼欄（`AXSecureTextField`）時也不展開 |
| 焦點在清單或按鈕 | 焦點是清單、表格、按鈕這類確定不是文字輸入的元素時不展開，避免回刪刪掉 Mail 的郵件、Finder 的檔案；認不得的元素照常展開 |
| 重複啟動 | 同一使用者只允許一個常駐實例（`$TMPDIR` 下的鎖檔），第二份會直接結束 |
| 注入途中焦點改變 | 回刪前、逐字輸入前、送出 Cmd+V 前都確認焦點仍在觸發時的 App；換了 App 就取消貼上並立即還原剪貼簿 |
| 遠端桌面、虛擬機、Terminal | 用黑名單停用，或依 Bundle ID 覆寫注入方式與延遲 |
| 鍵盤佈局 | Cmd+V 的按鍵位置依「按住 Cmd 時」的佈局查出：Dvorak 的 V 不在同一個位置，「Dvorak – QWERTY ⌘」按住 Cmd 時會切回 QWERTY |
| 被遮蔽的觸發詞 | `;m` 與 `;mail` 並存時 `;mail` 永遠打不出來，載入設定時提出警告 |

## 不連網

- `Package.swift` 沒有任何 dependencies，`swift build` 不會下載東西
- 原始碼沒有使用任何網路 API
- 「開啟隱私權設定」選單項目用的是系統設定的本機 URL scheme，不是網路連線

`make check-offline` 會檢查以上三點：有沒有外部套件、原始碼有沒有網路 API 或網址、執行檔有沒有連結網路框架或引用 socket 類符號。這是靜態檢查；要在執行期強制阻擋，可另外用防火牆規則限制本程式。

## 測試

`make test` 涵蓋 `ExpanderCore`：比對引擎、YAML 解析、設定驗證、App 覆寫、注入方式判定、變數、介面語言；以及 `MacBridge` 的按鍵分類與鍵盤佈局轉換（用系統內建的佈局驗證）。

實際的回刪、貼上與權限需要 TCC 權限與真實的前景 App，沒有自動測試，改版後請照下表手動驗證：

| # | 操作 | 預期 |
|---|---|---|
| 1 | 在「文字編輯」打 `;mail` | 觸發詞被換成展開內容，不重複、不殘留 |
| 2 | 打 `;sig`（多行） | 整段貼上；原本的剪貼簿內容還在 |
| 3 | 連續展開 5 次 | 不會無限展開，緩衝區沒被合成事件汙染 |
| 4 | 打 `;ma`，用滑鼠點別處，再打 `il` | 不展開 |
| 5 | 打 `;ma`，按方向鍵，再打 `il` | 不展開 |
| 6 | 打 `;maa`，按一次 Backspace，再打 `il` | 展開 |
| 7 | 在 VS Code、Slack 等 Electron App 展開 | 貼上的是展開內容，不是舊的剪貼簿 |
| 8 | 展開後開啟剪貼簿歷史工具 | 歷史裡沒有展開內容 |
| 9 | 游標放進密碼框 | Menu Bar 變成鎖頭，離開後恢復 |
| 10 | 切到注音輸入法打觸發詞 | 不展開（預設設定） |
| 11 | 在黑名單內的 App 打觸發詞 | 不展開 |
| 12 | Menu Bar 取消勾選「啟用展開」 | 不展開；再勾選後恢復 |
| 13 | 把設定檔改壞後重新載入 | 選單顯示錯誤，原本的片段仍可用 |
| 14 | 長時間使用後 | 仍能展開（Event Tap 沒被系統停用） |

## 已知限制

- 輸入法內建的英數模式偵測不到：把 `expand_when_ime_active` 設為 true 時，組字中打出觸發詞，回刪的字數可能對不上。
- 回刪以字元數計算。少數 App 對 Emoji 這類組合字元要按多次 Backspace 才刪得掉，觸發詞請避免使用。
- 剪貼簿模式會暫時改寫剪貼簿。剪貼簿內容很大（例如高解析度圖片）時，備份與還原會比較慢。
- 安全輸入開啟時系統會遮蔽所有鍵盤監聽，這是 macOS 的限制，無法繞過。
