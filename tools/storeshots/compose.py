"""App Store の画面（2880×1800）を組む。素材はデモの窓だけ（build/shots/store/raw-<言語>）。
窓の位置は撮ったときの座標（<場面>.txt）のまま並べ、後ろの画面は写さない。
使い方: python3 -I tools/storeshots/compose.py   → build/shots/store/<言語>/<番号>.png
"""
from PIL import Image, ImageDraw, ImageFont
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
W, H = 2880, 1800
COPY = {
    'ja': [
        ("投げると、やることが並ぶ。", "メールも PDF も写真も、ノッチへ投げるだけ。Mac の中で読んで、返事の下書きやリマインダーを用意します。"),
        ("返事は、下書きまでできている。", "Return で下書きをコピー。済んだ物は下へ移り、10 秒は取り消せます。"),
        ("投げた物に、聞ける。", "「請求書の金額と期限は？」と書くだけ。答えも Mac の中で作ります。"),
        ("投げながら、選べる。", "ドラッグ中にノッチの上で止まると、行き先が開きます。日付のある文なら、リマインダーと予定が先頭です。"),
        ("遅れは、ノッチの色で分かる。", "ノッチの横の数字は、やることの数。期限を過ぎた物があるとオレンジになります。"),
    ],
    'en': [
        ("Toss it. Get your to-dos.", "Drop an email, a PDF or a photo onto the notch. Your Mac reads it and lines up a reply, a reminder or an event."),
        ("Replies come pre-written.", "Press Return to copy the draft. Done items move down, and you can undo for 10 seconds."),
        ("Ask what you tossed.", "Type “What is the invoice total?” and get the answer, worked out on your Mac."),
        ("Choose while you toss.", "Pause over the notch while dragging to pick where it goes. Text with a date puts Remind Me and Add Event first."),
        ("Late? The notch turns orange.", "The number beside the notch is your to-do count. It turns orange when something is overdue."),
    ],
}

def fonts(lang):
    if lang == 'ja':
        return (ImageFont.truetype('/System/Library/Fonts/ヒラギノ角ゴシック W7.ttc', 92),
                ImageFont.truetype('/System/Library/Fonts/ヒラギノ角ゴシック W4.ttc', 40))
    head = ImageFont.truetype('/System/Library/Fonts/SFNS.ttf', 98); head.set_variation_by_name('Bold')
    sub = ImageFont.truetype('/System/Library/Fonts/SFNS.ttf', 44); sub.set_variation_by_name('Regular')
    return head, sub

def wrap(draw, text, font, width, lang):
    lines, cur = [], ''
    tokens = list(text) if lang == 'ja' else text.split(' ')
    for t in tokens:
        cand = cur + t if lang == 'ja' else (cur + ' ' + t if cur else t)
        if draw.textlength(cand, font=font) <= width:
            cur = cand
        else:
            # 日本語は句読点で行を始めない
            if lang == 'ja' and t in '、。」）':
                cur = cand; continue
            lines.append(cur); cur = t
    if cur: lines.append(cur)
    return lines

def balanced(draw, text, font, width, lang):
    """行数はそのままで、いちばん狭い幅に詰めて、行の長さをそろえる（最後の行に 1 語だけ残らないように）"""
    n = len(wrap(draw, text, font, width, lang))
    lo, hi = 200, width
    while hi - lo > 8:
        mid = (lo + hi) / 2
        if len(wrap(draw, text, font, mid, lang)) <= n: hi = mid
        else: lo = mid
    return wrap(draw, text, font, hi, lang)

def background():
    img = Image.new('RGB', (W, H))
    px = img.load()
    top, bottom = (11, 13, 18), (12, 26, 31)
    for y in range(H):
        k = y / (H - 1)
        c = tuple(int(top[i] + (bottom[i] - top[i]) * k) for i in range(3))
        for x in range(W):
            px[x, y] = c
    # 中央にごく薄い青緑の明かり
    glow = Image.new('L', (W, H), 0)
    d = ImageDraw.Draw(glow)
    for r in range(900, 0, -30):
        a = int(26 * (1 - r / 900))
        d.ellipse([W / 2 - r * 1.4, 620 - r, W / 2 + r * 1.4, 620 + r], fill=a)
    teal = Image.new('RGB', (W, H), (77, 200, 211))
    img = Image.composite(teal, img, glow)
    return img.convert('RGBA')

def compose(lang, n, raw, out, bg):
    rows = [l.split() for l in open(os.path.join(raw, f'{n}.txt'))]
    notch = next(r for r in rows if r[4] == '393')
    nx, ny = int(notch[2]), int(notch[3])
    scale = 2.0 if n == 4 else 1.3     # 扇は小さいので大きく
    canvas = bg.copy()
    # メニューバーの帯（ノッチの高さ）。ノッチの黒と角の丸みがなじむ
    band = int(38 * 2 * scale)
    ImageDraw.Draw(canvas).rectangle([0, 0, W, band - 1], fill=(24, 26, 31, 255))
    left = (W - 393 * 2 * scale) / 2
    bottom = 0
    for r in rows:
        kind = 'notch' if r[4] == '393' else ('pocket' if r[4] == '470' else 'other')
        path = os.path.join(raw, f'{n}-{kind}.png')
        if not os.path.exists(path): continue
        im = Image.open(path).convert('RGBA')
        im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
        x = int(left + (int(r[2]) - nx) * 2 * scale)
        y = int((int(r[3]) - ny) * 2 * scale)
        canvas.alpha_composite(im, (x, y))
        if kind != 'notch': bottom = max(bottom, y + im.height)
    head_f, sub_f = fonts(lang)
    d = ImageDraw.Draw(canvas)
    head, sub = COPY[lang][n - 1]
    head_lines = wrap(d, head, head_f, 2300, lang)
    if lang == 'ja':
        # 日本語は文の切れ目で改行する（「に。」だけが次の行に落ちないように）
        sentences = [x + '。' for x in sub.split('。') if x]
        sub_lines = [l for x in sentences for l in balanced(d, x, sub_f, 2200, lang)]
    else:
        sub_lines = balanced(d, sub, sub_f, 1900, lang)
    hh = head_f.size * 1.25; sh = sub_f.size * 1.6
    block = len(head_lines) * hh + 34 + len(sub_lines) * sh
    y = bottom + (H - bottom - block) / 2
    for line in head_lines:
        d.text((W / 2, y), line, font=head_f, fill=(236, 238, 242, 255), anchor='ma'); y += hh
    y += 34
    for line in sub_lines:
        d.text((W / 2, y), line, font=sub_f, fill=(154, 161, 173, 255), anchor='ma'); y += sh
    os.makedirs(out, exist_ok=True)
    canvas.convert('RGB').save(os.path.join(out, f'{n}.png'))

if __name__ == '__main__':
    bg = background()
    for lang in ('ja', 'en'):
        raw = os.path.join(ROOT, 'build/shots/store', f'raw-{lang}')
        out = os.path.join(ROOT, 'build/shots/store', lang)
        for n in range(1, 6):
            compose(lang, n, raw, out, bg)
            print('composed', lang, n)
