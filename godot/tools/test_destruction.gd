extends Node3D
## Headless checks for the persistent destructible world (WorldDamage in
## GroundDestruction): craters and their depth clamp, scorch records,
## destructible props, felled trees, save -> reset -> load round trip, v2 save
## migration, the Black Sun bowl and absorption, and slot select + LMB.
## Uses a small synthetic Terrain3D world, not Saint's Rest.
## Run: godot --headless res://tools/test_destruction.tscn

const WORLD_SRC := """
extends Node3D
var terrain: Terrain3D
var tree_groups: Array = []
var refreshes := 0
func height_at(x: float, z: float) -> float:
	var h := terrain.data.get_height(Vector3(x, 0.0, z))
	return h if is_finite(h) else 0.0
func refresh_terrain_visuals() -> void:
	refreshes += 1
"""

var failures := 0
var world: Node3D
var terrain: Terrain3D
var ground: GroundDestruction
var player: Player
var prop: Node3D
var prop_shape: CollisionShape3D
var tree_mmi: MultiMeshInstance3D
var tree_bodies: Array = []


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS ", name)
	else:
		failures += 1
		print("T FAIL ", name, " ", detail)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func h(x: float, z: float) -> float:
	return float(world.call("height_at", x, z))


func _ready() -> void:
	Game.save_path = "user://test_destruction_save.json"
	Game.clear_save()
	Game.reset()
	_build_world()
	await _frames(3)

	# --- craters --------------------------------------------------------------
	var p := Vector3(30, 0, 30)
	var h0 := h(p.x, p.z)
	check("crater_made", ground.crater(Vector3(p.x, h0, p.z), 5.0, 1.0))
	var h1 := h(p.x, p.z)
	check("crater_lowers", h1 < h0 - 0.35, "h %f -> %f" % [h0, h1])
	check("crater_recorded", (Game.world()["craters"] as Array).size() == 1)

	# Cumulative depth is clamped against the ORIGINAL height.
	var q := Vector3(-40, 0, 40)
	var q0 := h(q.x, q.z)
	for i in 30:
		ground.crater(Vector3(q.x, q0, q.z), 4.0, 1.0)
	var q1 := h(q.x, q.z)
	check("crater_depth_clamped", q1 >= q0 - GroundDestruction.MAX_DEPTH_BELOW - 0.05 and q1 < q0 - 8.0,
		"h %f -> %f" % [q0, q1])
	check("crater_repeat_merges", (Game.world()["craters"] as Array).size() == 2,
		"records=%d" % (Game.world()["craters"] as Array).size())
	check("no_crater_cap", ground.crater(Vector3(60, h(60, -60), -60), 3.0, 0.5))

	# --- scorch -------------------------------------------------------------------
	var s := Vector3(-20, 0, -20)
	ground.impact(Vector3(s.x, h(s.x, s.z), s.z), 2.0, 30.0, false)
	check("scorch_recorded", (Game.world()["scorch"] as Array).size() >= 1)
	ground.impact(Vector3(s.x + 0.3, h(s.x, s.z), s.z), 2.0, 30.0, false)
	check("scorch_merges", (Game.world()["scorch"] as Array).size() == 1,
		"count=%d" % (Game.world()["scorch"] as Array).size())

	# --- destructible prop ----------------------------------------------------------
	var pid := String(prop.get_meta("prop_id"))
	ground.impact(prop.global_position, 3.0, 50.0, false, false)
	check("prop_damaged", ground.prop_state(prop) == "damaged", ground.prop_state(prop))
	check("prop_damaged_visible", prop.visible)
	ground.impact(prop.global_position, 3.0, 80.0, false, false)
	await _frames(3)
	check("prop_destroyed", ground.prop_state(prop) == "destroyed", ground.prop_state(prop))
	check("prop_hidden", not prop.visible)
	check("prop_collider_disabled", prop_shape.disabled)
	check("prop_recorded", String(((Game.world()["props"] as Dictionary).get(pid, {}) as Dictionary).get("state", "")) == "destroyed")

	# --- trees ---------------------------------------------------------------------------
	# (The headless renderer does not read multimesh transforms back, so the
	# hidden state is checked through WorldDamage rather than the buffer.)
	var t0: Transform3D = (world.get("tree_groups")[0]["xforms"] as Array)[0]
	ground.impact(t0.origin + Vector3(1.0, 0.5, 0), 4.0, 120.0, false, false)
	await _frames(3)
	check("tree_index", ground.tree_count() == 4)
	check("tree_felled", (Game.world()["trees"] as Dictionary).has("g0_i0"))
	check("tree_hidden", not ground.is_tree_standing("g0_i0"))
	check("tree_body_disabled", ((tree_bodies[0] as StaticBody3D).get_child(0) as CollisionShape3D).disabled)
	check("tree_neighbour_standing", not (Game.world()["trees"] as Dictionary).has("g0_i2"))

	# --- save -> reset -> load round trip ------------------------------------------
	var points := [Vector2(30, 30), Vector2(-40, 40), Vector2(60, -60), Vector2(33, 28), Vector2(-42, 37),
		Vector2(0, 0), Vector2(100, 100)]
	var before := []
	for pt in points:
		before.append(h(pt.x, pt.y))
	Game.save_game()
	var refreshes0 := int(world.get("refreshes"))
	Game.reset()
	await _frames(3)
	check("reset_restores_terrain", absf(h(p.x, p.z) - h0) < 0.01 and absf(h(q.x, q.z) - q0) < 0.01,
		"%f vs %f" % [h(p.x, p.z), h0])
	check("reset_restores_prop", prop.visible and not prop_shape.disabled and ground.prop_state(prop) == "intact")
	check("reset_restores_tree", ground.is_tree_standing("g0_i0")
		and not ((tree_bodies[0] as StaticBody3D).get_child(0) as CollisionShape3D).disabled)
	check("reset_clears_records", (Game.world()["craters"] as Array).is_empty())
	check("load_ok", Game.load_game())
	await _frames(3)
	var max_err := 0.0
	for i in points.size():
		max_err = maxf(max_err, absf(h(points[i].x, points[i].y) - float(before[i])))
	check("load_restores_heights", max_err < 0.02, "max_err=%f" % max_err)
	check("load_single_batch", int(world.get("refreshes")) - refreshes0 == 2,
		"refreshes=%d" % (int(world.get("refreshes")) - refreshes0))
	check("load_restores_prop", ground.prop_state(prop) == "destroyed" and not prop.visible and prop_shape.disabled)
	check("load_restores_tree", not ground.is_tree_standing("g0_i0")
		and ((tree_bodies[0] as StaticBody3D).get_child(0) as CollisionShape3D).disabled)
	check("load_restores_scorch", (Game.world()["scorch"] as Array).size() == 1)

	# --- v2 save migrates -------------------------------------------------------------
	var v2 := Game.state.duplicate(true)
	v2.erase("world")
	v2["version"] = 2
	var f := FileAccess.open(Game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(v2))
	f.close()
	check("v2_loads", Game.load_game())
	await _frames(2)
	check("v2_migrated", int(Game.state.get("version", 0)) == Game.SAVE_VERSION and (Game.world()["craters"] as Array).is_empty())
	check("v2_world_pristine", absf(h(p.x, p.z) - h0) < 0.01 and prop.visible)
	Game.reset()
	await _frames(2)

	# --- slot 3 + attack starts the Black Sun channel --------------------------------
	player.mana = player.MAX_MANA
	player.cooldowns["black_sun"] = 0.0
	Input.action_press("miracle_3")
	await _frames(2)
	Input.action_release("miracle_3")
	check("slot3_selected", player.selected_slot == 2 and player.selected_id() == "black_sun")
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	check("attack_starts_black_sun_charge", player.sun_charging)
	player.cancel_sun_charge()
	await _frames(2)

	# --- Black Sun: pull, absorb, bowl ---------------------------------------------------
	var c := Vector3(-120, 0, 0)
	c.y = h(c.x, c.z)
	var hc0 := c.y
	var far_a := h(c.x + 57.0, c.z)
	var far_b := h(c.x, c.z - 58.0)
	var mid0 := h(c.x + 25.0, c.z)
	var imp = load("res://scripts/enemy/enemy.gd").new()
	imp.configure("imp")
	add_child(imp)
	imp.global_position = Vector3(c.x + 16.0, h(c.x + 16.0, c.z) + 0.3, c.z)
	await _frames(10)
	var d0 := Vector2(imp.global_position.x - c.x, imp.global_position.z - c.z).length()
	var y0: float = imp.global_position.y
	var sun := BlackSun.new()
	sun.setup(c, 320.0, MiracleDefs.get_def("black_sun")["color"], null)
	add_child(sun)
	check("black_sun_height", sun.core_position().y - hc0 >= 20.0)
	await _frames(int((BlackSun.GROW_TIME + 1.0) * 60.0))
	var pulled: bool = not is_instance_valid(imp) or imp.is_dead() \
		or Vector2(imp.global_position.x - c.x, imp.global_position.z - c.z).length() < d0 - 1.0 \
		or imp.global_position.y > y0 + 1.0
	check("black_sun_pulls_enemy", pulled)
	var deadline := 900
	while is_instance_valid(sun) and deadline > 0:
		await get_tree().physics_frame
		deadline -= 1
	check("black_sun_finishes", not is_instance_valid(sun))
	check("black_sun_kills_imp", not is_instance_valid(imp) or imp.is_dead())
	var hc1 := h(c.x, c.z)
	check("black_sun_bowl_deep", hc1 <= hc0 - 11.0, "h %f -> %f" % [hc0, hc1])
	check("black_sun_bowl_mid", h(c.x + 25.0, c.z) < mid0 - 10.0, "h %f -> %f" % [mid0, h(c.x + 25.0, c.z)])
	check("black_sun_spares_far", absf(h(c.x + 57.0, c.z) - far_a) < 0.01 and absf(h(c.x, c.z - 58.0) - far_b) < 0.01)
	var bowl_found := false
	for rec in Game.world()["craters"]:
		if String((rec as Dictionary).get("k", "")) == "bowl" and is_equal_approx(float(rec["r"]), BlackSun.PULL_RADIUS):
			bowl_found = true
	check("black_sun_bowl_recorded", bowl_found)
	check("black_sun_absorbs_tree", String(((Game.world()["trees"] as Dictionary).get("g0_i3", {}) as Dictionary).get("s", "")) == "absorbed")
	check("black_sun_absorbs_prop", String(((Game.world()["props"] as Dictionary).get("near_hut", {}) as Dictionary).get("state", "")) == "absorbed")

	Game.clear_save()
	print("DESTRUCTION done failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)


func _build_world() -> void:
	var script := GDScript.new()
	script.source_code = WORLD_SRC
	script.reload()
	world = Node3D.new()
	world.set_script(script)
	add_child(world)
	terrain = Terrain3D.new()
	world.add_child(terrain)
	terrain.region_size = Terrain3D.SIZE_256
	terrain.vertex_spacing = 2.0
	terrain.collision.mode = Terrain3DCollision.FULL_GAME
	terrain.collision.layer = 1
	world.set("terrain", terrain)
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RF)
	for y in size:
		for x in size:
			var wx := -256.0 + x * 2.0
			var wz := -256.0 + y * 2.0
			img.set_pixel(x, y, Color(2.0 + sin(wx * 0.03) * 1.5 + cos(wz * 0.025) * 1.2, 0, 0, 1))
	terrain.data.import_images([img, null, null], Vector3(-256, 0, -256), 0.0, 1.0)

	# Synthetic trees: one multimesh group with per-instance bodies.
	var spots := [Vector3(20, 0, -30), Vector3(-70, 0, 70), Vector3(28, 0, -30), Vector3(-100, 0, 5)]
	var xforms: Array[Transform3D] = []
	for sp in spots:
		xforms.append(Transform3D(Basis.IDENTITY, Vector3(sp.x, h(sp.x, sp.z), sp.z)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cyl := CylinderMesh.new()
	cyl.height = 5.0
	mm.mesh = cyl
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	tree_mmi = MultiMeshInstance3D.new()
	tree_mmi.multimesh = mm
	world.add_child(tree_mmi)
	for xf in xforms:
		var body := StaticBody3D.new()
		body.collision_layer = 16
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.6, 3.4, 0.6)
		col.shape = box
		body.add_child(col)
		world.add_child(body)
		body.global_position = xf.origin + Vector3.UP * 1.7
		tree_bodies.append(body)
	world.set("tree_groups", [{"path": "test_tree", "mmis": [tree_mmi], "xforms": xforms, "bodies": tree_bodies}])

	prop = _make_prop("test_shed", "building", 100.0, Vector3(-60, 0, -60))
	_make_prop("near_hut", "building", 400.0, Vector3(-110, 0, -8))

	ground = GroundDestruction.new()
	add_child(ground)
	ground.setup(terrain, 2.0, 256, world)

	player = Player.new()
	add_child(player)
	player.ground_anchor = world
	player.global_position = Vector3(150, h(150, 150) + 1.0, 150)
	terrain.clipmap_target = player


func _make_prop(id: String, kind: String, hp: float, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = id
	root.add_to_group("destructible_prop")
	root.set_meta("prop_id", id)
	root.set_meta("prop_hp", hp)
	root.set_meta("prop_kind", kind)
	world.add_child(root)
	root.global_position = Vector3(at.x, h(at.x, at.z), at.z)
	root.add_child(MeshKit.box(Vector3(3, 2.5, 3), Color(0.6, 0.5, 0.4), Vector3(0, 1.25, 0)))
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 2.5, 3)
	col.shape = box
	col.position = Vector3(0, 1.25, 0)
	body.add_child(col)
	root.add_child(body)
	if id == "test_shed":
		prop_shape = col
	return root
