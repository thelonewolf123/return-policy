class_name SpellHit
extends RefCounted
## Shared spell damage: area hits, Arcane Marks and the Rupture they build to.
##
## Every one of Kai's spells marks what it hits. Five marks rupture the target
## for a burst of bonus damage that splashes onto anything standing nearby, so
## spreading cheap bolts across a pack sets up a chain of detonations.

const MARK_META := "arcane_marks"


static func is_alive(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method("is_dead") and bool(target.call("is_dead")):
		return false
	return true


static func hit_radius_of(target: Node) -> float:
	if "hit_radius" in target:
		return float(target.get("hit_radius"))
	return 0.8


## Damage everything damageable inside a flat radius. Returns how many were hit.
static func area(tree: SceneTree, at: Vector3, radius: float, dmg: float, from: Vector3,
		launch: float = 0.0, marks: int = 1, source: Node = null, crater: bool = true) -> int:
	if tree == null:
		return 0
	# Every area spell hits the world too: wide ones tear a crater into the
	# Terrain3D surface, all of them scorch it and damage props and trees.
	world_impact(tree, at, radius, dmg, crater)
	var count := 0
	for node in tree.get_nodes_in_group("damageable"):
		if not is_alive(node) or node == source:
			continue
		var target := node as Node3D
		if target == null:
			continue
		var to := target.global_position - at
		to.y = 0.0
		if to.length() > radius + hit_radius_of(target):
			continue
		if target.has_method("take_hit"):
			target.call("take_hit", dmg, from, true, launch)
		count += 1
		if marks > 0:
			mark(target, marks, source)
	return count


static func world_impact(tree: SceneTree, at: Vector3, radius: float, power: float,
		crater: bool = true, scorch: bool = true) -> void:
	if tree == null:
		return
	var ground := tree.get_first_node_in_group("ground_damage")
	if ground != null and ground.has_method("impact"):
		ground.call("impact", at, radius, power, crater, scorch)


## Add Arcane Marks to a target; rupture it when the stack is full.
static func mark(target: Node, count: int, source: Node = null) -> void:
	if not is_alive(target) or count <= 0:
		return
	var n := int(target.get_meta(MARK_META, 0)) + count
	if n >= MiracleDefs.MARKS_TO_RUPTURE:
		target.set_meta(MARK_META, 0)
		rupture(target as Node3D, source)
	else:
		target.set_meta(MARK_META, n)


static func marks_on(target: Node) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	return int(target.get_meta(MARK_META, 0))


static func rupture(target: Node3D, source: Node = null) -> void:
	if target == null or not is_alive(target):
		return
	var mult := 1.0
	if source != null and is_instance_valid(source) and source.has_method("power_mult"):
		mult = float(source.call("power_mult"))
	var at := target.global_position
	var from := at
	if source is Node3D and is_instance_valid(source):
		from = (source as Node3D).global_position
	var dmg := MiracleDefs.RUPTURE_DAMAGE * mult
	if target.has_method("take_hit"):
		target.call("take_hit", dmg, from, true, 1.5)
	# Splash: half damage to neighbours, no marks, so ruptures never loop.
	var tree := target.get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("damageable"):
			if node == target or node == source or not is_alive(node):
				continue
			var other := node as Node3D
			if other == null:
				continue
			if other.global_position.distance_to(at) <= 3.2 + hit_radius_of(other):
				other.call("take_hit", dmg * 0.5, at, true, 1.0)
	var c := MiracleDefs.ARCANE
	Vfx.burst(target, at + Vector3.UP * 1.0, c, 26, 9.0, 0.13, 0.6)
	Vfx.ring(target, at, 3.2, c, 0.4, 0.3)
	Audio.play("thunder", at, 0.25)
	Game.shake(0.45)
	if source != null and is_instance_valid(source) and source.has_method("add_fury"):
		source.call("add_fury", 4.0)
