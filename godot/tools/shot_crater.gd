extends Node3D
## Captures the destructible Terrain3D ground after a wide Miracle crater.

func _ready() -> void:
	var world := SaintsRest.new()
	add_child(world)
	var ground := GroundDestruction.new()
	add_child(ground)
	ground.setup(world.terrain, world.TERRAIN_SPACING, int(world.terrain.region_size), world)
	var player := Player.new()
	add_child(player)
	player.global_position = world.spawn_transform().origin + Vector3(0, 0.2, 0)
	player.ground_anchor = world
	var rig := CameraRig.new()
	add_child(rig)
	rig.target = player
	rig.yaw = 0.0
	rig.pitch = -0.55
	player.camera_rig = rig
	world.terrain.clipmap_target = player
	world.terrain.collision_target = player
	for i in 30:
		await get_tree().physics_frame
	var at := player.global_position + Vector3(0, 0, -5.5)
	at.y = world.height_at(at.x, at.z)
	ground.crater(at, 6.0, 1.3)
	for i in 40:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("res://../playtest/crater.png"))
	print("CRATER_SHOT")
	get_tree().quit()
