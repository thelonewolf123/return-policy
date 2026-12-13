class_name Pell
extends Node3D
## The shrine keeper. A friendly face and the first person in Vael who is nice
## to Kai without wanting anything.

var npc_id := "pell"
var _tick := 0.0
var _head: Node3D
var _am: AnimatedModel


func _ready() -> void:
	add_to_group("interactable")
	name = "Pell"
	_build()


func _build() -> void:
	_am = AnimatedModel.new()
	add_child(_am)
	_am.setup("res://assets/models/citizens/citizen_human.glb", 1.68,
		{"Tunic": "#7a5a2a", "Trousers": "#4a3a24", "Hair": "#3a2a1a", "Belt": "#3a2a18"})
	_am.rotation.y = 0.4
	ModelKit.add_capsule_collider(self, 0.38, 1.7, 0.85)


func prompt() -> String:
	return "Talk to Pell"


func interact(_player: Node) -> void:
	if _am != null:
		_am.play_once("Talk", "Idle")
	Events.npc_talked.emit(npc_id)


func _process(delta: float) -> void:
	_tick += delta
	if _head != null:
		_head.rotation.y = sin(_tick * 0.6) * 0.3
