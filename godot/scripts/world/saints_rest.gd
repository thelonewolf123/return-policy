class_name SaintsRest
extends Node3D
## Chapter one region, rebuilt in the reference's vibrant anime style:
## smooth vertex-coloured terrain, shader grass, layered trees, a river and a
## pond, a windmill village and the ruined abbey before the boss arena.

const SIZE := 1024.0
const CELL := 4.0
const SAMPLES := 257
const HALF := 512.0
const WATER_Y := -0.55
const ARENA := Vector3(0, 0, -190)
const SPAWN := Vector3(0, 0, 58)
const ABBEY := Vector3(0, 0, -150)
const POND := Vector2(-40, 88)
const TERRAIN_SPACING := 2.0
const TERRAIN_SIZE := 512
const TERRAIN_ORIGIN := Vector3(-512, 0, -512)

var cell := CELL
var samples := SAMPLES
var half := HALF
var terrain: Terrain3D
var terrain_ready := false
var nav: WorldNav

var clearings := [
	{"p": Vector2(0, 58), "r": 18.0, "h": 1.0},
	{"p": Vector2(-22, 30), "r": 10.0, "h": 1.2},
	{"p": Vector2(30, -128), "r": 10.0, "h": 1.6},
	{"p": Vector2(0, -190), "r": 31.0, "h": 0.2},
	{"p": Vector2(0, -150), "r": 16.0, "h": 1.0},
	{"p": Vector2(-92, 4), "r": 26.0, "h": 1.6},
	{"p": Vector2(70, -30), "r": 24.0, "h": 2.0},
	{"p": Vector2(5, 46), "r": 8.0, "h": 1.0},
]

var river := PackedVector2Array([
	Vector2(232, -255), Vector2(196, -170), Vector2(158, -96), Vector2(122, -18),
	Vector2(92, 52), Vector2(74, 120), Vector2(56, 190), Vector2(34, 255),
])

var roads: Array[PackedVector2Array] = []

var _rng := RandomNumberGenerator.new()
var _height_tex: ImageTexture
var _water_mat: ShaderMaterial


func _ready() -> void:
	name = "SaintsRest"
	_rng.seed = 90210
	roads = [
		PackedVector2Array([Vector2(0, 58), Vector2(-10, 44), Vector2(-22, 30), Vector2(-56, 16), Vector2(-92, 4)]),
		PackedVector2Array([Vector2(0, 58), Vector2(18, 40), Vector2(38, 18), Vector2(56, -6), Vector2(70, -30)]),
		PackedVector2Array([Vector2(-92, 4), Vector2(-64, -40), Vector2(-30, -92), Vector2(0, -136), Vector2(0, -190)]),
		PackedVector2Array([Vector2(70, -30), Vector2(70, -72), Vector2(50, -104), Vector2(30, -128)]),
		PackedVector2Array([Vector2(70, -30), Vector2(96, -28), Vector2(118, -20), Vector2(140, -16)]),
	]
	_build_lighting()
	_build_terrain()
	_build_water()
	_build_props()
	_build_villages()
	_build_abbey()
	_build_arena_dressing()
	_build_clouds()
	_build_navigation()


func _build_clouds() -> void:
	var root := Node3D.new()
	root.name = "Clouds"
	add_child(root)
	for i in 14:
		var a := TAU * float(i) / 14.0 + _rng.randf_range(-0.2, 0.2)
		var r := _rng.randf_range(90.0, 240.0)
		var cloud := Node3D.new()
		cloud.position = Vector3(cos(a) * r, _rng.randf_range(38.0, 58.0), sin(a) * r)
		root.add_child(cloud)
		for k in 4:
			var puff := MeshKit.sphere(_rng.randf_range(3.0, 6.0), Color(1, 1, 1, 0.86),
				Vector3(k * 4.0 - 6.0, _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1.5, 1.5)), 7)
			puff.material_override = MeshKit.mat(Color(1, 1, 1, 0.86), 0.0, 0.86, true)
			cloud.add_child(puff)


# --- height ---------------------------------------------------------------

func _dist_polyline(p: Vector2, pts: PackedVector2Array) -> float:
	var best := 99999.0
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _river_width(t: float) -> float:
	return 6.0 + sin(t * 7.0 + 1.2) * 1.6 + sin(t * 3.0) * 1.0


func _compute_height(x: float, z: float) -> float:
	var h := 1.1
	h += sin(x * 0.013) * cos(z * 0.017) * 3.0
	h += sin((x + z) * 0.0075) * 2.2
	h += sin(x * 0.031 + 1.3) * cos(z * 0.027) * 0.7
	h += maxf(0.0, (-z - 110.0) / 150.0) * 5.0

	# Procedural enclosing mountains: the map itself rises into a ridge, so the
	# Terrain3D surface and its collision are the horizon instead of cone props.
	var radial := Vector2(x, z).length()
	if radial > 260.0:
		var ridge := smoothstep(260.0, 500.0, radial)
		var peak := 52.0 + sin(x * 0.018) * 15.0 + cos(z * 0.014) * 11.0
		peak += sin((x + z) * 0.007) * 10.0
		h += ridge * ridge * maxf(peak, 8.0)

	for c in clearings:
		var p: Vector2 = c["p"]
		var d := Vector2(x - p.x, z - p.y).length()
		var r := float(c["r"])
		if d < r:
			var w := clampf(1.0 - d / r, 0.0, 1.0)
			w = w * w * (3.0 - 2.0 * w)
			h = lerpf(h, float(c["h"]), w)

	var d_river := _dist_polyline(Vector2(x, z), river)
	if d_river < 22.0:
		var t := clampf((22.0 - d_river) / 15.0, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		h = lerpf(h, WATER_Y - 1.7, t)

	var d_pond := Vector2(x - POND.x, z - POND.y).length()
	if d_pond < 21.0:
		var t2 := clampf((21.0 - d_pond) / 15.0, 0.0, 1.0)
		t2 = t2 * t2 * (3.0 - 2.0 * t2)
		h = lerpf(h, WATER_Y - 1.5, t2)
	return h


func height_at(x: float, z: float) -> float:
	if terrain_ready and terrain != null and terrain.data != null:
		var surface := terrain.data.get_surface_height(Vector3(x, 0.0, z))
		if surface == surface:
			return surface
	return _compute_height(x, z)


func _slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 2.0, z) - height_at(x - 2.0, z)
	var dz := height_at(x, z + 2.0) - height_at(x, z - 2.0)
	return sqrt(dx * dx + dz * dz) / 4.0


# --- colours and roads ----------------------------------------------------

func _road_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := 9999.0
	for path in roads:
		best = minf(best, _dist_polyline(p, path))
	return best


func _ground_color(x: float, z: float, h: float, slope: float) -> Color:
	var d_arena := Vector2(x - ARENA.x, z - ARENA.z).length()
	if d_arena < 27.0:
		return Color("#5d4a37")
	if d_arena < 33.0:
		return Color("#6f5a41")
	var d_river := _dist_polyline(Vector2(x, z), river)
	var d_pond := Vector2(x - POND.x, z - POND.y).length()
	if d_river < 10.0 or d_pond < 14.0:
		return Color("#c9b47c")
	if d_river < 16.0 or d_pond < 18.0:
		return Color("#a7a267")
	var d_road := _road_dist(x, z)
	if d_road < 2.1:
		return Color("#b3a06d")
	if d_road < 3.6:
		return Color("#a09a62").lerp(Color("#6f9a45"), 0.35)
	if h > 34.0:
		return Color("#d9d6c8").lerp(Color("#8f948c"), clampf((h - 34.0) / 30.0, 0.0, 1.0))
	if slope > 0.55:
		return Color("#7f8a72")
	if slope > 0.36:
		return Color("#5f8a45")
	var n := sin(x * 0.08 + z * 0.06) * 0.5 + sin(x * 0.23 - z * 0.19) * 0.25
	var base := Color("#477d35").lerp(Color("#6da34a"), clampf(n * 0.5 + 0.55, 0.0, 1.0))
	var dry := Color("#8c9450")
	var dryness := clampf((h - 3.0) / 10.0, 0.0, 0.35)
	return base.lerp(dry, dryness)


func _density_at(x: float, z: float, h: float) -> float:
	if h < WATER_Y + 0.3:
		return 0.0
	if _dist_polyline(Vector2(x, z), river) < 11.0:
		return 0.0
	if Vector2(x - POND.x, z - POND.y).length() < 15.0:
		return 0.0
	if _road_dist(x, z) < 2.7:
		return 0.0
	if Vector2(x - ARENA.x, z - ARENA.z).length() < 30.0:
		return 0.0
	for c in clearings:
		var p: Vector2 = c["p"]
		if Vector2(x - p.x, z - p.y).length() < float(c["r"]) * 0.9:
			return 0.45
	return 1.0


# --- terrain --------------------------------------------------------------

func _build_terrain() -> void:
	terrain = Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.free_editor_textures = false
	add_child(terrain)
	terrain.region_size = Terrain3D.SIZE_512
	terrain.vertex_spacing = TERRAIN_SPACING
	terrain.material.world_background = Terrain3DMaterial.NONE
	terrain.material.show_colormap = true
	terrain.collision.mode = Terrain3DCollision.FULL_GAME
	terrain.collision.layer = 1
	terrain.collision.mask = 0

	var height_img := Image.create_empty(TERRAIN_SIZE, TERRAIN_SIZE, false, Image.FORMAT_RF)
	var color_img := Image.create_empty(TERRAIN_SIZE, TERRAIN_SIZE, false, Image.FORMAT_RGBA8)
	for py in TERRAIN_SIZE:
		var z := TERRAIN_ORIGIN.z + float(py) * TERRAIN_SPACING
		for px in TERRAIN_SIZE:
			var x := TERRAIN_ORIGIN.x + float(px) * TERRAIN_SPACING
			var h := _compute_height(x, z)
			height_img.set_pixel(px, py, Color(h, 0, 0, 1))
			color_img.set_pixel(px, py, _ground_color(x, z, h, _slope_at(x, z)))
	terrain.data.import_images([height_img, null, color_img], TERRAIN_ORIGIN, 0.0, 1.0)
	terrain_ready = true

	# Safety net so nothing can ever fall out of the exported region.
	var floor_body := StaticBody3D.new()
	floor_body.name = "TerrainSafetyFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	floor_body.position = Vector3(0, -14.0, 0)
	var fcol := CollisionShape3D.new()
	var fshape := BoxShape3D.new()
	fshape.size = Vector3(900, 2, 900)
	fcol.shape = fshape
	floor_body.add_child(fcol)
	add_child(floor_body)


func _build_navigation() -> void:
	nav = WorldNav.new()
	nav.name = "WorldNav"
	add_child(nav)
	nav.setup(terrain, self, AABB(Vector3(-HALF, -12.0, -HALF), Vector3(SIZE, 48.0, SIZE)))
	nav.bake.call_deferred()


func refresh_terrain_visuals() -> void:
	_height_tex = null
	var grass := get_node_or_null("Props/Grass") as Grass
	if grass != null:
		grass.set_height_map(height_texture())


func height_texture() -> ImageTexture:
	if _height_tex != null:
		return _height_tex
	var data := PackedByteArray()
	data.resize(SAMPLES * SAMPLES * 4)
	for j in SAMPLES:
		for i in SAMPLES:
			var idx := j * SAMPLES + i
			var off := idx * 4
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var h := height_at(x, z)
			data.encode_half(off, h)
			data.encode_half(off + 2, _density_at(x, z, h))
	var img := Image.create_from_data(SAMPLES, SAMPLES, false, Image.FORMAT_RGH, data)
	_height_tex = ImageTexture.create_from_image(img)
	return _height_tex


# --- water ----------------------------------------------------------------

func _water_material() -> ShaderMaterial:
	if _water_mat != null:
		return _water_mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;
uniform vec4 shallow : source_color = vec4(0.38, 0.78, 0.86, 1.0);
uniform vec4 deep : source_color = vec4(0.07, 0.36, 0.56, 1.0);
uniform float wave_amount = 0.07;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 0.55 + TIME * 1.3) * wave_amount
		+ sin(wpos.z * 0.7 - TIME * 1.1) * wave_amount * 0.7;
}
void fragment() {
	float ripple = sin(wpos.x * 0.35 + wpos.z * 0.28 + TIME * 0.9) * 0.5 + 0.5;
	float sparkle = smoothstep(0.88, 0.98, sin(wpos.x * 1.3 + TIME * 2.0) * 0.5
		+ sin(wpos.z * 1.1 - TIME * 1.7) * 0.5);
	vec3 col = mix(deep.rgb, shallow.rgb, ripple * 0.65 + 0.2);
	ALBEDO = col;
	EMISSION = col * (0.07 + sparkle * 0.35);
	ALPHA = 0.84;
	ROUGHNESS = 0.08;
	METALLIC = 0.12;
	SPECULAR = 0.7;
}
"""
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = sh
	return _water_mat


func _build_water() -> void:
	var root := Node3D.new()
	root.name = "Water"
	add_child(root)

	# River ribbon.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	for i in river.size():
		var p := river[i]
		var prev := river[maxi(i - 1, 0)]
		var next := river[mini(i + 1, river.size() - 1)]
		var tangent := (next - prev).normalized()
		var perp := Vector2(-tangent.y, tangent.x)
		var w := _river_width(float(i) / float(river.size() - 1))
		var left := p + perp * w
		var right := p - perp * w
		verts.append(Vector3(left.x, WATER_Y, left.y))
		verts.append(Vector3(right.x, WATER_Y, right.y))
		st.set_uv(Vector2(0.0, float(i) * 0.4))
		st.add_vertex(Vector3(left.x, WATER_Y, left.y))
		st.set_uv(Vector2(1.0, float(i) * 0.4))
		st.add_vertex(Vector3(right.x, WATER_Y, right.y))
	for i in river.size() - 1:
		var a := i * 2
		var b := a + 1
		var c := a + 2
		var d := a + 3
		st.add_index(a)
		st.add_index(b)
		st.add_index(c)
		st.add_index(b)
		st.add_index(d)
		st.add_index(c)
	var river_mi := MeshInstance3D.new()
	river_mi.name = "River"
	river_mi.mesh = st.commit()
	river_mi.material_override = _water_material()
	river_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(river_mi)

	# Pond.
	var disc := CylinderMesh.new()
	disc.top_radius = 14.0
	disc.bottom_radius = 14.0
	disc.height = 0.12
	disc.radial_segments = 28
	disc.rings = 1
	var pond := MeshInstance3D.new()
	pond.name = "Pond"
	pond.mesh = disc
	pond.material_override = _water_material()
	pond.position = Vector3(POND.x, WATER_Y - 0.02, POND.y)
	pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pond)

	_build_bridge(root)


func _build_bridge(root: Node3D) -> void:
	var at := Vector3(121, WATER_Y, -20)
	var bridge := Node3D.new()
	bridge.position = at
	root.add_child(bridge)
	var wood := Color("#8a6240")
	var wood_dark := Color("#6b4a30")
	for i in 13:
		var x := -12.0 + i * 2.0
		var lift := sin((float(i) / 12.0) * PI) * 0.55
		bridge.add_child(MeshKit.box(Vector3(1.9, 0.16, 3.6), wood, Vector3(x, 1.7 + lift, 0)))
		if i % 3 == 0:
			for side in [-1.0, 1.0]:
				bridge.add_child(MeshKit.cyl(0.12, 1.7 + lift, wood_dark, Vector3(x, (1.7 + lift) * 0.5, 1.7 * side), 4))
	for side in [-1.0, 1.0]:
		bridge.add_child(MeshKit.box(Vector3(24.0, 0.14, 0.14), wood_dark, Vector3(0, 2.9, 1.75 * side)))
		for i in 5:
			bridge.add_child(MeshKit.cyl(0.07, 1.0, wood_dark, Vector3(-10.0 + i * 5.0, 2.45, 1.72 * side), 4))
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(25.0, 0.8, 3.8)
	col.shape = shape
	col.position = Vector3(0, 1.55, 0)
	body.add_child(col)
	bridge.add_child(body)


# --- lighting -------------------------------------------------------------

func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, 38, 0)
	sun.light_energy = 1.05
	sun.light_color = Color("#fff1d4")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#3f80c9")
	sky_mat.sky_horizon_color = Color("#b9dcf0")
	sky_mat.ground_horizon_color = Color("#8fb270")
	sky_mat.ground_bottom_color = Color("#46603c")
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_bloom = 0.06
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.35
	env.ssao_power = 1.4
	env.fog_enabled = true
	env.fog_light_color = Color("#c6dfee")
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.25
	env.fog_aerial_perspective = 0.4
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


# --- trees and props ------------------------------------------------------

func _xf(pos: Vector3, scale: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(scale), pos)


func _build_props() -> void:
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)

	var common := [
		"res://assets/models/nature/CommonTree_1.gltf",
		"res://assets/models/nature/CommonTree_2.gltf",
		"res://assets/models/nature/CommonTree_3.gltf",
		"res://assets/models/nature/CommonTree_4.gltf",
		"res://assets/models/nature/CommonTree_5.gltf",
	]
	for path in common:
		_scatter_asset(root, path, 118, 0.85, 1.3, true)

	var pines := [
		"res://assets/models/nature/Pine_1.gltf",
		"res://assets/models/nature/Pine_2.gltf",
		"res://assets/models/nature/Pine_3.gltf",
		"res://assets/models/nature/Pine_4.gltf",
		"res://assets/models/nature/Pine_5.gltf",
	]
	for path in pines:
		_scatter_asset(root, path, 54, 0.8, 1.25, true)

	for i in 3:
		_scatter_asset(root, "res://assets/models/nature/TwistedTree_%d.gltf" % (i + 1), 34, 0.85, 1.35, true)
	for i in 2:
		_scatter_asset(root, "res://assets/models/nature/DeadTree_%d.gltf" % (i + 1), 26, 0.8, 1.3, true)

	_scatter_asset(root, "res://assets/models/nature/Bush_Common.gltf", 120, 0.7, 1.3, false, false)
	_scatter_asset(root, "res://assets/models/nature/Bush_Common_Flowers.gltf", 120, 0.7, 1.3, false, false)
	for i in 3:
		_scatter_asset(root, "res://assets/models/nature/Rock_Medium_%d.gltf" % (i + 1), 65, 0.7, 1.5, false)
		_scatter_asset(root, "res://assets/models/nature/Pebble_Round_%d.gltf" % (i + 1), 24, 0.7, 1.4, false, false)

	for path in [
		"res://assets/models/nature/Fern_1.gltf",
		"res://assets/models/nature/Plant_1_Big.gltf",
		"res://assets/models/nature/Plant_7_Big.gltf",
		"res://assets/models/nature/Clover_1.gltf",
	]:
		_scatter_asset(root, path, 40, 0.8, 1.4, false, false)

	_scatter_asset(root, "res://assets/models/nature/Flower_3_Group.gltf", 60, 0.8, 1.3, false, false)
	_scatter_asset(root, "res://assets/models/nature/Flower_4_Group.gltf", 60, 0.8, 1.3, false, false)
	_scatter_asset(root, "res://assets/models/nature/Mushroom_Common.gltf", 18, 0.8, 1.4, false, false)
	_scatter_asset(root, "res://assets/models/nature/Mushroom_Laetiporus.gltf", 18, 0.8, 1.4, false, false)

	var grass := Grass.new()
	grass.name = "Grass"
	root.add_child(grass)
	var blades := 110000
	grass.setup(self, blades)


func _scatter_asset(parent: Node, path: String, count: int, s_min: float, s_max: float,
		tree: bool = true, shadow: bool = true) -> void:
	var xforms := _places(count, s_min, s_max, tree)
	if xforms.is_empty():
		return
	ModelKit.scatter(parent, path, xforms, shadow)
	if tree or path.contains("Rock") or path.contains("Pebble"):
		_add_scatter_colliders(parent, path, xforms, tree)


func _add_scatter_colliders(parent: Node, path: String, xforms: Array[Transform3D], tree: bool) -> void:
	var body := StaticBody3D.new()
	body.name = "Colliders_" + path.get_file().get_basename()
	body.collision_layer = 16
	body.collision_mask = 0
	parent.add_child(body)
	for xf in xforms:
		var s := xf.basis.get_scale().x
		var shape := BoxShape3D.new()
		var col := CollisionShape3D.new()
		if tree:
			shape.size = Vector3(0.55, 3.4, 0.55) * s
			col.position = xf.origin + Vector3.UP * 1.7 * s
		else:
			shape.size = Vector3(1.5, 1.1, 1.5) * s
			col.position = xf.origin + Vector3.UP * 0.5 * s
		col.shape = shape
		col.rotation.y = xf.basis.get_euler().y
		body.add_child(col)


func _places(count: int, s_min: float, s_max: float, tree: bool) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var tries := 0
	while out.size() < count and tries < count * 25:
		tries += 1
		var x := _rng.randf_range(-HALF + 12.0, HALF - 12.0)
		var z := _rng.randf_range(-HALF + 12.0, HALF - 12.0)
		if not _ground_ok(x, z, tree):
			continue
		var s := _rng.randf_range(s_min, s_max)
		var y := height_at(x, z)
		out.append(Transform3D(Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s), Vector3(x, y, z)))
	return out


func _ground_ok(x: float, z: float, tree: bool) -> bool:
	if _road_dist(x, z) < (5.5 if tree else 3.0):
		return false
	if _dist_polyline(Vector2(x, z), river) < (24.0 if tree else 13.0):
		return false
	if Vector2(x - POND.x, z - POND.y).length() < (22.0 if tree else 17.0):
		return false
	if Vector2(x - ARENA.x, z - ARENA.z).length() < (34.0 if tree else 30.0):
		return false
	if _is_town(x, z):
		return false
	if _slope_at(x, z) > (0.72 if tree else 0.8):
		return false
	if tree:
		var density := 0.45 + 0.3 * sin(x * 0.012 + 1.0) * cos(z * 0.009)
		if _rng.randf() > density:
			return false
	return true


func _is_town(x: float, z: float) -> bool:
	for c in clearings:
		var p: Vector2 = c["p"]
		var r := float(c["r"])
		if r >= 8.0 and Vector2(x - p.x, z - p.y).length() < r * 0.92:
			return true
	return false


func _build_villages() -> void:
	_build_village_asset(Vector3(-92, 0, 4), 1, true)
	_build_village_asset(Vector3(70, 0, -30), 2, false)


func _build_village_asset(center: Vector3, seed_offset: int, with_bell: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + seed_offset
	var root := Node3D.new()
	root.name = "Village%d" % seed_offset
	add_child(root)
	var base_y := height_at(center.x, center.z)
	root.position = Vector3(center.x, base_y, center.z)

	var hall := ModelKit.spawn(root, "res://assets/models/buildings/longhouse.glb",
		Vector3(0, 0, 0), 5.0, rng.randf_range(-0.3, 0.3), {})
	if hall != null:
		ModelKit.add_box_collider(hall, 0.8)

	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(10.0, 14.0)
		var lx := cos(a) * r
		var lz := sin(a) * r
		var ly := height_at(center.x + lx, center.z + lz) - base_y
		var hut := ModelKit.spawn(root, "res://assets/models/buildings/lean_to.glb",
			Vector3(lx, ly, lz), rng.randf_range(2.8, 3.4), a + PI * 0.5, {})
		if hut != null:
			ModelKit.add_box_collider(hut, 0.8)

	var shed_x := -10.0
	var shed_z := 5.0
	var shed := ModelKit.spawn(root, "res://assets/models/buildings/storage_shed.glb",
		Vector3(shed_x, height_at(center.x + shed_x, center.z + shed_z) - base_y, shed_z),
		2.6, 0.6, {})
	if shed != null:
		ModelKit.add_box_collider(shed, 0.8)

	var well_x := 5.0
	var well_z := -6.0
	var well := ModelKit.spawn(root, "res://assets/models/village/well.glb",
		Vector3(well_x, height_at(center.x + well_x, center.z + well_z) - base_y, well_z),
		2.2, 0.0, {})
	if well != null:
		ModelKit.add_box_collider(well, 0.7)

	var hearth_x := 3.0
	var hearth_z := 5.0
	var hearth := ModelKit.spawn(root, "res://assets/models/buildings/hearth.glb",
		Vector3(hearth_x, height_at(center.x + hearth_x, center.z + hearth_z) - base_y, hearth_z),
		0.9, 0.0, {})
	if hearth != null:
		ModelKit.add_box_collider(hearth, 0.8)

	if with_bell:
		var bt_x := 13.0
		var bt_z := -9.0
		var tower := ModelKit.spawn(root, "res://assets/models/village/bell_tower.glb",
			Vector3(bt_x, height_at(center.x + bt_x, center.z + bt_z) - base_y, bt_z),
			8.0, 0.3, {})
		if tower != null:
			ModelKit.add_box_collider(tower, 0.6)

	# fences around the edge
	var fence_xf: Array[Transform3D] = []
	for i in 12:
		var a := TAU * float(i) / 12.0
		var fx := cos(a) * 18.0
		var fz := sin(a) * 18.0
		var fy := height_at(center.x + fx, center.z + fz) - base_y
		fence_xf.append(Transform3D(Basis(Vector3.UP, -a).scaled(Vector3.ONE * 1.1), Vector3(fx, fy, fz)))
	ModelKit.scatter(root, "res://assets/models/village/fence.glb", fence_xf, true)

	# props
	var props := [
		["res://assets/models/props/crate.glb", Vector3(-4, 0, 7), 0.7],
		["res://assets/models/props/log.glb", Vector3(6, 0, 4), 0.5],
		["res://assets/models/props/berries_basket.glb", Vector3(4.5, 0, 5.6), 0.4],
		["res://assets/models/props/water_bucket.glb", Vector3(5.6, 0, -5.0), 0.5],
		["res://assets/models/props/grain_sack.glb", Vector3(-9.0, 0, 3.6), 0.8],
	]
	for item in props:
		var p: Vector3 = item[1]
		var py := height_at(center.x + p.x, center.z + p.z) - base_y
		var prop := ModelKit.spawn(root, String(item[0]), Vector3(p.x, py, p.z), float(item[2]),
			rng.randf_range(0, TAU), {})
		if prop != null and (String(item[0]).contains("crate") or String(item[0]).contains("log") or String(item[0]).contains("grain_sack")):
			ModelKit.add_box_collider(prop, 0.85)

	# villagers
	var kinds := [
		["res://assets/models/citizens/citizen_human.glb", {"Tunic": "#8a5a3a", "Hair": "#2a1a12", "Trousers": "#3a3a44"}],
		["res://assets/models/citizens/citizen_tollen.glb", {"Tunic": "#6b7a4a", "Hair": "#5a3a1a"}],
		["res://assets/models/citizens/citizen_wed.glb", {"Tunic": "#4a7a6a", "Hair": "#3a2a1a"}],
	]
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.5
		var vx := cos(a) * rng.randf_range(4.0, 8.0)
		var vz := sin(a) * rng.randf_range(4.0, 8.0)
		var vy := height_at(center.x + vx, center.z + vz) - base_y
		var data: Array = kinds[i % kinds.size()]
		var villager := AnimatedModel.new()
		root.add_child(villager)
		villager.position = Vector3(vx, vy, vz)
		villager.rotation.y = rng.randf_range(0, TAU)
		villager.setup(String(data[0]), rng.randf_range(1.5, 1.8), data[1])
		ModelKit.add_capsule_collider(villager, 0.34, 1.55, 0.78)


func _build_abbey() -> void:
	var root := Node3D.new()
	root.name = "Abbey"
	add_child(root)
	var base_y := height_at(ABBEY.x, ABBEY.z)
	root.position = Vector3(ABBEY.x, base_y, ABBEY.z)
	var tower := ModelKit.spawn(root, "res://assets/models/village/bell_tower.glb",
		Vector3(0, 0, 0), 9.0, 0.35, {})
	if tower != null:
		tower.rotation.z = 0.06
		ModelKit.add_box_collider(tower, 0.65)
	var hall := ModelKit.spawn(root, "res://assets/models/buildings/longhouse.glb",
		Vector3(-9, -0.4, 4), 4.6, 0.7, {})
	if hall != null:
		hall.rotation.z = -0.09
		ModelKit.add_box_collider(hall, 0.8)
	var hut := ModelKit.spawn(root, "res://assets/models/buildings/lean_to.glb",
		Vector3(8, -0.2, -4), 3.0, -0.7, {})
	if hut != null:
		hut.rotation.z = 0.12
		ModelKit.add_box_collider(hut, 0.8)
		ModelKit.add_capsule_collider(hut, 0.3, 2.6, 1.3)
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		var x := cos(a) * 13.0
		var z := sin(a) * 11.0
		var dead_tree := ModelKit.spawn(root, "res://assets/models/nature/DeadTree_%d.gltf" % (i % 2 + 1),
			Vector3(x, height_at(ABBEY.x + x, ABBEY.z + z) - base_y, z), 5.5 + float(i % 3), a, {})
		if dead_tree != null:
			ModelKit.add_capsule_collider(dead_tree, 0.28, 2.8, 1.4, 16)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var x := cos(a) * 10.0
		var z := sin(a) * 8.0
		var abbey_rock := ModelKit.spawn(root, "res://assets/models/nature/Rock_Medium_%d.gltf" % (i % 3 + 1),
			Vector3(x, height_at(ABBEY.x + x, ABBEY.z + z) - base_y, z), 0.8, a, {})
		if abbey_rock != null:
			ModelKit.add_box_collider(abbey_rock, 0.75)
	var fence_xf: Array[Transform3D] = []
	for i in 8:
		var a := TAU * float(i) / 8.0
		var fx := cos(a) * 15.0
		var fz := sin(a) * 13.0
		var fy := height_at(ABBEY.x + fx, ABBEY.z + fz) - base_y
		fence_xf.append(Transform3D(Basis(Vector3.UP, -a + 0.4).scaled(Vector3.ONE), Vector3(fx, fy, fz)))
	ModelKit.scatter(root, "res://assets/models/village/fence.glb", fence_xf, true)


func _build_arena_dressing() -> void:
	var root := Node3D.new()
	root.name = "Arena"
	add_child(root)
	root.position = Vector3(ARENA.x, 0, ARENA.z)
	for i in 12:
		var a := TAU * float(i) / 12.0 + 0.26
		var at := Vector3(cos(a) * 30.0, 0, sin(a) * 30.0)
		var path := "res://assets/models/nature/TwistedTree_%d.gltf" % (i % 3 + 1)
		var tree := ModelKit.spawn(root, path, at, _rng.randf_range(6.0, 8.5), a, {})
		if tree != null:
			tree.rotation.z = _rng.randf_range(-0.05, 0.05)
			ModelKit.add_capsule_collider(tree, 0.3, 3.0, 1.5, 16)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.4
		var at := Vector3(cos(a) * 21.0, 0, sin(a) * 21.0)
		var arena_tree := ModelKit.spawn(root, "res://assets/models/nature/DeadTree_%d.gltf" % (i % 2 + 1),
			at, _rng.randf_range(4.5, 6.5), a, {})
		if arena_tree != null:
			ModelKit.add_capsule_collider(arena_tree, 0.28, 2.8, 1.4, 16)
	var big_tree := ModelKit.spawn(root, "res://assets/models/nature/DeadTree_1.gltf",
		Vector3(14, 0, 18), 9.5, 0.7, {})
	if big_tree != null:
		ModelKit.add_capsule_collider(big_tree, 0.35, 3.4, 1.7, 16)
	for i in 14:
		var a := _rng.randf_range(0, TAU)
		var r := _rng.randf_range(8, 27)
		var arena_rock := ModelKit.spawn(root, "res://assets/models/nature/Rock_Medium_%d.gltf" % (i % 3 + 1),
			Vector3(cos(a) * r, 0, sin(a) * r), _rng.randf_range(0.5, 1.2), _rng.randf_range(0, TAU), {})
		if arena_rock != null:
			ModelKit.add_box_collider(arena_rock, 0.75)


func spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 1.0, SPAWN.z))
