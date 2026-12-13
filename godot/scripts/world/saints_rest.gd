class_name SaintsRest
extends Node3D
## Chapter one region, Saint's Rest: rolling pasture, hedged fields, four
## settlements, a river with bridges, a pond and a fishing lake, forests of
## varying density, a quarry, watchtower ruins, the ruined abbey, the boss
## arena and the north road through the Thornwall pass.
##
## Build order matters: everything that stands on the ground is *planned*
## first (footprints -> flat "pads"), then the Terrain3D height/control/colour
## maps are baked with those pads blended in, then the nodes are spawned on the
## final surface. That keeps every building on level ground.

const SIZE := 1024.0
const CELL := 4.0
const SAMPLES := 257
const HALF := 512.0
const WATER_Y := -0.55
const ARENA := Vector3(0, 0, -190)
const SPAWN := Vector3(0, 0, 58)
const ABBEY := Vector3(0, 0, -150)
const POND := Vector2(-40, 88)
const LAKE := Vector2(-185, 55)
const LAKE_R := 30.0
const QUARRY := Vector2(-125, -168)
const WATCHTOWER := Vector2(110, -168)
const NORTH_EXIT := Vector3(0, 0, -300)
const NORTH_GATE := Vector2(0, -262)
const MAP_BOUNDS := Rect2(-270.0, -360.0, 540.0, 620.0)
const TERRAIN_SPACING := 2.0
const TERRAIN_SIZE := 512
const TERRAIN_ORIGIN := Vector3(-512, 0, -512)
const GRID_CELL := 16.0
const ROAD_REACH := 26.0
const PLINTH_TOP := 0.2
const TEX_GRASS := 0
const TEX_DIRT := 1
const TEX_ROCK := 2
const TEX_SAND := 3
const TEXTURE_SETS := ["grass", "dirt", "rock", "sand"]

const M_LONGHOUSE := "res://assets/models/buildings/longhouse.glb"
const M_LEAN_TO := "res://assets/models/buildings/lean_to.glb"
const M_SHED := "res://assets/models/buildings/storage_shed.glb"
const M_HEARTH := "res://assets/models/buildings/hearth.glb"
const M_WELL := "res://assets/models/village/well.glb"
const M_BELL := "res://assets/models/village/bell_tower.glb"
const M_FENCE := "res://assets/models/village/fence.glb"
const PROP_MODELS := [
	["res://assets/models/props/crate.glb", 0.7, true],
	["res://assets/models/props/log.glb", 0.5, true],
	["res://assets/models/props/grain_sack.glb", 0.8, true],
	["res://assets/models/props/berries_basket.glb", 0.4, false],
	["res://assets/models/props/water_bucket.glb", 0.5, false],
]

var cell := CELL
var samples := SAMPLES
var half := HALF
var terrain: Terrain3D
var terrain_ready := false
var nav: WorldNav
## One entry per tree scatter call: {"path", "mmis", "xforms", "bodies"}.
var tree_groups: Array = []
## Rocks, bushes and ground cover, same layout as tree_groups. Only the Black
## Sun takes these (it absorbs everything); ordinary blasts leave them.
## Untouched heights at the grass samples, to strip grass from torn ground.
var _base_cache := PackedFloat32Array()
var debris_groups: Array = []

var settlements := [
	{"id": "bellwick", "name": "Bellwick", "p": Vector2(-92, 4), "style": "bell", "seed": 1},
	{"id": "ashby", "name": "Ashby Cross", "p": Vector2(70, -30), "style": "village", "seed": 2},
	{"id": "ferrow", "name": "Ferrow's Landing", "p": Vector2(165, -8), "style": "riverside", "seed": 3},
	{"id": "gullmere", "name": "Gullmere", "p": Vector2(-135, 78), "style": "hamlet", "seed": 4},
]

## Flat-cored clearings. "h" is resolved from the surrounding natural ground
## (plus "dh") before the bake, so no clearing sits on a mound or in a pit.
var clearings := [
	{"p": Vector2(0, 58), "r": 20.0, "dh": 0.0},
	{"p": Vector2(-22, 30), "r": 12.0, "dh": 0.0},
	{"p": Vector2(30, -128), "r": 12.0, "dh": 0.0},
	{"p": Vector2(0, -190), "r": 36.0, "dh": -0.5},
	{"p": Vector2(0, -150), "r": 20.0, "dh": 0.0},
	{"p": Vector2(-92, 4), "r": 30.0, "dh": 0.0},
	{"p": Vector2(70, -30), "r": 28.0, "dh": 0.0},
	{"p": Vector2(5, 46), "r": 8.0, "dh": 0.0},
	{"p": Vector2(165, -8), "r": 28.0, "dh": 0.0},
	{"p": Vector2(-135, 78), "r": 22.0, "dh": 0.0},
	{"p": Vector2(-125, -168), "r": 26.0, "dh": 0.0},
	{"p": Vector2(110, -168), "r": 12.0, "dh": 0.0},
]

var river := PackedVector2Array([
	Vector2(232, -255), Vector2(196, -170), Vector2(158, -96), Vector2(122, -18),
	Vector2(92, 52), Vector2(74, 120), Vector2(56, 190), Vector2(34, 255),
])

var roads: Array[PackedVector2Array] = []

## Farmland painted into the terrain: rotated rectangles with crop rows.
var fields := [
	{"c": Vector2(40, 128), "size": Vector2(36, 22), "yaw": 0.2, "crop": "wheat"},
	{"c": Vector2(-8, 112), "size": Vector2(28, 18), "yaw": -0.15, "crop": "green"},
	{"c": Vector2(-130, -32), "size": Vector2(30, 22), "yaw": 0.5, "crop": "plowed"},
	{"c": Vector2(102, -60), "size": Vector2(26, 18), "yaw": -0.4, "crop": "wheat"},
	{"c": Vector2(206, 2), "size": Vector2(28, 22), "yaw": 0.1, "crop": "green"},
	{"c": Vector2(-62, 40), "size": Vector2(22, 16), "yaw": 0.75, "crop": "wheat"},
]

## Forest zones: density 0..1 at the centre, fading to the edge.
var forests := [
	{"c": Vector2(-170, -88), "r": 72.0, "d": 0.95},
	{"c": Vector2(-50, -218), "r": 52.0, "d": 0.75},
	{"c": Vector2(128, 152), "r": 70.0, "d": 0.9},
	{"c": Vector2(218, 96), "r": 46.0, "d": 0.7},
	{"c": Vector2(-162, 168), "r": 62.0, "d": 0.85},
	{"c": Vector2(-48, 168), "r": 38.0, "d": 0.5},
	{"c": Vector2(62, -212), "r": 44.0, "d": 0.6},
	{"c": Vector2(-30, -60), "r": 26.0, "d": 0.45},
]

var _rng := RandomNumberGenerator.new()
var _height_tex: ImageTexture
var _density_cache := PackedFloat32Array()
var _water_mat: ShaderMaterial
var _pads: Array = []
var _pad_grid := {}
var _fp_grid := {}
var _road_grid := {}
var _placements: Array = []
var _footprints: Array = []
var _bridges: Array = []
var _fences: Array = []
var _villager_spots: Array = []
var _used_ids := {}
var _containers := {}
var _taken: Array = []
var _quarry_floor := 0.0
var _north_gate: Node3D
var _gate_open := false
var _gate_timer := 0.0


func _ready() -> void:
	name = "SaintsRest"
	_rng.seed = 90210
	_define_roads()
	_build_road_grid()
	_resolve_clearings()
	_plan_world()
	_build_grids()
	_build_lighting()
	_build_terrain()
	_build_water()
	_build_props()
	_spawn_placements()
	_spawn_fences()
	_build_villagers()
	_build_abbey_dressing()
	_build_arena_dressing()
	_build_quarry_dressing()
	_build_north_gate()
	_build_navigation()


func _process(delta: float) -> void:
	_gate_timer -= delta
	if _gate_timer > 0.0 or _north_gate == null:
		return
	_gate_timer = 0.75
	var game := get_node_or_null("/root/Game")
	if game == null:
		return
	var should_open := bool(game.call("flag", "thornwarden_defeated"))
	if should_open != _gate_open:
		_set_gate_open(should_open, true)


func _define_roads() -> void:
	roads = [
		# Spawn -> Shrine of the First Bell -> Bellwick
		PackedVector2Array([Vector2(0, 58), Vector2(-10, 44), Vector2(-22, 30), Vector2(-56, 16), Vector2(-92, 4)]),
		# Spawn -> Ashby Cross
		PackedVector2Array([Vector2(0, 58), Vector2(18, 40), Vector2(38, 18), Vector2(56, -6), Vector2(70, -30)]),
		# Bellwick -> abbey -> arena
		PackedVector2Array([Vector2(-92, 4), Vector2(-64, -40), Vector2(-30, -92), Vector2(0, -136), Vector2(0, -190)]),
		# Ashby Cross -> Shrine of the Foundation
		PackedVector2Array([Vector2(70, -30), Vector2(70, -72), Vector2(50, -104), Vector2(30, -128)]),
		# Ashby Cross -> river bridge -> Ferrow's Landing
		PackedVector2Array([Vector2(70, -30), Vector2(96, -28), Vector2(118, -20), Vector2(140, -16), Vector2(165, -8)]),
		# Ferrow's Landing -> east bank -> south bridge -> fields -> spawn
		PackedVector2Array([Vector2(165, -8), Vector2(172, 30), Vector2(158, 72), Vector2(128, 100),
			Vector2(96, 108), Vector2(60, 110), Vector2(32, 92), Vector2(12, 70), Vector2(0, 58)]),
		# Bellwick -> Gullmere
		PackedVector2Array([Vector2(-92, 4), Vector2(-108, 28), Vector2(-124, 56), Vector2(-135, 78)]),
		# Quarry branch off the arena road
		PackedVector2Array([Vector2(-64, -40), Vector2(-88, -90), Vector2(-108, -135), Vector2(-122, -160)]),
		# Watchtower branch off the shrine road
		PackedVector2Array([Vector2(70, -72), Vector2(92, -110), Vector2(104, -140), Vector2(110, -162)]),
		# North road: arena -> Thornwall pass -> beyond
		PackedVector2Array([Vector2(0, -190), Vector2(0, -222), Vector2(3, -250), Vector2(0, -280),
			Vector2(0, -300), Vector2(-2, -330), Vector2(0, -360)]),
		# Gullmere -> pond -> spawn
		PackedVector2Array([Vector2(-135, 78), Vector2(-98, 96), Vector2(-66, 108), Vector2(-30, 76), Vector2(0, 58)]),
	]


# --- small math -------------------------------------------------------------

static func _ss(e0: float, e1: float, x: float) -> float:
	if is_equal_approx(e0, e1):
		return 0.0 if x < e0 else 1.0
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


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


## Local coordinates of world point p in a frame at c rotated by yaw (Node3D
## rotation.y convention: local +X = (cos, -sin), local +Z = (sin, cos)).
static func _to_local(p: Vector2, c: Vector2, yaw: float) -> Vector2:
	var dx := p.x - c.x
	var dz := p.y - c.y
	var cs := cos(yaw)
	var sn := sin(yaw)
	return Vector2(dx * cs - dz * sn, dx * sn + dz * cs)


static func _to_world(l: Vector2, c: Vector2, yaw: float) -> Vector2:
	var cs := cos(yaw)
	var sn := sin(yaw)
	return c + Vector2(l.x * cs + l.y * sn, -l.x * sn + l.y * cs)


static func _grid_cells(c: Vector2, reach: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for gx in range(floori((c.x - reach) / GRID_CELL), floori((c.x + reach) / GRID_CELL) + 1):
		for gz in range(floori((c.y - reach) / GRID_CELL), floori((c.y + reach) / GRID_CELL) + 1):
			out.append(Vector2i(gx, gz))
	return out


static func _grid_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / GRID_CELL), floori(z / GRID_CELL))


# --- height -----------------------------------------------------------------

func _pass_weight(x: float, z: float) -> float:
	if z > -215.0:
		return 0.0
	var along := _ss(-215.0, -232.0, z) * (1.0 - _ss(-345.0, -385.0, z))
	return along * (1.0 - _ss(9.0, 28.0, absf(x - 1.5)))


func _natural_height(x: float, z: float) -> float:
	var h := 1.1
	h += sin(x * 0.013) * cos(z * 0.017) * 3.0
	h += sin((x + z) * 0.0075) * 2.2
	h += sin(x * 0.031 + 1.3) * cos(z * 0.027) * 0.7
	h += sin(x * 0.09 + z * 0.05) * 0.18 + cos(x * 0.06 - z * 0.11) * 0.14
	h += maxf(0.0, (-z - 110.0) / 150.0) * 5.0
	var pass_w := _pass_weight(x, z)

	# Procedural enclosing mountains: the map itself rises into a ridge.
	var radial := Vector2(x, z).length()
	if radial > 260.0:
		var ridge := _ss(260.0, 500.0, radial)
		var peak := 52.0 + sin(x * 0.018) * 15.0 + cos(z * 0.014) * 11.0
		peak += sin((x + z) * 0.007) * 10.0
		h += ridge * ridge * maxf(peak, 8.0) * (1.0 - pass_w * 0.92)

	# The Thornwall: an east-west ridge north of the arena, cut by the pass.
	if z < -228.0:
		var band := _ss(-230.0, -254.0, z) * (1.0 - 0.5 * _ss(-285.0, -315.0, z))
		var bh := 15.0 + sin(x * 0.045) * 4.0 + cos(x * 0.017 + 1.0) * 3.0
		h += band * bh * (1.0 - pass_w)

	# Watchtower hill.
	var d_tower := Vector2(x - WATCHTOWER.x, z - WATCHTOWER.y).length()
	if d_tower < 40.0:
		h += 5.5 * (1.0 - _ss(8.0, 38.0, d_tower))
	return h


func _base_height(x: float, z: float) -> float:
	var h := _natural_height(x, z)
	for c in clearings:
		var p: Vector2 = c["p"]
		var dx := x - p.x
		var dz := z - p.y
		var r := float(c["r"])
		if absf(dx) > r or absf(dz) > r:
			continue
		var d := sqrt(dx * dx + dz * dz)
		if d < r:
			var w := 1.0 - _ss(r * 0.55, r, d)
			h = lerpf(h, float(c.get("h", 1.0)), w)

	# Quarry pit with a ramp toward its access road.
	var qd := Vector2(x - QUARRY.x, z - QUARRY.y)
	var qlen := qd.length()
	if qlen < 24.0:
		var rim := h
		var pit := lerpf(rim, _quarry_floor, 1.0 - _ss(13.0, 19.5, qlen))
		var u := (Vector2(-108, -135) - QUARRY).normalized()
		var proj := qd.dot(u)
		var lateral := absf(qd.dot(Vector2(-u.y, u.x)))
		if proj > 6.0 and proj < 26.0:
			var ramp_h := lerpf(_quarry_floor, rim, clampf((proj - 9.0) / 12.0, 0.0, 1.0))
			var rw := 1.0 - _ss(3.0, 5.5, lateral)
			pit = lerpf(pit, maxf(pit, ramp_h), rw)
		h = pit

	var d_river := _dist_polyline(Vector2(x, z), river)
	if d_river < 22.0:
		h = lerpf(h, WATER_Y - 1.7, _ss(22.0, 7.0, d_river))

	var d_pond := Vector2(x - POND.x, z - POND.y).length()
	if d_pond < 21.0:
		h = lerpf(h, WATER_Y - 1.5, _ss(21.0, 6.0, d_pond))

	var d_lake := Vector2(x - LAKE.x, z - LAKE.y).length()
	if d_lake < LAKE_R + 14.0:
		h = lerpf(h, WATER_Y - 3.0, _ss(LAKE_R + 14.0, LAKE_R - 6.0, d_lake))
	return h


## Blends footprint pads (full weight inside, smoothstep over the margin).
## Where pads overlap, the strongest one dominates (w^6 weighting).
func _apply_pads(x: float, z: float, h: float) -> float:
	var ids: Variant = _pad_grid.get(_grid_key(x, z))
	if ids == null:
		return h
	var wmax := 0.0
	var sum := 0.0
	var wsum := 0.0
	for i in ids as PackedInt32Array:
		var pad: Dictionary = _pads[i]
		var c: Vector2 = pad["c"]
		var hx: Vector2 = pad["half"]
		var dx := x - c.x
		var dz := z - c.y
		var cs := float(pad["cos"])
		var sn := float(pad["sin"])
		var qx := absf(dx * cs - dz * sn) - hx.x
		var qz := absf(dx * sn + dz * cs) - hx.y
		var d := Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length()
		var m := float(pad["margin"])
		if d >= m:
			continue
		var w := 1.0 if d <= 0.0 else 1.0 - _ss(0.0, m, d)
		var p := w * w * w * w * w * w + 1e-6
		sum += p * float(pad["h"])
		wsum += p
		wmax = maxf(wmax, w)
	if wmax <= 0.0:
		return h
	return lerpf(h, sum / wsum, wmax)


func _compute_height(x: float, z: float) -> float:
	return _apply_pads(x, z, _base_height(x, z))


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


func _normal_at(x: float, z: float) -> Vector3:
	var dx := height_at(x + 1.0, z) - height_at(x - 1.0, z)
	var dz := height_at(x, z + 1.0) - height_at(x, z - 1.0)
	return Vector3(-dx, 2.0, -dz).normalized()


func _resolve_clearings() -> void:
	for c in clearings:
		var p: Vector2 = c["p"]
		var r := float(c["r"])
		var total := 0.0
		var n := 0
		for ring in [0.0, 0.35, 0.7, 1.0]:
			var steps := 1 if ring == 0.0 else 8
			for k in steps:
				var a := TAU * float(k) / float(steps)
				total += _natural_height(p.x + cos(a) * r * float(ring), p.y + sin(a) * r * float(ring))
				n += 1
		c["h"] = total / float(n) + float(c.get("dh", 0.0))
		if p == QUARRY:
			_quarry_floor = float(c["h"]) - 4.5


# --- roads, fields, forests ---------------------------------------------------

func _build_road_grid() -> void:
	_road_grid.clear()
	for path in roads:
		for i in range(path.size() - 1):
			var a := path[i]
			var b := path[i + 1]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * ROAD_REACH
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * ROAD_REACH
			for gx in range(floori(lo.x / GRID_CELL), floori(hi.x / GRID_CELL) + 1):
				for gz in range(floori(lo.y / GRID_CELL), floori(hi.y / GRID_CELL) + 1):
					var key := Vector2i(gx, gz)
					if not _road_grid.has(key):
						_road_grid[key] = []
					(_road_grid[key] as Array).append([a, b])


## Distance to the nearest road (anything beyond ROAD_REACH may read 9999).
func _road_dist(x: float, z: float) -> float:
	var segs: Variant = _road_grid.get(_grid_key(x, z))
	if segs == null:
		return 9999.0
	var p := Vector2(x, z)
	var best := 9999.0
	for s in segs as Array:
		var a: Vector2 = s[0]
		var ab: Vector2 = (s[1] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _field_at(x: float, z: float) -> int:
	for i in fields.size():
		var f: Dictionary = fields[i]
		var c: Vector2 = f["c"]
		var s: Vector2 = f["size"]
		if absf(x - c.x) > s.length() * 0.5 or absf(z - c.y) > s.length() * 0.5:
			continue
		var l := _to_local(Vector2(x, z), c, float(f["yaw"]))
		if absf(l.x) < s.x * 0.5 and absf(l.y) < s.y * 0.5:
			return i
	return -1


func _forest_density(x: float, z: float) -> float:
	var d := 0.06
	for f in forests:
		var c: Vector2 = f["c"]
		var r := float(f["r"])
		var dist := Vector2(x - c.x, z - c.y).length()
		if dist < r:
			d = maxf(d, float(f["d"]) * (1.0 - _ss(r * 0.45, r, dist)))
	var radial := Vector2(x, z).length()
	d = maxf(d, 0.55 * _ss(235.0, 280.0, radial))
	d *= 0.8 + 0.25 * sin(x * 0.05 + 2.0) * cos(z * 0.043)
	return clampf(d, 0.0, 1.0)


func _pine_preference(x: float, z: float, h: float) -> float:
	var radial := Vector2(x, z).length()
	return clampf(_ss(170.0, 260.0, radial) + _ss(6.0, 14.0, h) * 0.5, 0.0, 1.0)


func _water_dist(x: float, z: float) -> float:
	var d := _dist_polyline(Vector2(x, z), river) - 9.0
	d = minf(d, Vector2(x - POND.x, z - POND.y).length() - 13.0)
	d = minf(d, Vector2(x - LAKE.x, z - LAKE.y).length() - (LAKE_R + 6.0))
	return d


# --- terrain surface (texture + colour) ---------------------------------------

## Returns [tint Color (multiplies albedo), base texture, overlay texture,
## blend 0..1, grass density 0..1].
func _surface(x: float, z: float, h: float, slope: float) -> Array:
	var n := sin(x * 0.021 + z * 0.017) * 0.5 + sin(x * 0.07 - z * 0.053) * 0.3 + sin(x * 0.19 + z * 0.23) * 0.2
	var tint := Color(0.9, 0.96, 0.86).lerp(Color(1.0, 0.95, 0.76), clampf(n * 0.5 + 0.4, 0.0, 1.0))
	var base := TEX_GRASS
	var overlay := TEX_DIRT
	var blend := clampf(0.1 + n * 0.12, 0.0, 1.0)
	var grass := 1.0

	var d_water := _water_dist(x, z)
	var d_road := _road_dist(x, z)
	var d_arena := Vector2(x - ARENA.x, z - ARENA.z).length()

	if h > 24.0:
		base = TEX_ROCK
		overlay = TEX_GRASS
		blend = clampf(0.7 - (h - 24.0) / 24.0, 0.0, 0.7) * (1.0 - _ss(0.5, 0.9, slope))
		tint = Color(0.72, 0.72, 0.7)
		grass = 0.0
	if h < WATER_Y - 0.25 and d_water < 14.0:
		# Wet river/lake bed: dark silt with sand.
		base = TEX_DIRT
		overlay = TEX_SAND
		blend = 0.45
		tint = Color(0.55, 0.55, 0.5)
		grass = 0.0
	elif d_water < 6.0 or h < WATER_Y + 0.35:
		base = TEX_SAND
		overlay = TEX_GRASS
		blend = clampf(d_water / 6.0, 0.0, 1.0) * 0.8
		tint = Color(0.8, 0.78, 0.72)
		grass = 0.0 if d_water < 2.5 else 0.4
	elif d_road < 4.6:
		var road_w := _ss(4.6, 2.4, d_road)
		if d_road < 2.7:
			base = TEX_DIRT
			overlay = TEX_GRASS
			blend = clampf(0.08 + n * 0.08, 0.0, 0.2)
		else:
			overlay = TEX_DIRT
			blend = maxf(blend, road_w)
		tint = tint.lerp(Color(0.93, 0.9, 0.86), road_w)
		grass = 1.0 - road_w
	elif d_arena < 36.0:
		var aw := _ss(36.0, 26.0, d_arena)
		overlay = TEX_DIRT
		blend = maxf(blend, aw)
		tint = tint.lerp(Color(0.8, 0.74, 0.68), aw)
		grass = 1.0 - aw * 0.9
	else:
		var field := _field_at(x, z)
		if field >= 0:
			var f: Dictionary = fields[field]
			var l := _to_local(Vector2(x, z), f["c"], float(f["yaw"]))
			var s: Vector2 = f["size"]
			var edge := minf(s.x * 0.5 - absf(l.x), s.y * 0.5 - absf(l.y))
			var row := sin(l.x / 6.0 * TAU) * 0.5 + 0.5
			var crop := String(f["crop"])
			base = TEX_DIRT
			overlay = TEX_GRASS
			if crop == "wheat":
				blend = 0.55 + row * 0.35
				tint = Color(1.0, 0.86, 0.5)
				grass = 0.0
			elif crop == "green":
				blend = 0.5 + row * 0.5
				tint = Color(0.86, 1.0, 0.72)
				grass = 0.35 + row * 0.4
			else:
				blend = row * 0.18
				tint = Color(0.88, 0.82, 0.76)
				grass = 0.0
			if edge < 1.5:
				base = TEX_GRASS
				overlay = TEX_DIRT
				blend = 0.3
				tint = Color(0.92, 0.95, 0.86)
				grass = 0.8
	if base != TEX_ROCK and slope > 0.42:
		var rw := _ss(0.42, 0.95, slope)
		tint = tint.lerp(Color(0.78, 0.77, 0.74), rw)
		overlay = TEX_ROCK
		blend = maxf(blend, rw)
		if rw > 0.95:
			base = TEX_ROCK
			blend = 0.0
		grass *= 1.0 - rw
	# Trampled earth at settlement cores.
	for c in clearings:
		var r := float(c["r"])
		if r < 20.0:
			continue
		var p: Vector2 = c["p"]
		var d := Vector2(x - p.x, z - p.y).length()
		if d < r * 0.45 and base == TEX_GRASS and overlay == TEX_DIRT:
			var tw := _ss(r * 0.45, r * 0.15, d)
			blend = maxf(blend, tw * 0.55)
			grass *= 1.0 - tw * 0.6
	if Vector2(x - QUARRY.x, z - QUARRY.y).length() < 20.0:
		base = TEX_ROCK
		overlay = TEX_DIRT
		blend = 0.55
		grass = 0.0
	return [tint, base, overlay, clampf(blend, 0.0, 1.0), grass]


func _build_terrain() -> void:
	terrain = Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.free_editor_textures = false
	add_child(terrain)
	terrain.region_size = Terrain3D.SIZE_512
	terrain.vertex_spacing = TERRAIN_SPACING
	terrain.material.world_background = Terrain3DMaterial.NONE
	terrain.material.show_colormap = false
	terrain.material.auto_shader_enabled = false
	terrain.collision.mode = Terrain3DCollision.FULL_GAME
	terrain.collision.layer = 1
	terrain.collision.mask = 0
	_setup_terrain_textures()

	var height_img := Image.create_empty(TERRAIN_SIZE, TERRAIN_SIZE, false, Image.FORMAT_RF)
	var control_img := Image.create_empty(TERRAIN_SIZE, TERRAIN_SIZE, false, Image.FORMAT_RF)
	var color_img := Image.create_empty(TERRAIN_SIZE, TERRAIN_SIZE, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(TERRAIN_SIZE * TERRAIN_SIZE)
	for py in TERRAIN_SIZE:
		var z := TERRAIN_ORIGIN.z + float(py) * TERRAIN_SPACING
		for px in TERRAIN_SIZE:
			var x := TERRAIN_ORIGIN.x + float(px) * TERRAIN_SPACING
			var h := _compute_height(x, z)
			heights[py * TERRAIN_SIZE + px] = h
			height_img.set_pixel(px, py, Color(h, 0, 0, 1))
	for py in TERRAIN_SIZE:
		var z := TERRAIN_ORIGIN.z + float(py) * TERRAIN_SPACING
		var py0 := maxi(py - 1, 0)
		var py1 := mini(py + 1, TERRAIN_SIZE - 1)
		for px in TERRAIN_SIZE:
			var x := TERRAIN_ORIGIN.x + float(px) * TERRAIN_SPACING
			var px0 := maxi(px - 1, 0)
			var px1 := mini(px + 1, TERRAIN_SIZE - 1)
			var h := heights[py * TERRAIN_SIZE + px]
			var gx := heights[py * TERRAIN_SIZE + px1] - heights[py * TERRAIN_SIZE + px0]
			var gz := heights[py1 * TERRAIN_SIZE + px] - heights[py0 * TERRAIN_SIZE + px]
			var slope := sqrt(gx * gx + gz * gz) / (TERRAIN_SPACING * 2.0)
			var s := _surface(x, z, h, slope)
			var tint: Color = s[0]
			var bits: int = Terrain3DUtil.enc_base(int(s[1])) | Terrain3DUtil.enc_overlay(int(s[2])) \
				| Terrain3DUtil.enc_blend(int(round(float(s[3]) * 255.0)))
			control_img.set_pixel(px, py, Color(Terrain3DUtil.as_float(bits), 0, 0, 1))
			# Colour map multiplies albedo; alpha 0.5 = neutral roughness.
			color_img.set_pixel(px, py, Color(clampf(tint.r, 0, 1), clampf(tint.g, 0, 1), clampf(tint.b, 0, 1), 0.5))
	terrain.data.import_images([height_img, control_img, color_img], TERRAIN_ORIGIN, 0.0, 1.0)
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


func _setup_terrain_textures() -> void:
	var assets := Terrain3DAssets.new()
	var uv_scales := [0.22, 0.18, 0.1, 0.2]
	for i in TEXTURE_SETS.size():
		var id: String = TEXTURE_SETS[i]
		var albedo_path := "res://assets/textures/terrain/%s_albedo_height.png" % id
		var normal_path := "res://assets/textures/terrain/%s_normal_rough.png" % id
		if not ResourceLoader.exists(albedo_path) or not ResourceLoader.exists(normal_path):
			push_warning("SaintsRest: missing terrain texture set %s" % id)
			return
		var ta := Terrain3DTextureAsset.new()
		ta.name = id
		ta.albedo_texture = load(albedo_path)
		ta.normal_texture = load(normal_path)
		ta.uv_scale = uv_scales[i]
		ta.detiling_rotation = 0.25
		assets.set_texture_asset(i, ta)
	terrain.assets = assets


func _build_navigation() -> void:
	nav = WorldNav.new()
	nav.name = "WorldNav"
	add_child(nav)
	nav.setup(terrain, self, AABB(Vector3(-HALF, -12.0, -HALF), Vector3(SIZE, 64.0, SIZE)))
	nav.bake.call_deferred()


func refresh_terrain_visuals() -> void:
	_height_tex = null
	var grass := get_node_or_null("Props/Grass") as Grass
	if grass != null:
		grass.set_height_map(height_texture())
	var water := get_node_or_null("Water")
	if water != null:
		for mi in water.find_children("*", "MeshInstance3D", true, false):
			var wm := (mi as MeshInstance3D).material_override as ShaderMaterial
			if wm != null and wm.shader != null and wm.shader.code.contains("water_y"):
				wm.set_shader_parameter("height_map", height_texture())


func _density_at(x: float, z: float, h: float) -> float:
	if h < WATER_Y + 0.3:
		return 0.0
	if _footprint_blocked(x, z, 0.6):
		return 0.0
	var s := _surface(x, z, h, 0.0)
	return clampf(float(s[4]), 0.0, 1.0)


func height_texture() -> ImageTexture:
	if _height_tex != null:
		return _height_tex
	# Density depends only on the layout, so it is computed once; craters only
	# refresh the heights.
	var fresh := _density_cache.size() != SAMPLES * SAMPLES
	if fresh:
		_density_cache.resize(SAMPLES * SAMPLES)
		_base_cache.resize(SAMPLES * SAMPLES)
	var data := PackedByteArray()
	data.resize(SAMPLES * SAMPLES * 8)
	for j in SAMPLES:
		for i in SAMPLES:
			var idx := j * SAMPLES + i
			var off := idx * 8
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var h := height_at(x, z)
			if fresh:
				_density_cache[idx] = _density_at(x, z, h)
				_base_cache[idx] = h
			# Torn ground (craters, the Black Sun pit) loses its grass.
			var torn := clampf((_base_cache[idx] - h - 0.25) / 0.6, 0.0, 1.0)
			data.encode_half(off, h)
			data.encode_half(off + 2, _density_cache[idx] * (1.0 - torn))
			# Original ground height: water only exists where the untouched
			# terrain was below the waterline, so a pit dug next to a river
			# doesn't uncover the river's plane hanging over it.
			data.encode_half(off + 4, _base_cache[idx])
			data.encode_half(off + 6, 1.0)
	var img := Image.create_from_data(SAMPLES, SAMPLES, false, Image.FORMAT_RGBAH, data)
	_height_tex = ImageTexture.create_from_image(img)
	return _height_tex


# --- planning: settlements, landmarks, pads -----------------------------------

func _unique_id(base: String) -> String:
	var id := base + "_0"
	var k := 1
	while _used_ids.has(id):
		id = "%s_%d" % [base, k]
		k += 1
	_used_ids[id] = true
	return id


func _footprint_size(path: String, height: float) -> Vector2:
	var box := ModelKit.measure_path(path)
	if box.size.y <= 0.001:
		return Vector2(2, 2)
	var s := height / box.size.y
	return Vector2(box.size.x * s, box.size.z * s)


## Plans one ground-standing object. opts: pad (bool), plinth (bool),
## parent (String), shrink (float), builder (String method), size (Vector2),
## tilt (float, roll about local Z), sink (float), apron/margin (pad shape).
func _plan(id_base: String, path: String, pos: Vector2, yaw: float, height: float,
		kind: String, hp: float, opts: Dictionary = {}) -> Dictionary:
	var size: Vector2 = opts.get("size", Vector2(2, 2))
	var off := Vector2.ZERO
	if path != "":
		var box := ModelKit.measure_path(path)
		var s := height / maxf(box.size.y, 0.001)
		size = Vector2(box.size.x * s, box.size.z * s)
		off = Vector2((box.position.x + box.size.x * 0.5) * s, (box.position.z + box.size.z * 0.5) * s)
	var p := {
		"id": _unique_id(id_base), "path": path, "pos": pos, "yaw": yaw, "height": height,
		"kind": kind, "hp": hp, "size": size, "off": off,
		"pad": bool(opts.get("pad", kind == "building")), "plinth": bool(opts.get("plinth", false)),
		"parent": String(opts.get("parent", "Structures")), "shrink": float(opts.get("shrink", 0.8)),
		"builder": String(opts.get("builder", "")), "tilt": float(opts.get("tilt", 0.0)),
		"sink": float(opts.get("sink", 0.04)), "collide": bool(opts.get("collide", true)),
	}
	if bool(p["pad"]):
		var total := 0.0
		var n := 0
		for i in 5:
			for j in 5:
				var l := Vector2((float(i) / 4.0 - 0.5) * size.x, (float(j) / 4.0 - 0.5) * size.y)
				var w := _to_world(l, pos, yaw)
				total += _base_height(w.x, w.y)
				n += 1
		var pad_h := total / float(n)
		if _water_dist(pos.x, pos.y) < 30.0:
			pad_h = maxf(pad_h, WATER_Y + 0.8)
		p["pad_h"] = pad_h
		var apron := float(opts.get("apron", 2.0))
		_pads.append({"c": pos, "half": size * 0.5 + Vector2.ONE * apron, "yaw": yaw,
			"cos": cos(yaw), "sin": sin(yaw), "margin": float(opts.get("margin", 7.0)), "h": pad_h})
	_placements.append(p)
	if kind == "building":
		_footprints.append({"pos": pos, "size": size, "yaw": yaw})
	_taken.append([pos, size.length() * 0.5])
	return p


func _free_spot(pos: Vector2, radius: float, road_clear: float) -> bool:
	for t in _taken:
		if pos.distance_to(t[0]) < radius + float(t[1]) + 1.5:
			return false
	if road_clear > 0.0 and _road_dist(pos.x, pos.y) < road_clear:
		return false
	if _water_dist(pos.x, pos.y) < radius + 2.0:
		return false
	return true


func _try_place(rng: RandomNumberGenerator, center: Vector2, rmin: float, rmax: float,
		id_base: String, path: String, height: float, kind: String, hp: float,
		opts: Dictionary = {}, face_center := true) -> Dictionary:
	var size: Vector2 = _footprint_size(path, height) if path != "" else opts.get("size", Vector2(2, 2))
	var radius := size.length() * 0.5
	for attempt in 60:
		var a := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(rmin, rmax)
		var pos := center + Vector2(cos(a), sin(a)) * r
		if not _free_spot(pos, radius, radius * 0.7 + 2.6):
			continue
		var to_c := center - pos
		var yaw := atan2(to_c.x, to_c.y) if face_center else rng.randf_range(0.0, TAU)
		yaw += rng.randf_range(-0.15, 0.15)
		return _plan(id_base, path, pos, yaw, height, kind, hp, opts)
	return {}


func _plan_world() -> void:
	_pads.clear()
	_placements.clear()
	_footprints.clear()
	_taken.clear()
	_used_ids.clear()
	_fences.clear()
	_bridges.clear()
	_villager_spots.clear()
	_plan_bridges()
	for s in settlements:
		_plan_settlement(s)
	_plan_abbey()
	_plan_quarry()
	_plan_watchtower()


func _plan_settlement(s: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + int(s["seed"])
	var c: Vector2 = s["p"]
	var sid: String = s["id"]
	var style: String = s["style"]
	var parent := "Villages/" + String(s["name"]).replace("'", "").replace(" ", "")
	var bopts := {"parent": parent, "plinth": true}
	var lopts := {"parent": parent}
	var hall_yaw := _road_heading(c) + PI * 0.5
	var hall_h := 4.2 if style == "hamlet" else 5.0
	_plan(sid + "_longhouse", M_LONGHOUSE, c, hall_yaw, hall_h, "building", 600, bopts)
	match style:
		"bell":
			_try_place(rng, c, 11, 16, sid + "_tower", M_BELL, 8.0, "building", 700, bopts)
			for i in 5:
				_try_place(rng, c, 10, 17, sid + "_leanto", M_LEAN_TO, rng.randf_range(2.8, 3.4), "building", 220, lopts)
			_try_place(rng, c, 9, 16, sid + "_shed", M_SHED, 2.6, "building", 260, bopts)
		"village":
			for i in 5:
				_try_place(rng, c, 10, 17, sid + "_leanto", M_LEAN_TO, rng.randf_range(2.8, 3.4), "building", 220, lopts)
			for i in 2:
				_try_place(rng, c, 9, 16, sid + "_shed", M_SHED, 2.6, "building", 260, bopts)
		"riverside":
			_try_place(rng, c, 11, 16, sid + "_longhouse", M_LONGHOUSE, 4.6, "building", 600, bopts)
			for i in 2:
				_try_place(rng, c, 9, 16, sid + "_shed", M_SHED, 2.7, "building", 260, bopts)
			for i in 3:
				_try_place(rng, c, 10, 17, sid + "_leanto", M_LEAN_TO, rng.randf_range(2.8, 3.3), "building", 220, lopts)
		"hamlet":
			for i in 3:
				_try_place(rng, c, 8, 14, sid + "_leanto", M_LEAN_TO, rng.randf_range(2.6, 3.1), "building", 220, lopts)
			_try_place(rng, c, 8, 13, sid + "_shed", M_SHED, 2.4, "building", 260, bopts)
	_try_place(rng, c, 5, 9, sid + "_well", M_WELL, 2.2, "building", 250, lopts)
	_try_place(rng, c, 4, 8, sid + "_hearth", M_HEARTH, 0.9, "building", 250, lopts)
	var nprops := 6 if style != "hamlet" else 5
	for i in nprops:
		var m: Array = PROP_MODELS[i % PROP_MODELS.size()]
		_try_place(rng, c, 4, 13, sid + "_" + String(m[0]).get_file().get_basename(), String(m[0]), float(m[1]),
			"prop", 80, {"parent": parent, "pad": false, "collide": bool(m[2])}, false)
	for i in 4:
		var a := TAU * float(i) / 4.0 + rng.randf_range(0.2, 0.9)
		var spot := c + Vector2(cos(a), sin(a)) * rng.randf_range(4.5, 8.0)
		_villager_spots.append([spot, rng.randf_range(0.0, TAU), parent])
	if style != "hamlet":
		_plan_fence_ring(sid, c, 22.0 if style != "riverside" else 21.0, parent, rng)
	else:
		_plan_jetty(c)


## Yaw that points local +Z along the road leaving point c.
func _road_heading(c: Vector2) -> float:
	for path in roads:
		for i in path.size():
			if path[i].distance_to(c) < 1.0:
				var nb: Vector2 = path[i + 1] if i + 1 < path.size() else path[i - 1]
				var d := nb - c
				return atan2(d.x, d.y)
	return 0.0


func _plan_fence_ring(sid: String, c: Vector2, r: float, parent: String, rng: RandomNumberGenerator) -> void:
	var count := int(floor(TAU * r / 3.0))
	var a0 := rng.randf_range(0.0, TAU)
	for i in count:
		var a1 := a0 + TAU * float(i) / float(count)
		var a2 := a0 + TAU * float(i + 1) / float(count)
		var p1 := c + Vector2(cos(a1), sin(a1)) * r
		var p2 := c + Vector2(cos(a2), sin(a2)) * r
		var mid := (p1 + p2) * 0.5
		if _road_dist(mid.x, mid.y) < 4.5 or _water_dist(mid.x, mid.y) < 3.0:
			continue
		var blocked := false
		for t in _taken:
			if mid.distance_to(t[0]) < float(t[1]) + 1.2:
				blocked = true
				break
		if blocked:
			continue
		_fences.append({"id": _unique_id(sid + "_fence"), "a": p1, "b": p2, "parent": parent})


func _plan_jetty(c: Vector2) -> void:
	var dir := (LAKE - c).normalized()
	var shore := LAKE - dir * (LAKE_R + 7.0)
	_bridges.append({"at": shore + dir * 4.0, "dir": dir, "len": 16.0, "deck": WATER_Y + 0.9,
		"width": 2.2, "jetty": true})


func _plan_bridges() -> void:
	for path in roads:
		for i in range(path.size() - 1):
			var a := path[i]
			var b := path[i + 1]
			for j in range(river.size() - 1):
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b, river[j], river[j + 1])
				if hit == null:
					continue
				var at: Vector2 = hit
				var dir := (b - a).normalized()
				var length := 34.0
				var e1 := at - dir * length * 0.5
				var e2 := at + dir * length * 0.5
				var deck := maxf(maxf(_base_height(e1.x, e1.y), _base_height(e2.x, e2.y)), WATER_Y + 1.8)
				var yaw := atan2(dir.x, dir.y)
				for e in [e1, e2]:
					_pads.append({"c": e, "half": Vector2(3.0, 3.0), "yaw": yaw, "cos": cos(yaw), "sin": sin(yaw),
						"margin": 10.0, "h": deck})
				_bridges.append({"at": at, "dir": dir, "len": length, "deck": deck, "width": 4.0, "jetty": false})


func _plan_abbey() -> void:
	var c := Vector2(ABBEY.x, ABBEY.z)
	var opts := {"parent": "Abbey", "plinth": true}
	_plan("abbey_tower", M_BELL, c, 0.35, 9.0, "building", 700, opts.merged({"tilt": 0.035}))
	_plan("abbey_hall", M_LONGHOUSE, c + Vector2(-11, 5), 0.7, 4.6, "building", 600, opts)
	_plan("abbey_leanto", M_LEAN_TO, c + Vector2(9, -5), -0.7, 3.0, "building", 220, {"parent": "Abbey"})
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.8
		var pos := c + Vector2(cos(a) * 10.0, sin(a) * 8.5)
		var wsize := Vector2(5.0 + float(i % 2) * 2.0, 0.9)
		if not _free_spot(pos, wsize.x * 0.5, 3.5):
			continue
		_plan("abbey_wall", "", pos, a + PI * 0.5, 0.0, "building", 500,
			{"parent": "Abbey", "builder": "_build_ruin_wall", "size": wsize, "apron": 1.5, "margin": 5.0})
	var rng := RandomNumberGenerator.new()
	rng.seed = 9300
	for i in 14:
		var a := TAU * float(i) / 14.0 + 0.15
		var p1 := c + Vector2(cos(a) * 17.0, sin(a) * 15.0)
		var p2 := c + Vector2(cos(a + TAU / 14.0) * 17.0, sin(a + TAU / 14.0) * 15.0)
		var mid := (p1 + p2) * 0.5
		if _road_dist(mid.x, mid.y) < 4.0 or rng.randf() < 0.3:
			continue
		_fences.append({"id": _unique_id("abbey_fence"), "a": p1, "b": p2, "parent": "Abbey"})


func _plan_quarry() -> void:
	var c := QUARRY
	var rng := RandomNumberGenerator.new()
	rng.seed = 9400
	var u := (Vector2(-108, -135) - c).normalized()
	var side := Vector2(-u.y, u.x)
	var opts := {"parent": "Quarry", "plinth": true}
	_plan("quarry_shed", M_SHED, c + side * 7.0 - u * 2.0, atan2(u.x, u.y), 2.8, "building", 260, opts)
	_plan("quarry_crane", "", c - u * 5.0 - side * 4.0, atan2(u.x, u.y) + 0.4, 0.0, "building", 300,
		{"parent": "Quarry", "builder": "_build_crane", "size": Vector2(3.2, 3.2)})
	for i in 4:
		var pos := c + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8))
		if not _free_spot(pos, 1.6, 0.0):
			continue
		_plan("quarry_blocks", "", pos, rng.randf_range(0, TAU), 0.0, "prop", 120,
			{"parent": "Quarry", "builder": "_build_block_pile", "size": Vector2(2.6, 1.8), "pad": false})
	for i in 4:
		var m: Array = PROP_MODELS[i % 3]
		_try_place(rng, c, 3, 9, "quarry_" + String(m[0]).get_file().get_basename(), String(m[0]), float(m[1]),
			"prop", 80, {"parent": "Quarry", "pad": false}, false)


func _plan_watchtower() -> void:
	var c := WATCHTOWER
	_plan("watchtower", "", c, 0.3, 0.0, "building", 700,
		{"parent": "Watchtower", "builder": "_build_ruin_tower", "size": Vector2(6.4, 6.4), "margin": 6.0})
	for i in 3:
		var a := 0.8 + TAU * float(i) / 3.0
		var pos := c + Vector2(cos(a), sin(a)) * 9.0
		if not _free_spot(pos, 2.5, 3.0):
			continue
		_plan("watchtower_wall", "", pos, a + PI * 0.5, 0.0, "building", 400,
			{"parent": "Watchtower", "builder": "_build_ruin_wall", "size": Vector2(5.0, 0.9),
				"apron": 1.5, "margin": 5.0})


func _build_grids() -> void:
	_pad_grid.clear()
	for i in _pads.size():
		var pad: Dictionary = _pads[i]
		for key in _grid_cells(pad["c"], (pad["half"] as Vector2).length() + float(pad["margin"])):
			var arr: PackedInt32Array = _pad_grid.get(key, PackedInt32Array())
			arr.append(i)
			_pad_grid[key] = arr
	_fp_grid.clear()
	for i in _footprints.size():
		var f: Dictionary = _footprints[i]
		for key in _grid_cells(f["pos"], (f["size"] as Vector2).length() * 0.5 + 4.0):
			var arr: PackedInt32Array = _fp_grid.get(key, PackedInt32Array())
			arr.append(i)
			_fp_grid[key] = arr


func _footprint_blocked(x: float, z: float, margin: float) -> bool:
	var ids: Variant = _fp_grid.get(_grid_key(x, z))
	if ids == null:
		return false
	for i in ids as PackedInt32Array:
		var f: Dictionary = _footprints[i]
		var size: Vector2 = f["size"]
		var l := _to_local(Vector2(x, z), f["pos"], float(f["yaw"]))
		if absf(l.x) < size.x * 0.5 + margin and absf(l.y) < size.y * 0.5 + margin:
			return true
	return false


# --- spawning planned structures -----------------------------------------------

func _container(path: String) -> Node3D:
	if _containers.has(path):
		return _containers[path]
	var parent: Node = self
	var built := ""
	for part in path.split("/"):
		built = part if built == "" else built + "/" + part
		if _containers.has(built):
			parent = _containers[built]
			continue
		var n := Node3D.new()
		n.name = part
		parent.add_child(n)
		_containers[built] = n
		parent = n
	return parent as Node3D


func _tag(root: Node3D, id: String, kind: String, hp: float, footprint: Vector2) -> void:
	root.add_to_group("destructible_prop")
	root.set_meta("prop_id", id)
	root.set_meta("prop_hp", hp)
	root.set_meta("prop_kind", kind)
	root.set_meta("footprint", footprint)


func _spawn_placements() -> void:
	for p in _placements:
		var pos: Vector2 = p["pos"]
		var size: Vector2 = p["size"]
		var yaw := float(p["yaw"])
		var root := Node3D.new()
		root.name = String(p["id"])
		_container(String(p["parent"])).add_child(root)
		var base_y: float
		if p.has("pad_h"):
			base_y = float(p["pad_h"]) + (PLINTH_TOP if bool(p["plinth"]) else -float(p["sink"]))
		else:
			base_y = height_at(pos.x, pos.y) - float(p["sink"])
		var basis := Basis(Vector3.UP, yaw)
		if not p.has("pad_h"):
			# Loose props rest on the local ground plane.
			basis = Basis(Quaternion(Vector3.UP, _normal_at(pos.x, pos.y))) * basis
		if absf(float(p["tilt"])) > 0.0001:
			basis = basis * Basis(Vector3(0, 0, 1), float(p["tilt"]))
		root.transform = Transform3D(basis, Vector3(pos.x, base_y, pos.y))
		if String(p["builder"]) != "":
			call(String(p["builder"]), root, p)
		else:
			var off: Vector2 = p["off"]
			var model := ModelKit.spawn(root, String(p["path"]), Vector3(-off.x, 0.0, -off.y),
				float(p["height"]), 0.0, {})
			if model != null and bool(p["collide"]):
				ModelKit.add_box_collider(model, float(p["shrink"]))
		if bool(p["plinth"]):
			_add_plinth(root, size)
		_tag(root, String(p["id"]), String(p["kind"]), float(p["hp"]), size)


func _add_plinth(root: Node3D, size: Vector2) -> void:
	var depth := 1.9
	var dims := Vector3(size.x + 0.5, depth, size.y + 0.5)
	var plinth := MeshKit.box_mat(dims, _stone_mat(), Vector3(0, -depth * 0.5 - 0.01, 0))
	plinth.name = "Plinth"
	root.add_child(plinth)
	_add_box_body(root, dims, Vector3(0, -depth * 0.5, 0))


func _add_box_body(parent: Node3D, size: Vector3, pos: Vector3, rot_y: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.position = pos
	body.rotation.y = rot_y
	body.add_child(col)
	parent.add_child(body)
	return body


## Fences are individual instances that follow the slope (tilted along their
## length, ends sitting on the ground) so each one can break on its own.
func _spawn_fences() -> void:
	var box := ModelKit.measure_path(M_FENCE)
	for f in _fences:
		var a: Vector2 = f["a"]
		var b: Vector2 = f["b"]
		var ha := height_at(a.x, a.y)
		var hb := height_at(b.x, b.y)
		var flat := b - a
		var length := flat.length()
		var yaw := atan2(-flat.y, flat.x)
		var tilt := atan2(hb - ha, length)
		var mid := (a + b) * 0.5
		var hm := height_at(mid.x, mid.y)
		var base_y := (ha + hb) * 0.5 - 0.08
		if hm < base_y:
			base_y = (base_y + hm) * 0.5
		var root := Node3D.new()
		root.name = String(f["id"])
		_container(String(f["parent"])).add_child(root)
		root.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), tilt), Vector3(mid.x, base_y, mid.y))
		var model := ModelKit.spawn(root, M_FENCE, Vector3.ZERO, 0.0, 0.0, {})
		if model != null:
			var sx := (length + 0.1) / maxf(box.size.x, 0.01)
			model.scale = Vector3(sx, 1.0, 1.0)
			model.position = Vector3(-(box.position.x + box.size.x * 0.5) * sx, -box.position.y, 0.0)
			ModelKit.add_box_collider(model, 0.9)
		_tag(root, String(f["id"]), "fence", 60.0, Vector2(length, 0.3))


func _build_villagers() -> void:
	var kinds := [
		["res://assets/models/citizens/citizen_human.glb", {"Tunic": "#6e5440", "Hair": "#2a1a12", "Trousers": "#3a3a40"}],
		["res://assets/models/citizens/citizen_tollen.glb", {"Tunic": "#5c6448", "Hair": "#4a3420"}],
		["res://assets/models/citizens/citizen_wed.glb", {"Tunic": "#4c5e58", "Hair": "#3a2a1a"}],
	]
	var i := 0
	for spot in _villager_spots:
		var p: Vector2 = spot[0]
		if _footprint_blocked(p.x, p.y, 0.8):
			p += Vector2(2.5, 1.5)
		var data: Array = kinds[i % kinds.size()]
		var villager := AnimatedModel.new()
		_container(String(spot[2])).add_child(villager)
		villager.position = Vector3(p.x, height_at(p.x, p.y), p.y)
		villager.rotation.y = float(spot[1])
		villager.setup(String(data[0]), 1.55 + 0.08 * float(i % 3), data[1])
		ModelKit.add_capsule_collider(villager, 0.34, 1.55, 0.78)
		i += 1


# --- procedural stone/timber builders (called via _plan "builder") -------------

func _stone_mat() -> Material:
	return MeshKit.textured("rock", Color(0.82, 0.8, 0.76), 0.45)


func _build_ruin_wall(root: Node3D, p: Dictionary) -> void:
	var size: Vector2 = p["size"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(p["id"]))
	var segs := maxi(2, int(size.x / 1.6))
	var seg_w := size.x / float(segs)
	var depth := 1.2
	for i in segs:
		var hgt := rng.randf_range(0.8, 3.2) * (1.0 - 0.5 * absf(float(i) / float(segs - 1) - 0.5))
		var x := -size.x * 0.5 + seg_w * (float(i) + 0.5)
		root.add_child(MeshKit.box_mat(Vector3(seg_w * 0.98, hgt + depth, size.y), _stone_mat(),
			Vector3(x, (hgt - depth) * 0.5, rng.randf_range(-0.05, 0.05))))
	_add_box_body(root, Vector3(size.x, 2.4, size.y), Vector3(0, 1.2, 0))


func _build_ruin_tower(root: Node3D, p: Dictionary) -> void:
	var size: Vector2 = p["size"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	var t := 0.9
	var depth := 1.5
	var walls := [
		[Vector3(0, 0, -size.y * 0.5 + t * 0.5), Vector3(size.x, 0, t)],
		[Vector3(0, 0, size.y * 0.5 - t * 0.5), Vector3(size.x, 0, t)],
		[Vector3(-size.x * 0.5 + t * 0.5, 0, 0), Vector3(t, 0, size.y - 2.0 * t)],
		[Vector3(size.x * 0.5 - t * 0.5, 0, 0), Vector3(t, 0, size.y - 2.0 * t)],
	]
	for wi in walls.size():
		var w: Array = walls[wi]
		var c: Vector3 = w[0]
		var dims: Vector3 = w[1]
		var along_x := dims.x > dims.z
		var length := dims.x if along_x else dims.z
		var pieces := 4
		for k in pieces:
			if wi == 1 and k == 1:
				continue # breach / doorway
			var hgt := rng.randf_range(4.0, 11.0) if wi != 1 else rng.randf_range(1.0, 5.0)
			var seg := length / float(pieces)
			var along := -length * 0.5 + seg * (float(k) + 0.5)
			var pos := c + (Vector3(along, 0, 0) if along_x else Vector3(0, 0, along))
			pos.y = (hgt - depth) * 0.5
			var bsize := Vector3(seg * 0.99, hgt + depth, dims.z) if along_x else Vector3(dims.x, hgt + depth, seg * 0.99)
			root.add_child(MeshKit.box_mat(bsize, _stone_mat(), pos))
			_add_box_body(root, Vector3(bsize.x, hgt, bsize.z), Vector3(pos.x, hgt * 0.5, pos.z))
	var beam := MeshKit.box_mat(Vector3(0.35, 0.35, size.y * 0.9), MeshKit.pbr(Color("#4a3a2a"), 0.9),
		Vector3(0.6, 1.6, 0))
	beam.rotation.x = 0.35
	root.add_child(beam)


func _build_crane(root: Node3D, _p: Dictionary) -> void:
	var wood := MeshKit.pbr(Color("#5b4632"), 0.88)
	for x in [-1.2, 1.2]:
		var post := MeshKit.box_mat(Vector3(0.3, 6.5, 0.3), wood, Vector3(float(x), 2.75, 0))
		post.rotation.z = -float(x) * 0.06
		root.add_child(post)
	root.add_child(MeshKit.box_mat(Vector3(3.0, 0.3, 0.3), wood, Vector3(0, 5.6, 0)))
	var jib := MeshKit.box_mat(Vector3(0.28, 0.28, 6.0), wood, Vector3(0, 5.9, 2.4))
	jib.rotation.x = -0.25
	root.add_child(jib)
	root.add_child(MeshKit.box_mat(Vector3(0.05, 3.2, 0.05), MeshKit.pbr(Color("#8a7a5a"), 0.95), Vector3(0, 4.4, 4.9)))
	root.add_child(MeshKit.box_mat(Vector3(0.9, 0.7, 0.9), _stone_mat(), Vector3(0, 2.6, 4.9)))
	_add_box_body(root, Vector3(3.0, 6.0, 0.6), Vector3(0, 3.0, 0))


func _build_block_pile(root: Node3D, p: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(p["id"]))
	var mat := _stone_mat()
	root.add_child(MeshKit.box_mat(Vector3(1.2, 0.8, 0.8), mat, Vector3(-0.6, 0.3, 0)))
	root.add_child(MeshKit.box_mat(Vector3(1.1, 0.8, 0.8), mat, Vector3(0.65, 0.3, 0.1)))
	var top := MeshKit.box_mat(Vector3(1.1, 0.7, 0.75), mat, Vector3(0.0, 1.05, 0.0))
	top.rotation.y = rng.randf_range(-0.4, 0.4)
	root.add_child(top)
	_add_box_body(root, Vector3(2.5, 1.4, 1.0), Vector3(0, 0.6, 0))


# --- water ------------------------------------------------------------------

func _water_material() -> ShaderMaterial:
	if _water_mat != null:
		return _water_mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
// Water depth comes from the same baked terrain height grid the grass uses,
// so shore fade and colour absorption work in every renderer.
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform float half_size = 512.0;
uniform float grid_step = 4.0;
uniform float grid_size = 257.0;
uniform float water_y = -0.55;
uniform vec3 shallow : source_color = vec3(0.24, 0.29, 0.22);
uniform vec3 deep : source_color = vec3(0.03, 0.075, 0.085);
uniform float absorb = 0.6;
uniform vec2 flow = vec2(0.0, 0.0);
varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float waves(vec2 p, float t) {
	float h = vnoise(p * 0.35 + vec2(t * 0.11, t * 0.07));
	h += vnoise(p * 0.9 - vec2(t * 0.17, -t * 0.13)) * 0.5;
	h += vnoise(p * 2.3 + vec2(-t * 0.31, t * 0.23)) * 0.25;
	return h;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz + flow * TIME;
	float e = 0.15;
	float h0 = waves(p, TIME);
	float hx = waves(p + vec2(e, 0.0), TIME);
	float hz = waves(p + vec2(0.0, e), TIME);
	vec3 n_world = normalize(vec3((h0 - hx) * 0.8, e * 4.0, (h0 - hz) * 0.8));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	vec2 hm_uv = ((wpos.xz + vec2(half_size)) / grid_step + 0.5) / grid_size;
	vec4 hm = texture(height_map, hm_uv);
	float floor_h = hm.r;
	if (hm.b > water_y + 0.6) {
		discard;
	}
	float water_depth = max(water_y - floor_h, 0.0);
	float k = 1.0 - exp(-water_depth * absorb);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = mix(shallow, deep, k);
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	ALPHA = clamp(smoothstep(0.0, 0.4, water_depth) * (mix(0.5, 0.95, k) + fres * 0.5), 0.0, 1.0);
}
"""
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = sh
	_water_mat.set_shader_parameter("half_size", HALF)
	_water_mat.set_shader_parameter("grid_step", CELL)
	_water_mat.set_shader_parameter("grid_size", float(SAMPLES))
	_water_mat.set_shader_parameter("water_y", WATER_Y)
	_water_mat.set_shader_parameter("height_map", height_texture())
	return _water_mat


func _build_water() -> void:
	var root := Node3D.new()
	root.name = "Water"
	add_child(root)

	# River ribbon, subdivided and wider than the channel: the shoreline is where
	# the carved terrain rises through the water plane.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector2] = []
	for i in range(river.size() - 1):
		var a := river[i]
		var b := river[i + 1]
		var steps := int(ceil(a.distance_to(b) / 4.0))
		for k in steps:
			pts.append(a.lerp(b, float(k) / float(steps)))
	pts.append(river[river.size() - 1])
	var along := 0.0
	for i in pts.size():
		var p := pts[i]
		var prev := pts[maxi(i - 1, 0)]
		var next := pts[mini(i + 1, pts.size() - 1)]
		var tangent := (next - prev).normalized()
		var perp := Vector2(-tangent.y, tangent.x)
		if i > 0:
			along += p.distance_to(pts[i - 1])
		var left := p + perp * 17.0
		var right := p - perp * 17.0
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, along))
		st.add_vertex(Vector3(left.x, WATER_Y, left.y))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, along))
		st.add_vertex(Vector3(right.x, WATER_Y, right.y))
	for i in pts.size() - 1:
		var a := i * 2
		st.add_index(a)
		st.add_index(a + 1)
		st.add_index(a + 2)
		st.add_index(a + 1)
		st.add_index(a + 3)
		st.add_index(a + 2)
	var river_mi := MeshInstance3D.new()
	river_mi.name = "River"
	river_mi.mesh = st.commit()
	var river_mat := _water_material().duplicate() as ShaderMaterial
	river_mat.set_shader_parameter("flow", Vector2(-0.35, 0.9))
	river_mi.material_override = river_mat
	river_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(river_mi)

	for spec in [["Pond", POND, 19.0], ["Lake", LAKE, LAKE_R + 11.0]]:
		var disc := PlaneMesh.new()
		disc.size = Vector2.ONE * float(spec[2]) * 2.0
		disc.subdivide_width = 8
		disc.subdivide_depth = 8
		var mi := MeshInstance3D.new()
		mi.name = String(spec[0])
		mi.mesh = disc
		mi.material_override = _water_material()
		var at: Vector2 = spec[1]
		mi.position = Vector3(at.x, WATER_Y - 0.02, at.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

	for b in _bridges:
		_build_bridge(root, b)


func _build_bridge(root: Node3D, spec: Dictionary) -> void:
	var at: Vector2 = spec["at"]
	var dir: Vector2 = spec["dir"]
	var length := float(spec["len"])
	var width := float(spec["width"])
	var deck := float(spec["deck"])
	var jetty := bool(spec["jetty"])
	var bridge := Node3D.new()
	bridge.name = "Jetty" if jetty else "Bridge"
	bridge.position = Vector3(at.x, 0.0, at.y)
	bridge.rotation.y = atan2(dir.x, dir.y)
	root.add_child(bridge)
	var wood := MeshKit.pbr(Color("#6a5038"), 0.85)
	var wood_dark := MeshKit.pbr(Color("#45352a"), 0.9)
	var arch_h := 0.0 if jetty else 0.6
	var planks := int(length / 1.0)
	for i in planks:
		var zz := -length * 0.5 + (float(i) + 0.5) * length / float(planks)
		var arch := sin((float(i) + 0.5) / float(planks) * PI) * arch_h
		var plank := MeshKit.box_mat(Vector3(width, 0.12, 0.92), wood, Vector3(0, deck + arch, zz))
		plank.rotation.y = sin(float(i) * 12.9) * 0.02
		bridge.add_child(plank)
	var posts := int(length / 4.0) + 1
	for i in posts:
		var zz := -length * 0.5 + float(i) * length / float(posts - 1)
		var arch := sin(float(i) / float(posts - 1) * PI) * arch_h
		for side in [-1.0, 1.0]:
			var top := deck + arch + (0.0 if jetty else 1.05)
			var bottom := WATER_Y - 2.5
			bridge.add_child(MeshKit.box_mat(Vector3(0.22, top - bottom, 0.22), wood_dark,
				Vector3(float(side) * (width * 0.5 - 0.1), (top + bottom) * 0.5, zz)))
	if not jetty:
		for side in [-1.0, 1.0]:
			for i in posts - 1:
				var z0 := -length * 0.5 + float(i) * length / float(posts - 1)
				var z1 := -length * 0.5 + float(i + 1) * length / float(posts - 1)
				var y0 := deck + sin(float(i) / float(posts - 1) * PI) * arch_h + 1.0
				var y1 := deck + sin(float(i + 1) / float(posts - 1) * PI) * arch_h + 1.0
				var rail := MeshKit.box_mat(Vector3(0.12, 0.12, z1 - z0 + 0.1), wood_dark,
					Vector3(float(side) * (width * 0.5 - 0.1), (y0 + y1) * 0.5, (z0 + z1) * 0.5))
				rail.rotation.x = -atan2(y1 - y0, z1 - z0)
				bridge.add_child(rail)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 0.5, length + 1.0)
	col.shape = shape
	col.position = Vector3(0, deck - 0.2 + arch_h * 0.6, 0)
	body.add_child(col)
	bridge.add_child(body)


# --- lighting ---------------------------------------------------------------

func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42, 38, 0)
	sun.light_energy = 1.35
	sun.light_color = Color("#fff4e2")
	sun.light_angular_distance = 0.53
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.42
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)

	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	if compat:
		# The Compatibility renderer has no sun data in sky shaders; use an
		# analytic sky tuned to match the physical one.
		var psky := ProceduralSkyMaterial.new()
		psky.sky_top_color = Color("#4f7fb8")
		psky.sky_horizon_color = Color("#b4c6d6")
		psky.sky_curve = 0.12
		psky.ground_horizon_color = Color("#a3adb0")
		psky.ground_bottom_color = Color("#6b7366")
		psky.sun_angle_max = 8.0
		psky.sun_curve = 0.08
		sky.sky_material = psky
	else:
		sky.sky_material = _physical_sky()

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.15
	env.ssil_enabled = forward_plus
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("#b9c6d2")
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.18
	env.fog_density = 0.0006
	env.fog_sky_affect = 0.12
	env.fog_aerial_perspective = 0.5
	env.volumetric_fog_enabled = forward_plus
	env.volumetric_fog_density = 0.0035
	env.volumetric_fog_albedo = Color(0.92, 0.93, 0.95)
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 160.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_ambient_inject = 0.2
	env.volumetric_fog_sky_affect = 0.15
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 0.98
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


func _physical_sky() -> PhysicalSkyMaterial:
	var sky_mat := PhysicalSkyMaterial.new()
	sky_mat.rayleigh_coefficient = 2.0
	sky_mat.rayleigh_color = Color(0.3, 0.405, 0.6)
	sky_mat.mie_coefficient = 0.006
	sky_mat.mie_eccentricity = 0.8
	sky_mat.mie_color = Color(0.69, 0.729, 0.812)
	sky_mat.turbidity = 8.0
	sky_mat.sun_disk_scale = 1.0
	sky_mat.ground_color = Color(0.22, 0.24, 0.2)
	sky_mat.energy_multiplier = 1.0
	return sky_mat


# --- trees and props ----------------------------------------------------------

func _build_props() -> void:
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)
	tree_groups.clear()
	debris_groups.clear()

	for i in 5:
		_scatter_trees(root, "res://assets/models/nature/CommonTree_%d.gltf" % (i + 1), 130, 0.85, 1.35, "broadleaf")
	for i in 5:
		_scatter_trees(root, "res://assets/models/nature/Pine_%d.gltf" % (i + 1), 95, 0.85, 1.4, "pine")
	for i in 3:
		_scatter_trees(root, "res://assets/models/nature/TwistedTree_%d.gltf" % (i + 1), 26, 0.85, 1.3, "broadleaf")
	for i in 2:
		_scatter_trees(root, "res://assets/models/nature/DeadTree_%d.gltf" % (i + 1), 16, 0.8, 1.2, "any")

	_scatter_asset(root, "res://assets/models/nature/Bush_Common.gltf", 140, 0.7, 1.3, false)
	_scatter_asset(root, "res://assets/models/nature/Bush_Common_Flowers.gltf", 70, 0.7, 1.2, false)
	_build_hedgerows(root)
	for i in 3:
		_scatter_rocks(root, "res://assets/models/nature/Rock_Medium_%d.gltf" % (i + 1), 70, 0.6, 1.6, true)
		_scatter_rocks(root, "res://assets/models/nature/Pebble_Round_%d.gltf" % (i + 1), 30, 0.7, 1.4, false)
	for path in [
		"res://assets/models/nature/Fern_1.gltf",
		"res://assets/models/nature/Plant_1_Big.gltf",
		"res://assets/models/nature/Plant_7_Big.gltf",
		"res://assets/models/nature/Clover_1.gltf",
	]:
		_scatter_asset(root, path, 45, 0.8, 1.4, true)
	_scatter_asset(root, "res://assets/models/nature/Flower_3_Group.gltf", 45, 0.8, 1.2, false)
	_scatter_asset(root, "res://assets/models/nature/Flower_4_Group.gltf", 45, 0.8, 1.2, false)
	_scatter_asset(root, "res://assets/models/nature/Mushroom_Common.gltf", 22, 0.8, 1.3, true)
	_scatter_asset(root, "res://assets/models/nature/Mushroom_Laetiporus.gltf", 18, 0.8, 1.3, true)

	var grass := Grass.new()
	grass.name = "Grass"
	root.add_child(grass)
	grass.setup(self, 110000)


func _scatter_trees(parent: Node3D, path: String, count: int, s_min: float, s_max: float, kind: String) -> void:
	var xforms: Array[Transform3D] = []
	var tries := 0
	while xforms.size() < count and tries < count * 60:
		tries += 1
		var x := _rng.randf_range(-HALF + 40.0, HALF - 40.0)
		var z := _rng.randf_range(-HALF + 40.0, HALF - 40.0)
		if not _ground_ok(x, z, true):
			continue
		var h := height_at(x, z)
		var dens := _forest_density(x, z)
		var pine := _pine_preference(x, z, h)
		if kind == "pine":
			dens *= 0.25 + pine
		elif kind == "broadleaf":
			dens *= 1.0 - pine * 0.8
		if _rng.randf() > dens:
			continue
		var s := _rng.randf_range(s_min, s_max)
		var la := _rng.randf_range(0.0, TAU)
		var lean := Basis(Vector3(cos(la), 0.0, sin(la)), _rng.randf_range(0.0, 0.035))
		xforms.append(Transform3D(lean * Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s),
			Vector3(x, h - 0.18 * s, z)))
	if xforms.is_empty():
		return
	var mmis := ModelKit.scatter_nodes(parent, path, xforms, true)
	var body := StaticBody3D.new()
	body.name = "Colliders_" + path.get_file().get_basename()
	body.collision_layer = 16
	body.collision_mask = 0
	parent.add_child(body)
	var bodies: Array = []
	for xf in xforms:
		var s := xf.basis.get_scale().x
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.55, 3.4, 0.55) * s
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = xf.origin + Vector3.UP * 1.9 * s
		body.add_child(col)
		bodies.append(col)
	tree_groups.append({"path": path, "mmis": mmis, "xforms": xforms, "bodies": bodies})


func _scatter_asset(parent: Node, path: String, count: int, s_min: float, s_max: float, shade: bool) -> void:
	var xforms: Array[Transform3D] = []
	var tries := 0
	while xforms.size() < count and tries < count * 25:
		tries += 1
		var x := _rng.randf_range(-HALF + 40.0, HALF - 40.0)
		var z := _rng.randf_range(-HALF + 40.0, HALF - 40.0)
		if not _ground_ok(x, z, false):
			continue
		if shade and _rng.randf() > _forest_density(x, z) * 1.5 + 0.1:
			continue
		var s := _rng.randf_range(s_min, s_max)
		xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s),
			Vector3(x, height_at(x, z) - 0.05 * s, z)))
	var mmis := ModelKit.scatter_nodes(parent, path, xforms, false)
	debris_groups.append({"path": path, "mmis": mmis, "xforms": xforms, "bodies": []})


func _scatter_rocks(parent: Node3D, path: String, count: int, s_min: float, s_max: float, collide: bool) -> void:
	var xforms: Array[Transform3D] = []
	var tries := 0
	while xforms.size() < count and tries < count * 25:
		tries += 1
		var x := _rng.randf_range(-HALF + 40.0, HALF - 40.0)
		var z := _rng.randf_range(-HALF + 40.0, HALF - 40.0)
		if not _ground_ok(x, z, false):
			continue
		var s := _rng.randf_range(s_min, s_max)
		# Rocks favour slopes, the quarry, the ridge and the watchtower hill.
		var bias := 0.35 + _slope_at(x, z) * 1.5
		if Vector2(x - QUARRY.x, z - QUARRY.y).length() < 45.0 or Vector2(x, z).length() > 230.0:
			bias += 0.5
		if _rng.randf() > bias:
			continue
		xforms.append(_ground_xform(x, z, s, _rng.randf_range(0.0, TAU), 0.28))
	var mmis := ModelKit.scatter_nodes(parent, path, xforms, collide)
	var bodies: Array = []
	debris_groups.append({"path": path, "mmis": mmis, "xforms": xforms, "bodies": bodies})
	if collide and not xforms.is_empty():
		var body := StaticBody3D.new()
		body.name = "Colliders_" + path.get_file().get_basename()
		body.collision_layer = 16
		body.collision_mask = 0
		parent.add_child(body)
		for xf in xforms:
			var s := xf.basis.get_scale().x
			var shape := BoxShape3D.new()
			shape.size = Vector3(1.5, 1.1, 1.5) * s
			var col := CollisionShape3D.new()
			col.shape = shape
			col.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + xf.basis.y.normalized() * 0.45 * s)
			body.add_child(col)
			bodies.append(col)


## Transform standing on the terrain, aligned to its normal and sunk by
## `sink` x scale (rocks bed into the soil instead of perching on it).
func _ground_xform(x: float, z: float, s: float, yaw: float, sink: float) -> Transform3D:
	var n := _normal_at(x, z)
	var basis := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)
	return Transform3D(basis.scaled(Vector3.ONE * s), Vector3(x, height_at(x, z), z) - n * sink * s)


func _build_hedgerows(parent: Node3D) -> void:
	var xforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 9500
	for f in fields:
		var size: Vector2 = f["size"]
		var c: Vector2 = f["c"]
		var yaw := float(f["yaw"])
		var hx := size.x * 0.5 + 1.2
		var hz := size.y * 0.5 + 1.2
		var edges := [[Vector2(-hx, -hz), Vector2(hx, -hz)], [Vector2(hx, -hz), Vector2(hx, hz)],
			[Vector2(hx, hz), Vector2(-hx, hz)], [Vector2(-hx, hz), Vector2(-hx, -hz)]]
		for e in edges:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var n := int(a.distance_to(b) / 2.3)
			for k in n:
				var l := a.lerp(b, (float(k) + 0.5) / float(n)) + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
				var w := _to_world(l, c, yaw)
				if _road_dist(w.x, w.y) < 4.0 or _water_dist(w.x, w.y) < 2.0 or _footprint_blocked(w.x, w.y, 1.0):
					continue
				var s := rng.randf_range(0.9, 1.3)
				xforms.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.8, 1.1), s)),
					Vector3(w.x, height_at(w.x, w.y) - 0.1, w.y)))
	ModelKit.scatter_nodes(parent, "res://assets/models/nature/Bush_Common.gltf", xforms, true)


func _ground_ok(x: float, z: float, tree: bool) -> bool:
	if _road_dist(x, z) < (5.5 if tree else 3.0):
		return false
	if _water_dist(x, z) < (9.0 if tree else 2.0):
		return false
	if Vector2(x - ARENA.x, z - ARENA.z).length() < (36.0 if tree else 30.0):
		return false
	if _is_town(x, z):
		return false
	if _field_at(x, z) >= 0:
		return false
	if _footprint_blocked(x, z, 3.0 if tree else 1.0):
		return false
	if absf(x - NORTH_GATE.x) < 14.0 and z < -215.0 and z > -380.0:
		return false
	if _slope_at(x, z) > (0.72 if tree else 0.8):
		return false
	return true


func _is_town(x: float, z: float) -> bool:
	for c in clearings:
		var p: Vector2 = c["p"]
		var r := float(c["r"])
		if r >= 12.0 and Vector2(x - p.x, z - p.y).length() < r * 0.9:
			return true
	return false


# --- dressing -----------------------------------------------------------------

func _spawn_grounded(parent: Node3D, path: String, x: float, z: float, height: float, yaw: float,
		sink: float, align: bool) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	if align:
		var n := _normal_at(x, z)
		holder.transform = Transform3D(Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw),
			Vector3(x, height_at(x, z), z) - n * sink)
	else:
		holder.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, height_at(x, z) - sink, z))
	ModelKit.spawn(holder, path, Vector3.ZERO, height, 0.0, {})
	return holder


func _build_abbey_dressing() -> void:
	var root := _container("Abbey")
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		var x := ABBEY.x + cos(a) * 15.0
		var z := ABBEY.z + sin(a) * 13.0
		if _road_dist(x, z) < 4.0 or _footprint_blocked(x, z, 1.0):
			continue
		var tree := _spawn_grounded(root, "res://assets/models/nature/DeadTree_%d.gltf" % (i % 2 + 1), x, z,
			5.5 + float(i % 3), a, 0.25, false)
		ModelKit.add_capsule_collider(tree, 0.28, 2.8, 1.4, 16)
	for i in 10:
		var a := TAU * float(i) / 10.0
		var x := ABBEY.x + cos(a) * 12.5
		var z := ABBEY.z + sin(a) * 11.0
		if _road_dist(x, z) < 3.0 or _footprint_blocked(x, z, 0.5):
			continue
		var rock := _spawn_grounded(root, "res://assets/models/nature/Rock_Medium_%d.gltf" % (i % 3 + 1), x, z,
			0.8, a, 0.25, true)
		ModelKit.add_box_collider(rock, 0.75)


func _build_arena_dressing() -> void:
	var root := Node3D.new()
	root.name = "Arena"
	add_child(root)
	for i in 12:
		var a := TAU * float(i) / 12.0 + 0.26
		var x := ARENA.x + cos(a) * 31.0
		var z := ARENA.z + sin(a) * 31.0
		var hgt := _rng.randf_range(6.0, 8.5)
		if _road_dist(x, z) < 5.0:
			continue
		var tree := _spawn_grounded(root, "res://assets/models/nature/TwistedTree_%d.gltf" % (i % 3 + 1),
			x, z, hgt, a, 0.3, false)
		tree.rotation.z = 0.03 * sin(float(i) * 1.7)
		ModelKit.add_capsule_collider(tree, 0.3, 3.0, 1.5, 16)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.4
		var x := ARENA.x + cos(a) * 21.0
		var z := ARENA.z + sin(a) * 21.0
		var hgt := _rng.randf_range(4.5, 6.5)
		if _road_dist(x, z) < 4.0:
			continue
		var dead := _spawn_grounded(root, "res://assets/models/nature/DeadTree_%d.gltf" % (i % 2 + 1),
			x, z, hgt, a, 0.25, false)
		ModelKit.add_capsule_collider(dead, 0.28, 2.8, 1.4, 16)
	var big := _spawn_grounded(root, "res://assets/models/nature/DeadTree_1.gltf", ARENA.x + 14.0, ARENA.z + 18.0,
		9.5, 0.7, 0.3, false)
	ModelKit.add_capsule_collider(big, 0.35, 3.4, 1.7, 16)
	for i in 14:
		var a := _rng.randf_range(0, TAU)
		var r := _rng.randf_range(8, 27)
		var rock := _spawn_grounded(root, "res://assets/models/nature/Rock_Medium_%d.gltf" % (i % 3 + 1),
			ARENA.x + cos(a) * r, ARENA.z + sin(a) * r, _rng.randf_range(0.5, 1.2), _rng.randf_range(0, TAU), 0.2, true)
		ModelKit.add_box_collider(rock, 0.75)


func _build_quarry_dressing() -> void:
	var root := _container("Quarry")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9450
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(15.0, 19.0)
		var x := QUARRY.x + cos(a) * r
		var z := QUARRY.y + sin(a) * r
		var hgt := rng.randf_range(1.2, 2.6)
		var yaw := rng.randf_range(0, TAU)
		if _road_dist(x, z) < 4.5:
			continue
		var rock := _spawn_grounded(root, "res://assets/models/nature/Rock_Medium_%d.gltf" % (i % 3 + 1), x, z,
			hgt, yaw, 0.4, true)
		ModelKit.add_box_collider(rock, 0.75)


## Barricade across the Thornwall pass; it sinks away once the Thornwarden is
## defeated ("The road north opens").
func _build_north_gate() -> void:
	_north_gate = Node3D.new()
	_north_gate.name = "NorthGate"
	add_child(_north_gate)
	var y := height_at(NORTH_GATE.x, NORTH_GATE.y)
	_north_gate.position = Vector3(NORTH_GATE.x, y, NORTH_GATE.y)
	var visual := Node3D.new()
	visual.name = "Barricade"
	_north_gate.add_child(visual)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9600
	for row in 3:
		for k in 9:
			var x := -14.0 + float(k) * 3.5 + rng.randf_range(-0.4, 0.4)
			var lg := ModelKit.spawn(visual, "res://assets/models/props/log.glb",
				Vector3(x, 0.0, rng.randf_range(-0.5, 0.5)), 0.55 + float(row) * 0.1, rng.randf_range(-0.3, 0.3), {})
			if lg != null:
				lg.scale = Vector3(lg.scale.x * 2.2, lg.scale.y, lg.scale.z)
				lg.position.y = height_at(NORTH_GATE.x + x, NORTH_GATE.y) - y + float(row) * 0.55 - 0.1
				lg.rotation.z = rng.randf_range(-0.15, 0.15)
	for k in 8:
		var x := rng.randf_range(-13.0, 13.0)
		var tree := ModelKit.spawn(visual, "res://assets/models/nature/DeadTree_%d.gltf" % (k % 2 + 1),
			Vector3(x, height_at(NORTH_GATE.x + x, NORTH_GATE.y + 1.0) - y - 0.3, rng.randf_range(0.5, 2.5)),
			rng.randf_range(3.0, 4.5), rng.randf_range(0, TAU), {})
		if tree != null:
			tree.rotation.z = rng.randf_range(-0.6, 0.6)
	var body := StaticBody3D.new()
	body.name = "GateBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	col.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(34.0, 6.0, 2.5)
	col.shape = shape
	col.position = Vector3(0, 2.0, 0)
	body.add_child(col)
	_north_gate.add_child(body)
	_set_gate_open(false, false)


func _set_gate_open(open: bool, animate: bool) -> void:
	_gate_open = open
	if _north_gate == null:
		return
	var visual := _north_gate.get_node_or_null("Barricade") as Node3D
	var col := _north_gate.get_node_or_null("GateBody/Shape") as CollisionShape3D
	if col != null:
		col.set_deferred("disabled", open)
	if visual != null:
		if open and animate:
			visual.visible = true
			var tw := create_tween()
			tw.tween_property(visual, "position:y", -5.0, 3.0).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(func() -> void: visual.visible = false)
		else:
			visual.position.y = -5.0 if open else 0.0
			visual.visible = not open
	if animate and nav != null:
		nav.rebake.call_deferred()


## True once the Thornwarden is down and the pass barricade has been cleared.
func is_north_road_open() -> bool:
	return _gate_open


# --- contracts ---------------------------------------------------------------

## World layout for the mini map / quest arrow (see README "World contracts").
func map_features() -> Dictionary:
	var road_list: Array = []
	for r in roads:
		road_list.append(PackedVector2Array(r))
	var water: Array = [
		{"center": POND, "radius": 14.0},
		{"center": LAKE, "radius": LAKE_R + 6.0},
	]
	var buildings: Array = []
	for f in _footprints:
		buildings.append({"pos": f["pos"], "size": f["size"], "yaw": float(f["yaw"])})
	var towns: Array = []
	for s in settlements:
		towns.append({"name": String(s["name"]), "pos": s["p"]})
	var pois: Array = [
		_poi("shrine_first_bell", "Shrine of the First Bell", "shrine", Vector2(-22, 30)),
		_poi("shrine_foundation", "Shrine of the Foundation", "shrine", Vector2(30, -128)),
		_poi("pell", "Pell", "npc", Vector2(5, 46)),
		_poi("arena", "Thornwarden's Hollow", "boss", Vector2(ARENA.x, ARENA.z)),
		_poi("abbey", "Ruined Abbey", "landmark", Vector2(ABBEY.x, ABBEY.z)),
		_poi("north_road", "The Road North", "exit", Vector2(NORTH_EXIT.x, NORTH_EXIT.z)),
		_poi("quarry", "Old Quarry", "landmark", QUARRY),
		_poi("watchtower", "Watchtower Ruins", "landmark", WATCHTOWER),
		_poi("spawn", "Saint's Rest Crossroads", "spawn", Vector2(SPAWN.x, SPAWN.z)),
	]
	return {
		"bounds": MAP_BOUNDS,
		"roads": road_list,
		"rivers": [PackedVector2Array(river)],
		"water": water,
		"buildings": buildings,
		"settlements": towns,
		"pois": pois,
	}


func _poi(id: String, nice: String, kind: String, at: Vector2) -> Dictionary:
	return {"id": id, "name": nice, "kind": kind, "pos": Vector3(at.x, height_at(at.x, at.y), at.y)}


func spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 1.0, SPAWN.z))
