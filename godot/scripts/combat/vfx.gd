class_name Vfx
extends RefCounted
## Compatibility facade for combat effects.
##
## Existing call sites keep the old Vfx.* API and parent argument, while the
## autoloaded VfxDirector owns pooling, budgets and Effekseer playback. The
## parent is intentionally ignored by the director: pooled/original nodes are
## parented to the persistent director and positioned in world space.

static func _director() -> Node:
	var loop := Engine.get_main_loop()
	if loop == null or loop.root == null:
		return null
	return loop.root.get_node_or_null("VfxDirector")


static func miracle(effect_id: String, pos: Vector3, effect_scale: float = 1.0) -> bool:
	var director := _director()
	if director != null and director.has_method("miracle"):
		return bool(director.call("miracle", effect_id, pos, effect_scale))
	return false


static func active_count() -> int:
	var director := _director()
	if director != null and director.has_method("active_count"):
		return int(director.call("active_count"))
	return 0


static func ring(parent: Node, pos: Vector3, radius: float, color: Color, duration: float = 0.45, height: float = 0.06) -> Node3D:
	var director := _director()
	if director != null and director.has_method("ring"):
		return director.call("ring", pos, radius, color, duration, height) as Node3D
	return Node3D.new()


static func shockwave(parent: Node, pos: Vector3, radius: float, color: Color, duration: float = 0.5) -> void:
	var director := _director()
	if director != null and director.has_method("shockwave"):
		director.call("shockwave", pos, radius, color, duration)


static func sparks(parent: Node, pos: Vector3, color: Color, count: int = 12, speed: float = 7.0, size: float = 0.09, life: float = 0.45) -> void:
	var director := _director()
	if director != null and director.has_method("sparks"):
		director.call("sparks", pos, color, count, speed, size, life)


static func burst(parent: Node, pos: Vector3, color: Color, count: int = 18, speed: float = 8.0, size: float = 0.12, life: float = 0.7) -> void:
	var director := _director()
	if director != null and director.has_method("burst"):
		director.call("burst", pos, color, count, speed, size, life)


static func bolt(parent: Node, from: Vector3, to: Vector3, color: Color, width: float = 0.12, life: float = 0.35) -> void:
	var director := _director()
	if director != null and director.has_method("bolt"):
		director.call("bolt", from, to, color, width, life)


static func pillar(parent: Node, pos: Vector3, color: Color, radius: float = 1.4, height: float = 16.0, duration: float = 0.55) -> void:
	var director := _director()
	if director != null and director.has_method("pillar"):
		director.call("pillar", pos, color, radius, height, duration)


static func heal(parent: Node, pos: Vector3, color: Color) -> void:
	var director := _director()
	if director != null and director.has_method("heal"):
		director.call("heal", pos, color)


static func death_burst(parent: Node, pos: Vector3, color: Color) -> void:
	var director := _director()
	if director != null and director.has_method("death_burst"):
		director.call("death_burst", pos, color)


static func telegraph(parent: Node, pos: Vector3, shape: String, size: float, duration: float, color: Color = Color(1.0, 0.35, 0.15)) -> Node3D:
	var director := _director()
	if director != null and director.has_method("telegraph"):
		return director.call("telegraph", pos, shape, size, duration, color) as Node3D
	return Node3D.new()


## A short point-light flash (impacts, casts, collapses).
static func flash(pos: Vector3, color: Color, energy: float = 4.0, light_range: float = 10.0, duration: float = 0.25) -> void:
	var director := _director()
	if director != null and director.has_method("flash"):
		director.call("flash", pos, color, energy, light_range, duration)


## Lingering smoke and embers over damaged props and burnt trees.
static func smolder(pos: Vector3, radius: float = 1.0, life: float = 20.0) -> void:
	var director := _director()
	if director != null and director.has_method("smolder"):
		director.call("smolder", pos, radius, life)
