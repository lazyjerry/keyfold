#!/bin/bash
# 確認本專案建置與執行都不需要連網：
#   1. Package.swift 沒有外部套件（建置時不會下載任何東西）
#   2. 原始碼沒有使用網路 API，也沒有寫死的網址
#   3. 已建置的執行檔沒有連結網路框架、沒有引用 socket 類符號
set -euo pipefail

cd "$(dirname "$0")/.."
failed=0

echo "==> 1. 外部套件"
if grep -nE '\.package\(|dependencies:[[:space:]]*\[[[:space:]]*\.' Package.swift; then
	echo "    ✗ Package.swift 宣告了外部套件"
	failed=1
else
	echo "    ✓ 沒有外部套件"
fi

echo "==> 2. 原始碼的網路 API 與網址"
PATTERN='URLSession|URLRequest|NSURLConnection|NWConnection|NWListener|NWBrowser|import Network|CFNetwork|CFSocket|CFStream|CFHTTP|WKWebView|getaddrinfo|https?://|[^a-zA-Z_]socket\('
if grep -rnE "${PATTERN}" Sources; then
	echo "    ✗ 原始碼出現網路相關用法"
	failed=1
else
	echo "    ✓ 沒有網路 API 或網址"
fi

echo "==> 3. 執行檔"
found_binary=0
for dir in build/Keyfold.app/Contents/MacOS \
	"$(swift build -c release --show-bin-path 2>/dev/null || true)" \
	"$(swift build --show-bin-path 2>/dev/null || true)"; do
	binary="${dir}/Keyfold"
	[ -f "${binary}" ] || continue
	found_binary=1
	if otool -L "${binary}" | grep -E 'Network\.framework|CFNetwork|WebKit'; then
		echo "    ✗ ${binary} 連結了網路框架"
		failed=1
	elif nm -u "${binary}" | grep -E '_nw_|NSURLSession|_CFSocket|_CFStream|_getaddrinfo$|_socket$|_connect$'; then
		echo "    ✗ ${binary} 引用了網路符號"
		failed=1
	else
		echo "    ✓ ${binary}"
	fi
done
if [ "${found_binary}" = 0 ]; then
	echo "    - 尚未建置，略過（先執行 make build 或 make app）"
fi

if [ "${failed}" = 0 ]; then
	echo "通過：沒有連網需求"
else
	echo "未通過"
	exit 1
fi
