# 開発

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
