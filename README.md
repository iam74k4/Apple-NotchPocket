# NotchPocket

MacBook のノッチに何でも投げると、Mac の中の AI が読んで、次にやることを並べてくれる棚。
インターネットには何も送らない。

- 投げる: 文、ファイル、画像をノッチへドロップ。ノッチが呑み込む。
- 押す: ノッチをクリック、または ⌃⌥Space。ポケットが下に落ちてくる。
- 叩く: マウスなら、上端中央に勢いよく当てても開く。ゆっくり乗せただけでは何も起きない。
- ドラッグしにくい場所から: 右クリック →「サービス」→「NotchPocket に投げる」。コピーしてから ⌃⌥T でも投げられる。
- ショートカットと Spotlight: 「NotchPocket に投げる」「ファイルを NotchPocket に投げる」「ポケットに聞く」「ポケットを開く」。

買い切り 1,800 円、14 日はすべて使える。鍵はこの Mac の中で確かめるだけで、何も送らない。

対応: Apple シリコンの Mac、macOS 26 以降。Apple Intelligence をオンにすると「読む」機能が使える。オフでも投げる機能は使える。

## 作る

```bash
brew install xcodegen
make build        # 署名なしでビルド（CI と同じ）
make test         # TossCore のテスト（swift test）
make run          # ビルドしてメニューバーに出す
make run-signed   # Apple Development で署名して起動（鍵束の許可がビルドをまたいで残る）
make open         # Xcode で開く
```

## 構成

```
project.yml            XcodeGen の定義（Toss.xcodeproj は生成物。コミットしない）
Config/                Base.xcconfig（Bundle ID、版、署名）、ExportOptions.plist（Developer ID）
Toss/                  アプリ本体（薄く保つ）
  App/                 起動、配線（Coordinator）、ホットキー、設定
  Notch/               ノッチの矩形、パネル、描画（黒い形、翼、Halo、住人）
  Drop/                受け取り口（ドロップとクリック）
  Pocket/              ポケットのパネルと行、行き先の実行
  Slam/                叩くの監視
  AI/                  Foundation Models で読む
Packages/TossCore/     ロジック。項目、ポケット、スラムの判定、行き先の順。swift test で回す
TossTests/             アプリ側のテスト（ノッチの矩形、読みの計測 make eval）
tools/license/         鍵の発行（秘密鍵はリポジトリに入れない）
docs/                  設計（番号順）、配布の手順、ランディング（docs/site）
```

設計の入口: [docs/README.md](docs/README.md)
