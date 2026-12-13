class_name WorldMap
extends Control
## Full-screen map of Saint's Rest, north up. Toggle with the "map" action
## (M); M or Esc closes it. Reuses the mini map's height/feature textures and
## shader, and draws settlements, points of interest, Kai and the objective.

var minimap: Minimap
var is_open := false

var _dim: ColorRect
var _map_rect: ColorRect
var _overlay: Control
var _material: ShaderMaterial
var _prev_locked := false
var _configured := false
## World XZ rect the map shows: the content (roads, rivers, places) plus a
## margin, squared and kept inside the terrain bounds.
var view := Rect2(-512, -512, 1024, 1024)


func setup(p_minimap: Minimap) -> void:
	minimap = p_minimap


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.02, 0.02, 0.03, 0.82)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_material = ShaderMaterial.new()
	_material.shader = Minimap.make_shader()
	_material.set_shader_parameter("circular", 0.0)
	_material.set_shader_parameter("yaw", 0.0)
	_material.set_shader_parameter("opacity", 1.0)
	_map_rect = ColorRect.new()
	_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_rect.material = _material
	add_child(_map_rect)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	# Whoever starts a dialogue owns the player's input lock from then on.
	Events.dialogue_started.connect(func() -> void: close(false))
	visible = false


func map_rect() -> Rect2:
	var side := maxf(minf(size.x, size.y) - 130.0, 120.0)
	return Rect2((size - Vector2(side, side)) * 0.5 + Vector2(0, 8), Vector2(side, side))


func world_to_screen(p: Vector2) -> Vector2:
	var r := map_rect()
	return r.position + (p - view.position) / view.size * r.size


func compute_view() -> Rect2:
	var b := minimap.bounds
	var pts := PackedVector2Array()
	var f := minimap.features
	for key in ["roads", "rivers"]:
		for line in f.get(key, []):
			if line is PackedVector2Array:
				pts.append_array(line)
	for key in ["settlements", "pois"]:
		for item in f.get(key, []):
			if item is Dictionary:
				pts.append(Minimap.xz(item.get("pos")))
	if pts.is_empty():
		return b
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var side := minf(maxf(hi.x - lo.x, hi.y - lo.y) + 90.0, minf(b.size.x, b.size.y))
	var c := (lo + hi) * 0.5
	c.x = clampf(c.x, b.position.x + side * 0.5, b.end.x - side * 0.5)
	c.y = clampf(c.y, b.position.y + side * 0.5, b.end.y - side * 0.5)
	return Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))


func can_open() -> bool:
	if minimap == null or not minimap.can_show():
		return false
	return not bool(minimap.player.get("dead"))


func open() -> void:
	if is_open or not can_open():
		return
	is_open = true
	visible = true
	minimap.suppressed = true
	_prev_locked = bool(minimap.player.get("input_locked"))
	minimap.player.set("input_locked", true)
	_configured = false


func close(restore_input: bool = true) -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	if minimap != null:
		minimap.suppressed = false
		if restore_input and minimap.player != null and is_instance_valid(minimap.player):
			minimap.player.set("input_locked", _prev_locked)


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		if is_open or can_open():
			toggle()
			get_viewport().set_input_as_handled()
	elif is_open and (event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("journal"):
		# Don't let the claim ticket open underneath the map.
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_open:
		return
	if minimap == null or not minimap.built or minimap.hud_overlay_open():
		close(false)
		return
	if not _configured:
		minimap.configure_material(_material)
		view = compute_view()
		_configured = true
	var r := map_rect()
	_map_rect.position = r.position
	_map_rect.size = r.size
	_material.set_shader_parameter("center", view.get_center())
	_material.set_shader_parameter("radius_m", view.size.x * 0.5)
	_overlay.queue_redraw()


func _draw_overlay() -> void:
	if minimap == null or not minimap.built:
		return
	var o := _overlay
	var font := get_theme_default_font()
	var r := map_rect()
	var gold := Color(0.78, 0.68, 0.45)
	o.draw_rect(r.grow(3.0), gold, false, 2.0)
	o.draw_string(font, Vector2(r.position.x, r.position.y - 16.0), "SAINT'S REST",
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, Color(0.95, 0.9, 0.78))
	var close_hint := "[%s] / [Esc] close" % Inputs.label("map")
	o.draw_string(font, Vector2(r.position.x, r.end.y + 26.0), close_hint,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color(0.85, 0.82, 0.72))
	# compass
	var n := Vector2(r.end.x - 22.0, r.position.y + 26.0)
	o.draw_colored_polygon(PackedVector2Array([n + Vector2(0, -14), n + Vector2(6, 4), n + Vector2(-6, 4)]), gold)
	o.draw_string(font, n + Vector2(-8, 20), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 14, Color(0.95, 0.9, 0.78))

	# 100 m scale bar
	var px100 := 100.0 / view.size.x * r.size.x
	var sb := Vector2(r.position.x + 18.0, r.end.y - 18.0)
	o.draw_line(sb, sb + Vector2(px100, 0), Color(0.05, 0.05, 0.06), 5.0)
	o.draw_line(sb, sb + Vector2(px100, 0), Color(0.95, 0.9, 0.78), 2.0)
	o.draw_string(font, sb + Vector2(0, -6), "100 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.9, 0.78))

	var feats := minimap.features
	for s in feats.get("settlements", []):
		if s is Dictionary:
			var at := world_to_screen(Minimap.xz(s.get("pos")))
			Minimap.draw_poi(o, {"kind": "settlement"}, at, 1.3)
			_label(o, font, at + Vector2(0, 20), String(s.get("name", "")), 13, Color(0.96, 0.92, 0.8))
	for poi in feats.get("pois", []):
		if not (poi is Dictionary):
			continue
		var at := world_to_screen(Minimap.xz(poi.get("pos")))
		Minimap.draw_poi(o, poi, at, 1.3)
		_label(o, font, at + Vector2(0, 22), String(poi.get("name", "")), 12, Color(0.92, 0.9, 0.84))

	var obj := minimap.objective
	if not obj.is_empty():
		var t: Vector3 = obj["pos"]
		var at := world_to_screen(Vector2(t.x, t.z))
		at = at.clamp(r.position + Vector2(8, 8), r.end - Vector2(8, 8))
		Minimap.draw_quest_marker(o, at, 1.5)
		var pp := minimap.player.global_position
		var dist := Vector2(t.x - pp.x, t.z - pp.z).length()
		o.draw_string(font, Vector2(r.position.x, r.end.y + 50.0),
			"Objective: %s — %d m" % [String(obj["text"]), int(round(dist))],
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, Minimap.QUEST_COLOR)

	var p := minimap.player
	if p != null and is_instance_valid(p):
		var at := world_to_screen(Vector2(p.global_position.x, p.global_position.z))
		# North-up map: same convention as the mini map with the camera yaw at 0.
		Minimap.draw_player_arrow(o, at, -p.global_rotation.y, 1.4)


func _label(o: Control, font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	if text == "":
		return
	var w := 200.0
	o.draw_string_outline(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, 4, Color(0, 0, 0, 0.8))
	o.draw_string(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, color)
