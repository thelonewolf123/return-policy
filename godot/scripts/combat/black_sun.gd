class_name BlackSun
extends Node3D
## Void Miracle: a singularity that drags nearby enemies into its centre for a
## moment, then detonates. Bosses are too heavy to pull but still take the blast.

const PULL_TIME := 1.4
const PULL_RADIUS := 10.0
const BLAST_RADIUS := 5.5

var damage := 140.0
var color := Color(0.38, 0.22, 0.8)
var source: Node = null

var _age := 0.0
var _pulse := 0.0
var _done := false
var _core: MeshInstance3D
var _halo: MeshInstance3D
var _light: OmniLight3D


func setup(at: Vector3, dmg: float, c: Color, owner_node: Node) -> void:
	position = at
	damage = dmg
	color = c
	source = owner_node


func _ready() -> void:
	_core = MeshKit.sphere(0.9, Color(0.03, 0.02, 0.06), Vector3(0, 1.6, 0), 12, 0.0)
	add_child(_core)
	_halo = MeshKit.torus(1.1, 1.5, color, Vector3(0, 1.6, 0), 0.8, true)
	add_child(_halo)
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = 3.0
	_light.omni_range = PULL_RADIUS
	_light.position = Vector3(0, 1.6, 0)
	add_child(_light)
	_core.scale = Vector3.ONE * 0.1
	var tw := _core.create_tween()
	tw.tween_property(_core, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	Audio.play("roar", global_position, 0.3)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	_pulse -= delta
	_halo.rotation.y += delta * 6.0
	_halo.rotation.x = sin(_age * 5.0) * 0.4
	if _pulse <= 0.0:
		_pulse = 0.28
		Vfx.ring(self, global_position, PULL_RADIUS * (0.4 + 0.3 * randf()), color, 0.3, 0.2)
	var center := global_position
	for node in get_tree().get_nodes_in_group("enemies"):
		if not SpellHit.is_alive(node) or not node.has_method("pull"):
			continue
		var e := node as Node3D
		if e.global_position.distance_to(center) <= PULL_RADIUS:
			e.call("pull", center, 1.0)
	if _age >= PULL_TIME:
		_detonate()


func _detonate() -> void:
	_done = true
	var at := global_position
	SpellHit.area(get_tree(), at, BLAST_RADIUS, damage, at, 3.0, 2, source)
	Vfx.shockwave(self, at, BLAST_RADIUS + 2.0, color, 0.6)
	Vfx.burst(self, at + Vector3.UP * 1.6, color, 30, 11.0, 0.15, 0.7)
	Vfx.pillar(self, at, color, 1.0, 10.0, 0.45)
	Audio.play("explosion", at, 0.0)
	Game.shake(1.0)
	Game.hit_stop(0.06)
	queue_free()
