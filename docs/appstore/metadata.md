# App Store に出すときの文面

売り場が App Store に決まったときに、App Store Connect へそのまま貼る文面。文字数は Apple の上限の内側にしてある（名前とサブタイトルは 30、キーワードは 100、プロモーションテキストは 170）。
値段は買い切り 1,800 円。アプリは無料で配り、App 内課金で「14 日間の試用」（0 円）と「NotchPocket」（1,800 円の解除）を出す形を想定している（審査ガイドライン 3.1.1 の時間制限付き試用）。

## 基本

| 項目 | 値 |
|---|---|
| カテゴリ | 仕事効率化（Productivity） |
| 年齢制限 | 4+ |
| 対応 | macOS 26 以上、Apple シリコン |
| 著作権 | © 2026 iam74k4 |
| App 内課金（案） | `com.iam74k4.NotchPocket.trial`（非消耗型、0 円、「14 日間の試用」）、`com.iam74k4.NotchPocket.full`（非消耗型、1,800 円、「NotchPocket」） |

## 日本語

**名前（21/30）**
NotchPocket – ノッチに投げる

**サブタイトル（14/30）**
投げると、次にやることが並ぶ

**キーワード（65/100）**
ノッチ,棚,ドロップ,AirDrop,リマインダー,予定,請求書,レシート,見積,返信,下書き,要約,翻訳,OCR,期限,シェルフ

**プロモーションテキスト（77/170）**
メールの文も、PDF も、写真も、ノッチへ投げるだけ。Mac の中で読んで、返事の下書き、リマインダー、予定を並べます。インターネットには何も送りません。

**説明**

MacBook のノッチに、何でも投げてください。NotchPocket が Mac の中で読んで、次にやることを並べます。

読んで行動になった物は「やること」として上に並びます。依頼のメールなら、誰から何を頼まれたかが見出しになり、ボタン 1 つで返事の下書きをコピーできます。支払いの期限はリマインダーへ、日時は予定へ。済んだら ○ を押すだけです。見積書の PDF を投げると、要点が 1 行で読めます。レシートの写真なら、合計を取り出します。

■ 覚えるのは 3 つだけ
・投げる: 文、ファイル、写真をノッチへドロップ。右クリックの「サービス」や ⌃⌥T でも投げられます。
・押す: ノッチをクリック、⌃⌥Space、または二本指で下へ引くと、ポケットが開きます。
・片付ける: 行のボタンは 1 つだけ（返事をコピー、リマインダー、予定に入れる など）。ほかの行き先は「…」に。押すまで何も実行しません。
ノッチの横の数字は、やることの数です。

■ 取り違えない
「来週の火曜」「10/24 まで」「合計 1,300」のような日付と金額は、決まった規則で読みます。レシートのお釣りを合計と取り違えません。

■ ポケットに聞く
「見積の合計は？」「福岡行きは何時？」と書くと、投げた物から答えます。

■ 静か
カーソルを乗せただけでは開きません。通知を出しません。何もしていないときは電池を使いません。画面共有にも映りません。

■ 何も送らない
読むのは Apple Intelligence。あなたの Mac の中だけです。アカウントも、ログインもありません。ポケットは暗号化して保存します。

共有メニューと、ショートカットと Spotlight からも「NotchPocket に投げる」「ポケットに聞く」が使えます。英語のメールには英語で返事を下書きします。

読む機能には Apple Intelligence が必要です。オフの Mac でも、投げる、仕舞う、送るは使えます。

**新しいこと（最初の版）**
最初の版です。

## English

**Name (28/30)**
NotchPocket – AI Notch Shelf

**Subtitle (27/30)**
Drop it. Get the next step.

**Keywords (97/100)**
notch,shelf,drop,airdrop,reminders,calendar,invoice,receipt,reply,draft,summary,translate,ocr,due

**Promotional text (150/170)**
Drop an email, a PDF or a photo into the notch. NotchPocket reads it on your Mac and lines up a reply draft, a reminder or an event. Nothing leaves your Mac.

**Description**

Drop anything into your MacBook's notch. NotchPocket reads it on your Mac and lines up what to do next.

Anything that turns into an action goes to the top as a to-do. A request from an email becomes a one-line headline with a draft reply you can copy in one click. A bill gets a reminder, a meeting goes on your calendar. Tick the circle when it's done. Drop a quote as a PDF and you get the gist in one line. Drop a photo of a receipt and NotchPocket pulls out the total.

THREE THINGS TO LEARN
• Toss: drop text, files or photos on the notch. You can also use Services in the right-click menu, or ⌃⌥T for whatever you copied.
• Press: click the notch, press ⌃⌥Space, or swipe down with two fingers to open the pocket.
• Act: each row has one button, such as Copy Reply, Remind Me or Add Event. Everything else is under "…". Nothing runs until you press it.
The number beside the notch is how many to-dos you have.

GETS DATES AND MONEY RIGHT
Dates like "next Tuesday", "by Friday" and "10/24", and amounts like "Total $12.25" are read by fixed rules, so the change on a receipt never becomes the total.

ASK YOUR POCKET
Type "What's the total on the quote?" and NotchPocket answers from what you dropped.

QUIET
Hovering never opens it. No notifications. No battery use while idle. Hidden from screen sharing.

NOTHING LEAVES YOUR MAC
Reading runs on Apple Intelligence, on your Mac only. No account, no sign-in. Your pocket is stored encrypted.

You can also toss from the Share menu, and Toss to NotchPocket and Ask the Pocket are available in Shortcuts and Spotlight.

Reading requires Apple Intelligence. Without it, tossing, stashing and sending still work.

**What's New**
First release.

## App のプライバシー（App Store Connect の質問への答え）

- データの収集: **収集しない**（Data Not Collected）。
- 理由: 読み取り、聞く、翻訳、文字の読み取りはすべて端末の中。通信をしない。分析、広告、クラッシュの送信もない。
- 使う許可: リマインダーとカレンダー（押したときだけ）、アクセシビリティ（ウインドウを仕舞うときだけ。App Store 版で残すかは未定）。
- プライバシーポリシーの URL: docs/site/privacy.html を公開した先（公開の場所は未定）。

## 審査へのメモ（App Review Information）

```
NotchPocket lives in the MacBook notch (or a thin pill at the top center on Macs without a notch).

How to try it:
1. Drag any text, file or image onto the notch. The notch "swallows" it.
2. Click the notch (or press Control-Option-Space) to open the pocket below it.
3. Each row shows what NotchPocket read on-device with Apple Intelligence, and one button for the next step. Items that need action are listed under "To do" at the top.

Notes:
- Reading requires Apple Intelligence to be turned on. Without it, the pocket still works and a one-line notice explains how to turn it on.
- Hovering over the notch intentionally does nothing.
- Reminders and Calendar permissions are requested only when the user presses those buttons.
- No account is needed. The app makes no network requests.
- The 14-day trial is a free non-consumable in-app purchase named "14-day Trial", as allowed by guideline 3.1.1.
```

## スクリーンショット

App Store の Mac 用は 16:10。2880×1800 で日本語と英語を 5 枚ずつ作った（docs/appstore/screenshots/ja、en）。
`make store-shots` で撮り直せる（デモのポケットを起動して窓だけを撮り、見出しを付ける。後ろの画面は写らない）。

| 番号 | 日本語の見出し | English headline | 写っている物 |
|---|---|---|---|
| 1 | 投げると、やることが並ぶ。 | Toss it. Get your to-dos. | やること 3 つと投げた物 2 つ。返事の行を選んでいる |
| 2 | 返事は、下書きまでできている。 | Replies come pre-written. | Return で返事をコピーし、行が ✓ で下へ移ったところと「取り消す」 |
| 3 | 投げた物に、聞ける。 | Ask what you tossed. | 「請求書の金額と期限は？」の答え |
| 4 | 投げながら、選べる。 | Choose while you toss. | 日付のある文をドラッグ中に開く扇 |
| 5 | 遅れは、ノッチの色で分かる。 | Late? The notch turns orange. | 期限を過ぎた行と、オレンジの数字 |
