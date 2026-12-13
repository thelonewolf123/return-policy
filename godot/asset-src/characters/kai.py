"""Kai, Return Policy's original summoned fantasy swordsman.

Silhouette brief: blue-black swept hair, a cream inner tunic under an open
teal travel coat, bronze fittings, slate trousers, brown boots and an
overlong plain sword. The design is original to this project; no existing
character mesh, costume, or animation is reproduced.

    blender -b -P asset-src/characters/kai.py -- [out.glb] [preview.png]
Run from godot/. Front is Blender -Y (Godot +Z), feet at Z=0, metres.

Required clips: Idle, Walk, Run, Attack_Light_1, Attack_Light_2,
Attack_Light_3, Heavy, DodgeRoll, Guard, Parry, Cast, Heal, HitReact, Death.
Facial morphs: Blink and Annoyed on the eye/mouth parts.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import bpy  # noqa: E402
import blender_helpers as bh  # noqa: E402
from mathutils import Vector  # noqa: E402

RAW = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
positional = [a for a in RAW if not a.startswith("--")]
OUT = os.path.abspath(positional[0]) if positional else os.path.join(
    HERE, "..", "..", "assets", "models", "characters", "kai.glb")
PREVIEW = os.path.abspath(positional[1]) if len(positional) > 1 else None
BLEND = os.path.join(HERE, "..", "blend", "characters", "kai.blend")

bh.reset()
parts = []
m = {
    "Skin": bh.material("Skin", "#eab18d", 0.62),
    "Hair": bh.material("Hair", "#26313a", 0.72),
    "Coat": bh.material("Coat", "#2f5f68", 0.82),
    "CoatDark": bh.material("CoatDark", "#234952", 0.86),
    "Cream": bh.material("Cream", "#eadfc2", 0.86),
    "Trim": bh.material("BronzeTrim", "#b98b4a", 0.42, 0.72),
    "Leather": bh.material("Leather", "#6b4429", 0.8),
    "Boot": bh.material("Boot", "#4a3122", 0.84),
    "Trousers": bh.material("Trousers", "#334155", 0.88),
    "Metal": bh.material("SwordSteel", "#b9c6cf", 0.34, 0.82),
    "Dark": bh.material("Dark", "#17191c", 0.68),
    "EyeWhite": bh.material("EyeWhite", "#f7f2e7", 0.35),
    "Iris": bh.material("Iris", "#2f7284", 0.32),
    "Pupil": bh.material("Pupil", "#10151a", 0.28),
    "Mouth": bh.material("Mouth", "#7a4038", 0.65),
}


def add(obj):
    parts.append(obj)
    return obj


def ellipsoid_rot(name, center, radii, mat, bone, rotation=(0, 0, 0), seg=22, rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1, location=center)
    obj = bpy.context.active_object
    obj.scale = radii
    obj.rotation_euler = tuple(math.radians(v) for v in rotation)
    return add(bh.finish(obj, name, mat, bone, True))


def joint(name, center, radius, mat, bone):
    return add(bh.ellipsoid(name, center, (radius, radius, radius), mat, bone=bone, segments=14, rings=10))


def blink_key(obj):
    basis = obj.shape_key_add(name="Basis")
    blink = obj.shape_key_add(name="Blink")
    verts = [v.co.copy() for v in obj.data.vertices]
    center = sum(verts, Vector((0, 0, 0))) / max(len(verts), 1)
    for i, vertex in enumerate(verts):
        blink.data[i].co = Vector((vertex.x, center.y + (vertex.y - center.y) * 0.35,
                                   center.z + (vertex.z - center.z) * 0.12))
    basis.value = 0.0
    blink.value = 0.0
    return obj


# --- anatomy and clothes -------------------------------------------------------
# Head and face. Hair is deliberately asymmetric: swept to screen-left at rest.
add(bh.ellipsoid("Neck", (0, 0, 1.435), (0.046, 0.047, 0.075), m["Skin"], bone="neck"))
add(bh.ellipsoid("Head", (0, -0.004, 1.565), (0.104, 0.096, 0.126), m["Skin"], bone="head", segments=28, rings=20))
add(bh.ellipsoid("Jaw", (0, -0.018, 1.495), (0.081, 0.075, 0.071), m["Skin"], bone="head", segments=22, rings=16))
for side, x in (("L", 0.102), ("R", -0.102)):
    add(bh.ellipsoid("Ear_" + side, (x, 0.002, 1.565), (0.018, 0.026, 0.037), m["Skin"], bone="head"))

eye_parts = []
for side, x in (("L", 0.040), ("R", -0.040)):
    white = add(bh.ellipsoid("EyeWhite_" + side, (x, -0.098, 1.576), (0.020, 0.007, 0.027), m["EyeWhite"], bone="head", segments=16, rings=12))
    iris = add(bh.ellipsoid("Iris_" + side, (x, -0.104, 1.576), (0.012, 0.005, 0.017), m["Iris"], bone="head", segments=16, rings=12))
    pupil = add(bh.ellipsoid("Pupil_" + side, (x, -0.108, 1.577), (0.0065, 0.004, 0.010), m["Pupil"], bone="head", segments=12, rings=8))
    eye_parts += [white, iris, pupil]
    add(bh.ellipsoid("EyeShine_" + side, (x - 0.004, -0.112, 1.585), (0.0035, 0.002, 0.0035), m["EyeWhite"], bone="head", segments=8, rings=6))
    add(bh.box("Brow_" + side, (x, -0.100, 1.622), (0.047, 0.009, 0.009), m["Hair"], bevel=0.002, bone="head", rotation=(0, 0, -8 if side == "L" else 8)))
for obj in eye_parts:
    blink_key(obj)

add(bh.limb("Nose", (0, -0.087, 1.560), (0, -0.108, 1.528), 0.012, 0.006, m["Skin"], "head", segments=10))
mouth = add(bh.box("Mouth", (0.004, -0.098, 1.490), (0.036, 0.007, 0.007), m["Mouth"], bevel=0.002, bone="head", rotation=(0, 0, -4)))
mouth.shape_key_add(name="Basis")
annoyed = mouth.shape_key_add(name="Annoyed")
for i, v in enumerate(mouth.data.vertices):
    annoyed.data[i].co = Vector((v.co.x * 1.18, v.co.y, v.co.z - 0.004))

# Hair cap, fringe, back mass and two side locks. The cap sits high and back
# so the anime face, brows and eyes remain readable from gameplay distance.
add(ellipsoid_rot("HairCap", (0, 0.038, 1.678), (0.112, 0.098, 0.096), m["Hair"], "head", rotation=(-5, 0, -7), seg=26, rings=18))
add(ellipsoid_rot("HairFringe", (-0.018, -0.060, 1.690), (0.090, 0.026, 0.052), m["Hair"], "head", rotation=(10, 0, -14), seg=20, rings=14))
for i, (x, y, z, rx, ry, rz, sx, sy, sz) in enumerate([
        (-0.082, -0.075, 1.685, 35, 0, -30, 0.022, 0.050, 0.070),
        (-0.028, -0.085, 1.692, 42, 0, -8, 0.021, 0.054, 0.076),
        (0.030, -0.082, 1.698, 38, 0, 12, 0.020, 0.050, 0.072),
        (0.082, -0.066, 1.682, 28, 0, 32, 0.021, 0.046, 0.066)]):
    add(ellipsoid_rot("HairSpike_%d" % i, (x, y, z), (sx, sy, sz), m["Hair"], "head", rotation=(rx, ry, rz), seg=14, rings=10))
for side, x in (("L", 0.104), ("R", -0.104)):
    add(ellipsoid_rot("HairLock_" + side, (x, 0.010, 1.600), (0.024, 0.040, 0.072), m["Hair"], "head", rotation=(4, 0, 8 if side == "L" else -8), seg=16, rings=12))
add(ellipsoid_rot("HairBack", (0, 0.082, 1.575), (0.102, 0.042, 0.105), m["Hair"], "head", rotation=(12, 0, 0), seg=20, rings=14))

# Torso, open coat and travel fittings.
add(bh.ellipsoid("Pelvis", (0, 0, 0.970), (0.147, 0.104, 0.104), m["Trousers"], bone="hips"))
add(bh.ellipsoid("Abdomen", (0, -0.004, 1.160), (0.152, 0.103, 0.165), m["Cream"], bone="spine"))
add(bh.ellipsoid("Chest", (0, 0.002, 1.320), (0.176, 0.114, 0.160), m["Coat"], bone="chest"))
add(bh.box("ChestPlacket", (0, -0.114, 1.255), (0.076, 0.024, 0.390), m["Cream"], bevel=0.008, bone="chest"))
add(bh.box("Collar", (0, -0.002, 1.435), (0.190, 0.135, 0.062), m["Cream"], bevel=0.018, bone="chest"))
add(bh.cylinder("CollarBand", (0, 0, 1.448), 0.072, 0.055, m["CoatDark"], "chest", segments=18))
for side, sx in (("L", 1), ("R", -1)):
    add(bh.box("CoatFront_" + side, (0.128 * sx, -0.112, 1.070), (0.095, 0.024, 0.300), m["Coat"], bevel=0.010, bone="hips", rotation=(-5, 0, 3 * sx)))
    add(bh.box("CoatTail_" + side, (0.128 * sx, 0.112, 1.060), (0.100, 0.024, 0.320), m["CoatDark"], bevel=0.010, bone="hips", rotation=(9, 0, 4 * sx)))
    add(bh.box("CoatTrim_" + side, (0.128 * sx, -0.128, 0.935), (0.095, 0.010, 0.020), m["Trim"], bevel=0.003, bone="hips", rotation=(-5, 0, 3 * sx)))
add(bh.box("Belt", (0, 0, 1.028), (0.300, 0.212, 0.076), m["Leather"], bevel=0.014, bone="hips"))
add(bh.box("Buckle", (0, -0.111, 1.028), (0.072, 0.018, 0.047), m["Trim"], bevel=0.004, bone="hips"))
add(bh.box("DiagonalStrap", (0, -0.119, 1.265), (0.036, 0.018, 0.410), m["Leather"], bevel=0.005, bone="chest", rotation=(0, 24, 0)))
add(bh.box("Pouch", (0.176, -0.082, 1.125), (0.112, 0.062, 0.135), m["Leather"], bevel=0.012, bone="spine", rotation=(0, 0, -4)))
add(bh.box("PouchFlap", (0.176, -0.117, 1.175), (0.112, 0.014, 0.045), m["Boot"], bevel=0.004, bone="spine", rotation=(0, 0, -4)))

# Arms, sleeves, cuffs and hands.
for side, sx in (("L", 1), ("R", -1)):
    shoulder = (0.185 * sx, 0, 1.380)
    elbow = (0.215 * sx, -0.004, 1.120)
    wrist = (0.235 * sx, -0.018, 0.885)
    hand = (0.242 * sx, -0.030, 0.765)
    add(bh.ellipsoid("ShoulderPad_" + side, (0.196 * sx, 0, 1.388), (0.068, 0.068, 0.056), m["Coat"], bone="upper_arm_" + side))
    add(bh.limb("UpperArm_" + side, shoulder, elbow, 0.064, 0.052, m["Coat"], "upper_arm_" + side))
    add(joint("Elbow_" + side, elbow, 0.052, m["CoatDark"], "forearm_" + side))
    add(bh.limb("Forearm_" + side, elbow, wrist, 0.053, 0.041, m["CoatDark"], "forearm_" + side))
    add(bh.cylinder("Cuff_" + side, (0.234 * sx, -0.016, 0.912), 0.046, 0.070, m["Trim"], "forearm_" + side, segments=14, rotation=(4, 0, 3 * sx)))
    add(bh.ellipsoid("Hand_" + side, hand, (0.038, 0.034, 0.068), m["Skin"], bone="hand_" + side))
    add(ellipsoid_rot("Thumb_" + side, (0.238 * sx - 0.028 * sx, -0.052, 0.790), (0.018, 0.020, 0.047), m["Skin"], "hand_" + side, rotation=(18, 0, 28 * sx), seg=12, rings=8))
    for finger in range(3):
        fx = (0.222 + finger * 0.018) * sx
        add(bh.limb("Finger_%s_%d" % (side, finger), (fx, -0.034, 0.725), (fx + 0.002 * sx, -0.042, 0.660), 0.0085, 0.007, m["Skin"], "hand_" + side, segments=8))

# Legs, knees, boots and feet. Trousers cover the shin to mid-calf; the
# shorter brown boot below reads as travel gear without stilt proportions.
for side, sx in (("L", 1), ("R", -1)):
    hip = (0.092 * sx, 0, 0.940)
    knee = (0.100 * sx, -0.006, 0.500)
    mid_shin = (0.100 * sx, -0.008, 0.285)
    ankle = (0.100 * sx, -0.010, 0.125)
    add(bh.limb("Thigh_" + side, hip, knee, 0.084, 0.062, m["Trousers"], "thigh_" + side))
    add(joint("Knee_" + side, knee, 0.062, m["Trousers"], "shin_" + side))
    add(bh.limb("Shin_" + side, knee, mid_shin, 0.060, 0.052, m["Trousers"], "shin_" + side))
    add(bh.limb("BootShin_" + side, mid_shin, ankle, 0.055, 0.044, m["Boot"], "shin_" + side))
    add(bh.cylinder("BootCuff_" + side, (0.100 * sx, -0.008, 0.205), 0.058, 0.070, m["Leather"], "shin_" + side, segments=14))
    add(bh.box("Boot_" + side, (0.100 * sx, -0.055, 0.070), (0.108, 0.265, 0.105), m["Boot"], bevel=0.018, bone="foot_" + side))
    add(bh.box("Sole_" + side, (0.100 * sx, -0.055, 0.018), (0.112, 0.278, 0.032), m["Dark"], bevel=0.008, bone="foot_" + side))
    add(bh.box("ToeCap_" + side, (0.100 * sx, -0.172, 0.078), (0.104, 0.038, 0.078), m["Leather"], bevel=0.012, bone="foot_" + side))

# The plain, slightly overlong summoned sword, rigid to the right hand.
grip_a, guard_p, blade_p, tip_p = Vector((-0.242, -0.030, 0.760)), Vector((-0.242, -0.170, 0.725)), Vector((-0.242, -0.430, 0.650)), Vector((-0.242, -0.735, 0.565))
add(bh.limb("SwordGrip", tuple(grip_a), tuple(guard_p), 0.020, 0.020, m["Boot"], "hand_R", segments=10))
add(bh.box("SwordGuard", tuple(guard_p), (0.190, 0.028, 0.028), m["Trim"], bevel=0.006, bone="hand_R"))
add(bh.limb("SwordBlade", tuple(guard_p.lerp(blade_p, 0.08)), tuple(tip_p), 0.032, 0.003, m["Metal"], "hand_R", segments=4))
add(bh.ellipsoid("SwordPommel", tuple(grip_a + Vector((0, 0.025, 0.040))), (0.026, 0.026, 0.026), m["Trim"], bone="hand_R", segments=12, rings=8))

# --- rig ----------------------------------------------------------------------
bones = [
    ("root", (0, 0, 0), (0, 0, 0.28), None),
    ("hips", (0, 0, 0.88), (0, 0, 1.02), "root"),
    ("spine", (0, 0, 1.02), (0, 0, 1.17), "hips"),
    ("chest", (0, 0, 1.17), (0, 0, 1.39), "spine"),
    ("neck", (0, 0, 1.39), (0, 0, 1.48), "chest"),
    ("head", (0, -0.004, 1.48), (0, -0.010, 1.66), "neck"),
]
for side, sx in (("L", 1), ("R", -1)):
    bones += [
        ("upper_arm_" + side, (0.185 * sx, 0, 1.385), (0.215 * sx, -0.004, 1.120), "chest"),
        ("forearm_" + side, (0.215 * sx, -0.004, 1.120), (0.235 * sx, -0.018, 0.885), "upper_arm_" + side),
        ("hand_" + side, (0.235 * sx, -0.018, 0.885), (0.242 * sx, -0.030, 0.735), "forearm_" + side),
        ("thigh_" + side, (0.092 * sx, 0, 0.940), (0.100 * sx, -0.006, 0.500), "hips"),
        ("shin_" + side, (0.100 * sx, -0.006, 0.500), (0.100 * sx, -0.010, 0.125), "thigh_" + side),
        ("foot_" + side, (0.100 * sx, -0.010, 0.125), (0.100 * sx, -0.170, 0.040), "shin_" + side),
    ]
arm_data = bpy.data.armatures.new("KaiArmature")
rig = bpy.data.objects.new("KaiArmature", arm_data)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, head, tail, parent in bones:
    bone = arm_data.edit_bones.new(name)
    bone.head, bone.tail, bone.roll = head, tail, 0.0
    if parent:
        bone.parent = arm_data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
for bone in rig.pose.bones:
    bone.rotation_mode = "XYZ"
bh.bind_many(parts, rig)

REST = {
    "upper_arm_L": (0, 0, 5), "upper_arm_R": (0, 0, -5),
    "forearm_L": (-7, 0, 0), "forearm_R": (-9, 0, 0),
    "hand_L": (-4, 0, 0), "hand_R": (-10, 0, 0),
}


def pose(**overrides):
    result = dict(REST)
    result.update(overrides)
    return result


def stride(length, swing, knee, arm_swing, bob, lean):
    half, quarter = length // 2, length // 4

    def step(sign, airborne):
        return pose(
            hips={"loc": (0, bob if airborne else 0, 0), "rot": (0, 4 * sign, 0)},
            chest=(4 + lean, -6 * sign, 0), head=(-3, 5 * sign, 0),
            thigh_L=(-swing * sign, 0, 0), thigh_R=(swing * sign, 0, 0),
            shin_L=(knee if sign < 0 else 5, 0, 0), shin_R=(knee if sign > 0 else 5, 0, 0),
            foot_L=(-9 if sign < 0 else 0, 0, 0), foot_R=(-9 if sign > 0 else 0, 0, 0),
            upper_arm_L=(arm_swing * sign, 0, 4), upper_arm_R=(-arm_swing * sign, 0, -4),
            forearm_L=(-18 - max(0, arm_swing * sign) * 0.35, 0, 0),
            forearm_R=(-18 - max(0, -arm_swing * sign) * 0.35, 0, 0),
            hand_L=(-10, 0, 0), hand_R=(-22 if sign < 0 else -12, 0, 0),
        )

    return {0: step(1, False), quarter: step(0.02, True), half: step(-1, False), half + quarter: step(-0.02, True)}


bh.action(rig, "Idle", {
    0: pose(),
    20: pose(chest=(2, 0, 0), head=(1, 6, 0), hips={"loc": (0, 0.007, 0)},
             upper_arm_L=(2, 0, 7), upper_arm_R=(3, 0, -7), forearm_L=(-11, 0, 0), forearm_R=(-12, 0, 0)),
    40: pose(chest=(1, 0, 0), head=(0, -3, 0), hips={"loc": (0, 0.003, 0)}),
}, 60, morphs={0: {o: {"Blink": 0} for o in eye_parts}, 24: {o: {"Blink": 0} for o in eye_parts},
               27: {o: {"Blink": 1} for o in eye_parts}, 30: {o: {"Blink": 0} for o in eye_parts},
               52: {o: {"Blink": 0} for o in eye_parts}})

bh.action(rig, "Walk", stride(24, 25, 34, 20, 0.020, 4), 24)
bh.action(rig, "Run", stride(16, 42, 68, 38, 0.045, 12), 16)

bh.action(rig, "Attack_Light_1", {
    0: pose(chest=(5, -12, 0), upper_arm_R=(18, 0, -28), forearm_R=(-48, 0, 0)),
    3: pose(chest=(10, -28, 0), hips={"rot": (0, -10, 0)}, upper_arm_R=(-38, 0, -72), forearm_R=(-72, 0, 0), upper_arm_L=(18, 0, 14)),
    5: pose(chest=(22, 30, 0), hips={"rot": (0, 14, 0)}, head=(8, -12, 0), upper_arm_R=(-132, 0, 28), forearm_R=(-18, 0, 0), hand_R=(-18, 0, 0), upper_arm_L=(-28, 0, 22), thigh_L=(-18, 0, 0), thigh_R=(13, 0, 0)),
    8: pose(),
}, 8, loop=False)

bh.action(rig, "Attack_Light_2", {
    0: pose(chest=(6, 14, 0), upper_arm_R=(-28, 0, 42), forearm_R=(-55, 0, 0)),
    3: pose(chest=(12, 34, 0), hips={"rot": (0, 12, 0)}, upper_arm_R=(-72, 0, 68), forearm_R=(-30, 0, 0), upper_arm_L=(10, 0, 12)),
    5: pose(chest=(20, -30, 0), hips={"rot": (0, -14, 0)}, head=(8, 14, 0), upper_arm_R=(-138, 0, -44), forearm_R=(-48, 0, 0), hand_R=(-20, 0, 0), upper_arm_L=(-24, 0, 18), thigh_L=(-14, 0, 0), thigh_R=(16, 0, 0)),
    8: pose(),
}, 8, loop=False)

bh.action(rig, "Attack_Light_3", {
    0: pose(hips={"loc": (0, -0.025, 0)}, chest=(18, 0, 0), head=(12, 0, 0), upper_arm_R=(-145, 0, -18), forearm_R=(-38, 0, 0), upper_arm_L=(-80, 0, 25), forearm_L=(-35, 0, 0)),
    5: pose(hips={"loc": (0, 0.035, 3)}, chest=(38, -14, 0), head=(20, -8, 0), upper_arm_R=(-58, 0, 54), forearm_R=(-12, 0, 0), hand_R=(-24, 0, 0), upper_arm_L=(24, 0, 36), thigh_L=(-26, 0, 0), thigh_R=(22, 0, 0), shin_L=(34, 0, 0), shin_R=(10, 0, 0)),
    9: pose(chest=(16, 4, 0), upper_arm_R=(-80, 0, 22), forearm_R=(-28, 0, 0)),
    12: pose(),
}, 12, loop=False)

bh.action(rig, "Heavy", {
    0: pose(hips={"loc": (0, -0.035, 0)}, chest=(8, -18, 0), upper_arm_R=(-155, 0, -12), forearm_R=(-55, 0, 0), upper_arm_L=(-105, 0, 30), forearm_L=(-48, 0, 0)),
    7: pose(hips={"loc": (0, 0.070, 0)}, chest=(48, -22, 0), head=(24, -8, 0), upper_arm_R=(-42, 0, 72), forearm_R=(-8, 0, 0), hand_R=(-25, 0, 0), upper_arm_L=(35, 0, 42), thigh_L=(-34, 0, 0), thigh_R=(26, 0, 0), shin_L=(24, 0, 0), shin_R=(42, 0, 0)),
    12: pose(chest=(24, -6, 0), upper_arm_R=(-92, 0, 36), forearm_R=(-22, 0, 0)),
    16: pose(),
}, 16, loop=False)

# Roll around the hips (not the feet/root): the lifted hip pivot plus tucked
# limbs keeps the body off the floor through the tumble. The final key is a
# full -360 so the clip ends at rest orientation without a snap-back spin.
bh.action(rig, "DodgeRoll", {
    0: pose(hips={"loc": (0, -0.04, 0)}, chest=(18, 0, 0), head=(16, 0, 0), thigh_L=(-38, 0, 0), thigh_R=(16, 0, 0), shin_L=(42, 0, 0), shin_R=(18, 0, 0), upper_arm_L=(-34, 0, 16), upper_arm_R=(-38, 0, -16), forearm_L=(-70, 0, 0), forearm_R=(-70, 0, 0)),
    3: pose(hips={"loc": (0, 0.16, 0), "rot": (-95, 0, 0)}, chest=(44, 0, 0), head=(34, 0, 0), thigh_L=(-88, 0, 0), thigh_R=(-64, 0, 0), shin_L=(108, 0, 0), shin_R=(94, 0, 0), upper_arm_L=(-72, 0, 18), upper_arm_R=(-78, 0, -18), forearm_L=(-98, 0, 0), forearm_R=(-98, 0, 0)),
    6: pose(hips={"loc": (0, 0.24, 0), "rot": (-185, 0, 0)}, chest=(40, 0, 0), head=(30, 0, 0), thigh_L=(-78, 0, 0), thigh_R=(-86, 0, 0), shin_L=(102, 0, 0), shin_R=(108, 0, 0), upper_arm_L=(-66, 0, 16), upper_arm_R=(-70, 0, -16), forearm_L=(-92, 0, 0), forearm_R=(-92, 0, 0)),
    9: pose(hips={"loc": (0, 0.14, 0), "rot": (-275, 0, 0)}, chest=(34, 0, 0), head=(24, 0, 0), thigh_L=(-66, 0, 0), thigh_R=(-52, 0, 0), shin_L=(88, 0, 0), shin_R=(72, 0, 0), upper_arm_L=(-52, 0, 14), upper_arm_R=(-56, 0, -14), forearm_L=(-80, 0, 0), forearm_R=(-80, 0, 0)),
    12: pose(hips={"rot": (-360, 0, 0)}, chest=(10, 0, 0), thigh_L=(-20, 0, 0), thigh_R=(10, 0, 0)),
}, 12, loop=False)

guard_pose = pose(hips={"loc": (0, -0.025, 0), "rot": (0, -8, 0)}, chest=(12, -16, 0),
                  upper_arm_L=(-48, 0, 18), forearm_L=(-105, 0, 0), hand_L=(-18, 0, 0),
                  upper_arm_R=(-22, 0, -30), forearm_R=(-62, 0, 0), thigh_L=(-16, 0, 0), thigh_R=(10, 0, 0))
bh.action(rig, "Guard", {0: pose(), 4: guard_pose, 12: guard_pose}, 12, loop=False)
bh.action(rig, "Parry", {
    0: pose(chest=(4, -8, 0), upper_arm_R=(-35, 0, -30), forearm_R=(-70, 0, 0)),
    3: pose(chest=(16, -28, 0), head=(10, -10, 0), upper_arm_R=(-105, 0, -52), forearm_R=(-18, 0, 0), hand_R=(-28, 0, 0), upper_arm_L=(-30, 0, 25), forearm_L=(-52, 0, 0)),
    8: pose(chest=(10, -14, 0), upper_arm_R=(-82, 0, -38), forearm_R=(-35, 0, 0)),
    12: pose(),
}, 12, loop=False)

bh.action(rig, "Cast", {
    0: pose(chest=(6, -8, 0), upper_arm_R=(-38, 0, -28), forearm_R=(-42, 0, 0)),
    6: pose(chest=(18, -22, 0), head=(14, -8, 0), upper_arm_R=(-118, 0, -38), forearm_R=(-16, 0, 0), hand_R=(-35, 0, 0), upper_arm_L=(-72, 0, 24), forearm_L=(-28, 0, 0), thigh_L=(-18, 0, 0), thigh_R=(14, 0, 0)),
    13: pose(chest=(12, -12, 0), upper_arm_R=(-95, 0, -28), forearm_R=(-30, 0, 0), upper_arm_L=(-48, 0, 18), forearm_L=(-38, 0, 0)),
    18: pose(),
}, 18, loop=False)
bh.action(rig, "Heal", {
    0: pose(chest=(4, 0, 0), upper_arm_L=(-28, 0, 16), upper_arm_R=(-30, 0, -16), forearm_L=(-45, 0, 0), forearm_R=(-45, 0, 0)),
    6: pose(chest=(8, 0, 0), head=(10, 0, 0), upper_arm_L=(-82, 0, 28), upper_arm_R=(-84, 0, -28), forearm_L=(-24, 0, 0), forearm_R=(-24, 0, 0), hand_L=(-30, 0, 0), hand_R=(-30, 0, 0)),
    13: pose(chest=(10, 0, 0), upper_arm_L=(-94, 0, 22), upper_arm_R=(-96, 0, -22), forearm_L=(-32, 0, 0), forearm_R=(-32, 0, 0)),
    18: pose(),
}, 18, loop=False)

bh.action(rig, "HitReact", {
    0: pose(chest=(14, -16, 0), head=(12, -14, 0), upper_arm_L=(-35, 0, 35), upper_arm_R=(-42, 0, -38), forearm_L=(-28, 0, 0), forearm_R=(-24, 0, 0), thigh_L=(-12, 0, 0), thigh_R=(10, 0, 0)),
    4: pose(chest=(22, -8, 0), head=(16, -18, 0), upper_arm_L=(-18, 0, 48), upper_arm_R=(-20, 0, -52)),
    10: pose(),
}, 10, loop=False)
bh.action(rig, "Death", {
    0: pose(chest=(16, -12, 0), head=(12, -12, 0), upper_arm_L=(-28, 0, 30), upper_arm_R=(-35, 0, -34)),
    10: pose(root={"rot": (-82, 0, 8), "loc": (0, 0.02, 0)}, chest=(8, -10, 0), head=(10, -16, 0), thigh_L=(-18, 0, 8), thigh_R=(12, 0, -6), shin_L=(24, 0, 0), shin_R=(18, 0, 0), upper_arm_L=(-45, 0, 42), upper_arm_R=(-38, 0, -48), forearm_L=(-18, 0, 0), forearm_R=(-24, 0, 0)),
    28: pose(root={"rot": (-86, 0, 8), "loc": (0, 0.02, 0)}, chest=(6, -8, 0), head=(8, -14, 0), thigh_L=(-16, 0, 8), thigh_R=(10, 0, -6), shin_L=(22, 0, 0), shin_R=(16, 0, 0), upper_arm_L=(-42, 0, 40), upper_arm_R=(-35, 0, -45)),
}, 28, loop=False)


def render_preview(path):
    # Show the bind/rest pose only. Exported NLA tracks are separate clips in
    # Godot; evaluating every track at frame 0 would blend all actions.
    if rig.animation_data:
        for track in rig.animation_data.nla_tracks:
            track.mute = True
        rig.animation_data.action = None
    for bone in rig.pose.bones:
        bone.rotation_euler = (0, 0, 0)
        bone.location = (0, 0, 0)
    scene = bpy.context.scene
    scene.frame_set(0)
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 800
    scene.render.film_transparent = False
    scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.55, 0.75, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    sun_data = bpy.data.lights.new("PreviewSun", "SUN")
    sun_data.energy = 3.0
    sun = bpy.data.objects.new("PreviewSun", sun_data)
    scene.collection.objects.link(sun)
    sun.location = (2, -3, 4)
    sun.rotation_euler = (math.radians(50), 0, math.radians(35))
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.25
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    shots = []
    for i, loc in enumerate(((0, -4, 1.0), (2.6, -3.0, 1.15), (-4, 0, 1.0))):
        cam.location = loc
        direction = Vector((0, 0, 0.95)) - Vector(loc)
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        shot = "%s_%d.png" % (os.path.splitext(path)[0], i)
        scene.render.filepath = shot
        bpy.ops.render.render(write_still=True)
        shots.append(shot)
    canvas = bpy.data.images.new("KaiPreview", 1920, 800)
    pixels = [0.0] * (1920 * 800 * 4)
    for index, shot in enumerate(shots):
        image = bpy.data.images.load(shot)
        source = list(image.pixels)
        for y in range(800):
            src = y * 640 * 4
            dst = (y * 1920 + index * 640) * 4
            pixels[dst:dst + 2560] = source[src:src + 2560]
    canvas.pixels = pixels
    canvas.filepath_raw = path
    canvas.file_format = "PNG"
    canvas.save()
    print("PREVIEW", path)


bh.export(OUT, BLEND)
if PREVIEW:
    render_preview(PREVIEW)
