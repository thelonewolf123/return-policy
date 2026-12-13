extends Node3D
## Captures the real main scene after a short warm-up.
## Usage: godot --path . res://tools/shot_game.tscn -- <output.png> [seconds] [-- --play|--boss]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var output := "res://../playtest/game.png"
	if args.size() > 0 and not args[0].begins_with("--"):
		output = args[0]
	var seconds := 5.0
	if args.size() > 1 and not args[1].begins_with("--"):
		seconds = float(args[1])
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	add_child(main_scene.instantiate())
	await get_tree().create_timer(seconds).timeout
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var absolute := ProjectSettings.globalize_path(output)
	image.save_png(absolute)
	print("SHOT_GAME ", absolute)
	get_tree().quit()
