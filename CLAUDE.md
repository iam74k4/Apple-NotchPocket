# Apple-NotchPocket

macOS のノッチを「的」にするアプリ「Toss」。投げれば受け取り、押せば開き、行き先を押せば実行する。
投げた物は Apple Intelligence（端末内の Foundation Models）が読み、行き先を並べ、下書きを返す。外には出さない。

## 現在の到達点
- 骨組み（0.1.0）。ノッチの上に開かないパネルを出し、ファイルとテキストを投げると呑み込み、縁が白く一閃する。
  ポケット、ノッチのクリックと ⌃⌥Space で開閉、スラムの判定、行き先 8 つ（コピー、AirDrop、JPG に、リサイズ、zip、
  Finder で表示、消す。翻訳は 1.1）、Foundation Models で読む（対応機のみ。実機で確認済み）、住人ノム（放置で覗く）。
- 初回の 30 秒（案内 1 枚、最初の 1 回だけポケットが自動で開く）、ドラッグを始めた瞬間に的が光る（ドラッグ用
  ペーストボードの changeCount）、ポケットの保存を Keychain の鍵で封（pocket.bin、旧 pocket.json は取り込み）。
- 手触り: ドラッグ像の吸い込み、口が開く、呑み込みの 2 拍の触覚と音、数字の弾み、ポケットの弾む登場、クリックの押し込み。
- ウインドウを仕舞う（1.1 の予定を前倒し）: タイトルバーごとノッチへ投げると最小化され、左の翼にアプリのアイコン（押すと戻す、右クリックで戻す・閉じる、+N で全部戻す）。ポケットには出さない。
  クリック・戻す・⌃⌥⇧Space で元の位置へ。アクセシビリティの許可はここで初めて求める。終了時は全部戻す。
- 二本指: ノッチの上で下へ引くとポケット、上へ払うと閉じる。↑↓ Enter ⌫ でカード内を操作。
- マイク使用中の緑（CoreAudio）、翻訳（Translation framework）、ピン留めと過去、設定の即時反映、ログイン時に起動、
  アプリとメニューバーのアイコン、ノムの表情 7 つ（びっくり、もぐもぐ、考える、うれしい、眠い、寝る、目を回す）。
- Intelligence を主役に（10/16）: 見出し（要点）、事実のチップ 3 つまで、文書の 1 文の要約、期限、リマインダーと予定（EventKit）、
  依頼には返事の下書き、「ポケットに聞く」（直近 6 件を文脈に、端末内で答える。文字が流れ込む）。PDF と文書は中身を読み、画像は OCR。
- ポケットの UI（10/17 作り直し。仕様は docs/design/10-redesign-spec.json）: 上から 知らせ 1 本 →「やること N」→「投げた物 N」→「過去 N 件 ›」→ 答え → 聞く欄 → 知らせの行（取り消す）。見出しの帯と足の帯は無い。
  1 物 2 行 1 ボタン: [○ 済みにする（やることだけ）] 見出し 1 行 / Glance.line の 1 行 [主ボタン] […]。主ボタンは NextActions.primary（行・Enter・メニューで同じ）。
  青緑は選んでいる行の主ボタンだけ。… と右クリックはネイティブのメニュー（Destinations.menu の 3 群）。メニューを開いている間は閉じない（CardPanel）。
  キーは CardPanel.sendEvent で配る前に取る: ↑↓ Enter ⌫ ⌘Z Tab ⌘, Esc。開いたときは聞く欄にフォーカスを置かない。行がやること⇄投げた物を移るので並びは VStack（LazyVStack は古い見た目が残る）。
  ノッチの翼は、右に「やること」の数 1 つだけ（読み終えて増えたときだけ弾む、0 になったら白く一閃）、左に仕舞ったウインドウか tray。
- 共有メニュー: Share/（app-extension NotchPocketShare）。文とリンクを notchpocket://add で本体に渡す。拡張はサンドボックス必須で、署名しないと pluginkit に載らない。
  試すときは ad-hoc で署名したビルドの .appex を `pluginkit -a` で登録し、`pluginkit -e use` で一時的にオンにして、NSSharingService から渡す（終わったら `pluginkit -e default`）。
- 開発用: notchpocket://add?path=… / text=… / pocket?toggle / act?dest=… / stash?window=… / ask?q=…（toss:// も受けるが、古い Toss.app が残っていると開いてしまうので notchpocket:// を使う）。
  TOSS_SHARE=1 で起動すると画面を撮れる。TOSS_DEMO=1 で見本のポケット（一時フォルダ、鍵束に触らない）。撮るときは `screencapture -o -l <ウインドウ番号>`。
- 10/16 後半: ホットキーの変更（設定で記録）、叩く速さの較正（3 回叩く）、使い方の記録（投げた、押した、聞いた、叩いた。今日と 7 日）、
  投げながら選ぶ（ドラッグ中にノッチの上で 0.4 秒止まると行き先の扇。notchpocket://fan で見られる）。
- 読みの計測: `make eval`（TossTests/ReadingEvalTests、固定 32 件）。10/16 時点で種類 30/32、下書き 29/32、期限 9/9、事実 5/6。
  読みは 2 段（構造の読み → 依頼だけ返事の下書き）。事実は入力にある言葉だけ残し、年は今年に寄せ、URL と画像は種類を固定、頼みの言葉がなければ依頼にしない。
- 10/16 深夜: 投げる口を 2 つ足した。右クリック →「サービス」→「NotchPocket に投げる」（project.yml の NSServices、ServiceProvider.tossToNotch。
  `NSPerformService("NotchPocket に投げる", pb)` で試せる）と ⌃⌥T（コピーした物。changeCount で二度投げない。notchpocket://clip）。
  コピーした文が URL だけならリンク（Item.urlInText）。
- DateResolver（TossCore）: 日本語の相対日付を決定的に解く。文はこちらが勝ち、長い文書はモデルが期限を出さなかった短い依頼だけ穴埋め。期限 8/9 → 9/9。
- 鍵と試用: LicenseVerifier（Ed25519、TOSS1.<payload>.<sig>、公開鍵は Toss/App/LicensePublicKey.swift）、Trial（14 日、UserDefaults と
  Application Support/Toss/.trial の早いほう）。LicenseManager.shared が状態。試用が終わると understand と ask を止め、ポケットの上に知らせ。
  発行は `swift tools/license/toss-license.swift sign "名前"`（秘密鍵は ~/.config/toss/license-signing.key。リポジトリに入れない）。
- ランディング: docs/site/index.html（実機のスクリーンショット）。アーティファクト「Toss ランディング」。
- 売り場は未決定。ユーザーは App Store を想定していた（10/16）。推奨は App Store を主に。`make run-sandbox` でサンドボックス版を確かめられる
  （Bundle ID .sandbox、サービス名も分ける、試しの鍵を消して起動）。結果の表は docs/release.md。
- ファイルは Item.bookmark で覚える（FileAccess.prepare が使う直前に解き、サンドボックスでは許可を開く）。書き出しは FileAccess.write（隣、だめならダウンロード、上書きしない）。
- 読み: お金は AmountResolver、日付は DateResolver（どちらも TossCore、規則で決定的）。モデルの日付は DateResolver.isMentioned で文にある日だけ採る。
  計測は固定 50 件（make eval、EVAL trace: で落とした下書きと理由が出る）。10/16 午後: 種類 50/50、下書き 47/47、期限 18/18、事実 11/11。
  下書きは揺れる（同じ版で 44〜47）。英語の入力は英語で返す。下書きの最後の手は holdingReply（何も約束しない返事）。
- 聞く: AskContext（TossCore）が質問に関係する順に最大 5 件を約 2,200 字で渡す。Asker は greedy。計測は TossTests/AskEvalTests（13 問、13/13）。
- PocketStore は開けない保存を pocket.unreadable-*.bin に残し、開ける鍵で起動したら取り込む。KeychainCipher は読めないときに新しい鍵を作らない。
- 電池: repeatForever は、その間だけ存在する部品の中に閉じ込める（値が戻っても止まらないため）。待機中の CPU は ps で 0% を確かめる。
- 英語: 文言は Toss/Resources/Localizable.xcstrings（元は日本語）。足すときは `xcodebuild -exportLocalizations -exportLanguage en` で書き出し、
  訳を入れて `-importLocalizations`。保存された日本語（種類、行き先、事実のラベル）は Wording.local でカタログを引く（動的な言葉は手で足す）。
  読みの言葉は FoundationModelsUnderstander.Language（表示の言語）。英語の計測は ReadingEvalTests.testEnglishReading。英語の画面の絵は
  `xcodebuild test -testLanguage en -only-testing:TossTests/PocketSnapshotTests`。
- 購入: 直販は鍵（LicenseVerifier）、App Store 版（SWIFT_ACTIVE_COMPILATION_CONDITIONS に APPSTORE、make build-sandbox が付ける）は
  AppStorePurchases（StoreKit 2、試用 com.iam74k4.NotchPocket.trial 0 円、解除 com.iam74k4.NotchPocket.full 1,800 円）。状態は StoreState.compute。
  `make test-store` は ad-hoc 署名で手元の StoreKit（TossTests/Fixtures/Toss.storekit）を使う。ad-hoc だと購入記録が読めないので、状態の確認は TossCore のテストで。
- テストの実行中（XCTestConfigurationFilePath がある）は AppDelegate が Coordinator を起動しない。
- 期限の帯は無くした（やることの段が代わる）。TossCore の Upcoming は時刻ありの判定（Understanding.dueIsTimed）にだけ使う。見た目の確認は `make snapshot`（ImageRenderer はスクロールの中身と入力欄を描けないので、行だけの絵も出す）。
- 開発用: notchpocket://act?dest=…&title=見出し（元の名前か読んだ見出し）で項目を名指しできる。ログは `/usr/bin/log show --predicate 'subsystem == "com.iam74k4.NotchPocket"'`（zsh の log は別物）。
- 10/17: ユーザーが Apple Distribution・Mac Installer・Apple Development の証明書を作った（売り場は App Store で進む）。`make archive-appstore` は通る
  （サンドボックス、APPSTORE、Release、Apple Development 署名）。`make export-appstore` は Xcode に Apple ID が無く「No Accounts」で止まる。
  実機で叩くは確認済み（device ログ）。残りの実機確認は docs/verify.md。
- 未着手: Dock の最小化を奪う、Sparkle（App Store なら不要）、
  非搭載 Mac のピルの確認、声で問う、買う場所（決済と鍵の自動発行）、共有メニュー（Share Extension）。

## 守ること（設計の原則。docs/design/01-spec.html）
- ホバーでは何も起きない。応えるのは投げる、押す、叩くだけ。
- 島は伸びない。開くのはノッチの下 6pt に落ちるカード。
- 文字より光。待機中はグリフと縁の光だけ。Halo は 3 色（白の一閃、青緑の呼吸、緑のマイク）。
- モデルは「並べる」と「下書き」まで。素の行き先は固定の順で先に出す。実行は人が押してから。
- 製品の中で「AI」と言わない。
- ノッチがなくても的（上端中央の細いピル）。

## 作り方
- `make build` / `make test` / `make test-app` / `make run`。実機で毎日使うなら `make run-signed`（Apple Development で署名。ad-hoc はビルドごとに署名が変わり、鍵束の「常に許可」を毎回聞かれる）。xcodeproj は生成物で、設定は project.yml と Config/Base.xcconfig。
- ロジックは Packages/TossCore に置き、`swift test` で秒単位に回す。AppKit に触るものだけ Toss/ に。
- Swift 6、strict concurrency complete。UI は @MainActor、保存は actor（PocketStore）。
- 版は審査や公開に出すときだけ上げ、develop → main のマージで連番のタグ `vX.Y.Z` が 1 回だけ打たれる（`auto-release.yml`。頼まれていないのに main へマージしない・`make tag` を打たない）。
  ビルド番号は時刻から自動で付く。決まりは docs/release.md、守るのは scripts/version.sh（全リポジトリで同じ中身）。
- コミットメッセージは日本語の conventional（feat: / fix: / chore: …）。main 直コミットは骨組みの間だけ。

## 決めたこと（2026-10-15）
- 名前は NotchPocket（旧名 Toss、その前は Catch）。住人はノム。リポジトリは Apple-NotchPocket（GitHub は iam74k4/Apple-NotchPocket、旧名からは転送される）。
  コードの中の名前（Toss/、TossCore、TossTests、Toss.xcodeproj、スキーム Toss、モジュール Toss）は変えていない。
- 1.0 の行き先: 貼り付け（いまは「コピー」。⌘V の自動送出にはアクセシビリティ権限が要るため 1.0 では求めない）、
  AirDrop、画像の変換とリサイズ、zip、翻訳。見えるのは 3 つ、残りは「その他」。
- ポケットは消さない。50 件を超えた古い物は「過去」に沈み、30 日で消える（ピン留めは残る）。
- 既定のホットキーは ⌃⌥Space（Raycast の ⌥Space と衝突させない）。
- 値段は買い切り 1,800 円、14 日無料。配布は Developer ID + Notarization、App Store は使わない。

## 設計の正
claude.ai のハブ https://claude.ai/artifact/3Ecazn3giWEp9NE2PRYSn8 。写しは docs/design/（番号順）。
