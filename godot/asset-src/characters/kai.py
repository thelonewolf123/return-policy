"""Kai, Return Policy's original wandering spellcaster (procedural rebuild).

Design brief: a lean, realistic young mage (1.78 m, ~7.5 heads) in a deep
teal travelling coat with a high indigo collar and short shoulder mantle,
cream undershirt showing at a V opening, bronze trim, a leather belt with
pouches, leather bracers and boots, swept blue-black hair in clumped strands,
and a tall gnarled wooden staff whose three prongs cradle a glowing focus
crystal. The design is original to this project.

Build (from godot/):
    /opt/bpyenv/bin/python asset-src/characters/kai.py -- \
        assets/models/characters/kai.glb asset-src/characters/kai-preview.png
Debug: add --debug-shape [--legs|--head|--hands] (and --no-export) to write
software renders to /tmp/kaishots/shape.png instead of the preview.

Construction: the clothed body, the head and the palms are unions of lofted
primitives fused by a voxel remesh, smoothed and decimated, so limbs and
torso are one continuous surface. Weights are smooth capsule-distance
falloffs. Animation is authored as key poses (FK for spine/off-hand, IK for
feet, the staff hand and two-handed grips), interpolated with monotone
cubics, layered with springy overlap, a cloth-chain simulation for the four
coat panels (which also swing with the thighs) and hair, then baked every
frame at 30 fps into one NLA track per clip.

Front is Blender -Y (Godot +Z), feet at Z=0, metres. Root never moves.
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import bpy  # noqa: E402
import bmesh  # noqa: E402
import numpy as np  # noqa: E402
import blender_helpers as bh  # noqa: E402
from mathutils import Euler, Matrix, Quaternion, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

RAW = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
positional = [a for a in RAW if not a.startswith("--")]
OUT = os.path.abspath(positional[0]) if positional else os.path.join(
    HERE, "..", "..", "assets", "models", "characters", "kai.glb")
PREVIEW = os.path.abspath(positional[1]) if len(positional) > 1 else None
BLEND = os.path.join(HERE, "..", "blend", "characters", "kai.blend")

FPS = 30
bh.reset()
bpy.context.scene.render.fps = FPS
RNG = random.Random(1778)
V = Vector
SIDES = (("L", 1.0), ("R", -1.0))


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


# --- materials -------------------------------------------------------------------
M = {
    "Skin": bh.material("Skin", "#d9a27e", 0.58),
    "Hair": bh.material("Hair", "#141a28", 0.55),
    "Robe": bh.material("Robe", "#1d4f5e", 0.8),
    "RobeDark": bh.material("RobeDark", "#1b2347", 0.82),
    "Cream": bh.material("Cream", "#e4dac0", 0.86),
    "BronzeTrim": bh.material("BronzeTrim", "#b4843f", 0.36, 0.8),
    "Leather": bh.material("Leather", "#6a4328", 0.72),
    "Boot": bh.material("Boot", "#3b2a20", 0.78),
    "Trousers": bh.material("Trousers", "#2a2f3b", 0.88),
    "StaffWood": bh.material("StaffWood", "#5c3b23", 0.74),
    "StaffFocus": bh.material("StaffFocus", "#8fe8ff", 0.12, 0.0, emission="#55d8ff", strength=7.0),
    "EyeWhite": bh.material("EyeWhite", "#ece6dc", 0.3),
    "Iris": bh.material("Iris", "#2f7a8a", 0.28),
    "Pupil": bh.material("Pupil", "#0a0c10", 0.25),
    "Mouth": bh.material("Mouth", "#8c4a44", 0.6),
}
MAT_NAMES = list(M.keys())
MAT_INDEX = {n: i for i, n in enumerate(MAT_NAMES)}

# --- landmarks (rest pose: arms in a 40 degree A-pose) ---------------------------
ARM_ANGLE = math.radians(40.0)
J = {
    "pelvis": V((0, 0.0, 0.95)), "spine": V((0, 0.0, 1.05)), "spine2": V((0, 0.006, 1.17)),
    "chest": V((0, 0.004, 1.29)), "neck": V((0, 0.014, 1.455)), "head": V((0, 0.006, 1.585)),
    "crown": V((0, 0.006, 1.78)),
}
ARM_DIR = {}
HAND = {}
for s, sx in SIDES:
    a = V((math.sin(ARM_ANGLE) * sx, 0.0, -math.cos(ARM_ANGLE)))
    ARM_DIR[s] = a
    J["clav" + s] = V((0.024 * sx, -0.004, 1.428))
    J["shoulder" + s] = V((0.178 * sx, 0.012, 1.428))
    J["elbow" + s] = J["shoulder" + s] + a * 0.285
    J["wrist" + s] = J["elbow" + s] + a * 0.255
    J["knuckle" + s] = J["wrist" + s] + a * 0.092
    J["hip" + s] = V((0.092 * sx, 0.006, 0.93))
    J["knee" + s] = V((0.104 * sx, -0.012, 0.505))
    J["ankle" + s] = V((0.112 * sx, 0.014, 0.088))
    J["ball" + s] = V((0.116 * sx, -0.100, 0.026))
    J["toe" + s] = V((0.118 * sx, -0.172, 0.022))
    # Hand frame: Y along the hand, Z = palm normal (palm faces the body and
    # down), X = Y x Z (knuckle line). t is the sign along X of the thumb,
    # which points to the world front in the rest pose.
    yh = a
    zh = V((-math.cos(ARM_ANGLE) * sx, 0.0, -math.sin(ARM_ANGLE)))
    xh = yh.cross(zh)
    HAND[s] = {"o": J["wrist" + s], "x": xh, "y": yh, "z": zh, "t": 1.0 if xh.y < 0 else -1.0}


def hand_pt(s, x, y, z):
    h = HAND[s]
    return h["o"] + h["x"] * x + h["y"] * y + h["z"] * z


def hand_vec(s, x, y, z):
    h = HAND[s]
    return h["x"] * x + h["y"] * y + h["z"] * z


# --- generic builders ------------------------------------------------------------
def union_object(name, parts, voxel, smooth_iter, smooth_factor, target_tris, post=None):
    """Fuse closed primitives into one watertight, smoothed, decimated mesh."""
    verts, faces = bh.vf_merge(parts)
    obj = bh.mesh_object(name, verts, faces)
    rem = obj.modifiers.new("fuse", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = voxel
    rem.adaptivity = 0.0
    if smooth_iter:
        sm = obj.modifiers.new("soften", "SMOOTH")
        sm.factor = smooth_factor
        sm.iterations = smooth_iter
    bh.apply_modifiers(obj)
    if post:
        post(obj)
    tris = tri_count(obj)
    if target_tris and tris > target_tris:
        dec = obj.modifiers.new("budget", "DECIMATE")
        dec.ratio = target_tris / tris
        dec.use_collapse_triangulate = True
        bh.apply_modifiers(obj)
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    return obj


def set_materials(obj, names):
    """Assign the global material list, then a material name per polygon."""
    obj.data.materials.clear()
    for n in MAT_NAMES:
        obj.data.materials.append(M[n])
    if isinstance(names, str):
        names = [names] * len(obj.data.polygons)
    obj.data.polygons.foreach_set("material_index", [MAT_INDEX[n] for n in names])


def solidify(obj, thickness, offset=-1.0, base=None, inner=None, rim=None):
    """Give a sheet thickness; inner shell and rim may take other materials."""
    mod = obj.modifiers.new("thick", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = offset
    mod.use_even_offset = True
    mod.use_quality_normals = True
    if base and inner:
        mod.material_offset = MAT_INDEX[inner] - MAT_INDEX[base]
    if base and rim:
        mod.material_offset_rim = MAT_INDEX[rim] - MAT_INDEX[base]
    bh.apply_modifiers(obj)


def bvh_of(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree


def surface_dist(tree, origin, direction, fallback, reach=0.6):
    """Distance from an inner origin to the outermost surface along direction."""
    d = direction.normalized()
    hit = tree.ray_cast(origin + d * reach, -d, reach)
    if hit[0] is None:
        return fallback
    return (hit[0] - origin).length


def project_out(tree, origin, point, offset):
    """Push point along (point-origin) to the surface plus offset."""
    d = point - origin
    r = surface_dist(tree, origin, d, d.length - offset)
    return origin + d.normalized() * (r + offset)


# =================================================================================
# BODY: coat torso, sleeves, trousers and boots as one fused surface
# =================================================================================
TORSO = [  # z, half width, half depth, y centre, boxiness
    (0.80, 0.105, 0.082, 0.012, 2.2),
    (0.86, 0.150, 0.102, 0.014, 2.3),
    (0.93, 0.160, 0.110, 0.014, 2.4),
    (1.00, 0.158, 0.106, 0.010, 2.4),
    (1.07, 0.145, 0.099, 0.006, 2.3),
    (1.15, 0.150, 0.103, 0.002, 2.3),
    (1.23, 0.162, 0.110, -0.002, 2.4),
    (1.31, 0.170, 0.115, -0.004, 2.5),
    (1.38, 0.172, 0.110, 0.000, 2.6),
    (1.43, 0.156, 0.095, 0.008, 2.4),
    (1.47, 0.112, 0.074, 0.012, 2.2),
    (1.50, 0.068, 0.060, 0.014, 2.0),
]


def torso_ring(z):
    for a, b in zip(TORSO, TORSO[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(lerp(a[i], b[i], t) for i in range(1, 5))
    row = TORSO[0] if z < TORSO[0][0] else TORSO[-1]
    return row[1:]


ARM_PROFILE = [  # fraction along shoulder->wrist, radius (sleeve, then bracer zone)
    (-0.06, 0.056), (0.10, 0.053), (0.30, 0.050), (0.50, 0.043), (0.56, 0.043),
    (0.70, 0.043), (0.86, 0.037), (1.0, 0.030), (1.03, 0.028)]
LEG_PROFILE = [  # z, radius
    (0.99, 0.084), (0.86, 0.081), (0.76, 0.077), (0.64, 0.068), (0.56, 0.058),
    (0.505, 0.055), (0.44, 0.056), (0.36, 0.058), (0.26, 0.050), (0.17, 0.044),
    (0.10, 0.042)]


def arm_point(s, f):
    sh, wr = J["shoulder" + s], J["wrist" + s]
    return sh.lerp(wr, f) if f <= 1 else wr + ARM_DIR[s] * (f - 1) * 0.54


def arm_radius(f):
    for (fa, ra), (fb, rb) in zip(ARM_PROFILE, ARM_PROFILE[1:]):
        if fa <= f <= fb:
            return lerp(ra, rb, (f - fa) / (fb - fa))
    return ARM_PROFILE[-1][1]


def leg_point(s, z):
    pts = [(J["hip" + s].z + 0.06, J["hip" + s] + V((0, 0, 0.06))), (J["hip" + s].z, J["hip" + s]),
           (J["knee" + s].z, J["knee" + s]), (J["ankle" + s].z, J["ankle" + s])]
    for (za, pa), (zb, pb) in zip(pts, pts[1:]):
        if zb <= z <= za:
            return pa.lerp(pb, (za - z) / (za - zb))
    return pts[-1][1]


def build_body():
    parts = []
    rings = [bh.ring((0, yc, z), (1, 0, 0), (0, 1, 0), rx, ry, 40, pw) for z, rx, ry, yc, pw in TORSO]
    parts.append(bh.loft(rings))
    for s, sx in SIDES:
        # deltoid cap and a little latissimus fill so the armpit is not a crease
        parts.append(bh.ellipsoid_vf(J["shoulder" + s] + V((0.014 * sx, -0.002, -0.030)),
                                     (0.064, 0.066, 0.068), 16, 10))
        parts.append(bh.ellipsoid_vf(V((0.135 * sx, 0.02, 1.33)), (0.05, 0.07, 0.07), 14, 8))
        pts = [arm_point(s, f) for f, _ in ARM_PROFILE]
        parts.append(bh.tube(pts, [r for _, r in ARM_PROFILE], 18, up=(0, 1, 0)))
        lp = [leg_point(s, z) for z, _ in LEG_PROFILE]
        parts.append(bh.tube(lp, [r for _, r in LEG_PROFILE], 20, up=(0, -1, 0)))
        an = J["ankle" + s]
        foot_rings = []
        for dy, rx, rz, cz, pw in [(0.062, 0.030, 0.034, 0.040, 2.4), (0.045, 0.038, 0.045, 0.050, 2.6),
                                   (0.0, 0.043, 0.062, 0.068, 2.6), (-0.055, 0.045, 0.044, 0.050, 2.8),
                                   (-0.110, 0.048, 0.030, 0.034, 3.0), (-0.165, 0.042, 0.024, 0.028, 3.0),
                                   (-0.192, 0.022, 0.016, 0.024, 2.4)]:
            c = V((an.x + 0.004 * sx * (-dy / 0.19), an.y + dy, cz))
            foot_rings.append(bh.ring(c, (1, 0, 0), (0, 0, 1), rx, rz, 16, pw))
        parts.append(bh.loft(foot_rings))
    body = union_object("KaiBody", parts, 0.0085, 6, 0.55, 10600)

    # Cut clean material borders (boot line, coat V opening) before assigning.
    bm = bmesh.new()
    bm.from_mesh(body.data)

    def cut(co, no, pred):
        geom = [f for f in bm.faces if pred(f.calc_center_median())]
        if geom:
            gv = list({v for f in geom for v in f.verts})
            ge = list({e for f in geom for e in f.edges})
            bmesh.ops.bisect_plane(bm, geom=gv + ge + geom, plane_co=co, plane_no=no)

    cut(V((0, 0, 0.425)), V((0, 0, 1)), lambda c: c.z < 0.6 and abs(c.x) > 0.03)
    for sx in (1, -1):
        cut(V((0, 0, 1.13)), V((sx * 1.0, 0, -0.21)).normalized(),
            lambda c: c.y < -0.02 and 1.08 < c.z < 1.52 and abs(c.x) < 0.14)
    bm.to_mesh(body.data)
    bm.free()
    names = []
    for poly in body.data.polygons:
        c = poly.center
        if c.z < 0.425 and abs(c.x) > 0.03:
            names.append("Boot")
        elif c.z < 1.0 and abs(c.x) < 0.24:
            names.append("Trousers")
        elif c.y < -0.02 and 1.13 < c.z < 1.52 and abs(c.x) < 0.21 * (c.z - 1.13) and abs(c.x) < 0.12:
            names.append("Cream")
        else:
            names.append("Robe")
    set_materials(body, names)
    return body


body = build_body()
BODY_BVH = bvh_of(body)
print("body tris", tri_count(body))


# =================================================================================
# HEAD: sculpted from fused anatomical forms, then eye openings carved
# =================================================================================
EYE_R = 0.0122
EYES = {s: V((0.0315 * sx, -0.0585, 1.664)) for s, sx in SIDES}
EYE_A, EYE_B = 0.0146, 0.0053   # almond half-width / half-height of the opening


HEAD_SECTIONS = [  # z, half width, front depth, back depth, y centre, front flatness
    (1.7795, 0.010, 0.012, 0.014, 0.022, 2.0),
    (1.772, 0.036, 0.040, 0.052, 0.020, 2.0),
    (1.758, 0.054, 0.062, 0.078, 0.018, 2.1),
    (1.738, 0.067, 0.076, 0.093, 0.017, 2.3),
    (1.714, 0.0735, 0.0835, 0.100, 0.016, 2.6),
    (1.692, 0.0755, 0.0865, 0.100, 0.015, 2.9),
    (1.674, 0.0745, 0.0815, 0.097, 0.014, 3.2),
    (1.656, 0.0730, 0.0790, 0.092, 0.013, 3.2),
    (1.636, 0.0700, 0.0820, 0.084, 0.012, 3.0),
    (1.616, 0.0660, 0.0835, 0.068, 0.011, 2.8),
    (1.598, 0.0620, 0.0820, 0.052, 0.010, 2.6),
    (1.582, 0.0570, 0.0775, 0.040, 0.009, 2.4),
    (1.566, 0.0470, 0.0770, 0.032, 0.008, 2.2),
    (1.553, 0.0330, 0.0725, 0.026, 0.006, 2.0),
    (1.546, 0.0150, 0.0600, 0.020, 0.004, 2.0),
]


def head_section(z, w, f, b, c, pf, n=48):
    pts = []
    for i in range(n):
        th = 2 * math.pi * i / n
        sn, cs = math.sin(th), math.cos(th)
        if cs >= 0:   # front half: flatter superellipse
            e = 2.0 / pf
            x = math.copysign(abs(sn) ** e, sn) * w
            y = c - (abs(cs) ** e) * f
        else:
            x = sn * w
            y = c + (-cs) * b
        pts.append(V((x, y, z)))
    return pts


def build_head():
    P = []
    el = bh.ellipsoid_vf
    P.append(bh.loft([head_section(*row) for row in HEAD_SECTIONS]))
    P.append(el((0, -0.0655, 1.684), (0.052, 0.014, 0.011), 20, 10))          # brow ridge
    for s, sx in SIDES:
        P.append(el((0.045 * sx, -0.040, 1.641), (0.024, 0.026, 0.0095), 14, 9))  # cheekbone
        ear = Euler((math.radians(-8), 0, math.radians(-24 * sx)))
        P.append(el((0.0775 * sx, 0.020, 1.652), (0.0055, 0.0175, 0.0285), 14, 10, rot=ear))
        rim = [V((0.0745, 0.004, 1.673)), V((0.079, 0.016, 1.6815)), V((0.0855, 0.031, 1.670)),
               V((0.0875, 0.036, 1.650)), V((0.0835, 0.030, 1.630)), V((0.0785, 0.020, 1.624))]
        P.append(bh.tube([V((r.x * sx, r.y, r.z)) for r in rim], 0.0034, 8, up=(1, 0, 0)))  # helix
        P.append(el((0.0112 * sx, -0.0805, 1.6215), (0.0078, 0.0068, 0.0058), 10, 7))  # nostril wing
    P.append(el((0, -0.062, 1.556), (0.021, 0.012, 0.013), 12, 8))           # chin
    P.append(el((0, -0.0775, 1.6005), (0.0205, 0.0072, 0.0056), 14, 8))      # upper lip
    P.append(el((0, -0.0752, 1.5885), (0.0182, 0.0078, 0.0062), 14, 8))      # lower lip
    P.append(bh.tube([V((0, -0.0700, 1.676)), V((0, -0.0775, 1.653)), V((0, -0.0855, 1.634))],
                     [(0.0075, 0.0055), (0.0080, 0.0060), (0.0090, 0.0072)], 10, up=(0, -1, 0)))  # bridge
    P.append(el((0, -0.0878, 1.6265), (0.0098, 0.0088, 0.0086), 12, 8))      # nose tip
    P.append(bh.tube([V((0, 0.024, 1.415)), V((0, 0.018, 1.50)), V((0, 0.010, 1.585))],
                     [(0.056, 0.060), (0.0535, 0.057), (0.050, 0.052)], 20, up=(1, 0, 0)))   # neck

    def carve(obj):
        # Eye openings: skin inside the almond is pushed behind the eyeball,
        # the ring around it is wrapped onto the eyeball as lids.
        me = obj.data
        for v in me.vertices:
            for s, sx in SIDES:
                e = EYES[s]
                d = v.co - e
                if d.y > 0.01 or abs(d.x) > 0.04 or abs(d.z) > 0.03:
                    continue
                # tilt the almond: outer corner a touch higher
                lx = d.x * sx
                dz = d.z + 0.0008 - 0.0012 * (lx / EYE_A)
                m = math.sqrt((lx / EYE_A) ** 2 + (dz / EYE_B) ** 2)
                if m < 1.0:
                    v.co.y = e.y + 0.004
                elif m < 2.3:
                    rr = (EYE_R + 0.0011) ** 2 - d.x * d.x - d.z * d.z
                    if rr > 0:
                        target = e.y - math.sqrt(rr)
                        t = smoothstep(1.0, 2.3, m)
                        v.co.y = lerp(min(target, v.co.y + 0.004), v.co.y, t) if v.co.y < target else lerp(target, v.co.y, t)
        me.update()

    head = union_object("KaiHead", P, 0.0030, 4, 0.5, 5600, post=carve)
    set_materials(head, "Skin")
    return head


def build_eyes():
    """Eyeballs (iris/pupil rings on the sphere) and blinkable upper lids."""
    eye_parts, eye_mats, lid_parts = [], [], []
    lats = [5, 9, 12.5, 17, 22, 27, 35, 50, 70, 95, 125, 155]
    fwd = Euler((math.radians(90), 0, 0))   # pole +Z -> -Y (forward)
    for s, sx in SIDES:
        e = EYES[s]
        rot = Euler((math.radians(90), 0, math.radians(-4 * sx)))
        v, f = bh.ellipsoid_vf(e, (EYE_R, EYE_R, EYE_R), 18, rot=rot, lats=lats)
        eye_parts.append((v, f))
        for face in f:
            c = sum((v[i] for i in face), V()) / len(face)
            ang = math.degrees((c - e).angle(V((0.07 * sx, -1, 0))))
            eye_mats.append("Pupil" if ang < 10.8 else "Iris" if ang < 24.5 else "EyeWhite")
        # Upper lid: a thin shell just inside the head's lid surface, folded
        # away above the opening; the Blink shape rotates it down over the eye.
        rows, cols = 6, 14
        verts, faces = [], []
        for i in range(rows):
            th = math.radians(8 + 42 * i / (rows - 1))
            for j in range(cols):
                ph = math.radians(-85 + 170 * j / (cols - 1))
                d = V((math.sin(th) * math.sin(ph), -math.sin(th) * math.cos(ph), math.cos(th)))
                verts.append(e + d * (EYE_R + 0.0006))
        for i in range(rows - 1):
            for j in range(cols - 1):
                a, b = i * cols + j, (i + 1) * cols + j
                faces.append((a, a + 1, b + 1, b))
        lid_parts.append((verts, faces))
    ev, ef = bh.vf_merge(eye_parts)
    eyes = bh.mesh_object("KaiEyes", ev, ef)
    set_materials(eyes, eye_mats)
    lv, lf = bh.vf_merge(lid_parts)
    lids = bh.mesh_object("KaiLids", lv, lf)
    set_materials(lids, "Skin")
    lids.shape_key_add(name="Basis")
    blink = lids.shape_key_add(name="Blink")
    half = len(lv) // 2
    for i, co in enumerate(lv):
        e = EYES["L" if i < half else "R"]
        rel = V(co) - e
        rel.rotate(Euler((math.radians(-92), 0, 0)))
        blink.data[i].co = e + rel * 1.012
    return eyes, lids


def build_face_details(head_tree):
    """Brows and the lip line, laid onto the sculpted surface."""
    parts, mats = [], []

    def on_face(x, z, lift):
        o = V((x, 0.02, z))
        hit = head_tree.ray_cast(V((x, -0.3, z)), V((0, 1, 0)), 0.5)
        y = hit[0].y if hit[0] is not None else -0.08
        return V((x, y - lift, z))

    for s, sx in SIDES:
        pts = [on_face(sx * x, z, 0.0016) for x, z in
               ((0.010, 1.6845), (0.022, 1.6885), (0.036, 1.6890), (0.050, 1.6855))]
        v, f = bh.tube(pts, [(0.0012, 0.0030), (0.0014, 0.0032), (0.0012, 0.0026), (0.0007, 0.0016)],
                       6, up=(0, -1, 0), normals=[V((0, -1, 0))] * 4)
        parts.append((v, f))
        mats += ["Hair"] * len(f)
    pts = [on_face(x, 1.5946 + 0.0012 * (abs(x) / 0.02) ** 2, 0.0004) for x in (-0.020, -0.01, 0.0, 0.01, 0.020)]
    v, f = bh.tube(pts, [0.0009, 0.0013, 0.0014, 0.0013, 0.0009], 6, up=(0, 0, 1))
    parts.append((v, f))
    mats += ["Mouth"] * len(f)
    pv, pf = bh.vf_merge(parts)
    obj = bh.mesh_object("KaiFace", pv, pf)
    set_materials(obj, mats)
    return obj


head = build_head()
HEAD_BVH = bvh_of(head)
eyes, lids = build_eyes()
face = build_face_details(HEAD_BVH)
print("head tris", tri_count(head))


# =================================================================================
# HAIR: swept-back clumps over a scalp cap, two face-framing locks
# =================================================================================
SCALP_C = V((0, 0.016, 1.684))
SCALP_R = V((0.0795, 0.1035, 0.0985))
HAIR_STRANDS = []   # (kind, points) kept for weights and hair bones


def scalp_point(az, el, lift=0.0):
    d = V((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
    return SCALP_C + V((d.x * (SCALP_R.x + lift), d.y * (SCALP_R.y + lift), d.z * (SCALP_R.z + lift)))


def scalp_push(p, lift, snap=False):
    """Keep p on (snap) or outside the scalp ellipsoid inflated by lift."""
    r = V(((p.x - SCALP_C.x) / (SCALP_R.x + lift), (p.y - SCALP_C.y) / (SCALP_R.y + lift),
           (p.z - SCALP_C.z) / (SCALP_R.z + lift)))
    if (snap or r.length < 1.0) and r.length > 1e-6:
        r.normalize()
        return SCALP_C + V((r.x * (SCALP_R.x + lift), r.y * (SCALP_R.y + lift), r.z * (SCALP_R.z + lift)))
    return p


def hairline(az):
    """Lowest scalp elevation (radians) that grows hair at azimuth az."""
    a = abs(math.atan2(math.sin(az), math.cos(az)))
    pts = [(0.0, 0.50), (0.55, 0.36), (0.95, 0.06), (1.22, -0.22), (1.42, 0.02), (1.9, 0.0), (2.3, -0.32), (2.7, -0.58), (math.pi, -0.68)]
    for (a0, e0), (a1, e1) in zip(pts, pts[1:]):
        if a0 <= a <= a1:
            return lerp(e0, e1, (a - a0) / (a1 - a0))
    return pts[-1][1]


def grow(root_az, root_el, length, flow, lift0=0.004, steps=7, droop=1.0, hug=1.62):
    """Grow a strand that hugs the skull while above `hug`, then hangs."""
    p = scalp_point(root_az, root_el, lift0)
    n = (p - SCALP_C)
    n = V((n.x / SCALP_R.x ** 2, n.y / SCALP_R.y ** 2, n.z / SCALP_R.z ** 2)).normalized()
    d = (flow - n * flow.dot(n)).normalized() * 0.9 + n * 0.2
    pts = [p]
    seg = length / steps
    for i in range(1, steps + 1):
        t = i / steps
        d = (d + flow.normalized() * 0.15 + V((0, 0, -0.22 * droop * t))).normalized()
        q = pts[-1] + d * seg
        lift = lift0 + 0.004 + 0.01 * t
        q = scalp_push(q, lift, snap=q.z > hug)
        d = (q - pts[-1]).normalized()
        pts.append(pts[-1] + d * seg)
    return pts


def clump(points, width, thick, sides=5):
    """Flattened tapered strand; width lies along the scalp."""
    count = len(points)
    radii, normals = [], []
    for i, p in enumerate(points):
        t = i / (count - 1)
        taper = (1 - t ** 1.7) * 0.9 + 0.1
        radii.append((max(thick * taper, 0.0007), max(width * taper, 0.0012)))
        n = p - SCALP_C
        normals.append(V((n.x / SCALP_R.x ** 2, n.y / SCALP_R.y ** 2, n.z / SCALP_R.z ** 2)).normalized())
    return bh.tube(points, radii, sides, normals=normals, point_tip=True)


def build_hair():
    parts = []
    # scalp cap (open mesh) following the hairline, slightly inside the clumps
    cols, rows = 36, 9
    verts, faces = [], []
    for j in range(cols):
        az = 2 * math.pi * j / cols
        e0 = hairline(az) - 0.03
        for i in range(rows):
            el = lerp(e0, math.pi / 2 - 0.02, (i / (rows - 1)) ** 0.9)
            verts.append(scalp_point(az, el, 0.0015))
    for j in range(cols):
        k = (j + 1) % cols
        for i in range(rows - 1):
            faces.append((j * rows + i, k * rows + i, k * rows + i + 1, j * rows + i + 1))
    top = len(verts)
    verts.append(scalp_point(0, math.pi / 2, 0.0015))
    for j in range(cols):
        k = (j + 1) % cols
        faces.append((j * rows + rows - 1, k * rows + rows - 1, top))
    parts.append((verts, faces))

    part_az = 0.42   # side part on Kai's left
    roots = []
    for el_i in range(6):
        el = 0.10 + el_i * 0.235
        n_az = max(4, int(round(19 * math.cos(el))))
        for k in range(n_az):
            az = 2 * math.pi * (k + 0.5 * (el_i % 2)) / n_az + RNG.uniform(-0.07, 0.07)
            e = el + RNG.uniform(-0.04, 0.04)
            if e < hairline(az) - 0.02 or e > 1.42:
                continue
            roots.append((az, e))
    roots += [(0.0, 1.5), (2.0, 1.45), (-2.0, 1.45)]
    for az, el in roots:
        a = math.atan2(math.sin(az), math.cos(az))
        front = max(0.0, math.cos(a))
        side = 1.0 if a > part_az else -1.0
        if abs(a) > 2.2 and el < 0.4:
            flow = V((0.1 * math.sin(a), 0.35, -1.0))       # nape: hangs down
            length, droop = RNG.uniform(0.07, 0.1), 1.2
        elif el < 0.3:
            flow = V((0.15 * math.sin(a), 0.9, -0.5))       # sides: back over the ears
            length, droop = RNG.uniform(0.09, 0.12), 1.0
        else:
            flow = V((0.28 * side * front, 1.0, -0.12))     # swept back from the part
            length, droop = RNG.uniform(0.15, 0.21) * (1.0 - 0.25 * front), 0.75
        pts = grow(az, el, length, flow, 0.004 + 0.003 * RNG.random(), droop=droop)
        HAIR_STRANDS.append(("back" if pts[-1].y > 0.06 and pts[-1].z < 1.66 else "top", pts))
        parts.append(clump(pts, RNG.uniform(0.020, 0.030), RNG.uniform(0.0045, 0.006)))
    # a few loose strands falling forward over the brow from the part
    for k, (az, sideways) in enumerate(((0.30, -1.0), (0.12, -1.0), (0.52, 1.0))):
        pts = grow(az, 0.95, 0.13, V((0.55 * sideways, -0.75, -0.9)), 0.006, droop=0.9, hug=1.70)
        HAIR_STRANDS.append(("top", pts))
        parts.append(clump(pts, 0.017, 0.004))
    # face-framing locks at the temples
    for s, sx in SIDES:
        for k, (dx, ln) in enumerate(((0.0, 0.095), (0.012, 0.08))):
            az = sx * (0.72 + dx * 8)
            p0 = scalp_point(az, 0.58, 0.005)
            pts = [p0]
            ctrl = [V((0.006 * sx, -0.012, -0.01)), V((0.012 * sx, -0.006, -0.03)), V((0.008 * sx, 0.0, -0.034)),
                    V((0.004 * sx, 0.004, -0.032)), V((0.000, 0.006, -0.026)), V((-0.002 * sx, 0.006, -0.02))]
            for c in ctrl[: 4 + k * 0 + 2]:
                q = scalp_push(pts[-1] + c * (ln / 0.12), 0.007)
                pts.append(q)
            HAIR_STRANDS.append(("lock" + s, pts))
            parts.append(clump(pts, 0.013, 0.004))
    v, f = bh.vf_merge(parts)
    obj = bh.mesh_object("KaiHair", v, f)
    set_materials(obj, "Hair")
    return obj


hair = build_hair()
print("hair tris", tri_count(hair), "strands", len(HAIR_STRANDS))


# =================================================================================
# HANDS: fused palm + thenar, tube fingers. Right hand is a fist on the staff.
# =================================================================================
FINGERS = [  # name, knuckle x (in thumb units), knuckle y, radius, segment lengths
    ("index", 0.029, 0.090, 0.0088, (0.040, 0.024, 0.020)),
    ("middle", 0.009, 0.093, 0.0092, (0.045, 0.028, 0.021)),
    ("ring", -0.011, 0.090, 0.0086, (0.042, 0.026, 0.020)),
    ("pinky", -0.029, 0.080, 0.0076, (0.033, 0.019, 0.018)),
]
FIST_CURL = (78, 96, 56)
RELAX_CURL = (14, 20, 10)
GRIP_Y, GRIP_Z, STAFF_R = 0.0865, 0.0245, 0.0165   # staff axis in the fist (hand coords)
FINGER_CHAINS = {"L": {}, "R": {}}   # world joint points per finger, for bones


def finger_points(s, x0, y0, lengths, curls, spread):
    t = HAND[s]["t"]
    pts = [V((t * x0, y0, 0.0))]
    ang = 0.0
    for ln, c in zip(lengths, curls):
        ang += math.radians(c)
        d = V((t * math.sin(math.radians(spread)) * 0.3, math.cos(ang), math.sin(ang)))
        pts.append(pts[-1] + d.normalized() * ln)
    return pts


def thumb_points(s, fist):
    t = HAND[s]["t"]
    if fist:
        raw = [(0.022, 0.012, 0.004), (0.050, 0.044, 0.022), (0.047, 0.070, 0.047), (0.027, 0.087, 0.053)]
    else:
        raw = [(0.022, 0.012, 0.004), (0.045, 0.042, 0.018), (0.054, 0.068, 0.027), (0.058, 0.090, 0.031)]
    return [V((t * x, y, z)) for x, y, z in raw]


def build_hand(s):
    fist = s == "R"
    t = HAND[s]["t"]
    to_w = lambda p: hand_pt(s, p.x, p.y, p.z)
    rings = []
    for y, rx, rz, pw in [(-0.03, 0.025, 0.018, 2.0), (0.0, 0.027, 0.016, 2.2), (0.03, 0.036, 0.0145, 2.6),
                          (0.06, 0.041, 0.0135, 2.8), (0.082, 0.042, 0.0125, 2.8), (0.094, 0.038, 0.011, 2.4)]:
        rings.append([to_w(V((x, y, z))) for x, y, z in
                      [(q.x, y, q.y) for q in bh.ring((0, 0, 0), (1, 0, 0), (0, 1, 0), rx, rz, 16, pw)]])
    palm_parts = [bh.loft(rings)]
    tv, tf = bh.ellipsoid_vf((0, 0, 0), (0.017, 0.027, 0.013), 12, 8)
    palm_parts.append(([to_w(V((t * 0.024, 0.038, 0.008)) + hand_vec(s, p.x, p.y, p.z)) for p in tv], tf))
    palm = union_object("KaiPalm" + s, palm_parts, 0.0026, 3, 0.5, 700)
    parts = [(list(v.co for v in palm.data.vertices), [tuple(p.vertices) for p in palm.data.polygons])]
    bpy.data.objects.remove(palm)
    tags = [("palm", None)] * len(parts[0][0])
    for name, x0, y0, r, lengths in FINGERS:
        pts = finger_points(s, x0, y0, lengths, FIST_CURL if fist else RELAX_CURL,
                            {"index": -3, "middle": 0, "ring": 3, "pinky": 7}[name] * (0 if fist else 1))
        wp = [to_w(p) for p in pts]
        FINGER_CHAINS[s][name] = wp
        dense = [wp[0].lerp(wp[1], 0.0) - (wp[1] - wp[0]).normalized() * 0.012]
        radii = [r * 1.02]
        for i in range(3):
            for k in (0.0, 0.5):
                dense.append(wp[i].lerp(wp[i + 1], k))
                radii.append(r * (1.04 - 0.07 * i) if k == 0 else r * (0.95 - 0.07 * i))
        dense.append(wp[3])
        radii.append(r * 0.78)
        tip = wp[3] + (wp[3] - wp[2]).normalized() * r * 0.55
        dense.append(tip)
        radii.append(r * 0.42)
        v, f = bh.tube(dense, radii, 8, up=tuple(HAND[s]["z"]))
        parts.append((v, f))
        tags += [(name, wp)] * len(v)
    tp = thumb_points(s, fist)
    wp = [to_w(p) for p in tp]
    FINGER_CHAINS[s]["thumb"] = wp
    dense, radii = [], []
    for i, rr in enumerate((0.0125, 0.0105, 0.0098)):
        dense += [wp[i], wp[i].lerp(wp[i + 1], 0.5)]
        radii += [rr, rr * 0.93]
    dense += [wp[3], wp[3] + (wp[3] - wp[2]).normalized() * 0.005]
    radii += [0.0078, 0.0042]
    v, f = bh.tube(dense, radii, 8, up=tuple(HAND[s]["z"]))
    parts.append((v, f))
    tags += [("thumb", wp)] * len(v)
    v, f = bh.vf_merge(parts)
    obj = bh.mesh_object("KaiHand" + s, v, f)
    obj["tags"] = 0
    set_materials(obj, "Skin")
    return obj, tags


hands = {}
HAND_TAGS = {}
for s, _ in SIDES:
    hands[s], HAND_TAGS[s] = build_hand(s)
print("hand tris", tri_count(hands["L"]), tri_count(hands["R"]))


# =================================================================================
# STAFF: gnarled shaft, leather grip, bronze bands, three prongs and a focus
# =================================================================================
STAFF_LEN, STAFF_GRIP, STAFF_FOCUS = 1.86, 1.04, 1.772   # along the staff from its foot


def staff_frame():
    """Rest-pose staff frame: origin at the foot, Z toward the crystal."""
    h = HAND["R"]
    axis = (h["x"] * h["t"]).normalized()           # thumb side = toward the focus
    grip = hand_pt("R", 0.0, GRIP_Y, GRIP_Z)
    side = h["z"].normalized()
    other = axis.cross(side)
    m = Matrix((side, other, axis)).transposed()
    origin = grip - axis * STAFF_GRIP
    return origin, m, axis, grip


def build_staff():
    parts, mats = [], []

    def add(vf, mat):
        parts.append(vf)
        mats.extend([mat] * len(vf[1]))

    shaft = []
    radii = []
    for i in range(23):
        z = 0.03 + (1.70 - 0.03) * i / 22
        wob = V((0.004 * math.sin(z * 7.1 + 0.4), 0.0035 * math.sin(z * 5.3 + 1.9), z))
        r = 0.0135 + 0.0035 * (z / 1.7) + 0.0018 * math.exp(-((z - 0.62) / 0.03) ** 2) \
            + 0.0022 * math.exp(-((z - 1.42) / 0.035) ** 2)
        shaft.append(wob)
        radii.append(r)
    add(bh.tube(shaft, radii, 9, up=(1, 0, 0)), "StaffWood")
    add(bh.tube([V((0, 0, 0.0)), V((0, 0, 0.012)), V((0.0005, 0, 0.07))], [0.008, 0.0165, 0.0158], 9, up=(1, 0, 0)), "BronzeTrim")
    grip_pts = [V((0, 0, STAFF_GRIP + d)) for d in (-0.10, -0.05, 0.0, 0.05, 0.10)]
    add(bh.tube(grip_pts, 0.0182, 9, up=(1, 0, 0)), "Leather")
    for z, r in ((STAFF_GRIP - 0.105, 0.0195), (STAFF_GRIP + 0.105, 0.0195), (1.60, 0.0205), (1.69, 0.022)):
        add(bh.tube([V((0, 0, z - 0.008)), V((0, 0, z + 0.008))], r, 10, up=(1, 0, 0)), "BronzeTrim")
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.3
        pts = []
        for i in range(8):
            u = i / 7
            r = 0.016 + 0.034 * math.sin(math.pi * min(1.0, u * 1.08)) - 0.012 * u
            pts.append(V((r * math.cos(a + 0.35 * u), r * math.sin(a + 0.35 * u), 1.685 + 0.17 * u)))
        add(bh.tube(pts, [0.0105 - 0.0075 * (i / 7) for i in range(8)], 6, up=(0, 0, 1), point_tip=True), "StaffWood")
    # focus crystal: elongated hexagonal bipyramid
    cz, hl, cr = STAFF_FOCUS, 0.07, 0.024
    verts = [V((0, 0, cz - hl)), V((0, 0, cz + hl))]
    for i in range(6):
        a = math.pi * i / 3
        verts.append(V((cr * math.cos(a), cr * math.sin(a), cz - 0.012)))
    faces = []
    for i in range(6):
        j = (i + 1) % 6
        faces += [(0, 2 + j, 2 + i), (1, 2 + i, 2 + j)]
    add((verts, faces), "StaffFocus")
    origin, m, axis, grip = staff_frame()
    v, f = bh.vf_merge(parts)
    v = [origin + m @ V(p) for p in v]
    obj = bh.mesh_object("KaiStaff", v, f)
    set_materials(obj, mats)
    for poly in obj.data.polygons:
        if mats[poly.index] == "StaffFocus":
            poly.use_smooth = False
    return obj


staff = build_staff()
print("staff tris", tri_count(staff))


# =================================================================================
# CLOTHING overlays
# =================================================================================
PANELS = {  # name: (start deg, end deg); 0 = front, + toward Kai's left
    "FL": (7.0, 88.0), "BL": (92.0, 178.5), "BR": (-178.5, -92.0), "FR": (-88.0, -7.0)}
SKIRT_TOP, SKIRT_HEM = 1.075, 0.30
PANEL_CHAIN_Z = (0.99, 0.765, 0.535, 0.305)


def skirt_radius(z):
    """Half width / half depth / y centre of the coat skirt at height z."""
    if z >= 0.93:
        rx, ry, yc, _ = torso_ring(z)
        return rx + 0.016, ry + 0.016, yc
    rx0, ry0, yc0, _ = torso_ring(0.93)
    t = (0.93 - z) / (0.93 - SKIRT_HEM)
    return lerp(rx0 + 0.018, 0.265, t ** 0.9), lerp(ry0 + 0.018, 0.225, t ** 0.9), lerp(yc0, 0.02, t)


def skirt_point(phi_deg, z):
    rx, ry, yc = skirt_radius(z)
    ph = math.radians(phi_deg)
    return V((rx * math.sin(ph), yc - ry * math.cos(ph), z))


def build_skirt():
    objs = []
    rows, cols = 14, 9
    for name, (p0, p1) in PANELS.items():
        verts, faces, mats = [], [], []
        for i in range(rows):
            z = lerp(SKIRT_TOP, SKIRT_HEM, i / (rows - 1))
            widen = 4.5 * smoothstep(0.86, 0.98, z)   # panels overlap above the hips
            for j in range(cols):
                ph = lerp(p0 - widen, p1 + widen, j / (cols - 1))
                verts.append(skirt_point(ph, z))
        for i in range(rows - 1):
            for j in range(cols - 1):
                a, b = i * cols + j, (i + 1) * cols + j
                faces.append((a, b, b + 1, a + 1))
                mats.append("BronzeTrim" if i == rows - 2 else "Robe")
        obj = bh.mesh_object("KaiSkirt" + name, verts, faces)
        set_materials(obj, mats)
        solidify(obj, 0.007, -1.0)
        shell_materials(obj, lambda c: V((0, 0.015, c.z)), "Robe", "RobeDark", "BronzeTrim",
                        lambda c: c.z < SKIRT_HEM + 0.052)
        obj["panel"] = name
        objs.append(obj)
    return objs


def shell_materials(obj, axis_fn, outer, inner, trim=None, trim_pred=None):
    """After solidify: outward faces get `outer`, inward faces `inner`,
    rim/edge faces (normal ~ perpendicular) and trim_pred faces get `trim`."""
    names = []
    for poly in obj.data.polygons:
        c, n = poly.center, poly.normal
        out = c - axis_fn(c)
        out.z = 0
        d = n.dot(out.normalized()) if out.length > 1e-6 else 0
        if trim and trim_pred and trim_pred(c):
            names.append(trim)
        elif trim and abs(d) < 0.35:
            names.append(trim)
        else:
            names.append(outer if d > 0 else inner)
    set_materials(obj, names)


def fitted_band(z0, z1, offset, sides=40, rows=3, phi_range=None, mat="Leather"):
    """A band hugging the body between heights, built by ray projection."""
    verts, faces = [], []
    for i in range(rows):
        z = lerp(z0, z1, i / (rows - 1))
        _, _, yc, _ = torso_ring(z)
        o = V((0, yc, z))
        for j in range(sides):
            if phi_range:
                ph = math.radians(lerp(phi_range[0], phi_range[1], j / (sides - 1)))
            else:
                ph = 2 * math.pi * j / sides
            d = V((math.sin(ph), -math.cos(ph), 0))
            verts.append(o + d * (surface_dist(BODY_BVH, o, d, 0.15, reach=0.3) + offset))
    closed = phi_range is None
    for i in range(rows - 1):
        for j in range(sides if closed else sides - 1):
            k = (j + 1) % sides
            faces.append((i * sides + j, i * sides + k, (i + 1) * sides + k, (i + 1) * sides + j))
    return verts, faces


def rounded_box(center, size, axes, power=3.2, sides=16):
    """Soft box (superellipse loft) with the given half-size along axes (x, y, z)."""
    xa, ya, za = axes
    rings = []
    for k, zz in enumerate((-1.0, -0.8, 0.0, 0.8, 1.0)):
        sc = 0.82 if abs(zz) == 1.0 else 1.0
        c = center + za * (zz * size[2])
        rings.append(bh.ring(c, xa, ya, size[0] * sc, size[1] * sc, sides, power))
    return bh.loft(rings)


GEAR_KIND = []   # per gear vertex: skinning hint


def build_accessories():
    parts, mats = [], []
    kind = ["torso"]

    def add(vf, mat):
        parts.append(vf)
        mats.extend([mat] * len(vf[1]))
        GEAR_KIND.extend([kind[0]] * len(vf[0]))

    # belt, buckle, pouches
    kind[0] = "hips"
    add(fitted_band(1.000, 1.062, 0.022, 44, 3), "Leather")
    bc = V((0.035, 0, 1.031))
    bc.y = torso_ring(1.03)[2] - surface_dist(BODY_BVH, V((0, 0, 1.031)), V((0.33, -1, 0)), 0.11, reach=0.3) * 0.95 - 0.025
    add(rounded_box(bc, (0.026, 0.020, 0.005), (V((1, 0, 0)), V((0, 0, 1)), V((0, -1, 0)))), "BronzeTrim")
    for px, py, ang in ((-0.150, -0.070, -55.0), (0.120, 0.085, 140.0), (-0.065, 0.110, 200.0)):
        d = V((math.sin(math.radians(ang)), -math.cos(math.radians(ang)), 0))
        o = V((0, 0.0, 0.98))
        r = surface_dist(BODY_BVH, V((0, 0.0, 1.03)), d, 0.15, reach=0.3) + 0.022 + 0.03
        c = V((0, 0, 0.975)) + d * r
        side = V((0, 0, 1)).cross(d)
        add(rounded_box(c, (0.045, 0.028, 0.05), (side, d, V((0, 0, 1)))), "Leather")
        add(rounded_box(c + d * 0.012 + V((0, 0, 0.034)), (0.047, 0.026, 0.017), (side, d, V((0, 0, 1)))), "Boot")
        add(rounded_box(c + d * 0.039 + V((0, 0, 0.018)), (0.008, 0.004, 0.009), (side, d, V((0, 0, 1)))), "BronzeTrim")
    # V-opening trim strips on the coat
    kind[0] = "torso"
    for sx in (1, -1):
        pts = []
        for i in range(9):
            z = lerp(1.13, 1.47, i / 8)
            x = sx * (0.21 * (z - 1.13) + 0.004)
            o = V((x, 0.0, z))
            pts.append(project_out(BODY_BVH, o, o + V((0, -1, 0)), 0.002))
        add(bh.tube(pts, [(0.0035, 0.009)] * len(pts), 6, up=(0, -1, 0), normals=[V((0, -1, 0))] * len(pts)), "BronzeTrim")
    # bracers with bronze rims, boot cuffs and soles
    for s, sx in SIDES:
        kind[0] = "forearm_" + s
        f0, f1 = 0.62, 1.015
        pts = [arm_point(s, lerp(f0, f1, k / 5)) for k in range(6)]
        rad = [arm_radius(lerp(f0, f1, k / 5)) + 0.0085 for k in range(6)]
        add(bh.tube(pts, rad, 14, up=(0, 1, 0), cap_start=False, cap_end=False), "Leather")
        for f in (f0, f1):
            q = arm_point(s, f)
            add(bh.tube([q - ARM_DIR[s] * 0.006, q + ARM_DIR[s] * 0.006], arm_radius(f) + 0.0115, 14, up=(0, 1, 0)), "BronzeTrim")
        kind[0] = "shin_" + s
        an = J["ankle" + s]
        cuff = [leg_point(s, z) for z in (0.405, 0.43, 0.455, 0.47)]
        add(bh.tube(cuff, [0.058, 0.064, 0.066, 0.064], 18, up=(0, -1, 0), cap_start=False, cap_end=False), "Leather")
        kind[0] = "foot_" + s
        sole = []
        for dy, rx in ((0.068, 0.030), (0.045, 0.040), (0.0, 0.044), (-0.06, 0.046), (-0.12, 0.050), (-0.17, 0.044), (-0.198, 0.022)):
            sole.append(bh.ring(V((an.x, an.y + dy, 0.009)), (1, 0, 0), (0, 0, 1), rx + 0.004, 0.0095, 12, 3.0))
        add(bh.loft(sole), "Boot")
    v, f = bh.vf_merge(parts)
    obj = bh.mesh_object("KaiGear", v, f)
    set_materials(obj, mats)
    return obj


def build_collar_mantle():
    """High stand collar (open at the front) and a short shoulder mantle."""
    objs = []
    # collar
    rows, cols = 6, 30
    verts, faces = [], []
    for i in range(rows):
        u = i / (rows - 1)
        for j in range(cols):
            ph = math.radians(lerp(30, 330, j / (cols - 1)))     # from front-left round the back
            back = (1 - math.cos(ph)) / 2                          # 0 at front, 1 at back
            z = lerp(1.448, 1.512 + 0.06 * back, u)
            r0 = V((0.085 * math.sin(ph), 0.016 - 0.076 * math.cos(ph), 0))
            flare = 1.0 + 0.32 * u ** 1.5
            p = V((r0.x * flare, 0.016 + (r0.y - 0.016) * flare, z))
            verts.append(p)
    for i in range(rows - 1):
        for j in range(cols - 1):
            a, b = i * cols + j, (i + 1) * cols + j
            faces.append((a, a + 1, b + 1, b))
    col = bh.mesh_object("KaiCollar", verts, faces)
    set_materials(col, ["BronzeTrim" if (k // (cols - 1)) == rows - 2 else "RobeDark" for k in range(len(faces))])
    solidify(col, 0.006, 1.0)
    shell_materials(col, lambda c: V((0, 0.016, c.z)), "RobeDark", "Cream", "BronzeTrim",
                    lambda c: c.z > 1.50 + 0.06 * (1 - (-(c.y - 0.016) / 0.1)) / 2 - 0.004 and c.z > 1.505)
    objs.append(col)
    # mantle: draped over the shoulders by downward rays, open at the front
    rows, cols = 8, 40
    verts, faces, mats = [], [], []
    for j in range(cols):
        ph = math.radians(lerp(24, 336, j / (cols - 1)))
        sn, cs = math.sin(ph), math.cos(ph)
        length = lerp(0.19, 0.115, abs(sn) ** 1.5)
        path = []
        rho, z_prev = 0.072, 1.47
        hang = None
        while True:
            q = V((rho * sn, 0.012 - rho * 0.78 * cs, 0))
            hit = BODY_BVH.ray_cast(V((q.x, q.y, 1.62)), V((0, 0, -1)), 0.5)
            if hang is None and hit[0] is not None and hit[0].z > z_prev - 0.035:
                p = V((q.x, q.y, hit[0].z))
                z_prev = hit[0].z
                rho += 0.008
            else:
                if hang is None:
                    hang = path[-1].copy() if path else V((q.x, q.y, z_prev))
                hang = hang + V((sn * 0.0012, -cs * 0.0012, -0.008))
                p = hang
            if path and (p - path[-1]).length < 1e-5:
                continue
            path.append(p)
            arc = sum((path[k + 1] - path[k]).length for k in range(len(path) - 1))
            if arc >= length or len(path) > 80:
                break
        # resample to rows and push off the surface
        cum = [0.0]
        for k in range(len(path) - 1):
            cum.append(cum[-1] + (path[k + 1] - path[k]).length)
        for i in range(rows):
            target = cum[-1] * i / (rows - 1)
            k = max(0, min(len(cum) - 2, next((m for m in range(len(cum) - 1) if cum[m + 1] >= target), len(cum) - 2)))
            t = (target - cum[k]) / max(1e-6, cum[k + 1] - cum[k])
            p = path[k].lerp(path[k + 1], t)
            o = V((0, 0.012, p.z))
            out = V((p.x, p.y - 0.012, 0)).normalized()
            p = p + V((0, 0, 0.012)) + out * (0.008 + 0.012 * (i / (rows - 1)) ** 2)
            verts.append(p)
    rows_n = rows
    verts = [verts[j * rows_n + i] for i in range(rows_n) for j in range(cols)]
    for i in range(rows - 1):
        for j in range(cols - 1):
            a, b = i * cols + j, (i + 1) * cols + j
            faces.append((a, a + 1, b + 1, b))
            mats.append("BronzeTrim" if i == rows - 2 else "RobeDark")
    man = bh.mesh_object("KaiMantle", verts, faces)
    set_materials(man, mats)
    solidify(man, 0.006, 1.0)
    edge = {i for i, m in enumerate(mats) if m == "BronzeTrim"}
    n_base = len(mats)
    names = []
    for poly in man.data.polygons:
        names.append("BronzeTrim" if poly.index % n_base in edge or poly.index >= 2 * n_base else
                     ("Robe" if poly.index < n_base else "RobeDark"))
    set_materials(man, names)
    objs.append(man)
    return objs


skirts = build_skirt()
gear = build_accessories()
collar, mantle = build_collar_mantle()
print("skirt tris", sum(tri_count(o) for o in skirts), "gear", tri_count(gear),
      "collar", tri_count(collar), "mantle", tri_count(mantle))
print("TOTAL TRIS", bh.triangle_count())


# =================================================================================
# RIG
# =================================================================================
UP_X = V((1, 0, 0))
BONE_DEFS = []   # name, head, tail, parent, desired local X axis


def bone(name, head, tail, parent, xaxis=UP_X):
    BONE_DEFS.append((name, V(head), V(tail), parent, V(xaxis)))


bone("root", (0, 0, 0), (0, 0, 0.25), None)
bone("hips", J["pelvis"], J["spine"], "root")
bone("spine", J["spine"], J["spine2"], "hips")
bone("spine2", J["spine2"], J["chest"], "spine")
bone("chest", J["chest"], J["neck"], "spine2")
bone("neck", J["neck"], J["head"], "chest")
bone("head", J["head"], J["crown"], "neck")
for s, sx in SIDES:
    hinge = V((0, 1, 0)).cross(ARM_DIR[s])
    bone("clavicle_" + s, J["clav" + s], J["shoulder" + s], "chest", V((0, 0, -sx)))
    bone("upper_arm_" + s, J["shoulder" + s], J["elbow" + s], "clavicle_" + s, hinge)
    bone("forearm_" + s, J["elbow" + s], J["wrist" + s], "upper_arm_" + s, hinge)
    bone("hand_" + s, J["wrist" + s], J["knuckle" + s], "forearm_" + s, HAND[s]["y"].cross(HAND[s]["z"]))
    bone("thigh_" + s, J["hip" + s], J["knee" + s], "hips")
    bone("shin_" + s, J["knee" + s], J["ankle" + s], "thigh_" + s)
    bone("foot_" + s, J["ankle" + s], J["ball" + s], "shin_" + s)
    bone("toe_" + s, J["ball" + s], J["toe" + s], "foot_" + s)
for fname, pts in FINGER_CHAINS["L"].items():
    for i in range(3):
        d = (pts[i + 1] - pts[i]).normalized()
        bone("%s_%d_L" % (fname, i + 1), pts[i], pts[i + 1], "hand_L" if i == 0 else "%s_%d_L" % (fname, i),
             d.cross(HAND["L"]["z"]))
_so, _sm, STAFF_AXIS, STAFF_GRIP_PT = staff_frame()
STAFF_TIP = _so + STAFF_AXIS * STAFF_FOCUS
bone("staff_tip", STAFF_TIP, STAFF_TIP + STAFF_AXIS * 0.12, "hand_R")
for name, (p0, p1) in PANELS.items():
    mid = (p0 + p1) / 2
    pts = [skirt_point(mid, z) for z in PANEL_CHAIN_Z]
    for i in range(3):
        bone("robe_%s_%d" % (name, i + 1), pts[i], pts[i + 1], "hips" if i == 0 else "robe_%s_%d" % (name, i))
HAIR_CHAINS = {
    "back": [V((0, 0.104, 1.668)), V((0, 0.116, 1.622)), V((0, 0.108, 1.572))],
}
for s, sx in SIDES:
    lock = [pts for kind, pts in HAIR_STRANDS if kind == "lock" + s][0]
    HAIR_CHAINS[s] = [lock[1], lock[len(lock) // 2], lock[-1]]
bone("hair_back_1", HAIR_CHAINS["back"][0], HAIR_CHAINS["back"][1], "head")
bone("hair_back_2", HAIR_CHAINS["back"][1], HAIR_CHAINS["back"][2], "hair_back_1")
for s, _ in SIDES:
    bone("hair_" + s, HAIR_CHAINS[s][0], HAIR_CHAINS[s][2], "head")

arm_data = bpy.data.armatures.new("KaiArmature")
rig = bpy.data.objects.new("KaiArmature", arm_data)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, head_p, tail_p, parent, xaxis in BONE_DEFS:
    eb = arm_data.edit_bones.new(name)
    eb.head, eb.tail = head_p, tail_p
    y = (tail_p - head_p).normalized()
    x = (xaxis - y * xaxis.dot(y))
    if x.length < 1e-4:
        x = V((1, 0, 0)) - y * y.x
    eb.align_roll(x.normalized().cross(y))
    if parent:
        eb.parent = arm_data.edit_bones[parent]
        eb.use_connect = False
bpy.ops.object.mode_set(mode="OBJECT")
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
BONES = [b[0] for b in BONE_DEFS]
PARENT = {b[0]: b[3] for b in BONE_DEFS}
REST = {b.name: b.matrix_local.copy() for b in arm_data.bones}
REST_REL = {n: (REST[PARENT[n]].inverted() @ REST[n]) if PARENT[n] else REST[n].copy() for n in BONES}
for name, _, _, _, xaxis in BONE_DEFS:   # roll sanity check
    xs = REST[name].to_3x3().col[0]
    if name in ("hips", "thigh_L", "upper_arm_L", "hand_L", "index_1_L") and xs.dot(xaxis.normalized()) < 0.95:
        print("ROLL MISMATCH", name, xs, xaxis)
print("bones", len(BONES))


# =================================================================================
# SKINNING: capsule-distance falloff weights
# =================================================================================
def seg(name, r0, r1, p0=None, p1=None):
    b = arm_data.bones[name]
    return (name, V(p0) if p0 else b.head_local.copy(), V(p1) if p1 else b.tail_local.copy(), r0, r1)


BODY_SEGS = [
    seg("hips", 0.150, 0.148, (0, 0.012, 0.86), (0, 0.006, 1.03)),
    seg("spine", 0.142, 0.146, (0, 0.006, 1.03), (0, 0.003, 1.15)),
    seg("spine2", 0.150, 0.160, (0, 0.002, 1.15), (0, -0.002, 1.27)),
    seg("chest", 0.165, 0.10, (0, -0.002, 1.27), (0, 0.010, 1.47)),
    seg("neck", 0.056, 0.052), seg("head", 0.085, 0.07, (0, 0.008, 1.60), (0, 0.006, 1.74)),
]
for s, sx in SIDES:
    BODY_SEGS += [
        seg("clavicle_" + s, 0.058, 0.058, (0.04 * sx, 0.0, 1.432), (0.15 * sx, 0.012, 1.432)),
        seg("upper_arm_" + s, 0.056, 0.045), seg("forearm_" + s, 0.044, 0.031),
        seg("hand_" + s, 0.03, 0.03), seg("thigh_" + s, 0.086, 0.056),
        seg("shin_" + s, 0.056, 0.044), seg("foot_" + s, 0.05, 0.035), seg("toe_" + s, 0.03, 0.024)]


def capsule_dist(co, p0, p1, r0, r1):
    d = np.array(p1 - p0)
    L2 = max(float(d @ d), 1e-9)
    t = np.clip(((co - np.array(p0)) @ d) / L2, 0, 1)
    proj = np.array(p0) + t[:, None] * d
    return np.linalg.norm(co - proj, axis=1) - (r0 + (r1 - r0) * t)


def weights_from_segments(co, segs, sharp, mask=None, top=3):
    """Return (names, W) with W rows normalised over the `top` nearest capsules."""
    names = [sg[0] for sg in segs]
    D = np.stack([capsule_dist(co, *sg[1:]) for sg in segs], axis=1)
    if mask is not None:
        D = np.where(mask, D, 1e3)
    dmin = D.min(axis=1, keepdims=True)
    W = np.exp(-(D - dmin) / sharp)
    W = np.where(D > 900, 0, W)
    if top < W.shape[1]:
        idx = np.argsort(-W, axis=1)[:, top:]
        np.put_along_axis(W, idx, 0, axis=1)
    W[W < 0.015] = 0
    W /= W.sum(axis=1, keepdims=True) + 1e-12
    return names, W


def side_mask(co, names, z_leg_max=1.02):
    m = np.ones((len(co), len(names)), dtype=bool)
    x, z = co[:, 0], co[:, 2]
    for j, n in enumerate(names):
        if n.endswith("_L") or n.endswith("_R"):
            sx = 1 if n.endswith("_L") else -1
            if n.split("_")[0] in ("clavicle", "upper", "forearm", "hand"):
                m[:, j] = x * sx > 0.02
            else:
                m[:, j] = (x * sx > -0.004) & (z < z_leg_max)
    return m


def coords(obj):
    co = np.empty(len(obj.data.vertices) * 3)
    obj.data.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def assign(obj, names, W):
    groups = {n: obj.vertex_groups.get(n) or obj.vertex_groups.new(name=n) for n in names}
    for j, n in enumerate(names):
        col = W[:, j]
        nz = np.nonzero(col > 0)[0]
        g = groups[n]
        for i in nz:
            g.add([int(i)], float(col[i]), "REPLACE")


def assign_single(obj, name, idx=None):
    g = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
    g.add(list(range(len(obj.data.vertices))) if idx is None else [int(i) for i in idx], 1.0, "REPLACE")


def skin_body():
    co = coords(body)
    names = [s[0] for s in BODY_SEGS]
    m = side_mask(co, names)
    for j, n in enumerate(names):
        if n in ("head",):
            m[:, j] = co[:, 2] > 1.5
    names, W = weights_from_segments(co, BODY_SEGS, 0.016, m)
    assign(body, names, W)


def skin_head():
    co = coords(head)
    segs = [sg for sg in BODY_SEGS if sg[0] in ("neck", "head", "chest")]
    segs = [seg("chest", 0.10, 0.06, (0, 0.0, 1.36), (0, 0.012, 1.45)), seg("neck", 0.054, 0.05, (0, 0.016, 1.44), (0, 0.008, 1.565)),
            seg("head", 0.076, 0.07, (0, 0.006, 1.60), (0, 0.006, 1.72))]
    names, W = weights_from_segments(co, segs, 0.010)
    # the face and skull ride the head bone fully above the jaw line
    front = (co[:, 2] > 1.535) & (co[:, 1] < -0.02) | (co[:, 2] > 1.60)
    W[front] = [0, 0, 1]
    assign(head, names, W)
    for obj in (eyes, lids, face):
        assign_single(obj, "head")


def skin_hair():
    co = coords(hair)
    pts, kinds, ts = [], [], []
    for kind, sp in HAIR_STRANDS:
        for i, p in enumerate(sp):
            pts.append(p)
            kinds.append(kind)
            ts.append(i / (len(sp) - 1))
    P = np.array([tuple(p) for p in pts])
    names = ["head", "hair_back_1", "hair_back_2", "hair_L", "hair_R"]
    W = np.zeros((len(co), 5))
    for i, c in enumerate(co):
        d = np.linalg.norm(P - c, axis=1)
        k = int(np.argmin(d))
        kind, t = kinds[k], ts[k]
        if d[k] > 0.03 or kind == "top":
            W[i, 0] = 1.0
        elif kind == "back":
            a = smoothstep(0.15, 0.55, t)
            b = smoothstep(0.55, 1.0, t)
            W[i] = [1 - a, a - b * a, b * a, 0, 0]
        else:
            a = smoothstep(0.1, 0.5, t)
            W[i, 0] = 1 - a
            W[i, 3 if kind == "lockL" else 4] = a
    W /= W.sum(axis=1, keepdims=True)
    assign(hair, names, W)


def skin_hands():
    for s, sx in SIDES:
        obj = hands[s]
        co = coords(obj)
        tags = HAND_TAGS[s]
        h = HAND[s]
        if s == "R":
            names = ["hand_R", "forearm_R"]
            W = np.zeros((len(co), 2))
            for i, c in enumerate(co):
                y = (V(c) - h["o"]).dot(h["y"])
                a = smoothstep(-0.03, 0.012, y)
                W[i] = [a, 1 - a]
            assign(obj, names, W)
            continue
        names = ["hand_L", "forearm_L"] + ["%s_%d_L" % (f, k) for f in ("index", "middle", "ring", "pinky", "thumb") for k in (1, 2, 3)]
        col = {n: i for i, n in enumerate(names)}
        W = np.zeros((len(co), len(names)))
        for i, c in enumerate(co):
            c = V(c)
            tag, chain = tags[i]
            if tag == "palm":
                y = (c - h["o"]).dot(h["y"])
                a = smoothstep(-0.03, 0.012, y)
                W[i, 0], W[i, 1] = a, 1 - a
                continue
            # project on the chain, blend across joints
            best, bt = None, 0
            for k in range(3):
                a0, a1 = chain[k], chain[k + 1]
                d = a1 - a0
                t = max(0.0, min(1.0, (c - a0).dot(d) / d.length_squared))
                dist = (c - (a0 + d * t)).length
                if best is None or dist < best[0]:
                    best = (dist, k, t)
            _, k, t = best
            ln = (chain[k + 1] - chain[k]).length
            here = "%s_%d_L" % (tag, k + 1)
            prev = "hand_L" if k == 0 else "%s_%d_L" % (tag, k)
            blend = 0.008 / ln
            if k == 0 and tag != "thumb":
                blend = 0.012 / ln
            if t < blend:
                a = 0.5 + 0.5 * t / blend
                W[i, col[here]], W[i, col[prev]] = a, 1 - a
            elif t > 1 - blend and k < 2:
                a = 0.5 + 0.5 * (1 - t) / blend
                W[i, col[here]], W[i, col["%s_%d_L" % (tag, k + 2)]] = a, 1 - a
            else:
                W[i, col[here]] = 1.0
        assign(obj, names, W)
    assign_single(staff, "hand_R")


def skin_clothes():
    # coat panels: hips at the waist, then the panel's chain down to the hem
    for obj in skirts:
        name = obj["panel"]
        co = coords(obj)
        names = ["hips", "robe_%s_1" % name, "robe_%s_2" % name, "robe_%s_3" % name]
        zs = PANEL_CHAIN_Z
        W = np.zeros((len(co), 4))
        for i, c in enumerate(co):
            z = c[2]
            # chain parameter: 0 at the attachment, 3 at the hem
            if z >= zs[0]:
                sp = -(z - zs[0]) / 0.08
            else:
                sp = next(k + (zs[k] - z) / (zs[k] - zs[k + 1]) for k in range(3) if z >= zs[k + 1] or k == 2)
            sp = max(-0.5, min(2.5, sp))
            centers = (-0.5, 0.5, 1.5, 2.5)
            w = np.array([max(0.0, 1 - abs(sp - cc)) for cc in centers])
            W[i] = w / w.sum()
        assign(obj, names, W)
    co = coords(gear)
    names = [sg[0] for sg in BODY_SEGS]
    m = side_mask(co, names, z_leg_max=0.9)
    kinds = GEAR_KIND
    for j, n in enumerate(names):
        for i in range(len(co)):
            k = kinds[i]
            if k == "hips":
                m[i, j] = n in ("hips", "spine")
            elif k.startswith("forearm_") or k.startswith("shin_"):
                m[i, j] = n == k
            elif k.startswith("foot_"):
                m[i, j] = n in (k, "toe_" + k[-1])
    names, W = weights_from_segments(co, BODY_SEGS, 0.016, m)
    assign(gear, names, W)
    # collar: chest, easing toward the neck at its top edge
    co = coords(collar)
    W = np.zeros((len(co), 2))
    for i, c in enumerate(co):
        a = 0.45 * smoothstep(1.46, 1.57, c[2])
        W[i] = [1 - a, a]
    assign(collar, ["chest", "neck"], W)
    co = coords(mantle)
    segs = [seg("chest", 0.15, 0.10, (0, 0.0, 1.27), (0, 0.010, 1.47)),
            seg("spine2", 0.15, 0.15, (0, 0.0, 1.15), (0, 0.0, 1.27))]
    for s, sx in SIDES:
        segs += [seg("clavicle_" + s, 0.07, 0.07, (0.05 * sx, 0.0, 1.43), (0.17 * sx, 0.012, 1.43)),
                 seg("upper_arm_" + s, 0.07, 0.05)]
    names = [sg[0] for sg in segs]
    names, W = weights_from_segments(co, segs, 0.02, side_mask(co, names))
    assign(mantle, names, W)


skin_body()
skin_head()
skin_hair()
skin_hands()
skin_clothes()
MESHES = [body, head, eyes, lids, face, hair, hands["L"], hands["R"], staff, gear, collar, mantle] + skirts
for obj in MESHES:
    obj.parent = rig
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
print("skinned", len(MESHES))


# =================================================================================
# ANIMATION ENGINE
# =================================================================================
# A pose is a dict of channels (all floats):
#   hips_loc (world offset m), hips/spine/spine2/chest/neck/head (local euler deg:
#   x = bend forward, y = turn to Kai's left, z = lean to Kai's right),
#   clav_L/R (protract, elevate), arm_L (flex fwd, abduct, twist), elbow_L,
#   hand_L (flex to palm, twist, deviate), fingers_L (curl -1..1, thumb curl),
#   ik_L (0 = FK arm, 1 = left hand grips the staff), u_L (grip distance from
#   the right hand along the staff, m), grip / staff / pole_R (right hand grip
#   point, staff direction and elbow pole, in rest-pose chest space),
#   foot_L/R (ankle x, y, z, pitch toe-down, yaw), toe_L/R, blink,
#   wind (world m/s acting on cloth and hair), tremble (0..1).
DEG = math.radians
REST_ROT = {n: REST[n].to_3x3() for n in BONES}
GRIP_LOCAL = {
    "R": REST_ROT["hand_R"].inverted() @ (STAFF_GRIP_PT - J["wristR"]),
    "L": REST_ROT["hand_L"].inverted() @ (hand_pt("L", 0.0, GRIP_Y, GRIP_Z) - J["wristL"]),
}
STAFF_LOCAL = {   # staff axis (toward the focus = thumb side) in hand-bone space
    "R": REST_ROT["hand_R"].inverted() @ (HAND["R"]["x"] * HAND["R"]["t"]),
    "L": REST_ROT["hand_L"].inverted() @ (HAND["L"]["x"] * HAND["L"]["t"]),
}
LEN = {n: (arm_data.bones[n].tail_local - arm_data.bones[n].head_local).length for n in BONES}
FINGER_RANGE = {"index": 1.0, "middle": 1.0, "ring": 1.0, "pinky": 1.0}


def eul(x, y, z):
    return Euler((DEG(x), DEG(y), DEG(z)), "XYZ").to_matrix()


def basis_from_world(name, parent_world, world_rot):
    rel = (parent_world.to_3x3() @ REST_REL[name].to_3x3())
    return rel.inverted() @ world_rot


def world_of(name, parent_world, basis_rot, loc=None):
    m = basis_rot.to_4x4()
    if loc is not None:
        m.translation = loc
    return parent_world @ REST_REL[name] @ m


def two_bone(root, target, l1, l2, pole):
    """Return (elbow position, hinge axis) for a two-bone chain."""
    d = target - root
    dist = d.length
    dist_c = min(max(dist, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.9995)
    dn = d.normalized()
    target = root + dn * dist_c
    a = (l1 * l1 - l2 * l2 + dist_c * dist_c) / (2 * dist_c)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    pp = pole - dn * pole.dot(dn)
    if pp.length < 1e-6:
        pp = V((0, -1, 0)) - dn * dn.y * -1
    pp.normalize()
    elbow = root + dn * a + pp * h
    hinge = pp.cross(dn).normalized()
    return elbow, hinge, target


def frame_rot(y, x):
    y = y.normalized()
    x = (x - y * x.dot(y)).normalized()
    z = x.cross(y)
    return Matrix((x, y, z)).transposed()


def rot_about(axis, angle):
    return Matrix.Rotation(angle, 3, axis.normalized())


class Solver:
    """Turns channel values into bone basis rotations for one frame."""

    def __init__(self):
        self.hand_guess = {"R": None, "L": None}

    def solve(self, ch):
        W, B = {}, {}
        W["root"] = REST["root"].copy()
        B["root"] = (Matrix.Identity(3), V())
        hl = V(ch["hips_loc"])
        hl_local = REST_ROT["hips"].inverted() @ hl
        r = eul(*ch["hips"])
        W["hips"] = world_of("hips", W["root"], r, hl_local)
        B["hips"] = (r, hl_local)
        for n, p in (("spine", "hips"), ("spine2", "spine"), ("chest", "spine2"), ("neck", "chest"), ("head", "neck")):
            r = eul(*ch[n])
            W[n] = world_of(n, W[p], r)
            B[n] = (r, V())
        cs = W["chest"] @ REST["chest"].inverted()     # rest chest space -> world
        csr = cs.to_3x3()
        # legs (IK)
        for s, sx in SIDES:
            ax, ay, az, pitch, yaw = ch["foot_" + s]
            target = V((ax, ay, az))
            hip_w = (W["hips"] @ REST_REL["thigh_" + s]).translation
            pole = rot_about(V((0, 0, 1)), DEG(yaw)) @ V((0.12 * sx, -1, 0))
            knee, hinge, target = two_bone(hip_w, target, LEN["thigh_" + s], LEN["shin_" + s], pole)
            rt = frame_rot(knee - hip_w, hinge)
            B["thigh_" + s] = (basis_from_world("thigh_" + s, W["hips"], rt), V())
            W["thigh_" + s] = world_of("thigh_" + s, W["hips"], B["thigh_" + s][0])
            rs = frame_rot(target - knee, hinge)
            B["shin_" + s] = (basis_from_world("shin_" + s, W["thigh_" + s], rs), V())
            W["shin_" + s] = world_of("shin_" + s, W["thigh_" + s], B["shin_" + s][0])
            rf = rot_about(V((0, 0, 1)), DEG(yaw)) @ rot_about(V((1, 0, 0)), DEG(pitch)) @ REST_ROT["foot_" + s]
            B["foot_" + s] = (basis_from_world("foot_" + s, W["shin_" + s], rf), V())
            W["foot_" + s] = world_of("foot_" + s, W["shin_" + s], B["foot_" + s][0])
            r = eul(ch["toe_" + s][0], 0, 0)
            B["toe_" + s] = (r, V())
            W["toe_" + s] = world_of("toe_" + s, W["foot_" + s], r)
        for s, sx in SIDES:
            pr, el = ch["clav_" + s]
            r = eul(pr, 0, el * sx)
            B["clavicle_" + s] = (r, V())
            W["clavicle_" + s] = world_of("clavicle_" + s, W["chest"], r)
        # right arm: IK to the staff grip, hand oriented by the staff direction
        grip = cs @ V(ch["grip"])
        sdir = (csr @ V(ch["staff"])).normalized()
        pole = csr @ V(ch["pole_R"])
        self.arm_to_staff("R", W, B, grip, sdir, pole, ch.get("roll_R", (0.0,))[0])
        # left arm: FK, optionally blended into a grip on the staff
        fk = {}
        fl, ab, tw = ch["arm_L"]
        fk["upper_arm_L"] = eul(fl, tw, ab)
        fk["forearm_L"] = eul(ch["elbow_L"][0], 0, 0)
        hf, ht, hd = ch["hand_L"]
        fk["hand_L"] = eul(hf, ht, hd)
        w = ch["ik_L"][0]
        if w > 1e-3:
            Wtmp, Btmp = dict(W), dict(B)
            gl = grip + sdir * ch["u_L"][0]
            self.arm_to_staff("L", Wtmp, Btmp, gl, sdir, csr @ V((0.5, 0.4, -0.6)), 0.0)
        for n, p in (("upper_arm_L", "clavicle_L"), ("forearm_L", "upper_arm_L"), ("hand_L", "forearm_L")):
            r = fk[n]
            if w > 1e-3:
                wr_fk = (W[p].to_3x3() @ REST_REL[n].to_3x3() @ r)
                wr_ik = Wtmp[n].to_3x3()
                q = wr_fk.to_quaternion().slerp(wr_ik.to_quaternion(), min(1.0, w))
                r = basis_from_world(n, W[p], q.to_matrix())
            B[n] = (r, V())
            W[n] = world_of(n, W[p], r)
        # left fingers
        curl, thumb = ch["fingers_L"]
        curl = lerp(curl, 1.0, min(1.0, w))
        thumb = lerp(thumb, 0.9, min(1.0, w))
        spread = ch.get("spread_L", (0.0,))[0]
        for f in ("index", "middle", "ring", "pinky"):
            sp = {"index": -1.0, "middle": 0.0, "ring": 1.0, "pinky": 2.0}[f] * spread
            for k in range(3):
                if curl >= 0:
                    a = (FIST_CURL[k] - RELAX_CURL[k]) * curl
                else:
                    a = RELAX_CURL[k] * curl * 1.3
                n = "%s_%d_L" % (f, k + 1)
                r = eul(a, 0, sp if k == 0 else 0)
                B[n] = (r, V())
                W[n] = world_of(n, W[PARENT[n]], r)
        for k, amt in enumerate((14, 30, 34)):
            n = "thumb_%d_L" % (k + 1)
            r = eul(amt * thumb, 0, 0)
            B[n] = (r, V())
            W[n] = world_of(n, W[PARENT[n]], r)
        r = Matrix.Identity(3)
        B["staff_tip"] = (r, V())
        W["staff_tip"] = world_of("staff_tip", W["hand_R"], r)
        return W, B

    def arm_to_staff(self, s, W, B, grip, sdir, pole, roll):
        up, fo, ha = "upper_arm_" + s, "forearm_" + s, "hand_" + s
        shoulder = (W["clavicle_" + s] @ REST_REL[up]).translation
        rh = self.hand_guess[s]
        if rh is None:
            yv = (grip - shoulder)
            xv = sdir if s == "R" else -sdir
            rh = frame_rot(yv - sdir * yv.dot(sdir), xv)
        for _ in range(4):
            wrist = grip - rh @ GRIP_LOCAL[s]
            elbow, hinge, wrist_c = two_bone(shoulder, wrist, LEN[up], LEN[fo], pole)
            ru = frame_rot(elbow - shoulder, hinge)
            B[up] = (basis_from_world(up, W["clavicle_" + s], ru), V())
            W[up] = world_of(up, W["clavicle_" + s], B[up][0])
            rf = frame_rot(wrist_c - elbow, hinge)
            B[fo] = (basis_from_world(fo, W[up], rf), V())
            W[fo] = world_of(fo, W[up], B[fo][0])
            w0 = (W[fo] @ REST_REL[ha]).to_3x3()
            cur = (w0 @ STAFF_LOCAL[s]).normalized()
            r1 = cur.rotation_difference(sdir).to_matrix() @ w0
            hy = r1.col[1]
            fy = W[fo].to_3x3().col[1]
            hp, fp = hy - sdir * hy.dot(sdir), fy - sdir * fy.dot(sdir)
            if hp.length > 1e-5 and fp.length > 1e-5:
                ang = hp.angle(fp)
                if hp.cross(fp).dot(sdir) < 0:
                    ang = -ang
                r1 = rot_about(sdir, ang + DEG(roll)) @ r1
            rh = r1
        self.hand_guess[s] = rh
        B[ha] = (basis_from_world(ha, W[fo], rh), V())
        W[ha] = world_of(ha, W[fo], B[ha][0])


# --- interpolation ---------------------------------------------------------------
def monotone_series(times, values, n_frames, loop):
    """Fritsch-Carlson monotone cubic through (times, values) sampled 0..n."""
    t = np.array(times, dtype=float)
    y = np.array(values, dtype=float)          # (K, D)
    K = len(t)
    if K == 1:
        return np.repeat(y[:1], n_frames + 1, axis=0)
    h = np.diff(t)
    delta = np.diff(y, axis=0) / h[:, None]
    m = np.zeros_like(y)
    for k in range(K):
        if k == 0 or k == K - 1:
            if loop:
                d0, d1 = delta[-1], delta[0]
            else:
                m[k] = 0.0
                continue
        else:
            d0, d1 = delta[k - 1], delta[k]
        with np.errstate(divide="ignore", invalid="ignore"):
            mk = np.where(d0 * d1 > 0, 2.0 / (1.0 / np.where(d0 == 0, 1e-9, d0) + 1.0 / np.where(d1 == 0, 1e-9, d1)), 0.0)
        m[k] = np.nan_to_num(mk)
    out = np.zeros((n_frames + 1, y.shape[1]))
    for f in range(n_frames + 1):
        k = int(np.searchsorted(t, f, side="right") - 1)
        k = min(max(k, 0), K - 2)
        hk = h[k]
        u = (f - t[k]) / hk
        u = min(max(u, 0.0), 1.0)
        h00, h10 = 2 * u ** 3 - 3 * u ** 2 + 1, u ** 3 - 2 * u ** 2 + u
        h01, h11 = -2 * u ** 3 + 3 * u ** 2, u ** 3 - u ** 2
        out[f] = h00 * y[k] + h10 * hk * m[k] + h01 * y[k + 1] + h11 * hk * m[k + 1]
    return out


def spring_filter(x, omega, zeta, loop, cycles=3):
    """Damped spring follower (overlap / follow-through) along the frames."""
    dt = 1.0 / FPS
    n = len(x)
    pos, vel = x[0].copy(), np.zeros_like(x[0])
    out = np.zeros_like(x)
    for c in range(cycles if loop else 1):
        for f in range(n):
            for _ in range(4):
                h = dt / 4
                acc = omega * omega * (x[f] - pos) - 2 * zeta * omega * vel
                vel += acc * h
                pos += vel * h
            out[f] = pos
    if loop:   # close the seam exactly
        diff = out[0] - out[-1]
        out += diff[None, :] * (np.arange(n) / (n - 1))[:, None]
    return out


def noise(t, seed, amp):
    return amp * (math.sin(t * 2 * math.pi * 7.3 + seed) * 0.5 + math.sin(t * 2 * math.pi * 11.7 + seed * 2.1) * 0.3
                  + math.sin(t * 2 * math.pi * 17.9 + seed * 0.7) * 0.2)


# --- secondary motion: cloth / hair chains ---------------------------------------
def seg_closest(p0, p1, q0, q1):
    """Closest points of segments p0p1 and q0q1: returns (s on p, point on q)."""
    d1, d2, r = p1 - p0, q1 - q0, p0 - q0
    a, e, f_ = d1.dot(d1), d2.dot(d2), d2.dot(r)
    c, b = d1.dot(r), d1.dot(d2)
    den = a * e - b * b
    s_ = max(0.0, min(1.0, (b * f_ - c * e) / den)) if den > 1e-12 else 0.0
    t = (b * s_ + f_) / e if e > 1e-12 else 0.0
    if t < 0.0:
        t, s_ = 0.0, max(0.0, min(1.0, -c / a)) if a > 1e-12 else 0.0
    elif t > 1.0:
        t, s_ = 1.0, max(0.0, min(1.0, (b - c) / a)) if a > 1e-12 else 0.0
    return s_, q0 + d2 * t


def dist_seg(q, a0, a1):
    ab = a1 - a0
    t = max(0.0, min(1.0, (q - a0).dot(ab) / max(ab.length_squared, 1e-9)))
    return (q - (a0 + ab * t)).length


class Chain:
    def __init__(self, bones, attach, stiff, damp, drag, gravity_mix, colliders, follow=None):
        self.follow = follow     # (thigh bone, fraction): swing the rest shape with the leg
        self.bones = bones
        self.attach = attach
        self.rest = [arm_data.bones[bones[0]].head_local.copy()] + [arm_data.bones[b].tail_local.copy() for b in bones]
        self.lengths = [(self.rest[i + 1] - self.rest[i]).length for i in range(len(bones))]
        self.stiff, self.damp, self.drag, self.gmix = stiff, damp, drag, gravity_mix
        self.colliders = colliders
        # per particle, never push further out than the particle sits at rest (the bone line runs
        # inside the cloth shell, so a full-size limb capsule would fight the rest shape)
        self.radii = []
        for q in self.rest:
            row = []
            for (b0, b1, rad) in colliders:
                a0 = REST[b0].translation
                a1 = REST[b1].translation if isinstance(b1, str) else REST[b0] @ V(b1)
                row.append(min(rad, 0.96 * dist_seg(q, a0, a1)))
            self.radii.append(row)

    def run(self, frames_W, winds, loop, settle_hold):
        """Simulate; returns per-frame particle positions in attach-rest space."""
        n = len(frames_W)
        dt = 1.0 / FPS
        sub = 6
        h = dt / sub
        g = V((0, 0, -9.81))

        def attach_m(f):
            return frames_W[f][self.attach] @ REST[self.attach].inverted()

        A0 = attach_m(0)
        p = [A0 @ q for q in self.rest]
        prev = [q.copy() for q in p]
        out = []
        passes = 3 if loop else 1
        pre = 0 if loop else 20
        for pas in range(passes):
            rec = []
            for ff in range(-pre if pas == 0 else 0, n):
                f = max(ff, 0)
                A = attach_m(f)
                Ar = A.to_3x3()
                wind = V(winds[f])
                targets0 = [A @ q for q in self.rest]
                if self.follow:
                    tb, amt = self.follow
                    Wt = frames_W[f][tb]
                    cur = (A.inverted().to_3x3() @ Wt.to_3x3()) @ V((0, 1, 0))
                    rst = REST[tb].to_3x3() @ V((0, 1, 0))
                    q = rst.rotation_difference(cur)
                    ax, ang = q.to_axis_angle()
                    q = Quaternion(ax, min(ang * amt, DEG(38.0)))
                    piv = targets0[0]
                    Rw = Ar @ q.to_matrix() @ Ar.inverted()
                    targets0 = [piv + Rw @ (t - piv) for t in targets0]
                for k in range(sub):
                    targets = targets0
                    p[0] = targets[0]
                    for i in range(1, len(p)):
                        v = (p[i] - prev[i]) / h
                        acc = (targets[i] - p[i]) * self.stiff[i - 1] + (g - Ar @ g) * self.gmix \
                            + (wind - v) * self.drag - v * self.damp
                        nxt = p[i] + (p[i] - prev[i]) + acc * h * h
                        prev[i] = p[i]
                        p[i] = nxt
                    for _ in range(2):
                        for i in range(1, len(p)):
                            d = p[i] - p[i - 1]
                            p[i] = p[i - 1] + d.normalized() * self.lengths[i - 1]
                            for ci, (b0, b1, _rad) in enumerate(self.colliders):
                                a0 = frames_W[f][b0].translation
                                a1 = frames_W[f][b1].translation if isinstance(b1, str) else frames_W[f][b0] @ V(b1)
                                # segment (p[i-1], p[i]) against the capsule: push the free end so the
                                # whole cloth segment clears the limb, not only its end particle
                                rad = self.radii[i][ci]
                                ab = a1 - a0
                                t = max(0.0, min(1.0, (p[i] - a0).dot(ab) / max(ab.length_squared, 1e-9)))
                                c = a0 + ab * t
                                dv = p[i] - c
                                if dv.length < rad:
                                    p[i] = c + (dv.normalized() if dv.length > 1e-6 else V((0, -1, 0))) * rad
                if ff >= 0:
                    Ainv = A.inverted()
                    rec.append([Ainv @ q for q in p])
            out = rec
        if loop:
            for i in range(1, len(self.rest)):
                diff = out[0][i] - out[-1][i]
                for f in range(n):
                    out[f][i] = out[f][i] + diff * (f / (n - 1))
        elif settle_hold is not None:
            for f in range(n):
                t = smoothstep(settle_hold * (n - 1), n - 1, f)
                for i in range(1, len(self.rest)):
                    out[f][i] = out[f][i].lerp(out[0][i], t)
        return out


LEG_COLL = []
for s, _ in SIDES:
    LEG_COLL += [("thigh_" + s, "shin_" + s, 0.158), ("shin_" + s, "foot_" + s, 0.132)]
CHAINS = []
for name in PANELS:
    bones_ = ["robe_%s_%d" % (name, i) for i in (1, 2, 3)]
    side = "L" if name.endswith("L") else "R"
    CHAINS.append(Chain(bones_, "hips", stiff=(260.0, 120.0, 70.0), damp=3.0, drag=0.55, gravity_mix=0.55,
                        colliders=LEG_COLL + [("hips", (0, 0.1, 0), 0.15)],
                        follow=("thigh_" + side, 0.82 if name.startswith("F") else 0.45)))
CHAINS.append(Chain(["hair_back_1", "hair_back_2"], "head", stiff=(420.0, 240.0), damp=6.0, drag=0.25, gravity_mix=0.35,
                    colliders=[("neck", "head", 0.06)]))
for s, _ in SIDES:
    CHAINS.append(Chain(["hair_" + s], "head", stiff=(480.0,), damp=7.0, drag=0.12, gravity_mix=0.3, colliders=[]))


# --- clip assembly -----------------------------------------------------------------
CHANNEL_DIMS = {}
CLIP_REPORT = []


def flatten_keys(keys):
    names = list(keys[min(keys)].keys())
    for k in keys.values():
        for n, v in k.items():
            CHANNEL_DIMS[n] = len(v)
    return names


def build_clip(name, length, keys, loop, overlap=True, settle=0.62, extra=None, blink=None, snap=1.0):
    """Interpolate key poses, add overlap and procedural layers, solve and bake."""
    frames = sorted(keys)
    if loop:
        keys = dict(keys)
        keys[length] = keys[frames[0]]
        frames = sorted(keys)
    names = flatten_keys(keys)
    series = {}
    for n in names:
        vals = [tuple(keys[f][n]) for f in frames]
        series[n] = monotone_series(frames, vals, length, loop)
    if overlap:
        for n, om, ze in (("staff", 15.0, 0.5), ("grip", 22.0, 0.62), ("head", 17.0, 0.7), ("neck", 20.0, 0.75),
                          ("arm_L", 20.0, 0.6), ("elbow_L", 18.0, 0.55), ("hand_L", 16.0, 0.55)):
            if n in series:
                raw = series[n]
                series[n] = spring_filter(raw, om * snap, ze, loop)
                if not loop and name not in ("Death", "Guard"):
                    # one-shots land exactly on their last key so they blend cleanly back to Idle
                    w = np.array([smoothstep(settle * length, length, f) for f in range(length + 1)])[:, None]
                    series[n] = series[n] * (1 - w) + raw * w
    if extra:
        extra(series, length)
    solver = Solver()
    frames_W, frames_B = [], []
    for f in range(length + 1):
        ch = {n: series[n][f] for n in names}
        W, Bm = solver.solve(ch)
        frames_W.append(W)
        frames_B.append(Bm)
    winds = series["wind"]
    for chain in CHAINS:
        hold = None if (loop or name in ("Death", "Guard", "Channel")) else settle
        pos = chain.run(frames_W, winds, loop, hold)
        for f in range(length + 1):
            A = frames_W[f][chain.attach] @ REST[chain.attach].inverted()
            pw = [A @ q for q in pos[f]]
            for i, b in enumerate(chain.bones):
                par = PARENT[b]
                w0 = (frames_W[f][par] @ REST_REL[b]).to_3x3()
                d = pw[i + 1] - pw[i]
                rot = w0.col[1].rotation_difference(d.normalized()).to_matrix() @ w0
                r = basis_from_world(b, frames_W[f][par], rot)
                frames_B[f][b] = (r, V())
                frames_W[f][b] = world_of(b, frames_W[f][par], r)
    # bake bone channels
    channels = {}
    prevq = {}
    for b in BONES:
        qs = [[], [], [], []]
        ls = [[], [], []]
        for f in range(length + 1):
            r, loc = frames_B[f][b]
            q = r.to_quaternion()
            if b in prevq and prevq[b].dot(q) < 0:
                q.negate()
            prevq[b] = q
            for i in range(4):
                qs[i].append(q[i])
            for i in range(3):
                ls[i].append(loc[i])
        for i in range(4):
            channels[('pose.bones["%s"].rotation_quaternion' % b, i, b)] = qs[i]
        for i in range(3):
            channels[('pose.bones["%s"].location' % b, i, b)] = ls[i]
    bh.bake_samples(rig, name, channels, length)
    if blink is not None or "blink" in series:
        vals = [float(v[0]) for v in series["blink"]]
        bh.bake_samples(lids.data.shape_keys, name, {('key_blocks["Blink"].value', 0, "Blink"): vals},
                        length, id_type="KEY")
    CLIP_REPORT.append((name, length / FPS, loop))
    return frames_W


# =================================================================================
# POSES AND CLIPS (30 fps)
# =================================================================================
def foot(s, y, pitch=0.0, pivot="flat", lift=0.0, x=None, yaw=0.0, z=None):
    """Ankle target for a foot whose flat-ankle position is y, pivoting on
    the heel (toe up, pitch < 0) or the ball (heel up, pitch > 0)."""
    sx = 1 if s == "L" else -1
    x = 0.12 * sx if x is None else x
    if z is not None:
        return (x, y, z, pitch, yaw)
    rx = rot_about(V((1, 0, 0)), DEG(pitch))
    if pivot == "heel":
        a = V((x, y + 0.06, 0.0)) + rx @ V((0, -0.06, 0.088))
    elif pivot == "ball":
        a = V((x, y - 0.114, 0.0)) + rx @ V((0, 0.114, 0.088))
    else:
        a = V((x, y, 0.088))
    return (a.x, a.y, a.z + lift, pitch, yaw)


def P(base, **kw):
    d = dict(base)
    for k, v in kw.items():
        d[k] = tuple(v) if isinstance(v, (list, tuple)) else (float(v),)
    return d


BASE = {
    "hips_loc": (0.006, 0.004, -0.017), "hips": (3, 0, -1),
    "spine": (2, 0, 0), "spine2": (0, 0, 0.5), "chest": (-3, 0, 0.5), "neck": (5, 0, 0), "head": (-4, -3, 0),
    "clav_L": (0, -2), "clav_R": (2, -1),
    "arm_L": (6, -31, 0), "elbow_L": (14,), "hand_L": (6, 0, 0),
    "fingers_L": (0.15, 0.1), "spread_L": (2,), "ik_L": (0,), "u_L": (-0.27,),
    "grip": (-0.285, -0.17, 1.065), "staff": (-0.05, -0.07, 1.0), "pole_R": (-0.6, 0.5, -0.4), "roll_R": (0,),
    "foot_L": foot("L", 0.035, yaw=8, x=0.125), "foot_R": foot("R", -0.025, yaw=-10, x=-0.13),
    "toe_L": (0,), "toe_R": (0,), "blink": (0,), "wind": (0, 0, 0), "tremble": (0,),
}


def breathe(period, amount=1.0):
    def fx(series, n):
        for f in range(n + 1):
            ph = 2 * math.pi * f / period
            series["chest"][f][0] += 1.3 * amount * math.sin(ph)
            series["spine2"][f][0] += 0.5 * amount * math.sin(ph)
            series["clav_L"][f][1] += 1.0 * amount * math.sin(ph - 0.4)
            series["clav_R"][f][1] += 1.0 * amount * math.sin(ph - 0.4)
            series["grip"][f][2] += 0.004 * amount * math.sin(ph + 0.6)
            series["staff"][f][1] += 0.008 * amount * math.sin(ph + 1.1)
    return fx


def tremble_fx(series, n):
    """Energy tremble scaled by the 'tremble' channel; the noise is seam-corrected so loops stay closed."""
    layers = {
        "chest": lambda t: (noise(t, 1.0, 1.2), noise(t, 2.0, 1.0), noise(t, 3.0, 0.8)),
        "arm_L": lambda t: (noise(t, 4.0, 2.5), noise(t, 5.0, 2.0), 0.0),
        "grip": lambda t: (noise(t, 6.0, 0.003), noise(t, 7.0, 0.003), noise(t, 8.0, 0.004)),
        "staff": lambda t: (noise(t, 9.0, 0.02), noise(t, 10.0, 0.02), 0.0),
        "wind": lambda t: (noise(t * 0.5, 11.0, 1.5), noise(t * 0.5, 12.0, 1.5), noise(t * 0.4, 13.0, 1.2)),
    }
    amp = np.array([series["tremble"][f][0] for f in range(n + 1)])
    for ch, fn in layers.items():
        nz = np.array([fn(f / FPS) for f in range(n + 1)]) * amp[:, None]
        nz -= (nz[-1] - nz[0])[None, :] * (np.arange(n + 1) / n)[:, None]
        series[ch] = series[ch] + nz


def combine(*fns):
    def fx(series, n):
        for fn in fns:
            fn(series, n)
    return fx


# --- locomotion -------------------------------------------------------------------
def foot_series(n, table, s, shift):
    """Sample a foot table (frame -> foot tuple) as a looping monotone series."""
    fr = sorted(table)
    vals = [table[f] for f in fr]
    fr2 = [((f + shift) % n) for f in fr]
    order = sorted(range(len(fr2)), key=lambda i: fr2[i])
    t = [fr2[i] for i in order]
    v = [vals[i] for i in order]
    if t[0] != 0:
        # wrap so that frame 0 is present
        t = [t[-1] - n] + t
        v = [v[-1]] + v
    t.append(t[0] + n)
    v.append(v[0])
    full = monotone_series([x - t[0] for x in t], v, n + int(-t[0]) + 1, True)
    off = int(-t[0])
    return full[off:off + n + 1]


def mirror_foot(ft):
    x, y, z, pitch, yaw = ft
    return (-x, y, z, pitch, -yaw)


def make_loco(name, n, table_L, body, shift, wind, settle_extra=None):
    keys = {f: P(BASE, **kw) for f, kw in body.items()}

    def feet(series, nn):
        fl = foot_series(n, table_L, "L", 0)
        fr = foot_series(n, {f: mirror_foot(v) for f, v in table_L.items()}, "R", shift)
        series["foot_L"] = np.array([list(r) for r in fl])
        series["foot_R"] = np.array([list(r) for r in fr])
        for f in range(nn + 1):
            series["toe_L"][f][0] = -max(0.0, series["foot_L"][f][3]) * 0.55
            series["toe_R"][f][0] = -max(0.0, series["foot_R"][f][3]) * 0.55
            series["wind"][f] = np.array(wind)
        if settle_extra:
            settle_extra(series, nn)
    build_clip(name, n, keys, True, extra=feet)


# Walk: 32 frames (1.07 s). Contact 0, down 4, passing 8, up 12, opposite contact 16.
yf = lambda f: -0.235 + 0.0294 * f
WALK_L = {
    0: foot("L", yf(0), -16, "heel"), 2: foot("L", yf(2), -8, "heel"), 4: foot("L", yf(4)),
    8: foot("L", yf(8)), 12: foot("L", yf(12)), 14: foot("L", yf(14), 7, "ball"),
    16: foot("L", yf(16), 19, "ball"), 18: foot("L", yf(18), 34, "ball"), 20: foot("L", yf(19.4), 48, "ball", lift=0.012),
    23: foot("L", 0.20, 32, z=0.165), 26: foot("L", 0.0, 4, z=0.158), 29: foot("L", -0.19, -14, z=0.125),
    31: foot("L", -0.245, -18, z=0.104),
}
for f in WALK_L:
    WALK_L[f] = (WALK_L[f][0] + 0.005, WALK_L[f][1], WALK_L[f][2], WALK_L[f][3], 5.0)
walk_body = {}
for f, (hz, hx, tw, lean, ch_tw, armf, elb, gy, sy) in {
        0: (-0.040, 0.000, -5, 0.0, 6, -16, 12, -0.20, -0.30),
        4: (-0.050, 0.012, -3, 2.0, 4, -6, 14, -0.18, -0.26),
        8: (-0.022, 0.018, 0, 3.0, 0, 4, 18, -0.15, -0.22),
        12: (-0.015, 0.012, 3, 2.0, -4, 14, 24, -0.12, -0.17),
        16: (-0.040, 0.000, 5, 0.0, -6, 22, 28, -0.10, -0.15),
        20: (-0.050, -0.012, 3, -2.0, -4, 12, 22, -0.12, -0.18),
        24: (-0.022, -0.018, 0, -3.0, 0, 0, 16, -0.15, -0.22),
        28: (-0.015, -0.012, -3, -2.0, 4, -10, 13, -0.18, -0.27)}.items():
    walk_body[f] = dict(
        hips_loc=(hx, 0.0, hz), hips=(4, tw, lean), spine=(2, -tw * 0.4, -lean * 0.4), spine2=(1, 0, -lean * 0.3),
        chest=(-1, ch_tw, -lean * 0.4), neck=(4, -ch_tw * 0.3, 0), head=(-4, -ch_tw * 0.5 - tw * 0.3, lean * 0.3),
        arm_L=(armf, -29, 0), elbow_L=elb, hand_L=(6, 0, 0), clav_L=(armf * 0.12, -2),
        grip=(-0.28, gy, 1.075 + 0.004 * math.cos(f / 32 * 4 * math.pi)), staff=(-0.04, sy, 1.0),
        pole_R=(-0.6, 0.5, -0.4), fingers_L=(0.25, 0.15))
make_loco("Walk", 32, WALK_L, walk_body, 16, (0, 1.4, 0))

# Run: 20 frames (0.67 s) with a flight phase.
yr = lambda f: -0.15 + 0.06 * f
RUN_L = {
    0: foot("L", yr(0), -5, "heel"), 2: foot("L", yr(2)), 4: foot("L", yr(4), 16, "ball"),
    6: foot("L", yr(5.6), 42, "ball", lift=0.01), 8: foot("L", 0.36, 62, z=0.30),
    10: foot("L", 0.30, 72, z=0.45), 12: foot("L", 0.08, 40, z=0.46), 14: foot("L", -0.17, 8, z=0.34),
    16: foot("L", -0.27, -8, z=0.20), 18: foot("L", -0.22, -10, z=0.12),
}
run_body = {}
for f, (hz, tw, lean, ch_tw, armf, elb, gy, gz, sy) in {
        0: (-0.075, -8, 0.0, 9, -38, 82, -0.10, 1.07, -0.62),
        2: (-0.095, -5, 3.0, 6, -20, 88, -0.08, 1.06, -0.60),
        5: (-0.050, 2, 2.0, -2, 15, 95, -0.05, 1.05, -0.56),
        7: (-0.030, 6, 0.0, -6, 38, 100, -0.02, 1.035, -0.52),
        10: (-0.075, 8, 0.0, -9, 48, 102, 0.00, 1.03, -0.50),
        12: (-0.095, 5, -3.0, -6, 30, 95, -0.02, 1.04, -0.52),
        15: (-0.050, -2, -2.0, 2, -10, 86, -0.06, 1.055, -0.57),
        17: (-0.030, -6, 0.0, 6, -30, 82, -0.09, 1.065, -0.61)}.items():
    run_body[f] = dict(
        hips_loc=(0.0, 0.0, hz), hips=(10, tw, lean), spine=(5, -tw * 0.4, -lean * 0.4), spine2=(3, 0, -lean * 0.3),
        chest=(2, ch_tw, -lean * 0.3), neck=(-3, -ch_tw * 0.3, 0), head=(-10, -ch_tw * 0.5 - tw * 0.3, lean * 0.3),
        arm_L=(armf, -24, 0), elbow_L=elb, hand_L=(12, 0, 0), clav_L=(armf * 0.15, 1), clav_R=(4, 1),
        grip=(-0.27, gy, gz), staff=(-0.06, sy, 0.80), pole_R=(-0.65, 0.6, -0.3), fingers_L=(0.5, 0.4))
make_loco("Run", 20, RUN_L, run_body, 10, (0, 5.5, 0.4))

# --- idle ---------------------------------------------------------------------------


def idle_keys():
    return {
        0: BASE,
        40: P(BASE, hips_loc=(0.018, 0.004, -0.021), hips=(3, 2, -2.5), spine=(2, -1, 0.8), chest=(-3, -1, 1.6),
              head=(-3, 4, 1), arm_L=(5, -30, 2), elbow_L=16, grip=(-0.283, -0.172, 1.067), staff=(-0.045, -0.07, 1.0)),
        80: P(BASE, hips_loc=(-0.004, 0.002, -0.015), hips=(3, -1.5, 0.5), chest=(-2.5, 1.2, 0), head=(-5, -6, -1),
              arm_L=(8, -31, -2), elbow_L=13, grip=(-0.288, -0.168, 1.062), staff=(-0.055, -0.075, 1.0)),
    }


def blink_fx(times):
    def fx(series, n):
        for f in range(n + 1):
            v = 0.0
            for t0 in times:
                d = f - t0
                if -2 <= d <= 3:
                    v = max(v, 1.0 - abs(d) / (2.0 if d < 0 else 3.0))
            series["blink"][f][0] = v
    return fx


build_clip("Idle", 120, idle_keys(), True, extra=combine(breathe(60, 1.0), blink_fx((49, 103))))

# --- spell combo --------------------------------------------------------------------
build_clip("Attack_Light_1", 13, {
    0: BASE,
    4: P(BASE, hips_loc=(0.0, 0.02, -0.032), hips=(3, -6, 0), spine=(2, -4, 0), chest=(-3, -12, 1), head=(-4, 10, 0),
         grip=(-0.24, 0.02, 1.26), staff=(-0.15, 0.75, 0.65), pole_R=(-0.5, 0.2, -0.8),
         arm_L=(30, -20, 0), elbow_L=40, clav_R=(-4, 4)),
    6: P(BASE, hips_loc=(0.0, -0.03, -0.046), hips=(5, 8, 0), spine=(4, 5, 0), chest=(6, 12, -2), head=(-2, -10, 0),
         grip=(-0.13, -0.40, 1.22), staff=(0.18, -1.0, 0.22), pole_R=(-0.6, 0.3, -0.6),
         arm_L=(-20, -22, 0), elbow_L=30, clav_R=(8, 0), wind=(0, 2.5, 0)),
    8: P(BASE, hips_loc=(0.0, -0.032, -0.046), hips=(5, 9, 0), spine=(4, 6, 0), chest=(8, 16, -2), head=(-2, -12, 0),
         grip=(-0.10, -0.42, 1.15), staff=(0.30, -0.95, -0.05), pole_R=(-0.6, 0.3, -0.6),
         arm_L=(-22, -22, 0), elbow_L=28, clav_R=(9, 0), wind=(0, 1.5, 0)),
    13: BASE,
}, False, snap=1.9)

build_clip("Attack_Light_2", 12, {
    0: BASE,
    4: P(BASE, hips_loc=(0.0, 0.02, -0.03), hips=(3, 6, 0), spine=(2, 4, 0), chest=(-2, 14, 1), head=(-4, -10, 0),
         arm_L=(-10, -15, 10), elbow_L=110, hand_L=(-30, 0, 0), fingers_L=(0.6, 0.4), clav_L=(-6, 3),
         grip=(-0.30, -0.10, 1.10), staff=(-0.08, -0.02, 1.0)),
    6: P(BASE, hips_loc=(0.0, -0.04, -0.05), hips=(6, -8, 0), spine=(4, -6, 0), chest=(6, -18, -1), head=(-2, 12, 0),
         arm_L=(78, -38, -20), elbow_L=4, hand_L=(-65, 0, 0), fingers_L=(-0.6, -0.2), spread_L=8, clav_L=(10, 2),
         grip=(-0.30, 0.0, 1.05), staff=(-0.15, 0.25, 1.0), wind=(0, 2.0, 0)),
    8: P(BASE, hips_loc=(0.0, -0.042, -0.05), hips=(6, -9, 0), spine=(4, -6, 0), chest=(7, -20, -1), head=(-2, 13, 0),
         arm_L=(82, -38, -20), elbow_L=0, hand_L=(-70, 0, 0), fingers_L=(-0.7, -0.2), spread_L=9, clav_L=(11, 2),
         grip=(-0.30, 0.0, 1.05), staff=(-0.15, 0.25, 1.0), wind=(0, 1.0, 0)),
    12: BASE,
}, False, snap=1.9)

build_clip("Attack_Light_3", 15, {
    0: BASE,
    4: P(BASE, ik_L=1, u_L=-0.30, hips_loc=(0.01, 0.03, -0.04), hips=(2, -10, 0), spine=(1, -8, 0), chest=(-4, -20, 2),
         head=(-2, 14, 0), grip=(-0.25, 0.05, 1.30), staff=(-0.6, 0.75, 0.25), pole_R=(-0.4, 0.5, -0.7)),
    7: P(BASE, ik_L=1, u_L=-0.30, hips_loc=(0.0, -0.02, -0.06), hips=(4, 2, 0), spine=(3, 0, 0), chest=(4, 0, 0),
         head=(-2, 0, 0), grip=(-0.10, -0.32, 1.20), staff=(-0.2, -1.0, 0.15), pole_R=(-0.4, 0.5, -0.7), wind=(0, 2, 0)),
    9: P(BASE, ik_L=1, u_L=-0.30, hips_loc=(0.0, -0.04, -0.065), hips=(6, 12, 0), spine=(5, 8, 0), chest=(8, 20, -3),
         head=(-2, -14, 0), grip=(0.05, -0.33, 1.15), staff=(0.75, -0.62, 0.05), pole_R=(-0.3, 0.6, -0.6), wind=(0, 2.5, 0)),
    11: P(BASE, ik_L=0.9, u_L=-0.30, hips_loc=(0.0, -0.045, -0.065), hips=(6, 14, 0), spine=(5, 9, 0), chest=(9, 24, -3),
          head=(-2, -16, 0), grip=(0.08, -0.28, 1.12), staff=(0.9, -0.35, 0.0), pole_R=(-0.3, 0.6, -0.6), wind=(0, 1.2, 0)),
    13: P(BASE, ik_L=0.0, hips_loc=(0.0, -0.02, -0.04), hips=(4, 6, 0), chest=(2, 8, -1)),
    15: BASE,
}, False, settle=0.7, snap=1.9)

# --- heavy and utility --------------------------------------------------------------
build_clip("Heavy", 30, {
    0: BASE,
    6: P(BASE, ik_L=1, u_L=-0.26, hips_loc=(0, 0.03, -0.08), hips=(-2, 0, 0), chest=(-6, 0, 0), head=(-2, 0, 0),
         grip=(-0.12, -0.25, 1.18), staff=(0, -0.1, 1.0), pole_R=(-0.6, 0.4, -0.6), tremble=0.3),
    12: P(BASE, ik_L=1, u_L=-0.26, hips_loc=(0, 0.03, -0.085), hips=(-2, 0, 0), chest=(-7, 0, 0), head=(-3, 0, 0),
          grip=(-0.10, -0.22, 1.20), staff=(0, 0.05, 1.0), pole_R=(-0.6, 0.4, -0.6), tremble=1.0, wind=(0, 0, 1.5)),
    15: P(BASE, ik_L=1, u_L=-0.26, hips_loc=(0, 0.045, -0.09), hips=(-4, 0, 0), chest=(-9, 0, 0), head=(-4, 0, 0),
          grip=(-0.12, -0.10, 1.24), staff=(0, 0.35, 0.94), pole_R=(-0.6, 0.4, -0.6), tremble=0.6),
    18: P(BASE, ik_L=1, u_L=-0.26, hips_loc=(0, -0.06, -0.10), hips=(8, 0, 0), spine=(4, 0, 0), chest=(14, -4, 0), head=(-8, 2, 0),
          grip=(-0.08, -0.50, 1.20), staff=(0.0, -1.0, 0.12), pole_R=(-0.6, 0.4, -0.6), wind=(0, 6, 0)),
    21: P(BASE, ik_L=1, u_L=-0.26, hips_loc=(0, -0.03, -0.08), hips=(5, 0, 0), chest=(4, -2, 0), head=(-4, 0, 0),
          grip=(-0.08, -0.42, 1.24), staff=(0.0, -0.9, 0.42), pole_R=(-0.6, 0.4, -0.6), wind=(0, 3, 0)),
    25: P(BASE, ik_L=0.2, hips_loc=(0, -0.01, -0.05), hips=(4, 0, 0), chest=(0, 0, 0),
          grip=(-0.2, -0.28, 1.12), staff=(-0.03, -0.3, 1.0)),
    30: BASE,
}, False, extra=tremble_fx, settle=0.75, snap=1.9)

build_clip("DodgeRoll", 12, {
    0: BASE,
    2: P(BASE, hips_loc=(0, 0.02, -0.07), hips=(0, 0, 0), chest=(-4, 0, 0), arm_L=(-10, -28, 0), elbow_L=30,
         staff=(-0.08, 0.45, 0.88), wind=(0, 3, 0)),
    4: P(BASE, hips_loc=(0, -0.06, -0.22), hips=(28, 0, 0), spine=(10, 0, 0), spine2=(6, 0, 0), chest=(2, 0, 0),
         neck=(-10, 0, 0), head=(-18, 0, 0), foot_L=foot("L", -0.30, 10, z=0.15), foot_R=foot("R", 0.42, 58, z=0.30),
         toe_R=-10, arm_L=(-55, -5, 0), elbow_L=25, hand_L=(-10, 0, 0), fingers_L=(-0.3, 0),
         grip=(-0.27, 0.14, 0.98), staff=(-0.12, 0.95, 0.05), pole_R=(-0.6, 0.5, -0.3), wind=(0, 14, 1.5)),
    7: P(BASE, hips_loc=(0, -0.05, -0.20), hips=(26, 0, 0), spine=(9, 0, 0), spine2=(5, 0, 0), chest=(2, 0, 0),
         neck=(-9, 0, 0), head=(-16, 0, 0), foot_L=foot("L", -0.28, 6, z=0.14), foot_R=foot("R", 0.40, 52, z=0.27),
         toe_R=-8, arm_L=(-52, -6, 0), elbow_L=28, hand_L=(-8, 0, 0), fingers_L=(-0.25, 0),
         grip=(-0.27, 0.13, 0.99), staff=(-0.12, 0.93, 0.12), pole_R=(-0.6, 0.5, -0.3), wind=(0, 12, 1.0)),
    9: P(BASE, hips_loc=(0, -0.02, -0.08), hips=(8, 0, 0), spine=(3, 0, 0), foot_R=foot("R", 0.10, 30, z=0.13),
         arm_L=(-15, -26, 0), elbow_L=20, grip=(-0.28, -0.08, 1.04), staff=(-0.06, 0.2, 1.0), wind=(0, 5, 0)),
    12: BASE,
}, False, settle=0.75, snap=1.9)

WARD = P(BASE, hips_loc=(0.0, 0.012, -0.06), hips=(3, 4, 0), spine=(2, 2, 0), chest=(4, 6, 0), head=(-6, -8, 0),
         arm_L=(62, -30, 0), elbow_L=55, hand_L=(-55, 0, 0), fingers_L=(-0.7, -0.2), spread_L=10, clav_L=(6, 2),
         grip=(-0.27, -0.27, 1.08), staff=(-0.07, -0.05, 1.0), pole_R=(-0.7, 0.4, -0.5), wind=(0, 0, 0.6))
build_clip("Guard", 15, {0: BASE, 5: WARD, 15: P(WARD, chest=(5, 6, 0), arm_L=(63, -30, 1))}, False,
           extra=breathe(30, 0.4))

build_clip("Parry", 10, {
    0: BASE,
    2: P(BASE, chest=(2, 14, 0), arm_L=(70, -12, -30), elbow_L=30, hand_L=(-60, 0, -20), fingers_L=(-0.8, -0.3),
         spread_L=12, clav_L=(8, 3), grip=(-0.27, -0.14, 1.09), staff=(-0.1, 0.05, 1.0)),
    4: P(BASE, chest=(3, -10, 0), arm_L=(75, -45, -30), elbow_L=25, hand_L=(-50, 0, 20), fingers_L=(-0.8, -0.3),
         spread_L=12, clav_L=(9, 2), grip=(-0.28, -0.18, 1.07), staff=(-0.06, -0.1, 1.0), wind=(0, 1.5, 0)),
    6: P(BASE, chest=(2, -8, 0), arm_L=(55, -40, -20), elbow_L=30, hand_L=(-35, 0, 10), fingers_L=(-0.4, -0.2),
         spread_L=8),
    10: BASE,
}, False, settle=0.6, snap=1.9)

build_clip("Cast", 24, {
    0: BASE,
    6: P(BASE, hips_loc=(0, 0.01, -0.012), chest=(-8, 0, 0), head=(-12, 0, 0), grip=(-0.22, -0.06, 1.55),
         staff=(-0.05, 0.10, 1.0), pole_R=(-0.8, 0.3, -0.3), arm_L=(28, 22, 0), elbow_L=48, hand_L=(-20, 0, 0),
         fingers_L=(-0.4, -0.2), clav_R=(2, 6), wind=(0, 0, 1.5)),
    11: P(BASE, hips_loc=(0, 0.012, -0.01), chest=(-10, 0, 0), head=(-14, 0, 0), grip=(-0.21, -0.04, 1.60),
          staff=(0.0, 0.15, 1.0), pole_R=(-0.8, 0.3, -0.3), arm_L=(55, 48, 0), elbow_L=32, hand_L=(-35, 0, 0),
          fingers_L=(-0.6, -0.3), spread_L=10, clav_R=(2, 8), clav_L=(4, 6), tremble=0.6, wind=(0, 0, 2.5)),
    14: P(BASE, hips_loc=(0, -0.05, -0.09), hips=(8, 0, 0), spine=(4, 0, 0), chest=(16, 0, 0), head=(-6, 0, 0),
          grip=(-0.12, -0.45, 1.25), staff=(0.0, -0.95, -0.25), pole_R=(-0.6, 0.4, -0.5), arm_L=(30, -20, 0),
          elbow_L=30, fingers_L=(0.2, 0.1), wind=(0, 5, 0)),
    17: P(BASE, hips_loc=(0, -0.05, -0.09), hips=(8, 0, 0), spine=(4, 0, 0), chest=(15, 0, 0), head=(-6, 0, 0),
          grip=(-0.12, -0.45, 1.20), staff=(0.0, -0.9, -0.35), pole_R=(-0.6, 0.4, -0.5), arm_L=(28, -22, 0),
          elbow_L=32, fingers_L=(0.2, 0.1), wind=(0, 2.5, 0)),
    24: BASE,
}, False, extra=tremble_fx, settle=0.72, snap=1.9)

build_clip("Heal", 27, {
    0: BASE,
    8: P(BASE, arm_L=(35, -20, 30), elbow_L=115, hand_L=(10, 0, 0), fingers_L=(0.2, 0.1), head=(8, 0, 0), neck=(8, 0, 0)),
    16: P(BASE, arm_L=(100, 10, -20), elbow_L=30, hand_L=(-40, 0, 0), fingers_L=(-0.5, -0.3), spread_L=10,
          head=(-14, 0, 0), chest=(-5, 0, 0), clav_L=(4, 8), wind=(0, 0, 1.5)),
    20: P(BASE, arm_L=(102, 12, -20), elbow_L=28, hand_L=(-42, 0, 0), fingers_L=(-0.55, -0.3), spread_L=10,
          head=(-15, 0, 0), chest=(-5.5, 0, 0), clav_L=(4, 8), wind=(0, 0, 1.2)),
    27: BASE,
}, False, settle=0.7)

build_clip("HitReact", 12, {
    0: BASE,
    2: P(BASE, chest=(-16, -6, 3), spine=(-6, 0, 0), head=(-18, 8, 0), hips_loc=(0, 0.05, -0.04), hips=(-6, 0, 0),
         arm_L=(20, 10, 0), elbow_L=50, grip=(-0.32, -0.05, 1.12), staff=(-0.25, 0.15, 1.0), wind=(0, -3, 0)),
    5: P(BASE, chest=(6, 2, 0), spine=(2, 0, 0), head=(2, 2, 0), hips_loc=(0, 0.02, -0.05), hips=(4, 0, 0),
         arm_L=(10, -20, 0), elbow_L=30, grip=(-0.30, -0.12, 1.08), staff=(-0.1, -0.05, 1.0)),
    12: BASE,
}, False, settle=0.6, snap=1.9)

build_clip("Death", 45, {
    0: BASE,
    4: P(BASE, chest=(-18, -8, 4), head=(-20, 10, 0), hips_loc=(0, 0.06, -0.04), arm_L=(30, 20, 0), elbow_L=30),
    12: P(BASE, hips_loc=(0.02, 0.0, -0.40), hips=(18, 0, 6), spine=(15, 0, 0), chest=(10, 0, 0), head=(20, 0, 0),
          arm_L=(-5, -25, 0), elbow_L=10, grip=(-0.35, -0.10, 1.05), staff=(-0.5, -0.2, 0.85)),
    22: P(BASE, hips_loc=(0.10, 0.22, -0.78), hips=(-80, 0, 25), spine=(5, 0, 0), chest=(5, 0, 5), neck=(-10, 0, 0),
          head=(-15, 30, 0), foot_L=foot("L", -0.55, -75, z=0.08, x=0.18, yaw=15),
          foot_R=foot("R", -0.62, -70, z=0.08, x=-0.10, yaw=-15), arm_L=(-20, 50, 0), elbow_L=15,
          grip=(-0.45, -0.10, 1.25), staff=(-0.3, -0.15, 1.0), fingers_L=(0.3, 0.2)),
    28: P(BASE, hips_loc=(0.10, 0.24, -0.785), hips=(-84, 0, 26), spine=(4, 0, 0), chest=(4, 0, 5), neck=(-10, 0, 0),
          head=(-16, 34, 0), foot_L=foot("L", -0.56, -78, z=0.08, x=0.18, yaw=15),
          foot_R=foot("R", -0.63, -72, z=0.08, x=-0.10, yaw=-15), arm_L=(-22, 55, 0), elbow_L=12,
          grip=(-0.46, -0.10, 1.25), staff=(-0.3, -0.15, 1.0), fingers_L=(0.35, 0.2)),
    45: P(BASE, hips_loc=(0.10, 0.24, -0.785), hips=(-84, 0, 26), spine=(4, 0, 0), chest=(4, 0, 5), neck=(-10, 0, 0),
          head=(-16, 34, 0), foot_L=foot("L", -0.56, -78, z=0.08, x=0.18, yaw=15),
          foot_R=foot("R", -0.63, -72, z=0.08, x=-0.10, yaw=-15), arm_L=(-22, 55, 0), elbow_L=12,
          grip=(-0.46, -0.10, 1.25), staff=(-0.3, -0.15, 1.0), fingers_L=(0.35, 0.2)),
}, False)

CHANNEL = P(BASE, grip=(-0.22, -0.10, 1.42), staff=(-0.04, 0.02, 1.0), pole_R=(-0.8, 0.3, -0.4),
            arm_L=(40, -12, 0), elbow_L=70, hand_L=(-25, 60, 0), fingers_L=(0.45, 0.3), spread_L=12,
            hips_loc=(0, 0.02, -0.06), chest=(-4, 4, 0), head=(-6, -2, 0), clav_R=(2, 6), tremble=0.5,
            wind=(0, 0, 2.2))
build_clip("Channel", 48, {
    0: CHANNEL,
    24: P(CHANNEL, hips_loc=(0.012, 0.02, -0.065), chest=(-5, 2, 1), arm_L=(44, -8, 0), elbow_L=74,
          grip=(-0.22, -0.10, 1.44)),
}, True, extra=combine(breathe(24, 0.8), tremble_fx))

build_clip("Miracle_Release", 18, {
    0: CHANNEL,
    3: P(CHANNEL, hips_loc=(0, 0.04, -0.10), chest=(-10, 6, 0), grip=(-0.22, 0.02, 1.48), staff=(0, 0.35, 0.94),
         arm_L=(20, -20, 0), elbow_L=100, fingers_L=(0.8, 0.5), tremble=1.0, wind=(0, 0, 3)),
    5: P(CHANNEL, grip=(-0.12, -0.48, 1.30), staff=(0, -1.0, 0.45), chest=(16, -4, 0), hips=(8, 0, 0), spine=(4, 0, 0),
         hips_loc=(0, -0.05, -0.07), arm_L=(88, -36, -15), elbow_L=0, hand_L=(-70, 0, 0), fingers_L=(-0.9, -0.3),
         spread_L=12, head=(-4, 0, 0), tremble=0.0, wind=(0, 9, 2)),
    8: P(BASE, hips_loc=(0, 0.03, -0.06), chest=(4, -2, 0), staff=(0, -0.85, 0.55), grip=(-0.14, -0.42, 1.30),
         arm_L=(70, -34, -12), elbow_L=10, hand_L=(-50, 0, 0), fingers_L=(-0.6, -0.2), wind=(0, 4, 1)),
    12: P(BASE, hips_loc=(0, 0.0, -0.04), chest=(0, 0, 0), staff=(-0.03, -0.3, 1.0), grip=(-0.24, -0.25, 1.12),
          arm_L=(25, -28, 0), elbow_L=20),
    18: BASE,
}, False, extra=tremble_fx, settle=0.7, snap=1.9)

print("CLIPS", ", ".join("%s %.2fs%s" % (n, d, " loop" if lp else "") for n, d, lp in CLIP_REPORT))


# =================================================================================
# EXPORT + PREVIEW
# =================================================================================
def render_preview(path, clips=(("Idle", 30), ("Cast", 11), ("Attack_Light_3", 9), ("Run", 5))):
    """Software-rendered contact sheet of a few poses (front / 3-4 / side)."""
    ad = rig.animation_data
    for tr in ad.nla_tracks:
        tr.mute = True
    keyad = lids.data.shape_keys.animation_data
    rows = []
    for clip, frame in clips:
        act = bpy.data.actions[clip]
        ad.action = act
        ad.action_slot = act.slots[0]
        bpy.context.scene.frame_set(frame)
        data = bh.scene_render_data(MESHES)
        rows.append(bh.software_render(data, [0, 40, 90], size=(360, 520), center=(0, 0, 0.95), extent=2.15))
        ad.action = None
    for tr in ad.nla_tracks:
        tr.mute = False
    img = np.concatenate([np.concatenate(rows[:2], axis=1), np.concatenate(rows[2:], axis=1)], axis=0)
    bh.write_png(path, img)
    print("PREVIEW", path)


def add_uvs():
    """Simple box-projected UVs so importers can build tangents (materials are flat colours)."""
    for ob in MESHES:
        me = ob.data
        if me.uv_layers:
            continue
        uv = me.uv_layers.new(name="UVMap")
        co = np.empty(len(me.vertices) * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        li = np.empty(len(me.loops), dtype=np.int64)
        me.loops.foreach_get("vertex_index", li)
        p = co[li]
        n = np.empty(len(me.loops) * 3)
        me.loops.foreach_get("normal", n) if hasattr(me.loops[0], "normal") else None
        n = n.reshape(-1, 3)
        ax = np.argmax(np.abs(n), axis=1)
        u = np.where(ax == 0, p[:, 1], p[:, 0])
        v = np.where(ax == 2, p[:, 1], p[:, 2])
        uv.data.foreach_set("uv", np.stack([u, v], 1).ravel())


add_uvs()
if "--no-export" not in RAW:
    bh.export_glb(OUT, BLEND)
if PREVIEW and "--debug-shape" not in RAW:
    render_preview(PREVIEW)

if "--debug-shape" in RAW:
    img = bh.software_render(bh.scene_render_data([o for o in bpy.data.objects if o.type == "MESH"]),
                             [0, 35, 90, 180], size=(420, 720))
    if '--legs' in RAW:
        rows = []
        for mode in (("POSE",) if os.environ.get("KAI_CLIP") else ("REST", "POSE")):
            rig.data.pose_position = mode
            ad = rig.animation_data
            for tr in ad.nla_tracks:
                tr.mute = True
            ad.action = bpy.data.actions[os.environ.get("KAI_CLIP", "Idle")]
            ad.action_slot = ad.action.slots[0]
            bpy.context.scene.frame_set(int(os.environ.get("KAI_FRAME", "6")))
            rows.append(bh.software_render(bh.scene_render_data(MESHES), [0, 35, 90, 200], size=(400, 400), center=(0, 0, 0.6), extent=1.1))
        img = np.concatenate(rows, axis=0)
    if '--head' in RAW:
        img = bh.software_render(bh.scene_render_data([head, eyes, face, hair]), [0, 30, 90], size=(500, 500), center=(0, 0, 1.66), extent=0.3)
    if '--hands' in RAW:
        c = J['wristR'] + ARM_DIR['R'] * 0.06
        img = np.concatenate([bh.software_render(bh.scene_render_data([hands[k]]), [0, 90, 200], size=(400, 400), center=tuple(J['wrist' + k] + ARM_DIR[k] * 0.06), extent=0.22) for k in 'LR'], axis=0)
    bh.write_png("/tmp/kaishots/shape.png", img)
    raise SystemExit
