class_name Player
extends CharacterBody3D
## Kai, magic fighter. Movement, spellblade combat, Mana, Fury and Ascension.
##
## Kai arrives overpowered on purpose: every Miracle is unlocked from the first
## second, Mana refills fast, and Fury charges Ascension instead of gating
## spells. Enemies stay dangerous through numbers, armour and the boss's tempo.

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
const MAX_MANA := 100.0
const MANA_REGEN := 30.0
# Phase Step: the dodge is a short-range blink that leaves a detonating rift.
const ROLL_TIME := 0.2
const ROLL_SPEED := 32.0
const ROLL_COOLDOWN := 0.45
const ROLL_IFRAMES := 0.32
const PHASE_DAMAGE := 35.0
const RIFT_DAMAGE := 45.0
const RIFT_RADIUS := 3.0
const PARRY_WINDOW := 0.3
const PARRY_COOLDOWN := 0.45
# Arcane Ward: guarding with Mana is near-total protection and reflects shots.
const WARD_REDUCTION := 0.15
const WARD_MANA_PER_DAMAGE := 0.6
const REFLECT_MANA := 8.0
const NOVA_RADIUS := 4.5
const NOVA_DAMAGE := 55.0
const ASCENSION_TIME := 10.0
const ASCENSION_RADIUS := 9.0
const ASCENSION_DAMAGE := 130.0

const LIGHT_DAMAGE := [18.0, 18.0, 26.0]
const LIGHT_TIME := [0.24, 0.24, 0.34]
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
var mana := MAX_MANA
var ascension := 0.0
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

var cooldowns := {"thunderclap": 0.0, "stonefall": 0.0, "black_sun": 0.0, "meteor": 0.0, "outburst": 0.0}

var charging := false
var charge := 0.0
var _charge_orb: MeshInstance3D = null
var _ward: MeshInstance3D = null
var _aura: OmniLight3D = null
var _aura_tick := 0.0
var _phase_hits := []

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
	_build_spell_fx()
	respawn_point = global_position
	health = float(Game.state.get("health", MAX_HEALTH))
	heals = int(Game.state.get("heals", 3))
	Events.health_changed.emit(health, MAX_HEALTH)
	Events.fury_changed.emit(fury, MAX_FURY)
	Events.mana_changed.emit(mana, MAX_MANA)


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


func _build_spell_fx() -> void:
	# Arcane Ward bubble, shown while guarding.
	_ward = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.15
	sm.height = 2.3
	sm.radial_segments = 16
	sm.rings = 8
	_ward.mesh = sm
	_ward.material_override = MeshKit.mat(MiracleDefs.ARCANE, 1.6, 0.22, true)
	_ward.position = Vector3(0, 0.95, 0)
	_ward.visible = false
	add_child(_ward)
	# Ascension aura.
	_aura = OmniLight3D.new()
	_aura.light_color = MiracleDefs.ARCANE
	_aura.light_energy = 0.0
	_aura.omni_range = 7.0
	_aura.position = Vector3(0, 1.2, 0)
	add_child(_aura)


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
	elif guarding or charging:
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
	_check_phase_step()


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
	if Input.is_action_just_pressed("dash") and not input_locked:
		_try_roll()
	if Input.is_action_just_pressed("guard") and not input_locked:
		parry_window = PARRY_WINDOW
		parry_cool = PARRY_COOLDOWN
	guarding = Inputs.pressed("guard") and attacking == 0 and rolling <= 0.0 and not charging and not dead
	if _ward != null:
		_ward.visible = guarding and mana > 0.0
	if rolling > 0.0:
		rolling = maxf(0.0, rolling - delta)
	_tick_mana(delta)
	_tick_ascension(delta)
	if input_locked or dead:
		_cancel_charge()
	else:
		if Input.is_action_just_pressed("lock_on"):
			_toggle_lock()
		if Input.is_action_just_pressed("attack") and attacking == 0 and not guarding and not charging:
			_start_light()
		if Input.is_action_just_pressed("heavy") and attacking == 0 and not guarding and not charging:
			_start_heavy()
		if charging:
			_tick_charge(delta)
		if Input.is_action_just_pressed("heal"):
			_try_heal()
		if Input.is_action_just_pressed("ascend"):
			try_ascend()
		for i in 4:
			if Input.is_action_just_pressed("miracle_%d" % (i + 1)):
				cast_miracle(i)
	var cd_rate := 4.0 if ascension > 0.0 else 1.0
	for id in cooldowns:
		cooldowns[id] = maxf(0.0, float(cooldowns[id]) - delta * cd_rate)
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
	if roll_cool > 0.0 or rolling > 0.0 or dead or not is_on_floor():
		return
	# Phase Step cancels a swing, so the spellblade combo can weave.
	attacking = 0
	attack_hit_pending = false
	var wish := _wish_dir()
	roll_dir = wish.normalized() if wish.length() > 0.1 else -global_transform.basis.z
	rolling = ROLL_TIME
	roll_cool = ROLL_COOLDOWN
	invuln = ROLL_IFRAMES
	_phase_hits.clear()
	_cancel_charge()
	Audio.play("dodge", global_position)
	_anim.play_once("DodgeRoll", "Idle")
	# The rift left behind detonates a moment later.
	var rift_at := global_position
	Vfx.ring(get_parent(), rift_at, 1.2, MiracleDefs.ARCANE, 0.35, 0.1)
	Vfx.sparks(get_parent(), rift_at + Vector3.UP * 0.9, MiracleDefs.ARCANE, 10, 4.0, 0.08, 0.3)
	var timer := get_tree().create_timer(0.35)
	timer.timeout.connect(_detonate_rift.bind(rift_at))


func _detonate_rift(at: Vector3) -> void:
	if not is_inside_tree():
		return
	SpellHit.area(get_tree(), at, RIFT_RADIUS, RIFT_DAMAGE * power_mult(), at, 1.5, 1, self, false)
	Vfx.shockwave(get_parent(), at, RIFT_RADIUS, MiracleDefs.ARCANE, 0.35)
	Audio.play("explosion", at, 0.2)


## Enemies Kai blinks through take a cut and a mark.
func _check_phase_step() -> void:
	if rolling <= 0.0:
		return
	for node in get_tree().get_nodes_in_group("damageable"):
		if _phase_hits.has(node) or not SpellHit.is_alive(node):
			continue
		var target := node as Node3D
		var to := target.global_position - global_position
		to.y = 0.0
		if to.length() > 1.4 + SpellHit.hit_radius_of(target):
			continue
		_phase_hits.append(node)
		target.call("take_hit", PHASE_DAMAGE * power_mult(), global_position, false, 0.0)
		SpellHit.mark(target, 1, self)
		Vfx.sparks(get_parent(), target.global_position + Vector3.UP * 1.0, MiracleDefs.ARCANE, 8, 6.0, 0.08, 0.3)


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
	if charging:
		_anim.play(["Cast"], 0.12)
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


## RMB is Ruin Blast: hold to charge an orb, release to throw it. With too
## little Mana Kai falls back to the plain heavy sword swing.
func _start_heavy() -> void:
	if mana >= MiracleDefs.BLAST_MANA or ascension > 0.0:
		charging = true
		charge = 0.0
		_charge_orb = MeshKit.sphere(0.22, MiracleDefs.ARCANE, Vector3.ZERO, 8, 4.0)
		var hand: Node3D = hand_r_socket if hand_r_socket != null else self
		hand.add_child(_charge_orb)
		if hand == self:
			_charge_orb.position = Vector3(0.4, 1.2, -0.5)
		Audio.play("ui", global_position, 0.02)
		return
	_start_heavy_swing()


func _tick_charge(delta: float) -> void:
	charge += delta
	var t := clampf(charge / MiracleDefs.BLAST_CHARGE_TIME, 0.0, 1.0)
	if _charge_orb != null and is_instance_valid(_charge_orb):
		_charge_orb.scale = Vector3.ONE * (1.0 + t * 2.2)
	if lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)
	elif camera_rig != null:
		var f := camera_rig.forward_flat()
		rotation.y = atan2(-f.x, -f.z)
	if t >= 1.0 and fmod(charge, 0.25) < delta:
		Vfx.sparks(get_parent(), global_position + Vector3.UP * 1.3, MiracleDefs.ARCANE, 6, 3.0, 0.07, 0.25)
	if not Inputs.pressed("heavy") or charge > MiracleDefs.BLAST_CHARGE_TIME + 0.6:
		release_blast()


func release_blast() -> void:
	if not charging:
		return
	var t := clampf(charge / MiracleDefs.BLAST_CHARGE_TIME, 0.0, 1.0)
	_cancel_charge()
	if not spend_mana(MiracleDefs.BLAST_MANA):
		return
	var dmg := lerpf(MiracleDefs.BLAST_MIN_DAMAGE, MiracleDefs.BLAST_MAX_DAMAGE, t) * power_mult()
	var orb := ArcaneBolt.new()
	orb.explode_radius = lerpf(2.8, 6.0, t)
	orb.launch = lerpf(1.0, 4.0, t)
	orb.marks = 2
	orb.size = lerpf(0.3, 0.6, t)
	orb.life = 1.1
	orb.homing = 2.5
	orb.homing_target = _soft_target(28.0)
	var origin := global_position + Vector3.UP * 1.3
	orb.setup(origin, _cast_dir(origin), 26.0, dmg, MiracleDefs.ARCANE, self)
	get_parent().add_child(orb)
	attacking = 2
	attack_total = 0.32
	attack_time = attack_total
	attack_hit_pending = false
	_anim.play_once("Cast", "Idle")
	Audio.play("thunder", global_position, 0.3)
	Game.shake(0.25 + t * 0.4)
	if camera_rig != null:
		camera_rig.fov_punch(2.0 + t * 3.0)


func _cancel_charge() -> void:
	charging = false
	if _charge_orb != null and is_instance_valid(_charge_orb):
		_charge_orb.queue_free()
	_charge_orb = null


func _start_heavy_swing() -> void:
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
	var dmg := (float(LIGHT_DAMAGE[combo]) if attacking == 1 else HEAVY_DAMAGE) * power_mult()
	var reach := LIGHT_RANGE if attacking == 1 else HEAVY_RANGE
	var arc := LIGHT_ARC if attacking == 1 else HEAVY_ARC
	_deal_damage(dmg, reach, arc, attacking == 2)
	if attacking == 1:
		fire_bolts(3 if combo == 2 or ascension > 0.0 else 1)


## Spellblade: every light swing also throws Arcane Bolts that seek the
## locked (or nearest in-front) enemy and stack Arcane Marks.
func fire_bolts(count: int) -> int:
	if ascension <= 0.0 and not spend_mana(MiracleDefs.BOLT_MANA):
		return 0
	var origin := global_position + Vector3.UP * 1.3
	var dir := _cast_dir(origin)
	var target := _soft_target(30.0)
	for i in count:
		var spread := 0.0 if count == 1 else deg_to_rad(-12.0 + 24.0 * float(i) / float(count - 1))
		var bolt := ArcaneBolt.new()
		bolt.homing = 6.0
		bolt.homing_target = target
		bolt.pierce = 2 if ascension > 0.0 else 0
		bolt.setup(origin - global_transform.basis.z * 0.6, dir.rotated(Vector3.UP, spread),
			MiracleDefs.BOLT_SPEED, MiracleDefs.BOLT_DAMAGE * power_mult(), MiracleDefs.ARCANE, self)
		get_parent().add_child(bolt)
	return count


## Locked target, else the best enemy roughly in front of Kai.
func _soft_target(max_dist: float) -> Node3D:
	if SpellHit.is_alive(lock_target):
		return lock_target
	var forward := -global_transform.basis.z
	var best: Node3D = null
	var best_score := -INF
	for node in get_tree().get_nodes_in_group("enemies"):
		if not SpellHit.is_alive(node):
			continue
		var target := node as Node3D
		var to := target.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		if dist > max_dist or dist < 0.01:
			continue
		var dot := forward.dot(to / dist)
		if dot < 0.55:
			continue
		var score := dot * 2.0 - dist / max_dist
		if score > best_score:
			best_score = score
			best = target
	return best


func _cast_dir(origin: Vector3) -> Vector3:
	var target := _soft_target(30.0)
	if target != null:
		var aim := target.global_position + Vector3.UP * clampf(SpellHit.hit_radius_of(target), 0.8, 2.6)
		return (aim - origin).normalized()
	var f := -global_transform.basis.z
	f.y = 0.0
	return f.normalized()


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
		SpellHit.mark(target, 2 if heavy else 1, self)
		add_fury(1.0)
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


func spend_mana(amount: float) -> bool:
	if ascension > 0.0:
		return true
	if mana < amount:
		return false
	mana -= amount
	Events.mana_changed.emit(mana, MAX_MANA)
	return true


func _tick_mana(delta: float) -> void:
	if dead or mana >= MAX_MANA:
		return
	mana = minf(MAX_MANA, mana + MANA_REGEN * delta)
	Events.mana_changed.emit(mana, MAX_MANA)


## Damage multiplier for everything Kai casts. Ascension is the big one.
func power_mult() -> float:
	return 1.5 if ascension > 0.0 else 1.0


# --- ascension ------------------------------------------------------------

## At full Fury, E opens Ascension: a huge shockwave, then ten seconds of
## free Mana, quartered cooldowns, piercing triple bolts and +50% damage.
func try_ascend() -> bool:
	if dead or ascension > 0.0:
		return false
	if fury < MAX_FURY:
		Events.toast.emit("Not angry enough. (Fury %d / %d)" % [int(fury), int(MAX_FURY)])
		return false
	ascension = ASCENSION_TIME
	mana = MAX_MANA
	Events.mana_changed.emit(mana, MAX_MANA)
	_cast_outburst()
	Events.ascension_changed.emit(true)
	return true


func _tick_ascension(delta: float) -> void:
	if ascension <= 0.0:
		return
	ascension = maxf(0.0, ascension - delta)
	fury = MAX_FURY * ascension / ASCENSION_TIME
	Events.fury_changed.emit(fury, MAX_FURY)
	if _aura != null:
		_aura.light_energy = 2.5 + sin(ascension * 9.0) * 0.6
	_aura_tick -= delta
	if _aura_tick <= 0.0:
		_aura_tick = 0.22
		Vfx.sparks(get_parent(), global_position + Vector3.UP * 0.4, MiracleDefs.ARCANE, 6, 3.0, 0.08, 0.45)
	if ascension <= 0.0:
		fury = 0.0
		if _aura != null:
			_aura.light_energy = 0.0
		Events.fury_changed.emit(fury, MAX_FURY)
		Events.ascension_changed.emit(false)
		Events.toast.emit("Ascension fades.")


## A perfect Ward (or a held Ward with Mana) turns an incoming shot around.
func try_reflect(_projectile: Node) -> bool:
	if dead:
		return false
	if parry_window > 0.0:
		add_fury(10.0)
		return true
	if guarding and spend_mana(REFLECT_MANA):
		add_fury(4.0)
		return true
	return false


func take_damage(amount: float, from: Vector3 = Vector3.ZERO) -> void:
	if dead or invuln > 0.0 or _spawn_invuln > 0.0:
		return
	if parry_window > 0.0:
		_parry(from)
		return
	var dmg := amount
	if guarding:
		var warded := amount * (1.0 - WARD_REDUCTION) * WARD_MANA_PER_DAMAGE
		if spend_mana(warded):
			dmg *= WARD_REDUCTION
		else:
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
	# Perfect Ward: an arcane nova throws everything nearby off its feet.
	SpellHit.area(get_tree(), global_position, NOVA_RADIUS, NOVA_DAMAGE * power_mult(), global_position, 2.0, 2, self, false)
	Vfx.shockwave(get_parent(), global_position, NOVA_RADIUS, MiracleDefs.ARCANE, 0.4)
	Events.toast.emit("Perfect Ward")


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
	_cancel_charge()
	if ascension > 0.0:
		ascension = 0.0
		Events.ascension_changed.emit(false)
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
	mana = MAX_MANA
	ascension = 0.0
	if _aura != null:
		_aura.light_energy = 0.0
	heals = 3
	invuln = 2.0
	_spawn_invuln = 2.0
	model.rotation = Vector3.ZERO
	model.position = Vector3.ZERO
	global_position = respawn_point
	velocity = Vector3.ZERO
	Events.health_changed.emit(health, MAX_HEALTH)
	Events.fury_changed.emit(fury, MAX_FURY)
	Events.mana_changed.emit(mana, MAX_MANA)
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
	if dead or input_locked:
		return
	if float(cooldowns.get(id, 0.0)) > 0.0:
		Events.toast.emit("Still recovering.")
		return
	var data: Dictionary = MiracleDefs.get_def(id)
	var cost := float(data.get("cost", 0.0))
	if cost > 0.0 and not spend_mana(cost):
		Events.toast.emit("Not enough Mana.")
		return
	_cancel_charge()
	cooldowns[id] = float(data.get("cd", 4.0))
	Events.miracle_cast.emit(id)
	Audio.play("ui")
	_anim.play_once("Cast", "Idle")
	var dmg := miracle_damage(id)
	match id:
		"thunderclap":
			_cast_thunderclap(dmg)
		"stonefall":
			_cast_stonefall(dmg)
		"black_sun":
			_cast_black_sun(dmg)
		"meteor":
			_cast_meteor(dmg)
		_:
			pass


func miracle_damage(id: String) -> float:
	var data: Dictionary = MiracleDefs.get_def(id)
	var dmg := float(data.get("damage", 0.0)) * power_mult()
	if Game.is_empowered(id):
		dmg *= MiracleDefs.EMPOWER_MULT
	return dmg


func _ground_height_at(pos: Vector3) -> float:
	if ground_anchor != null and ground_anchor.has_method("height_at"):
		return float(ground_anchor.call("height_at", pos.x, pos.z))
	return pos.y


func _aim_point(distance: float = 8.0) -> Vector3:
	var target := _soft_target(32.0)
	if target != null:
		var locked := target.global_position
		locked.y = _ground_height_at(locked) + 0.1
		return locked
	var dir := -global_transform.basis.z
	if camera_rig != null:
		dir = camera_rig.forward_flat()
	var p := global_position + dir * distance
	p.y = _ground_height_at(p) + 0.2
	return p


func _cast_thunderclap(dmg: float) -> void:
	var target := _aim_point(9.0)
	var color: Color = MiracleDefs.get_def("thunderclap")["color"]
	if not Vfx.miracle("thunderclap", target, 1.0):
		Vfx.pillar(get_parent(), target, color, 1.6, 18.0, 0.6)
	Game.shake(0.9)
	if camera_rig != null:
		camera_rig.fov_punch(-5.0)
	Audio.play("thunder", target, 0.0)
	_damage_area(target, 4.6, dmg, 1.0, 2)
	# Chain lightning: arcs to up to three more enemies near the strike.
	var chained := 0
	for node in get_tree().get_nodes_in_group("enemies"):
		if chained >= 3 or not SpellHit.is_alive(node):
			continue
		var e := node as Node3D
		var d := e.global_position.distance_to(target)
		if d <= 4.6 + SpellHit.hit_radius_of(e) or d > 12.0:
			continue
		chained += 1
		Vfx.bolt(get_parent(), target + Vector3.UP * 2.0, e.global_position + Vector3.UP * 1.0, color, 0.1, 0.3)
		e.call("take_hit", dmg * 0.4, target, false, 0.0)
		SpellHit.mark(e, 1, self)
	Events.toast.emit("THUNDERCLAP")


func _cast_stonefall(dmg: float) -> void:
	var dir := -global_transform.basis.z
	if camera_rig != null:
		dir = camera_rig.forward_flat()
	var at := global_position + dir * 5.2
	at.y = _ground_height_at(at)
	_spawn_wall(at, atan2(-dir.x, -dir.z))
	Vfx.miracle("stonefall", at + Vector3.UP * 0.4, 1.0)
	Game.shake(0.6)
	Audio.play("stone", at, 0.0)
	_damage_area(at, 3.4, dmg, 3.0, 1)
	Events.toast.emit("STONEFALL")


func _cast_black_sun(dmg: float) -> void:
	var at := _aim_point(10.0)
	var sun := BlackSun.new()
	sun.setup(at, dmg, MiracleDefs.get_def("black_sun")["color"], self)
	get_parent().add_child(sun)
	Game.shake(0.5)
	if camera_rig != null:
		camera_rig.fov_punch(3.0)
	Events.toast.emit("BLACK SUN")


func _cast_meteor(dmg: float) -> void:
	var at := _aim_point(12.0)
	var meteor := Meteor.new()
	meteor.setup(at, dmg, MiracleDefs.get_def("meteor")["color"], self)
	get_parent().add_child(meteor)
	Game.shake(0.3)
	Events.toast.emit("METEOR")


func _spawn_wall(at: Vector3, yaw: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.name = "StoneWall"
	body.collision_layer = 4
	body.collision_mask = 0
	body.position = at
	body.rotation.y = yaw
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


## Ascension's opening shockwave (the old Outburst, now free and enormous).
func _cast_outburst() -> void:
	var radius := ASCENSION_RADIUS
	var at := global_position + Vector3.UP * 0.6
	var color: Color = MiracleDefs.get_def("outburst")["color"]
	if not Vfx.miracle("outburst", global_position, 2.0):
		Vfx.shockwave(get_parent(), global_position, radius, MiracleDefs.ARCANE, 0.6)
		Vfx.ring(get_parent(), global_position, radius, color, 0.5)
		Vfx.pillar(get_parent(), global_position, MiracleDefs.ARCANE, 1.2, 14.0, 0.6)
	Game.shake(1.2)
	Game.hit_stop(0.08)
	Audio.play("explosion", global_position, 0.0)
	Audio.play("shrine", global_position, 0.0)
	if camera_rig != null:
		camera_rig.fov_punch(6.0)
	_anim.play_once("Cast", "Idle")
	_damage_area(at, radius, ASCENSION_DAMAGE, 3.0, 3)
	Events.toast.emit("ASCENSION")


func _damage_area(at: Vector3, radius: float, dmg: float, launch: float, marks: int = 1) -> void:
	SpellHit.area(get_tree(), at, radius, dmg, global_position, launch, marks, self)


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
	mana = MAX_MANA
	Events.health_changed.emit(health, MAX_HEALTH)
	Events.fury_changed.emit(fury, MAX_FURY)
	Events.mana_changed.emit(mana, MAX_MANA)
