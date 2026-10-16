#!/bin/zsh
# App Store の画面の素材を、デモの窓だけから撮る。使い方: storeshots.sh ja|en
# 窓の番号を引く・クリップボードを守る・カーソルを少し動かす小さな道具は、初回に build/tools へ作る。
# キーを送るのはポケットが開いていると確かめてからだけ（ほかのアプリにキーが届かないように）。
set -u
L=$1
REPO=${0:A:h:h:h}
SP=$REPO/build/tools
mkdir -p $SP
for t in wins pbkeep nudge; do
  [ -x $SP/$t ] || swiftc -O -o $SP/$t $REPO/tools/storeshots/$t.swift
done
DEMO=$REPO/build/DerivedData/Build/Products/Debug/NotchPocket.app
# 始める前に動いていた本物の NotchPocket（デモでない物）を控え、終わったら（途中で止めても）起動し直す。
# 撮っている間は、デモを起動するために本物を止める。控えたクリップボードも必ず消す
REAL=""
for pid in $(pgrep -x NotchPocket); do
  if ! ps -E -o command= -p $pid | grep -q TOSS_DEMO; then
    exe=$(ps -o comm= -p $pid); REAL=${exe%/Contents/MacOS/NotchPocket}
  fi
done
cleanup() {
  rm -f $SP/clip.plist
  pkill -x NotchPocket; sleep 1
  [ -n "$REAL" ] && [ -d "$REAL" ] && open "$REAL"
}
trap cleanup EXIT INT TERM
[ -n "$REAL" ] && echo "note: stopping your NotchPocket while capturing; it is restarted at the end ($REAL)"
OUT=$REPO/build/shots/store/raw-$L
rm -rf $OUT; mkdir -p $OUT
wins() { $SP/wins; }
launch() {
  pkill -x NotchPocket; sleep 1
  if [ $L = en ]; then open --env TOSS_DEMO=1 --env TOSS_SHARE=1 "$DEMO" --args -AppleLanguages "(en)"; else open --env TOSS_DEMO=1 --env TOSS_SHARE=1 "$DEMO"; fi
  sleep 5
}
pocketid() { wins | awk '$5==470{print $1}'; }
# ほかのアプリがキーを取るとポケットは閉じるので、撮る直前にもう一度開く（開いたあとに投げた物が選ばれる）
# ポケットを開く。開くまで最大 3 秒待ってから、もう一度だけ頼む（早く頼み直すと、開いた物を閉じてしまう）
waitp() { for i in 1 2 3 4 5 6; do [ -n "$(pocketid)" ] && return 0; sleep 0.5; done; return 1; }
openp() {
  [ -n "$(pocketid)" ] && return
  open -a "$DEMO" "notchpocket://pocket"; waitp && return
  open -a "$DEMO" "notchpocket://pocket"; waitp
}
closep() { [ -n "$(pocketid)" ] && { open -a "$DEMO" "notchpocket://pocket"; sleep 0.8; }; }
snap() {  # snap <scene>: いま出ている窓（ポケット、ノッチ、扇）を撮り、位置を書く
  local s=$1
  wins > $OUT/$s.txt
  while read id layer x y w h; do
    local kind=other
    [ $w = 470 ] && kind=pocket
    [ $w = 393 ] && kind=notch
    screencapture -x -o -l $id $OUT/$s-$kind.png
  done < $OUT/$s.txt
}
q() { python3 -c "import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1]))" "$1"; }
if [ $L = ja ]; then
  ASK='請求書の金額と期限は？'; LATE='年末調整の書類の提出期限は10月15日です。'
else
  ASK='What is the invoice total and when is it due?'; LATE='The expense report was due on October 15.'
fi
# 1. 開いたところ（返事を選んでいる）
launch; openp; [ -z "$(pocketid)" ] && { echo "pocket did not open"; exit 1; }
snap 1
# 2. Enter で返事をコピーして片付けた（クリップボードは元に戻す）
$SP/pbkeep save $SP/clip.plist >/dev/null
if [ -n "$(pocketid)" ]; then osascript -e 'tell application "System Events" to key code 36'; else echo "pocket closed; skip Enter"; fi
sleep 1; snap 2
$SP/pbkeep restore $SP/clip.plist >/dev/null; rm -f $SP/clip.plist   # 控えたクリップボードは残さない
# 3. 聞いた答え
launch; openp; open -a "$DEMO" "notchpocket://ask?q=$(q $ASK)"; sleep 10; openp; snap 3
# 4. Mail のメッセージ（.eml）を投げると、返事の下書きと「メールで返信」のやること（開いている間に投げると、その行が選ばれる）
launch; openp; open -a "$DEMO" "notchpocket://add?path=$REPO/tools/storeshots/$L.eml"; sleep 13; openp; snap 4
# 5. 期限を過ぎた物（開いている間に投げると、その行が選ばれる）
launch; openp; open -a "$DEMO" "notchpocket://add?text=$(q $LATE)"; sleep 13; openp; snap 5
closep
echo done $L
