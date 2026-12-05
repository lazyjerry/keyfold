"""產生 Keyfold 介紹頁（site/index.html 繁中首頁與 site/en/index.html 英文頁）。

元件一律由 Jerry UI 元件庫的 `jerry-ui.py snippet` 產生，不手寫結構；改文案改這個檔再重新產生。
用法：python3 scripts/build-site.py [site 目錄]（make site 會一併跑 jerry-ui.py check）
環境變數 JERRY_UI 可指定 jerry-ui.py 的位置。
"""
import json
import os
import pathlib
import subprocess
import sys

JERRY = pathlib.Path(os.environ.get(
    "JERRY_UI", pathlib.Path.home() / ".ai-global/skills/build-jerry-cloudflare-page/scripts/jerry-ui.py"
))
SITE = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "site")


def snip(code, **fields):
    out = subprocess.run(
        ["python3", str(JERRY), "snippet", code, "--json", json.dumps(fields, ensure_ascii=False)],
        capture_output=True, text=True,
    )
    if out.returncode != 0:
        sys.exit(f"{code}: {out.stderr}")
    return out.stdout.strip()


def page(t, root):
    """t：文案；root：到網站根目錄的相對路徑（首頁 ''、英文頁 '../'）。"""
    a = root + "assets/"
    header = snip("L2:icon", icon=a + "icon-256.png", name="Keyfold",
                  end=snip("A4", label=t["lang_chips"]["label"], links=t["lang_chips"]["links"]) if "lang_chips" in t else "")
    hero = snip("H2", title=t["h1"], lead=t["lead"],
                actions=snip("A2", buttons=snip("A1:link", href=root + "downloads/Keyfold.dmg", text=t["download"])
                             + snip("A1:link", variant="secondary", href="#install", text=t["install_btn"])),
                media=a + "icon-256.png", media_alt=t["icon_alt"], icon="is-icon")
    features = snip("C7", label=t["features_label"], items=t["features"])
    examples = snip("C1", accent="accent-violet", content=f"<h2>{t['examples_h2']}</h2><p>{t['examples_p']}</p>"
                    + "".join(snip("X1", label=t["examples_label"], input=i, output=o) for i, o in t["examples"]))
    install = snip("C1", id="install", accent="accent-coral",
                   content=f"<h2 id=\"install\">{t['install_h2']}</h2><p>{t['install_p']}</p>"
                   + snip("X2", steps=t["steps"]))
    ime = snip("C5", warn="is-warn", icon="!", title=t["ime_title"], items=t["ime_items"])
    config = snip("C1", accent="accent-blue", content=f"<h2>{t['config_h2']}</h2><p>{t['config_p']}</p>"
                  + snip("X6", items=t["config_items"]))
    privacy = snip("C5", icon="⌁", title=t["privacy_title"], text=t["privacy_text"])
    footer = snip("L3", links=t["foot_links"], copyright="© 2026 <a href=\"https://github.com/lazyjerry/\">Jerry Lin</a>")
    mark = snip("M1", src=root + "jerry.png")
    body = "\n".join([hero, features, examples, install, ime, config, privacy])
    return f"""<!doctype html>
<html lang="{t['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{t['title']}</title>
<meta name="description" content="{t['description']}">
<link rel="icon" href="{a}favicon-32.png" sizes="32x32" type="image/png">
<link rel="apple-touch-icon" href="{a}apple-touch-icon.png">
<script>if (typeof HTMLDialogElement === "function") document.documentElement.classList.add("has-dialog");</script>
<link rel="stylesheet" href="{root}jerry-ui.css">
<link rel="stylesheet" href="{root}app.css">
<script src="{root}jerry-ui.js" defer></script>
</head>
<body>
{snip("B2:skip", text=t["skip_text"])}
<div class="wrap">
{header}
<main id="main">
{body}
</main>
{footer}
</div>
{mark}
</body>
</html>
"""


ZH = {
    "lang": "zh-Hant-TW",
    "title": "Keyfold｜macOS 全域文字展開工具",
    "description": "在任何 App 打出觸發詞，Keyfold 會換成你設定的文字。不連網、不收集資料，支援繁體中文與英文介面。",
    "skip_text": "跳到主要內容",
    "lang_chips": {"label": "語言", "links": [{"href": "en/", "text": "English", "lang": "en"}]},
    "h1": "打縮寫就換成整段文字的 Mac 工具",
    "lead": "在任何 App 打出 ;mail、;sig 這類觸發詞，Keyfold 會刪掉觸發詞並換成你設定的文字。全程在你的 Mac 上處理，不連網。",
    "download": "下載 DMG",
    "install_btn": "安裝步驟",
    "icon_alt": "Keyfold App 圖示",
    "features_label": "功能特點",
    "features": [
        {"no": "01", "title": "不連網", "text": "沒有更新檢查、遙測與任何網路連線。"},
        {"no": "02", "title": "避開密碼欄", "text": "焦點在密碼欄或換了 App 時不會貼上。"},
        {"no": "03", "title": "中英文介面", "text": "選單與訊息跟隨系統語言。"},
        {"no": "04", "title": "文字檔設定", "text": "片段寫在一份 YAML，存檔後重新載入。"},
    ],
    "examples_h2": "打觸發詞，換成整段文字",
    "examples_p": "觸發詞打完的瞬間就會展開，不用再按其他鍵。",
    "examples_label": "展開範例",
    "examples": [[";mail", "someone@example.com"], [";date", "2026-12-05"], [";now", "2026-12-05 14:30"]],
    "install_h2": "安裝步驟",
    "install_p": "需要 macOS 13 以上，Apple 晶片與 Intel 都能使用。安裝檔經 Apple 公證，下載後可直接開啟。",
    "steps": [
        "下載 DMG，打開後把 Keyfold 拖到「應用程式」資料夾。",
        "開啟 Keyfold，Menu Bar 會出現鍵盤圖示。",
        "到「系統設定 → 隱私權與安全性」開啟「{ui_a}」與「{ui_b}」，Keyfold 偵測到後會自動重新啟動。",
        "從 Menu Bar 選「{ui_c}」編輯片段，存檔後選「{ui_d}」。",
    ],
    "ime_title": "使用注音、倉頡等輸入法時，預設不展開",
    "ime_items": [
        "組字中的按鍵會被輸入法吃掉，回刪的字數對不上，所以預設停用。",
        "要用觸發詞時切到 ABC；可在鍵盤設定開啟用大寫鎖定鍵切換。",
    ],
    "config_h2": "片段寫在一份 YAML 設定檔",
    "config_p": "位置是 {keys}，第一次開啟時會建立範本。",
    "config_items": [
        {"term": "trigger", "sub": "觸發詞", "text": "建議以 ; 或 : 開頭，避免一般打字誤觸。"},
        {"term": "replace", "sub": "展開內容", "text": "可多行，也能插入今天的日期與時間。"},
        {"term": "apps", "sub": "依 App 調整", "text": "遠端桌面等 App 可停用，Electron 類 App 可拉長延遲。"},
    ],
    "privacy_title": "你打的字不會離開這台 Mac",
    "privacy_text": "Keyfold 不連網、沒有帳號與遙測；只在記憶體保留最近幾個字元比對觸發詞，不寫入檔案也不記錄。",
    "foot_links": [{"href": "#install", "text": "安裝步驟"}, {"href": "en/", "text": "English"}],
}

EN = {
    "lang": "en",
    "title": "Keyfold｜Text expander for macOS",
    "description": "Type a trigger in any app and Keyfold replaces it with your text. Works offline, collects nothing, English and Traditional Chinese UI.",
    "skip_text": "Skip to main content",
    "lang_chips": {"label": "Language", "links": [{"href": "../", "text": "繁體中文", "lang": "zh-Hant-TW"}]},
    "h1": "Type a short trigger, get the full text",
    "lead": "Type a trigger such as ;mail or ;sig in any app and Keyfold replaces it with your text. Everything runs on your Mac, offline.",
    "download": "Download",
    "install_btn": "Install",
    "icon_alt": "Keyfold app icon",
    "features_label": "Features",
    "features": [
        {"no": "01", "title": "Offline", "text": "No update checks, no telemetry, no network access."},
        {"no": "02", "title": "Skips password fields", "text": "Never pastes into a password field or another app."},
        {"no": "03", "title": "Two languages", "text": "Menus and messages follow your system language."},
        {"no": "04", "title": "Plain-text config", "text": "Snippets live in one YAML file; save and reload."},
    ],
    "examples_h2": "Type a trigger, get the text",
    "examples_p": "Expansion happens the moment you finish the trigger. No extra key needed.",
    "examples_label": "Expansion examples",
    "examples": [[";mail", "someone@example.com"], [";date", "2026-12-05"], [";now", "2026-12-05 14:30"]],
    "install_h2": "How to install",
    "install_p": "Requires macOS 13 or later, on Apple silicon or Intel. The installer is notarized by Apple and opens without warnings.",
    "steps": [
        "Download the DMG, open it and drag Keyfold to the Applications folder.",
        "Open Keyfold. A keyboard icon appears in the menu bar.",
        "In System Settings → Privacy & Security, turn on {ui_a} and {ui_b}. Keyfold restarts itself once it notices.",
        "From the menu bar, choose {ui_c} to edit snippets, save, then choose {ui_d}.",
    ],
    "ime_title": "Expansion is off while an input method is active",
    "ime_items": [
        "Input methods such as Zhuyin swallow keystrokes while composing, so backspace counts can't be trusted.",
        "Switch to ABC before typing a trigger; Caps Lock can be set to toggle ABC in Keyboard settings.",
    ],
    "config_h2": "Snippets live in one YAML file",
    "config_p": "It's at {keys}; a template is created the first time you open Keyfold.",
    "config_items": [
        {"term": "trigger", "sub": "What you type", "text": "Start with ; or : so normal typing never fires it."},
        {"term": "replace", "sub": "What you get", "text": "Can span lines and insert today's date and time."},
        {"term": "apps", "sub": "Per-app rules", "text": "Disable it in remote desktops; give Electron apps longer delays."},
    ],
    "privacy_title": "What you type never leaves your Mac",
    "privacy_text": "Keyfold works offline with no account or telemetry. It keeps only the last few characters in memory to match triggers, and never writes or logs them.",
    "foot_links": [{"href": "#install", "text": "How to install"}, {"href": "../", "text": "繁體中文"}],
}

UI = {
    ZH["lang"]: {"ui_a": "輔助使用", "ui_b": "輸入監控", "ui_c": "開啟設定檔", "ui_d": "重新載入設定"},
    EN["lang"]: {"ui_a": "Accessibility", "ui_b": "Input Monitoring", "ui_c": "Open Config File", "ui_d": "Reload Config"},
}

for t, root, out in [(ZH, "", SITE / "index.html"), (EN, "../", SITE / "en/index.html")]:
    names = {k: snip("B2:ui", text=v) for k, v in UI[t["lang"]].items()}
    t["steps"] = [s.format(**names) for s in t["steps"]]
    t["config_p"] = t["config_p"].replace("{keys}", snip("B2:keys", text="~/.config/keyfold/config.yaml"))
    t["ime_items"] = list(t["ime_items"])
    out.parent.mkdir(parents=True, exist_ok=True)
    html = page(t, root)
    out.write_text(html, encoding="utf-8")
    print("wrote", out)
