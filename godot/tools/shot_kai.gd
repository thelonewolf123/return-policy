extends Node3D
## Renders Kai from three angles with a supplied clip for design review.
## Usage: godot --path . res://tools/shot_kai.tscn -- <output.png> [clip] [frame_seconds]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var output := "res://../playtest/kai.png"
	if args.size() > 0:
		output = args[0]
	var clip := "Idle"
	if args.size() > 1:
		clip = args[1]
	var seconds := 0.0
	if args.size() > 2:
		seconds = float(args[2])

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fb6d8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.48, 0.52)
	env.environment.ambient_light_energy = 0.85
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#4f6e35")
	ground.material_override = gm
	add_child(ground)

	var model = AnimatedModel.new()
	add_child(model)
	model.setup("res://assets/models/characters/kai.glb", 1.72, {})
	model.play([clip], 0.0)
	print("ANIMS ", model.player.get_animation_list() if model.player else [])
	if model.player:
		model.player.seek(seconds, true)
		model.player.pause()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var image := get_viewport().get_texture().get_image()
	for i in 3:
		var yaw := deg_to_rad(float(i) * 90.0 - 20.0)
		var camera := Camera3D.new()
		camera.fov = 42.0
		camera.position = Vector3(sin(yaw) * 2.7, 1.05, cos(yaw) * 2.7)
		add_child(camera)
		camera.look_at(Vector3(0, 0.88, 0))
		camera.current = true
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image().get_region(Rect2i(640, 80, 640, 560))
		var offset := Vector2i(i * 640, 0)
		image.blit_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), offset)
		camera.queue_free()
	image.crop(1920, 620)
	var absolute := ProjectSettings.globalize_path(output)
	image.save_png(absolute)
	print("SHOT ", absolute, " clip=", clip, " at=", seconds)
	get_tree().quit()
