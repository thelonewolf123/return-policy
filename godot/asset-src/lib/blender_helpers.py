"""Small Blender-to-GLB helpers adapted from the Marrowborn asset kit.

Original game assets are authored here, not copied from another game.
Blender front is -Y (Godot +Z), feet are Z=0, and units are metres.
"""
import math
import os
import bpy

FPS = 24


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.context.scene.unit_settings.system = "METRIC"


def rgb(hex_value):
    h = hex_value.lstrip("#")
    srgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb)


def material(name, hex_value, roughness=0.78, metallic=0.0, emission=None, strength=1.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb(hex_value), 1.0)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = mat.diffuse_color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*rgb(emission), 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def select(obj):
    for item in bpy.context.selected_objects:
        item.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def finish(obj, name, mat=None, bone=None, smooth=True):
    obj.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for polygon in obj.data.polygons:
        polygon.use_smooth = smooth
    if mat:
        obj.data.materials.append(mat)
    if bone:
        obj["bone"] = bone
    return obj


def ellipsoid(name, center, radii, mat, segments=20, rings=14, bone=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1, location=center)
    obj = bpy.context.active_object
    obj.scale = radii
    return finish(obj, name, mat, bone)


def box(name, center, size, mat, bevel=0.02, bone=None, rotation=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.active_object
    obj.scale = size
    obj.rotation_euler = tuple(math.radians(v) for v in rotation)
    finish(obj, name, mat, bone, False)
    if bevel:
        mod = obj.modifiers.new("Soft tailored edges", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        select(obj)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        for poly in obj.data.polygons:
            poly.use_smooth = True
        mod = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        select(obj)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def cylinder(name, center, radius, depth, mat, bone, segments=16, rotation=(0, 0, 0), smooth=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments, radius=radius, depth=depth, location=center)
    obj = bpy.context.active_object
    obj.rotation_euler = tuple(math.radians(v) for v in rotation)
    return finish(obj, name, mat, bone, smooth)


def limb(name, start, end, r0, r1, mat, bone, segments=14):
    from mathutils import Vector
    a, b = Vector(start), Vector(end)
    d = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=segments, radius1=r0, radius2=r1, depth=d.length)
    obj = bpy.context.active_object
    obj.rotation_euler = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
    obj.location = (a + b) / 2
    return finish(obj, name, mat, bone)


def mesh(name, verts, faces, mats, bone, material_indices=None, smooth=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    for mat in mats:
        data.materials.append(mat)
    for i, polygon in enumerate(data.polygons):
        polygon.use_smooth = smooth
        if material_indices:
            polygon.material_index = material_indices[i]
    if bone:
        obj[bone] = 1.0
    return obj


def bind_many(objects, rig):
    """Rigid-bind separately weighted parts. Facial morphs are retained.

    Primitive transforms were applied by finish(), so each part's vertices are
    already in armature space and a rest-pose armature modifier is identity.
    """
    for obj in objects:
        group = obj.vertex_groups.new(name=obj["bone"])
        group.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
        modifier = obj.modifiers.new("Skin", "ARMATURE")
        modifier.object = rig
        obj.parent = rig


def action(rig, name, keys, length, loop=True, morphs=None):
    """Keys: frame -> bone -> (degrees XYZ) or {rot, loc}; metres for loc."""
    rig.animation_data_create()
    current = bpy.data.actions.new(name)
    if hasattr(current, "slots") and len(current.slots) == 0:
        # Blender 5 layered actions need an explicit slot before keyframes.
        slot = current.slots.new(id_type="OBJECT", name=rig.name)
    else:
        slot = current.slots[0]
    rig.animation_data.action = current
    rig.animation_data.action_slot = slot
    for frame, pose in keys.items():
        for bone in rig.pose.bones:
            spec = pose.get(bone.name, (0, 0, 0))
            if isinstance(spec, dict):
                rot, loc = spec.get("rot", (0, 0, 0)), spec.get("loc", (0, 0, 0))
            else:
                rot, loc = spec, (0, 0, 0)
            bone.rotation_euler = tuple(math.radians(v) for v in rot)
            bone.location = loc
            bone.keyframe_insert("rotation_euler", frame=frame, group=bone.name)
            bone.keyframe_insert("location", frame=frame, group=bone.name)
        if morphs:
            for obj, values in morphs.get(frame, {}).items():
                for key, value in values.items():
                    obj.data.shape_keys.key_blocks[key].value = value
                    obj.data.shape_keys.key_blocks[key].keyframe_insert("value", frame=frame)
    if loop:
        if length in keys:
            raise ValueError("Loop length must be a new closing frame")
        final = keys[min(keys)]
        for bone in rig.pose.bones:
            spec = final.get(bone.name, (0, 0, 0))
            if isinstance(spec, dict):
                rot, loc = spec.get("rot", (0, 0, 0)), spec.get("loc", (0, 0, 0))
            else:
                rot, loc = spec, (0, 0, 0)
            bone.rotation_euler = tuple(math.radians(v) for v in rot)
            bone.location = loc
            bone.keyframe_insert("rotation_euler", frame=length, group=bone.name)
            bone.keyframe_insert("location", frame=length, group=bone.name)
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, current)
    strip.action = current
    if hasattr(strip, "action_slot"):
        strip.action_slot = slot
    rig.animation_data.action_slot = None
    rig.animation_data.action = None
    return current


def triangle_count():
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    return total


def export(path, blend):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    os.makedirs(os.path.dirname(os.path.abspath(blend)), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(blend), compress=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(path), export_format="GLB",
        export_animation_mode="NLA_TRACKS", export_apply=False,
        export_yup=True, export_skins=True, export_morph=True)
    print("EXPORTED", path, "tris=%d" % triangle_count())


# --- procedural mesh helpers (used by the Kai rebuild) -------------------------
# Pure-python (verts, faces) builders so several primitives can be combined
# into one object before a voxel remesh, plus baking helpers for dense,
# per-frame animation data.

def vf_merge(parts):
    """Concatenate [(verts, faces), ...] into one (verts, faces)."""
    verts, faces = [], []
    for v, f in parts:
        base = len(verts)
        verts.extend(tuple(p) for p in v)
        faces.extend(tuple(i + base for i in face) for face in f)
    return verts, faces


def mesh_object(name, verts, faces, mats=(), face_mats=None, smooth=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    data.validate(clean_customdata=False)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    for mat in mats:
        data.materials.append(mat)
    if face_mats is not None:
        data.polygons.foreach_set("material_index", list(face_mats))
    data.polygons.foreach_set("use_smooth", [smooth] * len(data.polygons))
    return obj


def loft(rings, cap_start=True, cap_end=True):
    """Join equal-length closed rings of points into a tube; optional fan caps."""
    from mathutils import Vector
    n = len(rings[0])
    verts, faces = [], []
    for ring in rings:
        verts.extend(tuple(p) for p in ring)
    for r in range(len(rings) - 1):
        a, b = r * n, (r + 1) * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((a + i, a + j, b + j, b + i))
    if cap_start:
        c = sum((Vector(p) for p in rings[0]), Vector()) / n
        verts.append(tuple(c))
        ci = len(verts) - 1
        for i in range(n):
            faces.append((ci, (i + 1) % n, i))
    if cap_end:
        c = sum((Vector(p) for p in rings[-1]), Vector()) / n
        verts.append(tuple(c))
        ci = len(verts) - 1
        base = (len(rings) - 1) * n
        for i in range(n):
            faces.append((ci, base + i, base + (i + 1) % n))
    return verts, faces


def ring(center, xaxis, yaxis, rx, ry, sides, power=2.0, phase=0.0):
    """Superellipse ring; power 2 = ellipse, larger = boxier."""
    from mathutils import Vector
    c, xa, ya = Vector(center), Vector(xaxis), Vector(yaxis)
    pts = []
    for i in range(sides):
        a = phase + 2 * math.pi * i / sides
        ca, sa = math.cos(a), math.sin(a)
        e = 2.0 / power
        px = math.copysign(abs(ca) ** e, ca) * rx
        py = math.copysign(abs(sa) ** e, sa) * ry
        pts.append(c + xa * px + ya * py)
    return pts


def frames(points, up=(0, 0, 1)):
    """Parallel-transport frames (tangent, normal, binormal) along a polyline."""
    from mathutils import Vector
    pts = [Vector(p) for p in points]
    out = []
    t_prev = None
    n = None
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        if n is None:
            u = Vector(up)
            if abs(u.normalized().dot(t)) > 0.95:
                u = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
            n = (u - t * u.dot(t)).normalized()
        else:
            q = t_prev.rotation_difference(t)
            n = q @ n
            n = (n - t * n.dot(t)).normalized()
        out.append((t, n, t.cross(n)))
        t_prev = t
    return out


def tube(points, radii, sides=8, up=(0, 0, 1), power=2.0, cap_start=True, cap_end=True,
         point_tip=False, normals=None):
    """Tube through points. radii: float, list of floats or list of (rx, ry).

    rx is measured along the frame normal (or the given per-point normals).
    """
    from mathutils import Vector
    fr = frames(points, up)
    rings = []
    count = len(points)
    for i, p in enumerate(points):
        r = radii if isinstance(radii, (int, float)) else radii[i]
        rx, ry = (r, r) if isinstance(r, (int, float)) else r
        t, n, b = fr[i]
        if normals is not None:
            nn = Vector(normals[i])
            n = (nn - t * nn.dot(t)).normalized()
            b = t.cross(n)
        if point_tip and i == count - 1:
            rx = ry = 1e-4
        rings.append(ring(p, n, b, rx, ry, sides, power))
    return loft(rings, cap_start, cap_end)


def ellipsoid_vf(center, radii, seg=16, rings_n=10, rot=None, lats=None):
    """UV ellipsoid with poles on local Z. lats: optional polar angles (deg)."""
    from mathutils import Vector, Matrix
    c = Vector(center)
    m = rot.to_matrix() if rot is not None and not isinstance(rot, Matrix) else rot
    if lats is None:
        lats = [180.0 * i / rings_n for i in range(1, rings_n)]
    verts = [Vector((0, 0, 1))]
    for lat in lats:
        th = math.radians(lat)
        for j in range(seg):
            ph = 2 * math.pi * j / seg
            verts.append(Vector((math.sin(th) * math.cos(ph), math.sin(th) * math.sin(ph), math.cos(th))))
    verts.append(Vector((0, 0, -1)))
    faces = []
    for j in range(seg):
        faces.append((0, 1 + j, 1 + (j + 1) % seg))
    for r in range(len(lats) - 1):
        a, b = 1 + r * seg, 1 + (r + 1) * seg
        for j in range(seg):
            k = (j + 1) % seg
            faces.append((a + j, b + j, b + k, a + k))
    last = len(verts) - 1
    base = 1 + (len(lats) - 1) * seg
    for j in range(seg):
        faces.append((base + j, last, base + (j + 1) % seg))
    out = []
    for v in verts:
        p = Vector((v.x * radii[0], v.y * radii[1], v.z * radii[2]))
        if m is not None:
            p = m @ p
        out.append(c + p)
    return out, faces


def apply_modifiers(obj):
    """Bake the evaluated modifier stack into obj's mesh (no operators)."""
    deps = bpy.context.evaluated_depsgraph_get()
    deps.update()
    new = bpy.data.meshes.new_from_object(obj.evaluated_get(deps))
    old = obj.data
    obj.modifiers.clear()
    obj.data = new
    bpy.data.meshes.remove(old)
    return obj


def bake_samples(target, name, channels, frames_count, id_type="OBJECT", track_name=None):
    """Create an action from dense samples and push it to its own NLA track.

    channels: {(data_path, index, group): [value per frame]} for frames 0..N.
    Keys every frame with auto-clamped Bezier handles, so the curves stay
    smooth inside Blender and the glTF exporter samples them exactly.
    """
    from bpy_extras import anim_utils
    target.animation_data_create()
    act = bpy.data.actions.new(name)
    slot = act.slots.new(id_type=id_type, name=target.name)
    bag = anim_utils.action_ensure_channelbag_for_slot(act, slot)
    for (path, index, group), values in channels.items():
        fc = bag.fcurves.new(path, index=index, group_name=group)
        fc.keyframe_points.add(len(values))
        co = []
        for f, v in enumerate(values):
            co += [float(f), float(v)]
        fc.keyframe_points.foreach_set("co", co)
        fc.keyframe_points.foreach_set("interpolation", [2] * len(values))  # BEZIER
        for kp in fc.keyframe_points:
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"
        fc.update()
    track = target.animation_data.nla_tracks.new()
    track.name = track_name or name
    strip = track.strips.new(name, 0, act)
    if hasattr(strip, "action_slot"):
        strip.action_slot = slot
    target.animation_data.action = None
    return act


def write_png(path, rgb):
    """Write an (H, W, 3) uint8 numpy array as PNG without PIL."""
    import struct
    import zlib
    h, w, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[y].tobytes() for y in range(h))

    def chunk(kind, data):
        c = struct.pack(">I", len(data)) + kind + data
        return c + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "wb") as fh:
        fh.write(png)


def export_glb(path, blend):
    """Like export(), but also bakes shape-key NLA tracks into same-named clips."""
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    os.makedirs(os.path.dirname(os.path.abspath(blend)), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(blend), compress=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(path), export_format="GLB",
        export_animation_mode="NLA_TRACKS", export_apply=False,
        export_yup=True, export_skins=True, export_morph=True,
        export_morph_animation=True, export_def_bones=False,
        export_optimize_animation_size=False)
    print("EXPORTED", path, "tris=%d" % triangle_count())


def software_render(meshes, views, size=(480, 720), center=(0, 0, 0.9), extent=2.0,
                    background=(143, 182, 216)):
    """Tiny z-buffered Lambert rasteriser for previews (no GPU needed).

    meshes: list of (verts Nx3 world, tris Mx3, colors Mx3 0..1, emissive M bool).
    views: list of yaw degrees (0 = looking at the front, from -Y), each
    rendered orthographically into its own panel. Returns an HxWx3 uint8 array.
    """
    import numpy as np
    w, h = size
    panels = []
    light = np.array([-0.45, -0.65, 0.62])
    light /= np.linalg.norm(light)
    for yaw in views:
        a = math.radians(yaw)
        # camera basis: right, up, forward (into the screen)
        fwd = np.array([-math.sin(a), math.cos(a), 0.0])
        right = np.array([math.cos(a), math.sin(a), 0.0])
        up = np.array([0.0, 0.0, 1.0])
        img = np.zeros((h, w, 3), dtype=np.float32)
        img[:] = np.array(background, dtype=np.float32) / 255.0
        zbuf = np.full((h, w), np.inf, dtype=np.float32)
        scale = h / extent
        c = np.array(center)
        for verts, tris, colors, emissive in meshes:
            if len(tris) == 0:
                continue
            p = verts - c
            sx = p @ right * scale + w / 2
            sy = h / 2 - p @ up * scale
            sz = p @ fwd
            t0, t1, t2 = tris[:, 0], tris[:, 1], tris[:, 2]
            n = np.cross(verts[t1] - verts[t0], verts[t2] - verts[t0])
            nl = np.linalg.norm(n, axis=1) + 1e-12
            n = n / nl[:, None]
            facing = n @ fwd
            lam = np.clip(n @ light, 0, 1)
            shade = 0.38 + 0.72 * lam
            shade = np.where(facing > 0, shade * 0.55, shade)
            cols = np.clip(colors * shade[:, None], 0, 1)
            cols = np.where(emissive[:, None], np.clip(colors * 1.2, 0, 1), cols)
            for i in range(len(tris)):
                ia, ib, ic = tris[i]
                xs = (sx[ia], sx[ib], sx[ic])
                ys = (sy[ia], sy[ib], sy[ic])
                x0, x1 = int(max(0, math.floor(min(xs)))), int(min(w - 1, math.ceil(max(xs))))
                y0, y1 = int(max(0, math.floor(min(ys)))), int(min(h - 1, math.ceil(max(ys))))
                if x1 < x0 or y1 < y0:
                    continue
                gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                d = (ys[1] - ys[2]) * (xs[0] - xs[2]) + (xs[2] - xs[1]) * (ys[0] - ys[2])
                if abs(d) < 1e-9:
                    continue
                l0 = ((ys[1] - ys[2]) * (gx - xs[2]) + (xs[2] - xs[1]) * (gy - ys[2])) / d
                l1 = ((ys[2] - ys[0]) * (gx - xs[2]) + (xs[0] - xs[2]) * (gy - ys[2])) / d
                l2 = 1 - l0 - l1
                inside = (l0 >= -1e-4) & (l1 >= -1e-4) & (l2 >= -1e-4)
                if not inside.any():
                    continue
                depth = l0 * sz[ia] + l1 * sz[ib] + l2 * sz[ic]
                sub = zbuf[y0:y1 + 1, x0:x1 + 1]
                upd = inside & (depth < sub)
                sub[upd] = depth[upd]
                img[y0:y1 + 1, x0:x1 + 1][upd] = cols[i]
        # simple depth-edge outline for readability
        edge = np.zeros((h, w), dtype=bool)
        zf = np.where(np.isinf(zbuf), 1e3, zbuf)
        edge[1:, :] |= np.abs(zf[1:, :] - zf[:-1, :]) > 0.04
        edge[:, 1:] |= np.abs(zf[:, 1:] - zf[:, :-1]) > 0.04
        img[edge] *= 0.35
        panels.append(img)
    out = np.concatenate(panels, axis=1)
    return (np.clip(out, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)


def scene_render_data(objects, depsgraph=None):
    """Evaluated world-space triangles of mesh objects for software_render."""
    import numpy as np
    deps = depsgraph or bpy.context.evaluated_depsgraph_get()
    out = []
    for obj in objects:
        ev = obj.evaluated_get(deps)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        nv = len(me.vertices)
        co = np.empty(nv * 3, dtype=np.float64)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        mw = np.array(ev.matrix_world)
        co = co @ mw[:3, :3].T + mw[:3, 3]
        nt = len(me.loop_triangles)
        tris = np.empty(nt * 3, dtype=np.int64)
        me.loop_triangles.foreach_get("vertices", tris)
        tris = tris.reshape(-1, 3)
        mi = np.empty(nt, dtype=np.int64)
        me.loop_triangles.foreach_get("material_index", mi)
        palette, emit = [], []
        for slot in range(max(1, len(me.materials))):
            mat = me.materials[slot] if slot < len(me.materials) else None
            col = (0.8, 0.8, 0.8) if mat is None else tuple(mat.diffuse_color[:3])
            palette.append([c ** (1 / 2.2) for c in col])
            e = False
            if mat is not None and mat.node_tree:
                b = mat.node_tree.nodes.get("Principled BSDF")
                e = bool(b and b.inputs["Emission Strength"].default_value > 0.5)
            emit.append(e)
        palette = np.array(palette) ** 2.2
        out.append((co, tris, palette[np.minimum(mi, len(palette) - 1)],
                    np.array(emit)[np.minimum(mi, len(emit) - 1)]))
        ev.to_mesh_clear()
    return out
