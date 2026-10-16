# 実機での確かめ（10 分）

画面がロックされていて私（Claude）が確かめられなかった操作の一覧。上から順に試し、最後に `make device-log` を打つと、動いた物がログから並ぶ。
動かなかった物は、その行が出ない。

```bash
make run
```

| # | 試すこと | 期待すること | ログの行 |
|---|---|---|---|
| 1 | マウスでノッチに勢いよく上から当てる | ポケットが開く | `check slam velocity=…` ✓ 2026-10-17 に確認（velocity=11.8） |
| 2 | トラックパッドの二本指で、ノッチの上から下へ引く。上へ払う | 開く、閉じる | `check swipe down` / `check swipe up` ✓ 上へ払うは 10/17 に確認。下へ引くは未確認 |
| 3 | 10 分マウスを動かさずに置く（設定で住人がオンのとき） | ノッチの下から目が覗く。動かすと引っ込む | `check resident shown` / `check resident hidden` |
| 4 | 画面をロックして解く | ロック中は住人が出ない | ロック中に `check resident shown` が出ない |
| 5 | 任意のウインドウのタイトルバーをつかんでノッチへ投げる | 初回はアクセシビリティの許可を求める。許可後は最小化され、翼にアイコン | `check stash needs accessibility` → `check stash ok app=…` |
| 6 | 「来週の火曜 15 時に打ち合わせをお願いできますか？」を投げ、「リマインダー」を押す | リマインダーの許可を求め、来週火曜 15:00 で入る | `check action reminder done` |
| 7 | 同じ物で「…」→「予定に入れる」 | カレンダーの許可を求め、15:00 から 1 時間で入る | `check action calendar done` |
| 8 | ショートカット App で「NotchPocket に投げる」を探して実行し、文を渡す | ポケットに入る。「ポケットに聞く」は答えが返る | `check intent TossTextIntent` / `check intent AskPocketIntent` |
| 9 | Spotlight（⌘Space）で「ポケットに聞く」 | 質問の欄が出て、答えが返る | `check intent AskPocketIntent` |

```bash
make device-log
```

結果を私に貼ってもらえれば、動かなかった物を直します。

## 2 週間使ったあと

設定 →「2 週間の判定（直近 14 日）」に、使った日、1 日に投げた回数、行き先を押した割合が出る。
仕様の線は「1 日に 5 回投げる」か「投げた物の 3 割で行き先を押す」。どちらかを越えていれば、毎日使う道具になっている目安。数はこの Mac の中だけ。
