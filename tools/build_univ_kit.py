#!/usr/bin/env python3
"""THE UNIVERSAL CONNECTOR KIT (the four connectors; the test source box and the
test article are gone, the user: "delete ... source box, test article, use the
new magic reactor as the source box"), taken out of the files it was handed over in (assets/_inbox/univ_conn_*.glb) into assets/univ:

    univ_connectors.glb                                 geometry and its nodes, as modelled
    univ_*.jpg                                          the textures, once each, at their own size

The files as handed over are mostly their textures (4096 PNGs inside them, the
two plates' twice over). Here each texture is written once as a JPEG beside the
models (the size it came at: only how it is packed changes) and the models
point at those, so the three models together are a megabyte and the box and
the article share their plates' pictures.

AND THE NEW EQUIPMENT on the same plates (the pump unit, the battery unit and
the junction box, the water tank: univ_pump.glb, univ_battery.glb,
univ_junction.glb, univ_tank.glb; the fusion reactor, univ_reactor.glb; and the
magic reactor with its lightning globe, univ_magic.glb; the cooling unit,
univ_cooler.glb; the multi cooker, univ_cooker.glb; the CIWS turret,
univ_ciws.glb; the light pole, univ_pole.glb). These
keep THE STAND each is modelled on (textured, this time), and are moved so that
each stands about its own middle (the battery was made at one corner of its
four stands, the junction box seven metres off). As handed over each was over
100 MB, more than a file here may be: `--stash FILE NAME` puts one in the inbox
with its plates' pictures left out (they are the magic reactor's, byte for byte in
what they show, and stay in its file), and its greeble cube's and stand's (the
pump unit's), everything else in it untouched.

    python3 tools/build_univ_kit.py
    python3 tools/set_texture_imports.py && godot --headless --path . --import
"""
import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image
import math

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "_inbox"
OUT = ROOT / "assets" / "univ"
# Each file: what it is called here, and what each of its images is called (in its own order).
PLATES = ["univ_plate_in_basecolor", "univ_plate_in_orm", "univ_plate_out_basecolor", "univ_plate_out_orm"]
STAND = ["univ_stand_basecolor", "univ_stand_orm"]
FILES = {
    "univ_conn_connector_set": ("univ_connectors", ["univ_connectors_basecolor", "univ_connectors_orm"]),
    # (First: it carries the plates' pictures, the only one here that still does,
    # now the test source box is gone.)
    "univ_magic_reactor": ("univ_magic", ["univ_slab_normal", "univ_slab_basecolor", "univ_slab_orm"] + STAND
                           + ["univ_reactor_frame_normal", "univ_reactor_frame_basecolor", "univ_reactor_frame_orm",
                              "univ_magic_housing_normal", "univ_magic_housing_basecolor", "univ_magic_housing_orm"] + PLATES),
    "univ_pump_unit": ("univ_pump", ["univ_pump_normal", "univ_pump_basecolor", "univ_pump_orm", "univ_cube_normal", "univ_cube_basecolor",
                                     "univ_cube_orm"] + PLATES + STAND),
    "univ_battery_unit": ("univ_battery", ["univ_pod_basecolor", "univ_pod_orm", "univ_cube_normal", "univ_cube_basecolor", "univ_cube_orm",
                                           "univ_slab_normal", "univ_slab_basecolor", "univ_slab_orm"] + PLATES + STAND),
    "univ_junction_box": ("univ_junction", ["univ_cube_normal", "univ_cube_basecolor", "univ_cube_orm", "univ_slab_normal",
                                            "univ_slab_basecolor", "univ_slab_orm"] + PLATES + STAND),
    "univ_water_tank": ("univ_tank", ["univ_cube_normal", "univ_cube_basecolor", "univ_cube_orm"] + PLATES + STAND
                                      + ["univ_tank_normal", "univ_tank_basecolor", "univ_tank_orm"]),
    "univ_fusion_reactor": ("univ_reactor", ["univ_slab_normal", "univ_slab_basecolor", "univ_slab_orm"] + STAND
                            + ["univ_reactor_frame_normal", "univ_reactor_frame_basecolor", "univ_reactor_frame_orm"] + PLATES
                            + ["univ_reactor_core_basecolor", "univ_reactor_core_orm", "univ_reactor_ring_basecolor",
                               "univ_reactor_ring_orm", "univ_reactor_coil_basecolor", "univ_reactor_coil_orm"]),
    # THE COOLING UNIT (the user: "steam goes to this, and water is returned
    # from this"): radiator panels, a blower on top, a valve body, on two stands.
    "univ_cooling_unit": ("univ_cooler", ["univ_radiator_normal", "univ_radiator_basecolor", "univ_radiator_orm", "univ_blower_normal",
                                          "univ_blower_basecolor", "univ_blower_orm", "univ_valve_normal", "univ_valve_basecolor",
                                          "univ_valve_orm", "univ_cube_normal", "univ_cube_basecolor", "univ_cube_orm"] + PLATES + STAND),
    # THE MULTI COOKER (the user: "make this a thing, takes power as an input,
    # cooks food"): a box of an oven on one stand, one plate in on its side.
    "univ_multi_cooker": ("univ_cooker", PLATES[:2] + ["univ_cooker_normal", "univ_cooker_basecolor", "univ_cooker_orm"] + STAND),
    # THE CIWS TURRET, level 1 (the user: "import it, we'll make it function
    # later"): on one stand, a plate in and out, a platform, and over it the
    # turret (the user: "the floating sphere is the turret, the purple lens is
    # the emitter"): the node `ciws_turret`, a ball about its own middle.
    "univ_ciws_turret_lvl1": ("univ_ciws", ["univ_ciws_platform_normal", "univ_ciws_platform_basecolor", "univ_ciws_platform_orm",
                                            "univ_ciws_turret_normal", "univ_ciws_turret_basecolor", "univ_ciws_turret_orm",
                                            "univ_cube_normal", "univ_cube_basecolor", "univ_cube_orm"] + PLATES + STAND),
    # THE LIGHT POLE (the user: "set up linked omni light no shadow coordinated
    # with the emission channel"): on one stand, a plate in and out as the
    # turret's, and a pole with a four-armed head whose lamps are lit by its
    # emission map (`light_pole`).
    "univ_light_pole": ("univ_pole", ["univ_cube_normal", "univ_cube_basecolor", "univ_cube_orm"] + PLATES[:2]
                        + ["univ_pole_emission", "univ_pole_normal", "univ_pole_basecolor", "univ_pole_orm"] + PLATES[2:] + STAND),
    # THE CARGO BOX (handed over with no word of what it is for yet): a crate
    # (`box_box`), its lid (`box_lid`, about its hinge, modelled standing open)
    # and a cargo unit (`box_cargo`) lying beside it. No plates, no stand.
    "cargo_unit_box": ("cargo_box", ["cargo_box_normal", "cargo_box_basecolor", "cargo_box_orm"]),
    # THE STORAGE BOX the player makes and keeps things in (the user: "add this,
    # player can make it, can use it to store stuff"): the cargo box's own crate
    # and lid in its own paint. The lid is modelled standing open.
    "player_box": ("univ_box", ["univ_box_normal", "univ_box_basecolor", "univ_box_orm"]),
}
# The new equipment: it keeps its stand, and is moved by this much to stand about its own middle.
MOVED = {"univ_magic": (0.0, 0.0, 0.0), "univ_reactor": (0.0, 0.0, 0.0), "univ_pump": (0.0, 0.0, 0.0), "univ_tank": (0.0, 0.0, 0.0), "univ_battery": (-1.0, 0.0, 1.0), "univ_junction": (0.0, 0.0, -7.0), "univ_cooler": (-1.0, 0.0, 0.0), "univ_cooker": (0.0, 0.0, 0.0), "univ_ciws": (0.0, 0.0, 0.0), "univ_pole": (0.0, 0.0, 0.0), "cargo_box": (0.0, 0.0, 0.0)}
QUALITY = 84


def stash(path, name):
    """A file as handed over into the inbox, less its plates' pictures."""
    data = Path(path).read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + n])
    blob = data[20 + n + 8:]
    gone = set()
    for image in doc["images"]:
        if image.get("name", "").startswith("universal_connector_plate"):
            gone.add(image.pop("bufferView"))
            image.pop("mimeType", None)
            image["uri"] = "in univ_magic_reactor.glb"
        # (And the greeble cube's and the stand's: the same in every part, and
        # in the pump unit's file, which comes before any stashed this way.)
        elif image.get("name", "").startswith(("new_equip_greeble_cube", "new_equip_stand")):
            gone.add(image.pop("bufferView"))
            image.pop("mimeType", None)
            image["uri"] = "in univ_pump_unit.glb"
    write(SRC / (name + ".glb"), doc, blob, gone)
    print("%s: %d MB" % (name, (SRC / (name + ".glb")).stat().st_size >> 20))


# HARD EDGES (the user: "harden the normals on the CIWS at 30.03 degrees"): the
# models named here have their normals made again, each corner of a face taking
# the faces round that point (the same place, whatever its UVs) that turn from
# it by no more than the angle, and no others: an edge sharper than it is hard,
# one gentler is smooth. Degrees.
HARDEN = {"univ_ciws": 30.03}


def _read(doc, blob, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    kinds = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    dt = np.dtype(kinds[a["componentType"]])
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride", dt.itemsize * width)
    end = start + stride * (a["count"] - 1) + dt.itemsize * width
    chunk = np.frombuffer(bytes(blob[start:end]), dtype=np.uint8)
    rows = np.lib.stride_tricks.as_strided(chunk,
                                           shape=(a["count"], dt.itemsize * width), strides=(stride, 1))
    return np.ascontiguousarray(rows).view(dt).reshape(a["count"], width) if width > 1 else np.ascontiguousarray(rows).view(dt).reshape(-1)


def harden(doc, blob, degrees):
    """Every primitive's normals made again, hard past `degrees`; the geometry is
    written anew at the end of the blob (returned), the old views left behind."""
    blob = bytearray(blob)
    least = math.cos(math.radians(degrees))
    used_before = set()
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            at = prim["attributes"]
            for i in list(at.values()) + [prim["indices"]]:
                used_before.add(doc["accessors"][i]["bufferView"])
            pos = _read(doc, blob, at["POSITION"]).astype(np.float64)
            tri = _read(doc, blob, prim["indices"]).astype(np.int64).reshape(-1, 3)
            other = {k: _read(doc, blob, v) for k, v in at.items() if k not in ("POSITION", "NORMAL", "TANGENT")}
            face = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
            length = np.linalg.norm(face, axis=1, keepdims=True)
            unit = face / np.maximum(length, 1e-20)
            corners = tri.reshape(-1)
            corner_face = np.repeat(np.arange(len(tri)), 3)
            # (The same place: positions welded, whatever else differs.)
            _, place = np.unique(np.round(pos * 1e5).astype(np.int64), axis=0, return_inverse=True)
            place = place.reshape(-1)[corners]
            normal = np.zeros((len(corners), 3))
            order = np.argsort(place, kind="stable")
            bounds = np.flatnonzero(np.diff(place[order])) + 1
            for group in np.split(order, bounds):
                f = corner_face[group]
                near = unit[f] @ unit[f].T >= least
                normal[group] = near.astype(np.float64) @ face[f]
            bad = np.linalg.norm(normal, axis=1) < 1e-20
            normal[bad] = unit[corner_face[bad]]
            normal /= np.linalg.norm(normal, axis=1, keepdims=True)
            # One vertex for each old vertex and normal it is given.
            key = np.concatenate([corners[:, None], np.round(normal * 1e4).astype(np.int64)], axis=1)
            _, first, new_index = np.unique(key, axis=0, return_index=True, return_inverse=True)
            src = corners[first]
            out = {"POSITION": pos[src].astype(np.float32), "NORMAL": normal[first].astype(np.float32)}
            for k, values in other.items():
                out[k] = values[src]
            for k, values in out.items():
                acc = doc["accessors"][at[k]]
                at[k] = _put(doc, blob, values, acc["componentType"], acc["type"], 34962, k == "POSITION")
            prim["attributes"] = at
            prim["indices"] = _put(doc, blob, new_index.reshape(-1).astype(np.uint32), 5125, "SCALAR", 34963, False)
    still = {a["bufferView"] for a in doc["accessors"] if "bufferView" in a and a.get("_live")}
    for a in doc["accessors"]:
        a.pop("_live", None)
    return bytes(blob), used_before - still


def _put(doc, blob, values, component, kind, target, bounds):
    while len(blob) % 4:
        blob.append(0)
    raw = np.ascontiguousarray(values).tobytes()
    doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
    blob += raw
    acc = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": component, "count": len(values), "type": kind, "_live": True}
    if bounds:
        acc["min"] = values.min(axis=0).tolist()
        acc["max"] = values.max(axis=0).tolist()
    doc["accessors"].append(acc)
    return len(doc["accessors"]) - 1


def write(to, doc, blob, taken):
    """`doc` written as a GLB with what is left of `blob` once the views in `taken` are out."""
    views = doc["bufferViews"]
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
    for image in doc["images"]:
        if "bufferView" in image:
            image["bufferView"] = remap[image["bufferView"]]
    doc["bufferViews"] = kept
    while len(packed) % 4:
        packed.append(0)
    doc["buffers"] = [{"byteLength": len(packed)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    while len(text) % 4:
        text += b" "
    total = 12 + 8 + len(text) + 8 + len(packed)
    to.write_bytes(struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(text), b"JSON") + text
                   + struct.pack("<I4s", len(packed), b"BIN\0") + bytes(packed))


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--stash":
        stash(sys.argv[2], sys.argv[3])
        return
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
            if "bufferView" in image:
                v = views[image["bufferView"]]
                taken.add(image["bufferView"])
                if pictures[i] not in written:
                    raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
                    Image.open(io.BytesIO(raw)).convert("RGB").save(OUT / (pictures[i] + ".jpg"), quality=QUALITY)
                    written.add(pictures[i])
            doc["images"][i] = {"uri": pictures[i] + ".jpg", "name": pictures[i]}
        if name in MOVED:
            for i in doc["scenes"][0]["nodes"]:
                t = doc["nodes"][i].get("translation", [0.0, 0.0, 0.0])
                doc["nodes"][i]["translation"] = [t[k] + MOVED[name][k] for k in range(3)]
        else:
            # THE STAND IS LEFT OUT of the two test pieces (the user: "delete that
            # untextured stand, that wasn't supposed to be included"): the plain
            # frame both were modelled standing on. Its node is taken out of the
            # scene; they stand on the ground.
            drop = [i for i, node in enumerate(doc["nodes"]) if node.get("name", "").startswith("standard_platform")]
            for scene in doc.get("scenes", []):
                scene["nodes"] = [i for i in scene["nodes"] if i not in drop]
        if name in HARDEN:
            blob, old = harden(doc, blob, HARDEN[name])
            taken |= old
            # (The old accessors go with their views: what is left is renumbered.)
            live = sorted({i for m in doc["meshes"] for p in m["primitives"] for i in list(p["attributes"].values()) + [p["indices"]]})
            renumber = {old_i: new_i for new_i, old_i in enumerate(live)}
            doc["accessors"] = [doc["accessors"][i] for i in live]
            for m in doc["meshes"]:
                for p in m["primitives"]:
                    p["attributes"] = {k: renumber[v] for k, v in p["attributes"].items()}
                    p["indices"] = renumber[p["indices"]]
        write(OUT / (name + ".glb"), doc, blob, taken)
        print("%s: %d KB of geometry, %d nodes" % (name, (OUT / (name + ".glb")).stat().st_size // 1024, len(doc["nodes"])))


if __name__ == "__main__":
    main()
