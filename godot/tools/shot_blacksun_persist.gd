extends Node3D
## Proves the Black Sun pit survives a save and a fresh launch.
## Run 1 (cast):   godot --path . res://tools/shot_blacksun_persist.tscn -- cast <prefix> -- --play
##   shoots the field before, casts Black Sun, shoots after, saves the game.
## Run 2 (reload): godot --path . res://tools/shot_blacksun_persist.tscn -- reload <prefix>
##   starts a new process, presses Continue (loads the save), shoots the same view.

const SAVE := "user://shot_blacksun_persist.json"
const RADII := [0.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0]

var main: Node
var world: Node
var cam: Camera3D


func _snap(path: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	print("PERSIST shot ", path)


func _heights(tag: String, at: Vector3) -> void:
	var parts := []
	for r in RADII:
		parts.append("r%d=%.2f" % [int(r), float(world.call("height_at", at.x + r, at.z))])
	print("PERSIST heights ", tag, " ", " ".join(parts))


func _view(at: Vector3) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.far = 2000.0
		cam.fov = 70.0
		add_child(cam)
	var base := float(world.call("height_at", at.x + 58.0, at.z + 52.0))
	cam.global_position = Vector3(at.x + 58.0, maxf(base, 0.0) + 24.0, at.z + 52.0)
	cam.look_at(Vector3(at.x, 0.0, at.z), Vector3.UP)
	cam.make_current()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := String(args[0]) if args.size() > 0 else "cast"
	var prefix := String(args[1]) if args.size() > 1 else "res://../playtest/persist"
	Game.save_path = SAVE
	if mode == "cast":
		Game.clear_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	world = main.get("world")
	var player := main.get("player") as Player
	if mode == "spells":
		var p := main.get("player") as Player
		var r := main.get("rig") as CameraRig
		p.rotation.y = 0.0
		if r != null:
			r.yaw = 0.0
		p.select_slot(3)
		p.cast_miracle(3)
		await get_tree().create_timer(0.35).timeout
		await _snap(prefix + "_meteor_cast.png")
		await get_tree().create_timer(0.35).timeout
		await _snap(prefix + "_meteor_hit.png")
		await get_tree().create_timer(0.65).timeout
		await _snap(prefix + "_meteor_impact.png")
		p.cooldowns["thunderclap"] = 0.0
		p.mana = p.MAX_MANA
		p.select_slot(0)
		p.cast_miracle(0)
		await get_tree().create_timer(0.3).timeout
		await _snap(prefix + "_thunderclap.png")
		get_tree().quit()
		return
	if mode == "reload":
		print("PERSIST has_save ", Game.has_save())
		main.call("_on_start", false)
		await get_tree().create_timer(2.0).timeout
		var w: Dictionary = Game.world()
		var at := Vector3.ZERO
		for rec in w.get("craters", []):
			if String((rec as Dictionary).get("k", "")) == "bowl":
				at = Vector3(float(rec["x"]), 0.0, float(rec["z"]))
		at.y = float(world.call("height_at", at.x, at.z))
		print("PERSIST reloaded craters=", (w.get("craters", []) as Array).size(),
			" props=", (w.get("props", {}) as Dictionary).size(), " trees=", (w.get("trees", {}) as Dictionary).size())
		_heights("reloaded", at)
		_view(at)
		await _snap(prefix + "_3_reloaded.png")
		# Low view from the rim, across the pit.
		var rim := Vector3(at.x + 44.0, 0.0, at.z + 26.0)
		rim.y = float(world.call("height_at", rim.x, rim.z)) + 3.5
		cam.global_position = rim
		cam.look_at(Vector3(at.x - 30.0, at.y + 2.0, at.z - 18.0), Vector3.UP)
		await _snap(prefix + "_4_rim.png")
		get_tree().quit()
		return
	player.rotation.y = 0.0
	var rig := main.get("rig") as CameraRig
	if rig != null:
		rig.yaw = 0.0
	var aim := player.call("_aim_point", 10.0) as Vector3
	_heights("before", aim)
	_view(aim)
	await _snap(prefix + "_1_before.png")
	if rig != null:
		rig.yaw = 0.0
	player.select_slot(2)
	player.cast_miracle(2)
	await get_tree().create_timer(1.6).timeout
	var sun := get_tree().get_first_node_in_group("black_sun") as BlackSun
	var at := sun.ground_at if sun != null else aim
	print("PERSIST sun at ", at, " core ", at + Vector3.UP * BlackSun.HEIGHT)
	while is_instance_valid(sun) and sun != null and sun.is_inside_tree():
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(1.0).timeout
	at.y = float(world.call("height_at", at.x, at.z))
	_heights("after", at)
	_view(at)
	await _snap(prefix + "_2_after.png")
	Game.save_game(player.global_position)
	print("PERSIST saved craters=", (Game.world()["craters"] as Array).size())
	get_tree().quit()
