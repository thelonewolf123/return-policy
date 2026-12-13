extends Node3D
## Captures several views of the running main scene in one boot (the world is
## built once). Usage:
## godot --path . res://tools/shot_world.tscn -- <out_prefix> <cx,cy,cz>:<tx,ty,tz>[:name] ... -- --play
## A negative camera y means "that many metres above the terrain"; the same
## applies to the target y.

func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var prefix := String(args[0]) if args.size() > 0 else "res://../playtest/world"
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var world := main.get("world") as Node
	var cam := Camera3D.new()
	cam.far = 2000.0
	add_child(cam)
	var index := 0
	for i in range(1, args.size()):
		var spec := String(args[i])
		if spec.begins_with("--"):
			break
		var parts := spec.split(":")
		var pos := _v(parts[0])
		var target := _v(parts[1])
		var label := parts[2] if parts.size() > 2 else str(index)
		if world != null and pos.y < 0.0:
			pos.y = float(world.call("height_at", pos.x, pos.z)) - pos.y
		if world != null and target.y < 0.0:
			target.y = float(world.call("height_at", target.x, target.z)) - target.y
		cam.global_position = pos
		cam.look_at(target, Vector3.UP)
		cam.make_current()
		for k in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s_%s.png" % [prefix, label]
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
		print("SHOT_WORLD ", path)
		index += 1
	get_tree().quit()
