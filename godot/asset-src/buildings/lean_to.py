"""Lean-to work shelter for the villages of Saint's Rest (original asset).

A single-pitch shingled roof on four posts, a plank back wall, half-height
side boards, a plank floor and a firewood stack. Origin at the floor centre,
front faces Blender -Y (Godot +Z), units are metres.

Run from godot/:
  /opt/bpyenv/bin/python asset-src/buildings/lean_to.py -- assets/models/buildings/lean_to.glb
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import blender_helpers as bh  # noqa: E402

W, D = 3.2, 2.6           # footprint
FRONT_H, BACK_H = 1.95, 2.35
POST = 0.15


def build():
    bh.reset()
    rnd = random.Random(7)
    wood = bh.material("Wood", "#8a6a48", roughness=0.85)
    dark = bh.material("DarkWood", "#5a4330", roughness=0.9)
    shingle = bh.material("Shingle", "#6b5643", roughness=0.92)
    stone = bh.material("Stone", "#837d72", roughness=0.95)
    bark = bh.material("Bark", "#4d3b2c", roughness=0.95)
    cut = bh.material("CutWood", "#c9a776", roughness=0.8)

    hx, hy = W / 2 - POST / 2, D / 2 - POST / 2
    # Stone sill and plank floor.
    bh.box("Sill", (0, 0, 0.07), (W + 0.1, D + 0.1, 0.14), stone, bevel=0.03)
    for i in range(9):
        x = -W / 2 + 0.18 + i * (W - 0.36) / 8
        bh.box("Floor%d" % i, (x, 0, 0.16), (0.33, D - 0.1, 0.05), wood, bevel=0.01)
    # Posts: taller at the back so the roof sheds rain forward.
    for sx in (-1, 1):
        bh.box("PostF%d" % sx, (sx * hx, -hy, FRONT_H / 2), (POST, POST, FRONT_H), dark, bevel=0.02)
        bh.box("PostB%d" % sx, (sx * hx, hy, BACK_H / 2), (POST, POST, BACK_H), dark, bevel=0.02)
        # Diagonal brace under the front beam.
        bh.box("Brace%d" % sx, (sx * (hx - 0.28), -hy, FRONT_H - 0.25), (0.6, 0.08, 0.08), dark,
               bevel=0.01, rotation=(0, sx * 40, 0))
    bh.box("BeamF", (0, -hy, FRONT_H + 0.06), (W + 0.3, 0.16, 0.14), dark, bevel=0.02)
    bh.box("BeamB", (0, hy, BACK_H + 0.06), (W + 0.3, 0.16, 0.14), dark, bevel=0.02)
    # Rafters and shingle courses along the pitch.
    run = D + 0.7
    rise = BACK_H - FRONT_H
    pitch = math.degrees(math.atan2(rise, D - POST))
    length = math.hypot(run, rise)
    mid_z = (FRONT_H + BACK_H) / 2 + 0.16
    for i in range(5):
        x = -W / 2 + 0.05 + i * (W - 0.1) / 4
        bh.box("Rafter%d" % i, (x, 0, mid_z), (0.09, length, 0.1), dark, bevel=0.01, rotation=(pitch, 0, 0))
    rows = 7
    for r in range(rows):
        t = (r + 0.5) / rows - 0.5
        y = t * run * math.cos(math.radians(pitch))
        z = mid_z + 0.09 + t * length * math.sin(math.radians(pitch)) + 0.02 * (r % 2)
        bh.box("Shingles%d" % r, (rnd.uniform(-0.03, 0.03), y, z), (W + 0.5, length / rows + 0.12, 0.05),
               shingle, bevel=0.01, rotation=(pitch + 3, 0, 0))
    # Plank back wall.
    for i in range(11):
        x = -W / 2 + 0.15 + i * (W - 0.3) / 10
        h = BACK_H - 0.05 + rnd.uniform(-0.04, 0.02)
        bh.box("Back%d" % i, (x, hy + 0.08, h / 2 + 0.1), (0.27, 0.05, h - 0.1), wood, bevel=0.01)
    # Half-height side boards.
    for sx in (-1, 1):
        for b in range(3):
            bh.box("Side%d_%d" % (sx, b), (sx * (hx + 0.08), 0, 0.35 + b * 0.32), (0.05, D - 0.1, 0.26),
                   wood, bevel=0.01, rotation=(rnd.uniform(-1, 1), 0, 0))
    # Firewood stacked against the back wall.
    for layer in range(4):
        for i in range(7 - layer):
            x = -1.05 + layer * 0.12 + i * 0.25
            z = 0.32 + layer * 0.21
            log = bh.cylinder("Log%d_%d" % (layer, i), (x, hy - 0.42, z), 0.11, 0.75, bark, None,
                              segments=10, rotation=(90, 0, rnd.uniform(-4, 4)))
            bh.cylinder("LogEnd%d_%d" % (layer, i), (x, hy - 0.79, z), 0.1, 0.02, cut, None,
                        segments=10, rotation=(90, 0, 0))
    # A chopping block.
    bh.cylinder("Block", (0.95, -0.4, 0.42), 0.24, 0.5, bark, None, segments=12)
    bh.cylinder("BlockTop", (0.95, -0.4, 0.675), 0.23, 0.02, cut, None, segments=12)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[0] if argv else "assets/models/buildings/lean_to.glb"
    build()
    bh.export(out, "asset-src/blend/buildings/lean_to.blend")
