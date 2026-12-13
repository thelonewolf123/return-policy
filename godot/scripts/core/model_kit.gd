class_name ModelKit
extends RefCounted
## Loading, measuring, tinting and scattering the CC0 GLB assets from the
## reference project. Everything visual that is not terrain or grass goes
## through here.

static var _cache := {}


static func scene(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	var s: PackedScene = load(path) if ResourceLoader.exists(path) else null
	_cache[path] = s
	return s


static func instantiate(path: String) -> Node3D:
	var s := scene(path)
	if s == null:
		push_warning("ModelKit: missing scene %s" % path)
		return null
	return s.instantiate() as Node3D


static func spawn(parent: Node, path: String, pos: Vector3, height: float = 0.0,
		yaw: float = 0.0, tint: Dictionary = {}) -> Node3D:
	var inst := instantiate(path)
	if inst == null:
		return null
	parent.add_child(inst)
	var box := measure(inst)
	var s := 1.0
	if height > 0.01 and box.size.y > 0.001:
		s = height / box.size.y
		inst.scale = Vector3.ONE * s
	inst.position = pos + Vector3(0.0, -box.position.y * s, 0.0)
	inst.rotation.y = yaw
	apply_tint(inst, tint)
	return inst


static func measure(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in meshes(root):
		if mi.mesh == null:
			continue
		var xf := _relative(mi, root)
		var b: AABB = xf * mi.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


static func meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	_collect_meshes(root, out)
	return out


static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_collect_meshes(c, out)


static func _relative(node: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n := node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


static func apply_tint(root: Node, tint: Dictionary) -> void:
	if tint.is_empty():
		return
	for mi in meshes(root):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if not (mat is StandardMaterial3D):
				continue
			var m := mat as StandardMaterial3D
			var key := m.resource_name
			if not tint.has(key):
				for k in tint:
					if key.to_lower().contains(String(k).to_lower()):
						key = k
						break
			if not tint.has(key):
				continue
			var dup := m.duplicate() as StandardMaterial3D
			dup.albedo_texture = null
			dup.albedo_color = _color(tint[key])
			mi.set_surface_override_material(s, dup)


static func _color(value: Variant) -> Color:
	if value is Color:
		return value
	var s := String(value)
	if s.begins_with("="):
		s = s.substr(1)
	return Color(s)


## Unscaled AABB of a model file (cached; the model is instanced once).
static var _aabb_cache := {}


static func measure_path(path: String) -> AABB:
	if _aabb_cache.has(path):
		return _aabb_cache[path]
	var inst := instantiate(path)
	var box := AABB()
	if inst != null:
		box = measure(inst)
		inst.free()
	_aabb_cache[path] = box
	return box


## Scatter one GLB as instanced MultiMeshes (one draw call per mesh part).
## Returns the number of mesh parts; use scatter_nodes() to get the nodes.
static func scatter(parent: Node, path: String, xforms: Array[Transform3D],
		cast_shadow: bool = true) -> int:
	return scatter_nodes(parent, path, xforms, cast_shadow).size()


## Same as scatter(), returning the created MultiMeshInstance3D nodes (one per
## mesh part, instance order == xforms order).
static func scatter_nodes(parent: Node, path: String, xforms: Array[Transform3D],
		cast_shadow: bool = true) -> Array:
	var created: Array = []
	if xforms.is_empty():
		return created
	var inst := instantiate(path)
	if inst == null:
		return created
	parent.add_child(inst)
	var parts: Array[Array] = []
	for mi in meshes(inst):
		if mi.mesh != null:
			parts.append([mi.mesh, _relative(mi, inst)])
	inst.queue_free()
	for part in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = xforms.size()
		var local: Transform3D = part[1]
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i] * local)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.name = "MM_%s_%d" % [path.get_file().get_basename(), created.size()]
		parent.add_child(mmi)
		created.append(mmi)
	return created


static func add_box_collider(inst: Node3D, shrink: float = 0.85) -> void:
	var box := measure(inst)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(box.size.x * shrink, box.size.y * shrink, box.size.z * shrink)
	col.shape = shape
	col.position = box.get_center() * shrink
	body.add_child(col)
	inst.add_child(body)


static func add_capsule_collider(inst: Node3D, radius: float, height: float, center_y: float, layer: int = 1) -> void:
	var body := StaticBody3D.new()
	body.name = "CapsuleCollider"
	body.collision_layer = layer
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	col.position = Vector3(0.0, center_y, 0.0)
	body.add_child(col)
	inst.add_child(body)


static func find_anim_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for c in root.get_children():
		var found := find_anim_player(c)
		if found != null:
			return found
	return null


static func find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for c in root.get_children():
		var found := find_skeleton(c)
		if found != null:
			return found
	return null
