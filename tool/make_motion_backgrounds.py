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


def _use_grid(size):
    """Pixel grid in [0,1], v grows downward."""
    global N, U, V
    N = size
    ax = (np.arange(N, dtype=np.float32) + 0.5) / N
    U, V = np.meshgrid(ax, ax)


_use_grid(N)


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


# ================================================================ particles
# Everything below is drawn on a finer grid (FINE): stars and flakes are small.


def _window(x, y, reach):
    """Slices of the pixels within [reach] of (x, y) and their offsets."""
    x0, x1 = int(max(0, (x - reach) * N)), int(min(N, (x + reach) * N + 1))
    y0, y1 = int(max(0, (y - reach) * N)), int(min(N, (y + reach) * N + 1))
    if x0 >= x1 or y0 >= y1:
        return None
    s = (slice(y0, y1), slice(x0, x1))
    return s, U[s] - x, V[s] - y


def _glow(img, x, y, r, color, a):
    """Adds a soft light."""
    w = _window(x, y, 2.6 * r)
    if w is None:
        return
    s, dx, dy = w
    k = np.exp(-(dx * dx + dy * dy) / (r * r)) * a
    img[s] += k[..., None] * np.asarray(color, np.float32)


def _disc(img, x, y, r, color, a, soft=0.12, rim=0.0):
    """Lays a round shape over, brighter at its [rim] like an unsharp light."""
    w = _window(x, y, r * (1 + soft))
    if w is None:
        return
    s, dx, dy = w
    d = np.sqrt(dx * dx + dy * dy) / r
    k = (1 - _smooth(1 - soft, 1 + soft, d)) * a * (1 + rim * _smooth(0.6, 1.0, d))
    img[s] = _mix(img[s], np.asarray(color, np.float32), np.clip(k, 0, 1))


def _sheet(img, x, y, w, h, turn, color, a, petal=False):
    """Lays a turned rectangle (paper) or a [petal] over."""
    win = _window(x, y, max(w, h) * 1.3)
    if win is None:
        return
    s, dx, dy = win
    c, n = math.cos(turn), math.sin(turn)
    p, q = (dx * c + dy * n) / w, (-dx * n + dy * c) / max(h, 1e-4)
    if petal:
        # Pointed at one end, with a notch in the other.
        d = np.sqrt((q * (1.15 + 0.45 * p)) ** 2 + p * p) + 0.35 * np.exp(-((q / 0.16) ** 2)) * _smooth(0.45, 1.0, p)
        k = 1 - _smooth(0.86, 1.0, d)
        shade = (0.86 + 0.14 * p)[..., None]
    else:
        edge = 1.5 / N / max(min(w, h), 1e-4)
        k = (1 - _smooth(1 - edge, 1 + edge, np.abs(p))) * (1 - _smooth(1 - edge, 1 + edge, np.abs(q)))
        shade = 1.0
    img[s] = _mix(img[s], np.clip(np.asarray(color, np.float32) * shade, 0, 1) * np.ones_like(img[s]), k * a)


def _rows(seed, count, *ranges):
    """[count] particles with one random value of each range."""
    rng = np.random.default_rng(seed)
    return [tuple(float(rng.uniform(a, b)) for a, b in ranges) for _ in range(count)]


def _sky(*stops):
    """Vertical gradient through (height, color)."""
    out = np.zeros((N, N, 3), np.float32)
    ys = [h for h, _ in stops]
    for c in range(3):
        out[..., c] = np.interp(V[:, :1], ys, [col[c] for _, col in stops])
    return out


_noises = {}


def _noise(seed, rough):
    """Cloudy texture, 0-1, that joins itself on every side."""
    key = (seed, rough, N)
    if key not in _noises:
        rng = np.random.default_rng(seed)
        fx, fy = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N)
        k = np.sqrt(fx * fx + fy * fy)
        k[0, 0] = 1
        tex = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * k**-rough * (k > 0.5) * (k < 60)).real
        lo, hi = np.percentile(tex, [1, 99])
        _noises[key] = np.clip((tex - lo) / (hi - lo), 0, 1).astype(np.float32)
    return _noises[key]


def _moved(tex, dx, dy):
    """[tex] moved by parts of its size, between pixels too."""
    x, y = dx * N, dy * N
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    a = np.roll(tex, (iy, ix), (0, 1))
    a = a * (1 - fx) + np.roll(a, 1, 1) * fx
    return a * (1 - fy) + np.roll(a, 1, 0) * fy


def _fall(y0, loops, th, margin=0.08):
    """Height of something that falls [loops] whole times; from above to below
    the picture."""
    return (y0 + loops * th / TAU) % 1.0 * (1 + 2 * margin) - margin


# ---------------------------------------------------------------- stars
_STARS = _rows(11, 420, (0, 1), (0, 1), (0.0009, 0.0022), (0, TAU), (1, 4.99), (0, 1))


def _starry(col, th, strength=1.0):
    for x, y, r, p, f, tint in _STARS:
        tw = 0.55 + 0.45 * math.sin(int(f) * th + p)
        big = tint > 0.93
        c = (1.0, 0.86, 0.72) if tint < 0.25 else (0.80, 0.90, 1.0)
        _glow(col, x, y, r * (1.6 if big else 1), c, strength * tw * (1.3 if big else 0.8))
        if big:
            _glow(col, x, y, r * 7, c, strength * tw * 0.10)


def stars(th):
    col = _sky((0, (0.015, 0.02, 0.07)), (0.6, (0.05, 0.05, 0.17)), (1, (0.14, 0.08, 0.24)))
    band = np.exp(-(((U - V * 0.75 - 0.12) / 0.20) ** 2))
    dust = _moved(_noise(3, 1.7), 0.04 * math.cos(th), 0.04 * math.sin(th))
    gas = _moved(_noise(4, 1.9), -0.05 * math.sin(th), 0.03 * math.cos(th))
    col += (band * dust**1.6)[..., None] * np.array([0.26, 0.22, 0.42], np.float32)
    col += (band * gas**3)[..., None] * np.array([0.30, 0.13, 0.26], np.float32)
    _starry(col, th)
    # Shooting stars, each once in the loop.
    for at, x, y, dx, dy in ((0.18, 0.25, 0.18, 0.30, 0.16), (0.63, 0.78, 0.30, -0.28, 0.20)):
        t = (th / TAU - at) / 0.09
        if 0 < t < 1:
            fade = math.sin(math.pi * t)
            for k in range(46):
                s = t - k * 0.007
                if s > 0:
                    _glow(col, x + dx * s, y + dy * s, 0.0022 * (1 - k / 60), (0.9, 0.95, 1), fade * 0.55 * (1 - k / 46) ** 1.5)
    return col


# ---------------------------------------------------------------- aurora
def aurora(th):
    col = _sky((0, (0.01, 0.03, 0.09)), (0.7, (0.02, 0.09, 0.15)), (1, (0.02, 0.05, 0.09)))
    _starry(col, th, 0.55)
    for y0, h, f, p, a, low, high in (
        (0.66, 0.34, 1, 0.0, 1.05, (0.10, 0.95, 0.55), (0.35, 0.20, 0.85)),
        (0.50, 0.30, -1, 2.1, 0.80, (0.05, 0.85, 0.70), (0.60, 0.18, 0.75)),
        (0.80, 0.26, 1, 4.0, 0.52, (0.25, 1.00, 0.45), (0.10, 0.45, 0.80)),
    ):
        foot = y0 + 0.09 * np.sin(TAU * U * 0.9 + f * th + p) + 0.035 * np.sin(TAU * U * 2.3 - f * th + p * 2)
        up = (foot - V) / h
        rays = 0.62 + 0.24 * np.sin(TAU * U * 7 + 2.2 * np.sin(TAU * U * 1.7 + f * th) + p) + 0.14 * np.sin(TAU * U * 19 + 1.5 * np.sin(TAU * U * 3 - th))
        light = np.where(up > 0, np.exp(-up * 2.3) * (1 - np.exp(-up * 14)), 0) * rays * a
        light *= 0.8 + 0.2 * np.sin(TAU * U * 1.1 - f * th + p)
        col += light[..., None] * _mix(np.array(low, np.float32), np.array(high, np.float32), np.clip(up, 0, 1))
    return col


# ---------------------------------------------------------------- sunset
def sunset(th):
    # Sun and horizon lie below the middle, where people put their text.
    hz = 0.74
    col = _sky((0, (0.20, 0.10, 0.32)), (0.42, (0.58, 0.20, 0.36)), (0.63, (0.92, 0.43, 0.26)), (hz, (1.0, 0.70, 0.34)), (1, (1.0, 0.70, 0.34)))
    haze = _moved(_noise(8, 2.0), 0.05 * math.sin(th), 0.0)
    streaks = np.repeat(haze[:, ::1][(np.arange(N) * 3) % N], 1, 0)
    col = _mix(col, np.array([0.45, 0.16, 0.34], np.float32), _smooth(0.52, 0.85, streaks) * 0.45 * _smooth(0.05, 0.2, V) * (1 - _smooth(0.60, 0.72, V)))
    d = np.sqrt((U - 0.5) ** 2 + (V - 0.655) ** 2)
    col += np.exp(-((d / 0.24) ** 2))[..., None] * np.array([0.32, 0.20, 0.06], np.float32)
    col = _mix(col, np.array([1.0, 0.92, 0.66], np.float32), 1 - _smooth(0.072, 0.078, d))
    # Water, in perspective.
    deep = np.clip((V - hz) / (1 - hz), 0, 1)
    z = 1 / (deep + 0.055)
    sea = _mix(np.array([0.72, 0.32, 0.30], np.float32), np.array([0.10, 0.06, 0.20], np.float32), deep**0.55)
    w = np.sin(z * 5.0 + 3 * th + 1.8 * np.sin((U - 0.5) * z * 1.6 + th)) + 0.7 * np.sin(z * 8.3 + 4 * th + 2.2 * np.sin((U - 0.5) * z * 2.9 - 2 * th + 1))
    w = w + 0.5 * np.sin((U - 0.5) * z * 7 + z * 3 - 3 * th)
    path = np.exp(-(((U - 0.5) / (0.055 + 0.20 * deep)) ** 2))
    glint = _smooth(0.25, 1.5, w)
    sea += (glint * path * (1.0 - 0.45 * deep))[..., None] * np.array([1.0, 0.62, 0.30], np.float32)
    sea += (_smooth(0.6, 1.9, w) * 0.16)[..., None] * np.array([0.95, 0.45, 0.42], np.float32)
    return _mix(col, sea, _smooth(hz - 0.001, hz + 0.002, V))


# ---------------------------------------------------------------- city lights
_CITY = _rows(21, 58, (0, 1), (0, 1), (0.028, 0.085), (0, TAU), (0, 1), (0.14, 0.42))
_CITY_COLORS = [(1.0, 0.72, 0.32), (1.0, 0.48, 0.30), (0.42, 0.62, 1.0), (1.0, 0.86, 0.62), (0.85, 0.35, 0.70), (0.30, 0.80, 0.85)]


def _city(col, th, strength=1.0):
    for i, (x, y, r, p, c, a) in enumerate(_CITY):
        pulse = 0.68 + 0.32 * math.sin((1 + i % 3) * th + p)
        _disc(col, x + 0.030 * math.sin(th + p), y + 0.022 * math.cos(th + 2 * p), r, _CITY_COLORS[int(c * 6) % 6], a * pulse * strength, soft=0.07, rim=0.5)


def city(th):
    col = _sky((0, (0.03, 0.03, 0.09)), (1, (0.12, 0.05, 0.15)))
    _city(col, th)
    return col


# ---------------------------------------------------------------- gold dust
_GOLD = _rows(31, 330, (0, 1), (0, 1), (0.0010, 0.0036), (0, TAU), (1, 2.99), (0.01, 0.05), (2, 7.99))


def gold(th):
    col = _sky((0, (0.05, 0.03, 0.02)), (0.55, (0.13, 0.07, 0.03)), (1, (0.07, 0.04, 0.02)))
    for x, y, r, f, p in ((0.25, 0.75, 0.36, 1, 0), (0.75, 0.35, 0.40, 1, 2.4), (0.55, 0.95, 0.30, 1, 4.1)):
        _glow(col, x + 0.10 * math.sin(f * th + p), y + 0.06 * math.cos(th + p), r, (0.42, 0.24, 0.07), 0.62)
    for x, y, r, p, loops, sway, f in _GOLD:
        yy = 1 - _fall(y, int(loops), th)
        xx = x + sway * math.sin(th + p)
        tw = max(0.0, math.sin(int(f) * th + p)) ** 2
        _glow(col, xx, yy, r, (1.0, 0.80, 0.42), 0.35 + 0.95 * tw)
        if r > 0.0030:
            _glow(col, xx, yy, r * 6, (1.0, 0.62, 0.22), 0.05 + 0.16 * tw)
    return col


# ---------------------------------------------------------------- snow
_SNOW = _rows(41, 300, (0, 1), (0, 1), (0, 1), (0, TAU), (0.01, 0.05))


def snow(th):
    col = _sky((0, (0.05, 0.10, 0.24)), (0.7, (0.17, 0.29, 0.50)), (1, (0.33, 0.46, 0.66)))
    mist = _moved(_noise(5, 2.1), 0.06 * math.sin(th), 0.03 * math.cos(th))
    col += (mist * 0.10)[..., None]
    for x, y, near, p, sway in _SNOW:
        loops = 1 if near < 0.6 else 2 if near < 0.93 else 3
        r = 0.0020 + 0.0052 * near**2 + (0.012 if near > 0.965 else 0)
        a = 0.35 if near > 0.965 else 0.45 + 0.5 * near
        _glow(col, x + sway * math.sin(th * (1 + int(near * 2)) + p), _fall(y, loops, th), r, (0.92, 0.96, 1.0), a)
    return col


# ---------------------------------------------------------------- petals
_PETALS = _rows(51, 58, (0, 1), (0, 1), (0.010, 0.026), (0, TAU), (1, 2.99), (0.03, 0.09), (0, 1))


def petals(th):
    col = _sky((0, (0.30, 0.13, 0.30)), (0.5, (0.62, 0.28, 0.43)), (1, (0.86, 0.50, 0.55)))
    for i, (x, y, r, p, a) in enumerate(_rows(52, 16, (0, 1), (0, 1), (0.05, 0.13), (0, TAU), (0.10, 0.22))):
        _disc(col, x + 0.03 * math.sin(th + p), y + 0.03 * math.cos(th + p), r, (1.0, 0.72, 0.80), a, soft=0.35)
    for x, y, r, p, loops, sway, tone in sorted(_PETALS, key=lambda q: q[2]):
        n = int(loops)
        # Drifts one whole width per loop of the picture, or none.
        xx = (x + (th / TAU if tone > 0.35 else 0) + sway * math.sin(n * th + p)) % 1.0 * 1.1 - 0.05
        flat = 0.30 + 0.70 * abs(math.cos(n * th + p))
        turn = p + 0.9 * math.sin(n * th + p) + (th if tone > 0.6 else -th)
        color = (1.0, 0.78 + 0.14 * tone, 0.86 + 0.08 * tone)
        _sheet(col, xx, _fall(y, n, th), r, r * 0.72 * flat, turn, color, 0.92, petal=True)
    return col


# ---------------------------------------------------------------- rain
_RAIN = _rows(61, 260, (0, 1), (0, 1), (0.03, 0.10), (7, 13.99), (0.10, 0.34))
_DROPS = _rows(62, 150, (0, 1), (0, 1), (0.0025, 0.0085), (0, TAU))


def rain(th):
    col = _sky((0, (0.05, 0.08, 0.13)), (1, (0.10, 0.15, 0.22)))
    _city(col, th, 0.55)
    for x, y, h, loops, a in _RAIN:
        yy = _fall(y, int(loops), th, 0.12)
        w = _window(x, yy, h)
        if w is None:
            continue
        s, dx, dy = w
        k = np.exp(-(((dx + dy * 0.06) / 0.0011) ** 2)) * _smooth(-h, h * 0.8, dy) * (1 - _smooth(h * 0.8, h, dy)) * a
        col[s] += k[..., None] * np.array([0.70, 0.82, 0.95], np.float32)
    # Drops on the glass; now and then one runs down.
    for i, (x, y, r, p) in enumerate(_DROPS):
        yy = _fall(y, 1, th) if i % 9 == 0 else y
        w = _window(x, yy, r * 1.3)
        if w is None:
            continue
        s, dx, dy = w
        d = np.sqrt(dx * dx + (dy * 0.86) ** 2) / r
        body = 1 - _smooth(0.85, 1.0, d)
        lit = np.exp(-(((dx + r * 0.3) ** 2 + (dy + r * 0.35) ** 2) / (r * 0.28) ** 2))
        shade = 0.05 + 0.10 * np.clip(dy / r, 0, 1) + 0.55 * lit
        col[s] += (body * shade)[..., None] * np.array([0.8, 0.9, 1.0], np.float32)
    return col


# ---------------------------------------------------------------- fireflies
_FLIES = _rows(71, 64, (0, 1), (0.1, 1), (0.0016, 0.0034), (0, TAU), (0.03, 0.12), (0.02, 0.08), (1, 3.99))


def fireflies(th):
    col = _sky((0, (0.02, 0.07, 0.09)), (0.6, (0.03, 0.14, 0.11)), (1, (0.02, 0.07, 0.05)))
    leaves = _moved(_noise(9, 1.5), 0.012 * math.sin(th), 0.006 * math.cos(th))
    col *= (0.55 + 0.9 * leaves)[..., None]
    _glow(col, 0.5, 0.45, 0.42, (0.05, 0.16, 0.10), 0.7)
    # Grass, bending in the wind.
    for k, (h, dark) in enumerate(((0.80, 0.55), (0.87, 0.25))):
        bend = 0.010 * np.sin(th + U * 9 + k) * (1 - V) * 4
        u = U + bend
        blades = np.abs(np.sin(TAU * u * (23 + 9 * k))) ** 0.7 * 0.09 + np.abs(np.sin(TAU * u * (37 + 5 * k) + 1.3)) ** 0.7 * 0.06 + 0.03 * np.sin(TAU * u * 3 + k)
        col = _mix(col, np.array([0.01, 0.05, 0.04], np.float32) * dark, _smooth(h - 0.004, h + 0.004, V + blades - 0.07) * 0.92)
    for x, y, r, p, ax, ay, f in _FLIES:
        n = int(f)
        on = max(0.0, 0.5 + 0.5 * math.sin(n * th + p)) ** 1.5
        xx = x + ax * math.sin(th + p) + 0.012 * math.sin(3 * th + 2 * p)
        yy = y + ay * math.cos((1 + n % 2) * th + p)
        _glow(col, xx, yy, r * 7, (0.62, 0.95, 0.25), 0.26 * on)
        _glow(col, xx, yy, r, (1.0, 1.0, 0.62), 1.2 * on)
    return col


# ---------------------------------------------------------------- clouds
def clouds(th):
    col = _sky((0, (0.08, 0.27, 0.58)), (0.65, (0.24, 0.50, 0.78)), (1, (0.55, 0.72, 0.86)))
    go = th / TAU
    a = _moved(_noise(12, 1.95), go, 0.02 * math.sin(th))
    b = _moved(_noise(13, 1.75), go, -0.02 * math.sin(th))
    body = _smooth(0.50, 0.92, a * 0.72 + b * 0.36)
    # Thinner across the middle, or white text is lost in them.
    body = body * (0.30 + 0.70 * _smooth(0.05, 0.24, np.abs(V - 0.5)))
    lit = np.clip(0.5 + (body - np.roll(body, 14, 0)) * 1.5, 0, 1)
    cloud = _mix(np.array([0.58, 0.67, 0.80], np.float32), np.array([0.97, 0.98, 1.0], np.float32), lit)
    return _mix(col, cloud, body * 0.72)


# ---------------------------------------------------------------- mountains
def mountains(th):
    col = _sky((0, (0.12, 0.15, 0.36)), (0.42, (0.44, 0.29, 0.50)), (0.62, (0.93, 0.60, 0.52)), (1, (0.98, 0.72, 0.58)))
    _glow(col, 0.66, 0.54, 0.17, (0.40, 0.26, 0.12), 0.8)
    go = th / TAU
    mist = _moved(_noise(14, 2.0), go, 0.0)
    # Far ones pass slower: their outline repeats within the picture.
    for k, (h, size, repeat, color) in enumerate((
        (0.57, 0.050, 0, (0.55, 0.42, 0.60)),
        (0.66, 0.065, 4, (0.36, 0.32, 0.53)),
        (0.77, 0.080, 2, (0.19, 0.22, 0.42)),
        (0.89, 0.085, 1, (0.07, 0.11, 0.25)),
    )):
        u = U + (go / repeat if repeat else 0.01 * math.sin(th))
        m = repeat or 1
        ridge = sum(
            np.abs(((u * m * f + p) % 1.0) * 2 - 1) * w
            for f, p, w in ((1, 0.13 * k, 0.9), (3, 0.37 * k + 0.2, 0.55), (7, 0.71 * k, 0.24), (17, 0.29 * k, 0.10), (41, 0.5 * k, 0.04))
        )
        top = h - (ridge - 0.9) * size * 1.6
        fog = _smooth(-0.08, 0.16, V - h) * (0.55 - 0.09 * k) * (0.6 + 0.8 * mist)
        body = _mix(np.array(color, np.float32), np.array([0.93, 0.64, 0.62], np.float32), np.clip(fog, 0, 1))
        col = _mix(col, body, _smooth(-0.0012, 0.0012, V - top))
    return col


# ---------------------------------------------------------------- embers
_EMBERS = _rows(81, 210, (0, 1), (0, 1), (0.0012, 0.0036), (0, TAU), (1, 3.99), (0.01, 0.06), (2, 8.99))


def embers(th):
    col = _sky((0, (0.03, 0.01, 0.02)), (0.6, (0.10, 0.03, 0.02)), (1, (0.30, 0.09, 0.02)))
    a = _moved(_noise(15, 1.8), 0.03 * math.sin(th), -th / TAU)
    b = _moved(_noise(16, 1.6), 0.04 * math.cos(th), -2 * th / TAU)
    heat = np.clip(a * 0.8 + b * 0.5 - 0.35, 0, 1) * _smooth(0.45, 1.05, V)
    col += heat[..., None] * np.array([1.1, 0.40, 0.08], np.float32)
    col += (heat**2.2)[..., None] * np.array([0.5, 0.55, 0.20], np.float32)
    for x, y, r, p, loops, sway, f in _EMBERS:
        yy = 1 - _fall(y, int(loops), th)
        xx = x + sway * math.sin(2 * th + p) + 0.4 * sway * math.sin(5 * th + 2 * p)
        life = _smooth(0.0, 0.25, yy) * (0.6 + 0.4 * math.sin(int(f) * th + p))
        _glow(col, xx, yy, r, (1.0, 0.66, 0.25), 1.25 * life)
        _glow(col, xx, yy, r * 5, (1.0, 0.28, 0.05), 0.20 * life)
    return col


# ---------------------------------------------------------------- neon grid
def neon(th):
    hz = 0.72
    col = _sky((0, (0.03, 0.01, 0.12)), (0.45, (0.17, 0.03, 0.30)), (hz, (0.55, 0.08, 0.45)), (1, (0.05, 0.01, 0.12)))
    for x, y, r, p, f, tint in _STARS[:150]:
        if y < 0.55:
            _glow(col, x, y, r, (0.9, 0.8, 1.0), 0.5 + 0.4 * math.sin(int(f) * th + p))
    d = np.sqrt((U - 0.5) ** 2 + (V - 0.67) ** 2)
    col += (np.exp(-((d / 0.30) ** 2)) * 0.42)[..., None] * np.array([1.0, 0.25, 0.55], np.float32)
    # The sun, cut by bars that sink through it.
    low = np.clip((V - 0.61) / (hz - 0.61), 0, 1)
    bars = np.sin(TAU * (low * 5.0 - 2 * th / TAU)) > 1 - 1.5 * low
    sun = (1 - _smooth(0.118, 0.121, d)) * np.where(bars, 0.0, 1.0)
    col = _mix(col, _mix(np.array([1.0, 0.82, 0.30], np.float32), np.array([1.0, 0.20, 0.55], np.float32), np.clip((V - 0.55) / 0.17, 0, 1)), sun)
    deep = np.clip((V - hz) / (1 - hz), 1e-3, 1)
    z = 1 / deep
    floor = _mix(np.array([0.36, 0.05, 0.38], np.float32), np.array([0.04, 0.01, 0.12], np.float32), deep**0.5)

    def lines(phase, per_pixel):
        off = np.abs((phase + 0.5) % 1.0 - 0.5) / np.maximum(per_pixel, 1e-5)
        fade = np.clip(0.5 / per_pixel, 0, 1)
        return (np.exp(-((off / 1.3) ** 2)) + 0.30 * np.exp(-off / 7)) * np.minimum(1, fade * 0.25)

    # Six rows come towards the viewer in one loop.
    across = lines(z * 1.6 + 6 * th / TAU, 1.6 * z * z / ((1 - hz) * N))
    along = lines((U - 0.5) * z * 4.0, 4.0 * z / N)
    grid = np.clip(across + along, 0, 1.3) * (0.35 + 0.65 * _smooth(0, 0.25, deep))
    floor += grid[..., None] * np.array([0.35, 0.80, 1.0], np.float32)
    col = _mix(col, floor, _smooth(hz - 0.001, hz + 0.001, V))
    return col + (np.exp(-(((V - hz) / 0.012) ** 2)) * 0.6)[..., None] * np.array([1.0, 0.55, 0.85], np.float32)


# ---------------------------------------------------------------- silk
def silk(th):
    x, y = U * 2.2, V * 2.2
    a = x + 0.55 * np.sin(1.6 * y + th) + 0.22 * np.sin(2.9 * y - 0.8 * x - th + 1)
    b = y + 0.45 * np.sin(1.4 * x - th + 0.6) + 0.20 * np.sin(2.6 * x + 1.1 * y + 2 * th)
    f = np.sin(2.4 * a + 1.7 * b + th) + 0.45 * np.sin(4.1 * a - 1.2 * b - th + 0.7)
    f = 0.5 + 0.5 * np.tanh(f * 0.9)
    col = _mix(np.array([0.30, 0.04, 0.10], np.float32), np.array([0.86, 0.32, 0.14], np.float32), f)
    shine = np.exp(-(((f - 0.80) / 0.09) ** 2)) * 0.32
    return col + shine[..., None] * np.array([1.0, 0.62, 0.36], np.float32)


# ---------------------------------------------------------------- confetti
_PAPERS = _rows(91, 110, (0, 1), (0, 1), (0.007, 0.015), (0, TAU), (1, 2.99), (0.01, 0.05), (0, 1), (2, 6.99))
_PAPER_COLORS = [(1.0, 0.36, 0.54), (1.0, 0.80, 0.25), (0.25, 0.82, 0.68), (0.32, 0.62, 0.95), (0.72, 0.52, 1.0), (1.0, 0.55, 0.28)]


def confetti(th):
    col = _sky((0, (0.16, 0.08, 0.38)), (1, (0.33, 0.12, 0.50)))
    for x, y, r, p, c in ((0.22, 0.20, 0.34, 0, (0.55, 0.15, 0.55)), (0.80, 0.55, 0.38, 2, (0.15, 0.25, 0.70)), (0.40, 0.92, 0.34, 4, (0.60, 0.15, 0.40))):
        _glow(col, x + 0.08 * math.sin(th + p), y + 0.05 * math.cos(th + p), r, c, 0.40 + 0.12 * math.sin(2 * th + p))
    for x, y, r, p, loops, sway, c, f in _PAPERS:
        n = int(loops)
        flip = math.cos(int(f) * th + p)
        color = np.array(_PAPER_COLORS[int(c * 6) % 6]) * (0.72 + 0.28 * abs(flip))
        _sheet(col, x + sway * math.sin(n * th + p), _fall(y, n, th), r, r * 0.62 * max(0.12, abs(flip)), p + n * th * (1 if c > 0.5 else -1), color, 0.96)
    return col


RENDERERS = {
    "curtain": curtain,
    "organic": organic,
    "blob": blob,
    "underwater": underwater,
    "gradient": gradient,
    "stars": stars,
    "aurora": aurora,
    "sunset": sunset,
    "city": city,
    "gold": gold,
    "snow": snow,
    "petals": petals,
    "rain": rain,
    "fireflies": fireflies,
    "clouds": clouds,
    "mountains": mountains,
    "embers": embers,
    "neon": neon,
    "silk": silk,
    "confetti": confetti,
}

# Drawn on the finer grid.
FINE = {"stars", "aurora", "sunset", "city", "gold", "snow", "petals", "rain", "fireflies", "clouds", "mountains", "embers", "neon", "silk", "confetti"}

# Many small moving things: squeezed harder, phones download the whole file.
BUSY = {"rain": 29, "embers": 26, "snow": 25, "confetti": 25, "gold": 25}


def encode(name, render, out_dir, crf=21):
    m = 1920
    graph = (
        f"[0:v]scale={m}:{m}:flags=bicubic,noise=alls=2:allf=u,format=yuv420p,split=2[a][b];"
        f"[b]crop=1080:1920,scale=216:384:flags=lanczos,fps=12[w]"
    )
    x264 = ["-c:v", "libx264", "-preset", "slow", "-crf", str(crf), "-tune", "grain",
            "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-g", "60", "-an"]
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{N}x{N}", "-r", str(FPS), "-i", "-",
        "-filter_complex", graph,
        "-map", "[a]", *x264, os.path.join(out_dir, f"{name}.mp4"),
        "-map", "[w]", "-c:v", "libwebp_anim", "-loop", "0", "-quality", "90" if crf == 21 else "70",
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
        _use_grid(1080 if name in FINE else 768)
        encode(f"motion_{name}", RENDERERS[name], args.out, BUSY.get(name, 21))
    print("done")


if __name__ == "__main__":
    main()
