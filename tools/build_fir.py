#!/usr/bin/env python3
"""THE FIRS: two dozen trees, from a knee-high sapling to a forty-seven metre
giant, each as a few meshes for glTF 2.0 and the outline of a far card.

    python3 tools/build_fir_atlas.py assets/fir      # the one picture they all read
    python3 tools/build_fir.py assets/fir

Writes assets/fir/<tree>/<tree>_lod{0..}.gltf (+ .bin) and assets/fir/manifest.json.
Y-up, metres, origin at the foot of the trunk.

WHAT A FIR IS MADE OF. A straight trunk; limbs in whorls up it, the low ones
long and hanging, the high ones short and reaching, every one sagging under its
own weight and turning up at the tip; and on each limb a flat spray of
branchlets, long near the trunk and short at the tip, bare next the trunk. The
branchlets are photographs: twenty-seven sprigs (assets/fir/source/sprigs), on
one atlas with pictures of whole limbs composed from them and a strip of bark
(tools/build_fir_atlas.py).

NO TWO ALIKE. `FIRS` below is the list: six sizes (sapling, young, small,
medium, tall, giant), four of each, and they differ in how they are built and
not only in how big: full cones and narrow spires, broad open-grown trees
feathered to the ground and forest trees bare for half their height, a leaner
shaped by the wind with its limbs all to one side, a fork with two tops, an
old giant with its top dead and broken. Each is a row of numbers there.

WHAT IT COSTS. Triangles are spent where the eye can be:

  lod0   the limbs a walker can come near (those that start under NEAR_Y) are
         made of the sprigs themselves, a card each, hung on a limb of wood:
         every spray turned and drooped on its own. The rest of the crown,
         which nobody ever sees from nearer than a house away, is a card to
         the limb, folded along it, with a spray or two hanging under.
  lod1   every limb a folded card, with two sprays hung under it.
  lod2   every limb a flat card, a kite cut to the limb's own outline, turned
         about its limb, and one spray under it.
  lod3   four limbs in five, each a diamond: two triangles.
  far    one card for the tree, cut to its outline (the `card` in the
         manifest: SCRIPT_flora.gd draws every far fir of every kind with one
         mesh and one picture, tools/bake_tree_impostors.gd bakes it).

A limb shorter than a metre is a single sprig at every level: the top of every
tree, and the whole of a sapling. Young trees and saplings have three levels.

The near levels of a tree have two surfaces, the trunk's bark (its own tiling
texture and normal map) and the leaves. The far ones, and every level of a
sapling, have ONE: the trunk is drawn with the leaves, from the strip of bark
on the atlas, so the tree is one draw. Every level is the same tree: the
picture on a limb's card is the picture of that limb's own sprays, laid out
by the same rule (build_fir_atlas.bough_layout).

Vertex streams: POSITION, NORMAL (the leaves': out from the crown and up, so a
crown is lit as the round thing it is and not card by card), TEXCOORD_0,
TEXCOORD_1 (wind: how much it sways, 0 at the root; the limb's own phase) and
COLOR_0 on the leaves (how deep in the crown, baked: darker inside and low).
"""
import json
import math
import sys
from pathlib import Path

import numpy as np

from build_fir_atlas import fit_side, limb_radius, spray_shade


def fir(name, cls, H, base_r, crown, reach, seed, **more):
    """One fir. H its height, base_r its trunk's radius, crown where the limbs
    start (share of the height), reach its longest limb. And, as wanted:

      shape    how the crown narrows upward: 0.8 a cone, less a column that
               tapers late, more a broad skirt under a thin top
      whorl    how far apart the tiers of limbs are (1 = as a forest fir)
      per      limbs to a tier, fewest and most
      elev     the angle limbs leave the trunk at, lowest and highest (degrees)
      sag      how much they hang (1 = as usual)
      low      how long the lowest limbs are for their place (1 = full length:
               a tree grown in the open; 0.5 = dying back, in a wood)
      vary     how unlike one limb is to the next in length
      gaps     the share of limbs that are simply missing
      flag     wind-shaped: the limbs on the side `flag_az` (radians) are this
               much shorter
      lean     the top stands this far off the foot (share of the height),
               toward `lean_az`; the trunk straightens as it climbs
      fork     the trunk parts in two at this share of the height
      snag     this share of the height, at the top, is dead: bare and broken
      dead     the chance that a limb low in the crown is dead wood
      stubs    how many dead stubs the bare trunk carries (1 = as usual)
      hue      what its leaves' colour is multiplied by
    """
    spec = dict(name=name, cls=cls, H=H, base_r=base_r, crown=crown, reach=reach, seed=seed,
                shape=0.8, whorl=1.0, per=(5, 6), elev=(-14, 40), sag=1.0, low=0.5, vary=0.15, gaps=0.0,
                flag=0.0, flag_az=0.0, lean=0.0, lean_az=0.0, fork=0.0, snag=0.0, dead=0.0, stubs=1.0,
                hue=(0.95, 0.97, 0.95))
    spec.update(more)
    return spec


YOUNG_GREEN = (1.0, 1.0, 0.9)        # new growth is brighter and yellower
OLD_GREEN = (0.9, 0.94, 0.95)        # an old tree's needles are darker and bluer

FIRS = [
    # --- saplings: a stem and a few tiers of single sprays
    fir("fir_sapling_a", "sapling", 1.2, 0.012, 0.16, 0.42, 101, whorl=1.9, per=(3, 4), elev=(8, 48), low=0.9, hue=YOUNG_GREEN),
    fir("fir_sapling_b", "sapling", 1.8, 0.018, 0.14, 0.62, 102, whorl=1.8, per=(3, 5), elev=(4, 46), low=0.9, hue=YOUNG_GREEN),
    fir("fir_sapling_c", "sapling", 2.5, 0.024, 0.24, 0.7, 103, whorl=2.3, per=(3, 4), elev=(0, 44), low=0.8, gaps=0.15,
        lean=0.05, lean_az=1.0, hue=YOUNG_GREEN),
    fir("fir_sapling_d", "sapling", 3.2, 0.034, 0.1, 0.96, 104, whorl=1.6, per=(4, 5), elev=(2, 46), low=1.0, hue=YOUNG_GREEN),
    # --- young trees: a walker's height and a few more
    fir("fir_young_a", "young", 4.5, 0.05, 0.08, 1.7, 111, whorl=1.5, per=(4, 5), elev=(-4, 44), low=1.0, hue=(0.98, 1.0, 0.92)),
    fir("fir_young_b", "young", 5.6, 0.06, 0.12, 1.5, 112, whorl=1.5, per=(4, 5), elev=(0, 46), shape=0.62, low=0.9,
        hue=(0.98, 1.0, 0.92)),
    fir("fir_young_c", "young", 6.6, 0.075, 0.2, 2.3, 113, whorl=1.9, per=(3, 5), elev=(-10, 40), low=0.7, gaps=0.2, vary=0.3,
        lean=0.06, lean_az=4.0),
    fir("fir_young_d", "young", 8.0, 0.095, 0.1, 2.9, 114, whorl=1.5, per=(4, 5), elev=(-8, 42), low=0.95),
    # --- small
    fir("fir_small_a", "small", 11.0, 0.13, 0.10, 3.6, 11, whorl=1.25, per=(4, 5)),
    fir("fir_small_b", "small", 14.0, 0.17, 0.14, 3.9, 23, whorl=1.2, per=(4, 5)),
    fir("fir_small_c", "small", 12.5, 0.14, 0.12, 2.5, 131, whorl=1.2, per=(4, 5), shape=0.55, elev=(-22, 30), sag=1.3),
    fir("fir_small_d", "small", 15.0, 0.21, 0.05, 5.4, 132, whorl=1.3, per=(4, 6), shape=0.95, low=1.0, elev=(-18, 40)),
    # --- medium
    fir("fir_medium_a", "medium", 20.0, 0.26, 0.18, 4.8, 31),
    fir("fir_medium_b", "medium", 23.0, 0.30, 0.24, 4.6, 47),
    fir("fir_medium_c", "medium", 19.0, 0.27, 0.2, 5.4, 141, flag=0.72, flag_az=2.2, lean=0.1, lean_az=2.2 + math.pi,
        vary=0.25, gaps=0.08, elev=(-18, 34)),
    fir("fir_medium_d", "medium", 24.5, 0.32, 0.22, 4.9, 142, fork=0.58, vary=0.2),
    # --- tall
    fir("fir_tall_a", "tall", 30.0, 0.42, 0.27, 5.9, 7),
    fir("fir_tall_b", "tall", 33.0, 0.46, 0.34, 5.6, 59),
    fir("fir_tall_c", "tall", 28.5, 0.5, 0.2, 7.0, 151, shape=0.9, low=0.8, sag=1.3, elev=(-20, 38), vary=0.22),
    fir("fir_tall_d", "tall", 35.0, 0.4, 0.46, 4.6, 152, shape=0.7, gaps=0.14, stubs=1.6, dead=0.4, hue=OLD_GREEN),
    # --- giant
    fir("fir_giant_a", "giant", 40.0, 0.62, 0.36, 6.7, 71),
    fir("fir_giant_b", "giant", 44.0, 0.70, 0.44, 6.3, 83, hue=OLD_GREEN),
    fir("fir_giant_c", "giant", 38.0, 0.72, 0.3, 7.2, 161, snag=0.15, gaps=0.26, vary=0.32, dead=0.5, stubs=1.5, sag=1.25,
        whorl=1.15, hue=OLD_GREEN),
    fir("fir_giant_d", "giant", 47.0, 0.66, 0.4, 5.4, 162, shape=0.6, elev=(-24, 34), sag=1.2),
]

BARK_TILE_M = 1.6        # metres of trunk one tile of bark covers
NEAR_Y = 7.5             # limbs that start under this are made of sprigs at lod0
LONG = 3.4               # limbs this long bend: their cards have a fourth row, near
TWIG = 1.0               # limbs shorter than this are one sprig
FLAT_ROLL = 0.55         # how far a flat card is turned about its limb (radians)
# What wood drawn with the leaves is multiplied by, besides the bark's colour
# over the leaves': the leaves' light (it wraps, and glows through from behind,
# yellow-green) is not the bark's, and under it a trunk came out redder than
# the same trunk a level nearer.
WOOD_AS_LEAF = np.array([0.9, 1.15, 1.6])
UP = np.array([0.0, 1.0, 0.0])
GOLDEN = 0.6180339887

# trunk: (sides, rings). sprigs: the limbs within reach are made of their sprays.
# fold: how far the two halves of a limb's card hang (radians); fold_min: limbs
# shorter than this are flat all the same; rows4: long limbs get the fourth
# row. hang: the most sprays hung under a limb's card. keep / widen: the share
# of the limbs drawn, and how much wider each is for it. one: the trunk drawn
# with the leaves, one surface.
LODS = {
    "tree": [
        dict(name="lod0", trunk=(10, 10), sprigs=True, fold=0.42, fold_min=0.0, rows4=True, hang=4, stubs=True, keep=1.0, widen=1.0, leader=2),
        dict(name="lod1", trunk=(7, 7), sprigs=False, fold=0.42, fold_min=2.2, rows4=False, hang=2, stubs=True, keep=1.0, widen=1.0, leader=2),
        dict(name="lod2", trunk=(5, 5), sprigs=False, fold=0.0, fold_min=0.0, rows4=False, hang=1, stubs=False, keep=1.0, widen=1.0, leader=2, one=True),
        dict(name="lod3", trunk=(4, 4), sprigs=False, fold=0.0, fold_min=0.0, rows4=False, hang=0, stubs=False, keep=0.8, widen=1.14, leader=1, one=True, diamond=True),
    ],
    "young": [
        dict(name="lod0", trunk=(8, 6), sprigs=True, fold=0.42, fold_min=0.0, rows4=False, hang=3, stubs=False, keep=1.0, widen=1.0, leader=2),
        dict(name="lod1", trunk=(5, 4), sprigs=False, fold=0.5, fold_min=0.0, rows4=False, hang=1, stubs=False, keep=1.0, widen=1.0, leader=2, one=True),
        dict(name="lod2", trunk=(4, 3), sprigs=False, fold=0.0, fold_min=0.0, rows4=False, hang=0, stubs=False, keep=0.8, widen=1.14, leader=1, one=True, diamond=True),
    ],
    "sapling": [
        dict(name="lod0", trunk=(5, 4), sprigs=True, fold=0.42, fold_min=0.0, rows4=False, hang=2, stubs=False, keep=1.0, widen=1.0, leader=2, one=True),
        dict(name="lod1", trunk=(3, 2), sprigs=False, fold=0.0, fold_min=0.0, rows4=False, hang=0, stubs=False, keep=0.5, widen=1.35, leader=1, one=True),
    ],
}
# THE FAR CARDS' ATLAS: every fir's picture on one sheet, this wide, each at
# CARD_PPM pixels to the metre (the tallest fir comes to 2K), a small tree at
# up to CARD_SMALL times that (it is seen as near as a big one, and its sprays
# are as fine), with CARD_GUTTER pixels of its own colour about it.
CARD_SHEET = 4096
CARD_PPM = 42.5
CARD_SMALL = 2.2
CARD_GUTTER = 12


def norm(v):
    return v / (np.linalg.norm(v) + 1e-12)


def rotate(v, axis, ang):
    c, s = math.cos(ang), math.sin(ang)
    return v * c + np.cross(axis, v) * s + axis * np.dot(axis, v) * (1 - c)


def to_light(c):
    """A colour as the screen has it (sRGB) to the amount of light it is."""
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


class Mesh:
    def __init__(self, color=False):
        self.p, self.n, self.uv, self.uv1, self.c, self.idx = [], [], [], [], [], []
        self.color = color

    def vert(self, p, n, uv, wind, c=(1, 1, 1)):
        self.p.append(p); self.n.append(n); self.uv.append(uv); self.uv1.append(wind)
        self.c.append(c)
        return len(self.p) - 1

    def tri(self, a, b, c):
        self.idx += [a, b, c]

    def quad(self, a, b, c, d):
        # One winding only: the leaves are drawn from both faces by their material.
        self.idx += [a, b, c, a, c, d]

    @property
    def tris(self):
        return len(self.idx) // 3


class Atlas:
    def __init__(self, path):
        m = json.loads(Path(path).read_text())
        self.size = float(m["size"])
        self.ppm = float(m["sprig_ppm"])
        self.sprigs = m["sprigs"]
        self.boughs = m["boughs"]
        self.bark = m["bark"]
        self.sprig_len = [(s["foot"][1] - s["tip"][1]) / self.ppm for s in self.sprigs]
        # What the leaves' material multiplies the picture by (SCRIPT_flora.gd's
        # tint for the firs must be this), and the bark's: bark drawn with the
        # leaves is given the one over the other as its colour.
        self.leaf_tint = np.array(m["leaf_tint"])
        # (Tints are colours as the screen has them; a vertex's colour multiplies
        # the light itself.)
        self.bark_as_leaf = to_light(np.array(m["bark_tint"])) / to_light(self.leaf_tint) * WOOD_AS_LEAF

    def bough_for(self, L):
        """Which picture a limb of length L wears, and how much it is scaled."""
        i = int(np.argmin([abs(math.log(L / b["limb_length"])) for b in self.boughs]))
        return i, L / self.boughs[i]["limb_length"]

    def sprig_for(self, L, rng):
        """A photograph for a spray L long, and the scale that makes it so."""
        fits = [i for i, n in enumerate(self.sprig_len) if 0.74 <= L / n <= 1.18]
        i = int(rng.choice(fits)) if fits else int(np.argmin([abs(math.log(L / n)) for n in self.sprig_len]))
        return i, L / self.sprig_len[i]

    def bark_uv(self, f, y, H):
        """The strip of bark on the atlas: once round, and up it as the trunk climbs
        (at the bark's own scale while there is strip left, stretched past that)."""
        bx, by, bw, bh = self.bark["rect"]
        up = max(y, 0.0) / max(H, BARK_TILE_M * self.bark["tiles"])
        return ((bx + 8 + (bw - 16) * f) / self.size, (by + bh - 6 - (bh - 12) * min(up, 1.0)) / self.size)


class Fir:
    def __init__(self, spec, atlas):
        self.spec = spec
        self.name, self.cls = spec["name"], spec["cls"]
        self.group = self.cls if self.cls in ("sapling", "young") else "tree"
        self.H, self.base_r, self.crown, self.reach = spec["H"], spec["base_r"], spec["crown"], spec["reach"]
        self.atlas = atlas
        self.hue = np.array(spec["hue"])
        self.bend = (spec["seed"] * 0.7310585) % (2 * math.pi)
        self.live = self.H * (1 - spec["snag"])                  # the top of the living crown
        self.lead = 1.7 * min(1.0, (self.H / 30.0) ** 0.5)       # the year's shoot at the very top
        self.fork_y = self.H * spec["fork"] if spec["fork"] else None
        fa = (spec["seed"] * 1.37) % (2 * math.pi)
        self.fork_dir = np.array([math.cos(fa), 0.0, math.sin(fa)])
        self.fork_az = fa
        self.lean_dir = np.array([math.cos(spec["lean_az"]), 0.0, math.sin(spec["lean_az"])])
        self.foot = min(0.6, 0.08 * self.H)                      # how far the trunk goes into the ground
        self.describe()

    # ------------------------------------------------------------- trunk ---
    def stem_top(self, stem=0):
        return self.H if stem == 0 else self.H * 0.93

    def trunk_radius(self, y, stem=0):
        # (A broken top is the stump of a taller tree: it does not come to a point.)
        top = self.stem_top(stem) * (1.2 if self.spec["snag"] else 1.0)
        t = np.clip(y / top, 0, 1)
        flare = 0.52 * self.base_r * math.exp(-max(y, 0.0) / (0.2 + 0.6 * self.base_r))
        r = self.base_r * (1 - t) ** 0.9 + min(0.012, 0.1 * self.base_r) + flare
        if self.fork_y is not None and y > self.fork_y:
            r *= 0.76
        return r

    def trunk_center(self, y, stem=0):
        u = max(y, 0.0) / self.H
        k = self.H / 30.0
        c = np.array([0.22 * k * math.sin(u * 2.6 + 0.4 + self.bend) * u, y,
                      0.16 * k * math.sin(u * 3.7 + 1.9 + 1.7 * self.bend) * u])
        if self.spec["lean"]:
            # Off its foot, and straightening as it climbs: a tree leans, then grows up.
            c += self.lean_dir * (self.spec["lean"] * self.H * u * (1.55 - 0.55 * u))
        if self.fork_y is not None and y > self.fork_y:
            apart = 0.03 * self.H * (1.0 - math.exp(-(y - self.fork_y) / (0.09 * self.H)))
            c += self.fork_dir * (apart if stem == 0 else -apart)
        return c

    def crown_radius(self, y):
        y0 = self.H * self.crown
        t = np.clip((y - y0) / (self.live - y0), 0, 1)
        return self.reach * (1 - t) ** self.spec["shape"] + min(0.4, 0.3 * self.reach)

    def shade(self, p):
        """How lit a leaf at p is by where in the crown it is: 1 at the outside and
        the top, darker toward the trunk and low down (a crown shades itself)."""
        c = self.trunk_center(p[1])
        r = math.hypot(p[0] - c[0], p[2] - c[2])
        y0 = self.H * self.crown
        t = np.clip((p[1] - y0) / (self.live - y0), 0, 1)
        return (0.55 + 0.45 * smooth(0.08, 0.8, r / self.crown_radius(p[1]))) * (0.86 + 0.14 * t)

    def leaf_normal(self, p, card_n):
        """Out from the trunk and up, with a little of the card's own facing."""
        out = p - self.trunk_center(p[1])
        out[1] = 0.0
        n = norm(out) * 0.8 + UP * 0.62
        if card_n[1] < 0:
            card_n = -card_n
        return norm(norm(n) + card_n * 0.22)

    # -------------------------------------------------------- description ---
    def describe(self):
        """Everything random is decided here, so every level is the same tree."""
        sp = self.spec
        rng = np.random.default_rng(sp["seed"])
        H = self.H
        A = self.atlas
        self.limbs = []
        y0 = H * self.crown
        y = y0
        az = rng.uniform(0, 2 * math.pi)
        lo, hi = sp["per"]
        while y < self.live - self.lead * 0.75:
            t = (y - y0) / (self.live - y0)
            n = max(3, lo - 1) if t < 0.05 else (lo if (t < 0.12 or t > 0.86) else int(rng.integers(lo, hi + 1)))
            az += rng.uniform(0.5, 1.2)
            step = (0.62 - 0.26 * t) * (H / 30.0) ** 0.4 * sp["whorl"]
            forked = self.fork_y is not None and y > self.fork_y + 0.3
            for stem in ((0, 1) if forked else (0,)):
                if y > self.stem_top(stem) * (1 - sp["snag"]) - self.lead * 0.75:
                    continue
                count = max(2, n - 2) if forked else n
                for i in range(count):
                    if forked:
                        # (Each top's limbs grow away from the other top.)
                        a = self.fork_az + (0.0 if stem == 0 else math.pi) + ((i + 0.5) / count - 0.5) * 3.7 + rng.uniform(-0.25, 0.25)
                    else:
                        a = az + 2 * math.pi * i / n + rng.uniform(-0.3, 0.3)
                    ramp = sp["low"] + (1.0 - sp["low"]) * min(1.0, t / 0.14)
                    L = self.reach * (1 - t) ** sp["shape"] * ramp * rng.uniform(1 - sp["vary"], 1 + 0.6 * sp["vary"]) \
                        + min(0.3, 0.12 * self.reach)
                    if sp["flag"]:
                        L *= 1.0 - sp["flag"] * (0.5 + 0.5 * math.cos(a - sp["flag_az"])) ** 1.5
                    gone = rng.random() < sp["gaps"]
                    dead = t < 0.25 and rng.random() < sp["dead"]
                    limb = dict(
                        y=y + rng.uniform(-1, 1) * min(0.14, 0.25 * step), az=a, t=t, stem=stem,
                        elev=math.radians(sp["elev"][0] + (sp["elev"][1] - sp["elev"][0]) * t + rng.uniform(-7, 7)),
                        sag=rng.uniform(0.12, 0.22) * (1 - 0.6 * t) * sp["sag"], lift=rng.uniform(0.12, 0.24) * (1 - 0.5 * t),
                        roll=rng.uniform(-0.16, 0.16), tint=rng.uniform(0.88, 1.0), warm=rng.uniform(0.0, 1.0),
                        phase=rng.uniform(0, 1), mirror=bool(rng.random() < 0.5))
                    L = float(np.clip(L, 0.22, 7.2))
                    if gone:
                        continue
                    if dead:
                        limb.update(kind="dead", L=L * rng.uniform(0.35, 0.7))
                    elif L < TWIG:
                        limb["sprig"], limb["size"] = A.sprig_for(L, rng)
                        limb.update(kind="twig", L=L)
                    else:
                        limb["bough"], limb["scale"] = A.bough_for(L)
                        limb.update(kind="bough", L=L)
                    self.limbs.append(limb)
            y += step * rng.uniform(0.85, 1.15)
        # DEAD STUBS up the bare trunk under the crown: what is left of the limbs
        # the tree gave up as the wood closed in. And on a dead top, all the way up it.
        self.stubs = []
        low, high = 2.4, y0 - 0.5
        if self.group == "tree":
            for k in range(int(np.clip((high - low) / 1.1 * sp["stubs"], 0, 14))):
                self.stubs.append(dict(y=float(rng.uniform(low, high)), az=rng.uniform(0, 2 * math.pi), L=rng.uniform(0.3, 1.0),
                                       elev=math.radians(rng.uniform(-28, 4))))
        if sp["snag"]:
            for k in range(7):
                self.stubs.append(dict(y=float(rng.uniform(self.live - 1.0, H - 0.6)), az=rng.uniform(0, 2 * math.pi),
                                       L=rng.uniform(0.5, 1.9), elev=math.radians(rng.uniform(-20, 30))))

    # --------------------------------------------------------------- limbs ---
    def limb_root(self, limb):
        out = np.array([math.cos(limb["az"]), 0.0, math.sin(limb["az"])])
        return self.trunk_center(limb["y"], limb["stem"]) + out * self.trunk_radius(limb["y"], limb["stem"]) * 0.6, out

    def limb_point(self, limb, s):
        """A point on the limb's line, s from 0 at the trunk to 1 at its tip."""
        L, e = limb["L"], limb["elev"]
        base, out = self.limb_root(limb)
        # (Out and down under its weight, deepest past the middle, and up at the tip.)
        vert = L * (math.sin(e) * s - limb["sag"] * 2.4 * s * (1 - s) + limb["lift"] * s ** 3)
        return base + out * (L * s * math.cos(e)) + UP * vert

    def limb_frame(self, limb, s):
        """Along the limb, across it (level), and up out of its spray."""
        T = norm(self.limb_point(limb, min(s + 0.02, 1.02)) - self.limb_point(limb, max(s - 0.02, 0.0)))
        S = norm(np.cross(T, UP))
        S = rotate(S, T, limb["roll"])
        return T, S, np.cross(S, T)

    def limb_colour(self, limb, p, more=1.0):
        k = self.shade(p) * limb["tint"] * more
        # (Limb to limb a little warmer or cooler: no two boughs of a tree are one green.)
        return tuple(np.array([k * (0.94 + 0.06 * limb["warm"]), k, k * (0.96 - 0.08 * limb["warm"])]) * self.hue)

    def sway(self, limb, s):
        return 0.25 * (limb["y"] / self.H) ** 2 + 0.5 * s * s * min(1.0, limb["L"] / 2.0)

    def add_card(self, leaf, limb, which, flip, k, foot, d, across, wind0, shade=1.0):
        """One photograph, a card: two triangles. `k` metres to its pixel; its foot
        at `foot`, its stem along `d`."""
        A = self.atlas
        sprig = A.sprigs[which]
        facing = np.cross(across, d)
        x0, y0, w, h = sprig["rect"]
        fx, fy = sprig["foot"]
        tx, ty = sprig["tip"]
        mx = -1.0 if flip else 1.0
        # (The photograph's own stem is turned to lie along the spray's line.)
        lean = mx * math.atan2(tx - fx, fy - ty)
        c, sn = math.cos(lean), math.sin(lean)
        length = (fy - ty) * k
        ids = []
        for u, v in sprig["quad"]:
            ax, ay = (u - fx) * mx * k, (fy - v) * k
            px, py = ax * c - ay * sn, ax * sn + ay * c
            p = foot + across * px + d * py
            ids.append(leaf.vert(p, self.leaf_normal(p, facing), ((x0 + u) / A.size, (y0 + v) / A.size),
                                 (wind0 + 0.3 * max(0.0, py) / max(length, 0.1) * min(1.0, length), limb["phase"]),
                                 self.limb_colour(limb, p, shade)))
        leaf.quad(*ids)

    def add_twig(self, leaf, limb, widen=1.0):
        """A limb too short to be more than one spray."""
        base, out = self.limb_root(limb)
        e = limb["elev"]
        d = norm(out * math.cos(e) + UP * math.sin(e))
        across = rotate(norm(np.cross(d, UP)), d, limb["roll"] * 2.0)
        self.add_card(leaf, limb, limb["sprig"], limb["mirror"], limb["size"] * widen / self.atlas.ppm, base, d, across,
                      0.25 * (limb["y"] / self.H) ** 2)

    def add_spray(self, leaf, limb, sp, widen=1.0):
        """A spray of a limb's layout, where it stands in the tree."""
        k = limb["scale"]
        L = limb["L"]
        side = -sp["side"] if limb["mirror"] else sp["side"]
        s = min(sp["s"] * k / L, 1.0)
        T, S, N = self.limb_frame(limb, s)
        foot = self.limb_point(limb, s)
        if sp["kind"] == "tip":
            d = T
        elif sp["kind"] == "hang":
            # Hung under the limb, leaning out the way it grows.
            flat = norm(np.array([T[0], 0.0, T[2]]))
            d = norm(-UP + flat * 0.5 + S * side * 0.22)
        else:
            d = T * math.cos(sp["yaw"]) + S * side * math.sin(sp["yaw"])
            if sp["kind"] == "outer":
                # (It grows on from part way up the spray under it.)
                foot = foot + norm(d - N * 0.1) * sp["along"] * k
            d = norm(d - N * (0.1 + sp["droop"]))
        if sp["kind"] == "hang":
            # Every other one faces out along the limb, the rest across it: from
            # wherever a limb is seen edge-on, something under it is seen flat.
            across = S if int(sp["s"] * 97) % 2 == 0 else norm(np.cross(d, S))
        else:
            across = norm(np.cross(d, N))
            across = rotate(across, d, sp["roll"] * 0.6 * (1 if sp["flip"] else -1))
        shade = spray_shade(sp, self.atlas.boughs[limb["bough"]]["limb_length"])
        self.add_card(leaf, limb, sp["sprig"], sp["flip"] != limb["mirror"], sp["size"] * k * widen / self.atlas.ppm,
                      foot, d, across, self.sway(limb, s), shade)

    def add_bough(self, leaf, limb, fold, widen=1.0, roll=0.0, rows="3", diamond=False):
        """A limb as one card with the picture of all its sprays: cut to the picture's
        outline, three or four rows from root to tip, and folded along the limb
        when `fold` (the two halves hang, as the branchlets of a real bough do).
        `diamond`: the least of it, two triangles: a point at the root, the
        outline's widest row, a point at the tip."""
        A = self.atlas
        b = A.boughs[limb["bough"]]
        k = limb["scale"]
        mirror = limb["mirror"]
        rx, ry = b["root"]
        L = limb["L"]
        strips = b["strips"]["3" if diamond else rows]
        made = []
        for r, (y_m, wl, wr) in enumerate(strips):
            s = np.clip((b["root_s"] + y_m) * k / L, 0.0, 1.0)
            T, S, N = self.limb_frame(limb, s)
            if roll:
                S = rotate(S, T, roll)
                N = np.cross(S, T)
            # (Rows past the limb's end run on along its last direction.)
            mid = self.limb_point(limb, s) + T * ((b["root_s"] + y_m) * k - s * L)
            if mirror:
                wl, wr = wr, wl
            v = (ry - y_m * b["ppm"]) / A.size
            w0 = self.sway(limb, s)
            if diamond and r != 1:
                across = ((wr - wl) * 0.5,)
            elif fold:
                across = (-wl, 0.0, wr)
            else:
                across = (-wl, wr)
            row = []
            for x in across:
                reach = abs(x) * k * widen
                p = mid + S * (math.copysign(reach, x) * math.cos(fold)) - N * (reach * math.sin(fold))
                u = (rx + (-x if mirror else x) * b["ppm"]) / A.size
                row.append(leaf.vert(p, self.leaf_normal(p, N), (u, v), (w0 + 0.1 * min(1.0, reach), limb["phase"]),
                                     self.limb_colour(limb, p)))
            made.append((row, wl + wr))
        if diamond:
            (root,), (left, right), (tip,) = made[0][0], made[1][0], made[2][0]
            leaf.quad(root, right, tip, left)
            return
        for (lo, lo_w), (hi, hi_w) in zip(made[:-1], made[1:]):
            # (A row no wider than the limb's own wood is a point: the root of a kite.)
            point = lo_w < 0.24
            if fold:
                if point:
                    leaf.tri(lo[1], hi[1], hi[0])
                    leaf.tri(lo[1], hi[2], hi[1])
                else:
                    leaf.quad(lo[0], lo[1], hi[1], hi[0])
                    leaf.quad(lo[1], lo[2], hi[2], hi[1])
            elif point:
                leaf.tri(lo[0], hi[1], hi[0])
            else:
                leaf.quad(lo[0], lo[1], hi[1], hi[0])

    # --------------------------------------------------------------- build ---
    def add_tube(self, mesh, pts, radii, sides, uvs, winds, colour=(1, 1, 1)):
        rings = []
        ref = np.array([1.0, 0, 0])
        for i, p in enumerate(pts):
            T = norm(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
            a_ = norm(ref - T * np.dot(ref, T))
            b_ = np.cross(T, a_)
            ring = []
            for k in range(sides + 1):
                a = 2 * math.pi * k / sides
                d = a_ * math.cos(a) + b_ * math.sin(a)
                ring.append(mesh.vert(p + d * radii[i], d, uvs(i, k / sides), winds[i], colour))
            rings.append(ring)
        for i in range(len(rings) - 1):
            for k in range(sides):
                mesh.quad(rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k])

    def add_wood(self, bark, leaf, one, pts, radii, sides, along, winds, round_=1.0):
        """Wood: the bark's own surface, or (`one`) the leaves' with the atlas's bark.
        `along` is each ring's distance up or out, metres."""
        A = self.atlas
        if one:
            self.add_tube(leaf, pts, radii, sides, lambda i, f: A.bark_uv(f, along[i], self.H), winds, tuple(A.bark_as_leaf))
        else:
            self.add_tube(bark, pts, radii, sides, lambda i, f: (round_ * f, along[i] / BARK_TILE_M), winds)

    def build(self, lod):
        A = self.atlas
        H = self.H
        sp = self.spec
        bark, leaf = Mesh(), Mesh(color=True)
        one = lod.get("one", False)

        # THE TRUNK: rings packed toward the flared foot, which stands a little
        # under the ground (the tree is on a slope as often as not).
        sides, rings = lod["trunk"]
        ys = [-self.foot] + [H * (i / (rings - 1)) ** 1.7 for i in range(1, rings)]
        if rings >= 7:
            ys[1] = 0.22
        radii = [self.trunk_radius(y) if (y < H or sp["snag"]) else 0.004 for y in ys]
        if sp["snag"]:
            ys.append(H + 0.35)          # the splintered end
            radii.append(0.03)
        around = 2.0 if self.base_r >= 0.2 else 1.0
        self.add_wood(bark, leaf, one, [self.trunk_center(y) for y in ys], radii, sides, ys,
                      [(0.25 * (max(y, 0.0) / H) ** 2, 0.0) for y in ys], around)
        if self.fork_y is not None:
            # The second top, out of the side of the first.
            top = self.stem_top(1)
            ys2 = [self.fork_y - 0.5 + (top - self.fork_y + 0.5) * (i / max(2, rings // 2)) for i in range(max(2, rings // 2) + 1)]
            self.add_wood(bark, leaf, one, [self.trunk_center(y, 1) for y in ys2],
                          [self.trunk_radius(y, 1) if y < top else 0.004 for y in ys2], max(3, sides - 2), ys2,
                          [(0.25 * (y / H) ** 2, 0.0) for y in ys2], around)
        if lod["stubs"]:
            for st in self.stubs:
                out = np.array([math.cos(st["az"]), 0.0, math.sin(st["az"])])
                a = self.trunk_center(st["y"]) + out * self.trunk_radius(st["y"]) * 0.7
                b = a + (out * math.cos(st["elev"]) + UP * math.sin(st["elev"])) * st["L"]
                r = 0.012 + 0.02 * st["L"]
                w = (0.25 * (st["y"] / H) ** 2, 0.0)
                self.add_wood(bark, leaf, one, [a, b], [r, r * 0.45], 3, [0.0, st["L"]], [w, w], 0.3)

        layouts = [b["sprays"] for b in A.boughs]
        for li, limb in enumerate(self.limbs):
            L = limb["L"]
            kept = lod["keep"] >= 1.0 or (li * GOLDEN) % 1.0 < lod["keep"]
            if limb["kind"] == "dead":
                # Bare wood, hanging: the crown's dead skirt.
                if lod["stubs"]:
                    ss = [0.0, 0.55, 1.0]
                    r0 = min(0.014 + 0.012 * L, self.trunk_radius(limb["y"]) * 0.5)
                    self.add_wood(bark, leaf, one, [self.limb_point(limb, s) for s in ss], [r0 * (1 - 0.8 * s) for s in ss], 3,
                                  [L * s for s in ss], [(self.sway(limb, s), limb["phase"]) for s in ss], 0.5)
                continue
            if limb["kind"] == "twig":
                if kept:
                    self.add_twig(leaf, limb, lod["widen"])
                continue
            sprays = layouts[limb["bough"]]
            if lod["sprigs"] and limb["y"] < NEAR_Y:
                # WOOD, and every spray a card of its own.
                ss = [0.0, 0.9] if L < 3.0 else [0.0, 0.42, 0.9]
                r0 = min(limb_radius(L, 0.0), self.trunk_radius(limb["y"], limb["stem"]) * 0.5)
                self.add_wood(bark, leaf, one, [self.limb_point(limb, s) for s in ss], [r0 * (1 - 0.82 * s) for s in ss], 3,
                              [L * s for s in ss], [(self.sway(limb, s), limb["phase"]) for s in ss], 0.5)
                for spray in sprays:
                    self.add_spray(leaf, limb, spray)
                continue
            if not kept:
                continue
            # (Flat cards are turned well about their limbs, one way and the other:
            # a crown of level plates is a stack of blades from the side, and from
            # the side is how a tree is seen. Turned, each shows its leaves.)
            fold = lod["fold"] if L >= lod["fold_min"] else 0.0
            # (And no two by the same amount: a crown is not a fan.)
            roll = 0.0 if fold else (1 if li % 2 else -1) * FLAT_ROLL * (0.6 + 0.8 * ((li * GOLDEN) % 1.0))
            self.add_bough(leaf, limb, fold, lod["widen"], roll, "4" if lod["rows4"] and L >= LONG else "3", lod.get("diamond", False))
            for spray in [s_ for s_ in sprays if s_["kind"] == "hang"][:lod["hang"]]:
                self.add_spray(leaf, limb, spray, lod["widen"])

        # THE LEADER: the year's shoot at the very top of each stem, stood on end.
        if not sp["snag"]:
            for stem in ((0, 1) if self.fork_y is not None else (0,)):
                for i in range(lod["leader"]):
                    self.add_leader(leaf, stem, math.pi * i / lod["leader"] + 0.4 + stem)
        return bark, leaf

    def add_leader(self, leaf, stem, turn):
        A = self.atlas
        top = self.stem_top(stem)
        base = self.trunk_center(top - self.lead * 0.8, stem)
        S = np.array([math.cos(turn), 0.0, math.sin(turn)])
        N = np.cross(S, UP)
        lit = tuple(np.array([0.97, 1.0, 0.93]) * self.hue)
        if self.lead < TWIG:
            # (A small tree's is a single spray.)
            rng = np.random.default_rng(self.spec["seed"] + 7)
            which, size = A.sprig_for(max(0.3, self.lead * 1.15), rng)
            limb = dict(y=top - self.lead, tint=1.0, warm=0.5, phase=0.5)
            self.add_card(leaf, limb, which, False, size / A.ppm, base, UP, S, 0.25)
            return
        bough, k = A.bough_for(self.lead)
        b = A.boughs[bough]
        rx, ry = b["root"]
        made = []
        for y_m, wl, wr in b["strips"]["3"]:
            p0 = base + UP * (b["root_s"] + y_m) * k
            row = []
            for x in (-wl, wr):
                p = p0 + S * x * k
                row.append(leaf.vert(p, norm(self.leaf_normal(p, N) + UP * 0.3), ((rx + x * b["ppm"]) / A.size, (ry - y_m * b["ppm"]) / A.size),
                                     (0.25 + 0.12 * y_m / b["limb_length"], 0.5), lit))
            made.append(row)
        for lo, hi in zip(made[:-1], made[1:]):
            leaf.quad(lo[0], lo[1], hi[1], hi[0])

    # ------------------------------------------------------------ far card ---
    def card(self, bark, leaf):
        """THE FAR CARD, cut to the tree: five rows up it, each as wide as the tree is
        there (seen from +Z, as the picture on it is baked), so that the card is
        the crown and its stem and not the rectangle round them: far trees are
        thousands, and what they cost is the pixels their cards cover."""
        pts = []
        for m in (bark, leaf):
            if not m.p:
                continue
            p = np.asarray(m.p)
            idx = np.asarray(m.idx).reshape(-1, 3)
            for a, b in ((0, 1), (1, 2), (2, 0)):
                for f in (0.0, 0.25, 0.5, 0.75):
                    pts.append(p[idx[:, a]] * (1 - f) + p[idx[:, b]] * f)
        pts = np.concatenate(pts)
        pad = min(0.18, 0.04 * self.H)
        y0, y1 = float(pts[:, 1].min()) - pad, float(pts[:, 1].max()) + pad
        # (The widest the tree is in each slice of its height, and a hand more.)
        cut = max(0.05, (y1 - y0) / 160.0)
        bins = np.clip(((pts[:, 1] - y0) / cut).astype(int), 0, int((y1 - y0) / cut))
        wide = np.zeros(bins.max() + 1)
        np.maximum.at(wide, bins, np.abs(pts[:, 0]) + pad)
        at = y0 + (np.arange(len(wide)) + 0.5) * cut
        has = wide > 0
        full = float(wide.max()) * 1.02
        best = None
        steps = [y0 + (y1 - y0) * k / 16.0 for k in range(1, 16)]
        # (Both ends of a slice must be inside: each is asked twice.)
        asked = np.concatenate([at[has] - cut / 2, at[has] + cut / 2]).clip(y0, y1)
        widths = -np.concatenate([wide[has], wide[has]])
        for i in range(len(steps)):
            for j in range(i + 1, len(steps)):
                for k in range(j + 1, len(steps)):
                    ys = [y0, steps[i], steps[j], steps[k], y1]
                    w = -fit_side(ys, asked, widths, -full, -min(0.15, full * 0.2), full / 150.0)
                    area = sum((w[r] + w[r + 1]) * (ys[r + 1] - ys[r]) for r in range(len(ys) - 1))
                    if best is None or area < best[0]:
                        best = (area, ys, w)
        area, ys, w = best
        half = float(max(w))
        ppm = CARD_PPM * float(np.clip((30.0 / self.H) ** 0.35, 1.0, CARD_SMALL))
        return dict(y0=round(y0, 4), y1=round(y1, 4), half=round(half, 4),
                    rows=[[round(float(y), 4), round(float(x), 4)] for y, x in zip(ys, w)],
                    px=[int(math.ceil(2 * half * ppm / 4.0) * 4), int(math.ceil((y1 - y0) * ppm / 4.0) * 4)],
                    share=round(area / (2 * half * (y1 - y0)), 3))


def pack_cards(cards):
    """Where each fir's picture goes on the sheet: tallest first, each set down
    as low as it will go on what is there already (a skyline), and of the
    lowest places the leftmost. Returns the sheet's height; each card gets its
    `rect` (x, y, w, h)."""
    g = CARD_GUTTER
    best = None
    # (Which order packs lowest is found by trying a few.)
    for key in (lambda c: (-c["px"][1], -c["px"][0]), lambda c: (-c["px"][0] * c["px"][1],), lambda c: (-c["px"][0], -c["px"][1])):
        sky = [[0, 0, CARD_SHEET]]           # x, y, width: the outline of what is down, left to right
        rects = {}
        for c in sorted(cards, key=key):
            w, h = c["px"][0] + 2 * g, c["px"][1] + 2 * g
            put = None
            for i, (x, _, _) in enumerate(sky):
                if x + w > CARD_SHEET:
                    break
                # (Standing here it rests on the highest of the pieces under it.)
                y, across, j = 0, 0, i
                while across < w:
                    y = max(y, sky[j][1])
                    across += sky[j][2]
                    j += 1
                if put is None or y < put[1]:
                    put = (x, y, i)
            x, y, i = put
            rects[id(c)] = [x + g, y + g, c["px"][0], c["px"][1]]
            # The outline over it: one piece, and what it covered goes.
            end = x + w
            fresh = [[x, y + h, w]]
            for sx, sy, sw in sky[i:]:
                if sx + sw > end:
                    fresh.append([max(sx, end), sy, sx + sw - max(sx, end)])
            sky = sky[:i] + fresh
        top = max(y for _, y, _ in sky)
        if best is None or top < best[0]:
            best = (top, rects)
    for c in cards:
        c["rect"] = best[1][id(c)]
    return int(math.ceil(best[0] / 64.0) * 64)


def write_table(path, manifest, sheet):
    """scripts/world/DATA_firs.gd: what the game knows of the firs."""
    trees = [e for e in manifest if e["cls"] not in ("sapling", "young")]
    young = [e for e in manifest if e["cls"] in ("sapling", "young")]

    def names(es):
        return "[" + ", ".join(f'"{e["name"]}"' for e in es) + "]"

    def nums(es, key):
        return "[" + ", ".join(f'{e[key]:g}' for e in es) + "]"

    lines = [
        "# WRITTEN BY tools/build_fir.py, with the firs themselves: not to be changed by hand.",
        "# (The firs are described there, each a row of numbers; this is what the game",
        "# needs of them.)",
        "",
        "## The trees proper, small to giant, four to a size: what a wood is made of,",
        "## what is felled and walked into (SCRIPT_flora.gd's \"trees\"). And each one's",
        "## trunk at the ground, its radius in metres.",
        f"const TREES := {names(trees)}",
        f"const TREE_TRUNKS := {nums(trees, 'trunk')}",
        "## The young wood under and about them: four saplings, four young trees.",
        f"const YOUNG := {names(young)}",
        f"const YOUNG_TRUNKS := {nums(young, 'trunk')}",
        "## How many meshes each has, nearest first (<fir>_lod0.gltf and on).",
        "const LEVELS := {" + ", ".join(f'"{e["name"]}": {len(e["lods"])}' for e in manifest) + "}",
        "## How tall each stands, metres.",
        "const HEIGHTS := {" + ", ".join(f'"{e["name"]}": {e["height"]:g}' for e in manifest) + "}",
        "",
        "## THE FAR CARDS. Every fir a long way off is one card with its picture on it,",
        "## and the pictures are all on one sheet (assets/fir/textures/impostors/",
        "## fir_cards_basecolor.png, baked by tools/bake_tree_impostors.gd): its size",
        "## in pixels, and for each fir where its picture is on it (x, y, width, height)",
        "## and the card's outline: five rows up the tree, each its height and half",
        "## its width there, metres (the picture is the rectangle round them).",
        f"const CARD_SHEET := Vector2({CARD_SHEET}, {sheet})",
        "const CARDS := {",
    ]
    for e in manifest:
        c = e["card"]
        rows = ", ".join(f"{y:g}, {w:g}" for y, w in c["rows"])
        lines.append(f'\t"{e["name"]}": {{"rect": [{", ".join(str(v) for v in c["rect"])}], "rows": [{rows}]}},')
    lines.append("}")
    Path(path).write_text("\n".join(lines) + "\n")


# ------------------------------------------------------------ glTF writer ---
TEX = "../textures/"
SAMPLER_REPEAT = dict(magFilter=9729, minFilter=9987, wrapS=10497, wrapT=10497)
SAMPLER_CLAMP = dict(magFilter=9729, minFilter=9987, wrapS=33071, wrapT=33071)


def material_bark():
    return dict(name="fir_bark", sampler=SAMPLER_REPEAT,
                base=TEX + "pine_bark_basecolor.jpg", normal=TEX + "pine_bark_normal.jpg",
                orm=TEX + "pine_bark_orm.jpg", extra=dict(), pbr=dict(roughnessFactor=1.0))


def material_leaf(atlas):
    return dict(name="fir_needles", sampler=SAMPLER_CLAMP,
                base=TEX + "fir_atlas_basecolor.png", normal=None, orm=None,
                extra=dict(alphaMode="MASK", alphaCutoff=0.38, doubleSided=True),
                pbr=dict(roughnessFactor=0.62, baseColorFactor=[*[float(v) for v in atlas.leaf_tint], 1.0]))


def write_gltf(path_stem, node_name, parts):
    """parts: list of (Mesh, material description)."""
    path_stem = Path(path_stem)
    path_stem.parent.mkdir(parents=True, exist_ok=True)
    blob = bytearray()
    views, accessors = [], []
    samplers, images, textures, materials, prims = [], [], [], [], []

    def push(arr, target, ctype, atype, minmax=False, normalized=False):
        while len(blob) % 4:
            blob.append(0)
        data = arr.tobytes()
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data), target=target))
        blob.extend(data)
        acc = dict(bufferView=len(views) - 1, componentType=ctype, count=len(arr), type=atype)
        if normalized:
            acc["normalized"] = True
        if minmax:
            acc["min"] = [float(x) for x in arr.min(axis=0)]
            acc["max"] = [float(x) for x in arr.max(axis=0)]
        accessors.append(acc)
        return len(accessors) - 1

    def tex(uri, sampler):
        if sampler not in samplers:
            samplers.append(sampler)
        images.append(dict(uri=uri))
        textures.append(dict(sampler=samplers.index(sampler), source=len(images) - 1))
        return dict(index=len(textures) - 1)

    for m, md in parts:
        pbr = dict(baseColorTexture=tex(md["base"], md["sampler"]), metallicFactor=0.0, **md["pbr"])
        mat = dict(name=md["name"], pbrMetallicRoughness=pbr, **md["extra"])
        if md["normal"]:
            mat["normalTexture"] = tex(md["normal"], md["sampler"])
        if md["orm"]:
            orm = tex(md["orm"], md["sampler"])
            pbr["metallicRoughnessTexture"] = orm
            mat["occlusionTexture"] = orm
        materials.append(mat)
        attrs = dict(
            POSITION=push(np.asarray(m.p, np.float32), 34962, 5126, "VEC3", minmax=True),
            NORMAL=push(np.asarray(m.n, np.float32), 34962, 5126, "VEC3"),
            TEXCOORD_0=push(np.asarray(m.uv, np.float32), 34962, 5126, "VEC2"),
            TEXCOORD_1=push(np.asarray(m.uv1, np.float32), 34962, 5126, "VEC2"),
        )
        if m.color:
            c = np.clip(np.asarray(m.c), 0, 1)
            rgba = np.concatenate([c, np.ones((len(c), 1))], axis=1)
            attrs["COLOR_0"] = push((rgba * 255 + 0.5).astype(np.uint8), 34962, 5121, "VEC4",
                                    normalized=True)
        big = len(m.p) >= 65536
        idx = push(np.asarray(m.idx, np.uint32 if big else np.uint16), 34963,
                   5125 if big else 5123, "SCALAR")
        prims.append(dict(attributes=attrs, indices=idx, material=len(materials) - 1, mode=4))

    gltf = dict(
        asset=dict(version="2.0", generator="tools/build_fir.py"),
        scene=0,
        scenes=[dict(nodes=[0])],
        nodes=[dict(name=node_name, mesh=0)],
        meshes=[dict(name=node_name, primitives=prims)],
        materials=materials, textures=textures, samplers=samplers, images=images,
        buffers=[dict(uri=path_stem.name + ".bin", byteLength=len(blob))],
        bufferViews=views,
        accessors=accessors,
    )
    path_stem.with_suffix(".bin").write_bytes(bytes(blob))
    path_stem.with_suffix(".gltf").write_text(json.dumps(gltf, indent=1))


def main():
    out_dir = Path(sys.argv[1])
    atlas = Atlas(out_dir / "textures" / "fir_atlas.json")
    manifest = []
    for spec in FIRS:
        tree = Fir(spec, atlas)
        entry = dict(name=tree.name, cls=tree.cls, height=tree.H, trunk=tree.base_r, limbs=len(tree.limbs), lods=[])
        lods = LODS[tree.group]
        for lod in lods:
            bark, leaf = tree.build(lod)
            stem = f'{tree.name}_{lod["name"]}'
            parts = [(leaf, material_leaf(atlas))] if lod.get("one") else [(bark, material_bark()), (leaf, material_leaf(atlas))]
            write_gltf(out_dir / tree.name / stem, stem.replace("_lod", "_LOD"), parts)
            p = np.asarray(bark.p + leaf.p)
            if lod["name"] == "lod0":
                entry["radius"] = float(np.abs(p[:, [0, 2]]).max())
                entry["top"] = float(p[:, 1].max())
                entry["card"] = tree.card(bark, leaf)
            entry["lods"].append(dict(file=f'{tree.name}/{stem}.gltf', triangles=bark.tris + leaf.tris, vertices=len(p),
                                      surfaces=len(parts)))
        # (Levels a fir no longer has, from before: gone, with what the engine made of them.)
        keep = {f'{tree.name}_{lod["name"]}' for lod in lods}
        for old in (out_dir / tree.name).glob("*"):
            if old.name.split(".")[0] not in keep:
                old.unlink()
        kinds = {k: sum(1 for l in tree.limbs if l["kind"] == k) for k in ("bough", "twig", "dead")}
        near = sum(1 for l in tree.limbs if l["kind"] == "bough" and l["y"] < NEAR_Y)
        print(f'{tree.name:14s} {tree.H:5.1f} m  limbs {kinds["bough"]:3d} ({near:3d} of sprigs) + {kinds["twig"]:3d} twigs + {kinds["dead"]:2d} dead  tris ' +
              " / ".join(str(l["triangles"]) for l in entry["lods"]) +
              f'  card {100 * entry["card"]["share"]:.0f}% of its rectangle, {entry["card"]["px"][0]}x{entry["card"]["px"][1]}')
        manifest.append(entry)
    sheet = pack_cards([e["card"] for e in manifest])
    used = sum(e["card"]["px"][0] * e["card"]["px"][1] for e in manifest)
    print(f"far cards: one sheet {CARD_SHEET} x {sheet}, {100.0 * used / (CARD_SHEET * sheet):.0f}% of it pictures")
    (out_dir / "manifest.json").write_text(json.dumps(dict(card_sheet=[CARD_SHEET, sheet], firs=manifest), indent=1))
    write_table(Path(__file__).resolve().parent.parent / "scripts" / "world" / "DATA_firs.gd", manifest, sheet)


if __name__ == "__main__":
    main()
