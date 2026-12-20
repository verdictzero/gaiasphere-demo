#!/usr/bin/env python3
"""THE GROUND'S NOISE, BAKED: one tileable 512 px picture the terrain's shader
reads for its detail effects and its wind (SHADERINC_ground_fx.gdshaderinc), in
place of working noise out per pixel.

    R, G   a normal map of fine, lumpy relief (x and y, 0.5 = level)
    B      the height that relief is the slope of: a grain for colour
    A      wind particulate: thin streaks, long along +x, sparse

    python3 tools/bake_ground_noise.py
    godot --headless --path . --import

Everything is made in the frequency domain, so it tiles exactly.
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SIDE = 512
OUT = ROOT / "textures" / "terrain" / "ground_noise.png"

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://textures/terrain/ground_noise.png"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=2
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def shaped(rng, weight):
    """White noise given the spectrum `weight(kx, ky)`, back as a picture, 0..1."""
    k = np.fft.fftfreq(SIDE) * SIDE
    kx, ky = np.meshgrid(k, k)
    spec = np.fft.fft2(rng.standard_normal((SIDE, SIDE))) * weight(kx, ky)
    out = np.real(np.fft.ifft2(spec))
    out -= out.min()
    return out / out.max()


def main():
    rng = np.random.default_rng(27)

    # Lumpy relief: a band of middling frequencies, with a little of the fine.
    def lumps(kx, ky):
        r = np.hypot(kx, ky)
        return np.exp(-((r - 14.0) / 10.0) ** 2) + 0.35 * np.exp(-((r - 46.0) / 22.0) ** 2)

    height = shaped(rng, lumps)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    scale = 0.5 / max(np.abs(gx).max(), np.abs(gy).max())
    nx = 0.5 - gx * scale
    ny = 0.5 - gy * scale

    # Streaks: only slow change along x, quick across it; then only its crests.
    def streaks(kx, ky):
        return np.exp(-(kx / 2.5) ** 2) * np.exp(-((np.abs(ky) - 20.0) / 14.0) ** 2)

    wind = shaped(rng, streaks)
    # (Broken along their length, so they are gusts and not rails.)
    gust = shaped(rng, lambda kx, ky: np.exp(-(np.hypot(kx, ky * 0.5) / 5.0) ** 2))
    wind = np.clip((wind - 0.62) / 0.3, 0.0, 1.0) * np.clip((gust - 0.4) / 0.3, 0.0, 1.0)
    wind = wind / max(wind.max(), 1e-6)

    rgba = np.dstack([nx, ny, height, wind])
    Image.fromarray((np.clip(rgba, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(OUT)
    imp = OUT.with_name(OUT.name + ".import")
    if not imp.exists():
        imp.write_text(IMPORT)
    print(OUT.name, OUT.stat().st_size // 1024, "KB; streaks cover %.1f%%" % (100.0 * (wind > 0.1).mean()))


if __name__ == "__main__":
    main()
