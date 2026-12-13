class_name Hud
extends CanvasLayer
## All UI: bars, Miracle slots, boss bar, prompts, toasts, the claim ticket,
## the title screen and the chapter card. Built in code.

signal start_requested(new_game: bool)
signal boss_requested

var player: Player

var _root: Control
var _health: ProgressBar
var _fury: ProgressBar
var _health_label: Label
var _fury_label: Label
var _mana: ProgressBar
var _mana_label: Label
var _ascend_label: Label
var _heals_label: Label
var _slots: Array[Dictionary] = []
var _slot_row: HBoxContainer
var _cast_hint: Label
var _charge_bar: ProgressBar
var _charge_label: Label
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_sub: Label
var _boss_bar: ProgressBar
var _boss_phase: Label
var _prompt: Label
var _toast: Label
var _ticket: ColorRect
var _ticket_text: RichTextLabel
var _vignette: ColorRect
var _death: Label
var _title: ColorRect
var _title_buttons: VBoxContainer
var _continue_button: Button
var _chapter: ColorRect
var _toast_tween: Tween
var _vignette_tween: Tween
var _ticket_open := false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Events.health_changed.connect(_on_health)
	Events.fury_changed.connect(_on_fury)
	Events.mana_changed.connect(_on_mana)
	Events.prompt_changed.connect(_on_prompt)
	Events.toast.connect(_on_toast)
	Events.hurt_flash.connect(_on_hurt)
	Events.boss_started.connect(_on_boss_started)
	Events.boss_health_changed.connect(_on_boss_health)
	Events.boss_phase_changed.connect(_on_boss_phase)
	Events.boss_ended.connect(_on_boss_ended)
	Events.boss_cancelled.connect(_on_boss_cancelled)
	Events.miracle_unlocked.connect(func(_id: String) -> void: _refresh_ticket())
	Events.dialogue_started.connect(_on_dialogue_started)
	Events.dialogue_ended.connect(_on_dialogue_ended)
	Events.miracle_selected.connect(_on_miracle_selected)
	Events.world_damage_changed.connect(func() -> void:
		if _ticket_open:
			_refresh_ticket())


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# health / fury
	_health_label = _label("HP", 14, Color(0.95, 0.92, 0.84))
	_health_label.position = Vector2(30, 20)
	_root.add_child(_health_label)
	_health = _bar(260, 16, Color(0.78, 0.24, 0.2), Color(0.16, 0.08, 0.08))
	_health.position = Vector2(30, 38)
	_health.max_value = 100.0
	_root.add_child(_health)

	_fury_label = _label("FURY", 14, Color(1.0, 0.75, 0.42))
	_fury_label.position = Vector2(30, 62)
	_root.add_child(_fury_label)
	_fury = _bar(260, 12, Color(1.0, 0.55, 0.16), Color(0.1, 0.07, 0.05))
	_fury.position = Vector2(30, 78)
	_fury.max_value = 100.0
	_root.add_child(_fury)

	_mana_label = _label("MANA", 14, Color(0.8, 0.68, 1.0))
	_mana_label.position = Vector2(30, 96)
	_root.add_child(_mana_label)
	_mana = _bar(260, 12, MiracleDefs.ARCANE, Color(0.07, 0.05, 0.12))
	_mana.position = Vector2(30, 112)
	_mana.max_value = 100.0
	_mana.value = 100.0
	_root.add_child(_mana)

	_ascend_label = _label("", 15, Color(1.0, 0.85, 0.5))
	_ascend_label.position = Vector2(300, 72)
	_root.add_child(_ascend_label)

	_heals_label = _label("Heals: 3", 14, Color(0.85, 0.9, 0.85))
	_heals_label.position = Vector2(30, 132)
	_root.add_child(_heals_label)

	# miracle slots
	var slots := HBoxContainer.new()
	_slot_row = slots
	slots.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	slots.offset_top = -104
	slots.offset_bottom = -34
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 12)
	_root.add_child(slots)
	for i in 4:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(128, 66)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.07, 0.1, 0.78)
		sb.border_color = Color(0.72, 0.62, 0.4, 0.55)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		panel.add_theme_stylebox_override("panel", sb)
		slots.add_child(panel)
		var inner := Control.new()
		panel.add_child(inner)
		var key := _label(str(i + 1), 12, Color(0.75, 0.7, 0.55))
		key.position = Vector2(8, 4)
		inner.add_child(key)
		var name_label := _label("—", 15, Color(0.92, 0.9, 0.82))
		name_label.position = Vector2(8, 26)
		name_label.size = Vector2(112, 20)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(name_label)
		var cd := ColorRect.new()
		cd.color = Color(0.02, 0.02, 0.04, 0.72)
		cd.position = Vector2(1, 1)
		cd.size = Vector2(126, 64)
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(cd)
		var tag := _label("", 11, Color(0.85, 0.75, 1.0))
		tag.position = Vector2(64, 4)
		tag.size = Vector2(58, 14)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		inner.add_child(tag)
		_slots.append({"panel": panel, "name": name_label, "cd": cd, "key": key, "style": sb, "tag": tag})

	# what left click will do right now
	_cast_hint = _label("", 14, Color(0.86, 0.8, 1.0))
	_cast_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_cast_hint.offset_top = -130
	_cast_hint.offset_bottom = -110
	_cast_hint.offset_left = -320
	_cast_hint.offset_right = 320
	_cast_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_cast_hint)

	# channel / charge meter (Ruin Blast, Black Sun)
	_charge_bar = _bar(220, 8, MiracleDefs.ARCANE, Color(0.05, 0.04, 0.09, 0.8))
	_charge_bar.set_anchors_preset(Control.PRESET_CENTER)
	_charge_bar.offset_left = -110
	_charge_bar.offset_right = 110
	_charge_bar.offset_top = 70
	_charge_bar.offset_bottom = 78
	_charge_bar.max_value = 1.0
	_charge_bar.visible = false
	_root.add_child(_charge_bar)
	_charge_label = _label("", 13, Color(0.86, 0.8, 1.0))
	_charge_label.set_anchors_preset(Control.PRESET_CENTER)
	_charge_label.offset_left = -160
	_charge_label.offset_right = 160
	_charge_label.offset_top = 82
	_charge_label.offset_bottom = 100
	_charge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_charge_label.visible = false
	_root.add_child(_charge_label)

	# boss bar
	_boss_box = VBoxContainer.new()
	_boss_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_boss_box.offset_left = 320
	_boss_box.offset_right = -320
	_boss_box.offset_top = 22
	_boss_box.offset_bottom = 96
	_boss_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_boss_box.visible = false
	_root.add_child(_boss_box)
	_boss_name = _label("THORNWARDEN", 22, Color(0.95, 0.9, 0.8))
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_name)
	_boss_sub = _label("The Bramble Stag", 13, Color(0.8, 0.75, 0.65))
	_boss_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_sub)
	_boss_bar = _bar(600, 12, Color(0.85, 0.32, 0.16), Color(0.14, 0.06, 0.05))
	_boss_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_box.add_child(_boss_bar)
	_boss_phase = _label("PHASE 1 / 3", 11, Color(0.85, 0.6, 0.35))
	_boss_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_phase)

	# prompt + toast
	_prompt = _label("", 17, Color(0.95, 0.9, 0.75))
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_top = -156
	_prompt.offset_left = -300
	_prompt.offset_right = 300
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_prompt)

	_toast = _label("", 20, Color(0.95, 0.84, 0.52))
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 108
	_toast.offset_left = -420
	_toast.offset_right = 420
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	_root.add_child(_toast)

	# hurt vignette
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.color = Color(0.65, 0.05, 0.05, 0.0)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_vignette)

	_death = _label("", 30, Color(0.9, 0.85, 0.75))
	_death.set_anchors_preset(Control.PRESET_CENTER)
	_death.offset_left = -300
	_death.offset_right = 300
	_death.offset_top = -40
	_death.offset_bottom = 40
	_death.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death.visible = false
	_root.add_child(_death)

	# claim ticket
	_ticket = ColorRect.new()
	_ticket.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ticket.color = Color(0.03, 0.03, 0.04, 0.86)
	_ticket.visible = false
	_ticket.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_ticket)
	var paper := PanelContainer.new()
	paper.set_anchors_preset(Control.PRESET_CENTER)
	paper.offset_left = -360
	paper.offset_right = 360
	paper.offset_top = -300
	paper.offset_bottom = 300
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.93, 0.89, 0.78)
	psb.border_color = Color(0.55, 0.48, 0.32)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(2)
	psb.shadow_color = Color(0, 0, 0, 0.4)
	psb.shadow_size = 18
	paper.add_theme_stylebox_override("panel", psb)
	_ticket.add_child(paper)
	_ticket_text = RichTextLabel.new()
	_ticket_text.bbcode_enabled = false
	_ticket_text.fit_content = true
	_ticket_text.scroll_active = false
	_ticket_text.add_theme_color_override("default_color", Color(0.15, 0.13, 0.1))
	_ticket_text.add_theme_font_size_override("normal_font_size", 19)
	_ticket_text.custom_minimum_size = Vector2(690, 560)
	paper.add_child(_ticket_text)

	# title screen
	_title = ColorRect.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.color = Color(0.04, 0.06, 0.1, 0.72)
	_root.add_child(_title)
	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.color = Color(0, 0, 0, 0.0)
	_title.add_child(vignette)
	var title_box := VBoxContainer.new()
	title_box.set_anchors_preset(Control.PRESET_CENTER)
	title_box.offset_left = -330
	title_box.offset_right = 330
	title_box.offset_top = -250
	title_box.offset_bottom = 280
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 10)
	_title.add_child(title_box)
	var over := _label("A SUMMONING ERROR", 15, Color(0.72, 0.68, 0.55))
	over.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(over)
	var big := _label("RETURN POLICY", 82, Color(0.96, 0.91, 0.78))
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(big)
	var rule := ColorRect.new()
	rule.color = Color(0.78, 0.62, 0.32, 0.8)
	rule.custom_minimum_size = Vector2(420, 3)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	title_box.add_child(rule)
	var tag := _label("Defeat the Demon King. Receive a refund.", 19, Color(0.82, 0.78, 0.68))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	title_box.add_child(gap)

	_title_buttons = VBoxContainer.new()
	_title_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_buttons.add_theme_constant_override("separation", 10)
	title_box.add_child(_title_buttons)
	var begin := _button("Begin the claim")
	begin.pressed.connect(func() -> void: start_requested.emit(true))
	_title_buttons.add_child(begin)
	_continue_button = _button("Continue")
	_continue_button.pressed.connect(func() -> void: start_requested.emit(false))
	_title_buttons.add_child(_continue_button)
	var boss_button := _button("Face the Thornwarden (boss)")
	boss_button.pressed.connect(func() -> void: boss_requested.emit())
	_title_buttons.add_child(boss_button)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 18)
	title_box.add_child(gap2)
	var controls := _label(CONTROLS_HINT, 13, Color(0.7, 0.67, 0.58))
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(controls)

	# chapter complete
	_chapter = ColorRect.new()
	_chapter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chapter.color = Color(0.03, 0.04, 0.06, 0.9)
	_chapter.visible = false
	_chapter.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_chapter)
	var chapter_box := VBoxContainer.new()
	chapter_box.set_anchors_preset(Control.PRESET_CENTER)
	chapter_box.offset_left = -340
	chapter_box.offset_right = 340
	chapter_box.offset_top = -220
	chapter_box.offset_bottom = 220
	chapter_box.alignment = BoxContainer.ALIGNMENT_CENTER
	chapter_box.add_theme_constant_override("separation", 14)
	_chapter.add_child(chapter_box)
	var done := _label("CHAPTER I COMPLETE", 46, Color(0.96, 0.9, 0.75))
	done.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_box.add_child(done)
	var line := _label("Saint's Rest", 22, Color(0.78, 0.7, 0.55))
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_box.add_child(line)
	var st := _label("", 18, Color(0.85, 0.82, 0.74))
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_box.add_child(st)
	st.name = "Stats"
	var keep := _button("Keep exploring")
	keep.pressed.connect(func() -> void: _chapter.visible = false)
	chapter_box.add_child(keep)
	var title_btn := _button("Return to title")
	title_btn.pressed.connect(func() -> void:
		_chapter.visible = false
		show_title(Game.has_save()))
	chapter_box.add_child(title_btn)


const CONTROLS_HINT := "WASD move · Shift sprint / Phase Step (cancels a channel) · Q Ward\n1–4 select Miracle · LMB cast it (staff bolts while it recovers) · hold RMB Ruin Blast\nE Ascend (full Fury) · L / MMB lock-on · F interact · R heal · Tab claim ticket · F2 boss"


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _bar(width: float, height: float, fill: Color, back: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(width, height)
	b.show_percentage = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = back
	sb.set_corner_radius_all(2)
	b.add_theme_stylebox_override("background", sb)
	var fb := StyleBoxFlat.new()
	fb.bg_color = fill
	fb.set_corner_radius_all(2)
	b.add_theme_stylebox_override("fill", fb)
	return b


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 18)
	return b


# --- title and overlays ---------------------------------------------------

func show_title(has_save: bool) -> void:
	_title.visible = true
	_continue_button.disabled = not has_save
	_ticket.visible = false
	_chapter.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player != null:
		player.input_locked = true


func hide_title() -> void:
	_title.visible = false
	if player != null:
		player.input_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_chapter_complete() -> void:
	_chapter.visible = true
	var stats := _chapter.find_child("Stats", true, false) as Label
	if stats != null:
		var shrines := (Game.state.get("shrines", []) as Array).size()
		var miracles := (Game.state.get("miracles", []) as Array).size()
		stats.text = "Shrines attuned: %d   ·   Miracles claimed: %d   ·   Tier %d" % [shrines, miracles, int(Game.state.get("tier", 1))]
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player != null:
		player.input_locked = true


func _toggle_ticket() -> void:
	_ticket_open = not _ticket_open
	_ticket.visible = _ticket_open
	if _ticket_open:
		_refresh_ticket()
		if player != null:
			player.input_locked = true
	else:
		if player != null and not _title.visible and not _chapter.visible:
			player.input_locked = false


func _refresh_ticket() -> void:
	var shrines: Array = Game.state.get("shrines", [])
	var miracles: Array = Game.state.get("miracles", [])
	var lines := PackedStringArray()
	lines.append("        RETURN POLICY · CLAIM TICKET")
	lines.append("        ==========================")
	lines.append("")
	lines.append("  CLAIMANT:            Kai")
	lines.append("  CLAIM TIER:          %d" % int(Game.state.get("tier", 1)))
	lines.append("  REASON FOR RETURN:   interrupted confession")
	lines.append("  STATUS:              OPEN — DEMON KING OUTSTANDING")
	lines.append("")
	lines.append("  SHRINES ATTUNED (%d)" % shrines.size())
	if shrines.is_empty():
		lines.append("    — none. Follow the light.")
	else:
		for s in shrines:
			lines.append("    ✓ %s" % String(s).replace("_", " ").capitalize())
	lines.append("")
	lines.append("  MIRACLES CLAIMED (%d)" % miracles.size())
	for m in miracles:
		var data: Dictionary = MiracleDefs.get_def(String(m))
		lines.append("    ✦ %s — %s" % [String(data.get("name", m)), String(data.get("desc", ""))])
	lines.append("")
	var dmg := GroundDestruction.stats()
	if int(dmg["craters"]) + int(dmg["props"]) + int(dmg["trees"]) + int(dmg["scorch"]) == 0:
		lines.append("  DAMAGES CLAIMED:     none (yet)")
	else:
		lines.append("  DAMAGES CLAIMED:     %d craters · %d buildings/props destroyed · %d trees felled · %d scorch marks"
			% [int(dmg["craters"]), int(dmg["props"]), int(dmg["trees"]), int(dmg["scorch"])])
	lines.append("  COMPLAINTS FILED:    %d" % (1 if Game.flag("met_astraea") else 0))
	lines.append("")
	lines.append("  [Tab] close")
	_ticket_text.text = "\n".join(lines)


# --- runtime updates ------------------------------------------------------

func _process(_delta: float) -> void:
	if player != null:
		_heals_label.text = "Heals: %d" % player.heals
		_death.visible = player.dead
		_death.text = "..." if player.dead else ""
		var loadout: Array = Game.state.get("loadout", ["", "", "", ""])
		for i in _slots.size():
			var slot: Dictionary = _slots[i]
			var id := String(loadout[i]) if i < loadout.size() else ""
			var name_label: Label = slot["name"]
			var cd: ColorRect = slot["cd"]
			if id == "":
				name_label.text = "—"
				cd.size.y = 64
				continue
			var data: Dictionary = MiracleDefs.get_def(id)
			name_label.text = String(data.get("name", id))
			var remaining := 0.0
			if player.cooldowns.has(id):
				remaining = float(player.cooldowns[id])
			var total := float(data.get("cd", 1.0))
			var ratio := clampf(remaining / maxf(total, 0.001), 0.0, 1.0)
			cd.size.y = 64.0 * ratio
			var affordable: bool = player.mana >= float(data.get("cost", 0.0)) or player.ascension > 0.0
			name_label.modulate = Color(1, 1, 1, 1) if affordable else Color(1, 1, 1, 0.45)
			if not affordable:
				cd.size.y = maxf(cd.size.y, 64.0 * 0.35)
			var selected := i == player.selected_slot
			var sb: StyleBoxFlat = slot["style"]
			var tag: Label = slot["tag"]
			sb.border_color = Color(0.82, 0.62, 1.0, 1.0) if selected else Color(0.72, 0.62, 0.4, 0.55)
			sb.set_border_width_all(3 if selected else 1)
			sb.bg_color = Color(0.13, 0.08, 0.2, 0.86) if selected else Color(0.06, 0.07, 0.1, 0.78)
			if selected:
				tag.text = "LMB" if ratio <= 0.0 and affordable else "STAFF"
				tag.modulate = Color(1, 1, 1, 1) if tag.text == "LMB" else Color(1, 0.8, 0.5, 1)
			else:
				tag.text = ""
		_update_cast_hint(loadout)


func _update_cast_hint(loadout: Array) -> void:
	if _cast_hint == null:
		return
	var id := String(loadout[player.selected_slot]) if player.selected_slot < loadout.size() else ""
	var data: Dictionary = MiracleDefs.get_def(id)
	var nice := String(data.get("name", id))
	if player.sun_charging:
		_cast_hint.text = "BLACK SUN — channelling · Shift to cancel"
	elif id == "":
		_cast_hint.text = "LMB  staff bolts"
	elif player.can_cast(id):
		_cast_hint.text = "LMB  %s" % nice
	elif float(player.cooldowns.get(id, 0.0)) > 0.0:
		_cast_hint.text = "LMB  staff bolts   (%s recovering %.1fs)" % [nice, float(player.cooldowns[id])]
	else:
		_cast_hint.text = "LMB  staff bolts   (%s needs %d Mana)" % [nice, int(data.get("cost", 0))]
	var channelling := player.sun_charging or player.charging
	_charge_bar.visible = channelling
	_charge_label.visible = channelling
	if player.sun_charging:
		_charge_bar.value = player.sun_charge_ratio()
		_charge_label.text = "BLACK SUN"
	elif player.charging:
		_charge_bar.value = clampf(player.charge / MiracleDefs.BLAST_CHARGE_TIME, 0.0, 1.0)
		_charge_label.text = "RUIN BLAST" if _charge_bar.value < 1.0 else "RUIN BLAST — release"


func _on_miracle_selected(slot: int) -> void:
	if slot < 0 or slot >= _slots.size():
		return
	var panel: PanelContainer = _slots[slot]["panel"]
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(1.12, 1.12)
	var tw := panel.create_tween()
	tw.tween_property(panel, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("journal") and not _title.visible and not _chapter.visible:
		_toggle_ticket()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu") and not _title.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if player != null:
			player.input_locked = true


func _on_health(value: float, maximum: float) -> void:
	_health.max_value = maximum
	_health.value = value
	_health_label.text = "HP  %d / %d" % [int(round(value)), int(maximum)]


func _on_fury(value: float, maximum: float) -> void:
	_fury.max_value = maximum
	_fury.value = value
	_fury_label.text = "FURY  %d" % int(round(value))
	if player != null and player.ascension > 0.0:
		_ascend_label.text = "ASCENDED  %.1fs" % player.ascension
	elif value >= maximum:
		_ascend_label.text = "[%s] ASCEND" % Inputs.label("ascend")
	else:
		_ascend_label.text = ""


func _on_mana(value: float, maximum: float) -> void:
	_mana.max_value = maximum
	_mana.value = value
	_mana_label.text = "MANA  %d" % int(round(value))


func _on_prompt(text: String) -> void:
	_prompt.text = text


func _on_toast(text: String) -> void:
	_toast.text = text
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.7)


func _on_hurt(strength: float) -> void:
	_vignette.color.a = 0.42 * strength
	if _vignette_tween != null and _vignette_tween.is_valid():
		_vignette_tween.kill()
	_vignette_tween = create_tween()
	_vignette_tween.tween_property(_vignette, "color:a", 0.0, 0.4)


func _on_boss_started(boss: Node3D, title: String, subtitle: String) -> void:
	_boss_box.visible = true
	_boss_name.text = title
	_boss_sub.text = subtitle
	_boss_bar.value = 100.0
	_boss_phase.text = "PHASE 1 / 3"


func _on_boss_health(current: float, maximum: float, phase: int) -> void:
	_boss_bar.max_value = maximum
	_boss_bar.value = current
	_boss_phase.text = "PHASE %d / 3" % phase


func _on_boss_phase(phase: int) -> void:
	_boss_phase.text = "PHASE %d / 3" % phase


func _on_boss_ended() -> void:
	_boss_box.visible = false


func _on_boss_cancelled() -> void:
	_boss_box.visible = false


func _on_dialogue_started() -> void:
	if _slot_row != null:
		_slot_row.visible = false
	if _prompt != null:
		_prompt.visible = false


func _on_dialogue_ended() -> void:
	if _slot_row != null:
		_slot_row.visible = true
	if _prompt != null:
		_prompt.visible = true
