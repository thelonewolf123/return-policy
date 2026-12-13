extends Node3D
## Headless foundation checks: Terrain3D surface, Recast navigation, Kai rig,
## Jolt grounding and the VFX budget. Run: godot --headless res://tools/test_foundations.tscn

var failures := 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS ", name)
	else:
		failures += 1
		print("T FAIL ", name, " ", detail)


func _ready() -> void:
	Game.save_path = "user://test_foundations_save.json"
	var world := SaintsRest.new()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	check("terrain_ready", world.terrain_ready and world.terrain != null and world.terrain.data != null)
	check("terrain_regions", world.terrain.data.get_region_count() >= 1,
		"regions=%d" % world.terrain.data.get_region_count())

	for point in [Vector2(0, 58), Vector2(0, -190), Vector2(-92, 4), Vector2(70, -30)]:
		var expected: float = world.call("_compute_height", point.x, point.y)
		var surface := world.height_at(point.x, point.y)
		check("height_%d_%d" % [int(point.x), int(point.y)], is_finite(surface) and absf(surface - expected) < 0.75,
			"surface=%f analytic=%f" % [surface, expected])

	var deadline := Time.get_ticks_msec() + 25000
	while world.nav == null or not world.nav.is_ready():
		if Time.get_ticks_msec() > deadline:
			break
		await get_tree().process_frame
	check("nav_ready", world.nav != null and world.nav.is_ready())

	if world.nav != null and world.nav.is_ready():
		var map := get_world_3d().navigation_map
		var from_raw := world.spawn_transform().origin
		var to_raw := Vector3(0, world.height_at(0, -160), -160)
		var from := Vector3.ZERO
		var to := Vector3.ZERO
		var path := PackedVector3Array()
		# Sync can take a few frames for a large baked navmesh; retry until both
		# endpoints snap nearby and the map returns a path.
		var attempt := 0
		for _i in 40:
			attempt += 1
			await get_tree().process_frame
			from = NavigationServer3D.map_get_closest_point(map, from_raw)
			to = NavigationServer3D.map_get_closest_point(map, to_raw)
			path = NavigationServer3D.map_get_path(map, from, to, true)
			if path.size() >= 2 and from_raw.distance_to(from) < 3.0 and to_raw.distance_to(to) < 3.0:
				break
		print("NAV snap from=", from_raw.distance_to(from), " to=", to_raw.distance_to(to), " frames=", attempt)
		var mesh := world.nav.get_node("NavigationRegion3D").navigation_mesh as NavigationMesh
		var lo := Vector3.ONE * 1e9
		var hi := Vector3.ONE * -1e9
		for vertex in mesh.get_vertices():
			lo = lo.min(vertex)
			hi = hi.max(vertex)
		print("NAV mesh polys=", mesh.get_polygon_count(), " bounds=", lo, "..", hi,
			" path0=", path[0] if path.size() > 0 else Vector3.ZERO,
			" pathN=", path[path.size() - 1] if path.size() > 0 else Vector3.ZERO)
		check("nav_path", path.size() >= 2, "points=%d" % path.size())

	var player := Player.new()
	add_child(player)
	player.global_position = world.spawn_transform().origin + Vector3(0, 0.1, 0)
	for i in 45:
		await get_tree().physics_frame
	check("kai_model_clips", player._anim != null and player._anim.player != null)
	if player._anim != null:
		for clip in ["Idle", "Walk", "Run", "Attack_Light_1", "Attack_Light_2", "Attack_Light_3",
				"Heavy", "DodgeRoll", "Guard", "Parry", "Cast", "Heal", "HitReact", "Death",
				"Channel", "Miracle_Release"]:
			check("kai_clip_" + clip.to_lower(), player._anim.has(clip))
		check("kai_socket_hand_r", player._anim.socket("hand_R") != null)
		check("kai_socket_hand_l", player._anim.socket("hand_L") != null)
		check("kai_socket_hips", player._anim.socket("hips") != null)
		check("kai_socket_staff_tip", player.staff_tip != null and player.staff_tip != player.hand_r_socket)
	check("player_grounded_jolt", player.is_on_floor())

	var tris := 0
	var packed := load("res://assets/models/characters/kai.glb") as PackedScene
	var probe_enemy = load("res://scripts/enemy/enemy.gd").new()
	probe_enemy.configure("imp")
	add_child(probe_enemy)
	await get_tree().process_frame
	var enemy_yaw: float = probe_enemy._anim.instance.rotation.y
	check("enemy_faces_forward", absf(wrapf(enemy_yaw - PI, -PI, PI)) < 0.01, "yaw=%f" % enemy_yaw)
	probe_enemy.queue_free()
	check("kai_loads", packed != null)
	if packed != null:
		var inst := packed.instantiate()
		for node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for surface in mi.mesh.get_surface_count():
				var arrays: Array = mi.mesh.surface_get_arrays(surface)
				var indices: Variant = arrays[Mesh.ARRAY_INDEX]
				if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
					tris += (indices as PackedInt32Array).size() / 3
				else:
					tris += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		inst.free()
	check("kai_tris", tris > 0 and tris <= 40000, "tris=%d" % tris)
	print("KAI tris=", tris)

	for i in 48:
		Vfx.sparks(self, Vector3.ZERO, Color(1, 0.7, 0.3), 8, 5.0, 0.08, 1.5)
	check("vfx_budget", Vfx.active_count() <= 90, "active=%d" % Vfx.active_count())
	check("miracle_defs", MiracleDefs.has("thunderclap") and MiracleDefs.has("stonefall") and MiracleDefs.has("outburst"))
	var ground := GroundDestruction.new()
	add_child(ground)
	ground.setup(world.terrain, world.TERRAIN_SPACING, int(world.terrain.region_size), world)
	var crater_at := Vector3(8, 0, 12)
	var before := world.height_at(crater_at.x, crater_at.z)
	var made := ground.crater(crater_at, 5.0, 1.0)
	var after := world.height_at(crater_at.x, crater_at.z)
	check("ground_crater", made and after < before - 0.35, "before=%f after=%f" % [before, after])

	check("effekseer_runtime", ClassDB.class_exists("EffekseerEmitter3D"))
	check("voxel_runtime", ClassDB.class_exists("VoxelTerrain"))

	print("FOUNDATIONS done failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)
