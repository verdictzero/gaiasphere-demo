#!/usr/bin/env python3
"""THE UNIVERSAL CONNECTOR KIT (the four connectors, the test source box and the
test article with its glass tube), taken out of the three files it was handed
over in (assets/_inbox/univ_conn_*.glb) into assets/univ:

    univ_connectors.glb, univ_box.glb, univ_tube.glb    geometry and its nodes, as modelled
    univ_*.jpg                                          the textures, once each, at their own size

The files as handed over are mostly their textures (4096 PNGs inside them, the
two plates' twice over). Here each texture is written once as a JPEG beside the
models (the size it came at: only how it is packed changes) and the models
point at those, so the three models together are a megabyte and the box and
the article share their plates' pictures.

    python3 tools/build_univ_kit.py
    python3 tools/set_texture_imports.py && godot --headless --path . --import
"""
import io
import json
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "_inbox"
OUT = ROOT / "assets" / "univ"
# Each file: what it is called here, and what each of its images is called (in its own order).
FILES = {
    "univ_conn_connector_set": ("univ_connectors", ["univ_connectors_basecolor", "univ_connectors_orm"]),
    "univ_conn_test_source_box": ("univ_box", ["univ_plate_in_basecolor", "univ_plate_in_orm", "univ_plate_out_basecolor",
                                               "univ_plate_out_orm", "univ_box_basecolor", "univ_box_orm"]),
    "univ_conn_test_article": ("univ_tube", ["univ_plate_in_basecolor", "univ_plate_in_orm", "univ_plate_out_basecolor",
                                             "univ_plate_out_orm", "univ_tube_basecolor", "univ_tube_orm"]),
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    written = set()
    for src, (name, pictures) in FILES.items():
        data = (SRC / (src + ".glb")).read_bytes()
        n = struct.unpack_from("<I", data, 12)[0]
        doc = json.loads(data[20:20 + n])
        blob = data[20 + n + 8:]
        views = doc["bufferViews"]
        # The pictures out, each once.
        taken = set()
        for i, image in enumerate(doc["images"]):
            v = views[image["bufferView"]]
            taken.add(image["bufferView"])
            if pictures[i] not in written:
                raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
                Image.open(io.BytesIO(raw)).convert("RGB").save(OUT / (pictures[i] + ".jpg"), quality=90)
                written.add(pictures[i])
            doc["images"][i] = {"uri": pictures[i] + ".jpg", "name": pictures[i]}
        # THE STAND IS LEFT OUT (the user: "delete that untextured stand, that
        # wasn't supposed to be included"): the plain frame both parts were
        # modelled standing on. Its node is taken out of the scene; they stand
        # on the ground.
        drop = [i for i, node in enumerate(doc["nodes"]) if node.get("name", "").startswith("standard_platform")]
        for scene in doc.get("scenes", []):
            scene["nodes"] = [i for i in scene["nodes"] if i not in drop]
        # What is left of the buffer: the geometry's views, packed again.
        packed = bytearray()
        remap = {}
        kept = []
        for i, v in enumerate(views):
            if i in taken:
                continue
            while len(packed) % 4:
                packed.append(0)
            remap[i] = len(kept)
            raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
            nv = dict(v)
            nv["byteOffset"] = len(packed)
            kept.append(nv)
            packed += raw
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
        out = struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(text), b"JSON") + text \
            + struct.pack("<I4s", len(packed), b"BIN\0") + bytes(packed)
        (OUT / (name + ".glb")).write_bytes(out)
        print("%s: %d KB of geometry, %d nodes" % (name, len(out) // 1024, len(doc["nodes"])))


if __name__ == "__main__":
    main()
