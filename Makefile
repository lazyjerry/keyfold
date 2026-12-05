# 簽章憑證；預設 Ad-hoc。保留 TCC 權限請指定固定憑證：
#   make app CODESIGN_IDENTITY="我的憑證名稱"
CODESIGN_IDENTITY ?= -
export CODESIGN_IDENTITY
# 公證用的 notarytool 設定檔名：make notarize NOTARY_PROFILE="設定檔名"
NOTARY_PROFILE ?=
export NOTARY_PROFILE

.PHONY: build test app notarize site deploy-site run check-offline clean

build:
	swift build

test:
	swift test

app:
	./scripts/build-app.sh

notarize:
	./scripts/notarize.sh

# 產生介紹頁並檢查（Jerry UI 元件庫）
site:
	python3 scripts/build-site.py site
	python3 $${JERRY_UI:-$$HOME/.ai-global/skills/build-jerry-cloudflare-page/scripts/jerry-ui.py} check site

# 發布介紹頁與公證過的 DMG：make deploy-site CLOUDFLARE_ACCOUNT_ID=<帳號 ID> [PAGES_DOMAIN=<自訂網域>]
deploy-site:
	./scripts/deploy-site.sh

run: app
	open build/Keyfold.app

check-offline:
	./scripts/check-no-network.sh

clean:
	rm -rf .build build
