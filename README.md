<img src="docs/images/icon.png" width="96" alt="">

# NotchPocket

**MacBook のノッチに投げたものを Mac の中の AI が読んで、次にやることを並べる棚。**

![platform: macOS 26+](https://img.shields.io/badge/platform-macOS%2026%2B-222226?style=flat-square&logo=apple&logoColor=white)
![language: Swift](https://img.shields.io/badge/language-Swift-F05138?style=flat-square&logo=swift&logoColor=white)
![license: All Rights Reserved](https://img.shields.io/badge/license-All%20Rights%20Reserved-555555?style=flat-square)

![ノッチから開いたポケット。投げたメールや請求書から読み取った、やることが並ぶ](docs/images/screen.png)

## 機能

- **投げる**: 文、ファイル、画像をノッチへドロップ
- **押す**: ノッチをクリック、または ⌃⌥Space でポケットを開く
- **叩く**: マウスなら、上端中央に勢いよく当てても開く。ゆっくり乗せただけでは何も起きない
- **ドラッグしにくい場所から**: 右クリック →「サービス」→「NotchPocket に投げる」。コピーしてから ⌃⌥T でも投げられる
- **ショートカットと Spotlight**: 「NotchPocket に投げる」「ファイルを NotchPocket に投げる」「ポケットに聞く」「ポケットを開く」

## 動作要件

- Apple シリコンの Mac、macOS 26 以降
- 「読む」機能には Apple Intelligence。オフのときは、投げる機能だけが動く

## インストール

未公開。[ソースからビルド](#開発)する。

## 価格

買い切り 1,800 円。14 日の試用中は、すべての機能が使える。

## プライバシー

インターネットには何も送らない。鍵もこの Mac の中で確かめる。

## 開発

[XcodeGen](https://github.com/yonaskolb/XcodeGen) が必要。

```bash
brew install xcodegen
make build    # 署名なしでビルド（CI と同じ）
make test     # TossCore のテスト（swift test）
make run      # ビルドしてメニューバーに出す
```

ほかのコマンドとフォルダの構成は [docs/development.md](docs/development.md)。

## ドキュメント

| 文書 | 中身 |
|---|---|
| [docs/README.md](docs/README.md) | 設計の入口 |
| [docs/development.md](docs/development.md) | コマンドとフォルダの構成 |
| [docs/release.md](docs/release.md) | 配布の手順 |
| [docs/verify.md](docs/verify.md) | 確かめること |
| [CHANGELOG.md](CHANGELOG.md) | 変更の記録 |

## ライセンス

Copyright © 2026 iam74k4. All Rights Reserved. 詳細は [`LICENSE`](LICENSE)。
