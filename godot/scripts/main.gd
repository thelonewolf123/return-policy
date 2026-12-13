extends Node3D
## Chapter one boot: Saint's Rest, the boss arena, the shrines and the story.

var world: SaintsRest
var player: Player
var rig: CameraRig
var hud: Hud
var dialogue: DialogueUI
var boss: Thornwarden
var ground_destruction: GroundDestruction
var pell: Pell
var shrines: Array[Shrine] = []
var minimap: Minimap
var world_map: WorldMap

var _started := false
var _title_orbit := true
var _orbit := 0.0
var _arena_area: Area3D
var _boss_entered := false
var _boss_defeated := false
var _busy := false
var _skip_intro := false


func _ready() -> void:
	if OS.has_feature("web"):
		var dpr := DisplayServer.screen_get_scale()
		if dpr > 1.0:
			get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			get_viewport().scaling_3d_scale = clampf(1.0 / dpr, 0.5, 1.0)

	world = SaintsRest.new()
	add_child(world)
	ground_destruction = GroundDestruction.new()
	ground_destruction.name = "GroundDestruction"
	add_child(ground_destruction)
	ground_destruction.setup(world.terrain, world.TERRAIN_SPACING, int(world.terrain.region_size), world)

	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)

	var spawn := world.spawn_transform().origin
	player = Player.new()
	player.position = spawn
	add_child(player)
	player.camera_rig = rig
	player.ground_anchor = world
	if world.terrain != null:
		world.terrain.clipmap_target = player
		world.terrain.collision_target = player
	rig.target = null

	_spawn_shrines()
	_spawn_pell()
	_spawn_ambient_enemies()
	_spawn_boss()
	_build_arena_trigger()

	hud = Hud.new()
	hud.player = player
	add_child(hud)
	dialogue = DialogueUI.new()
	add_child(dialogue)
	_build_map_ui()

	hud.start_requested.connect(_on_start)
	hud.boss_requested.connect(_on_boss_requested)
	Events.npc_talked.connect(_on_npc_talked)
	Events.boss_ended.connect(_on_boss_ended)
	Events.player_died.connect(_on_player_died)

	rig.global_position = spawn + Vector3(0, 1.5, 0)
	rig.yaw = 0.0
	rig.pitch = -0.28
	player.input_locked = true
	hud.show_title(Game.has_save())
	Events.health_changed.emit(player.health, Player.MAX_HEALTH)
	Events.fury_changed.emit(player.fury, Player.MAX_FURY)
	Audio.play_music("field")
	var args := OS.get_cmdline_user_args()
	if args.has("--boss") or args.has("boss") or OS.get_cmdline_args().has("--boss"):
		_on_boss_requested()
	elif args.has("--play") or args.has("play") or OS.get_cmdline_args().has("--play"):
		_skip_intro = true
		_on_start(true)


var _music_tick := 0.0
var _battle_music := false


func _process(delta: float) -> void:
	if _title_orbit:
		_orbit += delta * 0.06
		var c := Vector3(0, 0, 24)
		rig.global_position = c + Vector3(cos(_orbit) * 26.0, 12.0, sin(_orbit) * 26.0)
		rig.yaw = -_orbit + PI * 0.5
		rig.pitch = -0.24
		return
	if not _started or boss != null and is_instance_valid(boss) and boss.active:
		return
	_music_tick -= delta
	if _music_tick > 0.0:
		return
	_music_tick = 0.4
	var combat := false
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.has_method("in_combat") and bool(e.call("in_combat")):
			if player != null and e.global_position.distance_to(player.global_position) < 34.0:
				combat = true
				break
	if combat != _battle_music:
		_battle_music = combat
		Audio.play_music("battle" if combat else "field", 1.1)


func _spawn_shrines() -> void:
	_add_shrine("saint_rest_thunder", "thunderclap", "Shrine of the First Bell",
		Color(0.55, 0.82, 1.0), -22.0, 30.0, "imp")
	_add_shrine("saint_rest_stone", "stonefall", "Shrine of the Foundation",
		Color(0.9, 0.75, 0.45), 30.0, -128.0, "knight")


func _add_shrine(id: String, miracle: String, nice_name: String, color: Color, x: float, z: float, kind: String) -> void:
	var s := Shrine.new()
	s.setup(id, miracle, nice_name, color, kind)
	s.position = Vector3(x, world.height_at(x, z) + 0.05, z)
	add_child(s)
	shrines.append(s)


func _spawn_pell() -> void:
	pell = Pell.new()
	pell.position = Vector3(5.0, world.height_at(5.0, 46.0) + 0.05, 46.0)
	pell.rotation.y = 0.4
	add_child(pell)


func _spawn_boss() -> void:
	boss = Thornwarden.new()
	add_child(boss)


func _spawn_ambient_enemies() -> void:
	var script := load("res://scripts/enemy/enemy.gd")
	if script == null:
		return
	var spawns := [
		["imp", 42.0, 26.0], ["imp", -48.0, -22.0], ["imp", 58.0, -72.0],
		["imp", 12.0, -92.0], ["imp", -34.0, -104.0],
		["spitter", -30.0, -62.0], ["spitter", 56.0, -118.0],
		["knight", 70.0, -34.0],
	]
	for s in spawns:
		var e = script.new()
		e.call("configure", String(s[0]))
		var x := float(s[1])
		var z := float(s[2])
		e.position = Vector3(x, world.height_at(x, z) + 0.4, z)
		add_child(e)


func _build_arena_trigger() -> void:
	_arena_area = Area3D.new()
	_arena_area.name = "ArenaTrigger"
	_arena_area.collision_layer = 0
	_arena_area.collision_mask = 2
	var shape := SphereShape3D.new()
	shape.radius = 31.0
	var col := CollisionShape3D.new()
	col.shape = shape
	_arena_area.add_child(col)
	_arena_area.position = Vector3(0, world.height_at(0.0, -182.0) + 2.0, -182)
	add_child(_arena_area)
	_arena_area.body_entered.connect(_on_arena_entered)


func _build_map_ui() -> void:
	# Mini map sits under the HUD layer (10) so the claim ticket covers it; the
	# full map sits above the HUD and below dialogue (20).
	var mini_layer := CanvasLayer.new()
	mini_layer.name = "MinimapLayer"
	mini_layer.layer = 9
	add_child(mini_layer)
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.setup(world, player, rig, hud)
	mini_layer.add_child(minimap)
	var map_layer := CanvasLayer.new()
	map_layer.name = "WorldMapLayer"
	map_layer.layer = 15
	add_child(map_layer)
	world_map = WorldMap.new()
	world_map.name = "WorldMap"
	world_map.setup(minimap)
	map_layer.add_child(world_map)


func _sync_shrines() -> void:
	for s in shrines:
		s.attuned = (Game.state.get("shrines", []) as Array).has(s.shrine_id)
		s._apply_lit()


# --- start ----------------------------------------------------------------

func _on_start(new_game: bool) -> void:
	if not new_game and Game.has_save():
		Game.load_game()
	else:
		new_game = true
		Game.reset()
	_sync_shrines()
	_title_orbit = false
	_started = true
	hud.hide_title()
	rig.target = player
	rig.yaw = 0.0
	rig.pitch = -0.3
	Audio.play_music("field")

	var pos := world.spawn_transform().origin
	if not new_game and Game.state.get("position") is Array and (Game.state["position"] as Array).size() == 3:
		var a: Array = Game.state["position"]
		pos = Vector3(float(a[0]), float(a[1]), float(a[2]))
	pos.y = world.height_at(pos.x, pos.z) + 1.0
	player.global_position = pos
	player.respawn_point = pos
	player.velocity = Vector3.ZERO
	player.restore_from_save()
	rig.global_position = pos + Vector3(0, 1.5, 0)
	get_viewport().gui_release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.state["health"] = player.health
	Game.state["heals"] = player.heals
	Game.save_game(pos)

	if new_game:
		if _skip_intro:
			player.input_locked = false
			Events.toast.emit("CHAPTER I — SAINT'S REST · every Miracle is yours")
		else:
			await _play_intro()
	else:
		Events.toast.emit("Welcome back to Saint's Rest.")
		Game.set_flag("met_astraea")


func _play_intro() -> void:
	player.input_locked = true
	dialogue.play([
		{"speaker": "", "text": "You had rehearsed it forty times. Forty-one, if you count the bathroom mirror."},
		{"speaker": "", "text": "You got as far as the sentence."},
		{"speaker": "", "text": "The world went white."},
		{"speaker": "ASTRAEA", "color": Color(0.9, 0.76, 0.42),
			"text": "Oh, good. You're awake. Form 12-B: summoned hero. Congratulations, et cetera."},
		{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
			"text": "I was in the middle of something."},
		{"speaker": "ASTRAEA", "color": Color(0.9, 0.76, 0.42),
			"text": "Everyone is. The Demon King is north. Kill him, and the return clause activates."},
		{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
			"text": "I don't want a clause. I want to go back right now."},
		{"speaker": "ASTRAEA", "color": Color(0.9, 0.76, 0.42),
			"text": "Then the clause is not available right now. Terms and conditions apply. Mostly conditions."},
		{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
			"text": "I hadn't finished my sentence."},
		{"speaker": "ASTRAEA", "color": Color(0.9, 0.76, 0.42),
			"text": "Neither did the last forty-six. Here is your starter Miracle. One. Singular."},
		{"speaker": "", "text": "She stamps the form. The stamp is upside down. Every Miracle in the catalogue goes into you at once."},
		{"speaker": "ASTRAEA", "color": Color(0.9, 0.76, 0.42),
			"text": "...That was the whole catalogue. Do not tell accounting. Follow the shrine light. Try not to die."},
		{"speaker": "", "text": "She is already gone. Somewhere ahead, a bell is ringing."},
	])
	await dialogue.finished
	player.input_locked = false
	Game.set_flag("met_astraea")
	Game.save_game(player.global_position)
	Events.toast.emit("CHAPTER I — SAINT'S REST")
	await get_tree().create_timer(2.6).timeout
	Events.toast.emit("1–4 choose a Miracle · LMB casts it · hold RMB Ruin Blast · E Ascend at full Fury")
	await get_tree().create_timer(3.2).timeout
	Events.toast.emit("Follow the shrine light. Pell is just ahead.")
	Audio.play_music("field")


# --- boss -----------------------------------------------------------------

func _on_arena_entered(body: Node3D) -> void:
	if body != player or _boss_entered or _boss_defeated or not _started:
		return
	if boss == null or not is_instance_valid(boss) or boss.dead:
		return
	_boss_intro()


func _boss_intro() -> void:
	_boss_entered = true
	player.input_locked = true
	if boss != null:
		boss.process_mode = Node.PROCESS_MODE_DISABLED
	dialogue.play([
		{"speaker": "", "text": "The brambles part. Something enormous is already looking at you."},
		{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
			"text": "Of course it's a deer. Of course the deer is the size of a house."},
		{"speaker": "", "text": "The Thornwarden lowers its antlers. The ground remembers how to shake."},
		{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
			"text": "...Fine. Let's get this over with."},
	])
	await dialogue.finished
	if boss != null and is_instance_valid(boss):
		boss.process_mode = Node.PROCESS_MODE_INHERIT
		boss.start_fight()
	player.input_locked = false


func _on_boss_ended() -> void:
	if _boss_defeated:
		return
	_boss_defeated = true
	Game.set_flag("thornwarden_defeated")
	Game.set_flag("chapter_1_complete")
	Game.state["tier"] = maxi(int(Game.state.get("tier", 1)), 2)
	Game.save_game(player.global_position)
	Audio.play_music("field", 2.0)
	Audio.play("victory", global_position, 0.0)
	_boss_outro()


func _boss_outro() -> void:
	player.input_locked = true
	await get_tree().create_timer(1.2).timeout
	dialogue.play([
		{"speaker": "", "text": "The brambles go still. Somewhere, a bell stops ringing."},
		{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
			"text": "...That's one. Forty-five to go."},
		{"speaker": "", "text": "The road north opens. The Drowned Coast is next."},
		{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
			"text": "I'm coming back. I just have to survive a refund first."},
	])
	await dialogue.finished
	player.input_locked = false
	hud.show_chapter_complete()


func _on_boss_requested() -> void:
	Game.reset()
	_sync_shrines()
	_title_orbit = false
	_started = true
	_boss_entered = true
	hud.hide_title()
	rig.target = player
	rig.yaw = 0.0
	rig.pitch = -0.28
	var at := Vector3(0, 0, -160)
	at.y = world.height_at(at.x, at.z) + 1.0
	player.global_position = at
	player.respawn_point = Vector3(-22, world.height_at(-22, 30) + 1.0, 30)
	player.velocity = Vector3.ZERO
	player.health = 100.0
	player.heals = 3
	player.restore_from_save()
	rig.global_position = at + Vector3(0, 1.5, 0)
	get_viewport().gui_release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Audio.play_music("boss")
	if boss != null and is_instance_valid(boss):
		boss.reset_fight()
		boss.start_fight()
	Events.toast.emit("BOSS — THORNWARDEN")
	Game.save_game(player.global_position)


func _on_player_died() -> void:
	if boss != null and is_instance_valid(boss) and not boss.dead and boss.active:
		boss.reset_fight()
		_boss_entered = false


# --- NPC ------------------------------------------------------------------

func _on_npc_talked(id: String) -> void:
	if _busy or id != "pell":
		return
	_busy = true
	player.input_locked = true
	if not Game.flag("met_pell"):
		dialogue.play([
			{"speaker": "PELL", "color": Color(0.85, 0.7, 0.4),
				"text": "You're the new one. Astraea's latest."},
			{"speaker": "KAI", "color": Color(0.6, 0.82, 1.0),
				"text": "She said I'd be briefed."},
			{"speaker": "PELL", "color": Color(0.85, 0.7, 0.4),
				"text": "She says that to everyone. The bell shrine is west of here. It still works. Most things do. They just stopped being thanked."},
			{"speaker": "PELL", "color": Color(0.85, 0.7, 0.4),
				"text": "Ring it, and it might answer you. That's more than the goddess ever did."},
			{"speaker": "", "text": "New objective: attune to the Shrine of the First Bell."},
		])
		await dialogue.finished
		Game.set_flag("met_pell")
	else:
		dialogue.play([
			{"speaker": "PELL", "color": Color(0.85, 0.7, 0.4),
				"text": "The light doesn't lie. Follow it. And mind the deer."},
		])
		await dialogue.finished
	player.input_locked = false
	_busy = false
	Game.save_game(player.global_position)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_boss"):
		_on_boss_requested()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dev_grant"):
		player.add_fury(Player.MAX_FURY)
		Events.toast.emit("Fury filled. Press E to Ascend.")
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _started and player != null:
		Game.state["health"] = player.health
		Game.state["heals"] = player.heals
		Game.save_game(player.global_position)
