class_name Shrine
extends Node3D
## Discovery, trial, fast travel point and Miracle source. Two of these carry
## chapter one.

var shrine_id := "shrine"
var miracle_id := "thunderclap"
var display_name := "Shrine"
var theme := Color(0.55, 0.82, 1.0)
var attuned := false
var trial_active := false
var trial_kind := "imp"

var _built := false
var _core: MeshInstance3D
var _ring: MeshInstance3D
var _light: OmniLight3D
var _trial_enemies: Array[Node] = []
var _trial_wave := 0
var _tick := 0.0
var _prompt := ""


func setup(id: String, miracle: String, nice_name: String, color: Color, kind: String = "imp") -> void:
	shrine_id = id
	miracle_id = miracle
	display_name = nice_name
	theme = color
	trial_kind = kind
	if not _built:
		_build()


func _ready() -> void:
	add_to_group("interactable")
	if not _built:
		_build()
	attuned = (Game.state.get("shrines", []) as Array).has(shrine_id)
	_apply_lit()


func _build() -> void:
	_built = true
	name = "Shrine_" + shrine_id
	# The shrine is one of the village bell towers from the reference kit.
	var tower := ModelKit.spawn(self, "res://assets/models/village/bell_tower.glb",
		Vector3.ZERO, 7.0, 0.0, {})
	if tower != null:
		ModelKit.add_box_collider(tower, 0.65)
	add_child(MeshKit.cyl(3.4, 0.22, Color("#8f8a7c"), Vector3(0, 0.11, 0), 14))
	# the living core, hovering above the bell
	_core = MeshKit.sphere(0.42, theme, Vector3(0, 7.6, 0), 8, 4.0)
	add_child(_core)
	_ring = MeshKit.torus(0.9, 1.05, theme, Vector3(0, 7.6, 0), 0.55, true)
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.light_color = theme
	_light.light_energy = 1.4
	_light.omni_range = 11.0
	_light.position = Vector3(0, 7.4, 0)
	add_child(_light)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var at := Vector3(cos(a) * 2.6, 0.12, sin(a) * 2.6)
		add_child(MeshKit.sphere(0.14, theme, at + Vector3(0, 0.12, 0), 5, 2.0))


func _apply_lit() -> void:
	if _core == null:
		return
	if attuned:
		_core.material_override = MeshKit.mat(theme, 4.0)
		_ring.material_override = MeshKit.mat(theme, 0.0, 0.7, true)
		_light.light_energy = 3.0
	else:
		_core.material_override = MeshKit.mat(theme.lerp(Color(0.4, 0.4, 0.42), 0.5), 0.6)
		_ring.material_override = MeshKit.mat(theme.lerp(Color(0.4, 0.4, 0.42), 0.5), 0.0, 0.25, true)
		_light.light_energy = 0.8


func prompt() -> String:
	if trial_active:
		return "Hold the ring — %d left" % _alive_trial_enemies()
	if attuned:
		return "Rest at the %s" % display_name
	return "Attune to the %s" % display_name


func interact(player: Node) -> void:
	if trial_active:
		Events.toast.emit("The shrine waits. Finish the trial.")
		return
	if attuned:
		if player.has_method("take_damage"):
			player.set("health", 100.0)
			player.set("heals", 3)
			player.set("respawn_point", global_position + Vector3(0, 0.6, 3.5))
			if player.has_method("restore_from_save"):
				Game.state["health"] = 100.0
				Game.state["heals"] = 3
			Events.health_changed.emit(100.0, 100.0)
		Audio.play("shrine", global_position)
		Vfx.heal(get_parent(), global_position, theme)
		Events.toast.emit("Rested. The ticket is stamped.")
		Game.save_game(player.global_position)
		return
	_start_trial()


func _start_trial() -> void:
	trial_active = true
	_trial_enemies.clear()
	_trial_wave = 0
	Events.toast.emit("The shrine remembers a debt. Hold the ring.")
	Audio.play("shrine", global_position, 0.0)
	_spawn_wave()
	_prompt = prompt()


func _spawn_wave() -> void:
	_trial_wave += 1
	var script := load("res://scripts/enemy/enemy.gd")
	if script == null:
		return
	var count := 3
	for i in count:
		var e = script.new()
		var a := TAU * float(i) / float(count) + _trial_wave * 0.7
		e.position = global_position + Vector3(cos(a) * 7.0, 0.5, sin(a) * 7.0)
		e.call("configure", "spitter" if (trial_kind == "spitter" and i == 0) else ("knight" if trial_kind == "knight" else "imp"))
		get_parent().add_child(e)
		_trial_enemies.append(e)
		Vfx.sparks(get_parent(), e.global_position, theme, 8, 5.0, 0.1, 0.4)


func _alive_trial_enemies() -> int:
	var n := 0
	for e in _trial_enemies:
		if is_instance_valid(e) and not bool(e.get("dead")):
			n += 1
	return n


func _process(delta: float) -> void:
	_tick += delta
	if _core != null:
		_core.position.y = 7.6 + sin(_tick * 1.4) * 0.12
		_ring.rotation.y += delta * 0.5
		_ring.rotation.x = sin(_tick * 0.7) * 0.25
	if trial_active:
		if _alive_trial_enemies() == 0:
			if _trial_wave < 2:
				_spawn_wave()
				Events.toast.emit("The shrine asks for more.")
			else:
				_complete()
		elif _prompt != prompt():
			_prompt = prompt()
			Events.prompt_changed.emit("[F] " + _prompt)


func _complete() -> void:
	trial_active = false
	attuned = true
	Game.attune_shrine(shrine_id)
	var fresh := Game.unlock_miracle(miracle_id)
	# Kai already owns every Miracle, so a shrine empowers its god's instead.
	var empowered := false
	if not fresh:
		empowered = Game.empower_miracle(miracle_id)
	Game.save_game()
	_apply_lit()
	Audio.play("shrine", global_position, 0.0)
	Audio.play("victory", global_position, 0.0)
	Game.shake(0.5)
	Vfx.shockwave(get_parent(), global_position, 9.0, theme, 0.9)
	Vfx.pillar(get_parent(), global_position + Vector3.UP * 0.2, theme, 1.2, 9.0, 0.7)
	var note := "Miracle unlocked." if fresh else ""
	if empowered:
		note = "%s empowered (+50%%)." % String(MiracleDefs.get_def(miracle_id).get("name", miracle_id))
	Events.toast.emit("%s attuned. %s" % [display_name, note])
	Events.shrine_attuned.emit(shrine_id)
