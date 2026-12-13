extends Node3D
## Headless world-layout checks: grounded destructible props, unique prop ids,
## the map_features() contract and tree_groups bookkeeping.
## Run: godot --headless res://tools/test_world.tscn

var failures := 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS ", name)
	else:
		failures += 1
		print("T FAIL ", name, " ", detail)


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var world := SaintsRest.new()
	add_child(world)
	await get_tree().process_frame
	print("WORLD build_ms=", Time.get_ticks_msec() - t0)
	check("terrain_ready", world.terrain_ready)

	# --- destructible props: tagged, unique, grounded ---
	var props := get_tree().get_nodes_in_group("destructible_prop")
	check("props_present", props.size() > 60, "count=%d" % props.size())
	var ids := {}
	var dupes := 0
	var hovering: Array[String] = []
	var kinds := {"building": 0, "fence": 0, "prop": 0}
	for node in props:
		var root := node as Node3D
		if root == null:
			continue
		for key in ["prop_id", "prop_hp", "prop_kind"]:
			if not root.has_meta(key):
				check("meta_" + key + "_" + root.name, false)
		var id := String(root.get_meta("prop_id", ""))
		if ids.has(id):
			dupes += 1
		ids[id] = true
		var kind := String(root.get_meta("prop_kind", ""))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if float(root.get_meta("prop_hp", 0.0)) <= 0.0:
			check("hp_" + id, false)
		var has_body := not root.find_children("*", "StaticBody3D", true, false).is_empty()
		if kind != "prop" and not has_body:
			check("collider_" + id, false)
		var fp: Vector2 = root.get_meta("footprint", Vector2.ZERO)
		var worst := 0.0
		var hover := 0.0
		var xf := root.global_transform
		for c in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2.ZERO]:
			var p := xf * Vector3(c.x * fp.x, 0.0, c.y * fp.y)
			var ground := world.height_at(p.x, p.z)
			worst = maxf(worst, absf(p.y - ground))
			hover = maxf(hover, p.y - ground)
		# Buildings: every corner within 0.3 m. Fences/props follow the slope:
		# nothing may hover more than 0.3 m nor bury itself by more than 0.6 m.
		if kind == "building" and worst > 0.3:
			hovering.append("%s(%.2f)" % [id, worst])
		elif kind != "building" and (hover > 0.3 or worst > 0.6):
			hovering.append("%s(h%.2f/%.2f)" % [id, hover, worst])
	print("WORLD props=", props.size(), " kinds=", kinds)
	check("prop_ids_unique", dupes == 0, "dupes=%d" % dupes)
	check("kinds_present", int(kinds["building"]) > 30 and int(kinds["fence"]) > 30 and int(kinds["prop"]) > 10, str(kinds))
	check("props_grounded", hovering.is_empty(), "n=%d %s" % [hovering.size(), str(hovering.slice(0, 12))])

	# Determinism: re-running the layout planner yields the same ids.
	var planner := SaintsRest.new()
	planner._define_roads()
	planner._build_road_grid()
	planner._resolve_clearings()
	planner._plan_world()
	var ids2 := {}
	for p in planner._placements:
		ids2[String(p["id"])] = true
	for f in planner._fences:
		ids2[String(f["id"])] = true
	check("prop_ids_deterministic", ids2.size() == ids.size() and ids2.keys().all(func(k): return ids.has(k)),
		"first=%d second=%d" % [ids.size(), ids2.size()])
	planner.free()

	# --- map_features contract ---
	var mf: Dictionary = world.map_features()
	for key in ["bounds", "roads", "rivers", "water", "buildings", "settlements", "pois"]:
		check("mf_key_" + key, mf.has(key))
	check("mf_bounds", mf.get("bounds") is Rect2 and (mf["bounds"] as Rect2).has_point(Vector2(0, -300))
		and (mf["bounds"] as Rect2).has_point(Vector2(0, 58)))
	check("mf_roads", (mf["roads"] as Array).size() >= 8 and (mf["roads"] as Array)[0] is PackedVector2Array)
	check("mf_rivers", (mf["rivers"] as Array).size() >= 1 and (mf["rivers"] as Array)[0] is PackedVector2Array)
	var water_ok := (mf["water"] as Array).size() >= 2
	for w in mf["water"]:
		water_ok = water_ok and w["center"] is Vector2 and w["radius"] is float
	check("mf_water", water_ok)
	var b_ok := (mf["buildings"] as Array).size() > 20
	for b in mf["buildings"]:
		b_ok = b_ok and b["pos"] is Vector2 and b["size"] is Vector2 and b["yaw"] is float
	check("mf_buildings", b_ok, "n=%d" % (mf["buildings"] as Array).size())
	var s_ok := (mf["settlements"] as Array).size() >= 4
	for s in mf["settlements"]:
		s_ok = s_ok and s["name"] is String and s["pos"] is Vector2
	check("mf_settlements", s_ok)
	var poi_ids := {}
	for poi in mf["pois"]:
		poi_ids[String(poi["id"])] = poi
		check("poi_fields_" + String(poi["id"]), poi["name"] is String and poi["kind"] is String and poi["pos"] is Vector3)
	for want in ["shrine_first_bell", "shrine_foundation", "pell", "arena", "abbey", "north_road", "quarry", "watchtower"]:
		check("poi_" + want, poi_ids.has(want))
	var anchors := {"shrine_first_bell": Vector2(-22, 30), "shrine_foundation": Vector2(30, -128),
		"pell": Vector2(5, 46), "arena": Vector2(0, -190), "abbey": Vector2(0, -150), "north_road": Vector2(0, -300)}
	for k in anchors:
		if poi_ids.has(k):
			var pp: Vector3 = poi_ids[k]["pos"]
			check("poi_anchor_" + k, Vector2(pp.x, pp.z).distance_to(anchors[k]) < 0.01)

	# --- trees ---
	var tg: Array = world.tree_groups
	check("tree_groups", tg.size() >= 10, "n=%d" % tg.size())
	var total := 0
	var tg_ok := true
	for g in tg:
		var xforms: Array = g["xforms"]
		var mmis: Array = g["mmis"]
		var bodies: Array = g["bodies"]
		total += xforms.size()
		if mmis.is_empty() or bodies.size() != xforms.size():
			tg_ok = false
		for mmi in mmis:
			if not (mmi is MultiMeshInstance3D) or (mmi as MultiMeshInstance3D).multimesh.instance_count != xforms.size():
				tg_ok = false
	check("tree_groups_consistent", tg_ok)
	check("tree_count", total > 400, "trees=%d" % total)
	print("WORLD trees=", total)

	# Anchors stay walkable and dry.
	for at in [Vector2(0, 58), Vector2(-22, 30), Vector2(30, -128), Vector2(5, 46), Vector2(0, -190), Vector2(0, -300)]:
		var flat: float = world.call("_slope_at", at.x, at.y)
		check("anchor_dry_flat_%d_%d" % [int(at.x), int(at.y)],
			float(world.call("_water_dist", at.x, at.y)) > 4.0 and flat < 0.15, "slope=%f" % flat)

	# Navigation still bakes over the new layout (also avoids quitting mid-bake).
	var deadline := Time.get_ticks_msec() + 60000
	while world.nav == null or not world.nav.is_ready():
		if Time.get_ticks_msec() > deadline:
			break
		await get_tree().process_frame
	check("nav_ready", world.nav != null and world.nav.is_ready())

	print("WORLD done failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)
