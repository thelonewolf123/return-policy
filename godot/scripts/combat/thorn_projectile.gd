class_name ThornProjectile
extends Node3D
## A simple travelling hit: no physics body, just a moving shape that checks
## distance to the player. Cheap enough for the web build. Kai can reflect it.

var velocity := Vector3.ZERO
var damage := 10.0
var life := 3.0
var gravity := 0.0
var color := Color(0.85, 0.35, 0.2)
var reflected := false

var _age := 0.0
var _player: Node3D = null
var _mesh: MeshInstance3D


func setup(from: Vector3, dir: Vector3, speed: float, dmg: float, c: Color) -> void:
	if is_inside_tree():
		global_position = from
	else:
		position = from
	velocity = dir.normalized() * speed
	damage = dmg
	color = c


func _ready() -> void:
	_mesh = MeshKit.sphere(0.26, color, Vector3.ZERO, 6, 3.0)
	add_child(_mesh)
	var spike := MeshKit.cone(0.18, 0.7, color, Vector3(0, 0, -0.35), 5, 2.0)
	spike.rotation.x = -PI * 0.5
	add_child(spike)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.5
	light.omni_range = 5.0
	add_child(light)
	_player = get_tree().get_first_node_in_group("player") as Node3D


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > life:
		queue_free()
		return
	velocity.y -= gravity * delta
	global_position += velocity * delta
	rotation.y += delta * 6.0
	if _mesh != null:
		_mesh.rotation.x += delta * 3.0
	if reflected:
		_check_enemies()
		return
	if _player != null and is_instance_valid(_player):
		var to := _player.global_position + Vector3.UP * 1.0 - global_position
		if to.length() < 1.35 and _player.has_method("try_reflect") and bool(_player.call("try_reflect", self)):
			_reflect()
			return
		if to.length() < 0.95:
			if _player.has_method("take_damage"):
				_player.call("take_damage", damage, global_position)
			Vfx.sparks(get_parent(), global_position, color, 8, 5.0, 0.08, 0.3)
			Audio.play("enemy_hit", global_position)
			queue_free()


## Kai's Ward (or a perfect parry) sends the shot back at twice the weight.
func _reflect() -> void:
	reflected = true
	_age = 0.0
	var dir := -velocity.normalized()
	var best: Node3D = null
	var best_d := 40.0
	for node in get_tree().get_nodes_in_group("enemies"):
		if not SpellHit.is_alive(node):
			continue
		var e := node as Node3D
		var d := e.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	if best != null:
		dir = (best.global_position + Vector3.UP * 1.0 - global_position).normalized()
	velocity = dir * velocity.length() * 1.5
	damage *= 2.5
	color = MiracleDefs.ARCANE
	if _mesh != null:
		_mesh.material_override = MeshKit.mat(color, 3.0)
	Vfx.sparks(get_parent(), global_position, color, 12, 7.0, 0.09, 0.35)
	Audio.play("parry", global_position, 0.1)


func _check_enemies() -> void:
	for node in get_tree().get_nodes_in_group("damageable"):
		if node == _player or not SpellHit.is_alive(node):
			continue
		var e := node as Node3D
		var to := e.global_position - global_position
		to.y = 0.0
		if to.length() < SpellHit.hit_radius_of(e) + 0.5:
			e.call("take_hit", damage, global_position, true, 1.0)
			SpellHit.mark(e, 2, _player)
			Vfx.sparks(get_parent(), global_position, color, 10, 6.0, 0.08, 0.3)
			Audio.play("enemy_hit", global_position)
			queue_free()
			return
