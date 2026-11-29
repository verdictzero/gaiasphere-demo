#!/usr/bin/env python3
"""The maps for the inside of a cow, where the blade has been through it
(SHADER_cut_meat): assets/cow/meat_albedo.jpg, meat_normal.png and meat_orm.jpg,
1024 square, each repeating without a seam.

What is drawn is muscle cut across its grain: BUNDLES of it (cells, a dozen or so
across the picture, each bulging a little), the pale SEAMS of sinew and fat
between the bundles (sunk a little, like grout), finer bundles inside each one,
MARBLING (streaks of fat wandering through), and a fine wet grain over all.
One height is made of those and everything else comes from it: the normal map is
its slope, the occlusion its hollows; roughness says meat is wet and fat waxy.

    python3 tools/build_meat_maps.py
"""
import os
import numpy as np
from PIL import Image

N = 1024
rng = np.random.default_rng(27)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "cow")


def cloud(power, low=1.0, seed=0):
    """Noise that repeats: white noise with its fine parts turned down (1/f^power)."""
    r = np.random.default_rng(seed)
    f = np.fft.fft2(r.standard_normal((N, N)))
    fy = np.fft.fftfreq(N)[:, None] * N
    fx = np.fft.fftfreq(N)[None, :] * N
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    f *= np.where(k < low, 0.0, 1.0) / k ** power
    out = np.real(np.fft.ifft2(f))
    out -= out.min()
    return out / out.max()


def cells(count, seed, warp):
    """Cells that repeat: (how far to the nearest middle, how near the wall), 0 to 1 each."""
    r = np.random.default_rng(seed)
    pts = r.random((count, 2))
    y, x = np.mgrid[0:N, 0:N] / N
    x = x + warp[0]
    y = y + warp[1]
    first = np.full((N, N), 9.0)
    second = np.full((N, N), 9.0)
    for px, py in pts:
        dx = np.abs(x - px) % 1.0
        dy = np.abs(y - py) % 1.0
        dx = np.minimum(dx, 1.0 - dx)
        dy = np.minimum(dy, 1.0 - dy)
        d = np.sqrt(dx * dx + dy * dy)
        nearer = d < first
        second = np.where(nearer, first, np.minimum(second, d))
        first = np.where(nearer, d, first)
    scale = 1.0 / np.sqrt(count)
    return np.clip(first / scale, 0, 1), np.clip((second - first) / scale, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# The bundles wander: their walls are not ruled lines.
warp = ((cloud(2.2, seed=1) - 0.5) * 0.11, (cloud(2.2, seed=2) - 0.5) * 0.11)
big_mid, big_wall = cells(46, 3, warp)
small_mid, small_wall = cells(520, 4, warp)
seam = (1.0 - step(0.012, 0.06, big_wall)) * (0.55 + 0.45 * cloud(1.6, low=3, seed=9)) * step(0.25, 0.45, big_mid + big_wall * 2.0)                 # sinew between the big bundles
fine_seam = (1.0 - step(0.04, 0.2, small_wall)) * 0.5    # and, fainter, between the small
streaks = cloud(1.9, seed=5)
marble = step(0.03, 0.0, np.abs(streaks - 0.55)) * step(0.4, 0.6, cloud(1.4, low=6, seed=6)) * 0.8
fat = np.clip(np.maximum(seam, marble) + fine_seam * 0.35, 0, 1)
grain = cloud(0.7, low=40, seed=7)

height = (1.0 - big_mid) ** 0.8 * 0.5 * (1 - seam)       # each bundle bulges
height += (1.0 - small_mid) * 0.22 * (1 - fine_seam)     # and each small one in it
height -= seam * 0.25                                    # the seams lie low
height += marble * 0.12                                  # marbling stands a little proud
height += (grain - 0.5) * 0.04
height = (height - height.min()) / (height.max() - height.min())

# ---- colour
tone = cloud(2.0, seed=8)
red = np.array([0.56, 0.07, 0.08])[None, None, :] * (0.78 + 0.5 * tone[..., None]) * (0.9 + 0.2 * grain[..., None])
red = red * (0.75 + 0.35 * height[..., None])
deep = np.array([0.33, 0.02, 0.04])
red = red * (1 - (fine_seam * 0.5)[..., None]) + deep * (fine_seam * 0.5)[..., None]
pale = np.array([0.93, 0.8, 0.72])[None, None, :] * (0.88 + 0.12 * grain[..., None])
albedo = red * (1 - fat[..., None] * 0.92) + pale * (fat[..., None] * 0.92)

# ---- the slope of the height, as a normal map (OpenGL: green up)
STRENGTH = 5.0
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * STRENGTH * N / 256.0
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * STRENGTH * N / 256.0
normal = np.dstack([-dx, dy, np.ones_like(dx)])
normal /= np.linalg.norm(normal, axis=2, keepdims=True)

# ---- occlusion (the hollows), roughness (wet meat, waxy fat), no metal
soft = np.real(np.fft.ifft2(np.fft.fft2(height) * np.exp(-((np.fft.fftfreq(N)[:, None] * N) ** 2 + (np.fft.fftfreq(N)[None, :] * N) ** 2) / (2 * 30.0 ** 2))))
occlusion = np.clip(0.82 + (height - soft) * 2.2, 0.35, 1.0)
rough = np.clip(0.24 + 0.3 * fat + 0.12 * (grain - 0.5) + 0.1 * (1 - height), 0.12, 0.8)
orm = np.dstack([occlusion, rough, np.zeros_like(rough)])


def save(name, a, **kw):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name), **kw)


save("meat_albedo.jpg", albedo, quality=90)
save("meat_normal.png", normal * 0.5 + 0.5)
save("meat_orm.jpg", orm, quality=90)
print("meat maps written to assets/cow")
