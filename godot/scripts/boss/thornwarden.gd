class_name Thornwarden
extends CharacterBody3D
## Chapter one boss: a stag of brambles. Three phases, each one changes the
## arena, not just the health bar.

enum S { DORMANT, INTRO, IDLE, CHARGE_WINDUP, CHARGE, SWEEP_WINDUP, SWEEP,
	VOLLEY_WINDUP, VOLLEY, ROOTS_WINDUP, ROOTS, STOMP_WINDUP, STOMP,
	PHASE_BREAK, STAGGER, DEAD }

## Sized for a hero who arrives with every Miracle unlocked.
const MAX_HP := 4200.0
const PHASE_2_AT := 0.66
const PHASE_3_AT := 0.33
const ARENA_CENTER := Vector3(0, 0, -190)
const ARENA_RADIUS := 26.0

const BARK := Color(0.3, 0.21, 0.15)
const BARK_LIGHT := Color(0.42, 0.3, 0.2)
const THORN := Color(0.16, 0.13, 0.1)
const LEAF := Color(0.28, 0.46, 0.2)
const EMBER := Color(1.0, 0.45, 0.12)
const EYE := Color(1.0, 0.78, 0.22)

var state: int = S.DORMANT
var state_time := 0.0
var hp := MAX_HP
var phase := 1
var posture := 0.0
var immune := false
var dead := false
var active := false
var hit_radius := 2.2
var title := "THORNWARDEN"
var subtitle := "The Bramble Stone of Saint's Rest"

var model: Node3D
var body: Node3D
var neck: Node3D
var head: Node3D
var legs: Array[Node3D] = []
var antlers: Node3D
var _anim: AnimatedModel
var head_marker: Node3D
var core: MeshInstance3D
var aura: OmniLight3D
var _barriers: Array[Node3D] = []
var _player: Player = null
var _attack_cd := 2.0
var _telegraph: Node3D = null
var _charge_dir := Vector3.ZERO
var _charge_hit := false
var _root_points: Array[Vector3] = []
var _volley_fired := false
var _posture_decay := 0.0
var _walk := 0.0
var _death_announced := false
var _phase_announced := false


func _ready() -> void:
	name = "Thornwarden"
	collision_layer = 4
	collision_mask = 1 | 2 | 16
	add_to_group("enemies")
	add_to_group("damageable")
	_build_collision()
	_build_model()
	global_position = ARENA_CENTER
	_player = get_tree().get_first_node_in_group("player") as Player


func _build_collision() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 1.2
	shape.height = 4.2
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	col.position = Vector3(0, 2.1, 0)
	add_child(col)
	floor_snap_length = 0.5


func _segment(parent: Node3D, from: Vector3, to: Vector3, width: float, color: Color, emission: float = 0.0) -> MeshInstance3D:
	var seg := to - from
	var mi := MeshKit.cyl(width, seg.length(), color, (from + to) * 0.5, 5, emission)
	parent.add_child(mi)
	mi.look_at(mi.global_position + seg, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	return mi


func _build_model() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)

	_anim = AnimatedModel.new()
	model.add_child(_anim)
	# Stone golem from the reference project, re-dressed as the Thornwarden:
	# grey stone, dark seams, moss and ember-bright back roots. Its glTF front
	# is +Z, so yaw the instance PI to match the body's -Z forward convention.
	_anim.setup("res://assets/models/characters/stoneback.glb", 5.2, {
		"Stone": "#777568",
		"StoneDeep": "#45453d",
		"StoneDark": "#33332d",
		"Moss": "#4c6e35",
		"Root": "#5d4330",
		"RootGlow": "#ff8a3d",
	}, false, PI)
	_anim.play(["Idle"])

	head_marker = Node3D.new()
	head_marker.position = Vector3(0, 4.4, -0.5)
	model.add_child(head_marker)

	core = MeshKit.sphere(0.36, EMBER, Vector3(0, 2.9, 0.9), 8, 3.0)
	model.add_child(core)

	aura = OmniLight3D.new()
	aura.light_color = EMBER
	aura.light_energy = 1.2
	aura.omni_range = 11.0
	aura.position = Vector3(0, 3.0, 0)
	model.add_child(aura)


func get_camera_height() -> float:
	return 4.6


func is_dead() -> bool:
	return dead


func prompt() -> String:
	return ""


func start_fight() -> void:
	if active or dead:
		return
	active = true
	state = S.INTRO
	state_time = 0.0
	immune = true
	Events.boss_started.emit(self, title, subtitle)
	Events.boss_health_changed.emit(hp, MAX_HP, phase)
	Audio.play_music("boss")
	Audio.play("roar", global_position, 0.0)
	Game.shake(1.1)
	Vfx.shockwave(get_parent(), global_position, 10.0, Color(0.9, 0.5, 0.2), 0.8)
	Vfx.sparks(get_parent(), global_position + Vector3.UP * 3.0, EMBER, 24, 9.0, 0.16, 0.9)


func _physics_process(delta: float) -> void:
	state_time += delta
	_animate(delta)
	if dead:
		_apply_gravity(delta)
		move_and_slide()
		if not _death_announced and state_time > 2.4:
			_death_announced = true
			Events.boss_ended.emit()
			Audio.stop_music(1.2)
		if state_time > 6.0:
			queue_free()
		return

	if state == S.DORMANT:
		if _player == null or not is_instance_valid(_player):
			_player = get_tree().get_first_node_in_group("player") as Player
		if _player != null and global_position.distance_to(_player.global_position) < 24.0 and not _player.dead:
			start_fight()
		return
	if _player == null or not is_instance_valid(_player):
		return
	if user_is_far():
		return

	_attack_cd -= delta
	_posture_decay += delta
	if _posture_decay > 1.0:
		_posture_decay = 0.0
		posture = maxf(0.0, posture - 6.0)

	_apply_gravity(delta)
	match state:
		S.INTRO:
			_brake(delta)
			if state_time > 1.4:
				immune = false
				_enter_idle(0.5)
		S.IDLE:
			_state_idle(delta)
		S.CHARGE_WINDUP:
			_brake(delta)
			_face_player(delta, 5.0)
			if state_time >= 0.85:
				_begin_charge()
		S.CHARGE:
			_state_charge(delta)
		S.SWEEP_WINDUP:
			_brake(delta)
			_face_player(delta, 7.0)
			if state_time >= 0.6:
				_do_sweep()
		S.SWEEP:
			_brake(delta)
			if state_time > 0.55:
				_enter_idle(1.0)
		S.VOLLEY_WINDUP:
			_brake(delta)
			_face_player(delta, 6.0)
			if state_time >= 0.75 and not _volley_fired:
				_volley_fired = true
				_do_volley()
			if state_time >= 1.15:
				_enter_idle(1.2)
		S.ROOTS_WINDUP:
			_brake(delta)
			if state_time >= 1.0:
				_do_roots()
		S.ROOTS:
			_brake(delta)
			if state_time > 0.7:
				_enter_idle(1.0)
		S.STOMP_WINDUP:
			_brake(delta)
			if state_time >= 0.8:
				_do_stomp()
		S.STOMP:
			_brake(delta)
			if state_time > 0.9:
				_enter_idle(1.4)
		S.PHASE_BREAK:
			_brake(delta)
			if state_time >= 2.2:
				immune = false
				_enter_idle(0.6)
		S.STAGGER:
			_brake(delta)
			if state_time > 1.8:
				_enter_idle(0.8)
		S.DEAD:
			pass
	move_and_slide()
	_keep_in_arena()


func user_is_far() -> bool:
	return _player.global_position.distance_to(ARENA_CENTER) > ARENA_RADIUS + 14.0


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 30.0 * delta
	else:
		velocity.y = 0.0


func _brake(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)


func _face_player(delta: float, rate: float) -> void:
	var to := _player.global_position - global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		var want := atan2(-to.x, -to.z)
		rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-rate * delta))


func _enter_idle(cd: float) -> void:
	state = S.IDLE
	state_time = 0.0
	# Later phases press harder so an overpowered Kai still has to move.
	_attack_cd = cd * (1.0 if phase == 1 else (0.8 if phase == 2 else 0.62))


func _state_idle(delta: float) -> void:
	var to := _player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	_face_player(delta, 4.0)
	var want := Vector3.ZERO
	if dist > 7.0:
		want = to.normalized() * 2.5
	elif dist < 4.2:
		want = -to.normalized() * 1.8
	velocity.x = lerpf(velocity.x, want.x, 1.0 - exp(-4.0 * delta))
	velocity.z = lerpf(velocity.z, want.z, 1.0 - exp(-4.0 * delta))
	if _attack_cd > 0.0:
		return
	var pick := _choose_attack(dist)
	match pick:
		"charge":
			_begin_charge_windup()
		"sweep":
			_begin_sweep_windup()
		"volley":
			_begin_volley_windup()
		"roots":
			_begin_roots_windup()
		"stomp":
			_begin_stomp_windup()


func _choose_attack(dist: float) -> String:
	var roll := randf()
	if phase >= 3 and dist < 14.0 and roll < 0.3:
		return "stomp"
	if phase >= 2 and roll < 0.28 and dist < 20.0:
		return "roots"
	if dist < 7.5:
		return "sweep"
	if dist < 22.0:
		return "charge"
	return "volley"


func _begin_charge_windup() -> void:
	state = S.CHARGE_WINDUP
	state_time = 0.0
	var to := _player.global_position - global_position
	to.y = 0.0
	var length := clampf(to.length() + 6.0, 10.0, 34.0)
	var t := Vfx.telegraph(get_parent(), global_position, "line", length, 0.85, Color(1.0, 0.35, 0.12))
	t.rotation.y = atan2(-to.x, -to.z)
	_telegraph = t
	_anim.play_once("Punch", "Idle")
	Audio.play("roar", global_position, 0.15)


func _begin_charge() -> void:
	state = S.CHARGE
	state_time = 0.0
	_charge_hit = false
	var to := _player.global_position - global_position
	to.y = 0.0
	_charge_dir = to.normalized() if to.length() > 0.1 else -global_transform.basis.z
	_clear_telegraph()
	Audio.play("roar", global_position, 0.05)


func _state_charge(delta: float) -> void:
	velocity.x = _charge_dir.x * 19.0
	velocity.z = _charge_dir.z * 19.0
	rotation.y = atan2(-_charge_dir.x, -_charge_dir.z)
	if not _charge_hit:
		var d := _player.global_position - global_position
		d.y = 0.0
		if d.length() < 3.2:
			_charge_hit = true
			_player.take_damage(26.0, global_position)
			Vfx.sparks(get_parent(), global_position + Vector3.UP * 1.5, Color(0.9, 0.5, 0.2), 14, 7.0, 0.12, 0.5)
			Game.shake(1.0)
	if state_time > 1.35 or is_on_wall():
		if is_on_wall():
			Game.shake(1.2)
			Audio.play("stone", global_position, 0.1)
			Vfx.sparks(get_parent(), global_position + Vector3.UP * 1.0, Color(0.6, 0.5, 0.35), 18, 8.0, 0.14, 0.6)
			_enter_idle(2.0)
		else:
			_enter_idle(1.3)


func _begin_sweep_windup() -> void:
	state = S.SWEEP_WINDUP
	state_time = 0.0
	var t := Vfx.telegraph(get_parent(), global_position, "arc", 5.5, 0.6, Color(1.0, 0.35, 0.12))
	t.rotation.y = rotation.y
	_telegraph = t
	_anim.play_once("Attack", "Idle")
	Audio.play("roar", global_position, 0.2)


func _do_sweep() -> void:
	_clear_telegraph()
	state = S.SWEEP
	state_time = 0.0
	var forward := -global_transform.basis.z
	var to := _player.global_position - global_position
	to.y = 0.0
	if to.length() < 6.4 and rad_to_deg(forward.angle_to(to.normalized())) < 95.0:
		_player.take_damage(21.0, global_position)
	Game.shake(0.8)
	Audio.play("claw", global_position, 0.05)
	Vfx.ring(get_parent(), global_position + forward * 2.0, 4.0, Color(0.9, 0.55, 0.2), 0.4, 1.0)
	Vfx.sparks(get_parent(), global_position + forward * 3.0 + Vector3.UP * 1.0, Color(0.8, 0.6, 0.3), 12, 7.0, 0.1, 0.4)


func _begin_volley_windup() -> void:
	state = S.VOLLEY_WINDUP
	state_time = 0.0
	_volley_fired = false
	_anim.play_once("Attack", "Idle")
	var glow := MeshKit.sphere(0.5, Color(1.0, 0.5, 0.15), Vector3.ZERO, 6, 5.0)
	glow.name = "VolleyGlow"
	head_marker.add_child(glow)
	var tw := glow.create_tween()
	tw.tween_property(glow, "scale", Vector3(1.6, 1.6, 1.6), 0.7)
	Audio.play("roar", global_position, 0.2)


func _do_volley() -> void:
	var glow := head_marker.get_node_or_null("VolleyGlow")
	if glow != null:
		glow.queue_free()
	var origin := head_marker.global_position
	var to := _player.global_position + Vector3.UP * 1.0 - origin
	var base := to.normalized()
	for i in 5:
		var spread := deg_to_rad(-18.0 + i * 9.0)
		var dir := base.rotated(Vector3.UP, spread)
		var p := ThornProjectile.new()
		p.setup(origin, dir, 15.0, 10.0, Color(1.0, 0.45, 0.15))
		get_parent().add_child(p)
	Audio.play("thunder", origin, 0.2)
	Vfx.sparks(get_parent(), origin, Color(1.0, 0.5, 0.2), 14, 7.0, 0.1, 0.5)


func _begin_roots_windup() -> void:
	state = S.ROOTS_WINDUP
	state_time = 0.0
	_root_points.clear()
	for i in 3:
		_root_points.append(_player.global_position + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5)))
		var t := Vfx.telegraph(get_parent(), _root_points[i], "circle", 2.3, 1.0, Color(0.9, 0.4, 0.15))
		if i == 0:
			_telegraph = t
	_anim.play_once("Punch", "Idle")
	Audio.play("stone", global_position, 0.15)


func _do_roots() -> void:
	_clear_telegraph()
	state = S.ROOTS
	state_time = 0.0
	for i in _root_points.size():
		var at := _root_points[i]
		for k in 5:
			var a := TAU * float(k) / 5.0 + randf_range(-0.3, 0.3)
			var root := MeshKit.cone(0.22, randf_range(1.6, 2.8), Color(0.3, 0.22, 0.14),
				at + Vector3(cos(a) * 1.1, 0.8, sin(a) * 1.1), 4)
			root.rotation.z = randf_range(-0.5, 0.5)
			get_parent().add_child(root)
			var tw := root.create_tween()
			tw.tween_property(root, "scale:y", 1.0, 0.15).from(0.01)
			var life := root.create_tween()
			life.tween_interval(1.2)
			life.tween_property(root, "scale", Vector3(0.01, 0.01, 0.01), 0.3)
			life.tween_callback(root.queue_free)
		if _player.global_position.distance_to(at) < 2.6:
			_player.take_damage(18.0, at)
		Vfx.sparks(get_parent(), at + Vector3.UP * 0.5, Color(0.7, 0.5, 0.25), 8, 5.0, 0.1, 0.4)
	Game.shake(0.7)
	Audio.play("stone", global_position, 0.1)


func _begin_stomp_windup() -> void:
	state = S.STOMP_WINDUP
	state_time = 0.0
	var t := Vfx.telegraph(get_parent(), global_position, "circle", 9.0, 0.8, Color(1.0, 0.3, 0.1))
	_telegraph = t
	if _player.global_position.distance_to(global_position) < 8.0:
		_player.add_fury(8.0)
	_anim.play_once("Punch", "Idle")
	Audio.play("roar", global_position, 0.1)


func _do_stomp() -> void:
	_clear_telegraph()
	state = S.STOMP
	state_time = 0.0
	Game.shake(1.3)
	Audio.play("explosion", global_position, 0.0)
	Vfx.shockwave(get_parent(), global_position, 10.0, Color(1.0, 0.45, 0.15), 0.7)
	var ground := get_tree().get_first_node_in_group("ground_damage")
	if ground != null and ground.has_method("crater"):
		ground.call("crater", global_position, 8.0, 1.35)
		if ground.has_method("impact"):
			ground.call("impact", global_position, 9.0, 120.0, false, true)
		for i in 4:
			var a := TAU * float(i) / 4.0 + randf_range(-0.35, 0.35)
			var at := global_position + Vector3(cos(a) * 5.2, 0, sin(a) * 5.2)
			at.y = global_position.y
			ground.call("crater", at, 3.4, 0.8)
	var d := _player.global_position.distance_to(global_position)
	if d < 9.5 and d > 1.2:
		_player.take_damage(28.0, global_position)
	# bramble spikes around the ring
	for i in 14:
		var a := TAU * float(i) / 14.0
		var at := global_position + Vector3(cos(a) * 7.0, 0, sin(a) * 7.0)
		var spike := MeshKit.cone(0.3, randf_range(1.2, 2.4), THORN, at + Vector3.UP * 0.9, 4)
		get_parent().add_child(spike)
		spike.scale = Vector3(0.01, 0.01, 0.01)
		var tw := spike.create_tween()
		tw.tween_property(spike, "scale", Vector3.ONE, 0.16)
		var life := spike.create_tween()
		life.tween_interval(2.5)
		life.tween_property(spike, "scale", Vector3(0.01, 0.01, 0.01), 0.4)
		life.tween_callback(spike.queue_free)


# --- damage and phases ----------------------------------------------------

func take_hit(amount: float, from: Vector3 = Vector3.ZERO, heavy: bool = false, _launch: float = 0.0) -> void:
	if immune or dead:
		Audio.play("parry", global_position, 0.2)
		Vfx.sparks(get_parent(), global_position + Vector3.UP * 2.5, Color(0.6, 0.85, 1.0), 6, 4.0, 0.07, 0.25)
		return
	var mult := 1.6 if state == S.STAGGER else 1.0
	hp = maxf(0.0, hp - amount * mult)
	# Spells hit hard and often; cap each hit so stagger stays an earned window.
	posture += minf(amount, 45.0) * (1.2 if heavy else 0.45)
	Events.boss_health_changed.emit(hp, MAX_HP, phase)
	Audio.play("boss_hit", global_position, 0.12)
	Game.shake(0.35 if not heavy else 0.7)
	if heavy:
		Vfx.burst(get_parent(), global_position + Vector3.UP * 2.4, Color(1.0, 0.7, 0.3), 22, 9.0, 0.14, 0.6)
	else:
		Vfx.sparks(get_parent(), global_position + Vector3.UP * 2.4, Color(1.0, 0.7, 0.3), 12, 7.0, 0.12, 0.45)
	if core != null:
		core.scale = Vector3(1.55, 1.55, 1.55)
		var tw := core.create_tween()
		tw.tween_property(core, "scale", Vector3.ONE, 0.2)
	if hp <= 0.0:
		_die()
		return
	if posture >= 100.0:
		posture = 0.0
		_state_stagger()
		return
	if phase == 1 and hp <= MAX_HP * PHASE_2_AT:
		_enter_phase_break(2)
	elif phase == 2 and hp <= MAX_HP * PHASE_3_AT:
		_enter_phase_break(3)


func _state_stagger() -> void:
	state = S.STAGGER
	state_time = 0.0
	immune = false
	_clear_telegraph()
	Game.hit_stop(0.12)
	Game.shake(1.0)
	_anim.play_once("HitReact", "Idle")
	Audio.play("boss_hit", global_position, 0.0)
	Vfx.shockwave(get_parent(), global_position, 7.0, Color(1.0, 0.8, 0.4), 0.6)
	Events.toast.emit("STAGGERED")


func _enter_phase_break(next: int) -> void:
	phase = next
	state = S.PHASE_BREAK
	state_time = 0.0
	immune = true
	_clear_telegraph()
	Events.boss_phase_changed.emit(phase)
	Events.toast.emit("THE BRAMBLES REGROW")
	_anim.play_once("Punch", "Idle")
	Audio.play("roar", global_position, 0.0)
	Game.shake(1.4)
	Game.hit_stop(0.12)
	Vfx.shockwave(get_parent(), global_position, 14.0, Color(1.0, 0.45, 0.12), 1.0)
	if aura != null:
		aura.light_energy = 2.2 + phase * 0.6
	_regrow_arena(phase)
	if phase >= 3:
		_summon_adds()


func _regrow_arena(p: int) -> void:
	for b in _barriers:
		if is_instance_valid(b):
			b.queue_free()
	_barriers.clear()
	var count := 5 + p
	var radius := 19.0 - p * 2.0
	for i in count:
		var a := TAU * float(i) / float(count) + 0.3
		var at := ARENA_CENTER + Vector3(cos(a) * radius, 0, sin(a) * radius)
		var barrier := _make_barrier(at, a)
		get_parent().add_child(barrier)
		barrier.scale = Vector3(0.01, 0.01, 0.01)
		var tw := barrier.create_tween()
		tw.tween_property(barrier, "scale", Vector3.ONE, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_barriers.append(barrier)


func _make_barrier(at: Vector3, angle: float) -> Node3D:
	var root := Node3D.new()
	root.name = "ThornWall"
	root.position = at
	root.rotation.y = angle
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.4, 2.4, 0.8)
	col.shape = shape
	col.position = Vector3(0, 1.2, 0)
	body.add_child(col)
	root.add_child(body)
	for i in 4:
		var trunk := MeshKit.cyl(0.16, randf_range(1.4, 2.4), BARK,
			Vector3(-1.3 + i * 0.85, 1.0, randf_range(-0.1, 0.1)), 5)
		trunk.rotation.z = randf_range(-0.24, 0.24)
		root.add_child(trunk)
		for k in 2:
			var spike := MeshKit.cone(0.1, 0.45, THORN,
				Vector3(-1.3 + i * 0.85 + randf_range(-0.2, 0.2), 1.6 + k * 0.4, 0.2), 4)
			spike.rotation.x = -0.6
			root.add_child(spike)
	root.scale = Vector3(0.01, 0.01, 0.01)
	return root


func _summon_adds() -> void:
	var enemy_script := load("res://scripts/enemy/enemy.gd")
	if enemy_script == null:
		return
	for i in 3:
		var e = enemy_script.new()
		var a := TAU * float(i) / 3.0
		e.position = global_position + Vector3(cos(a) * 9.0, 0.2, sin(a) * 9.0)
		get_parent().add_child(e)
		if e.has_method("configure"):
			e.call("configure", "imp")
		Vfx.sparks(get_parent(), e.global_position, Color(0.6, 0.4, 0.2), 10, 5.0, 0.1, 0.4)
	Events.toast.emit("BRAMBLE KIN")


func _die() -> void:
	dead = true
	state = S.DEAD
	state_time = 0.0
	immune = true
	_clear_telegraph()
	velocity = Vector3.ZERO
	_anim.play_once("Death", "")
	Audio.play("roar", global_position, 0.0)
	Game.shake(1.6)
	Game.slow_motion(1.0, 0.3)
	Vfx.shockwave(get_parent(), global_position, 18.0, Color(1.0, 0.5, 0.15), 1.2)
	for i in 8:
		var at := global_position + Vector3(randf_range(-3, 3), randf_range(1, 4), randf_range(-3, 3))
		Vfx.sparks(get_parent(), at, Color(1.0, 0.55, 0.2), 12, 7.0, 0.14, 0.9)
		await get_tree().create_timer(0.16).timeout
	if is_instance_valid(self):
		model.rotation.z = PI * 0.35
		model.position.y = -0.6
		if core != null:
			core.visible = false
	if aura != null:
		aura.light_energy = 0.0


func _keep_in_arena() -> void:
	var flat := Vector2(global_position.x - ARENA_CENTER.x, global_position.z - ARENA_CENTER.z)
	if flat.length() > ARENA_RADIUS - 2.0:
		flat = flat.normalized() * (ARENA_RADIUS - 2.0)
		global_position.x = ARENA_CENTER.x + flat.x
		global_position.z = ARENA_CENTER.z + flat.y


func reset_fight() -> void:
	if dead:
		return
	hp = MAX_HP
	phase = 1
	posture = 0.0
	immune = false
	active = false
	dead = false
	state = S.DORMANT
	state_time = 0.0
	velocity = Vector3.ZERO
	global_position = ARENA_CENTER
	_clear_telegraph()
	for b in _barriers:
		if is_instance_valid(b):
			b.queue_free()
	_barriers.clear()
	if model != null:
		model.rotation = Vector3.ZERO
		model.position = Vector3.ZERO
	if aura != null:
		aura.light_energy = 1.2
	if core != null:
		core.visible = true
	if _anim != null:
		_anim.play(["Idle"])
	Events.boss_cancelled.emit()
	Events.boss_health_changed.emit(hp, MAX_HP, phase)


func _clear_telegraph() -> void:
	if _telegraph != null and is_instance_valid(_telegraph):
		_telegraph.queue_free()
	_telegraph = null


func _animate(_delta: float) -> void:
	if _anim == null or dead:
		return
	var sp := Vector2(velocity.x, velocity.z).length()
	match state:
		S.CHARGE:
			_anim.play(["Run", "Walk"], 0.12)
		S.IDLE:
			if sp > 2.0:
				_anim.play(["Walk"], 0.18)
			else:
				_anim.play(["Idle"], 0.25)
		S.PHASE_BREAK:
			_anim.play(["Punch", "Idle"], 0.15)
		S.STAGGER:
			_anim.play(["HitReact", "Idle"], 0.12)
		_:
			pass
	if aura != null:
		aura.light_energy = 1.2 + (0.5 if state == S.CHARGE else 0.0)
