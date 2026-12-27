# Toss — XcodeGen で Xcode プロジェクトを生成し、ビルドとテストを行う。
#
# Xcode 27 以降と XcodeGen（brew install xcodegen）が必要:
#
#   make generate     project.yml から Toss.xcodeproj を生成する
#   make build        生成 → 署名なしでビルド（CI と同じ経路）
#   make test         TossCore のテスト（swift test。アプリ不要、秒単位）
#   make test-app     アプリのテスト（TossTests）
#   make ci           CI と同じ 3 つ（build / test / test-app）+ check-version
#   make eval         読みの正答率（固定の入力セット。Apple Intelligence が要る）
#   make run          ビルドしたアプリを起動する（メニューバーに出る。Dock には出ない）
#   make build-sandbox App Store 版と同じサンドボックスでビルド（ad-hoc 署名、Bundle ID は .sandbox、別の DerivedData）
#   make run-sandbox  それを起動する（本番の Toss は先に終了する）
#   make open         生成して Xcode で開く
#   make version / check-version / check-tag / tag   版とタグ（scripts/version.sh。全リポジトリで同じ決まり）
#   make clean        生成物とビルドの残りを消す
#
#   配布（release.mk）
#     make archive / export / notarize / dmg / release
#
# Toss.xcodeproj は生成物で、コミットしない。設定は project.yml と Config/Base.xcconfig に書く。

PROJECT      := Toss.xcodeproj
SCHEME       := Toss
CORE_PACKAGE := Packages/TossCore
DERIVED      := build/DerivedData
APP          := $(DERIVED)/Build/Products/Debug/NotchPocket.app

XCODEBUILD := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' \
              -derivedDataPath $(DERIVED) CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY= -quiet

# ビルド番号はいまの時刻（1970 年からの分）。後から作ったほうが必ず大きいので、同じ版を出し直しても重ならない。
# 配るもの（archive）にだけ渡し、ふだんのビルドは Config/Base.xcconfig の 1 のまま
ifeq ($(origin BUILD_NUMBER), undefined)
BUILD_NUMBER := $(shell ./scripts/version.sh build-number)
endif

include release.mk
include appstore.mk

.PHONY: generate build test test-app ci run run-signed store-shots open clean version check-version check-tag tag eval build-sandbox run-sandbox snapshot test-store test-store-signed device-log

SANDBOX_DERIVED := build/DerivedData-sandbox
SANDBOX_APP     := $(SANDBOX_DERIVED)/Build/Products/Debug/NotchPocket.app

# App Store の画面（2880×1800、日本語と英語の 5 枚ずつ）。デモで起動して窓だけを撮り、見出しを付けて docs/appstore/screenshots に書く。
# 撮っている間はノッチとポケットが動くので、Mac を触らないこと
store-shots: build
	tools/storeshots/capture.sh ja
	tools/storeshots/capture.sh en
	python3 -I tools/storeshots/compose.py
	mkdir -p docs/appstore/screenshots/ja docs/appstore/screenshots/en
	cp build/shots/store/ja/*.png docs/appstore/screenshots/ja/
	cp build/shots/store/en/*.png docs/appstore/screenshots/en/

# Apple Development で署名して起動する。ad-hoc の署名はビルドのたびに変わり、鍵束が毎回「常に許可」を聞いてくる。
# 開発用の証明書で署名すると、一度許可すれば次のビルドからは聞かれない。証明書がある Mac だけ
SIGNED_DERIVED := build/DerivedData-signed
run-signed: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' -derivedDataPath $(SIGNED_DERIVED) -quiet \
	  CODE_SIGNING_ALLOWED=YES CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM=NL9ZXK2SGR CODE_SIGN_IDENTITY="Apple Development" -configuration Debug build
	-pkill -x NotchPocket; sleep 1
	open $(SIGNED_DERIVED)/Build/Products/Debug/NotchPocket.app

# Apple Development で署名して回す StoreKit のテスト。購入記録の読み直しまで確かめる（ad-hoc だと記録が読めない）。証明書がある Mac だけ
test-store-signed: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData-store \
	  CODE_SIGNING_ALLOWED=YES CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM=NL9ZXK2SGR CODE_SIGN_IDENTITY="Apple Development" -configuration Debug test \
	  -only-testing:TossTests/AppStorePurchasesTests 2>&1 | grep -E "^STORE|error:|TEST (SUCCEEDED|FAILED)"

# App Store 版の確かめ。サンドボックスで何が動かないかを手元で見る。本番のデータと Keychain には触らない（Bundle ID が別）。
build-sandbox: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' -derivedDataPath $(SANDBOX_DERIVED) -quiet \
	  -configuration Debug APP_BUNDLE_ID=com.iam74k4.NotchPocket.sandbox APP_ENTITLEMENTS=$(CURDIR)/Config/Toss-AppStore.entitlements \
	  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGNING_ALLOWED=YES ENABLE_DEBUG_DYLIB=NO \
	  SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG APPSTORE" build
	@# サービスメニューの名前を本番と分ける（同じ名前だと本番の Toss が起動して受け取ってしまう）。変えたら署名し直す
	@/usr/libexec/PlistBuddy -c "Set :NSServices:0:NSMenuItem:default Toss に投げる（サンドボックス）" $(SANDBOX_APP)/Contents/Info.plist
	@codesign --force --sign - --preserve-metadata=identifier,entitlements,flags,runtime $(SANDBOX_APP)
	@/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f $(SANDBOX_APP)
	@/System/Library/CoreServices/pbs -update
	@codesign -d --entitlements - $(SANDBOX_APP) 2>/dev/null | grep -q app-sandbox && echo "sandbox: on"

# ad-hoc 署名はビルドごとに変わり、試しのビルドの鍵束の項目が「許可しますか」で止まる。試しの鍵だけ消して始める（本番の鍵とは別の項目）
run-sandbox: build-sandbox
	-pkill -x NotchPocket
	-security delete-generic-password -s com.iam74k4.NotchPocket.sandbox -a pocket-key >/dev/null 2>&1
	open $(SANDBOX_APP)

# 読みの正答率。Apple Intelligence が使える Mac で、固定の入力セットを読ませて数える（1〜2 分）。
eval: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED) \
	  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY= -configuration Debug test -only-testing:TossTests/ReadingEvalTests -only-testing:TossTests/AskEvalTests 2>&1 | grep -E "^EVAL (kind|miss|ask [0-9]|en [0-9])|TEST (SUCCEEDED|FAILED)"

# ポケットを画像に描き出す（build/shots/snapshot-*.png）。画面を撮れないときの見た目の確認。
snapshot: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED) \
	  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY= -configuration Debug test -only-testing:TossTests/PocketSnapshotTests 2>&1 | grep -E "^SNAPSHOT|error:|TEST (SUCCEEDED|FAILED)"

# App Store 版の購入（手元の StoreKit）。StoreKit のテストは署名が要るので ad-hoc で署名し、別の DerivedData で回す。
test-store: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData-store \
	  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= -configuration Debug test \
	  -only-testing:TossTests/AppStorePurchasesTests 2>&1 | grep -E "^STORE|error:|TEST (SUCCEEDED|FAILED)"

# 実機での確かめの結果（docs/verify.md）。直近 1 時間のログから、動いた物だけを出す。
device-log:
	@/usr/bin/log show --last 1h --predicate 'subsystem == "com.iam74k4.NotchPocket" AND category == "device"' --style compact 2>/dev/null | grep -o 'check .*' | sort | uniq -c

generate:
	xcodegen generate --quiet

build: generate
	$(XCODEBUILD) -configuration Debug build

test:
	swift test --package-path $(CORE_PACKAGE)

# StoreKit の購入のテストは署名が要るので、ここでは飛ばす（make test-store で回す）
test-app: generate
	$(XCODEBUILD) -configuration Debug test -skip-testing:TossTests/AppStorePurchasesTests

version:
	@./scripts/version.sh show

check-version:
	@./scripts/version.sh files

# origin/main の先頭に版のタグを打つ。ふだんは auto-release.yml が main へのマージで打つ。check-tag は確かめるだけ。YES=1 で確認を省く
check-tag:
	@./scripts/version.sh check

tag:
	@./scripts/version.sh tag $(if $(filter 1 YES yes,$(YES)),--yes)

ci: build test test-app check-version

run: build
	open $(APP)

open: generate
	open $(PROJECT)

clean:
	rm -rf $(PROJECT) build $(CORE_PACKAGE)/.build
