"""THE STEAM BOOK, SOFTENED (the user: "make sure steam flipbooks look good").

The steam sheet as it came (steam_loop_01) is 64 frames of a dense white ball
with a hard edge: risen in a column, each one reads as a cotton ball of its
own. This makes steam_soft_01 from it, frame by frame: the edge of its alpha
blurred and drawn in towards the middle (gone by the cell's edge, so nothing is
ever cut off square), the body thinned so puffs laid over each other build up
into a plume, and a little shade toward the foot of each puff for body. And
sets it in assets/fx/fx_catalogue.json, its steam effects drawn with it.

    python3 tools/soften_steam.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

FX = Path(__file__).resolve().parent.parent / "assets" / "fx"
SRC, OUT = "steam_loop_01", "steam_soft_01"


def main():
    im = Image.open(FX / (SRC + ".webp")).convert("RGBA")
    cols = rows = 8
    cw, ch = im.size[0] // cols, im.size[1] // rows
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    yy, xx = np.mgrid[0:ch, 0:cw].astype(np.float32)
    r = np.hypot((xx + 0.5) / cw - 0.5, (yy + 0.5) / ch - 0.5)
    t = np.clip((0.49 - r) / (0.49 - 0.2), 0.0, 1.0)
    edge = t * t * (3.0 - 2.0 * t)                     # (1 inside a fifth of the cell, 0 at its edge)
    shade = 0.8 + 0.2 * (1.0 - yy / ch)                # (lighter at the top of a puff)
    for j in range(rows):
        for i in range(cols):
            cell = im.crop((i * cw, j * ch, (i + 1) * cw, (j + 1) * ch))
            a = np.asarray(cell.getchannel("A").filter(ImageFilter.GaussianBlur(cw / 40.0)), np.float32) / 255.0
            a = np.power(a, 1.2) * edge
            rgb = np.asarray(cell.convert("RGB"), np.float32) / 255.0
            rgb = np.clip(rgb * shade[..., None], 0.0, 1.0)
            px = np.dstack([rgb, a[..., None]]) * 255.0
            out.paste(Image.fromarray(px.round().astype(np.uint8), "RGBA"), (i * cw, j * ch))
    target = FX / (OUT + ".webp")
    out.save(target, "WEBP", quality=88, method=4, exact=True)
    cat_path = FX / "fx_catalogue.json"
    cat = json.loads(cat_path.read_text())
    info = dict(cat["textures"][SRC])
    info.update(file=OUT + ".webp", bytes=target.stat().st_size)
    cat["textures"][OUT] = info
    # (The steam effects, drawn with it: more, softer and turning puffs that lay
    # over each other into one plume, not a string of balls.)
    cat["effects"]["steam_loop_01"]["layers"][0].update(texture=OUT, amount=26, size=0.9, color=[1, 1, 1, 0.7], turn=18.0)
    cat["effects"]["steam_vent"]["layers"] = [
        dict(type="particles", texture=OUT, amount=64, lifetime=3.2, play="through", size=0.75, grow=3.4, rise=2.4,
             spread=0.22, drift=0.45, fade="in_out", color=[1, 1, 1, 0.75], lit=True, turn=22.0)]
    cat["effects"]["steam_jet"]["layers"] = [
        dict(type="particles", texture=OUT, amount=110, lifetime=0.5, play="through", size=0.22, grow=2.8, rise=7.5,
             spread=0.02, drift=0.2, fade="out", color=[1, 1, 1, 0.85], lit=True, turn=60.0),
        dict(type="particles", texture=OUT, amount=40, lifetime=1.6, play="through", size=0.4, grow=2.8, rise=2.4,
             spread=0.08, drift=0.25, fade="in_out", color=[1, 1, 1, 0.6], lit=True, lift=2.2, turn=24.0)]
    cat_path.write_text(json.dumps(cat, indent=1))
    print("%s: %d KB" % (OUT, target.stat().st_size // 1024))


if __name__ == "__main__":
    main()
