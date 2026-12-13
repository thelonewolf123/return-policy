class_name DialogueUI
extends CanvasLayer
## Bottom-of-screen dialogue with a typewriter reveal. Lines are
## {speaker, text, color?}; an empty speaker is narration.

signal finished

var _panel: PanelContainer
var _speaker: Label
var _text: Label
var _hint: Label
var _queue: Array = []
var _typing := false
var _reveal := 0.0
var _holding := false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 110
	_panel.offset_right = -110
	_panel.offset_top = -196
	_panel.offset_bottom = -36
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.1, 0.92)
	sb.border_color = Color(0.78, 0.63, 0.34, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)

	_speaker = Label.new()
	_speaker.add_theme_font_size_override("font_size", 17)
	_speaker.add_theme_color_override("font_color", Color(0.85, 0.7, 0.38))
	box.add_child(_speaker)

	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 21)
	_text.add_theme_color_override("font_color", Color(0.94, 0.92, 0.86))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.custom_minimum_size = Vector2(0, 78)
	box.add_child(_text)

	_hint = Label.new()
	_hint.text = "Space / click"
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(0.65, 0.62, 0.55))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_hint)


func play(lines: Array) -> void:
	_queue = lines.duplicate()
	visible = true
	_holding = false
	Events.dialogue_started.emit()
	_next()


func _next() -> void:
	if _queue.is_empty():
		_finish()
		return
	var line: Dictionary = _queue.pop_front()
	var speaker := String(line.get("speaker", ""))
	var color: Color = line.get("color", Color(0.85, 0.7, 0.38))
	_speaker.text = speaker
	_speaker.visible = speaker != ""
	_speaker.add_theme_color_override("font_color", color)
	_text.text = String(line.get("text", ""))
	_text.visible_characters = 0
	_reveal = 0.0
	_typing = true
	_hint.modulate.a = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	if _typing:
		_reveal += delta * 58.0
		_text.visible_characters = int(_reveal)
		if _reveal >= float(_text.text.length()):
			_text.visible_characters = -1
			_typing = false
			_hint.modulate.a = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("advance") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_advance()


func _advance() -> void:
	if _typing:
		_text.visible_characters = -1
		_typing = false
		_hint.modulate.a = 1.0
		return
	if _queue.is_empty():
		_finish()
	else:
		_next()


func _finish() -> void:
	visible = false
	_queue.clear()
	Events.dialogue_ended.emit()
	finished.emit()
