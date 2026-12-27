extends CanvasLayer
class_name HealthHUD
## Minimalist, compact RPG Health HUD (top-left).
##
## Tracks the active character/form with a thin beveled HP bar, subtle glossy highlight,
## delayed damage trail, theme-colored emblem, and low-HP pulse.

@onready var change_character: Control = get_node_or_null("../change_character")

var _tracked_display: BaseCharacter = null
var _tracked_hp_source: BaseCharacter = null
var _displayed_ratio: float = 1.0
var _trail_ratio: float = 1.0
var _stamina_ratio: float = 1.0
var _stamina_trail_ratio: float = 1.0
var _pulse_time: float = 0.0
var _stamina_pulse_time: float = 0.0

var _emblem: ColorRect
var _name_label: Label
var _hp_value_label: Label
var _hp_trail: ColorRect
var _hp_fill: ColorRect
var _stamina_trail: ColorRect
var _stamina_fill: ColorRect
var _stamina_value_label: Label
var _gold_hud_label: Label
var _day_hud_label: Label
var _quest_hud_label: Label

var _skill_bar_holder: Control
var _skill_slots: Dictionary = {}  # slot_key -> {box, name_lbl, cd_fill, accent}

const BAR_WIDTH: float = 84.0
const BAR_HEIGHT: float = 5.0
const STAMINA_BAR_HEIGHT: float = 4.0
const SKILL_SLOT_W: float = 42.0
const SKILL_SLOT_H: float = 16.0


func _ready() -> void:
	layer = 20
	_build_ui()
	if not PlayerInventory.gold_changed.is_connected(_on_gold_changed):
		PlayerInventory.gold_changed.connect(_on_gold_changed)
	if not NpcRelation.day_changed.is_connected(_on_day_changed):
		NpcRelation.day_changed.connect(_on_day_changed)
	if not NpcRelation.quest_updated.is_connected(_on_quest_updated):
		NpcRelation.quest_updated.connect(_on_quest_updated)
	_on_gold_changed(PlayerInventory.gold, 0)
	_on_day_changed(NpcRelation.current_day)
	_on_quest_updated(NpcRelation.active_request)

	if change_character:
		if change_character.has_signal("character_changed"):
			change_character.character_changed.connect(_on_character_changed)
		if change_character.get("current_char") is BaseCharacter:
			set_character(change_character.current_char)
	else:
		var fallback := get_node_or_null("../player") as BaseCharacter
		if fallback:
			set_character(fallback)


func _build_ui() -> void:
	var root_box := VBoxContainer.new()
	root_box.position = Vector2(8, 7)
	root_box.add_theme_constant_override("separation", 2)
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_box)

	# Slim top row: [theme dot] [name] ... [hp number]
	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(BAR_WIDTH, 9)
	header.add_theme_constant_override("separation", 3)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.add_child(header)

	var dot_holder := CenterContainer.new()
	dot_holder.custom_minimum_size = Vector2(5, 8)
	header.add_child(dot_holder)

	_emblem = ColorRect.new()
	_emblem.custom_minimum_size = Vector2(4, 4)
	_emblem.color = Color(0.4, 0.88, 1.0)
	dot_holder.add_child(_emblem)

	_name_label = Label.new()
	_name_label.text = "Han"
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.add_theme_font_size_override("font_size", 6)
	_name_label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	_name_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_name_label.add_theme_constant_override("outline_size", 2)
	header.add_child(_name_label)

	_hp_value_label = Label.new()
	_hp_value_label.text = "100"
	_hp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_value_label.add_theme_font_size_override("font_size", 6)
	_hp_value_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.96))
	_hp_value_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_hp_value_label.add_theme_constant_override("outline_size", 2)
	header.add_child(_hp_value_label)

	# Razor-thin beveled HP bar
	var bar_frame := Panel.new()
	bar_frame.custom_minimum_size = Vector2(BAR_WIDTH + 2, BAR_HEIGHT + 2)
	bar_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.06, 0.07, 0.1, 0.85)
	frame_style.border_color = Color(0.28, 0.32, 0.42, 0.9)
	frame_style.set_border_width_all(1)
	frame_style.set_corner_radius_all(1)
	bar_frame.add_theme_stylebox_override("panel", frame_style)
	root_box.add_child(bar_frame)

	_hp_trail = ColorRect.new()
	_hp_trail.position = Vector2(1, 1)
	_hp_trail.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	_hp_trail.color = Color(1.0, 0.88, 0.4, 0.9)
	bar_frame.add_child(_hp_trail)

	_hp_fill = ColorRect.new()
	_hp_fill.position = Vector2(1, 1)
	_hp_fill.size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	_hp_fill.color = Color(0.25, 0.85, 0.48, 1.0)
	bar_frame.add_child(_hp_fill)

	# Subtle 1px top sheen for a crisp modern look
	var sheen := ColorRect.new()
	sheen.position = Vector2(1, 1)
	sheen.size = Vector2(BAR_WIDTH, 1)
	sheen.color = Color(1.0, 1.0, 1.0, 0.28)
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_frame.add_child(sheen)

	# Sleek Stamina bar directly below HP bar
	var st_frame := Panel.new()
	st_frame.custom_minimum_size = Vector2(BAR_WIDTH + 2, STAMINA_BAR_HEIGHT + 2)
	st_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st_style := StyleBoxFlat.new()
	st_style.bg_color = Color(0.05, 0.06, 0.09, 0.85)
	st_style.border_color = Color(0.26, 0.3, 0.38, 0.9)
	st_style.set_border_width_all(1)
	st_style.set_corner_radius_all(1)
	st_frame.add_theme_stylebox_override("panel", st_style)
	root_box.add_child(st_frame)

	_stamina_trail = ColorRect.new()
	_stamina_trail.position = Vector2(1, 1)
	_stamina_trail.size = Vector2(BAR_WIDTH, STAMINA_BAR_HEIGHT)
	_stamina_trail.color = Color(1.0, 0.96, 0.72, 0.85)
	st_frame.add_child(_stamina_trail)

	_stamina_fill = ColorRect.new()
	_stamina_fill.position = Vector2(1, 1)
	_stamina_fill.size = Vector2(BAR_WIDTH, STAMINA_BAR_HEIGHT)
	_stamina_fill.color = Color(0.95, 0.78, 0.22, 1.0)
	st_frame.add_child(_stamina_fill)

	var st_sheen := ColorRect.new()
	st_sheen.position = Vector2(1, 1)
	st_sheen.size = Vector2(BAR_WIDTH, 1)
	st_sheen.color = Color(1.0, 1.0, 1.0, 0.24)
	st_sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st_frame.add_child(st_sheen)

	var st_footer := HBoxContainer.new()
	st_footer.custom_minimum_size = Vector2(BAR_WIDTH, 7)
	st_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.add_child(st_footer)

	var st_tag := Label.new()
	st_tag.text = "ST"
	st_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_tag.add_theme_font_size_override("font_size", 5)
	st_tag.add_theme_color_override("font_color", Color(0.95, 0.84, 0.42))
	st_tag.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	st_tag.add_theme_constant_override("outline_size", 2)
	st_footer.add_child(st_tag)

	_stamina_value_label = Label.new()
	_stamina_value_label.text = "100"
	_stamina_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stamina_value_label.add_theme_font_size_override("font_size", 5)
	_stamina_value_label.add_theme_color_override("font_color", Color(0.92, 0.9, 0.78))
	_stamina_value_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_stamina_value_label.add_theme_constant_override("outline_size", 2)
	st_footer.add_child(_stamina_value_label)

	# Compact Gold & Inventory hotkey row
	var eco_row := HBoxContainer.new()
	eco_row.custom_minimum_size = Vector2(BAR_WIDTH, 8)
	eco_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.add_child(eco_row)

	_gold_hud_label = Label.new()
	_gold_hud_label.text = "%d G" % PlayerInventory.gold
	_gold_hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gold_hud_label.add_theme_font_size_override("font_size", 6)
	_gold_hud_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	_gold_hud_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_gold_hud_label.add_theme_constant_override("outline_size", 2)
	eco_row.add_child(_gold_hud_label)

	var bag_hint := Label.new()
	bag_hint.text = "[E] Dash [Q] Dodge [R] Parry [I] Tas"
	bag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bag_hint.add_theme_font_size_override("font_size", 5)
	bag_hint.add_theme_color_override("font_color", Color(0.75, 0.85, 0.98))
	bag_hint.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	bag_hint.add_theme_constant_override("outline_size", 2)
	eco_row.add_child(bag_hint)

	_day_hud_label = Label.new()
	_day_hud_label.text = "Hari 1 · [F5] Save"
	_day_hud_label.add_theme_font_size_override("font_size", 5)
	_day_hud_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
	_day_hud_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_day_hud_label.add_theme_constant_override("outline_size", 2)
	root_box.add_child(_day_hud_label)

	_quest_hud_label = Label.new()
	_quest_hud_label.text = ""
	_quest_hud_label.visible = false
	_quest_hud_label.add_theme_font_size_override("font_size", 5)
	_quest_hud_label.add_theme_color_override("font_color", Color(0.55, 0.96, 1.0))
	_quest_hud_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_quest_hud_label.add_theme_constant_override("outline_size", 2)
	root_box.add_child(_quest_hud_label)

	_build_skill_bar()


func _build_skill_bar() -> void:
	_skill_bar_holder = CenterContainer.new()
	_skill_bar_holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_skill_bar_holder.offset_top = -24
	_skill_bar_holder.offset_bottom = -6
	_skill_bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_bar_holder.visible = false
	add_child(_skill_bar_holder)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_bar_holder.add_child(hbox)

	var defs := [
		["skill_1", "Z"],
		["skill_2", "X"],
		["skill_3", "C"],
		["ultimate", "V"],
		["skill_5", "B"],
	]
	for d in defs:
		var slot_key: String = d[0]
		var key_char: String = d[1]

		var box := Panel.new()
		box.custom_minimum_size = Vector2(SKILL_SLOT_W, SKILL_SLOT_H)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.06, 0.07, 0.11, 0.84)
		st.border_color = Color(0.32, 0.36, 0.48, 0.9)
		st.set_border_width_all(1)
		st.set_corner_radius_all(2)
		box.add_theme_stylebox_override("panel", st)
		hbox.add_child(box)

		var accent := ColorRect.new()
		accent.position = Vector2(1, 1)
		accent.size = Vector2(SKILL_SLOT_W - 2, 1.5)
		accent.color = Color(0.4, 0.88, 1.0)
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(accent)

		var cd_fill := ColorRect.new()
		cd_fill.position = Vector2(1, 1)
		cd_fill.size = Vector2(0, SKILL_SLOT_H - 2)
		cd_fill.color = Color(0.02, 0.02, 0.04, 0.72)
		cd_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(cd_fill)

		var key_lbl := Label.new()
		key_lbl.text = key_char
		key_lbl.position = Vector2(3, 3)
		key_lbl.add_theme_font_size_override("font_size", 6)
		key_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
		key_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.05))
		key_lbl.add_theme_constant_override("outline_size", 2)
		box.add_child(key_lbl)

		var name_lbl := Label.new()
		name_lbl.text = slot_key
		name_lbl.position = Vector2(11, 4)
		name_lbl.size = Vector2(SKILL_SLOT_W - 13, 10)
		name_lbl.clip_text = true
		name_lbl.add_theme_font_size_override("font_size", 5)
		name_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
		box.add_child(name_lbl)

		_skill_slots[slot_key] = {
			"box": box,
			"name_lbl": name_lbl,
			"cd_fill": cd_fill,
			"accent": accent,
		}


## Binds the HUD to [param character] (supports both base characters and [BaseForm]s).
func set_character(character: BaseCharacter) -> void:
	if is_instance_valid(_tracked_hp_source):
		if _tracked_hp_source.health_changed.is_connected(_on_health_changed):
			_tracked_hp_source.health_changed.disconnect(_on_health_changed)
		if _tracked_hp_source.stamina_changed.is_connected(_on_stamina_changed):
			_tracked_hp_source.stamina_changed.disconnect(_on_stamina_changed)

	_tracked_display = character
	if not is_instance_valid(character):
		return

	if character is BaseForm and is_instance_valid(character.current_char):
		_tracked_hp_source = character.current_char
		_name_label.text = "%s · %s" % [_format_char_name(character.current_char), character.name]
	else:
		_tracked_hp_source = character
		_name_label.text = _format_char_name(character)

	_emblem.color = character.get_theme_color()

	if character is BaseForm:
		_skill_bar_holder.visible = true
		var form := character as BaseForm
		var names: Dictionary = form.get_skill_names()
		for slot_key in _skill_slots:
			var info: Dictionary = _skill_slots[slot_key]
			var box: Panel = info["box"]
			if names.has(slot_key):
				box.visible = true
				info["name_lbl"].text = str(names.get(slot_key, slot_key))
				info["accent"].color = form.get_skill_slot_color(slot_key)
			else:
				box.visible = false
	else:
		_skill_bar_holder.visible = false

	if is_instance_valid(_tracked_hp_source):
		if not _tracked_hp_source.health_changed.is_connected(_on_health_changed):
			_tracked_hp_source.health_changed.connect(_on_health_changed)
		if not _tracked_hp_source.stamina_changed.is_connected(_on_stamina_changed):
			_tracked_hp_source.stamina_changed.connect(_on_stamina_changed)
		var ratio := clampf(_tracked_hp_source.health / BaseCharacter.MAX_HEALTH, 0.0, 1.0)
		_displayed_ratio = ratio
		_trail_ratio = ratio
		_apply_bar_visuals(_tracked_hp_source.health, BaseCharacter.MAX_HEALTH)

		var st_ratio := clampf(_tracked_hp_source.stamina / BaseCharacter.MAX_STAMINA, 0.0, 1.0)
		_stamina_ratio = st_ratio
		_stamina_trail_ratio = st_ratio
		_apply_stamina_visuals(_tracked_hp_source.stamina, BaseCharacter.MAX_STAMINA)


## Forces an immediate refresh of the HUD from the tracked character.
func refresh() -> void:
	if is_instance_valid(_tracked_hp_source):
		_on_health_changed(_tracked_hp_source.health, BaseCharacter.MAX_HEALTH)
		_on_stamina_changed(_tracked_hp_source.stamina, BaseCharacter.MAX_STAMINA)


func _on_character_changed(new_player: BaseCharacter) -> void:
	set_character(new_player)


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	var target_ratio := clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	_displayed_ratio = target_ratio
	if _trail_ratio < _displayed_ratio:
		_trail_ratio = _displayed_ratio
	_apply_bar_visuals(current_hp, max_hp)


func _on_stamina_changed(current_stamina: float, max_stamina: float) -> void:
	var target_ratio := clampf(current_stamina / maxf(1.0, max_stamina), 0.0, 1.0)
	_stamina_ratio = target_ratio
	if _stamina_trail_ratio < _stamina_ratio:
		_stamina_trail_ratio = _stamina_ratio
	_apply_stamina_visuals(current_stamina, max_stamina)


func _on_gold_changed(new_gold: int, _delta: int) -> void:
	if _gold_hud_label:
		_gold_hud_label.text = "%d G" % new_gold


func _on_day_changed(new_day: int) -> void:
	if _day_hud_label:
		_day_hud_label.text = "Hari %d · [F5] Save" % new_day


func _on_quest_updated(quest: Dictionary) -> void:
	if not _quest_hud_label:
		return
	if quest.is_empty():
		_quest_hud_label.visible = false
		return
	var prog: int = int(quest.get("progress", 0))
	var tgt: int = int(quest.get("target_count", 2))
	var giver: String = str(quest.get("npc_id", "NPC"))
	if prog >= tgt:
		_quest_hud_label.text = "Misi Selesai! Lapor ke %s" % giver
		_quest_hud_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.58))
	else:
		_quest_hud_label.text = "Misi %s: %d/%d" % [giver, prog, tgt]
		_quest_hud_label.add_theme_color_override("font_color", Color(0.55, 0.96, 1.0))
	_quest_hud_label.visible = true


func _process(delta: float) -> void:
	var real_delta := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	if _trail_ratio > _displayed_ratio:
		_trail_ratio = move_toward(_trail_ratio, _displayed_ratio, 0.45 * real_delta)
		_hp_trail.size.x = BAR_WIDTH * _trail_ratio

	if _stamina_trail_ratio > _stamina_ratio:
		_stamina_trail_ratio = move_toward(_stamina_trail_ratio, _stamina_ratio, 0.55 * real_delta)
		_stamina_trail.size.x = BAR_WIDTH * _stamina_trail_ratio

	if _displayed_ratio <= 0.30 and _displayed_ratio > 0.0:
		_pulse_time += real_delta * 7.0
		var p := 0.78 + 0.22 * sin(_pulse_time)
		_hp_fill.color = Color(0.96 * p, 0.2 * p, 0.22 * p, 1.0)

	var is_draining := _tracked_display is BaseForm and (_tracked_display as BaseForm).is_stamina_draining()
	if is_draining and _stamina_ratio > 0.0:
		_stamina_pulse_time += real_delta * 9.0
		var sp := 0.8 + 0.2 * sin(_stamina_pulse_time)
		_stamina_fill.color = Color(0.25 * sp, 0.88 * sp, 1.0, 1.0)
	elif _stamina_ratio <= 0.20 and _stamina_ratio > 0.0:
		_stamina_pulse_time += real_delta * 8.0
		var sp := 0.78 + 0.22 * sin(_stamina_pulse_time)
		_stamina_fill.color = Color(0.96 * sp, 0.42 * sp, 0.18 * sp, 1.0)

	if _skill_bar_holder.visible and _tracked_display is BaseForm:
		var form := _tracked_display as BaseForm
		for slot_key in _skill_slots:
			var info: Dictionary = _skill_slots[slot_key]
			var ratio := form.get_cooldown_ratio(slot_key)
			var cd_rect: ColorRect = info["cd_fill"]
			cd_rect.size.x = (SKILL_SLOT_W - 2.0) * ratio
			var locked := form.is_skill_locked(slot_key)
			var cost := form.get_skill_stamina_cost(slot_key)
			var can_afford := cost <= 0.0 or form.has_stamina(cost)
			var box: Panel = info["box"]
			if locked:
				box.modulate = Color(0.42, 0.46, 0.55, 0.72)
			elif not can_afford:
				box.modulate = Color(0.72, 0.65, 0.58, 0.85)
			else:
				box.modulate = Color.WHITE


func _apply_bar_visuals(current_hp: float, _max_hp: float) -> void:
	_hp_fill.size.x = BAR_WIDTH * _displayed_ratio
	_hp_trail.size.x = BAR_WIDTH * _trail_ratio
	_hp_value_label.text = str(int(ceil(current_hp)))

	if _displayed_ratio > 0.5:
		_hp_fill.color = Color(0.25, 0.85, 0.48, 1.0)
	elif _displayed_ratio > 0.30:
		_hp_fill.color = Color(0.95, 0.7, 0.18, 1.0)
	else:
		_hp_fill.color = Color(0.94, 0.22, 0.24, 1.0)


func _apply_stamina_visuals(current_stamina: float, _max_stamina: float) -> void:
	_stamina_fill.size.x = BAR_WIDTH * _stamina_ratio
	_stamina_trail.size.x = BAR_WIDTH * _stamina_trail_ratio
	_stamina_value_label.text = str(int(ceil(current_stamina)))

	var is_draining := _tracked_display is BaseForm and (_tracked_display as BaseForm).is_stamina_draining()
	if is_draining:
		_stamina_fill.color = Color(0.25, 0.88, 1.0, 1.0)
	elif _stamina_ratio > 0.20:
		_stamina_fill.color = Color(0.95, 0.78, 0.22, 1.0)
	else:
		_stamina_fill.color = Color(0.95, 0.44, 0.18, 1.0)


func _format_char_name(ch: BaseCharacter) -> String:
	if ch.name == "player":
		return "Han"
	return ch.name
