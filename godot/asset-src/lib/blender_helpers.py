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
