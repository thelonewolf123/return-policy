extends Node3D
## Visual check of the Black Sun in the real game: starts a --play session,
## casts it from Kai, and captures the channel, mid-absorption and the
## aftermath bowl. Usage:
## godot --path . res://tools/shot_blacksun.tscn -- res://../playtest/blacksun -- --play

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(path))
	print("SHOT_BLACKSUN ", path)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var prefix := String(args[0]) if args.size() > 0 and not String(args[0]).begins_with("--") else "res://../playtest/blacksun"
	Game.save_path = "user://shot_blacksun_save.json"
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var player := main.get("player") as Player
	var world := main.get("world") as Node
	if player == null:
		print("SHOT_BLACKSUN no player")
		get_tree().quit(1)
		return
	player.rotation.y = 0.0
	var rig := main.get("rig") as CameraRig
	if rig != null:
		rig.yaw = 0.0
	player.select_slot(2)
	player.cast_miracle(2)
	await get_tree().create_timer(0.9).timeout
	await _snap(prefix + "_channel.png")
	await get_tree().create_timer(0.8).timeout
	var sun := get_tree().get_first_node_in_group("black_sun") as BlackSun
	var at := sun.ground_at if sun != null else player.global_position - Vector3(0, 0, 18)
	var cam := Camera3D.new()
	cam.far = 2000.0
	cam.fov = 70.0
	add_child(cam)
	cam.global_position = at + Vector3(62, 26, 70)
	cam.look_at(at + Vector3(0, 12, 0), Vector3.UP)
	cam.make_current()
	await get_tree().create_timer(2.6).timeout
	await _snap(prefix + "_absorb.png")
	await get_tree().create_timer(5.5).timeout
	var ground_y := float(world.call("height_at", at.x, at.z)) if world != null else at.y
	print("SHOT_BLACKSUN bowl centre ", at.y, " -> ", ground_y)
	cam.global_position = Vector3(at.x + 30, ground_y + 16, at.z + 30)
	cam.look_at(Vector3(at.x, ground_y, at.z), Vector3.UP)
	for r in [0.0, 6.0, 12.0, 20.0, 30.0, 45.0, 60.0]:
		print("SHOT_BLACKSUN h(r=", r, ") ", float(world.call("height_at", at.x + r, at.z)))
	for i in 4:
		await get_tree().process_frame
	await _snap(prefix + "_aftermath.png")
	Game.clear_save()
	get_tree().quit()
