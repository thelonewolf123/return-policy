extends Node3D
## Headless checks for the mini map, world map and quest tracker: the arrow and
## projection math (CameraRig yaw convention), objectives for several flag
## states, both feature paths (SaintsRest.map_features() and the fallback), and
## the Minimap/WorldMap inside the real main scene.
## Run: godot --headless res://tools/test_minimap.tscn

var failures := 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS ", name)
	else:
		failures += 1
		print("T FAIL ", name, " ", detail)


func near(a: float, b: float, eps: float = 0.0005) -> bool:
	return absf(angle_difference(a, b)) < eps


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	_math()
	_quests()
	await _feature_path()
	await _main_scene()
	print("MINIMAP done failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)


func _math() -> void:
	var o := Vector3(10, 3, -20)
	var n := o + Vector3(0, 0, -50)
	var e := o + Vector3(50, 0, 0)
	var s := o + Vector3(0, 0, 50)
	var w := o + Vector3(-50, 0, 0)
	# Camera looking north (yaw 0 -> forward -Z).
	check("arrow_n_yaw0", near(Minimap.arrow_angle(o, n, 0.0), 0.0))
	check("arrow_e_yaw0", near(Minimap.arrow_angle(o, e, 0.0), PI * 0.5))
	check("arrow_s_yaw0", near(Minimap.arrow_angle(o, s, 0.0), PI))
	check("arrow_w_yaw0", near(Minimap.arrow_angle(o, w, 0.0), -PI * 0.5))
	# yaw +PI/2: CameraRig forward_flat() = (-1, 0, 0), the camera looks west.
	var cam := CameraRig.new()
	cam.yaw = PI * 0.5
	check("rig_yaw90_faces_west", cam.forward_flat().distance_to(Vector3(-1, 0, 0)) < 0.001)
	cam.free()
	check("arrow_w_yaw90", near(Minimap.arrow_angle(o, w, PI * 0.5), 0.0))
	check("arrow_n_yaw90", near(Minimap.arrow_angle(o, n, PI * 0.5), PI * 0.5))
	check("arrow_e_yaw90", near(Minimap.arrow_angle(o, e, PI * 0.5), PI))
	check("arrow_s_yaw90", near(Minimap.arrow_angle(o, s, PI * 0.5), -PI * 0.5))
	# yaw -PI/2: camera looks east.
	check("arrow_e_yawm90", near(Minimap.arrow_angle(o, e, -PI * 0.5), 0.0))
	check("arrow_n_yawm90", near(Minimap.arrow_angle(o, n, -PI * 0.5), -PI * 0.5))
	# Projection: north 10 m is straight up, east is right.
	var ppm := 2.0
	check("w2m_north", Minimap.world_to_map(Vector2(0, -10), 0.0, ppm).distance_to(Vector2(0, -20)) < 0.001)
	check("w2m_east", Minimap.world_to_map(Vector2(10, 0), 0.0, ppm).distance_to(Vector2(20, 0)) < 0.001)
	check("w2m_south", Minimap.world_to_map(Vector2(0, 10), 0.0, ppm).distance_to(Vector2(0, 20)) < 0.001)
	check("w2m_west_yaw90_up", Minimap.world_to_map(Vector2(-10, 0), PI * 0.5, ppm).distance_to(Vector2(0, -20)) < 0.001)
	check("w2m_north_yaw90_right", Minimap.world_to_map(Vector2(0, -10), PI * 0.5, ppm).distance_to(Vector2(20, 0)) < 0.001)
	# Consistency: projected direction matches the arrow angle for an arbitrary case.
	var off := Vector2(13, -7)
	var yaw := 0.83
	var sp := Minimap.world_to_map(off, yaw, 1.0)
	var a := Minimap.arrow_angle(Vector3.ZERO, Vector3(off.x, 0, off.y), yaw)
	check("w2m_matches_arrow", near(atan2(sp.x, -sp.y), a) and absf(sp.length() - off.length()) < 0.001)


func _quests() -> void:
	check("quest_empty_state", QuestTracker.current_objective({}).is_empty())
	var st := {"flags": {}, "shrines": []}
	var q := QuestTracker.current_objective(st)
	check("quest_talk_pell", q.get("id") == "talk_pell" and Vector3(q["pos"]).is_equal_approx(Vector3(5, 0, 46)), str(q))
	st["flags"] = {"met_astraea": true, "met_pell": true}
	q = QuestTracker.current_objective(st)
	check("quest_thunder", q.get("id") == "attune_thunder" and Vector3(q["pos"]).is_equal_approx(Vector3(-22, 0, 30)), str(q))
	st["shrines"] = ["saint_rest_thunder"]
	q = QuestTracker.current_objective(st)
	check("quest_stone", q.get("id") == "attune_stone" and Vector3(q["pos"]).is_equal_approx(Vector3(30, 0, -128)), str(q))
	st["shrines"] = ["saint_rest_thunder", "saint_rest_stone"]
	q = QuestTracker.current_objective(st)
	check("quest_arena", q.get("id") == "thornwarden" and Vector3(q["pos"]).is_equal_approx(Vector3(0, 0, -190)), str(q))
	st["flags"]["thornwarden_defeated"] = true
	st["flags"]["chapter_1_complete"] = true
	q = QuestTracker.current_objective(st)
	check("quest_north", q.get("id") == "north_road" and Vector3(q["pos"]).is_equal_approx(Vector3(0, 0, -300)), str(q))
	# Skipped Pell but rang the bell: move on to the stone shrine.
	q = QuestTracker.current_objective({"flags": {}, "shrines": ["saint_rest_thunder"]})
	check("quest_skip_pell", q.get("id") == "attune_stone", str(q))
	# Real Game.reset() state starts at Pell.
	Game.reset()
	check("quest_game_reset", QuestTracker.current_objective(Game.state).get("id") == "talk_pell")
	for st2 in [{"flags": {}, "shrines": []}, {"flags": {"thornwarden_defeated": true}, "shrines": []}]:
		var o2 := QuestTracker.current_objective(st2)
		check("quest_shape_" + String(o2.get("id", "")), o2.get("text") is String and o2.get("pos") is Vector3)


func _feature_path() -> void:
	# A stand-in world that offers map_features(), like SaintsRest will.
	var script := GDScript.new()
	script.source_code = """extends Node3D
func height_at(x: float, z: float) -> float:
	return sin(x * 0.05) * 3.0 + z * 0.01
func map_features() -> Dictionary:
	return {
		"bounds": Rect2(-200, -200, 400, 400),
		"roads": [PackedVector2Array([Vector2(0, 0), Vector2(0, -150)])],
		"rivers": [PackedVector2Array([Vector2(100, -200), Vector2(80, 200)])],
		"water": [{"center": Vector2(-40, 60), "radius": 12.0}],
		"buildings": [{"pos": Vector2(20, 20), "size": Vector2(8, 5), "yaw": 0.4}],
		"settlements": [{"name": "Testholm", "pos": Vector2(20, 20)}],
		"pois": [{"id": "saint_rest_thunder", "name": "Bell", "kind": "shrine", "pos": Vector3(-22, 0, 30)}],
	}
"""
	script.reload()
	var fake: Node3D = script.new()
	add_child(fake)
	var mm := Minimap.new()
	mm.setup(fake, null, null, null)
	add_child(mm)
	mm.build_now()
	check("features_path_used", mm.used_map_features)
	check("features_path_built", mm.built and mm.bounds.is_equal_approx(Rect2(-200, -200, 400, 400)))
	var feat := mm.feature_tex.get_image()
	var road_px := Vector2i(((Vector2(0, -75) - mm.bounds.position) / mm.bounds.size * Minimap.FEATURE_RES).floor())
	check("features_road_stamped", feat.get_pixelv(road_px).r > 0.5, str(feat.get_pixelv(road_px)))
	var b_px := Vector2i(((Vector2(20, 20) - mm.bounds.position) / mm.bounds.size * Minimap.FEATURE_RES).floor())
	check("features_building_stamped", feat.get_pixelv(b_px).b > 0.5)
	var empty_px := Vector2i(((Vector2(-150, -150) - mm.bounds.position) / mm.bounds.size * Minimap.FEATURE_RES).floor())
	check("features_empty_clear", feat.get_pixelv(empty_px).r < 0.01 and feat.get_pixelv(empty_px).b < 0.01)
	var h := mm.height_image.get_pixel(Minimap.HEIGHT_RES / 2, Minimap.HEIGHT_RES / 2).r
	check("features_heights", absf(h - fake.call("height_at", 0.0, 0.0)) < 0.2, "h=%f" % h)
	mm.queue_free()
	fake.queue_free()
	await _frames(2)


func _main_scene() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	add_child(main)
	await _frames(4)
	var mm := main.find_child("Minimap", true, false) as Minimap
	var wm := main.find_child("WorldMap", true, false) as WorldMap
	check("main_has_minimap", mm != null)
	check("main_has_world_map", wm != null)
	if mm == null or wm == null:
		return
	check("main_minimap_built", mm.built, "")
	print("MINIMAP build_ms=", mm.build_ms, " features_api=", mm.used_map_features,
		" terrain_maps=", mm.used_terrain_maps, " buildings=", (mm.features.get("buildings", []) as Array).size(),
		" pois=", (mm.features.get("pois", []) as Array).size())
	check("main_terrain_fast_path", mm.used_terrain_maps)
	var worst := 0.0
	for pt in [Vector2(0, 58), Vector2(-22, 30), Vector2(30, -128), Vector2(0, -190), Vector2(150, -200), Vector2(-300, 200)]:
		var px := Vector2i(((pt - mm.bounds.position) / mm.bounds.size * Minimap.HEIGHT_RES).floor())
		var hh := mm.height_image.get_pixelv(px).r
		worst = maxf(worst, absf(hh - float(main.get("world").call("height_at", pt.x, pt.y))))
	check("main_heights_match_world", worst < 0.6, "worst=%f" % worst)
	var keep := mm.bounds
	mm.bounds = Rect2(-300, -300, 600, 600)
	var crop := mm._terrain_heights()
	mm.bounds = keep
	var crop_ok := crop != null
	if crop_ok:
		var cpx := Vector2i(((Vector2(30, -128) - Vector2(-300, -300)) / 600.0 * Minimap.HEIGHT_RES).floor())
		crop_ok = absf(crop.get_pixelv(cpx).r - float(main.get("world").call("height_at", 30.0, -128.0))) < 0.8
	check("terrain_fast_path_cropped_bounds", crop_ok)
	check("main_minimap_buildings", (mm.features.get("buildings", []) as Array).size() >= 6)
	check("main_minimap_pois", (mm.features.get("pois", []) as Array).size() >= 4)
	check("main_hidden_on_title", not mm.visible)
	# Start a new game without the intro dialogue.
	main.set("_skip_intro", true)
	main.call("_on_start", true)
	await _frames(3)
	check("main_visible_in_play", mm.visible)
	check("main_objective_pell", String(mm.objective.get("id", "")) == "talk_pell", str(mm.objective))
	# Spawn (0,58) -> Pell (5,46) is ~13 m: marker inside the radius.
	check("main_objective_label", mm._obj_label.text == "Talk to Pell" and mm._dist_label.text.ends_with(" m"),
		mm._obj_label.text + " / " + mm._dist_label.text)
	# Dialogue hides it.
	Events.dialogue_started.emit()
	await _frames(1)
	check("main_hidden_in_dialogue", not mm.visible)
	Events.dialogue_ended.emit()
	await _frames(1)
	check("main_back_after_dialogue", mm.visible)
	# Full map via the real input action.
	var ev := InputEventAction.new()
	ev.action = "map"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(2)
	check("worldmap_opens_on_map", wm.is_open and wm.visible and not mm.visible)
	check("worldmap_fills_screen", wm.size.x > 400.0 and wm.map_rect().size.x > 200.0, str(wm.size))
	check("worldmap_locks_player", bool(mm.player.get("input_locked")))
	var esc := InputEventAction.new()
	esc.action = "menu"
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(2)
	check("worldmap_closes_on_esc", not wm.is_open and not wm.visible)
	check("worldmap_unlocks_player", not bool(mm.player.get("input_locked")))
	Input.parse_input_event(ev)
	await _frames(2)
	Input.parse_input_event(ev)
	await _frames(2)
	check("worldmap_toggles_on_map", not wm.is_open)
	# Tab while the map is open is swallowed (claim ticket stays shut).
	Input.parse_input_event(ev)
	await _frames(2)
	var tab := InputEventAction.new()
	tab.action = "journal"
	tab.pressed = true
	Input.parse_input_event(tab)
	await _frames(2)
	check("worldmap_blocks_ticket", wm.is_open and not mm.hud_overlay_open())
	Input.parse_input_event(ev)
	await _frames(2)
	check("worldmap_closed_again", not wm.is_open and not bool(mm.player.get("input_locked")))
	check("inputs_map_action", InputMap.has_action("map") and Inputs.label("map") != "")
	# Refresh paths.
	var t0 := Time.get_ticks_msec()
	mm.refresh_area(mm.player.global_position, 60.0)
	var area_ms := Time.get_ticks_msec() - t0
	check("refresh_area_cheap", area_ms < 250, "ms=%d" % area_ms)
	mm.refresh()
	mm.refresh()
	check("refresh_rate_limited", mm._refresh_pending)
	Game.reset()
	# Let the navmesh bake thread finish before quitting so it doesn't call
	# back into a freed world.
	var world := main.get("world") as SaintsRest
	var deadline := Time.get_ticks_msec() + 30000
	while world != null and world.nav != null and not world.nav.is_ready() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
