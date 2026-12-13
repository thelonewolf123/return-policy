class_name ArcaneBolt
extends Node3D
## Kai's travelling spells: the quick spellblade bolt and the charged Ruin
## Blast orb. No physics body, like ThornProjectile: it moves, steers toward a
## soft target, checks distance to damageable nodes, and raycasts the world so
## it stops on terrain and walls.

var velocity := Vector3.ZERO
var damage := 16.0
var color := MiracleDefs.ARCANE
var life := 1.2
var pierce := 0
## Radians per second the bolt may turn toward its target.
var homing := 0.0
var homing_target: Node3D = null
## Above zero the projectile is a blast orb: it detonates in an area.
var explode_radius := 0.0
var launch := 0.0
var marks := 1
var size := 0.2
var source: Node = null

var _age := 0.0
var _hit := []
var _done := false
var _mesh: MeshInstance3D
var _trail: RibbonTrail
var _wobble := randf() * TAU


func setup(from: Vector3, dir: Vector3, speed: float, dmg: float, c: Color, owner_node: Node = null) -> void:
	if is_inside_tree():
		global_position = from
	else:
		position = from
	velocity = dir.normalized() * speed
	damage = dmg
	color = c
	source = owner_node


func _ready() -> void:
	# Hot white core inside a coloured glow shell, plus a ribbon trail.
	_mesh = MeshKit.sphere(size * 0.55, Color(1, 1, 1).lerp(color, 0.25), Vector3.ZERO, 8, 6.0)
	add_child(_mesh)
	var shell := MeshKit.sphere(size, color, Vector3.ZERO, 10, 3.0)
	shell.material_override = MeshKit.mat(color, 3.0, 0.45, true)
	add_child(shell)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.4 if explode_radius > 0.0 else 1.2
	light.omni_range = (4.0 + explode_radius) if explode_radius > 0.0 else 3.5
	add_child(light)
	_trail = RibbonTrail.new()
	_trail.target = self
	_trail.color = color
	_trail.width = size * 0.9
	_trail.length = 0.18 if explode_radius <= 0.0 else 0.3
	_trail.auto_free = true
	# A sibling, so the tail can fade out after the bolt itself is gone.
	get_parent().add_child.call_deferred(_trail)
	_face_velocity()


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _age > life:
		_finish(global_position)
		return
	_steer(delta)
	var from := global_position
	var to := from + velocity * delta
	# Stop on terrain, rock walls and thorn barriers.
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 8)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			global_position = hit["position"]
			if explode_radius <= 0.0:
				# Even a small bolt leaves its mark on whatever it struck.
				SpellHit.world_impact(get_tree(), global_position, 0.7, damage * 0.6, false, true)
			_finish(global_position)
			return
	global_position = to
	_face_velocity()
	_check_targets()


func _steer(delta: float) -> void:
	if homing <= 0.0 or not SpellHit.is_alive(homing_target):
		return
	var aim := homing_target.global_position + Vector3.UP * clampf(SpellHit.hit_radius_of(homing_target), 0.8, 2.6)
	var want := (aim - global_position).normalized()
	var speed := velocity.length()
	var cur := velocity.normalized()
	var angle := cur.angle_to(want)
	if angle < 0.001:
		return
	var t := minf(1.0, homing * delta / angle)
	velocity = cur.slerp(want, t).normalized() * speed


func _face_velocity() -> void:
	if velocity.length_squared() < 0.001:
		return
	var dir := velocity.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	look_at(global_position + dir, up)


func _check_targets() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("damageable"):
		if node == source or _hit.has(node) or not SpellHit.is_alive(node):
			continue
		var target := node as Node3D
		if target == null:
			continue
		var r := SpellHit.hit_radius_of(target)
		var flat := target.global_position - global_position
		var dy := -flat.y
		flat.y = 0.0
		if flat.length() > r + size + 0.25:
			continue
		if dy < -0.6 or dy > maxf(2.2, r * 2.2):
			continue
		_hit.append(node)
		if explode_radius > 0.0:
			_finish(global_position)
			return
		if target.has_method("take_hit"):
			target.call("take_hit", damage, global_position - velocity.normalized(), false, launch)
		SpellHit.mark(target, marks, source)
		if source != null and is_instance_valid(source) and source.has_method("add_fury"):
			source.call("add_fury", 0.6)
		Vfx.sparks(self, global_position, color, 8, 6.0, 0.08, 0.3)
		Audio.play("enemy_hit", global_position, 0.15)
		if pierce <= 0:
			_finish(global_position, false)
			return
		pierce -= 1


func _finish(at: Vector3, explode: bool = true) -> void:
	if _done:
		return
	_done = true
	if explode and explode_radius > 0.0:
		SpellHit.area(get_tree(), at, explode_radius, damage, at - velocity.normalized() * 2.0,
			launch, marks, source)
		Vfx.shockwave(self, at, explode_radius, color, 0.45)
		Vfx.burst(self, at + Vector3.UP * 0.4, color, 22, explode_radius * 1.6, 0.13, 0.55)
		Vfx.flash(at + Vector3.UP * 1.0, color.lerp(Color.WHITE, 0.4), 6.0, explode_radius * 3.0, 0.35)
		Audio.play("explosion", at, 0.1)
		Game.shake(0.35 + explode_radius * 0.08)
		Game.hit_stop(0.05)
	else:
		Vfx.sparks(self, at, color, 8, 4.5, 0.07, 0.3)
		Vfx.flash(at, color, 2.0, 4.0, 0.15)
		Audio.play("spell_impact", at, 0.15)
	queue_free()
