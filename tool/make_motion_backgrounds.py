#!/usr/bin/env python3
"""Render the animated (motion) timeline backgrounds.

Original procedural art. Each background is a seamless 10 s loop: every time
dependence goes through theta = 2*pi*t/T with integer multipliers, so frame 300
equals frame 0.

Outputs (default: ../server/public/backgrounds):
  <id>.mp4            1920x1920 master
  <id>_preview.webp   216x384 animated (portrait crop)

The app crops the square master to the project's frame aspect on import, so
one file serves 9:16, 1:1, 16:9 and anything between at full resolution.
Keep the motion interesting across the whole square: any part may be shown.

Usage: python3 tool/make_motion_backgrounds.py [--only curtain,blob] [--out DIR]
"""

import argparse
import math
import os
import subprocess
import sys

import numpy as np

FPS = 30
SECONDS = 10
FRAMES = FPS * SECONDS
N = 768  # compute resolution of the square master
TAU = 2 * math.pi

# Pixel grid in [0,1], v grows downward.
_ax = (np.arange(N, dtype=np.float32) + 0.5) / N
U, V = np.meshgrid(_ax, _ax)


def _rgb(*parts):
    return np.stack(parts, axis=-1)


def _mix(a, b, t):
    t = t[..., None]
    return a * (1 - t) + b * t


def _smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- curtain
def curtain(th):
    folds = 14.0
    # Hangs from the top: sway grows toward the hem.
    sway = (0.30 * np.sin(th + U * 3.0) + 0.12 * np.sin(2 * th - U * 5.0 + 1.3)) * V**1.6
    ph = TAU * folds * U + sway * 4.0 + 0.25 * np.sin(TAU * 2 * V + th)
    # Velvet folds: broad soft ridges with a slight asymmetric second harmonic.
    fold = np.sin(ph) + 0.25 * np.sin(2 * ph + 0.8)
    fold = (fold + 1.25) / 2.5
    shade = 0.30 + 0.70 * fold**1.2
    spec = np.clip(np.sin(ph - 0.5), 0, 1) ** 4 * 0.10
    base = np.array([0.66, 0.03, 0.06], np.float32)
    col = base[None, None, :] * shade[..., None] + spec[..., None] * np.array([0.9, 0.25, 0.25])
    # Darker top (valance shadow) and gentle vignette.
    col *= (0.55 + 0.45 * _smooth(0.0, 0.35, V))[..., None]
    col *= (0.75 + 0.25 * (1 - (2 * U - 1) ** 2))[..., None]
    return col


# ---------------------------------------------------------------- organic
def organic(th):
    x, y = U * 3.0, V * 3.0
    wx = x + 0.55 * np.sin(y * 1.7 + np.sin(th) * 0.9 + 0.4) + 0.25 * np.sin(1.3 * y + th)
    wy = y + 0.55 * np.sin(x * 1.5 + np.cos(th) * 0.9 + 1.1) + 0.25 * np.cos(1.1 * x - th)
    f = (
        np.sin(wx * 1.9 + wy * 0.7 + th)
        + 0.6 * np.sin(wx * -1.1 + wy * 2.3 - 2 * th + 0.8)
        + 0.35 * np.sin((wx + wy) * 3.1 + th)
    )
    f = 0.5 + 0.5 * np.tanh(f * 0.8)
    light = np.array([0.93, 0.90, 0.83], np.float32)
    dark = np.array([0.80, 0.74, 0.64], np.float32)
    col = _mix(dark, light, f)
    sheen = np.exp(-((np.sin(wx * 1.3 - wy * 0.9 + th) * 2.2) ** 2)) * 0.025
    return col + sheen[..., None]


# ---------------------------------------------------------------- blob
def blob(th):
    blobs = [
        # cx, cy, ax, ay, fx, fy, phase, radius, color
        (0.50, 0.50, 0.22, 0.28, 1, 2, 0.0, 0.30, (1.00, 0.70, 0.48)),
        (0.30, 0.35, 0.18, 0.20, 2, 1, 1.7, 0.24, (0.98, 0.52, 0.72)),
        (0.70, 0.65, 0.20, 0.18, 1, 1, 3.1, 0.26, (0.86, 0.58, 0.96)),
        (0.45, 0.75, 0.25, 0.15, 1, 2, 4.4, 0.22, (1.00, 0.80, 0.60)),
        (0.65, 0.25, 0.15, 0.22, 2, 1, 5.5, 0.20, (0.99, 0.62, 0.62)),
    ]
    base = np.array([0.96, 0.62, 0.78], np.float32)
    col = np.broadcast_to(base, (N, N, 3)).copy()
    field = np.zeros((N, N), np.float32)
    for cx, cy, ax, ay, fx, fy, p, r, c in blobs:
        bx = cx + ax * math.sin(fx * th + p)
        by = cy + ay * math.cos(fy * th + p * 0.7)
        d2 = (U - bx) ** 2 + (V - by) ** 2
        w = np.exp(-d2 / (r * r))
        field += w
        col = _mix(col, np.array(c, np.float32), w * 0.85)
    # Soft lava-lamp rim where blobs merge.
    rim = _smooth(0.55, 0.9, field) * (1 - _smooth(0.9, 1.4, field))
    return col + rim[..., None] * 0.06


# ---------------------------------------------------------------- underwater
_rng = np.random.default_rng(7)
_BUBBLES = [
    (
        _rng.uniform(0.05, 0.95),  # x
        _rng.uniform(0, 1),  # y offset
        int(_rng.integers(1, 3)),  # loops per 10 s (integer → seamless)
        _rng.uniform(0.003, 0.009),  # radius
        _rng.uniform(0, TAU),
    )
    for _ in range(26)
]


def underwater(th):
    top = np.array([0.10, 0.55, 0.72], np.float32)
    bottom = np.array([0.02, 0.12, 0.30], np.float32)
    col = _mix(top, bottom, _smooth(0.0, 1.0, V))
    # Light shafts from the surface, swaying.
    rays = np.zeros((N, N), np.float32)
    for k, (x0, w, f, p) in enumerate([(0.25, 0.05, 1, 0.0), (0.45, 0.035, 1, 2.0), (0.62, 0.06, 2, 4.0), (0.80, 0.04, 1, 1.0)]):
        cx = x0 + 0.04 * math.sin(f * th + p) + (V - 0.0) * 0.12
        rays += np.exp(-((U - cx) / w) ** 2) * (0.5 + 0.5 * math.sin(th + p))
    rays *= (1 - _smooth(0.0, 0.95, V)) * 0.22
    # Caustic shimmer near the surface: three warped wave fronts, bright where they cancel.
    px, py = U * 9.0, V * 9.0
    wx = px + 0.6 * np.sin(py * 0.9 + th)
    wy = py + 0.6 * np.sin(px * 0.8 - th)
    f = (
        np.sin(wx * 1.00 + th)
        + np.sin(wx * -0.50 + wy * 0.87 + 2 * th + 1.0)
        + np.sin(wx * -0.50 - wy * 0.87 - th + 2.0)
    )
    caustic = np.exp(-((f * 1.6) ** 2)) * (1 - _smooth(0.0, 0.5, V)) * 0.16
    col = col + (rays + caustic)[..., None] * np.array([0.75, 0.95, 1.0])
    # Rising bubbles.
    for x, y0, loops, r, p in _BUBBLES:
        y = (y0 - loops * th / TAU) % 1.0 * 1.1 - 0.05
        bx = x + 0.012 * math.sin(3 * th + p)
        d = np.sqrt((U - bx) ** 2 + (V - y) ** 2)
        ring = np.exp(-(((d - r) / (r * 0.35)) ** 2)) * 0.35 + np.exp(-(d / (r * 0.6)) ** 2) * 0.08
        col = col + ring[..., None]
    return col


# ---------------------------------------------------------------- gradient
def gradient(th):
    top = np.array([0.04, 0.04, 0.06], np.float32)
    bottom = np.array([0.22, 0.09, 0.40], np.float32)
    col = _mix(top, bottom, _smooth(-0.1, 1.05, V))
    glows = [
        (0.30, 0.80, 0.18, 0.08, 1, 0.0, 0.45, (0.55, 0.15, 0.60)),
        (0.75, 0.60, 0.15, 0.10, 1, 2.2, 0.40, (0.20, 0.18, 0.65)),
        (0.55, 0.30, 0.20, 0.06, 2, 4.0, 0.35, (0.35, 0.10, 0.45)),
    ]
    for cx, cy, ax, ay, f, p, r, c in glows:
        gx = cx + ax * math.sin(f * th + p)
        gy = cy + ay * math.cos(th + p)
        w = np.exp(-((U - gx) ** 2 + (V - gy) ** 2) / (r * r)) * 0.55
        col = col + w[..., None] * np.array(c, np.float32)
    return col


RENDERERS = {
    "curtain": curtain,
    "organic": organic,
    "blob": blob,
    "underwater": underwater,
    "gradient": gradient,
}


def encode(name, render, out_dir):
    m = 1920
    graph = (
        f"[0:v]scale={m}:{m}:flags=bicubic,noise=alls=2:allf=u,format=yuv420p,split=2[a][b];"
        f"[b]crop=1080:1920,scale=216:384:flags=lanczos,fps=12[w]"
    )
    x264 = ["-c:v", "libx264", "-preset", "slow", "-crf", "21", "-tune", "grain",
            "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-g", "60", "-an"]
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{N}x{N}", "-r", str(FPS), "-i", "-",
        "-filter_complex", graph,
        "-map", "[a]", *x264, os.path.join(out_dir, f"{name}.mp4"),
        "-map", "[w]", "-c:v", "libwebp_anim", "-loop", "0", "-quality", "90",
        "-compression_level", "6", os.path.join(out_dir, f"{name}_preview.webp"),
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    for i in range(FRAMES):
        th = TAU * i / FRAMES
        img = np.clip(render(th), 0, 1)
        proc.stdin.write((img * 255 + 0.5).astype(np.uint8).tobytes())
    proc.stdin.close()
    if proc.wait() != 0:
        sys.exit(f"ffmpeg failed for {name}")


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(here, "..", "..", "server", "public", "backgrounds"))
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    names = [n for n in args.only.split(",") if n] or list(RENDERERS)
    os.makedirs(args.out, exist_ok=True)
    for name in names:
        print(f"rendering motion_{name} …", flush=True)
        encode(f"motion_{name}", RENDERERS[name], args.out)
    print("done")


if __name__ == "__main__":
    main()
