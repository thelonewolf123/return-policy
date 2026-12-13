class_name GroundDestruction
extends Node3D
## Deforms the live Terrain3D heightmap under wide-area attacks.
##
## Each crater lowers a small patch of the Terrain3D region's 32-bit height
## image, updates the render/collision maps for that region, and spawns physical
## rubble that settles on the new ground. This is destructive gameplay geometry,
## not a decal: the player and boss can fall into the new bowl.

const MAX_CRATERS := 24
const CHUNKS_PER_CRATER := 9

var terrain: Terrain3D
var world: Node = null
var spacing := 1.0
var region_size := 512
var craters := 0

var _chunk_mesh: BoxMesh
var _rock_mat: StandardMaterial3D


func setup(p_terrain: Terrain3D, p_spacing: float, p_region_size: int, p_world: Node = null) -> void:
	terrain = p_terrain
	world = p_world
	spacing = maxf(p_spacing, 0.25)
	region_size = p_region_size
	add_to_group("ground_damage")
	_chunk_mesh = BoxMesh.new()
	_chunk_mesh.size = Vector3.ONE
	_rock_mat = MeshKit.mat(Color("#756f61"), 0.0)
	_rock_mat.roughness = 1.0


func crater(at: Vector3, radius: float, depth: float) -> bool:
	if terrain == null or terrain.data == null or craters >= MAX_CRATERS:
		return false
	var loc := terrain.data.get_region_location(at)
	if not terrain.data.has_region(loc):
		return false
	var region := terrain.data.get_region(loc)
	if region == null:
		return false
	var image := region.get_map(Terrain3DRegion.TYPE_HEIGHT)
	if image == null or image.is_empty():
		return false

	var vgrid := terrain.data.world_to_vgrid(at)
	var base := Vector2i(loc) * region_size
	var center := vgrid - base
	var px_radius := int(ceil(radius / spacing))
	var changed := false
	for dy in range(-px_radius, px_radius + 1):
		var py := center.y + dy
		if py < 0 or py >= region_size:
			continue
		for dx in range(-px_radius, px_radius + 1):
			var px := center.x + dx
			if px < 0 or px >= region_size:
				continue
			var d := sqrt(float(dx * dx + dy * dy)) / float(px_radius)
			if d > 1.0:
				continue
			var current := image.get_pixel(px, py).r
			# Bowl in the middle, slight raised lip at the rim.
			var bowl := pow(1.0 - d, 1.45) * depth
			var lip := smoothstep(0.72, 1.0, d) * (1.0 - smoothstep(0.92, 1.0, d)) * depth * 0.22
			image.set_pixel(px, py, Color(current - bowl + lip, 0.0, 0.0, 1.0))
			changed = true
	if not changed:
		return false

	region.set_edited(true)
	terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT, false, false)
	region.set_edited(false)
	# Dynamic collision only regenerates around its target, so force this region.
	if terrain.collision != null:
		terrain.collision.update(loc, true)
	if world != null and world.has_method("refresh_terrain_visuals"):
		world.call("refresh_terrain_visuals")

	craters += 1
	_spawn_rubble(at, radius, depth)
	Vfx.shockwave(get_parent(), at, radius * 0.9, Color(0.55, 0.5, 0.42), 0.55)
	Vfx.burst(get_parent(), at + Vector3.UP * 0.25, Color(0.72, 0.66, 0.55), 22, radius * 1.4, 0.15, 0.8)
	Game.shake(clampf(radius * 0.06, 0.25, 0.9))
	Audio.play("stone", at, 0.05)
	return true


func _spawn_rubble(at: Vector3, radius: float, depth: float) -> void:
	for i in CHUNKS_PER_CRATER:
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
		var a := randf() * TAU
		var r := randf_range(0.0, radius * 0.7)
		body.global_position = at + Vector3(cos(a) * r, -depth * 0.35 + randf_range(0.1, 0.5), sin(a) * r)
		body.apply_central_impulse(Vector3(cos(a), randf_range(0.9, 2.2), sin(a)) * body.mass * randf_range(2.5, 6.0))
		body.apply_torque_impulse(Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)))
		var life := body.create_tween()
		life.tween_interval(7.0)
		life.tween_callback(body.queue_free)
