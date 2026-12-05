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
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Keyfold"
PROJECT="${PAGES_PROJECT:-keyfold}"
DIST="build/site-dist"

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
# 固定檔名給頁面連結；另放一份帶版本號的，方便指名下載特定版本
cp "${DMG}" "${DIST}/downloads/${APP_NAME}.dmg"
cp "${DMG}" "${DIST}/downloads/${APP_NAME}-${VERSION}.dmg"

echo "==> 發布到 Cloudflare Pages 專案 ${PROJECT}"
if ! wrangler pages project list 2>/dev/null | grep -qw "${PROJECT}"; then
	wrangler pages project create "${PROJECT}" --production-branch main
fi
wrangler pages deploy "${DIST}" --project-name "${PROJECT}" --branch main --commit-dirty=true
