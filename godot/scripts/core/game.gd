extends Node
## Run state, save/load, and the two global feel knobs (hit-stop and shake).

const SAVE_PATH := "user://return_policy_save.json"
## v2: magic-fighter rework (full starting kit, empowered Miracles).
## v3: persistent world damage (craters, scorch, props, trees) in state.world.
const SAVE_VERSION := 3

## Overridable so tests never clobber a player's real save.
var save_path := SAVE_PATH

var state := {}
var _hitstop := false
var _playtime := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset()


func _process(delta: float) -> void:
	_playtime += delta


func reset() -> void:
	state = {
		"version": SAVE_VERSION,
		"tier": 1,
		"health": 100.0,
		"heals": 3,
		"shrines": [],
		"miracles": (MiracleDefs.STARTING_KIT as Array).duplicate() + ["outburst"],
		"loadout": (MiracleDefs.STARTING_KIT as Array).duplicate(),
		"empowered": [],
		"grudges": [],
		"flags": {},
		"position": [0.0, 0.0, 60.0],
		"playtime": 0.0,
		"world": empty_world(),
	}
	if is_inside_tree():
		Events.world_state_loaded.emit(true)


static func empty_world() -> Dictionary:
	return {"craters": [], "scorch": [], "props": {}, "trees": {}}


func world() -> Dictionary:
	if not (state.get("world") is Dictionary):
		state["world"] = empty_world()
	var w: Dictionary = state["world"]
	for key in ["craters", "scorch"]:
		if not (w.get(key) is Array):
			w[key] = []
	for key in ["props", "trees"]:
		if not (w.get(key) is Dictionary):
			w[key] = {}
	return w


func has_miracle(id: String) -> bool:
	return (state.get("miracles", []) as Array).has(id)


func unlock_miracle(id: String) -> bool:
	var list: Array = state.get("miracles", [])
	if list.has(id):
		return false
	list.append(id)
	state["miracles"] = list
	var loadout: Array = state.get("loadout", ["", "", "", ""])
	for i in loadout.size():
		if String(loadout[i]) == "":
			loadout[i] = id
			break
	state["loadout"] = loadout
	Events.miracle_unlocked.emit(id)
	save_game()
	return true


## Shrines no longer hand out Miracles Kai already has; they empower them.
func empower_miracle(id: String) -> bool:
	var list: Array = state.get("empowered", [])
	if list.has(id):
		return false
	list.append(id)
	state["empowered"] = list
	save_game()
	return true


func is_empowered(id: String) -> bool:
	return (state.get("empowered", []) as Array).has(id)


func attune_shrine(id: String) -> bool:
	var list: Array = state.get("shrines", [])
	if list.has(id):
		return false
	list.append(id)
	state["shrines"] = list
	Events.shrine_attuned.emit(id)
	save_game()
	return true


func set_flag(key: String, value: Variant = true) -> void:
	var flags: Dictionary = state.get("flags", {})
	flags[key] = value
	state["flags"] = flags


func flag(key: String) -> bool:
	return bool((state.get("flags", {}) as Dictionary).get(key, false))


func set_health(value: float) -> void:
	state["health"] = clampf(value, 0.0, 100.0)


func add_heal() -> void:
	state["heals"] = mini(int(state.get("heals", 0)) + 1, 3)


func save_game(position: Vector3 = Vector3.INF) -> void:
	if position != Vector3.INF:
		state["position"] = [position.x, position.y, position.z]
	state["playtime"] = _playtime
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return
	# World damage is large-ish; tabs only for the small top level would still
	# indent every record, so keep the file compact.
	f.store_string(JSON.stringify(state))
	_last_save_ms = Time.get_ticks_msec()


var _last_save_ms := -100000
var _save_queued := false


## Debounced save for frequent events (world damage): at most every `gap` s.
func request_save(gap: float = 2.0) -> void:
	if _save_queued:
		return
	var wait := gap - float(Time.get_ticks_msec() - _last_save_ms) / 1000.0
	if wait <= 0.0:
		save_game()
		return
	_save_queued = true
	await get_tree().create_timer(wait, true, false, true).timeout
	_save_queued = false
	save_game()


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return false
	var data: Dictionary = parsed
	var version := int(data.get("version", 0))
	if version < 2 or version > SAVE_VERSION:
		return false
	if version == 2:
		# v2 -> v3: the world was never damaged before saves remembered it.
		data["world"] = empty_world()
		data["version"] = SAVE_VERSION
	state = data
	world()
	_playtime = float(state.get("playtime", 0.0))
	Events.world_state_loaded.emit(false)
	return true


func clear_save() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


## A very short freeze on impact. Runs on the global (unscaled) clock.
func hit_stop(duration: float = 0.06, scale: float = 0.05) -> void:
	if _hitstop:
		return
	_hitstop = true
	Engine.time_scale = scale
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop = false


func shake(strength: float) -> void:
	Events.shake.emit(strength)


func slow_motion(duration: float, scale: float = 0.25) -> void:
	Engine.time_scale = scale
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
