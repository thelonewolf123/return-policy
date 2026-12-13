class_name GroundDestruction
extends Node3D
## WorldDamage: the destructible, persistent world of Saint's Rest.
##
## Every impact is remembered. Craters and Black Sun bowls lower the live
## Terrain3D height image (clamped against a pristine copy taken at setup, so
## repeated hits cannot drill forever); blasts leave scorch decals; props
## tagged "destructible_prop" go intact -> damaged -> destroyed; trees from the
## world's `tree_groups` multimeshes are felled, burnt or absorbed. All of it is
## written to Game.state["world"] and replayed in one silent batch on load.
##
## Prop contract (from the world builders): root Node3D in group
## "destructible_prop" with metas prop_id (String), prop_hp (float) and
## prop_kind ("building" | "fence" | "prop"); StaticBody3D colliders below it.

const CHUNKS_PER_CRATER := 9
const MAX_LIVE_CHUNKS := 70
## Cumulative damage can never sink ground more than this below the original.
const MAX_DEPTH_BELOW := 16.0
const MAX_RAISE := 2.5
const MAX_SCORCH := 400
const DAMAGED_AT := 0.6
const TREE_FELL_POWER := 70.0
const TREE_BURN_POWER := 190.0
const SCORCH_LAYER := 1 << 19

var terrain: Terrain3D
var world: Node = null
var spacing := 1.0
var region_size := 512
## Craters made this session (kept for older callers / tests).
var craters := 0
## Tests and headless tools may turn the debounced autosave off.
var autosave := true

var _chunk_mesh: BoxMesh
var _rock_mat: StandardMaterial3D
var _dark_overlay: StandardMaterial3D
var _originals := {}
## Untouched control (texture) and colour maps, so torn ground can be painted
## as raw earth and rock and restored on a new game.
var _orig_ctrl := {}
var _orig_col := {}
var _paint_dirty := false
const TEX_DIRT := 1
const TEX_ROCK := 2
## Exposed earth tint (multiplies the dirt/rock albedo) for torn ground.
const TORN_TINT := Color(0.74, 0.66, 0.58)
var _terrain_dirty := false
var _live_chunks := 0
var _scorch_tex: ImageTexture
var _scorch_nodes: Array[Decal] = []
var _scorch_root: Node3D
var _rubble := {}
var _tree_nodes := {}
var _tree_saved := {}
var _tree_index: Array = []
var _tree_index_built := false
var _tree_down := {}


func setup(p_terrain: Terrain3D, p_spacing: float, p_region_size: int, p_world: Node = null) -> void:
	terrain = p_terrain
	world = p_world
	spacing = maxf(p_spacing, 0.25)
	region_size = p_region_size
	add_to_group("ground_damage")
	add_to_group("world_damage")
	_chunk_mesh = BoxMesh.new()
	_chunk_mesh.size = Vector3.ONE
	_rock_mat = MeshKit.mat(Color("#756f61"), 0.0)
	_rock_mat.roughness = 1.0
	_dark_overlay = StandardMaterial3D.new()
	_dark_overlay.albedo_color = Color(0.05, 0.035, 0.03, 0.42)
	_dark_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dark_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scorch_root = Node3D.new()
	_scorch_root.name = "Scorch"
	add_child(_scorch_root)
	_snapshot_originals()
	if terrain != null:
		terrain.render_layers = terrain.render_layers | SCORCH_LAYER
	if not Events.world_state_loaded.is_connected(_on_world_state_loaded):
		Events.world_state_loaded.connect(_on_world_state_loaded)
	# A save may already be in memory (Continue pressed before setup).
	if not (Game.world()["craters"] as Array).is_empty() or not (Game.world()["props"] as Dictionary).is_empty() \
			or not (Game.world()["trees"] as Dictionary).is_empty() or not (Game.world()["scorch"] as Array).is_empty():
		apply_world_state.call_deferred()


func _regions() -> Array:
	if terrain == null or terrain.data == null:
		return []
	return terrain.data.region_locations


func _snapshot_originals() -> void:
	_originals.clear()
	_orig_ctrl.clear()
	_orig_col.clear()
	for loc in _regions():
		var region := terrain.data.get_region(loc)
		if region == null:
			continue
		var image := region.get_map(Terrain3DRegion.TYPE_HEIGHT)
		if image != null and not image.is_empty():
			_originals[Vector2i(loc)] = image.duplicate() as Image
		var ctrl := region.get_map(Terrain3DRegion.TYPE_CONTROL)
		if ctrl != null and not ctrl.is_empty():
			_orig_ctrl[Vector2i(loc)] = ctrl.duplicate() as Image
		var col := region.get_map(Terrain3DRegion.TYPE_COLOR)
		if col != null and not col.is_empty():
			_orig_col[Vector2i(loc)] = col.duplicate() as Image


# --- terrain ----------------------------------------------------------------

## A blast crater: bowl with a small raised lip, rubble, dust. Recorded.
func crater(at: Vector3, radius: float, depth: float) -> bool:
	if not _carve(at, radius, depth, "crater"):
		return false
	_commit()
	_record_crater(at, radius, depth, "crater")
	craters += 1
	_spawn_rubble(at, radius, depth)
	Vfx.shockwave(get_parent(), at, radius * 0.9, Color(0.55, 0.5, 0.42), 0.55)
	Vfx.burst(get_parent(), at + Vector3.UP * 0.25, Color(0.72, 0.66, 0.55), 22, radius * 1.4, 0.15, 0.8)
	Game.shake(clampf(radius * 0.06, 0.25, 0.9))
	Audio.play("stone", at, 0.05)
	return true


## A smooth, lipless bowl (Black Sun). `record` false for progressive steps.
func bowl(at: Vector3, radius: float, depth: float, record: bool = true) -> bool:
	if not _carve(at, radius, depth, "bowl"):
		return false
	_commit()
	if record:
		_record_crater(at, radius, depth, "bowl")
	return true


func record_bowl(at: Vector3, radius: float, depth: float) -> void:
	_record_crater(at, radius, depth, "bowl")


func _record_crater(at: Vector3, radius: float, depth: float, kind: String) -> void:
	var list: Array = Game.world()["craters"]
	# Repeated hits on the same spot deepen one record instead of piling up.
	for i in range(list.size() - 1, maxi(list.size() - 8, 0) - 1, -1):
		var c: Dictionary = list[i]
		if String(c.get("k", "")) == kind and absf(float(c["r"]) - radius) < 0.05 \
				and Vector2(float(c["x"]) - at.x, float(c["z"]) - at.z).length() < 0.5:
			c["d"] = float(c["d"]) + depth
			_changed()
			return
	list.append({"x": snappedf(at.x, 0.01), "z": snappedf(at.z, 0.01), "r": snappedf(radius, 0.01),
		"d": snappedf(depth, 0.001), "k": kind})
	_changed()


func _profile(d: float, depth: float, kind: String) -> float:
	if kind == "bowl":
		# A real pit: a flat floor out to half the radius, then steep walls
		# that rise smoothly back to the untouched ground at the rim.
		return depth * (1.0 - smoothstep(0.5, 1.0, d))
	var dig := pow(1.0 - d, 1.45) * depth
	var lip := smoothstep(0.72, 1.0, d) * (1.0 - smoothstep(0.92, 1.0, d)) * depth * 0.22
	return dig - lip


## Lowers the live height image(s). Returns true when any pixel changed.
func _carve(at: Vector3, radius: float, depth: float, kind: String) -> bool:
	if terrain == null or terrain.data == null or radius <= 0.0 or depth == 0.0:
		return false
	var locs := {}
	for corner in [Vector3(-radius, 0, -radius), Vector3(radius, 0, -radius),
			Vector3(-radius, 0, radius), Vector3(radius, 0, radius), Vector3.ZERO]:
		var loc := terrain.data.get_region_location(at + corner)
		if terrain.data.has_region(loc):
			locs[Vector2i(loc)] = true
	var vgrid: Vector2i = terrain.data.world_to_vgrid(at)
	var r_px := radius / spacing
	var reach := int(ceil(r_px))
	var changed := false
	for loc in locs.keys():
		var region := terrain.data.get_region(loc)
		if region == null:
			continue
		var image := region.get_map(Terrain3DRegion.TYPE_HEIGHT)
		if image == null or image.is_empty():
			continue
		var orig: Image = _originals.get(loc)
		var ctrl_img := region.get_map(Terrain3DRegion.TYPE_CONTROL)
		var col_img := region.get_map(Terrain3DRegion.TYPE_COLOR)
		var o_ctrl: Image = _orig_ctrl.get(Vector2i(loc))
		var o_col: Image = _orig_col.get(Vector2i(loc))
		var can_paint := ctrl_img != null and not ctrl_img.is_empty() and o_ctrl != null \
			and col_img != null and not col_img.is_empty() and o_col != null
		var center: Vector2i = vgrid - Vector2i(loc) * region_size
		var touched := false
		for dy in range(-reach, reach + 1):
			var py := center.y + dy
			if py < 0 or py >= region_size:
				continue
			for dx in range(-reach, reach + 1):
				var px := center.x + dx
				if px < 0 or px >= region_size:
					continue
				var d := sqrt(float(dx * dx + dy * dy)) / r_px
				if d > 1.0:
					continue
				var cur := image.get_pixel(px, py).r
				var base := orig.get_pixel(px, py).r if orig != null else cur
				var h := clampf(cur - _profile(d, depth, kind), base - MAX_DEPTH_BELOW, base + MAX_RAISE)
				image.set_pixel(px, py, Color(h, 0.0, 0.0, 1.0))
				touched = true
				if can_paint:
					_paint_torn(ctrl_img, col_img, o_ctrl, o_col, px, py, base - h)
		if touched:
			region.edited = true
			changed = true
	if changed:
		_terrain_dirty = true
	return changed


## Torn ground shows raw earth, turning to rock where it is cut deep.
func _paint_torn(ctrl: Image, col: Image, o_ctrl: Image, o_col: Image, px: int, py: int, lowered: float) -> void:
	if lowered < 0.25:
		ctrl.set_pixel(px, py, o_ctrl.get_pixel(px, py))
		col.set_pixel(px, py, o_col.get_pixel(px, py))
		return
	var rock := clampf((lowered - 1.5) / 5.0, 0.0, 1.0)
	var bits: int = Terrain3DUtil.enc_base(TEX_DIRT) | Terrain3DUtil.enc_overlay(TEX_ROCK) \
		| Terrain3DUtil.enc_blend(int(round(rock * 255.0)))
	ctrl.set_pixel(px, py, Color(Terrain3DUtil.as_float(bits), 0.0, 0.0, 1.0))
	var oc := o_col.get_pixel(px, py)
	var w := clampf(lowered / 2.5, 0.0, 1.0)
	var c := oc.lerp(TORN_TINT, w)
	c.a = oc.a
	col.set_pixel(px, py, c)
	_paint_dirty = true


## Pushes edited height images to rendering, collision and grass once.
func _commit() -> void:
	if terrain == null or terrain.data == null:
		return
	var edited: Array = []
	for loc in _regions():
		var region := terrain.data.get_region(loc)
		if region != null and region.edited:
			edited.append(loc)
	if edited.is_empty():
		return
	terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT, false, false)
	if _paint_dirty:
		terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, false, false)
		terrain.data.update_maps(Terrain3DRegion.TYPE_COLOR, false, false)
		_paint_dirty = false
	for loc in edited:
		terrain.data.get_region(loc).edited = false
		# Dynamic collision only regenerates around its target, so force it.
		if terrain.collision != null:
			terrain.collision.update(loc, true)
	if world != null and world.has_method("refresh_terrain_visuals"):
		world.call("refresh_terrain_visuals")
	_settle_interactables()


## Shrines and villagers ride the ground down when it caves in under them, so
## nothing quest-critical is left hanging over a pit.
func _settle_interactables() -> void:
	if not is_inside_tree() or world == null or not world.has_method("height_at"):
		return
	for node in get_tree().get_nodes_in_group("interactable"):
		var n := node as Node3D
		if n == null or n is CharacterBody3D:
			continue
		var p := n.global_position
		var g := float(world.call("height_at", p.x, p.z))
		if is_finite(g) and absf(g - p.y) > 0.05:
			n.global_position = Vector3(p.x, g, p.z)


func _restore_terrain() -> void:
	if not _terrain_dirty or terrain == null or terrain.data == null:
		return
	for loc in _originals.keys():
		var region := terrain.data.get_region(loc)
		if region == null:
			continue
		var image := region.get_map(Terrain3DRegion.TYPE_HEIGHT)
		image.copy_from(_originals[loc])
		if _orig_ctrl.has(loc):
			region.get_map(Terrain3DRegion.TYPE_CONTROL).copy_from(_orig_ctrl[loc])
		if _orig_col.has(loc):
			region.get_map(Terrain3DRegion.TYPE_COLOR).copy_from(_orig_col[loc])
		_paint_dirty = true
		region.edited = true
	_terrain_dirty = false


# --- impacts ------------------------------------------------------------------

## The one entry point every spell uses: damages props and trees, scorches the
## ground and, for wide blasts, opens a crater. `power` is roughly the damage.
func impact(at: Vector3, radius: float, power: float, make_crater: bool = true, scorch_it: bool = true) -> void:
	var ground := _ground_y(at)
	var near_ground := absf(at.y - ground) < maxf(2.5, radius * 0.6)
	if make_crater and radius >= 4.0 and near_ground:
		crater(Vector3(at.x, ground, at.z), minf(radius * 0.85, 6.5), clampf(radius * 0.11, 0.6, 1.25))
	if scorch_it and near_ground:
		scorch(Vector3(at.x, _ground_y(at), at.z), clampf(radius * 0.75, 0.6, 7.0))
	damage_props(at, radius, power)
	damage_trees(at, radius, power)


func ground_height(at: Vector3) -> float:
	return _ground_y(at)


func _ground_y(at: Vector3) -> float:
	if world != null and world.has_method("height_at"):
		return float(world.call("height_at", at.x, at.z))
	if terrain != null and terrain.data != null:
		var h := terrain.data.get_height(at)
		if is_finite(h):
			return h
	return at.y


# --- scorch --------------------------------------------------------------------

func scorch(at: Vector3, radius: float) -> void:
	var list: Array = Game.world()["scorch"]
	for i in list.size():
		var s: Dictionary = list[i]
		var sp := Vector2(float(s["x"]), float(s["z"]))
		if sp.distance_to(Vector2(at.x, at.z)) < maxf(radius, float(s["r"])) * 0.5:
			s["r"] = snappedf(minf(maxf(float(s["r"]), radius) + radius * 0.2, 12.0), 0.01)
			s["n"] = int(s.get("n", 1)) + 1
			if i < _scorch_nodes.size() and is_instance_valid(_scorch_nodes[i]):
				_style_scorch(_scorch_nodes[i], s)
			_changed()
			return
	var rec := {"x": snappedf(at.x, 0.01), "y": snappedf(at.y, 0.01), "z": snappedf(at.z, 0.01),
		"r": snappedf(radius, 0.01), "a": snappedf(randf() * TAU, 0.01), "n": 1}
	list.append(rec)
	_scorch_nodes.append(_make_scorch(rec))
	while list.size() > MAX_SCORCH:
		list.pop_front()
		var old: Decal = _scorch_nodes.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	_changed()


func _make_scorch(rec: Dictionary) -> Decal:
	if _scorch_tex == null:
		_scorch_tex = _build_scorch_texture()
	var decal := Decal.new()
	decal.texture_albedo = _scorch_tex
	# Only the terrain carries the scorch layer, so characters never get painted.
	decal.cull_mask = SCORCH_LAYER if terrain != null else 0xFFFFF
	decal.upper_fade = 0.25
	decal.lower_fade = 0.25
	_scorch_root.add_child(decal)
	_style_scorch(decal, rec)
	return decal


func _style_scorch(decal: Decal, rec: Dictionary) -> void:
	var r := float(rec["r"])
	decal.position = Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))
	decal.rotation.y = float(rec.get("a", 0.0))
	decal.size = Vector3(r * 2.0, maxf(4.0, r * 1.4), r * 2.0)
	decal.albedo_mix = clampf(0.62 + 0.1 * float(rec.get("n", 1)), 0.6, 0.95)


func _build_scorch_texture() -> ImageTexture:
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.06
	for y in size:
		for x in size:
			var p := Vector2(x, y) / float(size - 1) * 2.0 - Vector2.ONE
			var d := p.length()
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var edge := 1.0 - smoothstep(0.45 + n * 0.35, 1.0, d)
			var core := 1.0 - smoothstep(0.0, 0.55, d)
			var a := clampf(edge * (0.55 + n * 0.45), 0.0, 1.0)
			var c := Color(0.06, 0.045, 0.035).lerp(Color(0.2, 0.16, 0.12), n * (1.0 - core))
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# --- destructible props ------------------------------------------------------------

func _prop_id(prop: Node) -> String:
	return String(prop.get_meta("prop_id", prop.name))


func _prop_radius(prop: Node3D) -> float:
	if prop.has_meta("_wd_radius"):
		return float(prop.get_meta("_wd_radius"))
	var r := 1.0
	for node in prop.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		if cs.shape == null:
			continue
		var ext := 1.0
		if cs.shape is BoxShape3D:
			var size := (cs.shape as BoxShape3D).size
			ext = Vector2(size.x, size.z).length() * 0.5
		elif cs.shape is CylinderShape3D:
			ext = (cs.shape as CylinderShape3D).radius
		elif cs.shape is SphereShape3D:
			ext = (cs.shape as SphereShape3D).radius
		elif cs.shape is CapsuleShape3D:
			ext = (cs.shape as CapsuleShape3D).radius
		var off := cs.global_position - prop.global_position
		r = maxf(r, Vector2(off.x, off.z).length() + ext)
	prop.set_meta("_wd_radius", r)
	return r


func prop_state(prop: Node) -> String:
	var rec: Variant = (Game.world()["props"] as Dictionary).get(_prop_id(prop))
	return String((rec as Dictionary).get("state", "intact")) if rec is Dictionary else "intact"


func damage_props(at: Vector3, radius: float, power: float) -> int:
	if power <= 0.0 or not is_inside_tree():
		return 0
	var hit := 0
	for node in get_tree().get_nodes_in_group("destructible_prop"):
		var prop := node as Node3D
		if prop == null or not is_instance_valid(prop):
			continue
		var to := prop.global_position - at
		var dist := maxf(Vector2(to.x, to.z).length() - _prop_radius(prop), 0.0)
		if dist > radius + 0.5:
			continue
		var falloff := 1.0 - clampf(dist / maxf(radius, 0.5), 0.0, 1.0) * 0.6
		damage_prop(prop, power * falloff, at)
		hit += 1
	return hit


func damage_prop(prop: Node3D, amount: float, _from: Vector3 = Vector3.INF) -> void:
	var id := _prop_id(prop)
	var props: Dictionary = Game.world()["props"]
	var max_hp := float(prop.get_meta("prop_hp", 100.0))
	var rec: Dictionary = props.get(id, {"hp": max_hp, "state": "intact"})
	var before := String(rec.get("state", "intact"))
	if before == "destroyed" or before == "absorbed":
		return
	rec["hp"] = snappedf(maxf(float(rec.get("hp", max_hp)) - amount, 0.0), 0.1)
	var ratio := float(rec["hp"]) / maxf(max_hp, 0.001)
	var state := "destroyed" if ratio <= 0.0 else ("damaged" if ratio <= DAMAGED_AT else "intact")
	rec["state"] = state
	props[id] = rec
	if state != before:
		_apply_prop_state(prop, state, true)
	_changed()


## Black Sun: everything inside the ring is torn loose. Returns visual pieces
## (copies of the real meshes) for the caller to drag into the singularity.
func absorb_ring(center: Vector3, r_min: float, r_max: float) -> Array[Node3D]:
	var pieces: Array[Node3D] = []
	if not is_inside_tree():
		return pieces
	var flat := Vector2(center.x, center.z)
	for node in get_tree().get_nodes_in_group("destructible_prop"):
		var prop := node as Node3D
		if prop == null or not is_instance_valid(prop):
			continue
		var d := Vector2(prop.global_position.x, prop.global_position.z).distance_to(flat)
		if d < r_min or d >= r_max:
			continue
		var state := prop_state(prop)
		if state == "absorbed":
			continue
		if state != "destroyed":
			pieces.append(_mesh_copy(prop, 12))
		(Game.world()["props"] as Dictionary)[_prop_id(prop)] = {"hp": 0.0, "state": "absorbed"}
		_apply_prop_state(prop, "absorbed", false)
		_changed()
	_ensure_tree_index()
	var trees: Dictionary = Game.world()["trees"]
	for entry in _tree_index:
		var pos: Vector3 = entry["pos"]
		var d2 := Vector2(pos.x, pos.z).distance_to(flat)
		if d2 < r_min or d2 >= r_max:
			continue
		var id := String(entry["id"])
		var prev := ""
		if trees.get(id) is Dictionary:
			prev = String((trees[id] as Dictionary).get("s", ""))
		if prev == "absorbed":
			continue
		if prev == "":
			pieces.append(_tree_copy(entry))
		trees[id] = {"s": "absorbed", "a": 0.0}
		_apply_tree_state(entry, "absorbed", 0.0, false)
		_changed()
	return pieces


func _mesh_copy(prop: Node3D, cap: int) -> Node3D:
	var piece := Node3D.new()
	add_child(piece)
	piece.global_transform = prop.global_transform
	var n := 0
	for node in prop.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.material_override = mi.material_override
		for s in mi.get_surface_override_material_count():
			copy.set_surface_override_material(s, mi.get_surface_override_material(s))
		piece.add_child(copy)
		copy.global_transform = mi.global_transform
		n += 1
		if n >= cap:
			break
	if n == 0:
		piece.add_child(MeshKit.box(Vector3(2, 2, 2), Color(0.5, 0.45, 0.4), Vector3.UP))
	return piece


func _apply_prop_state(prop: Node3D, state: String, effects: bool) -> void:
	var id := _prop_id(prop)
	if not prop.has_meta("_wd_xf"):
		prop.set_meta("_wd_xf", prop.transform)
	var base: Transform3D = prop.get_meta("_wd_xf")
	var kind := String(prop.get_meta("prop_kind", "prop"))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	if _rubble.has(id):
		var old: Node = _rubble[id]
		if is_instance_valid(old):
			old.queue_free()
		_rubble.erase(id)
	match state:
		"intact":
			prop.transform = base
			prop.visible = true
			_set_colliders(prop, true)
			_set_overlay(prop, null)
		"damaged":
			var lean := 0.05 if kind == "building" else (0.22 if kind == "fence" else 0.12)
			var b := base.basis.rotated(Vector3.RIGHT, rng.randf_range(-lean, lean)) \
				.rotated(Vector3.FORWARD, rng.randf_range(-lean, lean))
			prop.transform = Transform3D(b, base.origin - Vector3.UP * lean * 2.0)
			prop.visible = true
			_set_colliders(prop, true)
			_set_overlay(prop, _dark_overlay)
			if effects:
				var top := prop.global_position + Vector3.UP * (_prop_radius(prop) * 0.9)
				Vfx.smolder(top, 1.0 + _prop_radius(prop) * 0.3, 24.0)
				Vfx.sparks(get_parent(), top, Color(1.0, 0.55, 0.2), 14, 5.0, 0.07, 0.9)
				_spawn_rubble(prop.global_position + Vector3.UP, _prop_radius(prop) * 0.8, 0.0, 4)
				Audio.play("crumble", prop.global_position, 0.1)
		"destroyed", "absorbed":
			prop.transform = base
			prop.visible = false
			_set_colliders(prop, false)
			_set_overlay(prop, null)
			if state == "destroyed":
				var pile := _rubble_pile(id, kind, _prop_radius(prop))
				add_child(pile)
				pile.global_position = prop.global_position
				_rubble[id] = pile
				if effects:
					var at := prop.global_position
					_spawn_rubble(at + Vector3.UP * 1.5, _prop_radius(prop), 0.0, 10)
					Vfx.burst(get_parent(), at + Vector3.UP * 1.2, Color(0.6, 0.55, 0.48), 30, 7.0, 0.16, 1.1)
					Vfx.smolder(at + Vector3.UP * 0.6, 1.5 + _prop_radius(prop) * 0.4, 30.0)
					Vfx.flash(at + Vector3.UP * 2.0, Color(1.0, 0.6, 0.3), 4.0, 14.0, 0.4)
					Audio.play("crumble", at, 0.05)
					Game.shake(0.5)


func _set_colliders(root: Node, enabled: bool) -> void:
	for node in root.find_children("*", "CollisionShape3D", true, false):
		(node as CollisionShape3D).set_deferred("disabled", not enabled)
	var bodies: Array = root.find_children("*", "CollisionObject3D", true, false)
	if root is CollisionObject3D:
		bodies.append(root)
	for node in bodies:
		var co := node as CollisionObject3D
		if not co.has_meta("_wd_layer"):
			co.set_meta("_wd_layer", co.collision_layer)
		co.set_deferred("collision_layer", int(co.get_meta("_wd_layer")) if enabled else 0)


func _set_overlay(root: Node, mat: Material) -> void:
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).material_overlay = mat


## Deterministic static rubble: same id, same pile, every load.
func _rubble_pile(id: String, kind: String, radius: float) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "_rubble")
	var pile := Node3D.new()
	pile.name = "Rubble_" + id.validate_node_name()
	var palette: Array = [Color("#7d7468"), Color("#5f574d"), Color("#8f7a5c"), Color("#4a3b2c")]
	if kind == "fence" or kind == "prop":
		palette = [Color("#6b4a30"), Color("#8a6240"), Color("#4f3a28"), Color("#5f574d")]
	var count := 6 if kind == "fence" else (22 if kind == "building" else 10)
	var spread := maxf(radius * 0.8, 0.8)
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * spread
		var s := Vector3(rng.randf_range(0.3, 1.0), rng.randf_range(0.15, 0.5), rng.randf_range(0.3, 1.0))
		s *= clampf(radius * 0.35, 0.5, 2.2) if kind == "building" else 0.7
		var h := (1.0 - r / spread) * clampf(radius * 0.25, 0.2, 1.6)
		var block := MeshKit.box(s, palette[rng.randi() % palette.size()], Vector3(cos(a) * r, h * 0.6, sin(a) * r))
		block.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
		pile.add_child(block)
	if kind == "building":
		# A few charred beams poking out of the heap.
		for i in 3:
			var beam := MeshKit.box(Vector3(0.25, 0.25, rng.randf_range(2.0, 3.8)), Color("#2e241c"),
				Vector3(rng.randf_range(-1, 1) * spread * 0.5, 0.6, rng.randf_range(-1, 1) * spread * 0.5))
			beam.rotation = Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, 0.0)
			pile.add_child(beam)
	return pile


# --- trees -------------------------------------------------------------------------

func _ensure_tree_index() -> void:
	if _tree_index_built:
		return
	if world == null or not ("tree_groups" in world):
		return
	var groups: Variant = world.get("tree_groups")
	if not (groups is Array) or (groups as Array).is_empty():
		return
	_tree_index_built = true
	_tree_index.clear()
	for gi in (groups as Array).size():
		var g: Variant = groups[gi]
		if not (g is Dictionary):
			continue
		var xforms: Array = (g as Dictionary).get("xforms", [])
		for ii in xforms.size():
			var xf: Transform3D = xforms[ii]
			_tree_index.append({"id": "g%d_i%d" % [gi, ii], "g": gi, "i": ii, "pos": xf.origin,
				"s": xf.basis.get_scale().y, "group": g})
	# Rocks and ground cover: absorbed by the Black Sun only (ids "d<g>_i<i>").
	var debris: Variant = world.get("debris_groups") if "debris_groups" in world else null
	if debris is Array:
		for gi in (debris as Array).size():
			var g: Variant = debris[gi]
			if not (g is Dictionary):
				continue
			var xforms: Array = (g as Dictionary).get("xforms", [])
			for ii in xforms.size():
				var xf: Transform3D = xforms[ii]
				_tree_index.append({"id": "d%d_i%d" % [gi, ii], "g": gi, "i": ii, "pos": xf.origin,
					"s": xf.basis.get_scale().y, "group": g, "debris": true})


func tree_count() -> int:
	_ensure_tree_index()
	return _tree_index.size()


## True while the tree's multimesh instances are shown (not felled/absorbed).
func is_tree_standing(id: String) -> bool:
	return not _tree_down.has(id)


func tree_entry(id: String) -> Dictionary:
	_ensure_tree_index()
	for entry in _tree_index:
		if String(entry["id"]) == id:
			return entry
	return {}


func damage_trees(at: Vector3, radius: float, power: float) -> int:
	_ensure_tree_index()
	if _tree_index.is_empty() or power < TREE_FELL_POWER:
		return 0
	var felled := 0
	var trees: Dictionary = Game.world()["trees"]
	for entry in _tree_index:
		var pos: Vector3 = entry["pos"]
		var to := Vector2(pos.x - at.x, pos.z - at.z)
		var d := to.length()
		if d > radius + 0.6:
			continue
		if entry.get("debris", false):
			continue
		var id := String(entry["id"])
		if trees.has(id):
			continue
		var p := power * (1.0 - clampf(d / maxf(radius, 0.5), 0.0, 1.0) * 0.6)
		if p < TREE_FELL_POWER:
			continue
		var state := "burnt" if p >= TREE_BURN_POWER else "felled"
		var yaw := atan2(to.x, to.y) if d > 0.05 else randf() * TAU
		trees[id] = {"s": state, "a": snappedf(yaw, 0.01)}
		_apply_tree_state(entry, state, yaw, true)
		felled += 1
	if felled > 0:
		_changed()
	return felled


func _tree_copy(entry: Dictionary) -> Node3D:
	var piece := Node3D.new()
	add_child(piece)
	var g: Dictionary = entry["group"]
	var ii := int(entry["i"])
	for mmi_v in g.get("mmis", []):
		var mmi := mmi_v as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or ii >= mmi.multimesh.instance_count:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mmi.multimesh.mesh
		piece.add_child(mi)
		var key := _tree_key(entry, mmi)
		var xf: Transform3D = _tree_saved[key] if _tree_saved.has(key) else mmi.multimesh.get_instance_transform(ii)
		mi.global_transform = mmi.global_transform * xf
	return piece


func _tree_key(entry: Dictionary, mmi: Object) -> String:
	return "%s:%d" % [String(entry["id"]), mmi.get_instance_id()]


func _apply_tree_state(entry: Dictionary, state: String, yaw: float, effects: bool) -> void:
	var id := String(entry["id"])
	var g: Dictionary = entry["group"]
	var ii := int(entry["i"])
	if _tree_nodes.has(id):
		var old: Node = _tree_nodes[id]
		if is_instance_valid(old):
			old.queue_free()
		_tree_nodes.erase(id)
	var standing := state == "" or state == "intact"
	if standing:
		_tree_down.erase(id)
	else:
		_tree_down[id] = state
	for mmi_v in g.get("mmis", []):
		var mmi := mmi_v as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or ii >= mmi.multimesh.instance_count:
			continue
		var key := _tree_key(entry, mmi)
		if not _tree_saved.has(key):
			if standing:
				continue
			_tree_saved[key] = mmi.multimesh.get_instance_transform(ii)
		var orig: Transform3D = _tree_saved[key]
		if standing:
			mmi.multimesh.set_instance_transform(ii, orig)
		else:
			mmi.multimesh.set_instance_transform(ii, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), orig.origin))
	var bodies: Array = g.get("bodies", [])
	if ii < bodies.size() and bodies[ii] is Node and is_instance_valid(bodies[ii]):
		var body: Node = bodies[ii]
		if body is CollisionShape3D:
			(body as CollisionShape3D).set_deferred("disabled", not standing)
		else:
			_set_colliders(body, standing)
	if standing:
		return
	var pos: Vector3 = entry["pos"]
	var s := float(entry["s"])
	var node := Node3D.new()
	node.name = "Tree_" + id
	add_child(node)
	node.global_position = pos
	if state != "absorbed":
		var bark := Color("#4a3726") if state == "felled" else Color("#1c1612")
		node.add_child(MeshKit.cyl(0.3 * s, 0.7 * s, bark, Vector3(0, 0.35 * s, 0), 7))
	if state == "felled":
		var fallen := Node3D.new()
		fallen.rotation.y = yaw
		node.add_child(fallen)
		var log_root := Node3D.new()
		log_root.position = Vector3(0, 0.6 * s, 0)
		fallen.add_child(log_root)
		log_root.add_child(MeshKit.cyl(0.24 * s, 4.2 * s, Color("#5a4130"), Vector3(0, 2.1 * s, 0), 7))
		for k in 3:
			var leaf := MeshKit.sphere(1.0 * s, Color("#3d5f2a").darkened(0.15 * k),
				Vector3(0.4 * (k - 1) * s, (3.8 + 0.5 * k) * s, 0.2 * s), 6)
			leaf.scale = Vector3(1.2, 0.7, 1.0)
			log_root.add_child(leaf)
		var lying := -PI * 0.5 + 0.08
		if effects:
			var tw := log_root.create_tween()
			tw.tween_property(log_root, "rotation:x", lying, 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.tween_callback(func() -> void:
				Vfx.burst(get_parent(), pos + fallen.basis.z * -3.0 * s + Vector3.UP * 0.3,
					Color(0.55, 0.5, 0.4), 14, 4.0, 0.12, 0.7))
			Audio.play("timber", pos, 0.1)
		else:
			log_root.rotation.x = lying
	elif state == "burnt":
		node.add_child(MeshKit.cyl(0.2 * s, 1.9 * s, Color("#151110"), Vector3(0, 0.95 * s, 0), 6))
		if effects:
			Vfx.smolder(pos + Vector3.UP * 1.6 * s, 1.0, 16.0)
			Vfx.sparks(get_parent(), pos + Vector3.UP * 2.0, Color(1.0, 0.5, 0.15), 18, 5.0, 0.08, 0.8)
	_tree_nodes[id] = node


# --- persistence ---------------------------------------------------------------

func _changed() -> void:
	Events.world_damage_changed.emit()
	if autosave and is_inside_tree():
		Game.request_save(2.0)


func _on_world_state_loaded(_fresh: bool) -> void:
	apply_world_state()


## Rebuilds the whole damaged world from Game.state["world"] in one silent
## batch: one terrain/collision update, no rubble, sound or shake.
func apply_world_state() -> void:
	var w := Game.world()
	_restore_terrain()
	for c in w["craters"]:
		var rec: Dictionary = c
		_carve(Vector3(float(rec["x"]), 0.0, float(rec["z"])), float(rec["r"]), float(rec["d"]),
			String(rec.get("k", "crater")))
	_commit()
	for d in _scorch_nodes:
		if is_instance_valid(d):
			d.queue_free()
	_scorch_nodes.clear()
	for s in w["scorch"]:
		_scorch_nodes.append(_make_scorch(s))
	if is_inside_tree():
		var props: Dictionary = w["props"]
		for node in get_tree().get_nodes_in_group("destructible_prop"):
			var prop := node as Node3D
			if prop == null:
				continue
			var rec: Variant = props.get(_prop_id(prop))
			var state := String((rec as Dictionary).get("state", "intact")) if rec is Dictionary else "intact"
			if state != "intact" or prop.has_meta("_wd_xf"):
				_apply_prop_state(prop, state, false)
	_ensure_tree_index()
	var trees: Dictionary = w["trees"]
	for entry in _tree_index:
		var id := String(entry["id"])
		var rec2: Variant = trees.get(id)
		if rec2 is Dictionary:
			_apply_tree_state(entry, String((rec2 as Dictionary).get("s", "felled")),
				float((rec2 as Dictionary).get("a", 0.0)), false)
		elif _tree_nodes.has(id):
			_apply_tree_state(entry, "", 0.0, false)


## Counts for the claim ticket.
static func stats() -> Dictionary:
	var w: Dictionary = Game.world()
	var props := 0
	for rec in (w["props"] as Dictionary).values():
		var st := String((rec as Dictionary).get("state", ""))
		if st == "destroyed" or st == "absorbed":
			props += 1
	var trees := 0
	for id in (w["trees"] as Dictionary).keys():
		if String(id).begins_with("g"):
			trees += 1
	return {"craters": (w["craters"] as Array).size(), "props": props,
		"trees": trees, "scorch": (w["scorch"] as Array).size()}


# --- rubble ----------------------------------------------------------------------

func _spawn_rubble(at: Vector3, radius: float, depth: float, count: int = CHUNKS_PER_CRATER) -> void:
	for i in count:
		if _live_chunks >= MAX_LIVE_CHUNKS:
			return
		var body := RigidBody3D.new()
		body.collision_layer = 16
		body.collision_mask = 1
		body.mass = randf_range(0.6, 2.4)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		var size := Vector3(randf_range(0.18, 0.48), randf_range(0.14, 0.34), randf_range(0.18, 0.48))
		shape.size = size
		col.shape = shape
		body.add_child(col)
		var chunk := MeshInstance3D.new()
		chunk.mesh = _chunk_mesh
		chunk.scale = size
		chunk.material_override = _rock_mat
		body.add_child(chunk)
		add_child(body)
		_live_chunks += 1
		body.tree_exited.connect(_on_chunk_gone)
		var a := randf() * TAU
		var r := randf_range(0.0, radius * 0.7)
		body.global_position = at + Vector3(cos(a) * r, -depth * 0.35 + randf_range(0.1, 0.5), sin(a) * r)
		body.apply_central_impulse(Vector3(cos(a), randf_range(0.9, 2.2), sin(a)) * body.mass * randf_range(2.5, 6.0))
		body.apply_torque_impulse(Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)))
		var life := body.create_tween()
		life.tween_interval(7.0)
		life.tween_callback(body.queue_free)


func _on_chunk_gone() -> void:
	_live_chunks = maxi(_live_chunks - 1, 0)
