#!/usr/bin/env python3
"""Store screenshots: headline + raw app screen on a brand background.

Raw screens come from integration_test/store_shots_test.dart (see its
header). Run: python3 compose_shots.py  → out/<size>/<locale>/NN.png

  ios      1320×2868  App Store 6.9" slot
  ios-6.3  1206×2622  App Store 6.3" slot (15.9cm)
  play     1080×2160  Google Play phone (≤ 2:1)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
OUT = HERE / 'out'
F = '/System/Library/Fonts/'
# locale → (headline font, index), (subline font, index)
FONTS = {
    'ko': ((F + 'AppleSDGothicNeo.ttc', 16), (F + 'AppleSDGothicNeo.ttc', 2)),
    'en-US': ((F + 'Avenir Next.ttc', 8), (F + 'Avenir Next.ttc', 5)),
    'ja': ((F + 'ヒラギノ角ゴシック W8.ttc', 0), (F + 'ヒラギノ角ゴシック W4.ttc', 0)),
    'zh-Hans': ((F + 'Hiragino Sans GB.ttc', 2), (F + 'Hiragino Sans GB.ttc', 0)),
}

ACCENT = (255, 92, 190)
SUB = (236, 222, 245)
TOP = (24, 10, 36)
BOTTOM = (92, 24, 96)

# [word] is drawn in the accent color.
SHOTS = {
    'ko': [
        ('editor_captions', '탭 몇 번이면\n[쇼츠 완성]', '자르고, 자막 넣고, 바로 올리기'),
        ('edit_all_texts', '말하면 자막이\n[자동으로]', '만들어진 자막은 한 화면에서 수정'),
        ('style_picker', '자막 스타일,\n[한 번에 전부]', '고르기만 하면 모든 자막에 적용'),
        ('text_effects', '글자 효과도\n[탭 한 번]', '입력하고 스타일만 고르면 끝'),
        ('text_templates', '[움직이는]\n텍스트 템플릿', '인트로·구독 버튼까지 골라 쓰기'),
        ('transitions', '전환 효과 [50가지]\n고르기만 하면 끝', '컷 사이를 탭하고 효과 선택'),
        ('music', '[저작권 걱정 없는]\n음악과 효과음', '내 목소리 녹음도 바로'),
        ('canvas_ratio', '쇼츠·릴스\n[비율도 한 번에]', '9:16 · 1:1 · 4:5 · 16:9'),
        ('share', '유튜브에 [바로 업로드]', '인스타그램·틱톡 공유도 한 번에'),
    ],
    'en-US': [
        ('editor_captions', 'Shorts Done in\n[a Few Taps]', 'Cut, caption and post'),
        ('edit_all_texts', 'Just Talk.\n[Captions Appear]', 'Fix every caption on one screen'),
        ('style_picker', 'Caption Style,\n[All at Once]', 'Pick a look, every caption updates'),
        ('text_effects', 'Text Effects\nin [One Tap]', 'Type, pick a look, done'),
        ('text_templates', '[Animated]\nText Templates', 'Intros, subscribe buttons and more'),
        ('transitions', '[50 Transitions]\nJust Pick One', 'Tap a cut and choose an effect'),
        ('music', '[Royalty-Free]\nMusic & Sounds', 'Record your own voice, too'),
        ('canvas_ratio', 'Shorts & Reels\n[Any Ratio]', '9:16 · 1:1 · 4:5 · 16:9'),
        ('share', '[Upload to YouTube]', 'Share to Instagram & TikTok too'),
    ],
    'ja': [
        ('editor_captions', '数タップで\n[ショート完成]', 'カット、字幕、そのまま投稿'),
        ('edit_all_texts', '話すだけで\n[自動字幕]', '字幕はひとつの画面でまとめて修正'),
        ('style_picker', '字幕スタイルを\n[一括変更]', '選ぶだけですべての字幕に適用'),
        ('text_effects', '文字エフェクトも\n[ワンタップ]', '入力してスタイルを選ぶだけ'),
        ('text_templates', '[動く]\nテキストテンプレート', 'イントロや登録ボタンもすぐ使える'),
        ('transitions', 'トランジション[50種類]\n選ぶだけ', 'カットをタップして効果を選択'),
        ('music', '[著作権フリー]の\n音楽と効果音', '自分の声もすぐ録音'),
        ('canvas_ratio', 'ショート・リール\n[比率もワンタップ]', '9:16 · 1:1 · 4:5 · 16:9'),
        ('share', 'YouTubeに[すぐ投稿]', 'Instagram・TikTokへの共有も'),
    ],
    'zh-Hans': [
        ('editor_captions', '点几下\n[短视频完成]', '剪辑、加字幕、直接发布'),
        ('edit_all_texts', '开口说话\n[字幕自动生成]', '所有字幕在一个页面修改'),
        ('style_picker', '字幕样式\n[一次全换]', '选一个样式，全部字幕同步'),
        ('text_effects', '文字特效\n[一键搞定]', '输入文字，选个样式就好'),
        ('text_templates', '[动态]\n文字模板', '片头、订阅按钮随手可用'),
        ('transitions', '[50种]转场特效\n选一下就好', '点击剪辑点，选择特效'),
        ('music', '[免版权]\n音乐与音效', '也能直接录制旁白'),
        ('canvas_ratio', '短视频比例\n[一键切换]', '9:16 · 1:1 · 4:5 · 16:9'),
        ('share', '[一键上传] YouTube', '也可分享到 Instagram 和 TikTok'),
    ],
}

SIZES = {
    'ios': (1320, 2868),
    'ios-6.3': (1206, 2622),
    'play': (1080, 2160),
}


def gradient(w, h):
    img = Image.new('RGB', (w, h))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        c = tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
        for x in range(w):
            px[x, y] = c
    glow = Image.new('L', (w, h), 0)
    ImageDraw.Draw(glow).ellipse(
        (-w * 0.3, h * 0.05, w * 0.9, h * 0.55), fill=90,
    )
    glow = glow.filter(ImageFilter.GaussianBlur(w * 0.18))
    pink = Image.new('RGB', (w, h), (200, 40, 150))
    return Image.composite(pink, img, glow)


def split_accent(line):
    parts, accent = [], False
    for chunk in line.replace(']', '[').split('['):
        if chunk:
            parts.append((chunk, accent))
        accent = not accent
    return parts


def draw_headline(draw, text, y, w, size, face):
    lines = [split_accent(line) for line in text.split('\n')]
    font = ImageFont.truetype(face[0], size, index=face[1])

    def widest():
        return max(sum(draw.textlength(c, font=font) for c, _ in parts)
                   for parts in lines)

    # Long lines (English) shrink to fit the margins.
    while widest() > w * 0.88 and size > 40:
        size -= 4
        font = ImageFont.truetype(face[0], size, index=face[1])
    line_h = round(size * 1.22)
    for parts in lines:
        total = sum(draw.textlength(c, font=font) for c, _ in parts)
        x = (w - total) / 2
        for chunk, is_accent in parts:
            draw.text((x, y), chunk, font=font,
                      fill=ACCENT if is_accent else (255, 255, 255))
            x += draw.textlength(chunk, font=font)
        y += line_h
    return y


def rounded(img, radius):
    mask = Image.new('L', img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, img.width - 1, img.height - 1), radius, fill=255,
    )
    out = img.convert('RGBA')
    out.putalpha(mask)
    return out


def compose(raw_name, headline, sub, size, locale):
    head_face, sub_face = FONTS[locale]
    w, h = size
    s = w / 1320
    canvas = gradient(w, h).convert('RGBA')
    draw = ImageDraw.Draw(canvas)
    y = draw_headline(draw, headline, round(150 * s), w, round(112 * s), head_face)
    sub_font = ImageFont.truetype(sub_face[0], round(50 * s), index=sub_face[1])
    tw = draw.textlength(sub, font=sub_font)
    draw.text(((w - tw) / 2, y + round(24 * s)), sub, font=sub_font, fill=SUB)

    screen = Image.open(RAW / f'{raw_name}.png').convert('RGB')
    sw = round(w * 0.80)
    sh = round(screen.height * sw / screen.width)
    screen = rounded(screen.resize((sw, sh), Image.LANCZOS), round(70 * s))
    top = y + round(150 * s)
    sx = (w - sw) // 2
    shadow = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (sx, top + round(20 * s), sx + sw, top + sh), round(70 * s),
        fill=(0, 0, 0, 150),
    )
    canvas = Image.alpha_composite(
        canvas, shadow.filter(ImageFilter.GaussianBlur(40 * s)),
    )
    border = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
    pad = max(2, round(6 * s))
    ImageDraw.Draw(border).rounded_rectangle(
        (sx - pad, top - pad, sx + sw + pad, top + sh + pad),
        round(70 * s) + pad, fill=(255, 255, 255, 40),
    )
    canvas = Image.alpha_composite(canvas, border)
    canvas.alpha_composite(screen, (sx, top))
    return canvas.convert('RGB')


def main():
    for locale, shots in SHOTS.items():
        for kind, size in SIZES.items():
            folder = OUT / kind / locale
            folder.mkdir(parents=True, exist_ok=True)
            for i, (raw, headline, sub) in enumerate(shots, 1):
                path = folder / f'{i:02d}_{raw}.png'
                compose(raw, headline, sub, size, locale).save(path)
                print(path.relative_to(HERE))


if __name__ == '__main__':
    main()
