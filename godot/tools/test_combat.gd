extends Node3D
## Headless checks for Kai's magic kit: Arcane Bolts, Marks and Rupture, Mana,
## Ruin Blast, the starting Miracles (Thunderclap, Black Sun, Meteor),
## reflected shots and Ascension. Uses a flat test floor, not Saint's Rest.
## Run: godot --headless res://tools/test_combat.tscn

var failures := 0
var player: Player


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS ", name)
	else:
		failures += 1
		print("T FAIL ", name, " ", detail)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _spawn_enemy(kind: String, at: Vector3) -> Node3D:
	var e = load("res://scripts/enemy/enemy.gd").new()
	e.configure(kind)
	add_child(e)
	e.global_position = at
	return e


func _clear_enemies() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		node.queue_free()
	await _frames(2)


func _ready() -> void:
	Game.save_path = "user://test_combat_save.json"
	Game.reset()
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)

	player = Player.new()
	add_child(player)
	player.global_position = Vector3(0, 0.2, 0)
	await _frames(20)

	# --- starting kit ----------------------------------------------------
	for id in MiracleDefs.STARTING_KIT:
		check("kit_owned_" + id, Game.has_miracle(id))
	check("kit_has_outburst", Game.has_miracle("outburst"))
	check("kit_loadout", Array(Game.state.get("loadout", [])) == MiracleDefs.STARTING_KIT)
	check("mana_full", is_equal_approx(player.mana, player.MAX_MANA))

	# --- arcane bolt hits and marks -----------------------------------------
	var imp := _spawn_enemy("imp", Vector3(0, 0.1, -8))
	await _frames(5)
	var hp0: float = imp.hp
	var mana0 := player.mana
	player.look_at(Vector3(0, player.global_position.y, -8), Vector3.UP)
	check("bolt_fired", player.fire_bolts(1) == 1)
	check("bolt_costs_mana", player.mana < mana0)
	await _frames(40)
	check("bolt_damages", imp.hp < hp0, "hp %f -> %f" % [hp0, imp.hp])
	check("bolt_marks", SpellHit.marks_on(imp) >= 1, "marks=%d" % SpellHit.marks_on(imp))

	# --- marks rupture -------------------------------------------------------
	var hp1: float = imp.hp
	SpellHit.mark(imp, MiracleDefs.MARKS_TO_RUPTURE, player)
	check("rupture_damages", imp.hp <= hp1 - MiracleDefs.RUPTURE_DAMAGE + 0.01 or imp.is_dead(),
		"hp %f -> %f" % [hp1, imp.hp])
	check("rupture_clears_marks", SpellHit.marks_on(imp) == 0 or imp.is_dead())
	await _clear_enemies()

	# --- mana runs out and regenerates ----------------------------------------
	player.mana = 2.0
	check("bolt_needs_mana", player.fire_bolts(1) == 0)
	await _frames(30)
	check("mana_regen", player.mana > 2.0, "mana=%f" % player.mana)

	# --- ruin blast ------------------------------------------------------------
	player.mana = player.MAX_MANA
	var knight := _spawn_enemy("knight", Vector3(0, 0.1, -7))
	await _frames(5)
	var khp: float = knight.hp
	player.look_at(Vector3(0, player.global_position.y, -7), Vector3.UP)
	player.charging = true
	player.charge = MiracleDefs.BLAST_CHARGE_TIME
	player.release_blast()
	await _frames(40)
	check("blast_damages_knight", knight.hp < khp, "hp %f -> %f" % [khp, knight.hp])
	await _clear_enemies()

	# --- thunderclap and chain lightning ----------------------------------------
	player.mana = player.MAX_MANA
	var a := _spawn_enemy("imp", Vector3(0, 0.1, -9))
	var b := _spawn_enemy("imp", Vector3(7, 0.1, -12))
	await _frames(5)
	var bhp: float = b.hp
	player.lock_target = a
	player.cast_miracle(0)
	await _frames(3)
	check("thunderclap_kills_imp", a.is_dead() or a.hp < 95.0 - 100.0, "hp=%f" % a.hp)
	check("thunderclap_chains", b.hp < bhp, "hp %f -> %f" % [bhp, b.hp])
	check("thunderclap_cooldown", float(player.cooldowns.get("thunderclap", 0.0)) > 0.0)
	player.lock_target = null
	await _clear_enemies()

	# --- black sun: channel, then pull + lift, then detonation ----------------
	player.mana = player.MAX_MANA
	var near := _spawn_enemy("knight", Vector3(0, 0.1, -10))
	var far := _spawn_enemy("knight", Vector3(6, 0.1, -10))
	await _frames(5)
	player.lock_target = near
	var gap0: float = far.global_position.distance_to(near.global_position)
	var fhp: float = far.hp
	var mana_sun := player.mana
	check("black_sun_starts_charge", player.cast_miracle(2) and player.sun_charging)
	check("black_sun_charge_free", is_equal_approx(player.mana, mana_sun))
	await _frames(int(Player.SUN_CHARGE_TIME * 60.0) + 6)
	check("black_sun_released", not player.sun_charging and get_tree().get_nodes_in_group("black_sun").size() == 1)
	check("black_sun_costs", player.mana < mana_sun and float(player.cooldowns["black_sun"]) > 0.0)
	var sun := get_tree().get_first_node_in_group("black_sun") as BlackSun
	if sun != null:
		check("black_sun_height", sun.core_position().y - sun.ground_at.y >= 20.0)
	await _frames(int((BlackSun.GROW_TIME + 1.2) * 60.0))
	var gap1: float = far.global_position.distance_to(near.global_position) if is_instance_valid(far) and is_instance_valid(near) else 0.0
	var lifted := (is_instance_valid(far) and far.global_position.y > 1.0) or (is_instance_valid(near) and near.global_position.y > 1.0)
	check("black_sun_pulls", gap1 < gap0 - 0.5 or lifted or not is_instance_valid(far), "gap %f -> %f" % [gap0, gap1])
	check("black_sun_lifts", lifted or not is_instance_valid(far) or far.is_dead())
	await _frames(int((BlackSun.HOLD_TIME + BlackSun.COLLAPSE_TIME) * 60.0))
	check("black_sun_detonates", not is_instance_valid(far) or far.is_dead() or far.hp < fhp, "hp %f" % fhp)
	check("black_sun_gone", get_tree().get_nodes_in_group("black_sun").is_empty())
	player.lock_target = null
	await _clear_enemies()

	# --- black sun channel cancels for free on dash ------------------------------
	player.cooldowns["black_sun"] = 0.0
	player.mana = player.MAX_MANA
	player.cast_miracle(2)
	await _frames(10)
	player.roll_cool = 0.0
	player._try_roll()
	await _frames(3)
	check("black_sun_dash_cancels", not player.sun_charging and is_equal_approx(player.mana, player.MAX_MANA)
		and float(player.cooldowns["black_sun"]) <= 0.0)
	await _frames(30)

	# --- slot selection + left click fallback -------------------------------------
	player.select_slot(0)
	check("select_slot", player.selected_slot == 0 and player.selected_id() == "thunderclap")
	player.cooldowns["thunderclap"] = 2.0
	player.mana = player.MAX_MANA
	player.attacking = 0
	await _frames(30)
	player.attacking = 0
	player.primary_attack()
	check("lmb_falls_back_to_staff", player.attacking == 1)
	await _frames(40)
	check("staff_combo_ends", player.attacking == 0)
	player.cooldowns["thunderclap"] = 0.0

	# --- meteor --------------------------------------------------------------------
	player.mana = player.MAX_MANA
	var brute := _spawn_enemy("knight", Vector3(0, 0.1, -12))
	await _frames(5)
	var bruhp: float = brute.hp
	player.lock_target = brute
	player.cast_miracle(3)
	await _frames(90)
	# A knight survives one Meteor on purpose: big enemies still take a combo.
	check("meteor_crushes_knight", brute.is_dead() or brute.hp <= bruhp - MiracleDefs.get_def("meteor")["damage"] + 0.01,
		"hp %f -> %f" % [bruhp, brute.hp])
	player.lock_target = null
	await _clear_enemies()

	# --- reflect a thorn shot ---------------------------------------------------------
	var shooter := _spawn_enemy("spitter", Vector3(0, 0.1, -10))
	await _frames(5)
	var shp: float = shooter.hp
	var thorn := ThornProjectile.new()
	add_child(thorn)
	thorn.setup(player.global_position + Vector3(0, 1.0, -4.0), Vector3(0, 0, 1), 14.0, 12.0, Color(0.85, 0.35, 0.2))
	var health0 := player.health
	player.parry_window = 1.0
	await _frames(20)
	check("thorn_reflected", is_instance_valid(thorn) and thorn.reflected)
	check("reflect_no_damage", is_equal_approx(player.health, health0))
	await _frames(60)
	check("reflect_hits_enemy", shooter.is_dead() or shooter.hp < shp, "hp %f -> %f" % [shp, shooter.hp])
	player.parry_window = 0.0
	await _clear_enemies()

	# --- ascension ----------------------------------------------------------------------
	player.fury = 10.0
	check("ascend_needs_fury", not player.try_ascend())
	player.fury = player.MAX_FURY
	player.mana = 0.0
	check("ascend_opens", player.try_ascend())
	check("ascend_refills_mana", is_equal_approx(player.mana, player.MAX_MANA))
	check("ascend_power", is_equal_approx(player.power_mult(), 1.5))
	var mana_before := player.mana
	check("ascend_triple_bolts", player.fire_bolts(3) == 3)
	check("ascend_free_mana", player.mana >= mana_before)
	player.ascension = 0.01
	await _frames(5)
	check("ascend_ends", player.ascension <= 0.0 and is_equal_approx(player.power_mult(), 1.0))

	check("vfx_budget_after_combat", Vfx.active_count() <= 90, "active=%d" % Vfx.active_count())
	print("COMBAT done failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)
