extends Node2D
## Root gameplay scene controller with map transition & screen fade support.

const DEFAULT_MAP_LIMITS := Rect2i(-13, 4, 92 * 16, 60 * 16)
const MAP_OFFSET := Vector2(-13, 4)

@onready var canvas_layer: CanvasLayer = $change_character/CanvasLayer
@onready var change_character: ChangeCharacterController = $change_character
@onready var village_npc: Node2D = get_node_or_null("CharacterBody2D")
@onready var han_char: BaseCharacter = get_node_or_null("player")
@onready var rein_char: BaseCharacter = get_node_or_null("Rein")

var can_open_menu: bool = true
var is_dialog_opened: bool = false
var is_transitioning_map: bool = false
var is_game_over: bool = false
var current_map_path: String = "res://scene/maps/main_map.tscn"
var current_map_limits: Rect2i = DEFAULT_MAP_LIMITS
var current_location_title: String = "Magician's Village"
var _last_spawn_position: Vector2 = Vector2(554, 323)
var _last_map_limits: Rect2i = DEFAULT_MAP_LIMITS
var character_locations: Dictionary = {}

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _location_label: Label
var _game_over_panel: Control


func _ready() -> void:
	y_sort_enabled = true
	canvas_layer.visible = false
	TextBox.textbox_start.connect(_is_dialog_started)
	TextBox.textbox_end.connect(_is_dialog_ended)

	_setup_transition_overlay()
	_setup_game_over_ui()
	if han_char:
		han_char.died.connect(_on_player_died)
		save_character_location(han_char, current_map_path, han_char.global_position, DEFAULT_MAP_LIMITS, "Magician's Village")
	if rein_char:
		rein_char.died.connect(_on_player_died)
		save_character_location(rein_char, current_map_path, rein_char.global_position, DEFAULT_MAP_LIMITS, "Magician's Village")
	Camera.set_limits_from_rect(DEFAULT_MAP_LIMITS)
	call_deferred("_maybe_play_prolog")


func _maybe_play_prolog() -> void:
	# Tunggu 1 frame agar NpcRelation.load_game() (call_deferred) selesai memuat save_data.json
	await get_tree().process_frame
	if not is_instance_valid(StoryManager):
		return
	if StoryManager.is_playing():
		return
	if not StoryManager.is_completed("story_prolog") and not StoryManager.has_flag("prolog_completed"):
		StoryManager.play("story_prolog")


func _get_char_key(ch: BaseCharacter) -> String:
	if ch == rein_char or (is_instance_valid(ch) and ch.name == "Rein"):
		return "Rein"
	return "Han"


func save_character_location(
	ch: BaseCharacter,
	map_path: String = "",
	pos: Vector2 = Vector2.INF,
	limits: Rect2i = Rect2i(),
	title: String = ""
) -> void:
	if not is_instance_valid(ch):
		return
	var base: BaseCharacter = ch.current_char if (ch is BaseForm and is_instance_valid(ch.current_char)) else ch
	var key := _get_char_key(base)
	var prev: Dictionary = character_locations.get(key, {})
	var resolved_map := map_path if map_path != "" else current_map_path
	var resolved_pos := pos if pos != Vector2.INF else base.global_position
	var resolved_limits := limits if limits.size != Vector2i.ZERO else current_map_limits
	var resolved_title := title if title != "" else (current_location_title if resolved_map == current_map_path else str(prev.get("location_title", "")))
	character_locations[key] = {
		"map_path": resolved_map,
		"position": resolved_pos,
		"map_limits": resolved_limits,
		"location_title": resolved_title,
	}


func get_character_location(ch: BaseCharacter) -> Dictionary:
	if not is_instance_valid(ch):
		return {
			"map_path": current_map_path,
			"position": Vector2(554, 323),
			"map_limits": DEFAULT_MAP_LIMITS,
			"location_title": "Magician's Village",
		}
	var base: BaseCharacter = ch.current_char if (ch is BaseForm and is_instance_valid(ch.current_char)) else ch
	var key := _get_char_key(base)
	if not character_locations.has(key):
		save_character_location(base, current_map_path, base.global_position, current_map_limits, current_location_title)
	return character_locations[key]


func refresh_inactive_character_visibility(active_base: BaseCharacter) -> void:
	var other: BaseCharacter = rein_char if active_base == han_char else han_char
	if not is_instance_valid(other):
		return
	var loc := get_character_location(other)
	var same_map: bool = str(loc.get("map_path", "")) == current_map_path
	if same_map:
		other.global_position = loc["position"]
		other.visible = true
		if other.collision:
			other.collision.disabled = false
	else:
		other.visible = false
		if other.collision:
			other.collision.disabled = true


func _setup_transition_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)

	_location_label = Label.new()
	_location_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_location_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_location_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_location_label.offset_top = 24
	_location_label.offset_bottom = 64
	_location_label.modulate.a = 0.0
	_location_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_location_label)


func _setup_game_over_ui() -> void:
	_game_over_panel = Control.new()
	_game_over_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_over_panel.visible = false
	_fade_layer.add_child(_game_over_panel)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.01, 0.02, 0.72)
	_game_over_panel.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_over_panel.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title := Label.new()
	title.text = "YOU DIED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.95, 0.2, 0.22))
	title.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.01))
	title.add_theme_constant_override("outline_size", 3)
	vbox.add_child(title)

	var btn_box := HBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 8)
	btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_box)

	var retry_btn := _make_game_over_button("Ulangi Map")
	retry_btn.pressed.connect(_on_retry_map_pressed)
	btn_box.add_child(retry_btn)

	var village_btn := _make_game_over_button("Kembali ke Desa")
	village_btn.pressed.connect(_on_respawn_village_pressed)
	btn_box.add_child(village_btn)


func _make_game_over_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.add_theme_font_size_override("font_size", 8)
	btn.custom_minimum_size = Vector2(76, 18)
	return btn


func _on_player_died() -> void:
	if is_game_over:
		return
	is_game_over = true
	can_open_menu = false
	canvas_layer.visible = false
	Engine.time_scale = 1.0
	CombatFX.set_screen_tint(Color(0, 0, 0, 0), 0.2)

	await get_tree().create_timer(0.6, true, false, true).timeout
	_game_over_panel.visible = true
	_game_over_panel.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_game_over_panel, "modulate:a", 1.0, 0.35)


func _on_retry_map_pressed() -> void:
	_respawn_at(current_map_path, _last_spawn_position, _last_map_limits, "")


func _on_respawn_village_pressed() -> void:
	_respawn_at("res://scene/maps/main_map.tscn", Vector2(554, 323), DEFAULT_MAP_LIMITS, "Magician's Village")


func _respawn_at(map_path: String, spawn_pos: Vector2, limits: Rect2i, title: String) -> void:
	_game_over_panel.visible = false
	is_game_over = false

	var active := _get_active_character()
	if is_instance_valid(han_char):
		han_char.revive(1.0)
	if is_instance_valid(rein_char):
		rein_char.revive(1.0)
	# Keep only the active character processing physics
	if is_instance_valid(change_character):
		var cur := change_character.get_current_character()
		if is_instance_valid(han_char) and cur != han_char:
			han_char.set_physics_process(false)
			han_char.can_move = false
		if is_instance_valid(rein_char) and cur != rein_char:
			rein_char.set_physics_process(false)
			rein_char.can_move = false
	elif is_instance_valid(active):
		active.revive(1.0)

	await transition_to_map(map_path, spawn_pos, limits, title)


## Smoothly fades out, swaps the active Map scene, moves the player to [param spawn_position],
## updates camera limits, and fades back in.
func transition_to_map(
	map_path: String,
	spawn_position: Vector2,
	map_limits: Rect2i = DEFAULT_MAP_LIMITS,
	location_title: String = ""
) -> void:
	if is_transitioning_map or not ResourceLoader.exists(map_path):
		return

	is_transitioning_map = true
	can_open_menu = false
	canvas_layer.visible = false
	_last_spawn_position = spawn_position
	_last_map_limits = map_limits

	var active_char := _get_active_character()
	if is_instance_valid(active_char):
		active_char.can_move = false
		active_char.velocity = Vector2.ZERO
		active_char.play_idle_animation()

	# Fade to black (ignore time_scale so Clock Up never freezes transitions)
	var fade_out := create_tween()
	fade_out.set_ignore_time_scale(true)
	fade_out.tween_property(_fade_rect, "color:a", 1.0, 0.35)
	await fade_out.finished

	# Reposition active character BEFORE instantiating the new map so newly added portals
	# at the old position (e.g. Ancient Ruins Y=24 overlapping Wilderness ToVillagePortal Y=36)
	# never accidentally fire body_entered during transition!
	if is_instance_valid(active_char):
		active_char.global_position = spawn_position
		if active_char is BaseForm and is_instance_valid(active_char.current_char):
			active_char.current_char.global_position = spawn_position

	# Swap Map node
	var old_map := get_node_or_null("Map")
	if old_map:
		old_map.name = "OldMap"
		old_map.queue_free()

	var packed_map := load(map_path) as PackedScene
	if packed_map:
		var new_map := packed_map.instantiate()
		new_map.name = "Map"
		new_map.position = MAP_OFFSET
		add_child(new_map)
		move_child(new_map, 0)
		current_map_path = map_path
		current_map_limits = map_limits
		if location_title != "":
			current_location_title = location_title

	var active_base: BaseCharacter = active_char.current_char if (active_char is BaseForm and is_instance_valid(active_char.current_char)) else active_char
	if is_instance_valid(active_base):
		save_character_location(active_base, current_map_path, spawn_position, map_limits, current_location_title)
		refresh_inactive_character_visibility(active_base)

	# Show village companion NPC only inside the village
	if is_instance_valid(village_npc):
		var in_village := map_path.ends_with("main_map.tscn")
		village_npc.visible = in_village
		village_npc.set_physics_process(in_village)
		if village_npc.has_node("CollisionShape2D"):
			village_npc.get_node("CollisionShape2D").disabled = not in_village

	Camera.set_limits_from_rect(map_limits)

	# Fade back in
	var fade_in := create_tween()
	fade_in.set_ignore_time_scale(true)
	fade_in.tween_property(_fade_rect, "color:a", 0.0, 0.35)
	await fade_in.finished

	if is_instance_valid(active_char):
		active_char.can_move = true
	can_open_menu = true
	is_transitioning_map = false

	if location_title != "":
		_show_location_banner(location_title)


## Switches map scene when switching between Han and Reinhard who are in different maps.
func transition_for_character_switch(from_char: BaseCharacter, to_char: BaseCharacter) -> void:
	if is_transitioning_map or not is_instance_valid(to_char):
		return
	var to_loc := get_character_location(to_char)
	var target_map: String = str(to_loc.get("map_path", current_map_path))
	var target_pos: Vector2 = to_loc.get("position", to_char.global_position)
	var target_limits: Rect2i = to_loc.get("map_limits", DEFAULT_MAP_LIMITS)
	var target_title: String = str(to_loc.get("location_title", ""))
	if not ResourceLoader.exists(target_map):
		return

	is_transitioning_map = true
	can_open_menu = false
	canvas_layer.visible = false
	_last_spawn_position = target_pos
	_last_map_limits = target_limits

	var fade_out := create_tween()
	fade_out.set_ignore_time_scale(true)
	fade_out.tween_property(_fade_rect, "color:a", 1.0, 0.3)
	await fade_out.finished

	if is_instance_valid(from_char):
		from_char.visible = false
		if from_char.collision:
			from_char.collision.disabled = true

	to_char.global_position = target_pos
	to_char.visible = true
	if to_char.collision:
		to_char.collision.disabled = false

	var old_map := get_node_or_null("Map")
	if old_map:
		old_map.name = "OldMap"
		old_map.queue_free()

	var packed_map := load(target_map) as PackedScene
	if packed_map:
		var new_map := packed_map.instantiate()
		new_map.name = "Map"
		new_map.position = MAP_OFFSET
		add_child(new_map)
		move_child(new_map, 0)
		current_map_path = target_map
		current_map_limits = target_limits
		if target_title != "":
			current_location_title = target_title

	if is_instance_valid(village_npc):
		var in_village := target_map.ends_with("main_map.tscn")
		village_npc.visible = in_village
		village_npc.set_physics_process(in_village)
		if village_npc.has_node("CollisionShape2D"):
			village_npc.get_node("CollisionShape2D").disabled = not in_village

	var cam := Camera.get_camera()
	if cam:
		cam.reparent(to_char, false)
		cam.position = Camera.default_position
		cam.make_current()
	Camera.set_limits_from_rect(target_limits)

	var fade_in := create_tween()
	fade_in.set_ignore_time_scale(true)
	fade_in.tween_property(_fade_rect, "color:a", 0.0, 0.3)
	await fade_in.finished

	can_open_menu = true
	is_transitioning_map = false

	if target_title != "":
		var who := "Reinhard" if _get_char_key(to_char) == "Rein" else "Han"
		_show_location_banner("%s · %s" % [who, target_title])


func _show_location_banner(title: String) -> void:
	_location_label.text = title
	var tween := create_tween()
	tween.tween_property(_location_label, "modulate:a", 1.0, 0.35)
	tween.tween_interval(1.6)
	tween.tween_property(_location_label, "modulate:a", 0.0, 0.5)


func _get_active_character() -> BaseCharacter:
	if is_instance_valid(change_character) and is_instance_valid(change_character.current_char):
		var base := change_character.current_char
		if base.is_transformed and is_instance_valid(base.get_current_form()):
			return base.get_current_form() as BaseCharacter
		return base
	return get_node_or_null("player") as BaseCharacter


func _is_dialog_started() -> void:
	is_dialog_opened = true
	canvas_layer.visible = false


func _is_dialog_ended() -> void:
	is_dialog_opened = false


func _process(_delta: float) -> void:
	if can_open_menu and not is_dialog_opened and not is_transitioning_map and not is_game_over:
		if Input.is_action_just_pressed("change_char"):
			canvas_layer.visible = true
		elif Input.is_action_just_released("change_char"):
			canvas_layer.visible = false
