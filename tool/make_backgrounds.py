#!/usr/bin/env python3
"""Render the still timeline backgrounds (original procedural art).

Outputs (default: ../server/public/backgrounds):
  <name>.jpg          1920x1920 master
  <name>_preview.jpg  360x640 (portrait center crop) for the picker grid

The app crops the square master to the project's frame aspect on import, so
patterns must read well from any centered crop: no borders or corner-only art.
The five motion names (curtain, organic, blob, underwater, gradient) take the
first frame of make_motion_backgrounds.py.

Usage: python3 tool/make_backgrounds.py [--only stars,dots] [--out DIR]
"""

import argparse
import math
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

S = 1920
_ax = (np.arange(S, dtype=np.float32) + 0.5)
X, Y = np.meshgrid(_ax, _ax)  # pixels, Y grows downward
C = S / 2


def rgb(hexstr):
    h = hexstr.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


def fill(color):
    return np.broadcast_to(rgb(color), (S, S, 3)).copy()


def mix(a, b, t):
    t = np.asarray(t, np.float32)
    if t.ndim == 2:
        t = t[..., None]
    return a * (1 - t) + b * t


def aa_line(dist, width):
    """Antialiased coverage for a line of [width] px given distance in px."""
    return np.clip(width / 2 + 0.5 - np.abs(dist), 0, 1)


def noise(seed, blur=0.0, scale=1.0):
    rng = np.random.default_rng(seed)
    n = rng.standard_normal((S, S)).astype(np.float32)
    if blur > 0:
        im = Image.fromarray(((n * 40) + 128).clip(0, 255).astype(np.uint8))
        im = im.filter(ImageFilter.GaussianBlur(blur))
        n = (np.asarray(im, np.float32) - 128) / 40
        n /= max(n.std(), 1e-6)
    return n * scale


def vignette(img, amount=0.18):
    r = np.sqrt((X - C) ** 2 + (Y - C) ** 2) / (C * 1.414)
    return img * (1 - amount * r**2)[..., None]


# ------------------------------------------------------------------ patterns
def industrial():
    # Brushed steel: long horizontal streaks and a soft light band.
    rng = np.random.default_rng(3)
    small = rng.standard_normal((S, S // 32)).astype(np.float32)
    streak = np.asarray(
        Image.fromarray(((small * 40) + 128).clip(0, 255).astype(np.uint8)).resize((S, S), Image.BICUBIC),
        np.float32,
    )
    streak = (streak - 128) / 40 + noise(4, scale=0.35)
    band = 0.10 * np.exp(-(((Y - S * 0.42) / (S * 0.30)) ** 2))
    base = 0.56 + 0.022 * streak + band
    img = np.stack([base * 0.97, base * 0.99, base * 1.02], -1)
    return vignette(img, 0.25)


def pinstripe():
    img = fill("#d7dde6")
    period = 26
    d = (X % period) - period / 2
    img = mix(img, rgb("#b9c2cf"), aa_line(d, 2))
    return img


def stars():
    img = mix(rgb("#050812"), rgb("#121a33"), (Y / S) ** 1.4)
    rng = np.random.default_rng(11)
    out = img.copy()
    for _ in range(900):
        x, y = rng.uniform(0, S, 2)
        r = rng.choice([0.8, 1.1, 1.6, 2.4], p=[0.55, 0.28, 0.13, 0.04])
        b = rng.uniform(0.35, 1.0)
        x0, x1 = int(max(x - 12, 0)), int(min(x + 13, S))
        y0, y1 = int(max(y - 12, 0)), int(min(y + 13, S))
        dx = X[y0:y1, x0:x1] - x
        dy = Y[y0:y1, x0:x1] - y
        d2 = dx * dx + dy * dy
        g = b * (np.exp(-d2 / (r * r)) + 0.15 * np.exp(-d2 / (r * r * 16)))
        tint = np.array([0.85, 0.9, 1.0]) if rng.random() < 0.7 else np.array([1.0, 0.92, 0.8])
        out[y0:y1, x0:x1] += g[..., None] * tint
    return out


def retro():
    # 70s rainbow arcs rising from below the center.
    cols = ["#f6e7cf", "#f2b48a", "#e8875c", "#d4603f", "#f2b48a", "#f6e7cf"]
    r = np.sqrt((X - C) ** 2 + (Y - S * 1.05) ** 2)
    band = S * 0.085
    idx = (r / band).astype(int)
    img = fill("#f6e7cf")
    palette = np.stack([rgb(c) for c in cols])
    ring = palette[np.clip(idx, 0, len(cols) - 1) % len(cols)]
    inside = (idx >= 4) & (idx < 4 + len(cols) * 2)
    ring = palette[((idx - 4) % len(cols)).clip(0)]
    img = np.where(inside[..., None], ring, img)
    # Soft paper grain.
    return img + noise(21, blur=0.7, scale=0.012)[..., None]


def paper():
    img = fill("#f4ecdd")
    fibers = noise(31, blur=1.5, scale=0.006) + noise(32, blur=14, scale=0.011)
    return img + fibers[..., None]


def _silk(light, dark, seed):
    u = (X + Y * 0.6) / S
    v = (Y - X * 0.3) / S
    f = (
        np.sin(u * 7.0 + 1.3 * np.sin(v * 3.0 + 0.4))
        + 0.5 * np.sin(u * 13.0 - v * 4.0 + 1.0)
        + 0.3 * np.sin(v * 9.0 + u * 2.0)
    )
    t = 0.5 + 0.5 * np.tanh(f * 0.9)
    img = mix(rgb(dark), rgb(light), t)
    sheen = np.exp(-((f - 1.1) * 2.2) ** 2) * 0.06
    return img + sheen[..., None] + noise(seed, blur=0.8, scale=0.006)[..., None]


def silk_orange():
    return _silk("#f6a25a", "#d9692a", 41)


def silk_beige():
    return _silk("#efe1c8", "#d3bf9f", 42)


def abstract():
    img = fill("#c41e3a")
    img = mix(img, rgb("#a3142d"), np.clip((X + Y) / (2 * S), 0, 1) * 0.6)
    # Thin light diagonals with varying spacing.
    rng = np.random.default_rng(5)
    d_axis = (X * 0.866 - Y * 0.5)
    for off in np.cumsum(rng.uniform(90, 260, 24)) - S * 0.9:
        img = mix(img, rgb("#f07a8c"), aa_line(d_axis - off, 1.6) * 0.55)
    return img


def checker():
    cell = 64
    u = (X - C + Y - C) / cell
    v = (X - C - Y + C) / cell
    odd = (np.floor(u) + np.floor(v)) % 2
    return mix(rgb("#ff6fa8"), rgb("#2fe0c8"), odd)


def circles():
    img = mix(rgb("#2a1145"), rgb("#1c0b31"), np.sqrt((X - C) ** 2 + (Y - C) ** 2) / S)
    r = np.sqrt((X - C) ** 2 + (Y - C) ** 2)
    period = 110
    d = (r % period) - period / 2
    return mix(img, rgb("#8a63c4"), aa_line(d, 2.2) * 0.7)


def cubes():
    # Isometric cubes: three shades of teal.
    s = 120.0
    h = s * math.sqrt(3) / 2
    # Map to nearest cube center among candidates via axial rounding.
    q = (X * math.sqrt(3) / 3 - Y / 3) / s
    r = (Y * 2 / 3) / s
    xq, zq = q, r
    yq = -xq - zq
    rx, ry, rz = np.round(xq), np.round(yq), np.round(zq)
    dx, dy, dz = np.abs(rx - xq), np.abs(ry - yq), np.abs(rz - zq)
    fx = (dx > dy) & (dx > dz)
    fy = (~fx) & (dy > dz)
    rx = np.where(fx, -ry - rz, rx)
    ry = np.where(fy, -rx - rz, ry)
    rz = -rx - ry
    cx = s * math.sqrt(3) * (rx + rz / 2)
    cy = s * 1.5 * rz
    ang = np.arctan2(Y - cy, X - cx)
    top = (ang < -math.pi / 6) & (ang > -5 * math.pi / 6)
    left = (ang >= math.pi / 2) | (ang <= -5 * math.pi / 6)
    img = np.where(top[..., None], rgb("#5fd0dc"), np.where(left[..., None], rgb("#1f9fb3"), rgb("#147a8c")))
    return img


def diagonal():
    # Harlequin: large diamonds in two maroons.
    w, hgt = 480.0, 640.0
    u = np.abs(((X - C) / w) % 1 - 0.5) + np.abs(((Y - C) / hgt) % 1 - 0.5)
    inside = u < 0.5
    img = np.where(inside[..., None], rgb("#6b111f"), rgb("#4a0a14"))
    return img


def dots():
    img = fill("#f2499a")
    period = 28
    dx = (X % period) - period / 2
    dy = (Y % period) - period / 2
    d = np.sqrt(dx * dx + dy * dy)
    return mix(img, rgb("#c22872"), np.clip(7.0 - d, 0, 1))


def _tri_grid(colors, size, seed):
    # Equilateral triangle lattice in skewed coordinates; each rhombus cell
    # splits into two triangles, each painted from the palette at random.
    k = size * math.sqrt(3) / 2
    b = Y / k
    a = X / size - b / 2
    ca, cb = np.floor(a), np.floor(b)
    upper = ((a - ca) + (b - cb)) > 1
    tri = (ca.astype(np.int64) * 2 + upper) * 7919 + cb.astype(np.int64) * 104729
    rng = np.random.default_rng(seed)
    lut = rng.integers(0, len(colors), 8192)
    pal = np.stack([rgb(c) for c in colors])
    return pal[lut[np.mod(tri, 8192)]]


def mosaic():
    return _tri_grid(["#f5c70a", "#f9a51b", "#f08a0c", "#fbd84a", "#ee7a0a"], 150, 7)


def triangles():
    return _tri_grid(["#2f7ad3", "#1f5aa6", "#3d91e8", "#173f7a", "#2766b8"], 160, 9)


def _motion_still(name):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import make_motion_backgrounds as mm
    img = np.clip(mm.RENDERERS[name](0.0), 0, 1)
    im = Image.fromarray((img * 255 + 0.5).astype(np.uint8)).resize((S, S), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255


RENDERERS = {
    "curtain": lambda: _motion_still("curtain"),
    "organic": lambda: _motion_still("organic"),
    "blob": lambda: _motion_still("blob"),
    "underwater": lambda: _motion_still("underwater"),
    "gradient": lambda: _motion_still("gradient"),
    "industrial": industrial,
    "pinstripe": pinstripe,
    "stars": stars,
    "retro": retro,
    "paper": paper,
    "silk_orange": silk_orange,
    "silk_beige": silk_beige,
    "abstract": abstract,
    "checker": checker,
    "circles": circles,
    "cubes": cubes,
    "diagonal": diagonal,
    "dots": dots,
    "mosaic": mosaic,
    "triangles": triangles,
}


def save(name, img, out_dir):
    arr = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    im = Image.fromarray(arr, "RGB")
    im.save(os.path.join(out_dir, f"{name}.jpg"), quality=90, subsampling=0, optimize=True)
    w = round(S * 9 / 16)
    left = (S - w) // 2
    prev = im.crop((left, 0, left + w, S)).resize((360, 640), Image.LANCZOS)
    prev.save(os.path.join(out_dir, f"{name}_preview.jpg"), quality=85, optimize=True)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(here, "..", "..", "server", "public", "backgrounds"))
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    names = [n for n in args.only.split(",") if n] or list(RENDERERS)
    os.makedirs(args.out, exist_ok=True)
    for name in names:
        print(f"rendering {name} …", flush=True)
        save(name, RENDERERS[name](), args.out)
    print("done")


if __name__ == "__main__":
    main()
