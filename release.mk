# Toss — Developer ID での配布（App Store は使わない）。
#
#   make archive       署名ありで Release をアーカイブする（Developer ID Application の証明書が要る）
#   make export        アーカイブから Toss.app を書き出す（Config/ExportOptions.plist）
#   make notarize      書き出した app を zip にして notarytool に送り、公証が済んだら staple する
#   make dmg           配布用の dmg を作る（公証済みの app から）
#   make release       archive → export → notarize → dmg（版のタグを打ったコミットからだけ）
#
# notarytool は App Store Connect の API キーを使う。手元の鍵は Config/Secrets.xcconfig ではなく、
# notarytool のキーチェーンプロファイル（xcrun notarytool store-credentials toss）に置く。

ARCHIVE   := build/NotchPocket.xcarchive
EXPORT    := build/export
APP_OUT   := $(EXPORT)/NotchPocket.app
ZIP       := build/NotchPocket.zip
DMG       := build/NotchPocket-$(shell ./scripts/version.sh show).dmg
PROFILE   ?= toss

.PHONY: archive export notarize dmg release check-at-tag

archive: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Release -destination 'generic/platform=macOS' \
	  -archivePath $(ARCHIVE) -derivedDataPath $(DERIVED) archive \
	  CURRENT_PROJECT_VERSION=$(BUILD_NUMBER) -quiet

export: archive
	rm -rf $(EXPORT)
	xcodebuild -exportArchive -archivePath $(ARCHIVE) -exportOptionsPlist Config/ExportOptions.plist -exportPath $(EXPORT) -quiet

notarize: export
	rm -f $(ZIP)
	ditto -c -k --keepParent $(APP_OUT) $(ZIP)
	xcrun notarytool submit $(ZIP) --keychain-profile $(PROFILE) --wait
	xcrun stapler staple $(APP_OUT)
	spctl -a -vv -t exec $(APP_OUT)

dmg:
	rm -f $(DMG)
	hdiutil create -volname NotchPocket -srcfolder $(APP_OUT) -ov -format UDZO $(DMG)
	@echo "wrote $(DMG)"

# 世に出るものは、版のタグ（make tag）を打ったコミットから作る。後から同じものをたどれるように
check-at-tag:
	@./scripts/version.sh at-tag

release: check-at-tag notarize dmg
