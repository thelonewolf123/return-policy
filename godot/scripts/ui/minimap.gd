class_name Minimap
extends Control
## Circular top-right mini map. The map rotates with the camera so "up" is
## where the camera looks; Kai's arrow sits in the centre. The terrain is a
## height texture shaded on the GPU (hillshade + height/slope colour + water),
## with roads, rivers and buildings rasterised once into a feature texture.
## A quest arrow on the rim points at the current objective when it is out of
## range; inside the radius a marker sits on it. Objective text and distance
## are shown underneath.

const DIAMETER := 190.0
const MARGIN := Vector2(24, 24)
const PANEL_WIDTH := 250.0
const VIEW_RADIUS := 80.0
const HEIGHT_RES := 512
const FEATURE_RES := 1024
const REFRESH_INTERVAL := 2.0
const WATER_LEVEL := -0.55
const QUEST_COLOR := Color(1.0, 0.82, 0.3)
const PLAYER_COLOR := Color(1.0, 1.0, 1.0)

const MAP_SHADER := """
shader_type canvas_item;
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D feature_tex : filter_linear, repeat_disable;
uniform vec4 bounds = vec4(-512.0, -512.0, 1024.0, 1024.0);
uniform vec2 center = vec2(0.0);
uniform float yaw = 0.0;
uniform float radius_m = 80.0;
uniform float circular = 1.0;
uniform float water_level = -0.55;
uniform vec2 texel = vec2(0.001953125);
uniform float relief = 4.0;
uniform float opacity = 0.95;

vec3 ground(float h, float slope) {
	vec3 c = mix(vec3(0.29, 0.50, 0.22), vec3(0.42, 0.63, 0.29), smoothstep(-0.5, 4.0, h));
	c = mix(c, vec3(0.56, 0.58, 0.33), smoothstep(6.0, 16.0, h));
	c = mix(c, vec3(0.52, 0.51, 0.47), smoothstep(18.0, 34.0, h));
	c = mix(c, vec3(0.88, 0.87, 0.83), smoothstep(44.0, 62.0, h));
	return mix(c, vec3(0.50, 0.50, 0.45), smoothstep(0.45, 0.95, slope) * 0.7);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float c = cos(yaw);
	float s = sin(yaw);
	vec2 w = center + radius_m * vec2(p.x * c + p.y * s, -p.x * s + p.y * c);
	vec2 uv = (w - bounds.xy) / bounds.zw;
	float h = texture(height_tex, uv).r;
	vec2 cell = bounds.zw * texel;
	float gx = (texture(height_tex, uv + vec2(texel.x, 0.0)).r - texture(height_tex, uv - vec2(texel.x, 0.0)).r) / (2.0 * cell.x);
	float gz = (texture(height_tex, uv + vec2(0.0, texel.y)).r - texture(height_tex, uv - vec2(0.0, texel.y)).r) / (2.0 * cell.y);
	vec3 n = normalize(vec3(-gx * relief, 1.0, -gz * relief));
	float shade = clamp(dot(n, normalize(vec3(-0.6, 0.8, -0.5))), 0.0, 1.0);
	vec3 col = ground(h, length(vec2(gx, gz))) * (0.5 + 0.62 * shade);
	vec4 f = texture(feature_tex, uv);
	float depth = water_level - h;
	float water = f.g;
	vec3 wcol = mix(vec3(0.36, 0.63, 0.80), vec3(0.20, 0.42, 0.66), smoothstep(0.2, 1.8, depth));
	col = mix(col, wcol, water);
	col = mix(col, vec3(0.82, 0.72, 0.50), f.r * (1.0 - 0.5 * water));
	col = mix(col, vec3(0.62, 0.36, 0.26), f.b);
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		col = vec3(0.12, 0.12, 0.13);
	}
	float a = opacity;
	if (circular > 0.5) {
		a *= 1.0 - smoothstep(1.0 - max(fwidth(r), 0.004) * 1.5, 1.0, r);
	}
	COLOR = vec4(col, a);
}
"""

var world: Node3D
var player: Node3D
var rig: Node3D
var hud: Node
var view_radius := VIEW_RADIUS
## Set by the world map while it is open.
var suppressed := false

var bounds := Rect2(-512, -512, 1024, 1024)
var features := {}
var height_image: Image
var height_tex: ImageTexture
var feature_tex: ImageTexture
var built := false
var used_map_features := false
var used_terrain_maps := false
var build_ms := 0
var objective := {}

var _map_rect: ColorRect
var _overlay: Control
var _obj_label: Label
var _dist_label: Label
var _material: ShaderMaterial
var _dialogue := false
var _refresh_cool := 0.0
var _refresh_pending := false
var _ground: Node = null
var _last_craters := 0
var _tick := 0.0


static func arrow_angle(player_pos: Vector3, target: Vector3, camera_yaw: float) -> float:
	## Screen angle of `target` seen from `player_pos` on the rotating map:
	## 0 = straight up (where the camera looks), positive = clockwise.
	var s := world_to_map(Vector2(target.x - player_pos.x, target.z - player_pos.z), camera_yaw, 1.0)
	if s.length_squared() < 1e-12:
		return 0.0
	return atan2(s.x, -s.y)


static func world_to_map(offset_xz: Vector2, camera_yaw: float, pixels_per_metre: float) -> Vector2:
	## World XZ offset from the player -> screen offset in pixels (x right,
	## y down). CameraRig convention: forward = (-sin yaw, -cos yaw),
	## right = (cos yaw, -sin yaw) in XZ.
	var c := cos(camera_yaw)
	var s := sin(camera_yaw)
	var right := offset_xz.x * c - offset_xz.y * s
	var fwd := -offset_xz.x * s - offset_xz.y * c
	return Vector2(right, -fwd) * pixels_per_metre


static func shrine_color(poi: Dictionary) -> Color:
	if poi.get("color") is Color:
		return poi["color"]
	var id := String(poi.get("id", ""))
	if id.contains("thunder"):
		return Color(0.55, 0.82, 1.0)
	if id.contains("stone"):
		return Color(0.9, 0.75, 0.45)
	return Color(0.7, 0.9, 1.0)


static func draw_poi(ci: CanvasItem, poi: Dictionary, at: Vector2, size: float = 1.0) -> void:
	var kind := String(poi.get("kind", ""))
	var dark := Color(0.05, 0.05, 0.07, 0.9)
	if kind.contains("shrine"):
		var col := shrine_color(poi)
		var attuned := (Game.state.get("shrines", []) as Array).has(String(poi.get("id", "")))
		ci.draw_circle(at, 6.5 * size, dark)
		ci.draw_circle(at, 4.5 * size, col if attuned else col.darkened(0.55))
		ci.draw_arc(at, 6.5 * size, 0.0, TAU, 20, col, 1.6 * size, true)
	elif kind.contains("npc") or kind == "pell":
		ci.draw_circle(at, 5.0 * size, dark)
		ci.draw_circle(at, 3.6 * size, Color(0.95, 0.72, 0.36))
	elif kind.contains("arena") or kind.contains("boss"):
		var red := Color(0.9, 0.3, 0.22)
		ci.draw_circle(at, 7.0 * size, Color(0.1, 0.03, 0.03, 0.85))
		ci.draw_arc(at, 7.0 * size, 0.0, TAU, 20, red, 2.0 * size, true)
		var k := 3.6 * size
		ci.draw_line(at + Vector2(-k, -k), at + Vector2(k, k), red, 2.0 * size, true)
		ci.draw_line(at + Vector2(-k, k), at + Vector2(k, -k), red, 2.0 * size, true)
	elif kind == "settlement":
		var roof := Color(0.95, 0.88, 0.7)
		ci.draw_rect(Rect2(at + Vector2(-5, -1) * size, Vector2(10, 7) * size), dark)
		ci.draw_rect(Rect2(at + Vector2(-3.8, 0) * size, Vector2(7.6, 5) * size), roof)
		ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -0.5) * size,
			at + Vector2(0, -6.5) * size, at + Vector2(6, -0.5) * size]), roof)
	else:
		ci.draw_rect(Rect2(at - Vector2(4.5, 4.5) * size, Vector2(9, 9) * size), dark)
		ci.draw_rect(Rect2(at - Vector2(3, 3) * size, Vector2(6, 6) * size), Color(0.78, 0.76, 0.7))


static func xz(v: Variant) -> Vector2:
	if v is Vector3:
		return Vector2((v as Vector3).x, (v as Vector3).z)
	if v is Vector2:
		return v
	return Vector2.ZERO


static func draw_player_arrow(ci: CanvasItem, at: Vector2, angle: float, size: float = 1.0) -> void:
	var fwd := Vector2(sin(angle), -cos(angle))
	var side := Vector2(-fwd.y, fwd.x)
	var tip := at + fwd * 9.0 * size
	var back_l := at - fwd * 6.0 * size + side * 6.5 * size
	var back_r := at - fwd * 6.0 * size - side * 6.5 * size
	var notch := at - fwd * 2.5 * size
	var outline := PackedVector2Array([tip, back_l, notch, back_r, tip])
	ci.draw_polyline(outline, Color(0.05, 0.05, 0.07), 3.0 * size, true)
	ci.draw_colored_polygon(PackedVector2Array([tip, back_l, notch]), PLAYER_COLOR)
	ci.draw_colored_polygon(PackedVector2Array([tip, notch, back_r]), Color(0.82, 0.86, 0.95))


static func draw_quest_marker(ci: CanvasItem, at: Vector2, size: float = 1.0) -> void:
	var k := 6.5 * size
	var pts := PackedVector2Array([at + Vector2(0, -k), at + Vector2(k, 0), at + Vector2(0, k), at + Vector2(-k, 0)])
	ci.draw_colored_polygon(pts, QUEST_COLOR)
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(0.2, 0.12, 0.02), 1.6 * size, true)


func setup(p_world: Node3D, p_player: Node3D, p_rig: Node3D, p_hud: Node = null) -> void:
	world = p_world
	player = p_player
	rig = p_rig
	hud = p_hud


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -(PANEL_WIDTH + MARGIN.x)
	offset_right = -MARGIN.x
	offset_top = MARGIN.y
	offset_bottom = MARGIN.y + DIAMETER + 64.0
	_build_nodes()
	Events.dialogue_started.connect(func() -> void: _dialogue = true)
	Events.dialogue_ended.connect(func() -> void: _dialogue = false)
	visible = false


func _build_nodes() -> void:
	_material = ShaderMaterial.new()
	_material.shader = make_shader()
	_map_rect = ColorRect.new()
	_map_rect.name = "Map"
	_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_rect.position = Vector2(PANEL_WIDTH - DIAMETER, 0)
	_map_rect.size = Vector2(DIAMETER, DIAMETER)
	_map_rect.material = _material
	add_child(_map_rect)
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.position = Vector2.ZERO
	_overlay.size = Vector2(PANEL_WIDTH, DIAMETER)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_obj_label = _make_label(15, QUEST_COLOR)
	_obj_label.position = Vector2(map_center().x - 120.0, DIAMETER + 8.0)
	_obj_label.size = Vector2(240, 20)
	add_child(_obj_label)
	_dist_label = _make_label(13, Color(0.9, 0.88, 0.8))
	_dist_label.position = Vector2(map_center().x - 120.0, DIAMETER + 44.0)
	_dist_label.size = Vector2(240, 18)
	add_child(_dist_label)


static func make_shader() -> Shader:
	var sh := Shader.new()
	sh.code = MAP_SHADER
	return sh


func _make_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func map_center() -> Vector2:
	return Vector2(PANEL_WIDTH - DIAMETER * 0.5, DIAMETER * 0.5)


func pixels_per_metre() -> float:
	return (DIAMETER * 0.5) / maxf(view_radius, 1.0)


func camera_yaw() -> float:
	if rig != null and is_instance_valid(rig):
		return float(rig.get("yaw"))
	return 0.0


## Applies the shared textures and bounds to another map material (world map).
func configure_material(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("height_tex", height_tex)
	mat.set_shader_parameter("feature_tex", feature_tex)
	mat.set_shader_parameter("bounds", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
	mat.set_shader_parameter("water_level", WATER_LEVEL)
	mat.set_shader_parameter("texel", Vector2(1.0 / HEIGHT_RES, 1.0 / HEIGHT_RES))


# --- visibility -----------------------------------------------------------

func hud_overlay_open() -> bool:
	if hud == null or not is_instance_valid(hud):
		return false
	if hud is CanvasLayer and not (hud as CanvasLayer).visible:
		return true
	for prop in ["_title", "_chapter", "_ticket"]:
		var node: Variant = hud.get(prop)
		if node is CanvasItem and (node as CanvasItem).visible:
			return true
	return false


func can_show() -> bool:
	return built and player != null and is_instance_valid(player) and not _dialogue and not hud_overlay_open()


# --- build ----------------------------------------------------------------

func build_now() -> void:
	if world == null or not is_instance_valid(world):
		return
	var t0 := Time.get_ticks_msec()
	features = _gather_features()
	bounds = features["bounds"]
	_build_heights()
	_build_feature_texture()
	configure_material(_material)
	built = true
	build_ms = Time.get_ticks_msec() - t0
	_ground = get_tree().get_first_node_in_group("ground_damage") if is_inside_tree() else null
	if _ground != null:
		_last_craters = int(_ground.get("craters"))


## Re-samples the whole height texture (terrain can be cratered at runtime).
## Rate-limited: extra calls inside REFRESH_INTERVAL are coalesced.
func refresh() -> void:
	if not built:
		return
	if _refresh_cool > 0.0:
		_refresh_pending = true
		return
	_refresh_cool = REFRESH_INTERVAL
	_refresh_pending = false
	_build_heights()
	configure_material(_material)


## Cheap partial refresh around a world point (used after craters).
func refresh_area(at: Vector3, radius: float) -> void:
	if not built or height_image == null:
		return
	var cell := bounds.size.x / float(HEIGHT_RES)
	var lo := Vector2i(((Vector2(at.x, at.z) - Vector2(radius, radius) - bounds.position) / cell).floor())
	var hi := Vector2i(((Vector2(at.x, at.z) + Vector2(radius, radius) - bounds.position) / cell).ceil())
	lo = lo.clamp(Vector2i.ZERO, Vector2i(HEIGHT_RES - 1, HEIGHT_RES - 1))
	hi = hi.clamp(Vector2i.ZERO, Vector2i(HEIGHT_RES - 1, HEIGHT_RES - 1))
	for py in range(lo.y, hi.y + 1):
		var z := bounds.position.y + (float(py) + 0.5) * cell
		for px in range(lo.x, hi.x + 1):
			var x := bounds.position.x + (float(px) + 0.5) * cell
			height_image.set_pixel(px, py, Color(_height(x, z), 0, 0, 1))
	height_tex.update(height_image)


func _height(x: float, z: float) -> float:
	if world.has_method("height_at"):
		return float(world.call("height_at", x, z))
	return 0.0


func _build_heights() -> void:
	var fast := _terrain_heights()
	used_terrain_maps = fast != null
	if fast != null:
		_set_height_image(fast)
		return
	var cell := bounds.size.x / float(HEIGHT_RES)
	var cell_z := bounds.size.y / float(HEIGHT_RES)
	var data := PackedFloat32Array()
	data.resize(HEIGHT_RES * HEIGHT_RES)
	var i := 0
	for py in HEIGHT_RES:
		var z := bounds.position.y + (float(py) + 0.5) * cell_z
		for px in HEIGHT_RES:
			data[i] = _height(bounds.position.x + (float(px) + 0.5) * cell, z)
			i += 1
	_set_height_image(Image.create_from_data(HEIGHT_RES, HEIGHT_RES, false, Image.FORMAT_RF, data.to_byte_array()))


func _set_height_image(img: Image) -> void:
	img.convert(Image.FORMAT_RH)
	height_image = img
	if height_tex == null:
		height_tex = ImageTexture.create_from_image(img)
	else:
		height_tex.update(img)


## Fast path: copy Terrain3D's region height maps straight into an image on
## the terrain's own vertex grid, cropped to the map bounds, then resized to
## HEIGHT_RES (a no-op for Saint's Rest: 1024 m at 2 m spacing). Returns null
## when there is no ready Terrain3D.
func _terrain_heights() -> Image:
	var terrain: Variant = world.get("terrain")
	if not (terrain is Terrain3D) or not bool(world.get("terrain_ready")):
		return null
	var t3d := terrain as Terrain3D
	if t3d.data == null:
		return null
	var spacing := maxf(float(t3d.vertex_spacing), 0.01)
	var w := int(round(bounds.size.x / spacing))
	var h := int(round(bounds.size.y / spacing))
	if w < 2 or h < 2 or w > 8192 or h > 8192:
		return null
	var rs := int(t3d.region_size)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RF)
	var copied := 0
	for loc in t3d.data.get_region_locations():
		var region := t3d.data.get_region(loc)
		if region == null:
			continue
		var src := region.get_map(Terrain3DRegion.TYPE_HEIGHT)
		if src == null or src.is_empty():
			continue
		if src.get_format() != Image.FORMAT_RF:
			src = src.duplicate() as Image
			src.convert(Image.FORMAT_RF)
		var origin := Vector2(loc) * float(rs) * spacing
		var dst := Vector2i(((origin - bounds.position) / spacing).round())
		img.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), dst)
		copied += 1
	if copied == 0:
		return null
	if w != HEIGHT_RES or h != HEIGHT_RES:
		img.resize(HEIGHT_RES, HEIGHT_RES, Image.INTERPOLATE_BILINEAR)
	return img


func _gather_features() -> Dictionary:
	var out := {
		"bounds": Rect2(-512, -512, 1024, 1024), "roads": [], "rivers": [], "water": [],
		"buildings": [], "settlements": [], "pois": [],
	}
	used_map_features = world.has_method("map_features")
	if used_map_features:
		var f: Variant = world.call("map_features")
		if f is Dictionary:
			for key in out.keys():
				if (f as Dictionary).has(key):
					out[key] = (f as Dictionary)[key]
		var b: Variant = out["bounds"]
		if not (b is Rect2) or (b as Rect2).size.x <= 0.0:
			out["bounds"] = Rect2(-512, -512, 1024, 1024)
		else:
			# The height and feature textures are square, so square the bounds
			# around the playable area (keeps metres-per-pixel equal on both axes).
			var r := b as Rect2
			var side := maxf(r.size.x, r.size.y)
			out["bounds"] = Rect2(r.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
		return out
	# Fallback: derive what SaintsRest exposes today.
	var half := 512.0
	if world.get("half") != null:
		half = float(world.get("half"))
	out["bounds"] = Rect2(-half, -half, half * 2.0, half * 2.0)
	var roads: Variant = world.get("roads")
	if roads is Array:
		out["roads"] = (roads as Array).duplicate()
	var river: Variant = world.get("river")
	if river is PackedVector2Array:
		out["rivers"] = [river]
	out["water"] = [{"center": SaintsRest.POND, "radius": 14.0}]
	out["buildings"] = _scan_buildings()
	out["settlements"] = [
		{"name": "West Village", "pos": Vector2(-92, 4)},
		{"name": "East Village", "pos": Vector2(70, -30)},
	]
	var pois: Array = []
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group("interactable"):
			if node is Shrine:
				var s := node as Shrine
				pois.append({"id": s.shrine_id, "name": s.display_name, "kind": "shrine",
					"pos": s.global_position, "color": s.theme})
			elif node is Pell:
				pois.append({"id": "pell", "name": "Pell", "kind": "npc", "pos": (node as Node3D).global_position})
	pois.append({"id": "abbey", "name": "Ruined Abbey", "kind": "landmark", "pos": SaintsRest.ABBEY})
	pois.append({"id": "arena", "name": "Thornwarden's Arena", "kind": "arena", "pos": SaintsRest.ARENA})
	out["pois"] = pois
	return out


func _scan_buildings() -> Array:
	var list: Array = []
	for root in world.get_children():
		if not (root is Node3D) or not (String(root.name).begins_with("Village") or String(root.name) == "Abbey"):
			continue
		for child in root.get_children():
			if not (child is Node3D):
				continue
			var path := String(child.scene_file_path)
			if not (path.contains("/buildings/") or path.contains("bell_tower") or path.contains("well.")):
				continue
			var n3 := child as Node3D
			var box := ModelKit.measure(n3)
			var s := n3.scale.x
			var c := n3.global_transform * box.get_center()
			list.append({"pos": Vector2(c.x, c.z), "size": Vector2(box.size.x, box.size.z) * s,
				"yaw": n3.global_rotation.y})
	return list


func _build_feature_texture() -> void:
	var img := Image.create_empty(FEATURE_RES, FEATURE_RES, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	for r in features.get("rivers", []):
		if r is PackedVector2Array:
			_stamp_polyline(img, r, 6.0, 1)
	for w in features.get("water", []):
		if w is Dictionary:
			_stamp_disc(img, xz(w.get("center")), float(w.get("radius", 8.0)), 1)
	for road in features.get("roads", []):
		if road is PackedVector2Array:
			_stamp_polyline(img, road, 2.2, 0)
	for poi in features.get("pois", []):
		if poi is Dictionary and String(poi.get("kind", "")).contains("arena"):
			_stamp_disc(img, xz(poi.get("pos")), 27.0, 0, 0.55)
	for b in features.get("buildings", []):
		if b is Dictionary:
			_stamp_box(img, xz(b.get("pos")), Vector2(b.get("size", Vector2(4, 4))),
				float(b.get("yaw", 0.0)), 2)
	if feature_tex == null:
		feature_tex = ImageTexture.create_from_image(img)
	else:
		feature_tex.update(img)


func _feat_px(p: Vector2) -> Vector2:
	return (p - bounds.position) / bounds.size * float(FEATURE_RES)


func _put(img: Image, x: int, y: int, channel: int, cov: float) -> void:
	if cov <= 0.0 or x < 0 or y < 0 or x >= FEATURE_RES or y >= FEATURE_RES:
		return
	var col := img.get_pixel(x, y)
	if cov > col[channel]:
		col[channel] = cov
		img.set_pixel(x, y, col)


func _stamp_polyline(img: Image, pts: PackedVector2Array, half_width: float, channel: int) -> void:
	var scale := float(FEATURE_RES) / bounds.size.x
	var hw := maxf(half_width * scale, 0.6)
	for i in range(pts.size() - 1):
		var a := _feat_px(pts[i])
		var b := _feat_px(pts[i + 1])
		var lo := (a.min(b) - Vector2(hw + 1, hw + 1)).floor()
		var hi := (a.max(b) + Vector2(hw + 1, hw + 1)).ceil()
		var ab := b - a
		var len2 := maxf(ab.length_squared(), 0.0001)
		for y in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				var p := Vector2(x + 0.5, y + 0.5)
				var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				_put(img, x, y, channel, clampf(hw + 0.5 - d, 0.0, 1.0))


func _stamp_disc(img: Image, center: Vector2, radius: float, channel: int, strength: float = 1.0) -> void:
	var c := _feat_px(center)
	var r := radius * float(FEATURE_RES) / bounds.size.x
	for y in range(int(c.y - r - 1), int(c.y + r + 2)):
		for x in range(int(c.x - r - 1), int(c.x + r + 2)):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			_put(img, x, y, channel, clampf(r + 0.5 - d, 0.0, 1.0) * strength)


func _stamp_box(img: Image, center: Vector2, size: Vector2, yaw: float, channel: int) -> void:
	var scale := float(FEATURE_RES) / bounds.size.x
	var c := _feat_px(center)
	var half := size * 0.5 * scale
	var reach := half.length() + 1.0
	var cy := cos(yaw)
	var sy := sin(yaw)
	for y in range(int(c.y - reach), int(c.y + reach) + 1):
		for x in range(int(c.x - reach), int(c.x + reach) + 1):
			var d := Vector2(x + 0.5, y + 0.5) - c
			# Node3D yaw: local X = (cos, -sin), local Z = (sin, cos) in world XZ.
			var lx := d.x * cy - d.y * sy
			var lz := d.x * sy + d.y * cy
			var cov := minf(clampf(half.x + 0.5 - absf(lx), 0.0, 1.0), clampf(half.y + 0.5 - absf(lz), 0.0, 1.0))
			_put(img, x, y, channel, cov)


# --- runtime --------------------------------------------------------------

func _process(delta: float) -> void:
	_tick += delta
	if not built and world != null and is_instance_valid(world) and world.is_inside_tree():
		build_now()
	if not built:
		visible = false
		return
	_refresh_cool = maxf(0.0, _refresh_cool - delta)
	if _refresh_pending and _refresh_cool <= 0.0:
		refresh()
	if _ground != null and is_instance_valid(_ground):
		var n := int(_ground.get("craters"))
		if n != _last_craters:
			_last_craters = n
			if used_terrain_maps:
				refresh()
			elif player != null and is_instance_valid(player):
				refresh_area(player.global_position, 60.0)
	objective = QuestTracker.current_objective(Game.state)
	visible = can_show() and not suppressed
	if not visible:
		return
	var center := player.global_position
	_material.set_shader_parameter("center", Vector2(center.x, center.z))
	_material.set_shader_parameter("yaw", camera_yaw())
	_material.set_shader_parameter("radius_m", view_radius)
	if objective.is_empty():
		_obj_label.text = ""
		_dist_label.text = ""
	else:
		var target: Vector3 = objective["pos"]
		var dist := Vector2(target.x - center.x, target.z - center.z).length()
		_obj_label.text = String(objective["text"])
		_dist_label.text = "%d m" % int(round(dist))
		# Keep the distance line just under the (possibly wrapped) objective text.
		_dist_label.position.y = _obj_label.position.y + maxf(_obj_label.get_minimum_size().y, 20.0) + 1.0
	_overlay.queue_redraw()


func _draw() -> void:
	# Backing disc behind the shaded map.
	draw_circle(map_center(), DIAMETER * 0.5 + 4.0, Color(0.04, 0.04, 0.06, 0.75))


func _draw_overlay() -> void:
	if not built or player == null or not is_instance_valid(player):
		return
	var o := _overlay
	var c := map_center()
	var radius := DIAMETER * 0.5
	var yaw := camera_yaw()
	var ppm := pixels_per_metre()
	var ppos := player.global_position
	var font := get_theme_default_font()

	for s in features.get("settlements", []):
		if s is Dictionary:
			var at := c + world_to_map(xz(s.get("pos")) - Vector2(ppos.x, ppos.z), yaw, ppm)
			if at.distance_to(c) < radius - 8.0:
				draw_poi(o, {"kind": "settlement"}, at, 0.9)
	for poi in features.get("pois", []):
		if not (poi is Dictionary):
			continue
		var at := c + world_to_map(xz(poi.get("pos")) - Vector2(ppos.x, ppos.z), yaw, ppm)
		if at.distance_to(c) < radius - 7.0:
			draw_poi(o, poi, at, 0.95)

	# Rim and north marker.
	o.draw_arc(c, radius, 0.0, TAU, 64, Color(0.78, 0.68, 0.45, 0.95), 2.5, true)
	o.draw_arc(c, radius + 2.0, 0.0, TAU, 64, Color(0.05, 0.05, 0.06, 0.8), 1.5, true)
	var na := arrow_angle(Vector3.ZERO, Vector3(0, 0, -1), yaw)
	var npos := c + Vector2(sin(na), -cos(na)) * radius
	o.draw_circle(npos, 8.5, Color(0.08, 0.08, 0.1, 0.95))
	o.draw_arc(npos, 8.5, 0.0, TAU, 16, Color(0.78, 0.68, 0.45), 1.2, true)
	o.draw_string(font, npos + Vector2(-8, 4.5), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 12, Color(0.95, 0.9, 0.78))

	# Quest objective: marker inside the radius, arrow on the rim outside it.
	if not objective.is_empty():
		var target: Vector3 = objective["pos"]
		var rel := world_to_map(Vector2(target.x - ppos.x, target.z - ppos.z), yaw, ppm)
		if rel.length() <= radius - 9.0:
			draw_quest_marker(o, c + rel, 1.0)
		else:
			var a := arrow_angle(ppos, target, yaw)
			var dir := Vector2(sin(a), -cos(a))
			var side := Vector2(-dir.y, dir.x)
			var pulse := 1.0 + sin(_tick * 5.0) * 0.08
			var base := c + dir * (radius - 15.0)
			var tip := c + dir * (radius + 6.0 * pulse)
			var tri := PackedVector2Array([tip, base + side * 8.5 * pulse, base - side * 8.5 * pulse])
			o.draw_colored_polygon(tri, QUEST_COLOR)
			tri.append(tri[0])
			o.draw_polyline(tri, Color(0.2, 0.12, 0.02), 1.8, true)

	# Kai in the centre, facing his model's yaw relative to the camera.
	draw_player_arrow(o, c, yaw - player.global_rotation.y, 1.0)
