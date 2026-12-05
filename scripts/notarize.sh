#!/bin/bash
# 把用 Developer ID 簽章的 .app 送交 Apple 公證、裝訂票證，產出可散佈的 zip 與 DMG 安裝檔。
# 公證過的 App 從網路下載後可直接開啟，不會被 Gatekeeper 擋下。
# DMG 內含 App 與「應用程式」資料夾捷徑，本身也經過簽章、公證與裝訂。
#
# 先決條件：
#   1. Apple Developer Program 會員，鑰匙圈裡有「Developer ID Application」憑證
#   2. 一次性存好公證用的憑證（App 專用密碼在 account.apple.com 產生）：
#        xcrun notarytool store-credentials <設定檔名> --apple-id <Apple ID> --team-id <Team ID>
#   3. 先打包：make app CODESIGN_IDENTITY="Developer ID Application: <名稱> (<Team ID>)"
#
# 環境變數：
#   NOTARY_PROFILE  store-credentials 時取的設定檔名（必填）
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Keyfold"
APP="build/${APP_NAME}.app"
: "${NOTARY_PROFILE:?請設定 NOTARY_PROFILE（xcrun notarytool store-credentials 時取的設定檔名）}"

if [ ! -d "${APP}" ]; then
	echo "✗ 找不到 ${APP}，先執行 make app CODESIGN_IDENTITY=\"Developer ID Application: …\""
	exit 1
fi
# 先存成變數再比對：pipefail 下接 grep -q，grep 提早結束會讓 codesign 收到 SIGPIPE，整條 pipeline 變成失敗。
signature="$(codesign -dvv "${APP}" 2>&1)"
if [[ "${signature}" != *"Authority=Developer ID Application"* ]]; then
	echo "✗ ${APP} 不是用 Developer ID Application 憑證簽章，Apple 不會公證"
	exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${APP}/Contents/Info.plist")"
SUBMIT_ZIP="build/${APP_NAME}-notarize.zip"
DIST_ZIP="build/${APP_NAME}-${VERSION}.zip"

DIST_DMG="build/${APP_NAME}-${VERSION}.dmg"
# DMG 用與 App 相同的 Developer ID 憑證簽章
IDENTITY="$(printf '%s\n' "${signature}" | sed -n 's/^Authority=\(Developer ID Application: .*\)$/\1/p')"

# 送交公證並等待結果；失敗時印出 notarytool 的輸出後結束。
notarize_file() {
	# 先收下輸出再判斷：set -e 下指派失敗會直接結束，看不到 notarytool 的錯誤訊息。
	local submit_status=0
	local result
	result="$(xcrun notarytool submit "$1" --keychain-profile "${NOTARY_PROFILE}" --wait 2>&1)" || submit_status=$?
	echo "${result}"
	# notarytool 在公證被拒（Invalid）時仍可能回傳 0，要看狀態
	if [ "${submit_status}" -ne 0 ] || [[ "${result}" != *"status: Accepted"* ]]; then
		echo "✗ 公證未通過。查看原因：xcrun notarytool log <上面的 id> --keychain-profile \"${NOTARY_PROFILE}\""
		exit 1
	fi
}

echo "==> 送交公證 App（需要連網，通常數分鐘）"
rm -f "${SUBMIT_ZIP}"
ditto -c -k --keepParent "${APP}" "${SUBMIT_ZIP}"
notarize_file "${SUBMIT_ZIP}"
rm -f "${SUBMIT_ZIP}"

echo "==> 裝訂公證票證"
xcrun stapler staple "${APP}"
xcrun stapler validate "${APP}"
spctl --assess --type execute --verbose "${APP}"

echo "==> 打包 ${DIST_ZIP}"
rm -f "${DIST_ZIP}"
ditto -c -k --keepParent "${APP}" "${DIST_ZIP}"

echo "==> 製作 ${DIST_DMG}"
STAGE="build/dmg-stage"
rm -rf "${STAGE}" "${DIST_DMG}"
mkdir -p "${STAGE}"
ditto "${APP}" "${STAGE}/${APP_NAME}.app"
ln -s /Applications "${STAGE}/Applications"
hdiutil create -volname "${APP_NAME}" -srcfolder "${STAGE}" -fs HFS+ -format UDZO -ov "${DIST_DMG}" > /dev/null
rm -rf "${STAGE}"
codesign --force --sign "${IDENTITY}" --timestamp "${DIST_DMG}"

echo "==> 送交公證 DMG"
notarize_file "${DIST_DMG}"
xcrun stapler staple "${DIST_DMG}"
xcrun stapler validate "${DIST_DMG}"
spctl --assess --type open --context context:primary-signature --verbose "${DIST_DMG}"

echo "==> 完成："
echo "    ${DIST_ZIP}"
echo "    ${DIST_DMG}（建議提供給使用者下載的安裝檔）"
shasum -a 256 "${DIST_ZIP}" "${DIST_DMG}"
