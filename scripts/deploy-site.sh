#!/bin/bash
# 把介紹頁與公證過的 DMG 發布到 Cloudflare Pages。
#
# 只發布已公證、已裝訂票證的 DMG：未公證的安裝檔下載後會被 Gatekeeper 擋下並顯示警告。
#
# 先決條件：
#   1. make notarize 產出 build/Keyfold-<版本>.dmg
#   2. wrangler 已登入（wrangler login）
#
# 環境變數：
#   CLOUDFLARE_ACCOUNT_ID  帳號有多個時必填（wrangler whoami 查得到）
#   PAGES_PROJECT          Cloudflare Pages 專案名稱；預設 keyfold，不存在時自動建立
#   PAGES_DOMAIN           自訂網域，例如 keyfold.example.com；有設時自動加到專案（網域須在同一個帳號）
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Keyfold"
PROJECT="${PAGES_PROJECT:-keyfold}"
DOMAIN="${PAGES_DOMAIN:-}"
DIST="build/site-dist"

# 網域會放進 API 的 JSON 與網址，先確認格式
if [ -n "${DOMAIN}" ]; then
	if [[ ! "${DOMAIN}" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]]; then
		echo "✗ PAGES_DOMAIN 格式不對：${DOMAIN}" >&2
		exit 1
	fi
	: "${CLOUDFLARE_ACCOUNT_ID:?設定 PAGES_DOMAIN 時需要 CLOUDFLARE_ACCOUNT_ID}"
fi

if [ ! -f build/${APP_NAME}.app/Contents/Info.plist ]; then
	echo "✗ 找不到 build/${APP_NAME}.app，先執行 make app 與 make notarize" >&2
	exit 1
fi
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "build/${APP_NAME}.app/Contents/Info.plist")"
DMG="build/${APP_NAME}-${VERSION}.dmg"

echo "==> 確認 ${DMG} 已公證"
if [ ! -f "${DMG}" ]; then
	echo "✗ 找不到 ${DMG}，先執行 make notarize NOTARY_PROFILE=<設定檔名>" >&2
	exit 1
fi
xcrun stapler validate "${DMG}"
spctl --assess --type open --context context:primary-signature --verbose "${DMG}"

echo "==> 組合發布內容 ${DIST}"
rm -rf "${DIST}"
mkdir -p "${DIST}/downloads"
cp -R site/. "${DIST}/"
# 安裝腳本放在網站根目錄，給「透過 AI 安裝」的提示詞與手動安裝下載
cp scripts/install.sh "${DIST}/install.sh"
# 固定檔名給頁面連結；另放一份帶版本號的，方便指名下載特定版本
cp "${DMG}" "${DIST}/downloads/${APP_NAME}.dmg"
cp "${DMG}" "${DIST}/downloads/${APP_NAME}-${VERSION}.dmg"

echo "==> 發布到 Cloudflare Pages 專案 ${PROJECT}"
if ! wrangler pages project list 2>/dev/null | grep -qw "${PROJECT}"; then
	# wrangler 4.15x 起預設把 pages 指令轉給「併入 Workers 的新版 Pages」，在沒有 Worker 設定的目錄會失敗。
	# --force 直接建立傳統 Pages 專案；只有建立時需要，之後的指令會直接對該專案執行。
	wrangler pages project create "${PROJECT}" --production-branch main --force
fi
wrangler pages deploy "${DIST}" --project-name "${PROJECT}" --branch main --commit-dirty=true

if [ -n "${DOMAIN}" ]; then
	echo "==> 自訂網域 ${DOMAIN}"
	# wrangler 沒有 Pages 自訂網域的指令，改用 API；token 只放在請求標頭，不印出來
	api="https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/pages/projects/${PROJECT}/domains"
	token="$(wrangler auth token 2>/dev/null | tail -1)"
	existing="$(curl -fsS -H "Authorization: Bearer ${token}" "${api}")"
	if ! printf '%s' "${existing}" | python3 -c 'import json,sys; sys.exit(0 if sys.argv[1] in [d["name"] for d in json.load(sys.stdin)["result"]] else 1)' "${DOMAIN}"; then
		curl -fsS -X POST -H "Authorization: Bearer ${token}" -H "Content-Type: application/json" \
			--data "{\"name\":\"${DOMAIN}\"}" "${api}" > /dev/null
		echo "    已加入"
	fi
	curl -fsS -H "Authorization: Bearer ${token}" "${api}/${DOMAIN}" \
		| python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]; print("    狀態：", d["status"], "／驗證：", (d.get("validation_data") or {}).get("status"))'
fi
