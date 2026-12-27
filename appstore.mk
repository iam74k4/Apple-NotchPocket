# Toss — App Store での配布。
#
#   make archive-appstore   サンドボックス + APPSTORE（StoreKit の購入）で Release をアーカイブする。署名は自動（Apple Development）
#   make export-appstore    アーカイブから App Store 用の pkg を書き出す（Apple Distribution と Mac Installer Distribution で署名し直す）
#   make validate-appstore  pkg を App Store Connect に送らずに検証する（App Store Connect に App の記録が要る）
#   make upload-appstore    pkg を App Store Connect に送る（同上）
#
# 初めての Mac では -allowProvisioningUpdates が App ID の登録とプロビジョニングプロファイルの作成をする（Xcode にサインインした Apple ID が要る）。

ARCHIVE_AS := build/NotchPocket-AppStore.xcarchive
EXPORT_AS  := build/export-appstore
PKG_AS     := $(EXPORT_AS)/NotchPocket.pkg

.PHONY: archive-appstore export-appstore validate-appstore upload-appstore

archive-appstore: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Release -destination 'generic/platform=macOS' \
	  -archivePath $(ARCHIVE_AS) -derivedDataPath build/DerivedData-appstore -allowProvisioningUpdates archive \
	  APP_ENTITLEMENTS=$(CURDIR)/Config/Toss-AppStore.entitlements \
	  SWIFT_ACTIVE_COMPILATION_CONDITIONS=APPSTORE CURRENT_PROJECT_VERSION=$(BUILD_NUMBER) -quiet
	@codesign -d --entitlements - $(ARCHIVE_AS)/Products/Applications/NotchPocket.app 2>/dev/null | grep -q app-sandbox && echo "archive: sandbox on"

export-appstore: archive-appstore
	rm -rf $(EXPORT_AS)
	xcodebuild -exportArchive -archivePath $(ARCHIVE_AS) -exportOptionsPlist Config/ExportOptions-AppStore.plist \
	  -exportPath $(EXPORT_AS) -allowProvisioningUpdates
	@ls -la $(EXPORT_AS)
	@./scripts/version.sh at-tag || echo "TestFlight で試すだけなら、このまま送ってよい。審査に出すものは、main へマージした後に作り直す"

validate-appstore:
	xcrun altool --validate-app -f $(PKG_AS) -t macos --apiKey $(ASC_KEY_ID) --apiIssuer $(ASC_ISSUER_ID) 2>&1 | tail -5

upload-appstore:
	xcrun altool --upload-app -f $(PKG_AS) -t macos --apiKey $(ASC_KEY_ID) --apiIssuer $(ASC_ISSUER_ID) 2>&1 | tail -5
