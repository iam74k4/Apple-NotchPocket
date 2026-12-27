# 配布

売り場は未決定（App Store か直販か、両方か）。2026-10-16 の時点で、直販の手順（下の 4 段）と、App Store 版のサンドボックスの確かめ（`make run-sandbox`）の両方を用意してある。

## あなたが押すこと（売り場を決めたあと）

私（Claude）では進められない手順。上から順に。

**App Store に出す場合**
1. ~~Xcode の「Manage Certificates」で Apple Distribution と Mac Installer Distribution を作る~~ 済み（2026-10-17。3 つの証明書がキーチェーンにある）。
2. **Xcode → Settings → Accounts に Apple ID を追加する。** `make export-appstore` が「No Accounts」で止まっている。サインインすれば、App ID の登録と
   プロビジョニングプロファイルの作成は xcodebuild が自動でする。代わりに App Store Connect の API キー（.p8）を `~/.appstoreconnect/private_keys/` に置いてもよい。
3. App Store Connect で新規 App を作る（Bundle ID `com.iam74k4.NotchPocket`、SKU は自由）。
3b. 共有メニューの拡張（`com.iam74k4.NotchPocket.Share`）も同じアプリに入る。自動の署名なら App ID とプロファイルは Xcode が作る。
4. App 内課金を 2 つ作る: `com.iam74k4.NotchPocket.trial`（非消耗型、0 円、表示名「14 日間の試用」）と `com.iam74k4.NotchPocket.full`（非消耗型、1,800 円、「NotchPocket」）。
5. 文面は docs/appstore/metadata.md を貼る。プライバシーは「データを収集しない」。
6. プライバシーポリシーとサポートの URL を公開する（docs/site/privacy.html を置ける公開の場所）。
7. 2 まで済んだら私に伝えてください。`make export-appstore` で pkg を作り、API キーがあれば `make validate-appstore` / `make upload-appstore` で送ります。

手元の StoreKit で分かったこと: 0 円の試用の購入は記録に残らない（id 0、一覧に出ない）。本物の App Store で残るかは未確認。
残らなくても試用が始まるよう、受け取った日をこの Mac に控えて、記録と早いほうから数える。解除（1,800 円）の記録は読める（`make test-store-signed`）。

アーカイブ（`make archive-appstore`）は通っている: サンドボックスの entitlements、購入（APPSTORE）入り、Release、署名は Apple Development。
pkg への署名し直し（Apple Distribution + Mac Installer Distribution）は、プロビジョニングプロファイルが要るので 2 のあと。

**直販の場合**
1. Xcode → Settings → Accounts → Manage Certificates で **Developer ID Application** を作る。
2. `xcrun notarytool store-credentials toss --apple-id … --team-id NL9ZXK2SGR --password <App 用パスワード>` を 1 回。
3. 決済の会社（Lemon Squeezy、Paddle、Gumroad など）を選んでアカウントを作る。
4. 私に伝えてください。`make release` で公証済みの dmg、買ったら鍵が届く流れ、Sparkle を入れます。

## App Store 版の確かめ（2026-10-16、実機）

`make run-sandbox` は App Store と同じサンドボックスで、Bundle ID を `.sandbox` に分けて ad-hoc 署名で起動する。本番のデータ、設定、鍵束の項目には触らない。
サービスメニューの名前も「NotchPocket に投げる（サンドボックス）」に分ける（同じ名前だと本番の NotchPocket が起動して受け取る）。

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

develop を main へマージすると版のタグが打たれるので、そのコミットで `make release`。タグの無いコミットでは止まる。流れは 4 段。

1. `make archive` — Release を署名ありでアーカイブ。Developer ID Application の証明書がキーチェーンに要る。
2. `make export` — `Config/ExportOptions.plist`（method: developer-id）で `build/export/NotchPocket.app` を書き出す。
3. `make notarize` — zip にして `xcrun notarytool submit --wait`、済んだら `stapler staple`。
   事前に 1 回: `xcrun notarytool store-credentials toss --apple-id … --team-id NL9ZXK2SGR --password <app-specific>`。
4. `make dmg` — `build/NotchPocket-<版>.dmg`。

## 版・タグ・ビルド番号（全リポジトリ共通）

- 版は `Config/Base.xcconfig` の MARKETING_VERSION と `CHANGELOG.md` の先頭を揃える（`make check-version`）。審査や公開に出すときだけ上げる
- 出すときは、develop を main へマージする（Create a merge commit）。`auto-release.yml` が `vX.Y.Z` を 1 回だけ打つ。連番だけ。打ち直さない、動かさない
- develop を通さずに main へ入れた直しは、`make check-tag` で確かめ、`make tag` で打つ
- タグを打ったコミットからビルドして出す。TestFlight で試すだけなら、版もタグも変えない
- ビルド番号はいまの時刻（1970 年からの分）から自動で付く。同じ版を出し直しても重ならない
- 出したら、配信を待たずに版を次へ上げる。世に出たら、そのタグに GitHub Release を作る
- リジェクトされて直すときは、版を 1 つ上げて新しいタグで出し直す

守るのは `scripts/version.sh`（全リポジトリで同じ中身。原本は Tool-AgentConfig の `templates/version.sh`）。設定は `scripts/version.conf`。

## 鍵の発行

鍵は Ed25519 の署名で、アプリに埋めた公開鍵（`Toss/App/LicensePublicKey.swift`）で確かめる。検証は端末の中だけで、何も送らない。

```bash
swift tools/license/toss-license.swift gen           # 最初の 1 回。秘密鍵を ~/.config/toss/license-signing.key に（リポジトリに入れない）
swift tools/license/toss-license.swift sign "名前"   # 買った人に渡す 1 行（TOSS1.…）
swift tools/license/toss-license.swift verify <鍵>   # 手元で確かめる
```

秘密鍵をなくすと新しい鍵を発行できなくなる。バックアップを別の場所に。公開鍵を変えると、配った鍵がすべて無効になる。

試用は 14 日。開始日は UserDefaults と `~/Library/Application Support/NotchPocket/.trial` の早いほう。終わると読まなくなるが、投げることとポケットは使える。

更新の配信（Sparkle）は未着手。入れるときは EdDSA の鍵と appcast の置き場所を決めてから。
