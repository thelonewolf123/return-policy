class_name Meteor
extends Node3D
## Sky Miracle: a delayed, enormous impact. A gold shadow marks where it lands
## (allied telegraphs are gold), then the rock arrives and the arena changes.

const FALL_TIME := 1.0
const RADIUS := 7.5

var damage := 240.0
var color := Color(1.0, 0.55, 0.82)
var source: Node = null

var _age := 0.0
var _done := false
var _rock: Node3D
var _start := Vector3.ZERO


func setup(at: Vector3, dmg: float, c: Color, owner_node: Node) -> void:
	position = at
	damage = dmg
	color = c
	source = owner_node


func _ready() -> void:
	Vfx.telegraph(self, global_position, "circle", RADIUS, FALL_TIME + 0.1, Color(1.0, 0.82, 0.38))
	_rock = Node3D.new()
	add_child(_rock)
	_rock.add_child(MeshKit.sphere(1.5, Color(0.35, 0.22, 0.28), Vector3.ZERO, 8, 0.0))
	_rock.add_child(MeshKit.sphere(1.85, color, Vector3.ZERO, 8, 4.5))
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 6.0
	light.omni_range = 20.0
	_rock.add_child(light)
	_start = Vector3(-9.0, 42.0, -9.0)
	_rock.position = _start
	Audio.play("roar", global_position, 0.35)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	var t := clampf(_age / FALL_TIME, 0.0, 1.0)
	_rock.position = _start.lerp(Vector3(0, 0.8, 0), t * t)
	_rock.rotation += Vector3(3.0, 2.0, 1.0) * delta
	if t >= 1.0:
		_impact()


func _impact() -> void:
	_done = true
	var at := global_position
	SpellHit.area(get_tree(), at, RADIUS, damage, at, 4.0, 2, source, false)
	var ground := get_tree().get_first_node_in_group("ground_damage")
	if ground != null and ground.has_method("crater"):
		ground.call("crater", at, 6.5, 1.9)
	Vfx.flash(at + Vector3.UP * 3.0, Color(1.0, 0.7, 0.45), 10.0, 40.0, 0.6)
	Vfx.shockwave(self, at, RADIUS + 3.0, color, 0.9)
	Vfx.pillar(self, at, color, 2.4, 22.0, 0.7)
	Vfx.burst(self, at + Vector3.UP * 1.0, Color(1.0, 0.85, 0.6), 34, 14.0, 0.18, 0.9)
	Audio.play("explosion", at, 0.0)
	Audio.play("thunder", at, 0.1)
	Game.shake(1.5)
	Game.hit_stop(0.1)
	queue_free()
