extends Control
## Global Dialog / TextBox autoload (`TextBox`).
##
## Use [method say] for a quick single line, or [method start_dialog] for a
## multi-line conversation with optional portraits/cutscene images.

@onready var message: RichTextLabel = $CanvasLayer/MarginContainer/Background/message
@onready var npc_name: RichTextLabel = $CanvasLayer/MarginContainer/Background/name
@onready var background_panel: Panel = $CanvasLayer/MarginContainer/Background
@onready var canvas_layer: CanvasLayer = $CanvasLayer
@onready var skip_button: Button = $CanvasLayer/skip_button
@onready var character_image: TextureRect = $CanvasLayer/CharacterImage
@onready var image_overlay: ColorRect = $CanvasLayer/ImageOverlay

signal textbox_start
signal textbox_end

@export var char_delay: float = 0.04
@export var fade_duration: float = 0.4

var dialog_list: Array = []
var current_dialog_index: int = 0
var is_typing: bool = false
var current_text: String = ""
var char_index: int = 0
var is_active: bool = false
var current_image_path: String = ""

var _typing_timer: float = 0.0
var _is_closing: bool = false
var _waiting_for_choice: bool = false
var _active_choices: Array = []
var _choice_buttons: Array[Button] = []
var _selected_choice_idx: int = 0

var _relation_badge: Label
var _choice_panel: PanelContainer
var _choice_vbox: VBoxContainer


func _ready() -> void:
	canvas_layer.layer = 80
	canvas_layer.visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

	character_image.visible = false
	character_image.modulate.a = 0.0
	character_image.anchor_left = 0.0
	character_image.anchor_top = 0.0
	character_image.anchor_right = 1.0
	character_image.anchor_bottom = 1.0
	character_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	character_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	character_image.mouse_filter = Control.MOUSE_FILTER_IGNORE

	image_overlay.visible = false
	image_overlay.color = Color(0, 0, 0, 1)

	skip_button.pressed.connect(_on_skip_button_pressed)
	_build_relation_and_choice_ui()


func _build_relation_and_choice_ui() -> void:
	# Relationship tier badge inside dialog header (right side of NameBackground)
	_relation_badge = Label.new()
	_relation_badge.position = Vector2(280, 12)
	_relation_badge.size = Vector2(214, 26)
	_relation_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_relation_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_relation_badge.add_theme_font_size_override("font_size", 15)
	_relation_badge.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_relation_badge.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_relation_badge.add_theme_constant_override("outline_size", 3)
	_relation_badge.visible = false
	background_panel.add_child(_relation_badge)

	# Floating choice panel right above the dialog box
	_choice_panel = PanelContainer.new()
	_choice_panel.anchor_left = 0.5
	_choice_panel.anchor_right = 0.5
	_choice_panel.anchor_top = 1.0
	_choice_panel.anchor_bottom = 1.0
	_choice_panel.offset_left = -114.0
	_choice_panel.offset_right = 114.0
	_choice_panel.offset_top = -166.0
	_choice_panel.offset_bottom = -102.0
	_choice_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_choice_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_choice_panel.visible = false

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.09, 0.13, 0.94)
	panel_style.border_color = Color(0.42, 0.58, 0.88, 0.85)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_left = 4
	panel_style.content_margin_right = 4
	panel_style.content_margin_top = 4
	panel_style.content_margin_bottom = 4
	_choice_panel.add_theme_stylebox_override("panel", panel_style)
	canvas_layer.add_child(_choice_panel)

	_choice_vbox = VBoxContainer.new()
	_choice_vbox.add_theme_constant_override("separation", 3)
	_choice_panel.add_child(_choice_vbox)


## Quick helper to display a single line of dialog.
func say(speaker: String, text: String, image_path: String = "", can_skip: bool = false) -> void:
	var entry := {"name": speaker, "text": text}
	if image_path != "":
		entry["image"] = image_path
	start_dialog([entry], can_skip)


## Starts a sequence of dialog dictionaries: `[{"name": "...", "text": "...", "image": "..."}]`.
func start_dialog(dialogs: Array, can_skip: bool = false) -> void:
	if dialogs.is_empty():
		return
	var was_active := is_active
	dialog_list = dialogs
	current_dialog_index = 0
	is_active = true
	_is_closing = false
	current_image_path = ""
	skip_button.visible = can_skip

	if not was_active:
		textbox_start.emit()
	show_current_dialog()


## Returns true if the dialog box is currently open.
func is_open() -> bool:
	return is_active


## Immediately closes the dialog box.
func close() -> void:
	end_dialog()


func show_current_dialog() -> void:
	_hide_choices()
	if current_dialog_index < dialog_list.size():
		var dialog: Dictionary = dialog_list[current_dialog_index]
		var speaker: String = str(dialog.get("name", ""))
		var text: String = str(dialog.get("text", ""))
		var image_path: String = str(dialog.get("image", ""))
		var badge_text: String = str(dialog.get("relation_badge", ""))
		if badge_text != "":
			_relation_badge.text = badge_text
			var badge_col: Color = dialog.get("relation_color", Color(0.85, 0.9, 1.0))
			_relation_badge.add_theme_color_override("font_color", badge_col)
			_relation_badge.visible = true
		else:
			_relation_badge.visible = false
		show_text(speaker, text, image_path)


func show_text(speaker: String, msg: String, image_path: String = "") -> void:
	canvas_layer.visible = true
	npc_name.text = speaker
	message.text = ""
	current_text = msg
	char_index = 0
	_typing_timer = 0.0
	is_typing = true

	if image_path != "" and ResourceLoader.exists(image_path):
		if current_image_path == image_path and character_image.visible:
			pass
		elif current_image_path != "" and current_image_path != image_path:
			change_character_image(image_path)
		else:
			fade_in_character_image(image_path)
	else:
		if current_image_path != "":
			fade_out_character_image()


func change_character_image(new_image_path: String) -> void:
	var tween := create_tween()
	tween.tween_property(character_image, "modulate:a", 0.0, fade_duration * 0.5)
	tween.tween_callback(func() -> void:
		_load_and_fade_in_image(new_image_path)
	)


func _load_and_fade_in_image(image_path: String) -> void:
	var texture := load(image_path)
	character_image.texture = texture
	current_image_path = image_path
	fade_in_character_image(image_path)


func fade_in_character_image(image_path: String) -> void:
	var texture := load(image_path)
	character_image.texture = texture
	current_image_path = image_path

	character_image.visible = true
	character_image.modulate.a = 0.0
	image_overlay.visible = true
	image_overlay.color.a = 1.0

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(character_image, "modulate:a", 1.0, fade_duration)
	tween.tween_property(image_overlay, "color:a", 0.0, fade_duration)
	tween.chain().tween_callback(func() -> void:
		image_overlay.visible = false
	)


func fade_out_character_image() -> void:
	if not character_image.visible:
		return

	image_overlay.visible = true
	image_overlay.color.a = 0.0

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(character_image, "modulate:a", 0.0, fade_duration)
	tween.tween_property(image_overlay, "color:a", 1.0, fade_duration)
	tween.chain().tween_callback(func() -> void:
		character_image.visible = false
		image_overlay.visible = false
		current_image_path = ""
	)


func _process(delta: float) -> void:
	if not is_typing:
		return
	var real_delta := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	_typing_timer -= real_delta
	if _typing_timer <= 0.0:
		_typing_timer = char_delay
		if char_index < current_text.length():
			var ch := current_text[char_index]
			message.text += ch
			if char_index % 3 == 0 and ch != " ":
				SFX.play("dialog_blip", -6.0, 0.08)
			char_index += 1
		else:
			is_typing = false
			_maybe_show_choices_for_current()


func _unhandled_input(event: InputEvent) -> void:
	if not is_active or not canvas_layer.visible or _is_closing:
		return

	if _waiting_for_choice:
		if event.is_action_pressed("ui_up"):
			_move_choice_selection(-1)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_down"):
			_move_choice_selection(1)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo:
			var key_ev := event as InputEventKey
			if key_ev.keycode == KEY_1 and _active_choices.size() >= 1:
				_select_choice(0)
				get_viewport().set_input_as_handled()
				return
			if key_ev.keycode == KEY_2 and _active_choices.size() >= 2:
				_select_choice(1)
				get_viewport().set_input_as_handled()
				return
			if key_ev.keycode == KEY_3 and _active_choices.size() >= 3:
				_select_choice(2)
				get_viewport().set_input_as_handled()
				return
			if key_ev.keycode == KEY_4 and _active_choices.size() >= 4:
				_select_choice(3)
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed("ui_accept"):
			_select_choice(_selected_choice_idx)
			get_viewport().set_input_as_handled()
			return
		return

	if event.is_action_pressed("ui_accept"):
		if is_typing:
			message.text = current_text
			is_typing = false
			_maybe_show_choices_for_current()
		else:
			next_dialog()
		get_viewport().set_input_as_handled()


func _maybe_show_choices_for_current() -> void:
	if current_dialog_index >= dialog_list.size():
		return
	var dialog: Dictionary = dialog_list[current_dialog_index]
	var choices: Array = dialog.get("choices", [])
	if choices.is_empty():
		return
	_show_choices(choices)


func _show_choices(choices: Array) -> void:
	_hide_choices()
	_active_choices = choices
	_waiting_for_choice = true
	_selected_choice_idx = 0
	_choice_buttons.clear()

	for i in range(choices.size()):
		var ch: Dictionary = choices[i]
		var tone: String = str(ch.get("tone", "neutral"))
		var prefix := "[%d] " % (i + 1)
		var btn := Button.new()
		btn.text = prefix + str(ch.get("label", "..."))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(216, 15)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 6)

		var accent := _get_tone_color(tone)
		btn.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))

		var normal_st := StyleBoxFlat.new()
		normal_st.bg_color = Color(0.12, 0.14, 0.2, 0.92)
		normal_st.border_color = accent * Color(1, 1, 1, 0.55)
		normal_st.set_border_width_all(1)
		normal_st.border_width_left = 3
		normal_st.set_corner_radius_all(3)
		normal_st.content_margin_left = 5
		normal_st.content_margin_right = 4
		normal_st.content_margin_top = 2
		normal_st.content_margin_bottom = 2

		var hover_st := normal_st.duplicate() as StyleBoxFlat
		hover_st.bg_color = Color(accent.r * 0.28 + 0.12, accent.g * 0.28 + 0.12, accent.b * 0.28 + 0.16, 0.98)
		hover_st.border_color = accent

		btn.add_theme_stylebox_override("normal", normal_st)
		btn.add_theme_stylebox_override("hover", hover_st)
		btn.add_theme_stylebox_override("pressed", hover_st)
		btn.pressed.connect(_select_choice.bind(i))
		btn.mouse_entered.connect(func() -> void:
			_selected_choice_idx = i
			_refresh_choice_highlight()
		)
		_choice_vbox.add_child(btn)
		_choice_buttons.append(btn)

	_choice_panel.visible = true
	_refresh_choice_highlight()


func _get_tone_color(tone: String) -> Color:
	match tone:
		"positive":
			return Color(0.35, 0.92, 0.55)
		"negative":
			return Color(0.95, 0.32, 0.3)
		_:
			return Color(0.55, 0.78, 1.0)


func _move_choice_selection(step: int) -> void:
	if _choice_buttons.is_empty():
		return
	_selected_choice_idx = posmod(_selected_choice_idx + step, _choice_buttons.size())
	_refresh_choice_highlight()


func _refresh_choice_highlight() -> void:
	for i in range(_choice_buttons.size()):
		var btn := _choice_buttons[i]
		var tone := str(_active_choices[i].get("tone", "neutral"))
		var accent := _get_tone_color(tone)
		var st := btn.get_theme_stylebox("normal") as StyleBoxFlat
		if not st:
			continue
		if i == _selected_choice_idx:
			st.bg_color = Color(accent.r * 0.25 + 0.14, accent.g * 0.25 + 0.14, accent.b * 0.25 + 0.18, 0.98)
			st.border_color = accent
			btn.add_theme_color_override("font_color", Color(1.0, 1.0, 0.92))
		else:
			st.bg_color = Color(0.11, 0.13, 0.19, 0.9)
			st.border_color = accent * Color(1, 1, 1, 0.45)
			btn.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95))


func _select_choice(idx: int) -> void:
	if not _waiting_for_choice or idx < 0 or idx >= _active_choices.size():
		return
	SFX.play("ui_click", -2.0, 0.04)
	var choice: Dictionary = _active_choices[idx]
	_hide_choices()

	var cb = choice.get("callback", null)
	if cb is Callable and cb.is_valid():
		cb.call()

	var next_lines: Array = choice.get("next_lines", [])
	if not next_lines.is_empty():
		var insert_pos := current_dialog_index + 1
		for line_dict in next_lines:
			dialog_list.insert(insert_pos, line_dict)
			insert_pos += 1

	next_dialog()


func _hide_choices() -> void:
	_waiting_for_choice = false
	_active_choices = []
	_choice_buttons.clear()
	if _choice_panel:
		_choice_panel.visible = false
	if _choice_vbox:
		for child in _choice_vbox.get_children():
			child.queue_free()


func next_dialog() -> void:
	current_dialog_index += 1
	if current_dialog_index < dialog_list.size():
		show_current_dialog()
	else:
		end_dialog()


func end_dialog() -> void:
	if _is_closing:
		return
	_is_closing = true
	is_active = false
	is_typing = false
	_hide_choices()
	if _relation_badge:
		_relation_badge.visible = false

	var had_image := character_image.visible
	if had_image:
		fade_out_character_image()
		await get_tree().create_timer(fade_duration, true, false, true).timeout

	canvas_layer.visible = false
	dialog_list = []
	current_dialog_index = 0
	_is_closing = false
	textbox_end.emit()


func _on_skip_button_pressed() -> void:
	end_dialog()
