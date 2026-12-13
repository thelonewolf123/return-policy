class_name Enemy
extends CharacterBody3D
## Three archetypes: imp (grunt), spitter (ranged), knight (brute/elite).
## Magic-fighter reactions: heavy spells stun, launchers throw enemies into the
## air, Black Sun pulls them, and knights shrug off half of a light bolt.

const KINDS := {
	"imp": {"hp": 95.0, "damage": 8.0, "speed": 4.6, "range": 2.1, "cd": 1.5,
		"windup": 0.42, "color": Color(0.42, 0.32, 0.18), "accent": Color(0.6, 0.42, 0.2), "scale": 0.85},
	"spitter": {"hp": 75.0, "damage": 7.0, "speed": 3.4, "range": 13.0, "cd": 2.3,
		"windup": 0.55, "color": Color(0.26, 0.42, 0.24), "accent": Color(0.55, 0.8, 0.35), "scale": 0.9},
	"knight": {"hp": 340.0, "damage": 16.0, "speed": 3.1, "range": 2.9, "cd": 2.4,
		"windup": 0.7, "color": Color(0.24, 0.2, 0.18), "accent": Color(0.9, 0.35, 0.15), "scale": 1.25},
}

var kind := "imp"
var max_hp := 60.0
var hp := 60.0
var damage := 8.0
var speed := 4.6
var attack_range := 2.1
var attack_cd := 1.5
var windup := 0.42
var hit_radius := 0.8
## Fraction of light (non-heavy) damage a warded enemy ignores.
var armor := 0.0

var dead := false
var model: Node3D
var _anim: AnimatedModel
var _player: Player = null
var _state := "idle"
var _timer := 0.0
var _cd := 0.0
var _built := false
var _walk := 0.0
var _telegraph: Node3D = null
var _home := Vector3.ZERO
var _base_scale := 1.0
var _flash: MeshInstance3D
var _nav_agent: NavigationAgent3D
var _nav_timer := 0.0
var _nav_target := Vector3.ZERO
var _stun := 0.0
## While positive, gravity is suspended (held aloft by a Black Sun).
var _float_time := 0.0


func configure(kind_id: String) -> void:
	kind = kind_id if KINDS.has(kind_id) else "imp"
	var d: Dictionary = KINDS[kind]
	max_hp = float(d["hp"])
	hp = max_hp
	damage = float(d["damage"])
	speed = float(d["speed"])
	attack_range = float(d["range"])
	attack_cd = float(d["cd"])
	windup = float(d["windup"])
	_base_scale = float(d["scale"])
	hit_radius = 0.8 * _base_scale
	armor = 0.5 if kind == "knight" else 0.0
	if _built:
		_build()
		hp = max_hp


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("damageable")
	collision_layer = 4
	collision_mask = 1 | 2 | 16
	if not _built:
		var d: Dictionary = KINDS.get(kind, KINDS["imp"])
		max_hp = float(d["hp"])
		hp = max_hp
		damage = float(d["damage"])
		speed = float(d["speed"])
		attack_range = float(d["range"])
		attack_cd = float(d["cd"])
		windup = float(d["windup"])
		_base_scale = float(d["scale"])
		hit_radius = 0.8 * _base_scale
		armor = 0.5 if kind == "knight" else 0.0
		_build()
	_home = global_position
	_player = get_tree().get_first_node_in_group("player") as Player


func _build() -> void:
	_built = true
	if model != null and is_instance_valid(model):
		model.queue_free()
		model = null
		_anim = null
	var old_col := get_node_or_null("Collision")
	if old_col != null:
		remove_child(old_col)
		old_col.queue_free()
	var d: Dictionary = KINDS.get(kind, KINDS["imp"])
	_base_scale = float(d["scale"])
	hit_radius = 0.7 * _base_scale
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42 * _base_scale
	shape.height = 1.55 * _base_scale
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	col.position = Vector3(0, 0.78 * _base_scale, 0)
	add_child(col)
	floor_snap_length = 0.4
	_build_nav_agent()

	_anim = AnimatedModel.new()
	add_child(_anim)
	match kind:
		"spitter":
			_anim.setup("res://assets/models/characters/thornwolf.glb", 1.15,
				{"Main": "#4a5a2a", "Main_Light": "#7a9a4a"}, false, PI)
		"knight":
			_anim.setup("res://assets/models/characters/stoneback.glb", 2.3,
				{"Moss": "#3f6a2f", "Stone": "#5a5a52", "StoneDeep": "#3a3a34"}, false, PI)
		_:
			_anim.setup("res://assets/models/characters/goblin.glb", 1.05, {}, false, PI)
	model = _anim


func is_dead() -> bool:
	return dead


func in_combat() -> bool:
	return not dead and _state in ["chase", "windup", "recover", "hurt", "stunned"]


func _physics_process(delta: float) -> void:
	if dead:
		return
	if _player == null or not is_instance_valid(_player):
		return
	_timer += delta
	_cd = maxf(0.0, _cd - delta)
	_walk += delta * (4.0 + Vector2(velocity.x, velocity.z).length())
	var to := _player.global_position - global_position
	to.y = 0.0
	var dist := to.length()

	_float_time = maxf(0.0, _float_time - delta)
	if _float_time > 0.0:
		pass
	elif not is_on_floor():
		velocity.y -= 30.0 * delta
	elif velocity.y <= 0.0:
		velocity.y = 0.0

	match _state:
		"idle":
			_brake(delta)
			if dist < 24.0 and not _player.dead:
				_state = "chase"
				_timer = 0.0
			elif _home.distance_to(global_position) > 1.0:
				_steer_to(_home, speed * 0.4, delta)
		"chase":
			if dist > 30.0 or _player.dead:
				_state = "idle"
				_timer = 0.0
			elif kind == "spitter":
				if dist > attack_range + 2.0:
					_steer_to(_player.global_position, speed, delta)
				elif dist < attack_range - 3.0:
					_move_towards(global_position - to.normalized() * 4.0, speed, delta)
				else:
					_brake(delta)
					if _cd <= 0.0 and _timer > 0.4:
						_start_attack()
			else:
				if dist > attack_range - 0.3:
					_steer_to(_player.global_position, speed, delta)
				else:
					_brake(delta)
					if _cd <= 0.0:
						_start_attack()
			_face_player(delta, 6.0)
		"windup":
			_brake(delta)
			_face_player(delta, 8.0)
			if _timer >= windup:
				_do_attack()
		"recover":
			_brake(delta)
			if _timer > 0.45:
				_state = "chase"
				_timer = 0.0
		"hurt":
			_brake(delta)
			if _timer > 0.16:
				_state = "chase"
				_timer = 0.0
		"stunned":
			# Launched, pulled or blasted: no control until it lands and recovers.
			velocity.x = move_toward(velocity.x, 0.0, 7.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 7.0 * delta)
			if _timer > _stun and is_on_floor():
				_state = "chase"
				_timer = 0.0
				if model != null:
					model.rotation = Vector3.ZERO

	move_and_slide()
	_animate(delta)



func _build_nav_agent() -> void:
	_nav_agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if _nav_agent == null:
		_nav_agent = NavigationAgent3D.new()
		_nav_agent.name = "NavigationAgent3D"
		add_child(_nav_agent)
	_nav_agent.avoidance_enabled = false
	_nav_agent.path_desired_distance = 0.9
	_nav_agent.target_desired_distance = 0.9
	_nav_agent.path_max_distance = 5.0


func _steer_to(target: Vector3, spd: float, delta: float) -> void:
	var nav: Node = null
	if is_inside_tree():
		nav = get_tree().get_first_node_in_group("world_nav")
	if nav != null and nav.has_method("is_ready") and bool(nav.call("is_ready")) and _nav_agent != null:
		_nav_timer -= delta
		if _nav_timer <= 0.0 or _nav_target.distance_squared_to(target) > 36.0:
			_nav_timer = 0.45
			_nav_target = target
			_nav_agent.target_position = target
		if not _nav_agent.is_navigation_finished():
			var next := _nav_agent.get_next_path_position()
			if next.distance_squared_to(global_position) > 0.04:
				_move_towards(next, spd, delta)
				return
	_move_towards(target, spd, delta)


func _move_towards(at: Vector3, spd: float, delta: float) -> void:
	var to := at - global_position
	to.y = 0.0
	if to.length() < 0.3:
		_brake(delta)
		return
	var want := to.normalized() * spd
	velocity.x = lerpf(velocity.x, want.x, 1.0 - exp(-10.0 * delta))
	velocity.z = lerpf(velocity.z, want.z, 1.0 - exp(-10.0 * delta))


func _brake(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)


func _face_player(delta: float, rate: float) -> void:
	var to := _player.global_position - global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		var want := atan2(-to.x, -to.z)
		rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-rate * delta))


func _start_attack() -> void:
	_state = "windup"
	_timer = 0.0
	if _anim != null:
		_anim.play_once("Attack", "Idle")
	var t: Node3D
	if kind == "spitter":
		t = Vfx.telegraph(get_parent(), global_position, "circle", 1.4, windup, Color(0.6, 1.0, 0.4))
	elif kind == "knight":
		t = Vfx.telegraph(get_parent(), global_position, "circle", attack_range + 1.0, windup, Color(1.0, 0.35, 0.2))
	else:
		t = Vfx.telegraph(get_parent(), global_position, "circle", attack_range + 0.6, windup, Color(1.0, 0.4, 0.2))
	_telegraph = t
	Audio.play("claw", global_position, 0.15)


func _do_attack() -> void:
	_state = "recover"
	_timer = 0.0
	_cd = attack_cd
	if _telegraph != null and is_instance_valid(_telegraph):
		_telegraph.queue_free()
		_telegraph = null
	var to := _player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if kind == "spitter":
		var origin := global_position + Vector3.UP * 1.3
		var dir := (_player.global_position + Vector3.UP * 1.0 - origin).normalized()
		var p := ThornProjectile.new()
		p.setup(origin, dir, 13.0, damage, Color(0.55, 0.9, 0.35))
		get_parent().add_child(p)
		Audio.play("claw", origin, 0.2)
	elif kind == "knight":
		if dist < attack_range + 1.2:
			_player.take_damage(damage, global_position)
		Game.shake(0.6)
		Audio.play("stone", global_position, 0.2)
		Vfx.shockwave(get_parent(), global_position, 4.0, Color(0.7, 0.5, 0.3), 0.4)
	else:
		if dist < attack_range + 0.7:
			_player.take_damage(damage, global_position)
		Audio.play("claw", global_position, 0.2)
		Vfx.sparks(get_parent(), global_position + Vector3.UP * 0.8, Color(0.8, 0.6, 0.3), 6, 4.0, 0.07, 0.3)


func take_hit(amount: float, from: Vector3 = Vector3.ZERO, heavy: bool = false, launch: float = 0.0) -> void:
	if dead:
		return
	if not heavy:
		amount *= 1.0 - armor
	hp -= amount
	_clear_telegraph()
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.ZERO
	if launch > 0.0:
		_stun_for(0.5 + launch * 0.08)
		velocity = away * (3.0 + launch) + Vector3.UP * (4.0 + launch * 2.2)
	elif heavy:
		_stun_for(0.45)
		velocity += away * 5.0
	elif _state != "stunned":
		_state = "hurt"
		_timer = 0.0
		velocity += away * 3.0
	if _flash != null:
		_flash.visible = true
		var tw := _flash.create_tween()
		tw.tween_interval(0.06)
		tw.tween_callback(func() -> void: if is_instance_valid(_flash): _flash.visible = false)
	Audio.play("enemy_hit", global_position, 0.12)
	if hp <= 0.0:
		_die()


## Black Sun drags enemies toward its centre while it lasts.
func pull(center: Vector3, strength: float = 1.0) -> void:
	if dead:
		return
	var to := center - global_position
	to.y = 0.0
	_stun_for(0.25)
	var dist := to.length()
	if dist > 0.4:
		var spd := clampf(dist * 2.6, 2.0, 14.0) * strength
		velocity.x = to.x / dist * spd
		velocity.z = to.z / dist * spd


## Black Sun absorption: lifted off the ground and dragged into the core.
func absorb(core: Vector3, strength: float = 1.0) -> void:
	if dead:
		return
	_stun_for(0.4)
	_float_time = 0.2
	var to := core - global_position
	var dist := to.length()
	if dist < 0.01:
		return
	var spd := clampf(4.0 + 220.0 / maxf(dist, 2.0), 4.0, 26.0) * strength
	var want := to / dist * spd
	# Start by tearing them upward, then fall in along the line to the core.
	want.y = maxf(want.y, 3.0 * strength)
	velocity = velocity.lerp(want, 0.18)
	if model != null:
		model.rotation.x += 0.08 * strength
		model.rotation.z += 0.05 * strength


func _stun_for(seconds: float) -> void:
	if _state != "stunned" or _stun - _timer < seconds:
		_stun = seconds
		_timer = 0.0
	_state = "stunned"


func _clear_telegraph() -> void:
	if _telegraph != null and is_instance_valid(_telegraph):
		_telegraph.queue_free()
	_telegraph = null


func _die() -> void:
	dead = true
	remove_from_group("damageable")
	Events.enemy_died.emit(kind)
	Audio.play("enemy_die", global_position, 0.1)
	Vfx.death_burst(get_parent(), global_position, KINDS[kind]["accent"])
	if _player != null and is_instance_valid(_player):
		_player.add_fury(10.0)
	if _telegraph != null and is_instance_valid(_telegraph):
		_telegraph.queue_free()
	if _anim != null:
		_anim.play_once("Death", "")
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_callback(queue_free)


func _animate(_delta: float) -> void:
	if _anim == null or dead:
		return
	if _state == "windup" or _state == "recover" or _state == "hurt" or _state == "stunned":
		return
	var sp := Vector2(velocity.x, velocity.z).length()
	if kind == "spitter":
		if sp > 3.0:
			_anim.play(["Gallop", "Run", "Walk"], 0.15)
		elif sp > 0.35:
			_anim.play(["Walk"], 0.15)
		else:
			_anim.play(["Idle"], 0.2)
	elif kind == "knight":
		if sp > 0.35:
			_anim.play(["Walk"], 0.15)
		else:
			_anim.play(["Idle"], 0.2)
	else:
		if sp > 3.2:
			_anim.play(["Run", "Walk"], 0.15)
		elif sp > 0.35:
			_anim.play(["Walk"], 0.15)
		else:
			_anim.play(["Idle"], 0.2)
