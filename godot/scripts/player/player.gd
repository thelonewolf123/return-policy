class_name Player
extends CharacterBody3D
## Kai. Movement, third-person combat, Fury, and the two chapter-one Miracles.

const MOVE_SPEED := 7.4
const SPRINT_SPEED := 10.8
const GUARD_SPEED := 3.0
const ATTACK_SPEED := 2.6
const ACCEL_GROUND := 52.0
const ACCEL_AIR := 16.0
const FRICTION := 46.0
const GRAVITY := 30.0
const JUMP_VELOCITY := 9.6
const COYOTE := 0.12
const JUMP_BUFFER := 0.12

const MAX_HEALTH := 100.0
const MAX_FURY := 100.0
const ROLL_TIME := 0.45
const ROLL_SPEED := 13.5
const ROLL_COOLDOWN := 0.7
const ROLL_IFRAMES := 0.24
const PARRY_WINDOW := 0.24
const PARRY_COOLDOWN := 0.5

const LIGHT_DAMAGE := [14.0, 15.0, 22.0]
const LIGHT_TIME := [0.28, 0.28, 0.42]
const HEAVY_DAMAGE := 36.0
const HEAVY_TIME := 0.68
const LIGHT_RANGE := 2.6
const HEAVY_RANGE := 3.0
const LIGHT_ARC := 110.0
const HEAVY_ARC := 80.0


var camera_rig: CameraRig = null
var ground_anchor: Node = null
var hand_r_socket: BoneAttachment3D = null
var _anim: AnimatedModel
var model: Node3D

var health := MAX_HEALTH
var fury := 0.0
var heals := 3
var dead := false
var input_locked := false
var respawn_point := Vector3(0, 1, 60)

var lock_target: Node3D = null
var invuln := 0.0
var rolling := 0.0
var roll_cool := 0.0
var roll_dir := Vector3.FORWARD
var guarding := false
var parry_window := 0.0
var parry_cool := 0.0

var attacking := 0
var attack_time := 0.0
var attack_total := 0.0
var attack_hit_pending := false
var combo := 0
var last_light := -10.0
var _hit_this_swing := []

var cooldowns := {"thunderclap": 0.0, "stonefall": 0.0, "outburst": 0.0}

var _coyote := 0.0
var _jump_buffer := 0.0
var _spawn_invuln := 1.0
var _prompt_owner: Node = null
var _last_prompt := ""
var _death_timer := 0.0


func _ready() -> void:
	name = "Player"
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4 | 8 | 16
	_build_collision()
	_build_model()
	respawn_point = global_position
	health = float(Game.state.get("health", MAX_HEALTH))
	heals = int(Game.state.get("heals", 3))
	Events.health_changed.emit(health, MAX_HEALTH)
	Events.fury_changed.emit(fury, MAX_FURY)


func _build_collision() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.8
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	col.position = Vector3(0, 0.9, 0)
	add_child(col)
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(52.0)
	safe_margin = 0.02


func _build_model() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	_anim = AnimatedModel.new()
	_anim.name = "Rig"
	model.add_child(_anim)
	_anim.setup("res://assets/models/characters/kai.glb", 1.72, {}, true, PI)
	hand_r_socket = _anim.socket("hand_R")
	_anim.socket("hand_L")
	_anim.socket("hips")


func _physics_process(delta: float) -> void:
	_tick(delta)
	if dead:
		_apply_gravity(delta)
		move_and_slide()
		return
	if input_locked:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
		velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)
		_apply_gravity(delta)
		move_and_slide()
		_animate(delta, 0.0)
		return

	var wish := _wish_dir()
	var speed := MOVE_SPEED
	if rolling > 0.0:
		velocity.x = roll_dir.x * ROLL_SPEED
		velocity.z = roll_dir.z * ROLL_SPEED
	elif guarding:
		speed = GUARD_SPEED
		_move_horizontal(wish, speed, delta)
	elif attacking > 0:
		speed = ATTACK_SPEED
		_move_horizontal(wish, speed, delta)
	else:
		if Inputs.pressed("dash") and wish.length() > 0.1:
			speed = SPRINT_SPEED
		_move_horizontal(wish, speed, delta)
		if _jump_buffer > 0.0 and (is_on_floor() or _coyote > 0.0):
			velocity.y = JUMP_VELOCITY
			_jump_buffer = 0.0
			_coyote = 0.0
			Audio.play("step", global_position, 0.2)
	_apply_gravity(delta)
	move_and_slide()

	_face_and_animate(wish, delta)
	_update_interaction()
	_check_attacks()


func _tick(delta: float) -> void:
	invuln = maxf(0.0, invuln - delta)
	_spawn_invuln = maxf(0.0, _spawn_invuln - delta)
	roll_cool = maxf(0.0, roll_cool - delta)
	parry_cool = maxf(0.0, parry_cool - delta)
	parry_window = maxf(0.0, parry_window - delta)
	_coyote = maxf(0.0, _coyote - delta) if not is_on_floor() else COYOTE
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER
	if Input.is_action_just_pressed("dash"):
		_try_roll()
	if Input.is_action_just_pressed("guard"):
		parry_window = PARRY_WINDOW
		parry_cool = PARRY_COOLDOWN
	guarding = Inputs.pressed("guard") and attacking == 0 and rolling <= 0.0 and not dead
	if rolling > 0.0:
		rolling = maxf(0.0, rolling - delta)
	if Input.is_action_just_pressed("lock_on"):
		_toggle_lock()
	if Input.is_action_just_pressed("attack") and attacking == 0 and not guarding:
		_start_light()
	if Input.is_action_just_pressed("heavy") and attacking == 0 and not guarding:
		_start_heavy()
	if Input.is_action_just_pressed("heal"):
		_try_heal()
	for i in 4:
		if Input.is_action_just_pressed("miracle_%d" % (i + 1)):
			cast_miracle(i)
	for id in cooldowns:
		cooldowns[id] = maxf(0.0, float(cooldowns[id]) - delta)
	if attacking > 0:
		attack_time -= delta
		if attack_time <= 0.0:
			attacking = 0
			attack_hit_pending = false
	if dead:
		_death_timer -= delta
		if _death_timer <= 0.0:
			_respawn()


func _wish_dir() -> Vector3:
	var v := Inputs.move_vector()
	if camera_rig == null:
		return Vector3(-v.y, 0, -v.x).normalized() if v.length() > 0.01 else Vector3.ZERO
	var wish := camera_rig.right_flat() * v.x + camera_rig.forward_flat() * -v.y
	if wish.length() > 1.0:
		wish = wish.normalized()
	return wish


func _move_horizontal(wish: Vector3, speed: float, delta: float) -> void:
	var target := wish * speed
	var accel := ACCEL_GROUND if is_on_floor() else ACCEL_AIR
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	hv = hv.move_toward(target, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		var g := GRAVITY * (1.35 if velocity.y < 0 else 1.0)
		velocity.y = maxf(velocity.y - g * delta, -38.0)
	else:
		velocity.y = 0.0


func _try_roll() -> void:
	if roll_cool > 0.0 or rolling > 0.0 or attacking > 0 or dead or not is_on_floor():
		return
	var wish := _wish_dir()
	roll_dir = wish.normalized() if wish.length() > 0.1 else -global_transform.basis.z
	rolling = ROLL_TIME
	roll_cool = ROLL_COOLDOWN
	invuln = ROLL_IFRAMES
	Audio.play("dodge", global_position)
	_anim.play_once("DodgeRoll", "Idle")


func _face_and_animate(wish: Vector3, delta: float) -> void:
	if attacking > 0 and lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)
	elif lock_target != null and is_instance_valid(lock_target) and wish.length() < 0.1:
		MeshKit.look_at_flat(self, lock_target.global_position)
	elif wish.length() > 0.1:
		var want := atan2(-wish.x, -wish.z)
		rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-16.0 * delta))
	_animate(delta, wish.length())


func _animate(_delta: float, _move_amount: float) -> void:
	if _anim == null:
		return
	if dead:
		return
	if rolling > 0.0 or attacking > 0:
		return
	if guarding:
		_anim.play(["Guard"], 0.12)
		return
	var sp := Vector2(velocity.x, velocity.z).length()
	if sp > 6.2:
		_anim.play(["Run"], 0.18)
	elif sp > 0.45:
		_anim.play(["Walk"], 0.18)
	else:
		_anim.play(["Idle"], 0.2)


# --- attacks --------------------------------------------------------------

func _start_light() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_light > 0.9:
		combo = 0
	else:
		combo = (combo + 1) % 3
	last_light = now
	attacking = 1
	attack_total = float(LIGHT_TIME[combo])
	attack_time = attack_total
	attack_hit_pending = true
	_hit_this_swing.clear()
	Audio.play("sword", global_position)
	_anim.play_once("Attack_Light_%d" % (combo + 1), "Idle")
	if lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)


func _start_heavy() -> void:
	attacking = 2
	attack_total = HEAVY_TIME
	attack_time = attack_total
	attack_hit_pending = true
	_hit_this_swing.clear()
	Audio.play("sword", global_position, 0.02)
	_anim.play_once("Heavy", "Idle")
	if lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)


func _check_attacks() -> void:
	if not attack_hit_pending or attacking == 0:
		return
	var p := 1.0 - attack_time / maxf(attack_total, 0.001)
	var strike_at := 0.55 if attacking == 1 else 0.62
	if p < strike_at:
		return
	attack_hit_pending = false
	var dmg := float(LIGHT_DAMAGE[combo]) if attacking == 1 else HEAVY_DAMAGE
	var reach := LIGHT_RANGE if attacking == 1 else HEAVY_RANGE
	var arc := LIGHT_ARC if attacking == 1 else HEAVY_ARC
	_deal_damage(dmg, reach, arc, attacking == 2)


func _deal_damage(dmg: float, reach: float, arc_deg: float, heavy: bool) -> void:
	var origin := global_position + Vector3.UP * 1.0
	var forward := -global_transform.basis.z
	for node in get_tree().get_nodes_in_group("damageable"):
		if not is_instance_valid(node) or node == self:
			continue
		if _hit_this_swing.has(node):
			continue
		var target := node as Node3D
		var to := target.global_position - origin
		to.y = 0.0
		var radius := 0.7
		if "hit_radius" in target:
			radius = float(target.get("hit_radius"))
		elif target.has_method("get_hit_radius"):
			radius = float(target.call("get_hit_radius"))
		if to.length() > reach + radius:
			continue
		if to.length() > 0.01:
			var angle := rad_to_deg(forward.angle_to(to.normalized()))
			if angle > arc_deg * 0.5:
				continue
		_hit_this_swing.append(node)
		if target.has_method("take_hit"):
			target.call("take_hit", dmg, global_position, heavy)
		if heavy:
			Game.hit_stop(0.075)
			Game.shake(0.5)
		else:
			Game.shake(0.18)
		Audio.play("hit", target.global_position, 0.12)
		if heavy:
			Vfx.burst(get_parent(), target.global_position + Vector3.UP * 1.0, Color(1.0, 0.85, 0.5), 18, 8.0, 0.12, 0.55)
			Vfx.ring(get_parent(), target.global_position, 1.5, Color(1.0, 0.8, 0.45), 0.35, 0.15)
		else:
			Vfx.sparks(get_parent(), target.global_position + Vector3.UP * 1.0, Color(1.0, 0.85, 0.5), 9, 6.0, 0.08, 0.4)


func _toggle_lock() -> void:
	if lock_target != null and is_instance_valid(lock_target):
		lock_target = null
		if camera_rig != null:
			camera_rig.lock_target = null
		Events.lock_target_changed.emit(null)
		return
	var best: Node3D = null
	var best_score := -1.0
	var forward := camera_rig.forward_flat() if camera_rig != null else -global_transform.basis.z
	for node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var target := node as Node3D
		if target.has_method("is_dead") and bool(target.call("is_dead")):
			continue
		var to := target.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		if dist > 30.0:
			continue
		var dot := forward.dot(to.normalized())
		if dot < 0.25:
			continue
		var score := dot * 2.0 - dist / 40.0
		if score > best_score:
			best_score = score
			best = target
	lock_target = best
	if camera_rig != null:
		camera_rig.lock_target = best
	Events.lock_target_changed.emit(best)
	if best != null:
		Audio.play("ui")


# --- fury, damage, healing ------------------------------------------------

func add_fury(amount: float) -> void:
	if dead:
		return
	fury = clampf(fury + amount, 0.0, MAX_FURY)
	Events.fury_changed.emit(fury, MAX_FURY)


func spend_fury(amount: float) -> bool:
	if fury < amount:
		return false
	fury -= amount
	Events.fury_changed.emit(fury, MAX_FURY)
	return true


func take_damage(amount: float, from: Vector3 = Vector3.ZERO) -> void:
	if dead or invuln > 0.0 or _spawn_invuln > 0.0:
		return
	if parry_window > 0.0:
		_parry(from)
		return
	var dmg := amount
	if guarding:
		dmg *= 0.28
		Audio.play("parry", global_position, 0.18)
	health -= dmg
	add_fury(dmg * 0.95)
	invuln = 0.55
	Game.shake(0.65)
	Audio.play("hurt", global_position)
	Events.hurt_flash.emit(0.7)
	Events.player_damaged.emit(dmg, health, MAX_HEALTH)
	Events.health_changed.emit(maxf(health, 0.0), MAX_HEALTH)
	_anim.play_once("HitReact", "Idle")
	if health <= 0.0:
		_die()
	else:
		Vfx.sparks(get_parent(), global_position + Vector3.UP * 1.0, Color(1.0, 0.4, 0.3), 8, 5.0, 0.08, 0.35)


func _parry(from: Vector3) -> void:
	parry_window = 0.0
	invuln = 0.25
	add_fury(22.0)
	Game.hit_stop(0.1)
	Game.shake(0.7)
	Audio.play("parry", global_position)
	_anim.play_once("Parry", "Idle")
	Vfx.sparks(get_parent(), global_position + Vector3.UP * 1.2 + (from - global_position).normalized() * 0.8,
		Color(0.7, 0.95, 1.0), 14, 8.0, 0.08, 0.4)
	Events.toast.emit("Parry")


func _try_heal() -> void:
	if heals <= 0 or health >= MAX_HEALTH or dead:
		return
	heals -= 1
	health = minf(MAX_HEALTH, health + 42.0)
	Game.state["heals"] = heals
	Events.health_changed.emit(health, MAX_HEALTH)
	Events.toast.emit("Healed")
	Audio.play("heal", global_position)
	_anim.play_once("Heal", "Idle")
	Vfx.heal(get_parent(), global_position, Color(0.55, 1.0, 0.75))


func _die() -> void:
	dead = true
	health = 0.0
	_death_timer = 2.6
	rolling = 0.0
	attacking = 0
	lock_target = null
	if camera_rig != null:
		camera_rig.lock_target = null
	Events.player_died.emit()
	Events.health_changed.emit(0.0, MAX_HEALTH)
	Game.shake(1.2)
	Audio.play("hurt", global_position, 0.0)
	_anim.play_once("Death", "")
	Game.slow_motion(0.5, 0.35)


func _respawn() -> void:
	dead = false
	health = MAX_HEALTH
	fury = 0.0
	heals = 3
	invuln = 2.0
	_spawn_invuln = 2.0
	model.rotation = Vector3.ZERO
	model.position = Vector3.ZERO
	global_position = respawn_point
	velocity = Vector3.ZERO
	Events.health_changed.emit(health, MAX_HEALTH)
	Events.fury_changed.emit(fury, MAX_FURY)
	Events.toast.emit("The goddess sighs, and puts you back.")
	Audio.play("shrine", global_position)
	_anim.play(["Idle"], 0.2)
	Vfx.heal(get_parent(), global_position, Color(0.8, 0.9, 1.0))


# --- miracles -------------------------------------------------------------

func cast_miracle(slot: int) -> void:
	var loadout: Array = Game.state.get("loadout", ["", "", "", ""])
	var id := String(loadout[slot]) if slot < loadout.size() else ""
	if id == "" or not Game.has_miracle(id):
		Events.toast.emit("No Miracle in that slot.")
		return
	if float(cooldowns.get(id, 0.0)) > 0.0:
		Events.toast.emit("Still recovering.")
		return
	var data: Dictionary = MiracleDefs.get_def(id)
	var cost := float(data.get("cost", 0.0))
	if cost > 0.0 and not spend_fury(cost):
		Events.toast.emit("Not enough Fury.")
		return
	cooldowns[id] = float(data.get("cd", 4.0))
	Events.miracle_cast.emit(id)
	Audio.play("ui")
	match id:
		"thunderclap":
			_anim.play_once("Cast", "Idle")
			_cast_thunderclap()
		"stonefall":
			_anim.play_once("Cast", "Idle")
			_cast_stonefall()
		"outburst":
			_anim.play_once("Cast", "Idle")
			_cast_outburst()
		_:
			pass


func _ground_height_at(pos: Vector3) -> float:
	if ground_anchor != null and ground_anchor.has_method("height_at"):
		return float(ground_anchor.call("height_at", pos.x, pos.z))
	return pos.y


func _aim_point(distance: float = 8.0) -> Vector3:
	if lock_target != null and is_instance_valid(lock_target):
		var locked := lock_target.global_position
		locked.y = _ground_height_at(locked) + 0.1
		return locked
	var dir := -global_transform.basis.z
	if camera_rig != null:
		dir = camera_rig.forward_flat()
	var p := global_position + dir * distance
	p.y = _ground_height_at(p) + 0.2
	return p


func _cast_thunderclap() -> void:
	var target := _aim_point(8.0)
	if not Vfx.miracle("thunderclap", target, 1.0):
		Vfx.pillar(get_parent(), target, Color(0.55, 0.82, 1.0), 1.6, 18.0, 0.6)
	Game.shake(0.9)
	if camera_rig != null:
		camera_rig.fov_punch(-5.0)
	Audio.play("thunder", target, 0.0)
	_damage_area(target, 4.6, 88.0, 0.0)
	Events.toast.emit("THUNDERCLAP")


func _cast_stonefall() -> void:
	var dir := -global_transform.basis.z
	if camera_rig != null:
		dir = camera_rig.forward_flat()
	var at := global_position + dir * 5.2
	at.y = _ground_height_at(at)
	_spawn_wall(at)
	Vfx.miracle("stonefall", at + Vector3.UP * 0.4, 1.0)
	Game.shake(0.6)
	Audio.play("stone", at, 0.0)
	_damage_area(at, 3.4, 42.0, 1.2)
	Events.toast.emit("STONEFALL")


func _spawn_wall(at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "StoneWall"
	body.collision_layer = 4
	body.collision_mask = 0
	body.position = at
	get_parent().add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.6, 3.2, 1.2)
	col.shape = shape
	col.position = Vector3(0, 1.4, 0)
	body.add_child(col)
	var root := Node3D.new()
	body.add_child(root)
	for i in 5:
		var h := randf_range(1.4, 2.8)
		var rock := MeshKit.box(Vector3(1.0, h, 1.0), Color(0.62, 0.56, 0.47),
			Vector3(-1.8 + i * 0.9, h * 0.5, randf_range(-0.2, 0.2)))
		rock.rotation.z = randf_range(-0.08, 0.08)
		root.add_child(rock)
		root.add_child(MeshKit.box(Vector3(0.9, 0.3, 0.8), Color(0.5, 0.46, 0.38),
			Vector3(-1.8 + i * 0.9, 0.1, 0)))
	root.scale = Vector3(1, 0.01, 1)
	var tw := root.create_tween()
	tw.tween_property(root, "scale:y", 1.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	Vfx.sparks(get_parent(), at + Vector3.UP * 0.5, Color(0.8, 0.7, 0.5), 12, 6.0, 0.12, 0.5)
	Vfx.ring(get_parent(), at, 3.4, Color(0.85, 0.72, 0.45), 0.4)
	# The wall crumbles after a while.
	var life := body.create_tween()
	life.tween_interval(8.0)
	life.tween_callback(body.queue_free)


func _cast_outburst() -> void:
	var cost := maxf(fury, 25.0)
	if fury < 25.0:
		Events.toast.emit("Not angry enough.")
		return
	fury = 0.0
	Events.fury_changed.emit(fury, MAX_FURY)
	var radius := 5.5 + cost * 0.035
	var dmg := 26.0 + cost * 1.15
	var at := global_position + Vector3.UP * 0.6
	if not Vfx.miracle("outburst", global_position, 1.0 + cost / 100.0):
		Vfx.shockwave(get_parent(), global_position, radius, Color(1.0, 0.55, 0.25), 0.55)
		Vfx.ring(get_parent(), global_position, radius, Color(1.0, 0.8, 0.4), 0.45)
	Game.shake(0.9)
	Game.hit_stop(0.05)
	Audio.play("explosion", global_position, 0.0)
	if camera_rig != null:
		camera_rig.fov_punch(4.0)
	_damage_area(at, radius, dmg, 0.0)
	Events.toast.emit("OUTBURST")


func _damage_area(at: Vector3, radius: float, dmg: float, launch: float) -> void:
	# Wide Miracles tear a real bowl into the Terrain3D surface.
	if radius >= 4.0:
		var ground := get_tree().get_first_node_in_group("ground_damage")
		if ground != null and ground.has_method("crater"):
			ground.call("crater", at, minf(radius * 0.85, 6.5), clampf(radius * 0.11, 0.6, 1.25))
	for node in get_tree().get_nodes_in_group("damageable"):
		if not is_instance_valid(node):
			continue
		var target := node as Node3D
		var to := target.global_position - at
		to.y = 0.0
		var hit_r := 0.8
		if "hit_radius" in target:
			hit_r = float(target.get("hit_radius"))
		if to.length() > radius + hit_r:
			continue
		if target.has_method("take_hit"):
			target.call("take_hit", dmg, global_position, true, launch)


# --- interaction ----------------------------------------------------------

func _update_interaction() -> void:
	var best: Node = null
	var best_d := 3.2
	for node in get_tree().get_nodes_in_group("interactable"):
		if not is_instance_valid(node):
			continue
		var n3 := node as Node3D
		if n3 == null:
			continue
		var d := n3.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = node
	if best != _prompt_owner:
		_prompt_owner = best
		if best != null and best.has_method("prompt"):
			var text := String(best.call("prompt"))
			_last_prompt = text
			Events.prompt_changed.emit("[F] " + text)
		else:
			_last_prompt = ""
			Events.prompt_changed.emit("")
	if best != null and Input.is_action_just_pressed("interact") and best.has_method("interact"):
		best.call("interact", self)


func teleport(to: Vector3) -> void:
	global_position = to
	velocity = Vector3.ZERO
	respawn_point = to
	Game.state["position"] = [to.x, to.y, to.z]


func restore_from_save() -> void:
	health = clampf(float(Game.state.get("health", MAX_HEALTH)), 1.0, MAX_HEALTH)
	heals = int(Game.state.get("heals", 3))
	Events.health_changed.emit(health, MAX_HEALTH)
	Events.fury_changed.emit(fury, MAX_FURY)
