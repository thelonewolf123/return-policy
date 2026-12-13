extends Node3D
## Captures the main scene from a fixed camera (for checking layout and grounding).
## Usage: godot --path . res://tools/shot_view.tscn -- <output.png> <cx,cy,cz> <tx,ty,tz> [seconds] [-- --play]

func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var output := String(args[0]) if args.size() > 0 else "res://../playtest/view.png"
	var cam_pos := _v(args[1]) if args.size() > 1 else Vector3(0, 40, 80)
	var target := _v(args[2]) if args.size() > 2 else Vector3.ZERO
	var seconds := float(args[3]) if args.size() > 3 and not String(args[3]).begins_with("--") else 4.0
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	add_child(main)
	await get_tree().create_timer(seconds).timeout
	var world := main.get("world") as Node
	if world != null and world.has_method("height_at") and cam_pos.y < 0.0:
		cam_pos.y = float(world.call("height_at", cam_pos.x, cam_pos.z)) - cam_pos.y
	var cam := Camera3D.new()
	cam.far = 2000.0
	add_child(cam)
	cam.global_position = cam_pos
	cam.look_at(target, Vector3.UP)
	cam.make_current()
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(output))
	print("SHOT_VIEW ", output)
	get_tree().quit()
