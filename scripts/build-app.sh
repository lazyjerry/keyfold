#!/bin/bash
# 編譯 release 版，打包成 .app Bundle 並簽章。
#
# 環境變數：
#   CODESIGN_IDENTITY  簽章用的憑證名稱；預設 "-"（Ad-hoc）。
#                      Ad-hoc 每次重新編譯都會讓輔助使用／輸入監控權限失效，
#                      要保留權限請指定固定憑證（自簽的 Code Signing 憑證即可）。
#                      要給別人安裝，指定「Developer ID Application: …」憑證，再執行 scripts/notarize.sh 公證。
#   BUNDLE_ID          Bundle Identifier；預設 local.keyfold。
#   VERSION            版本號；預設 0.1.0。
#   ARCHS              要編進執行檔的架構；預設 "arm64 x86_64"（Universal，Apple 晶片與 Intel 都能跑）。
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Keyfold"
IDENTITY="${CODESIGN_IDENTITY:--}"
BUNDLE_ID="${BUNDLE_ID:-local.keyfold}"
VERSION="${VERSION:-0.1.0}"
ARCH_ARGS=()
for arch in ${ARCHS:-arm64 x86_64}; do
	ARCH_ARGS+=(--arch "${arch}")
done
APP="build/${APP_NAME}.app"

# 這兩個值會寫進 sed 指令與 Info.plist，先確認格式，避免破壞或注入 plist。
if [[ ! "${BUNDLE_ID}" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*$ ]]; then
	echo "✗ BUNDLE_ID 只能含英數字、點與連字號：${BUNDLE_ID}" >&2
	exit 1
fi
if [[ ! "${VERSION}" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
	echo "✗ VERSION 須為 1 到 3 段數字，例如 1.2.3：${VERSION}" >&2
	exit 1
fi

echo "==> 編譯（release）"
swift build -c release "${ARCH_ARGS[@]}"
BIN_DIR="$(swift build -c release "${ARCH_ARGS[@]}" --show-bin-path)"

echo "==> 打包 ${APP}"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp "${BIN_DIR}/${APP_NAME}" "${APP}/Contents/MacOS/${APP_NAME}"
sed -e "s/__BUNDLE_ID__/${BUNDLE_ID}/g" -e "s/__VERSION__/${VERSION}/g" \
	Resources/Info.plist > "${APP}/Contents/Info.plist"
plutil -lint "${APP}/Contents/Info.plist" > /dev/null
for lproj in Resources/*.lproj; do
	cp -R "${lproj}" "${APP}/Contents/Resources/"
done

echo "==> 圖示"
ICONSET="build/AppIcon.iconset"
rm -rf "${ICONSET}"
mkdir -p "${ICONSET}"
for size in 16 32 128 256 512; do
	sips -z "${size}" "${size}" Resources/AppIcon.png --out "${ICONSET}/icon_${size}x${size}.png" > /dev/null
	sips -z $((size * 2)) $((size * 2)) Resources/AppIcon.png --out "${ICONSET}/icon_${size}x${size}@2x.png" > /dev/null
done
iconutil -c icns "${ICONSET}" -o "${APP}/Contents/Resources/AppIcon.icns"
rm -rf "${ICONSET}"

echo "==> 簽章（identity: ${IDENTITY}）"
# Hardened Runtime 一律開啟（含 Ad-hoc）：擋下 DYLD_INSERT_LIBRARIES 之類的注入，
# 避免別的程式借用本程式的輔助使用、輸入監控權限。
SIGN_ARGS=(--force --sign "${IDENTITY}" --identifier "${BUNDLE_ID}" --options runtime)
if [ "${IDENTITY}" != "-" ]; then
	# 公證要求安全時間戳
	SIGN_ARGS+=(--timestamp)
fi
codesign "${SIGN_ARGS[@]}" "${APP}"
codesign --verify --strict "${APP}"

echo "==> 完成：${APP}"
if [ "${IDENTITY}" = "-" ]; then
	echo "    目前是 Ad-hoc 簽章：重新編譯後需要重新授權輔助使用與輸入監控。"
fi
