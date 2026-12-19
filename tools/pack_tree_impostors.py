#!/usr/bin/env python3
"""Bring the firs' baked billboards (tools/bake_tree_impostors.gd) down to size.

    python3 tools/pack_tree_impostors.py <baked folder> assets/fir/textures/impostors

For each <fir>_colour.png / <fir>_normal.png: resized to 1024 x 2048 weighted by
coverage (so the edge of the outline is the leaves' colour, not the leaves' and
nothing's), and the colour and the normals BLED OUT past the outline to the
edge of the picture, so that neither the mipmaps nor the block compression
bring the empty colour in. The normals are made unit length again.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = (1024, 2048)


def down(img, size):
    return np.asarray(img.resize(size, Image.BOX)).astype(np.float32) / 255


def bleed(rgb, solid, rounds=4096):
    """Every empty pixel takes the mean of its filled neighbours, ring by ring."""
    rgb = rgb.copy()
    solid = solid.copy()
    for _ in range(rounds):
        if solid.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros(solid.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s = np.roll(solid, (dy, dx), (0, 1))
            c = np.roll(rgb, (dy, dx), (0, 1))
            if dy == 1:
                s[0] = False
            if dy == -1:
                s[-1] = False
            if dx == 1:
                s[:, 0] = False
            if dx == -1:
                s[:, -1] = False
            acc += c * s[..., None]
            cnt += s
        grow = (~solid) & (cnt > 0)
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        solid |= grow
    return rgb


def main():
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    for colour in sorted(src.glob("*_colour.png")):
        name = colour.name[: -len("_colour.png")]
        c = Image.open(colour).convert("RGBA")
        n = Image.open(src / f"{name}_normal.png").convert("RGBA")
        ca = np.asarray(c).astype(np.float32) / 255
        na = np.asarray(n).astype(np.float32) / 255
        a = ca[..., 3:4]
        pre = Image.fromarray((np.dstack([ca[..., :3] * a, a]) * 255 + 0.5).astype(np.uint8), "RGBA")
        npre = Image.fromarray((np.dstack([na[..., :3] * a, a]) * 255 + 0.5).astype(np.uint8), "RGBA")
        cd, nd = down(pre, OUT), down(npre, OUT)
        cover = cd[..., 3]
        solid = cover > 0.25
        rgb = np.where(cover[..., None] > 1e-3, cd[..., :3] / np.maximum(cover[..., None], 1e-3), 0)
        nrm = np.where(cover[..., None] > 1e-3, nd[..., :3] / np.maximum(cover[..., None], 1e-3), 0.5)
        rgb = bleed(rgb, solid, 48)
        nrm = bleed(nrm, solid, 48)
        # (Past that, the mean of what there is: far from any edge it only has not to be black.)
        left = ~((bleed(solid[..., None].astype(np.float32), solid, 48))[..., 0] > 0)
        rgb[left] = rgb[solid].mean(axis=0)
        nrm[left] = (0.5, 0.5, 1.0)
        v = nrm * 2 - 1
        v /= np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-5)
        nrm = v * 0.5 + 0.5
        Image.fromarray((np.clip(np.dstack([rgb, cover]), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(
            dst / f"{name}_impostor_basecolor.png", optimize=True)
        Image.fromarray((np.clip(nrm, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(
            dst / f"{name}_impostor_normal.png", optimize=True)
        print("packed", name, "cover %.1f%%" % (100 * solid.mean()))


if __name__ == "__main__":
    main()
