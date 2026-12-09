#!/usr/bin/env python3
"""Renders the "Made with EasyClip" ending clips bundled with the app.

The timeline's "+ 엔딩" chip appends one of these as a normal video clip
(the user can trim or delete it). One file per frame shape so the ending
fills the canvas instead of being letterboxed:

  assets/ending/ending_portrait.mp4   1080x1920 (9:16, 4:5)
  assets/ending/ending_square.mp4     1080x1080 (1:1)
  assets/ending/ending_landscape.mp4  1920x1080 (16:9)

Each is 2 s at 30 fps: the logo glows in and settles, then the wordmark
fades up. A silent AAC track keeps audio mixing uniform with other clips.

Run from client/:  python3 tool/make_ending_clips.py
Needs ffmpeg (libx264) and Pillow.
"""

from __future__ import annotations

import os
import subprocess
import tempfile

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LOGO = os.path.join(ROOT, "assets", "splash_logo.png")
FONT_BOLD = os.path.join(ROOT, "assets", "fonts", "SpaceGrotesk-Bold.ttf")
FONT_REG = os.path.join(ROOT, "assets", "fonts", "DMSans-Regular.ttf")
OUT_DIR = os.path.join(ROOT, "assets", "ending")

BG = (10, 1, 20)  # splash_logo's edge colour, so the logo blends in
GRADIENT = [(255, 79, 163), (176, 82, 230), (46, 156, 255)]  # icon pink→blue
DURATION = 2.0
FPS = 30

# name: (width, height, logo size, logo centre y, caption top y)
SHAPES = {
    "portrait": (1080, 1920, 600, 780, 1120),
    "square": (1080, 1080, 470, 400, 690),
    "landscape": (1920, 1080, 470, 400, 690),
}


def feathered_logo(size: int, path: str) -> None:
    """Logo with a soft round edge so its dark backdrop melts into BG."""
    logo = Image.open(LOGO).convert("RGBA").resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    px = mask.load()
    r = size / 2
    feather = size * 0.14
    for y in range(size):
        for x in range(size):
            d = ((x - r + 0.5) ** 2 + (y - r + 0.5) ** 2) ** 0.5
            a = (r - d) / feather
            px[x, y] = int(255 * max(0.0, min(1.0, a)))
    logo.putalpha(mask)
    logo.save(path)


def gradient_text(text: str, font: ImageFont.FreeTypeFont) -> Image.Image:
    left, top, right, bottom = font.getbbox(text)
    w, h = right - left + 8, bottom - top + 8
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).text((4 - left, 4 - top), text, font=font, fill=255)
    grad = Image.new("RGBA", (w, h))
    gp = grad.load()
    for x in range(w):
        t = x / max(1, w - 1)
        seg = min(len(GRADIENT) - 2, int(t * (len(GRADIENT) - 1)))
        lt = t * (len(GRADIENT) - 1) - seg
        a, b = GRADIENT[seg], GRADIENT[seg + 1]
        c = tuple(int(a[i] + (b[i] - a[i]) * lt) for i in range(3))
        for y in range(h):
            gp[x, y] = (*c, 255)
    grad.putalpha(mask)
    return grad


def caption(width: int, scale: float, path: str) -> int:
    """'Made with' over a gradient 'EasyClip'; returns the image height."""
    small = ImageFont.truetype(FONT_REG, int(46 * scale))
    big = ImageFont.truetype(FONT_BOLD, int(120 * scale))
    word = gradient_text("EasyClip", big)
    l, t, r, b = small.getbbox("Made with")
    sw, sh = r - l, b - t
    gap = int(18 * scale)
    h = sh + gap + word.height
    img = Image.new("RGBA", (width, h), (0, 0, 0, 0))
    ImageDraw.Draw(img).text(
        ((width - sw) // 2 - l, -t), "Made with", font=small, fill=(196, 182, 214, 255)
    )
    img.alpha_composite(word, ((width - word.width) // 2, sh + gap))
    img.save(path)
    return h


def render(name: str, tmp: str) -> None:
    w, h, logo_size, logo_cy, cap_y = SHAPES[name]
    scale = logo_size / 600
    logo_png = os.path.join(tmp, f"logo_{name}.png")
    cap_png = os.path.join(tmp, f"cap_{name}.png")
    feathered_logo(logo_size, logo_png)
    caption(w, max(scale, 0.85), cap_png)
    out = os.path.join(OUT_DIR, f"ending_{name}.mp4")
    bg_hex = "0x%02X%02X%02X" % BG
    # Logo: scale 0.84→1 with ease-out over 0.7 s, alpha in over 0.5 s.
    # Caption: alpha in 0.55→1.05 s while sliding up 24 px.
    grow = "(0.84+0.16*(1-pow(1-min(1,t/0.7),3)))"
    filt = (
        f"[1:v]format=rgba,scale=w='{logo_size}*{grow}':h='{logo_size}*{grow}'"
        f":eval=frame,fade=t=in:st=0:d=0.5:alpha=1[logo];"
        f"[2:v]format=rgba,fade=t=in:st=0.55:d=0.5:alpha=1[cap];"
        f"[0:v][logo]overlay=x='(W-w)/2':y='{logo_cy}-h/2':eval=frame[bg1];"
        f"[bg1][cap]overlay=x=0:y='{cap_y}+24*(1-min(1,max(0,(t-0.55)/0.5)))'"
        f":eval=frame,format=yuv420p[v]"
    )
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-f", "lavfi", "-i", f"color=c={bg_hex}:s={w}x{h}:r={FPS}:d={DURATION}",
        "-loop", "1", "-framerate", str(FPS), "-t", str(DURATION), "-i", logo_png,
        "-loop", "1", "-framerate", str(FPS), "-t", str(DURATION), "-i", cap_png,
        "-f", "lavfi", "-t", str(DURATION), "-i", "anullsrc=r=44100:cl=stereo",
        "-filter_complex", filt, "-map", "[v]", "-map", "3:a",
        "-c:v", "libx264", "-profile:v", "high", "-preset", "slow", "-crf", "20",
        "-pix_fmt", "yuv420p", "-r", str(FPS),
        "-c:a", "aac", "-b:a", "64k", "-shortest", "-movflags", "+faststart",
        out,
    ]
    subprocess.run(cmd, check=True)
    print(f"wrote {out} ({os.path.getsize(out) // 1024} KB)")


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for name in SHAPES:
            render(name, tmp)


if __name__ == "__main__":
    main()
