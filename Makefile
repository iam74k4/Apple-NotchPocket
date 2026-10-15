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
#   make open         生成して Xcode で開く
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
APP          := $(DERIVED)/Build/Products/Debug/Toss.app

XCODEBUILD := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' \
              -derivedDataPath $(DERIVED) CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY= -quiet

include release.mk

.PHONY: generate build test test-app ci run open clean check-version eval

# 読みの正答率。Apple Intelligence が使える Mac で、固定の入力セットを読ませて数える（1〜2 分）。
eval: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED) \
	  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY= -configuration Debug test -only-testing:TossTests/ReadingEvalTests 2>&1 | grep -E "^EVAL|TEST (SUCCEEDED|FAILED)"

generate:
	xcodegen generate --quiet

build: generate
	$(XCODEBUILD) -configuration Debug build

test:
	swift test --package-path $(CORE_PACKAGE)

test-app: generate
	$(XCODEBUILD) -configuration Debug test

check-version:
	@v=$$(sed -n 's/^MARKETING_VERSION = \(.*\)$$/\1/p' Config/Base.xcconfig); \
	c=$$(sed -n 's/^## \[\([0-9.]*\)\].*/\1/p' CHANGELOG.md | head -1); \
	if [ "$$v" != "$$c" ]; then echo "MARKETING_VERSION ($$v) と CHANGELOG.md ($$c) が違う"; exit 1; fi; echo "version $$v ok"

ci: build test test-app check-version

run: build
	open $(APP)

open: generate
	open $(PROJECT)

clean:
	rm -rf $(PROJECT) build $(CORE_PACKAGE)/.build
