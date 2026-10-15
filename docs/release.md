# 配布

App Store ではなく Developer ID で配る。流れは `make release` の 4 段。

1. `make archive` — Release を署名ありでアーカイブ。Developer ID Application の証明書がキーチェーンに要る。
2. `make export` — `Config/ExportOptions.plist`（method: developer-id）で `build/export/Toss.app` を書き出す。
3. `make notarize` — zip にして `xcrun notarytool submit --wait`、済んだら `stapler staple`。
   事前に 1 回: `xcrun notarytool store-credentials toss --apple-id … --team-id NL9ZXK2SGR --password <app-specific>`。
4. `make dmg` — `build/Toss-<版>.dmg`。

版は `Config/Base.xcconfig` の MARKETING_VERSION と `CHANGELOG.md` の先頭を揃える（`make check-version`）。

## 鍵の発行

鍵は Ed25519 の署名で、アプリに埋めた公開鍵（`Toss/App/LicensePublicKey.swift`）で確かめる。検証は端末の中だけで、何も送らない。

```bash
swift tools/license/toss-license.swift gen           # 最初の 1 回。秘密鍵を ~/.config/toss/license-signing.key に（リポジトリに入れない）
swift tools/license/toss-license.swift sign "名前"   # 買った人に渡す 1 行（TOSS1.…）
swift tools/license/toss-license.swift verify <鍵>   # 手元で確かめる
```

秘密鍵をなくすと新しい鍵を発行できなくなる。バックアップを別の場所に。公開鍵を変えると、配った鍵がすべて無効になる。

試用は 14 日。開始日は UserDefaults と `~/Library/Application Support/Toss/.trial` の早いほう。終わると読まなくなるが、投げることとポケットは使える。

更新の配信（Sparkle）は未着手。入れるときは EdDSA の鍵と appcast の置き場所を決めてから。
