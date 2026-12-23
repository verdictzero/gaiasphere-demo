#!/usr/bin/env python3
"""Set the firs' baked far cards (tools/bake_tree_impostors.gd) on their sheet.

    python3 tools/pack_tree_impostors.py <baked folder> assets/fir

Every fir's picture goes on ONE sheet, where assets/fir/manifest.json says
(tools/build_fir.py lays the sheet out): textures/impostors/
fir_cards_basecolor.png, and the normals at half the size beside it,
fir_cards_normal.png. Each <fir>_colour.png / <fir>_normal.png is brought down
to its place weighted by coverage (so the edge of the outline is the leaves'
colour, not the leaves' and nothing's), and its colour and normals BLED OUT
past the outline, through the gutter round its place, so that neither the
mipmaps nor the block compression bring the empty colour in. The normals are
made unit length again.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

BLEED = 12        # how far past its place a picture's colour is bled: the gutter (build_fir.py's CARD_GUTTER)


def down(a, w, h):
    """A picture (colour times how much is there, and how much is there) brought
    down to w by h: each pixel the mean of the square of pixels it stands for.
    (By hand: Pillow's own resize takes the alpha out of the colour again
    itself, and dividing by it a second time here made every edge pixel as
    many times too bright as it was thin: a white rim round every spray.)"""
    k = a.shape[0] // h
    return a[:h * k, :w * k].reshape(h, k, w, k, a.shape[2]).mean(axis=(1, 3))


def bleed(rgb, solid, rounds):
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
    return rgb, solid


def main():
    src, root = Path(sys.argv[1]), Path(sys.argv[2])
    manifest = json.loads((root / "manifest.json").read_text())
    W, H = manifest["card_sheet"]
    sheet = np.zeros((H, W, 4), np.float32)
    normals = np.zeros((H, W, 3), np.float32)
    normals[...] = (0.5, 0.5, 1.0)
    filled = np.zeros((H, W), bool)
    for fir in manifest["firs"]:
        name = fir["name"]
        x, y, w, h = fir["card"]["rect"]
        ca = np.asarray(Image.open(src / f"{name}_colour.png").convert("RGBA")).astype(np.float32) / 255
        na = np.asarray(Image.open(src / f"{name}_normal.png").convert("RGBA")).astype(np.float32) / 255
        a = ca[..., 3:4]
        cd, nd = down(np.dstack([ca[..., :3] * a, a]), w, h), down(np.dstack([na[..., :3] * a, a]), w, h)
        # (With the gutter round it, to bleed into.)
        g = min(BLEED, x, y, W - x - w, H - y - h)
        cover = np.pad(cd[..., 3], g)
        rgb = np.pad(np.where(cd[..., 3:4] > 1e-3, cd[..., :3] / np.maximum(cd[..., 3:4], 1e-3), 0), ((g, g), (g, g), (0, 0)))
        nrm = np.pad(np.where(nd[..., 3:4] > 1e-3, nd[..., :3] / np.maximum(nd[..., 3:4], 1e-3), 0.5), ((g, g), (g, g), (0, 0)))
        solid = cover > 0.25
        rgb, reached = bleed(rgb, solid, 40)
        nrm, _ = bleed(nrm, solid, 40)
        # (Past that, the mean of what there is: far from any edge it only has not to be black.)
        rgb[~reached] = rgb[solid].mean(axis=0)
        nrm[~reached] = (0.5, 0.5, 1.0)
        v = nrm * 2 - 1
        v /= np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-5)
        nrm = v * 0.5 + 0.5
        sheet[y - g:y + h + g, x - g:x + w + g, :3] = rgb
        sheet[y - g:y + h + g, x - g:x + w + g, 3] = cover
        normals[y - g:y + h + g, x - g:x + w + g] = nrm
        filled[y - g:y + h + g, x - g:x + w + g] = True
        print("set", name, f"{w}x{h} at {x},{y}", "cover %.0f%%" % (100 * solid.mean()))
    # (What no picture is on: the leaves' mean colour, so no mipmap goes dark at a gutter's edge.)
    sheet[~filled, :3] = sheet[filled][:, :3][sheet[filled][:, 3] > 0.5].mean(axis=0)
    dst = root / "textures" / "impostors"
    Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(dst / "fir_cards_basecolor.png", optimize=True)
    half = Image.fromarray((np.clip(normals, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").resize((W // 2, H // 2), Image.BOX)
    half.save(dst / "fir_cards_normal.png", optimize=True)
    print(f"sheet {W} x {H}, normals {W // 2} x {H // 2}")


if __name__ == "__main__":
    main()
