# 配布

App Store ではなく Developer ID で配る。流れは `make release` の 4 段。

1. `make archive` — Release を署名ありでアーカイブ。Developer ID Application の証明書がキーチェーンに要る。
2. `make export` — `Config/ExportOptions.plist`（method: developer-id）で `build/export/Toss.app` を書き出す。
3. `make notarize` — zip にして `xcrun notarytool submit --wait`、済んだら `stapler staple`。
   事前に 1 回: `xcrun notarytool store-credentials toss --apple-id … --team-id NL9ZXK2SGR --password <app-specific>`。
4. `make dmg` — `build/Toss-<版>.dmg`。

版は `Config/Base.xcconfig` の MARKETING_VERSION と `CHANGELOG.md` の先頭を揃える（`make check-version`）。

更新の配信（Sparkle）は未着手。入れるときは EdDSA の鍵と appcast の置き場所を決めてから。
