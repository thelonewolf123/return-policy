class_name AnimatedModel
extends Node3D
## Wraps a GLB character: normalised height, tinted materials, and animation
## lookup by the short clip name ("CharacterArmature|Run" -> "Run").

var instance: Node3D
var player: AnimationPlayer
var lookup := {}
var current := ""
var _one_shot := ""
var _after := "Idle"
var _sockets := {}

const NO_OUTLINE := ["EyeWhite", "EyeShine", "Iris", "Pupil", "Mouth"]
const OUTLINE_WIDTH := 0.0055


func setup(path: String, height: float, tint: Dictionary = {}, toon: bool = false, model_yaw: float = 0.0) -> void:
	instance = ModelKit.spawn(self, path, Vector3.ZERO, height, 0.0, tint)
	if instance == null:
		return
	instance.rotation.y = model_yaw
	if toon:
		_apply_toon(instance)
	player = ModelKit.find_anim_player(instance)
	if player == null:
		push_warning("AnimatedModel: no AnimationPlayer in %s" % path)
		return
	for anim in player.get_animation_list():
		var full := String(anim)
		var short := full.get_slice("|", full.count("|"))
		lookup[short.to_lower()] = full
		if not player.animation_finished.is_connected(_on_finished):
			player.animation_finished.connect(_on_finished)
	play(["Idle_Neutral", "Idle", "Idle_2"])


func play(names: Variant, blend: float = 0.2, speed: float = 1.0) -> void:
	if player == null:
		return
	var full := _resolve(names)
	if full == "" or full == current:
		return
	var anim := player.get_animation(full)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if _is_loop(full) else Animation.LOOP_NONE
	player.play(full, blend, speed)
	current = full
	_one_shot = ""


func play_once(names: Variant, after: String = "Idle", blend: float = 0.12) -> void:
	if player == null:
		return
	var full := _resolve(names)
	if full == "":
		return
	if full == current and _one_shot == full:
		return
	var anim := player.get_animation(full)
	if anim != null:
		anim.loop_mode = Animation.LOOP_NONE
	_after = after
	_one_shot = full
	player.play(full, blend, 1.0)
	current = full


func has(name: String) -> bool:
	return lookup.has(name.to_lower())


func clip_names() -> Array[String]:
	var out: Array[String] = []
	for key in lookup.keys():
		out.append(String(key))
	out.sort()
	return out


func socket(bone_name: String) -> BoneAttachment3D:
	if _sockets.has(bone_name):
		return _sockets[bone_name] as BoneAttachment3D
	if instance == null:
		return null
	var skel := ModelKit.find_skeleton(instance)
	if skel == null:
		return null
	var idx := skel.find_bone(bone_name)
	if idx < 0:
		push_warning("AnimatedModel: missing bone %s" % bone_name)
		return null
	var att := BoneAttachment3D.new()
	att.name = "Socket_" + bone_name
	att.bone_name = skel.get_bone_name(idx)
	skel.add_child(att)
	_sockets[bone_name] = att
	return att


func _apply_toon(root: Node) -> void:
	var scale := 1.0
	if root is Node3D:
		scale = maxf((root as Node3D).scale.x, 0.0001)
	var cache := {}
	for mi in ModelKit.meshes(root):
		if mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surface) as StandardMaterial3D
			if mat == null:
				continue
			if cache.has(mat):
				mi.set_surface_override_material(surface, cache[mat])
				continue
			var dup := mat.duplicate() as StandardMaterial3D
			dup.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			dup.specular_mode = BaseMaterial3D.SPECULAR_TOON
			dup.roughness = maxf(dup.roughness, 0.55)
			dup.rim_enabled = true
			dup.rim = 0.32
			dup.rim_tint = 0.62
			if not NO_OUTLINE.has(mat.resource_name):
				var ink := StandardMaterial3D.new()
				ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				ink.cull_mode = BaseMaterial3D.CULL_FRONT
				ink.grow = true
				ink.grow_amount = OUTLINE_WIDTH / scale
				var c := dup.albedo_color
				ink.albedo_color = Color(c.r * 0.20, c.g * 0.19, c.b * 0.20, c.a)
				dup.next_pass = ink
			cache[mat] = dup
			mi.set_surface_override_material(surface, dup)


func _resolve(names: Variant) -> String:
	var list: Array = names if names is Array else [names]
	for entry in list:
		var key := String(entry).to_lower()
		if lookup.has(key):
			return lookup[key]
	return ""


func _is_loop(full: String) -> bool:
	var short := full.get_slice("|", full.count("|")).to_lower()
	for prefix in ["idle", "walk", "run", "gallop", "sleep", "talk", "eat"]:
		if short.begins_with(prefix):
			return true
	return false


func _on_finished(anim_name: StringName) -> void:
	if _one_shot == "" or String(anim_name) != _one_shot:
		return
	_one_shot = ""
	if _after != "":
		play([_after], 0.15)
