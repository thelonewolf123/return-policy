extends Node3D
## Real-world integration: Saint's Rest's tagged buildings and tree groups take
## damage through GroundDestruction, the damage is saved, survives a reset and
## comes back on load. Run: godot --headless res://tools/test_live_world.tscn

var failures := 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS ", name)
	else:
		failures += 1
		print("T FAIL ", name, " ", detail)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	Game.save_path = "user://test_live_world_save.json"
	Game.clear_save()
	Game.reset()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _frames(6)
	var world: Node = main.get("world")
	var ground := get_tree().get_first_node_in_group("ground_damage") as GroundDestruction
	check("ground_present", ground != null)
	if ground == null or world == null:
		_finish()
		return
	var props := get_tree().get_nodes_in_group("destructible_prop")
	check("props_tagged", props.size() > 50, "n=%d" % props.size())
	check("trees_indexed", ground.tree_count() > 200, "n=%d" % ground.tree_count())

	# Pick the first building and hit it hard.
	var target: Node3D = null
	for n in props:
		if String((n as Node).get_meta("prop_kind", "")) == "building":
			target = n as Node3D
			break
	check("building_found", target != null)
	if target == null:
		_finish()
		return
	var at := target.global_position
	var h0 := float(world.call("height_at", at.x + 9.0, at.z))
	ground.impact(at, 9.0, 5000.0)
	ground.crater(Vector3(at.x + 9.0, h0, at.z), 5.0, 1.2)
	await _frames(4)
	check("building_destroyed", ground.prop_state(target) == "destroyed", ground.prop_state(target))
	var h1 := float(world.call("height_at", at.x + 9.0, at.z))
	check("crater_lowered", h1 < h0 - 0.3, "%f -> %f" % [h0, h1])
	var id := String(target.get_meta("prop_id"))

	# Fell the nearest tree.
	var felled := 0
	for g in (world.get("tree_groups") as Array).size():
		var xf: Array = (world.get("tree_groups") as Array)[g]["xforms"]
		if xf.is_empty():
			continue
		var tp: Vector3 = (xf[0] as Transform3D).origin
		felled += ground.damage_trees(tp, 2.0, 5000.0)
		if felled > 0:
			break
	check("tree_felled", felled > 0)
	Game.save_game(Vector3(0, 1, 58))
	var saved_world: Dictionary = (Game.world() as Dictionary).duplicate(true)
	check("saved_prop", (saved_world.get("props", {}) as Dictionary).has(id))
	check("saved_tree", not (saved_world.get("trees", {}) as Dictionary).is_empty())

	Game.reset()
	await _frames(3)
	check("reset_rebuilds", ground.prop_state(target) == "intact"
		and absf(float(world.call("height_at", at.x + 9.0, at.z)) - h0) < 0.05)
	check("load_ok", Game.load_game())
	await _frames(3)
	check("load_restores_prop", ground.prop_state(target) == "destroyed", ground.prop_state(target))
	check("load_restores_crater", absf(float(world.call("height_at", at.x + 9.0, at.z)) - h1) < 0.05)
	Game.clear_save()
	_finish()


func _finish() -> void:
	print("LIVE_WORLD done failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)
