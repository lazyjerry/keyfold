#!/bin/bash
# 下載並安裝 Keyfold：取得已公證的 DMG，驗證 Apple 公證後複製到「應用程式」並開啟。
# 重跑即更新到最新版；設定檔（~/.config/keyfold/）與已授予的權限都會保留。
#
# 需求：macOS 13 以上（Apple 晶片或 Intel）。只用系統內建的 curl、hdiutil、spctl、ditto。
#
# 用法：bash install.sh [--yes]
#   --yes  Keyfold 正在執行時直接結束它再更新；沒加時會詢問，無法詢問（非互動）就停下來。
#
# 環境變數：
#   KEYFOLD_DMG_URL  DMG 下載網址；預設 https://keyfold.jlab-app.cloud/downloads/Keyfold.dmg
set -euo pipefail

DMG_URL="${KEYFOLD_DMG_URL:-https://keyfold.jlab-app.cloud/downloads/Keyfold.dmg}"
BUNDLE_ID="local.keyfold"
DEST="/Applications/Keyfold.app"
ASSUME_YES=0
[ "${1:-}" = "--yes" ] && ASSUME_YES=1

echo "==> 檢查系統"
major="$(sw_vers -productVersion | cut -d. -f1)"
if [ "${major}" -lt 13 ]; then
	echo "✗ 需要 macOS 13 以上，這台是 $(sw_vers -productVersion)" >&2
	exit 1
fi

work="$(mktemp -d)"
mounted=""
cleanup() {
	[ -n "${mounted}" ] && hdiutil detach "${mounted}" -quiet || true
	rm -rf "${work}"
}
trap cleanup EXIT

echo "==> 下載 ${DMG_URL}"
curl -fL --progress-bar -o "${work}/Keyfold.dmg" "${DMG_URL}"

echo "==> 確認 DMG 經 Apple 公證"
# 先存成變數再比對：pipefail 下接 grep -q 會因 SIGPIPE 誤判失敗
assessment="$(spctl --assess --type open --context context:primary-signature -vv "${work}/Keyfold.dmg" 2>&1)" || {
	echo "${assessment}" >&2
	echo "✗ DMG 沒有通過 Gatekeeper 檢查，不安裝" >&2
	exit 1
}
if [[ "${assessment}" != *"source=Notarized Developer ID"* ]]; then
	echo "${assessment}" >&2
	echo "✗ DMG 不是經 Apple 公證的版本，不安裝" >&2
	exit 1
fi

hdiutil attach -nobrowse -readonly -quiet -mountpoint "${work}/mnt" "${work}/Keyfold.dmg"
mounted="${work}/mnt"
app="${mounted}/Keyfold.app"
assessment="$(spctl --assess --type execute -vv "${app}" 2>&1)" || {
	echo "${assessment}" >&2
	echo "✗ DMG 裡的 App 沒有通過 Gatekeeper 檢查，不安裝" >&2
	exit 1
}
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${app}/Contents/Info.plist")"
echo "    Keyfold ${version}：已公證"

if pgrep -x Keyfold > /dev/null; then
	if [ "${ASSUME_YES}" -ne 1 ]; then
		if [ ! -t 0 ]; then
			echo "✗ Keyfold 正在執行。確認可以結束它之後，加上 --yes 重跑" >&2
			exit 1
		fi
		read -r -p "Keyfold 正在執行，要結束它並更新嗎？[y/N] " answer
		[[ "${answer}" =~ ^[Yy]$ ]] || { echo "已取消，沒有變更"; exit 1; }
	fi
	echo "==> 結束執行中的 Keyfold"
	osascript -e 'quit app "Keyfold"'
	for _ in $(seq 1 25); do pgrep -x Keyfold > /dev/null || break; sleep 0.2; done
	if pgrep -x Keyfold > /dev/null; then
		echo "✗ Keyfold 沒有結束，請從 Menu Bar 選「結束」後重跑" >&2
		exit 1
	fi
fi

if [ -e "${DEST}" ]; then
	# 只覆蓋 Keyfold 本身，避免誤刪同名的其他 App
	existing="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${DEST}/Contents/Info.plist" 2>/dev/null || true)"
	if [ "${existing}" != "${BUNDLE_ID}" ]; then
		echo "✗ ${DEST} 已存在但不是 Keyfold（${existing:-讀不到 Bundle ID}），不覆蓋" >&2
		exit 1
	fi
	echo "==> 移除舊版"
	rm -rf "${DEST}"
fi

echo "==> 安裝到 ${DEST}"
ditto "${app}" "${DEST}"
hdiutil detach "${mounted}" -quiet
mounted=""

echo "==> 開啟 Keyfold"
open "${DEST}"

cat <<EOF
==> 完成：Keyfold ${version}
    第一次安裝時，請到「系統設定 → 隱私權與安全性」開啟「輔助使用」與「輸入監控」，
    Keyfold 偵測到後會自動重新啟動。設定檔在 ~/.config/keyfold/config.yaml。
EOF
