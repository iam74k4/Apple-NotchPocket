# Apple-Toss

macOS のノッチを「的」にするアプリ「Toss」。投げれば受け取り、押せば開き、行き先を押せば実行する。
投げた物は Apple Intelligence（端末内の Foundation Models）が読み、行き先を並べ、下書きを返す。外には出さない。

## 現在の到達点
- 骨組み（0.1.0）。ノッチの上に開かないパネルを出し、ファイルとテキストを投げると呑み込み、縁が白く一閃する。
  ポケット、ノッチのクリックと ⌃⌥Space で開閉、スラムの判定、行き先 8 つ（コピー、AirDrop、JPG に、リサイズ、zip、
  Finder で表示、消す。翻訳は 1.1）、Foundation Models で読む（対応機のみ。実機で確認済み）、住人ノム（放置で覗く）。
- 初回の 30 秒（案内 1 枚、最初の 1 回だけポケットが自動で開く）、ドラッグを始めた瞬間に的が光る（ドラッグ用
  ペーストボードの changeCount）、ポケットの保存を Keychain の鍵で封（pocket.bin、旧 pocket.json は取り込み）。
- 手触り: ドラッグ像の吸い込み、口が開く、呑み込みの 2 拍の触覚と音、数字の弾み、ポケットの弾む登場、クリックの押し込み。
- ウインドウを仕舞う（1.1 の予定を前倒し）: タイトルバーごとノッチへ投げると最小化され、翼にアプリのアイコン、ポケットに行。
  クリック・戻す・⌃⌥⇧Space で元の位置へ。アクセシビリティの許可はここで初めて求める。終了時は全部戻す。
- 二本指: ノッチの上で下へ引くとポケット、上へ払うと閉じる。↑↓ Enter ⌫ でカード内を操作。
- マイク使用中の緑（CoreAudio）、翻訳（Translation framework）、ピン留めと過去、設定の即時反映、ログイン時に起動、
  アプリとメニューバーのアイコン、ノムの表情 7 つ（びっくり、もぐもぐ、考える、うれしい、眠い、寝る、目を回す）。
- 開発用: toss://add?path=… / text=… / pocket?toggle / act?dest=… / stash?window=…。TOSS_SHARE=1 で起動すると画面を撮れる。
- 未着手: スラムの初回の較正、ホットキーの変更、Dock の最小化を奪う、Sparkle、実機での署名と公証（release.mk は用意済み）、
  非搭載 Mac のピルの確認、投げながら選ぶ（扇）。

## 守ること（設計の原則。docs/design/01-spec.html）
- ホバーでは何も起きない。応えるのは投げる、押す、叩くだけ。
- 島は伸びない。開くのはノッチの下 6pt に落ちるカード。
- 文字より光。待機中はグリフと縁の光だけ。Halo は 3 色（白の一閃、青緑の呼吸、緑のマイク）。
- モデルは「並べる」と「下書き」まで。素の行き先は固定の順で先に出す。実行は人が押してから。
- 製品の中で「AI」と言わない。
- ノッチがなくても的（上端中央の細いピル）。

## 作り方
- `make build` / `make test` / `make test-app` / `make run`。xcodeproj は生成物で、設定は project.yml と Config/Base.xcconfig。
- ロジックは Packages/TossCore に置き、`swift test` で秒単位に回す。AppKit に触るものだけ Toss/ に。
- Swift 6、strict concurrency complete。UI は @MainActor、保存は actor（PocketStore）。
- コミットメッセージは日本語の conventional（feat: / fix: / chore: …）。main 直コミットは骨組みの間だけ。

## 決めたこと（2026-10-15）
- 名前は Toss（旧名 Catch）。住人はノム。リポジトリは Apple-Toss。
- 1.0 の行き先: 貼り付け（いまは「コピー」。⌘V の自動送出にはアクセシビリティ権限が要るため 1.0 では求めない）、
  AirDrop、画像の変換とリサイズ、zip、翻訳。見えるのは 3 つ、残りは「その他」。
- ポケットは消さない。50 件を超えた古い物は「過去」に沈み、30 日で消える（ピン留めは残る）。
- 既定のホットキーは ⌃⌥Space（Raycast の ⌥Space と衝突させない）。
- 値段は買い切り 1,800 円、14 日無料。配布は Developer ID + Notarization、App Store は使わない。

## 設計の正
claude.ai のハブ https://claude.ai/artifact/3Ecazn3giWEp9NE2PRYSn8 。写しは docs/design/（番号順）。
