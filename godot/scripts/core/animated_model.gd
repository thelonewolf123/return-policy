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
## Seconds the current one-shot has been running (watchdog clock).
var _one_shot_age := 0.0
var _one_shot_len := 0.0

## Clips that end held on their last frame instead of returning to locomotion.
const HELD_CLIPS := ["guard", "death"]
const LOOP_PREFIXES := ["idle", "walk", "run", "gallop", "sleep", "talk", "eat", "channel"]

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
	for full in lookup.values():
		var anim := player.get_animation(String(full))
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR if _is_loop(String(full)) else Animation.LOOP_NONE
	play(["Idle_Neutral", "Idle", "Idle_2"])
	set_process(true)


## Plays a looping (or held) clip. Calling it again with the current clip is a
## no-op, except when that clip is a finished one-shot that is not meant to be
## held (Guard / Death): then it restarts, so nothing freezes on a last frame.
func play(names: Variant, blend: float = 0.2, speed: float = 1.0) -> void:
	if player == null:
		return
	var full := _resolve(names)
	if full == "":
		return
	if full == current:
		if _is_loop(full) or _is_held(full) or player.is_playing():
			return
	var anim := player.get_animation(full)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if _is_loop(full) else Animation.LOOP_NONE
	player.speed_scale = 1.0
	player.play(full, blend, speed)
	if full == current and not _is_loop(full):
		player.seek(0.0, true)
	current = full
	_one_shot = ""


## Locomotion playback rate (Walk / Run are scaled by real ground speed).
func set_speed(scale: float) -> void:
	if player != null:
		player.speed_scale = scale


## Plays a clip once, then returns to `after`. Replaying the same one-shot
## restarts it from frame 0 (HitReact twice, Cast after Cast).
func play_once(names: Variant, after: String = "Idle", blend: float = 0.12, speed: float = 1.0) -> void:
	if player == null:
		return
	var full := _resolve(names)
	if full == "":
		return
	var anim := player.get_animation(full)
	if anim != null:
		anim.loop_mode = Animation.LOOP_NONE
	_after = after
	_one_shot = full
	_one_shot_age = 0.0
	_one_shot_len = (anim.length if anim != null else 0.5) / maxf(speed, 0.05)
	player.speed_scale = 1.0
	var restart := full == current or String(player.current_animation) == full
	player.play(full, blend, speed)
	if restart:
		player.seek(0.0, true)
	current = full


func is_one_shot_active() -> bool:
	return _one_shot != ""


func one_shot_name() -> String:
	return _one_shot.get_slice("|", _one_shot.count("|"))


func clip_length(name: String, fallback: float = 0.5) -> float:
	if player == null:
		return fallback
	var full := _resolve(name)
	if full == "":
		return fallback
	var anim := player.get_animation(full)
	return anim.length if anim != null else fallback


## Watchdog: a one-shot that ends without `animation_finished` (interrupted by
## a blend, replaced, or stopped) still hands control back to locomotion.
func _process(delta: float) -> void:
	if player == null or _one_shot == "":
		return
	_one_shot_age += delta
	var lost := String(player.current_animation) != _one_shot or not player.is_playing()
	if lost and _one_shot_age > 0.05 or _one_shot_age > _one_shot_len + 0.3:
		_finish_one_shot()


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
	for prefix in LOOP_PREFIXES:
		if short.begins_with(prefix):
			return true
	return false


func _is_held(full: String) -> bool:
	var short := full.get_slice("|", full.count("|")).to_lower()
	for prefix in HELD_CLIPS:
		if short.begins_with(prefix):
			return true
	return false


func _on_finished(anim_name: StringName) -> void:
	if _one_shot == "" or String(anim_name) != _one_shot:
		return
	_finish_one_shot()


func _finish_one_shot() -> void:
	var was := _one_shot
	_one_shot = ""
	if _after != "":
		play([_after], 0.15)
	elif _is_held(was):
		current = was
