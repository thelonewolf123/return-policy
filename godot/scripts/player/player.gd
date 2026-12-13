class_name Player
extends CharacterBody3D
## Kai, the summoned magician. Movement, staff spellcasting, Mana, Fury and
## Ascension.
##
## Controls (magician scheme):
## - 1-4 only SELECT the active Miracle slot (HUD highlights it).
## - Left click casts the selected Miracle. While it is recovering or Mana is
##   short, left click falls back to the staff spell combo (three strikes that
##   each throw seeking Arcane Bolts), so combat never stalls.
## - Right click (hold) channels Ruin Blast, released as a charged orb.
## - Black Sun is a charged Miracle: casting starts a 1.4 s channel; a dash
##   cancels it for free.
## Every spell leaves the staff tip (`staff_tip` socket, hand as fallback).
## Kai arrives overpowered on purpose: every Miracle is unlocked from the first
## second, Mana refills fast, and Fury charges Ascension.

const MOVE_SPEED := 5.6
const SPRINT_SPEED := 8.4
const GUARD_SPEED := 2.6
const ATTACK_SPEED := 3.0
const ACCEL_GROUND := 40.0
const ACCEL_AIR := 14.0
const FRICTION := 40.0
const GRAVITY := 30.0
const JUMP_VELOCITY := 9.2
const COYOTE := 0.12
const JUMP_BUFFER := 0.12
## Ground speeds the Walk / Run clips were authored for (anti foot-slide).
const WALK_CLIP_SPEED := 1.6
const RUN_CLIP_SPEED := 5.4
const RUN_THRESHOLD := 3.0

const MAX_HEALTH := 100.0
const MAX_FURY := 100.0
const MAX_MANA := 100.0
const MANA_REGEN := 30.0
# Phase Step: the dodge is a short-range blink that leaves a detonating rift.
const ROLL_TIME := 0.2
const ROLL_SPEED := 30.0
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

## Staff spell combo: clip lengths drive the timing; damage is in the bolts.
const LIGHT_CLIPS := ["Attack_Light_1", "Attack_Light_2", "Attack_Light_3"]
const LIGHT_TIME := [0.43, 0.40, 0.50]
const LIGHT_STRIKE := 0.42
## A mage is no swordsman: point-blank staff knocks only.
const KNOCK_DAMAGE := 6.0
const KNOCK_RANGE := 1.5
const KNOCK_ARC := 100.0
const SLAM_DAMAGE := 14.0
const SLAM_RADIUS := 2.4
const HEAVY_TIME := 0.9
const ATTACK_BUFFER := 0.22
const SUN_CHARGE_TIME := 1.4


var camera_rig: CameraRig = null
var ground_anchor: Node = null
var hand_r_socket: BoneAttachment3D = null
var staff_tip: Node3D = null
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
var _attack_buffer := 0.0

var cooldowns := {"thunderclap": 0.0, "stonefall": 0.0, "black_sun": 0.0, "meteor": 0.0, "outburst": 0.0}
## The Miracle slot (0-3) left click casts. Keys 1-4 change it.
var selected_slot := 0

var charging := false
var charge := 0.0
var sun_charging := false
var sun_charge := 0.0
var _sun_slot := 2
var _charge_orb: MeshInstance3D = null
var _sun_orb: Node3D = null
var _ward: MeshInstance3D = null
var _aura: OmniLight3D = null
var _staff_light: OmniLight3D = null
var _rune: RuneCircle = null
var _trail: RibbonTrail = null
var _trail_time := 0.0
var _aura_tick := 0.0
var _phase_hits := []
var _anim_lock := 0.0
var _stuck_time := 0.0
var _prev_yaw := 0.0
var _sunlight: DirectionalLight3D = null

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
	shape.radius = 0.36
	shape.height = 1.8
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	col.position = Vector3(0, 0.9, 0)
	add_child(col)
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(52.0)
	floor_stop_on_slope = true
	floor_block_on_wall = false
	safe_margin = 0.02


func _build_model() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	_anim = AnimatedModel.new()
	_anim.name = "Rig"
	model.add_child(_anim)
	# Realistic PBR look: no toon ramp or ink outline on the hero.
	_anim.setup("res://assets/models/characters/kai.glb", 1.80, {}, false, PI)
	hand_r_socket = _anim.socket("hand_R")
	_anim.socket("hand_L")
	_anim.socket("hips")
	var tip: Node = null
	if _anim.instance != null:
		var skel := ModelKit.find_skeleton(_anim.instance)
		if skel != null and skel.find_bone("staff_tip") >= 0:
			tip = _anim.socket("staff_tip")
	staff_tip = tip as Node3D if tip != null else hand_r_socket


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
	# Staff-tip glow, flared by every cast.
	_staff_light = OmniLight3D.new()
	_staff_light.light_color = MiracleDefs.ARCANE
	_staff_light.light_energy = 0.0
	_staff_light.omni_range = 4.5
	_staff_light.shadow_enabled = false
	if staff_tip != null:
		staff_tip.add_child(_staff_light)
	else:
		_staff_light.position = Vector3(0.3, 1.5, -0.4)
		add_child(_staff_light)
	# Runic circle under the feet while channelling.
	_rune = RuneCircle.new()
	_rune.radius = 1.4
	_rune.position = Vector3(0, 0.05, 0)
	add_child(_rune)
	# Glowing ribbon from the staff tip during attacks and casts.
	_trail = RibbonTrail.new()
	_trail.target = staff_tip if staff_tip != null else self
	_trail.color = MiracleDefs.ARCANE
	_trail.width = 0.13
	_trail.length = 0.24
	_trail.emitting = false
	add_child(_trail)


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
		_animate(delta)
		return

	var wish := _wish_dir()
	var speed := MOVE_SPEED
	if rolling > 0.0:
		velocity.x = roll_dir.x * ROLL_SPEED
		velocity.z = roll_dir.z * ROLL_SPEED
	elif guarding or charging or sun_charging:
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
	_check_stuck(wish, delta)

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
	_anim_lock = maxf(0.0, _anim_lock - delta)
	_attack_buffer = maxf(0.0, _attack_buffer - delta)
	_coyote = maxf(0.0, _coyote - delta) if not is_on_floor() else COYOTE
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER
	if Input.is_action_just_pressed("dash") and not input_locked:
		_try_roll()
	if Input.is_action_just_pressed("guard") and not input_locked:
		parry_window = PARRY_WINDOW
		parry_cool = PARRY_COOLDOWN
	guarding = Inputs.pressed("guard") and attacking == 0 and rolling <= 0.0 and not charging \
		and not sun_charging and not dead
	if _ward != null:
		_ward.visible = guarding and mana > 0.0
	if rolling > 0.0:
		rolling = maxf(0.0, rolling - delta)
	_tick_mana(delta)
	_tick_ascension(delta)
	if input_locked or dead:
		_cancel_charge()
		cancel_sun_charge()
	else:
		if Input.is_action_just_pressed("lock_on"):
			_toggle_lock()
		for i in 4:
			if Input.is_action_just_pressed("miracle_%d" % (i + 1)):
				select_slot(i)
		if Input.is_action_just_pressed("attack"):
			_attack_buffer = ATTACK_BUFFER
		if _attack_buffer > 0.0 and attacking == 0 and not guarding and not charging and not sun_charging \
				and rolling <= 0.0:
			_attack_buffer = 0.0
			primary_attack()
		if Input.is_action_just_pressed("heavy") and attacking == 0 and not guarding and not charging \
				and not sun_charging:
			_start_heavy()
		if charging:
			_tick_charge(delta)
		if Input.is_action_just_pressed("heal"):
			_try_heal()
		if Input.is_action_just_pressed("ascend"):
			try_ascend()
	if sun_charging:
		_tick_sun_charge(delta)
	var cd_rate := 4.0 if ascension > 0.0 else 1.0
	for id in cooldowns:
		cooldowns[id] = maxf(0.0, float(cooldowns[id]) - delta * cd_rate)
	if attacking > 0:
		attack_time -= delta
		if attack_time <= 0.0:
			attacking = 0
			attack_hit_pending = false
	_tick_spell_fx(delta)
	if dead:
		_death_timer -= delta
		if _death_timer <= 0.0:
			_respawn()


func _tick_spell_fx(delta: float) -> void:
	_trail_time = maxf(0.0, _trail_time - delta)
	if _trail != null:
		_trail.emitting = _trail_time > 0.0 or attacking > 0 or charging or sun_charging
	if _rune != null:
		_rune.target_strength = 1.0 if (charging or sun_charging) else 0.0
		_rune.set_color(Color(0.45, 0.3, 1.0) if sun_charging else MiracleDefs.ARCANE)
	if _staff_light != null:
		var want := 0.6
		if charging:
			want = 1.5 + charge * 2.0
		elif sun_charging:
			want = 0.4
		_staff_light.light_energy = move_toward(_staff_light.light_energy, want, delta * 12.0)


## A flare of staff light and the ribbon trail for a moment.
func _flourish(seconds: float = 0.4, flare: float = 4.0) -> void:
	_trail_time = maxf(_trail_time, seconds)
	if _staff_light != null:
		_staff_light.light_energy = maxf(_staff_light.light_energy, flare)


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
	if wish.length() < 0.05:
		accel = FRICTION if is_on_floor() else ACCEL_AIR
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


## Physical unsticking: if Kai wants to move but has not moved for a moment
## while grounded (caught on a rock, fence post, tree collider or crater lip),
## try a small step up / sideways nudge that is verified with test_move.
func _check_stuck(wish: Vector3, delta: float) -> void:
	var real := get_real_velocity()
	var hv := Vector2(real.x, real.z).length()
	if wish.length() > 0.3 and is_on_floor() and rolling <= 0.0 and hv < 0.35:
		_stuck_time += delta
	else:
		_stuck_time = 0.0
		return
	if _stuck_time < 0.3:
		return
	_stuck_time = 0.0
	var dir := Vector3(wish.x, 0.0, wish.z).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	for off in [Vector3.UP * 0.45 + dir * 0.25, Vector3.UP * 0.45 + side * 0.35,
			Vector3.UP * 0.45 - side * 0.35, Vector3.UP * 0.8 + dir * 0.25]:
		var xf := global_transform.translated(off)
		if test_move(global_transform, off):
			continue
		if not test_move(xf, dir * 0.3):
			global_position += off
			velocity.y = 0.0
			return


func _try_roll() -> void:
	if roll_cool > 0.0 or rolling > 0.0 or dead or not is_on_floor():
		return
	# Phase Step cancels a cast, so the staff combo can weave. It also cancels
	# a Black Sun channel for free.
	attacking = 0
	attack_hit_pending = false
	cancel_sun_charge()
	var wish := _wish_dir()
	roll_dir = wish.normalized() if wish.length() > 0.1 else -global_transform.basis.z
	rolling = ROLL_TIME
	roll_cool = ROLL_COOLDOWN
	invuln = ROLL_IFRAMES
	_phase_hits.clear()
	_cancel_charge()
	Audio.play("dodge", global_position)
	_anim.play_once("DodgeRoll", "Idle", 0.08, 1.35)
	_anim_lock = ROLL_TIME + 0.06
	_flourish(0.3, 2.0)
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
	if (attacking > 0 or charging or sun_charging) and lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)
	elif lock_target != null and is_instance_valid(lock_target) and wish.length() < 0.1:
		MeshKit.look_at_flat(self, lock_target.global_position)
	elif wish.length() > 0.1:
		var want := atan2(-wish.x, -wish.z)
		rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-14.0 * delta))
	_lean(delta)
	_animate(delta)


## Slight body lean into turns and forward into speed.
func _lean(delta: float) -> void:
	if model == null or dead:
		return
	var yaw_rate := angle_difference(_prev_yaw, rotation.y) / maxf(delta, 0.0001)
	_prev_yaw = rotation.y
	var sp := Vector2(velocity.x, velocity.z).length()
	var k := clampf(sp / SPRINT_SPEED, 0.0, 1.0)
	var roll := clampf(yaw_rate * 0.05 * k, -0.2, 0.2) if rolling <= 0.0 else 0.0
	var pitch := -0.07 * k if is_on_floor() and rolling <= 0.0 else 0.0
	var t := 1.0 - exp(-8.0 * delta)
	model.rotation.z = lerpf(model.rotation.z, roll, t)
	model.rotation.x = lerpf(model.rotation.x, pitch, t)


## Always ends in locomotion: one-shots hold the body only for `_anim_lock`,
## after which Walk/Run/Idle take over with a blend (AnimatedModel's watchdog
## covers anything that ends early). Walk/Run rates follow real ground speed.
func _animate(_delta: float) -> void:
	if _anim == null or dead:
		return
	if rolling > 0.0:
		return
	if charging or sun_charging:
		_anim.play(["Channel", "Cast"], 0.2)
		return
	if _anim_lock > 0.0:
		return
	if guarding:
		_anim.play(["Guard"], 0.12)
		return
	var real := get_real_velocity()
	var sp := Vector2(real.x, real.z).length()
	if not is_on_floor() and sp < 0.5:
		_anim.play(["Idle"], 0.25)
		_anim.set_speed(1.0)
	elif sp > RUN_THRESHOLD:
		_anim.play(["Run"], 0.2)
		_anim.set_speed(clampf(sp / RUN_CLIP_SPEED, 0.75, 1.6))
	elif sp > 0.35:
		_anim.play(["Walk"], 0.22)
		_anim.set_speed(clampf(sp / WALK_CLIP_SPEED, 0.75, 1.6))
	else:
		_anim.play(["Idle"], 0.25)
		_anim.set_speed(1.0)


# --- selection and casting ---------------------------------------------------

func selected_id() -> String:
	var loadout: Array = Game.state.get("loadout", ["", "", "", ""])
	return String(loadout[selected_slot]) if selected_slot < loadout.size() else ""


func select_slot(slot: int) -> void:
	if slot < 0 or slot > 3:
		return
	var loadout: Array = Game.state.get("loadout", ["", "", "", ""])
	var id := String(loadout[slot]) if slot < loadout.size() else ""
	var changed := slot != selected_slot
	selected_slot = slot
	Events.miracle_selected.emit(slot)
	if id == "":
		Events.toast.emit("Slot %d is empty — staff spells only." % (slot + 1))
	else:
		var data: Dictionary = MiracleDefs.get_def(id)
		Events.toast.emit("%s ready · LMB to cast" % String(data.get("name", id)).to_upper())
	if changed:
		Audio.play("select", Vector3.INF, 0.04)
		_flourish(0.2, 2.0)


## Can the selected Miracle be cast right now (owned, off cooldown, Mana)?
func can_cast(id: String) -> bool:
	if id == "" or not Game.has_miracle(id) or dead:
		return false
	if float(cooldowns.get(id, 0.0)) > 0.0:
		return false
	var cost := float(MiracleDefs.get_def(id).get("cost", 0.0))
	return ascension > 0.0 or mana >= cost


## Left click: the selected Miracle, else the staff spell combo.
func primary_attack() -> void:
	if dead or input_locked:
		return
	if can_cast(selected_id()):
		cast_miracle(selected_slot)
	else:
		_start_light()


# --- attacks --------------------------------------------------------------

func _start_light() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_light > 0.85:
		combo = 0
	else:
		combo = (combo + 1) % 3
	last_light = now
	var clip: String = LIGHT_CLIPS[combo]
	attacking = 1
	attack_total = _anim.clip_length(clip, float(LIGHT_TIME[combo])) if _anim != null else float(LIGHT_TIME[combo])
	attack_time = attack_total
	attack_hit_pending = true
	_hit_this_swing.clear()
	Audio.play("staff_whoosh", global_position, 0.1)
	_anim.play_once(clip, "Idle", 0.08)
	_anim_lock = attack_total * 0.88
	_flourish(attack_total, 2.5)
	if lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)
	elif camera_rig != null and _soft_target(30.0) == null:
		var f := camera_rig.forward_flat()
		rotation.y = atan2(-f.x, -f.z)


## RMB is Ruin Blast: hold to channel an orb at the staff tip, release to
## throw it. With too little Mana Kai falls back to a staff slam.
func _start_heavy() -> void:
	if mana >= MiracleDefs.BLAST_MANA or ascension > 0.0:
		charging = true
		charge = 0.0
		_charge_orb = MeshKit.sphere(0.16, MiracleDefs.ARCANE, Vector3.ZERO, 10, 4.0)
		var hand: Node3D = staff_tip if staff_tip != null else self
		hand.add_child(_charge_orb)
		if hand == self:
			_charge_orb.position = Vector3(0.4, 1.4, -0.5)
		Audio.play("charge", global_position, 0.02)
		return
	_start_heavy_slam()


func _tick_charge(delta: float) -> void:
	charge += delta
	var t := clampf(charge / MiracleDefs.BLAST_CHARGE_TIME, 0.0, 1.0)
	if _charge_orb != null and is_instance_valid(_charge_orb):
		_charge_orb.scale = Vector3.ONE * (1.0 + t * 2.4 + sin(charge * 30.0) * 0.08 * t)
	_face_cast_direction()
	if fmod(charge, 0.12) < delta:
		# Motes drawn into the orb.
		var at := _spell_origin()
		Vfx.sparks(get_parent(), at + Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)),
			MiracleDefs.ARCANE, 4, 2.5, 0.05, 0.25)
	if t >= 1.0 and fmod(charge, 0.25) < delta:
		Vfx.sparks(get_parent(), _spell_origin(), MiracleDefs.ARCANE, 6, 3.0, 0.07, 0.25)
	if not Inputs.pressed("heavy") or charge > MiracleDefs.BLAST_CHARGE_TIME + 0.6:
		release_blast()


func _face_cast_direction() -> void:
	if lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)
	elif camera_rig != null:
		var f := camera_rig.forward_flat()
		rotation.y = lerp_angle(rotation.y, atan2(-f.x, -f.z), 0.35)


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
	var origin := _spell_origin()
	orb.setup(origin, _cast_dir(origin), 26.0, dmg, MiracleDefs.ARCANE, self)
	get_parent().add_child(orb)
	attacking = 2
	attack_total = 0.36
	attack_time = attack_total
	attack_hit_pending = false
	_anim.play_once(["Miracle_Release", "Cast"], "Idle", 0.1)
	_anim_lock = 0.42
	_flourish(0.5, 6.0)
	Vfx.flash(origin, MiracleDefs.ARCANE, 4.0 + t * 4.0, 8.0, 0.25)
	Audio.play("cast_big" if t > 0.6 else "cast", global_position, 0.06)
	Game.shake(0.25 + t * 0.4)
	if camera_rig != null:
		camera_rig.fov_punch(2.0 + t * 3.0)


func _cancel_charge() -> void:
	charging = false
	if _charge_orb != null and is_instance_valid(_charge_orb):
		_charge_orb.queue_free()
	_charge_orb = null


func _start_heavy_slam() -> void:
	attacking = 2
	attack_total = _anim.clip_length("Heavy", HEAVY_TIME) if _anim != null else HEAVY_TIME
	attack_time = attack_total
	attack_hit_pending = true
	_hit_this_swing.clear()
	Audio.play("staff_whoosh", global_position, 0.02)
	_anim.play_once("Heavy", "Idle", 0.1)
	_anim_lock = attack_total * 0.85
	_flourish(attack_total, 3.0)
	if lock_target != null and is_instance_valid(lock_target):
		MeshKit.look_at_flat(self, lock_target.global_position)


func _check_attacks() -> void:
	if not attack_hit_pending or attacking == 0:
		return
	var p := 1.0 - attack_time / maxf(attack_total, 0.001)
	var strike_at := LIGHT_STRIKE if attacking == 1 else 0.55
	if p < strike_at:
		return
	attack_hit_pending = false
	if attacking == 1:
		_staff_knock(KNOCK_DAMAGE * power_mult())
		var fired := fire_bolts(3 if combo == 2 or ascension > 0.0 else 1)
		if fired > 0:
			Audio.play("cast", global_position, 0.1)
			Vfx.flash(_spell_origin(), MiracleDefs.ARCANE, 3.0, 6.0, 0.18)
			_flourish(0.25, 4.0)
			if camera_rig != null:
				camera_rig.fov_punch(0.8 + 0.6 * combo)
	else:
		# Mana-dry RMB: the staff butt slams the ground in a small arcane ring.
		var at := global_position - global_transform.basis.z * 1.0
		SpellHit.area(get_tree(), at, SLAM_RADIUS, SLAM_DAMAGE * power_mult(), global_position, 1.0, 1, self, false)
		Vfx.shockwave(get_parent(), at, SLAM_RADIUS, MiracleDefs.ARCANE, 0.35)
		Audio.play("stone", at, 0.1)
		Game.shake(0.4)
		Game.hit_stop(0.05)


func _spell_origin() -> Vector3:
	if staff_tip != null and is_instance_valid(staff_tip) and staff_tip.is_inside_tree():
		return staff_tip.global_position
	return global_position + Vector3.UP * 1.3 - global_transform.basis.z * 0.5


## Staff spell combo: every strike throws Arcane Bolts from the staff tip that
## seek the locked (or nearest in-front) enemy and stack Arcane Marks.
func fire_bolts(count: int) -> int:
	if ascension <= 0.0 and not spend_mana(MiracleDefs.BOLT_MANA):
		return 0
	var origin := _spell_origin()
	var dir := _cast_dir(origin)
	var target := _soft_target(30.0)
	for i in count:
		var spread := 0.0 if count == 1 else deg_to_rad(-12.0 + 24.0 * float(i) / float(count - 1))
		var bolt := ArcaneBolt.new()
		bolt.homing = 6.0
		bolt.homing_target = target
		bolt.pierce = 2 if ascension > 0.0 else 0
		bolt.setup(origin, dir.rotated(Vector3.UP, spread),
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


## Point-blank staff knock: tiny damage and a shove, no blade arc.
func _staff_knock(dmg: float) -> void:
	var origin := global_position + Vector3.UP * 1.0
	var forward := -global_transform.basis.z
	for node in get_tree().get_nodes_in_group("damageable"):
		if not is_instance_valid(node) or node == self or _hit_this_swing.has(node):
			continue
		var target := node as Node3D
		if target == null or not SpellHit.is_alive(target):
			continue
		var to := target.global_position - origin
		to.y = 0.0
		if to.length() > KNOCK_RANGE + SpellHit.hit_radius_of(target):
			continue
		if to.length() > 0.01 and rad_to_deg(forward.angle_to(to.normalized())) > KNOCK_ARC * 0.5:
			continue
		_hit_this_swing.append(node)
		if target.has_method("take_hit"):
			target.call("take_hit", dmg, global_position, false)
		add_fury(1.0)
		Game.shake(0.15)
		Game.hit_stop(0.03)
		Audio.play("hit", target.global_position, 0.12)
		Vfx.sparks(get_parent(), target.global_position + Vector3.UP * 1.0, MiracleDefs.ARCANE, 8, 5.0, 0.07, 0.35)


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
	if not charging and not sun_charging and attacking == 0:
		_anim.play_once("HitReact", "Idle", 0.06)
		_anim_lock = 0.28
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
	_anim.play_once("Parry", "Idle", 0.05)
	_anim_lock = 0.3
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
	_anim_lock = 0.75
	Vfx.heal(get_parent(), global_position, Color(0.55, 1.0, 0.75))


func _die() -> void:
	dead = true
	health = 0.0
	_cancel_charge()
	cancel_sun_charge()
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
	_anim_lock = 0.0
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

## Direct API (keys, left click and tests). Casts the Miracle in `slot`; for
## Black Sun this starts its 1.4 s channel and the cost is paid on release.
func cast_miracle(slot: int) -> bool:
	var loadout: Array = Game.state.get("loadout", ["", "", "", ""])
	var id := String(loadout[slot]) if slot < loadout.size() else ""
	if id == "" or not Game.has_miracle(id):
		Events.toast.emit("No Miracle in that slot.")
		return false
	if dead or input_locked or sun_charging:
		return false
	if float(cooldowns.get(id, 0.0)) > 0.0:
		Events.toast.emit("Still recovering.")
		return false
	var data: Dictionary = MiracleDefs.get_def(id)
	var cost := float(data.get("cost", 0.0))
	if id == "black_sun":
		if cost > 0.0 and ascension <= 0.0 and mana < cost:
			Events.toast.emit("Not enough Mana.")
			return false
		_begin_sun_charge(slot)
		return true
	if cost > 0.0 and not spend_mana(cost):
		Events.toast.emit("Not enough Mana.")
		return false
	_cancel_charge()
	cooldowns[id] = float(data.get("cd", 4.0))
	Events.miracle_cast.emit(id)
	_cast_motion(data.get("color", MiracleDefs.ARCANE))
	var dmg := miracle_damage(id)
	match id:
		"thunderclap":
			_cast_thunderclap(dmg)
		"stonefall":
			_cast_stonefall(dmg)
		"meteor":
			_cast_meteor(dmg)
		_:
			pass
	return true


## Release animation, staff flare, light, sound and a small camera punch.
func _cast_motion(color: Color) -> void:
	attacking = 2
	attack_total = 0.45
	attack_time = attack_total
	attack_hit_pending = false
	_face_cast_direction()
	_anim.play_once(["Miracle_Release", "Cast"], "Idle", 0.1)
	_anim_lock = 0.5
	_flourish(0.55, 7.0)
	if _trail != null:
		_trail.color = MiracleDefs.ARCANE.lerp(color, 0.6)
	Vfx.flash(_spell_origin(), color, 5.0, 9.0, 0.3)
	Vfx.sparks(get_parent(), _spell_origin(), color, 10, 4.0, 0.06, 0.3)
	Audio.play("cast", global_position, 0.05)
	if camera_rig != null:
		camera_rig.fov_punch(1.5)


func _begin_sun_charge(slot: int) -> void:
	_cancel_charge()
	attacking = 0
	sun_charging = true
	sun_charge = 0.0
	_sun_slot = slot
	_sun_orb = Node3D.new()
	var core := MeshKit.sphere(0.2, Color(0, 0, 0), Vector3.ZERO, 12, 0.0)
	core.material_override = MeshKit.mat(Color(0, 0, 0), 0.0, 1.0, true)
	_sun_orb.add_child(core)
	var rim := MeshKit.sphere(0.27, Color(0.5, 0.35, 1.0), Vector3.ZERO, 12, 4.0)
	rim.material_override = MeshKit.mat(Color(0.5, 0.35, 1.0), 4.0, 0.35, true)
	_sun_orb.add_child(rim)
	var holder: Node3D = staff_tip if staff_tip != null else self
	holder.add_child(_sun_orb)
	if holder == self:
		_sun_orb.position = Vector3(0.3, 1.6, -0.4)
	_sun_orb.scale = Vector3.ONE * 0.3
	if _sunlight == null:
		for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
			_sunlight = l as DirectionalLight3D
			break
	if _sunlight != null and not _sunlight.has_meta("_bs_energy"):
		_sunlight.set_meta("_bs_energy", _sunlight.light_energy)
	Audio.play("charge", global_position, 0.0)
	Events.toast.emit("BLACK SUN — channelling (dash to cancel)")


## 0..1 progress of the Black Sun channel (HUD).
func sun_charge_ratio() -> float:
	return clampf(sun_charge / SUN_CHARGE_TIME, 0.0, 1.0) if sun_charging else 0.0


func _tick_sun_charge(delta: float) -> void:
	sun_charge += delta
	var t := sun_charge_ratio()
	if _sun_orb != null and is_instance_valid(_sun_orb):
		_sun_orb.scale = Vector3.ONE * (0.3 + t * 2.6 + sin(sun_charge * 24.0) * 0.06)
	if _sunlight != null and is_instance_valid(_sunlight) and _sunlight.has_meta("_bs_energy"):
		_sunlight.light_energy = float(_sunlight.get_meta("_bs_energy")) * lerpf(1.0, 0.7, t)
	if not input_locked:
		_face_cast_direction()
	if fmod(sun_charge, 0.08) < delta:
		# Light and dust drawn into the orb from all around.
		var at := _spell_origin()
		var a := randf() * TAU
		var from := at + Vector3(cos(a) * 2.5, randf_range(-1.2, 1.0), sin(a) * 2.5)
		Vfx.sparks(get_parent(), from, Color(0.55, 0.4, 1.0), 3, 2.0, 0.05, 0.3)
	if fmod(sun_charge, 0.35) < delta:
		Game.shake(0.12 + 0.2 * t)
	if sun_charge >= SUN_CHARGE_TIME:
		_release_sun()


## Dash (or death, or a lock) cancels the channel at no cost.
func cancel_sun_charge() -> void:
	if not sun_charging:
		return
	sun_charging = false
	sun_charge = 0.0
	if _sun_orb != null and is_instance_valid(_sun_orb):
		_sun_orb.queue_free()
	_sun_orb = null
	if _sunlight != null and is_instance_valid(_sunlight) and _sunlight.has_meta("_bs_energy") \
			and get_tree().get_nodes_in_group("black_sun").is_empty():
		_sunlight.light_energy = float(_sunlight.get_meta("_bs_energy"))
		_sunlight.remove_meta("_bs_energy")


func _release_sun() -> void:
	var data: Dictionary = MiracleDefs.get_def("black_sun")
	var cost := float(data.get("cost", 0.0))
	sun_charging = false
	if _sun_orb != null and is_instance_valid(_sun_orb):
		_sun_orb.queue_free()
	_sun_orb = null
	if not spend_mana(cost):
		Events.toast.emit("Not enough Mana.")
		cancel_sun_charge()
		return
	cooldowns["black_sun"] = float(data.get("cd", 18.0))
	Events.miracle_cast.emit("black_sun")
	_cast_motion(data.get("color", MiracleDefs.ARCANE))
	_cast_black_sun(miracle_damage("black_sun"))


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
	var at := _aim_point(18.0)
	at.y = _ground_height_at(at)
	var sun := BlackSun.new()
	sun.setup(at, dmg, MiracleDefs.get_def("black_sun")["color"], self)
	get_parent().add_child(sun)
	Game.shake(0.8)
	Game.hit_stop(0.05)
	if camera_rig != null:
		camera_rig.fov_punch(5.0)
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
	_anim.play_once(["Miracle_Release", "Cast"], "Idle", 0.1)
	_anim_lock = 0.5
	_flourish(0.6, 8.0)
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
