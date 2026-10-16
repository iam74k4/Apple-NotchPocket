# 配布

売り場は未決定（App Store か直販か、両方か）。2026-10-16 の時点で、直販の手順（下の 4 段）と、App Store 版のサンドボックスの確かめ（`make run-sandbox`）の両方を用意してある。

## App Store 版の確かめ（2026-10-16、実機）

`make run-sandbox` は App Store と同じサンドボックスで、Bundle ID を `.sandbox` に分けて ad-hoc 署名で起動する。本番のデータ、設定、鍵束の項目には触らない。
サービスメニューの名前も「Toss に投げる（サンドボックス）」に分ける（同じ名前だと本番の Toss が起動して受け取る）。

| 機能 | サンドボックスで | 確かめ方 |
|---|---|---|
| サービスで文を投げる | 動く | NSPerformService |
| サービスでファイルを投げる | 動く。元のファイルを読める | NSPerformService、build/ の外のファイル |
| 端末内の読み（Foundation Models） | 動く | ログ read kind=text ok=true |
| 画像の文字の読み取り（Vision） | 動く | ログ read kind=image extracted=true |
| JPG に、zip | 動く。隣には書けないので、ダウンロードに作る | sandbox のログ deny file-write-create、~/Downloads |
| ポケットの暗号化（鍵束） | 動く。試しのビルドは署名が毎回変わるので、試しの鍵を消してから起動する | make run-sandbox |
| 画面全体のマウスの監視、ドラッグの監視 | 取り付けは成功。届くかは未確認（画面がロック中だった） | ログ monitors installed global=true |
| マイクの緑（CoreAudio） | 既定の入力を読める | ログ mic default input status=0 |
| ウインドウを仕舞う（アクセシビリティ） | 未確認。許可は人がシステム設定で入れる | |
| リマインダーと予定 | 未確認（許可の確認が出るため） | entitlements に calendars |

App Store に出すなら残りは、StoreKit の試用（0 円の「14 日間の試用」と 1,800 円の解除）、ウインドウを仕舞う機能の扱い、Apple Distribution の証明書。

## 直販（Developer ID）

流れは `make release` の 4 段。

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
