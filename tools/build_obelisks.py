#!/usr/bin/env python3
"""THE OBELISKS (five models: the eye monolith, the eye cube, the small spire and
its two broken states), taken out of the files they were handed over in
(assets/_inbox/obelisks/*.glb) into assets/obelisk:

    <name>.glb                                   its geometry, as modelled
    <name>_basecolor.jpg, _normal.jpg, _orm.jpg  its textures, at their own size

Each file as handed over is a few thousand triangles and sixty megabytes of
PNG. The textures are written out as JPEGs (the size they came at: only how
they are packed changes) and the model left pointing at them.

    python3 tools/build_obelisks.py
    python3 tools/set_texture_imports.py && godot --headless --path . --import
"""
import io
import json
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "_inbox" / "obelisks"
OUT = ROOT / "assets" / "obelisk"
KINDS = {"Normal": "normal", "ORM": "orm", "BaseColor": "basecolor"}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for src in sorted(SRC.glob("*.glb")):
        name = src.stem
        data = src.read_bytes()
        n = struct.unpack_from("<I", data, 12)[0]
        doc = json.loads(data[20:20 + n])
        blob = data[20 + n + 8:]
        views = doc["bufferViews"]
        taken = set()
        for i, image in enumerate(doc["images"]):
            v = views[image["bufferView"]]
            taken.add(image["bufferView"])
            kind = next(KINDS[k] for k in KINDS if image["name"].endswith(k))
            raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
            # (A normal map keeps more of itself: it is what the stone's surface is.)
            Image.open(io.BytesIO(raw)).convert("RGB").save(OUT / ("%s_%s.jpg" % (name, kind)), quality=93 if kind == "normal" else 88)
            doc["images"][i] = {"uri": "%s_%s.jpg" % (name, kind), "name": "%s_%s" % (name, kind)}
        packed = bytearray()
        remap = {}
        kept = []
        for i, v in enumerate(views):
            if i in taken:
                continue
            while len(packed) % 4:
                packed.append(0)
            remap[i] = len(kept)
            nv = dict(v)
            nv["byteOffset"] = len(packed)
            kept.append(nv)
            packed += blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        for a in doc["accessors"]:
            if "bufferView" in a:
                a["bufferView"] = remap[a["bufferView"]]
        doc["bufferViews"] = kept
        while len(packed) % 4:
            packed.append(0)
        doc["buffers"] = [{"byteLength": len(packed)}]
        text = json.dumps(doc, separators=(",", ":")).encode()
        while len(text) % 4:
            text += b" "
        total = 12 + 8 + len(text) + 8 + len(packed)
        (OUT / (name + ".glb")).write_bytes(struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(text), b"JSON") + text
                                             + struct.pack("<I4s", len(packed), b"BIN\0") + bytes(packed))
        print("%s: %d KB of geometry" % (name, total // 1024))


if __name__ == "__main__":
    main()
