extends Node
## Global Story Mode Manager autoload (`StoryManager`).
##
## Mengelola pendaftaran, eksekusi, flag persisten, status selesai, HUD objektif,
## banner chapter sinematik, dan screen fade untuk semua script `extends StoryMode`.
##
## Contoh penggunaan:
##   StoryManager.play("story_ch1_awakening")
##   StoryManager.play("res://scripts/src/stories/story_ch1_awakening.gd")
##   if StoryManager.is_completed("story_ch1_awakening"): ...

signal story_started(story_id: String)
signal story_completed(story_id: String)
signal story_aborted(story_id: String)
signal flag_changed(key: String, value: Variant)
signal objective_changed(text: String)
signal npc_state_changed(npc_name: String, state_name: String, config: Dictionary)
signal world_state_changed(key: String, value: Variant)
signal npc_interacted(npc_name: String, npc: BaseNpc)

## Folder default tempat seluruh script `extends StoryMode` otomatis didaftarkan saat startup.
const STORIES_DIR: String = "res://scripts/src/stories"

var _registry: Dictionary = {}        # story_id -> script_path (String)
var _completed: Dictionary = {}       # story_id -> true
var _flags: Dictionary = {}           # key -> Variant
var _npc_states: Dictionary = {}      # npc_name -> Dictionary (state, map_path, home_pos, facing, visible, lock_ai, dialog_override, trigger_story, activity_role)
var _world_states: Dictionary = {}    # key -> Variant (hasil akhir story ke state dunia)
var _active_story: StoryMode = null
var _current_objective: String = ""

# Dedicated cinematic overlay UI (fade, chapter banner, objective tracker)
var _ui_layer: CanvasLayer
var _fade_rect: ColorRect
var _banner_box: CenterContainer
var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_subtitle: Label
var _objective_panel: PanelContainer
var _objective_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_story_ui()
	scan_stories_directory(STORIES_DIR)


# ---------------------------------------------------------------------------
# Auto-Discovery & Registry
# ---------------------------------------------------------------------------

## Memindai folder (default `res://scripts/src/stories`) dan mendaftarkan semua `.gd`
## berdasarkan nama file (tanpa ekstensi) sebagai `story_id`.
func scan_stories_directory(dir_path: String = STORIES_DIR) -> void:
	var dir := DirAccess.open(dir_path)
	if not dir:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".gd") and not fname.begins_with("_"):
			var full_path := dir_path.path_join(fname)
			var sid := fname.get_basename()
			_registry[sid] = full_path
		fname = dir.get_next()
	dir.list_dir_end()


## Daftarkan story secara manual dengan `story_id` kustom.
func register_story(story_id: String, script_path: String) -> void:
	_registry[story_id] = script_path


## Mengembalikan daftar semua `story_id` yang terdaftar.
func list_registered_stories() -> Array[String]:
	var out: Array[String] = []
	for k in _registry.keys():
		out.append(str(k))
	out.sort()
	return out


# ---------------------------------------------------------------------------
# Menjalankan & Mengontrol Story
# ---------------------------------------------------------------------------

## Menjalankan story berdasarkan `story_id` terdaftar ATAU path script langsung (`res://...gd`).
## Mengembalikan `true` jika story berhasil dimulai.
func play(story_id_or_path: String, force: bool = false) -> bool:
	if is_playing():
		push_warning("StoryManager: tidak bisa memulai '%s' karena '%s' masih berjalan." % [
			story_id_or_path, _active_story.get_resolved_id()
		])
		return false

	var script_path := story_id_or_path
	if not script_path.begins_with("res://"):
		if _registry.has(story_id_or_path):
			script_path = str(_registry[story_id_or_path])
		else:
			# Coba scan ulang kalau file baru ditambahkan
			scan_stories_directory(STORIES_DIR)
			if _registry.has(story_id_or_path):
				script_path = str(_registry[story_id_or_path])
			else:
				push_error("StoryManager: story '%s' tidak ditemukan di registry maupun '%s'." % [story_id_or_path, STORIES_DIR])
				return false

	var script_res := load(script_path) as GDScript
	if not script_res:
		push_error("StoryManager: gagal memuat script '%s'." % script_path)
		return false

	return play_script(script_res, force)


## Menjalankan story dari resource `GDScript` yang sudah di-preload / di-load.
func play_script(story_script: GDScript, force: bool = false) -> bool:
	if is_playing() or not story_script:
		return false

	var instance = story_script.new()
	if not (instance is StoryMode):
		push_error("StoryManager: script '%s' harus meng-extend StoryMode!" % story_script.resource_path)
		if instance is Node:
			instance.queue_free()
		return false

	var story := instance as StoryMode
	if not force and not story.can_start():
		story.queue_free()
		return false

	_active_story = story
	add_child(story)

	var sid := story.get_resolved_id()
	story.story_started.connect(func(id: String): story_started.emit(id))
	story.story_finished.connect(_on_active_story_ended.bind(true))
	story.story_aborted.connect(_on_active_story_ended.bind(false))

	story.call_deferred("run_story")
	return true


func _on_active_story_ended(sid: String, completed_normally: bool) -> void:
	if is_instance_valid(_active_story):
		_active_story.queue_free()
	_active_story = null
	if completed_normally:
		story_completed.emit(sid)
	else:
		story_aborted.emit(sid)


## Membatalkan story yang sedang aktif (jika ada).
func abort_current() -> void:
	if is_instance_valid(_active_story):
		_active_story.abort()


## Apakah saat ini ada story yang sedang berjalan?
func is_playing() -> bool:
	return is_instance_valid(_active_story) and _active_story.is_running


## Mengembalikan instance `StoryMode` yang sedang berjalan (atau `null`).
func get_active_story() -> StoryMode:
	return _active_story if is_instance_valid(_active_story) else null


# ---------------------------------------------------------------------------
# Status Selesai, Flags & Save/Load
# ---------------------------------------------------------------------------

## Menandai sebuah story sebagai selesai.
func mark_completed(story_id: String, auto_save: bool = true) -> void:
	if story_id == "":
		return
	_completed[story_id] = true
	if auto_save and is_instance_valid(NpcRelation):
		NpcRelation.save_game(false)


## Cek apakah `story_id` sudah pernah diselesaikan.
func is_completed(story_id: String) -> bool:
	return bool(_completed.get(story_id, false))


## Mengembalikan daftar semua `story_id` yang sudah selesai.
func get_completed_stories() -> Array[String]:
	var out: Array[String] = []
	for k in _completed.keys():
		if _completed[k]:
			out.append(str(k))
	return out


## Set story flag persisten (mis. `"met_venuz"`, `"saved_village"`, `"chosen_path"`).
func set_flag(key: String, value: Variant = true) -> void:
	_flags[key] = value
	flag_changed.emit(key, value)


## Ambil nilai story flag.
func get_flag(key: String, default: Variant = false) -> Variant:
	return _flags.get(key, default)


## Cek apakah story flag bernilai truthy.
func has_flag(key: String) -> bool:
	return bool(_flags.get(key, false))


## Hapus satu flag.
func clear_flag(key: String) -> void:
	_flags.erase(key)


## Reset seluruh progres story & flags (berguna untuk New Game).
func reset_all_progress() -> void:
	abort_current()
	_completed.clear()
	_flags.clear()
	_npc_states.clear()
	_world_states.clear()
	clear_objective()


## Ekspor data untuk disimpan di `NpcRelation.save_game()`.
func export_save_data() -> Dictionary:
	return {
		"completed": _completed.duplicate(true),
		"flags": _flags.duplicate(true),
		"npc_states": _npc_states.duplicate(true),
		"world_states": _world_states.duplicate(true),
	}


## Muat data dari `NpcRelation.load_game()`.
func import_save_data(data: Dictionary) -> void:
	if data.get("completed") is Dictionary:
		_completed = data["completed"].duplicate(true)
	if data.get("flags") is Dictionary:
		_flags = data["flags"].duplicate(true)
	if data.get("npc_states") is Dictionary:
		_npc_states = data["npc_states"].duplicate(true)
	if data.get("world_states") is Dictionary:
		_world_states = data["world_states"].duplicate(true)
	call_deferred("apply_all_npc_states_in_scene")


# ---------------------------------------------------------------------------
# World State & Outcome Bundle (Hasil Akhir Story -> State Game)
# ---------------------------------------------------------------------------

## Simpan state dunia persisten (mis. `"village_status": "alert"`, `"ruins_unlocked": true`).
func set_world_state(key: String, value: Variant) -> void:
	_world_states[key] = value
	world_state_changed.emit(key, value)


## Baca state dunia.
func get_world_state(key: String, default: Variant = null) -> Variant:
	return _world_states.get(key, default)


## Cek apakah state dunia bernilai truthy.
func has_world_state(key: String) -> bool:
	return bool(_world_states.get(key, false))


## Terapkan paket hasil akhir story sekaligus:
## `{ "flags": {}, "world_state": {}, "npc_states": {}, "relations": {}, "gold": 0, "items": {}, "next_story": "" }`
func apply_story_outcome(outcome: Dictionary, auto_save: bool = true) -> void:
	if outcome.get("flags") is Dictionary:
		for k in outcome["flags"]:
			set_flag(str(k), outcome["flags"][k])

	if outcome.get("world_state") is Dictionary:
		for k in outcome["world_state"]:
			set_world_state(str(k), outcome["world_state"][k])

	if outcome.get("npc_states") is Dictionary:
		for npc_key in outcome["npc_states"]:
			var cfg = outcome["npc_states"][npc_key]
			if cfg is Dictionary:
				var st_name := str(cfg.get("state", "normal"))
				set_npc_state(str(npc_key), st_name, cfg, false)
			elif cfg is String:
				set_npc_state(str(npc_key), cfg, {}, false)

	if outcome.get("relations") is Dictionary and is_instance_valid(NpcRelation):
		for npc_key in outcome["relations"]:
			var rel_val = outcome["relations"][npc_key]
			if rel_val is Dictionary:
				NpcRelation.change_score(str(npc_key), int(rel_val.get("delta", 0)), false, str(rel_val.get("memory", "")))
			else:
				NpcRelation.change_score(str(npc_key), int(rel_val), false, "")

	if outcome.has("gold") and is_instance_valid(PlayerInventory):
		var g := int(outcome["gold"])
		if g > 0:
			PlayerInventory.add_gold(g)

	if outcome.get("items") is Dictionary and is_instance_valid(PlayerInventory):
		for item_id in outcome["items"]:
			PlayerInventory.add_item(str(item_id), int(outcome["items"][item_id]))

	if auto_save and is_instance_valid(NpcRelation):
		NpcRelation.save_game(false)

	var next_id := str(outcome.get("next_story", ""))
	if next_id != "":
		call_deferred("play", next_id)


# ---------------------------------------------------------------------------
# NPC Lookup, Live Directing & Persistent NPC State
# ---------------------------------------------------------------------------

## Dipanggil oleh `VillageNpc._interact_with_player()` saat player berbicara dengan NPC.
func notify_npc_interacted(npc_name: String, npc: BaseNpc) -> void:
	npc_interacted.emit(npc_name, npc)


## Mengembalikan semua `BaseNpc` di scene aktif saat ini.
func get_all_npcs() -> Array[BaseNpc]:
	var result: Array[BaseNpc] = []
	var root := get_tree().current_scene
	if not root:
		return result
	_collect_npcs_recursive(root, result)
	return result


func _collect_npcs_recursive(node: Node, out: Array[BaseNpc]) -> void:
	if node is BaseNpc:
		out.append(node as BaseNpc)
	for child in node.get_children():
		_collect_npcs_recursive(child, out)


## Cari NPC di scene/map aktif berdasarkan `npc_name` (case-insensitive) atau nama Node.
func find_npc(npc_name_or_node: String) -> BaseNpc:
	var needle := npc_name_or_node.strip_edges().to_lower()
	if needle == "":
		return null
	for npc in get_all_npcs():
		if npc is VillageNpc and (npc as VillageNpc).npc_name.to_lower() == needle:
			return npc
		if npc.name.to_lower() == needle:
			return npc
	return null


func _get_current_map_path() -> String:
	var root := get_tree().current_scene
	if root and "current_map_path" in root:
		return str(root.current_map_path)
	return ""


## Ubah state persisten NPC (posisi/map baru, arah hadap, visibility, lock_ai, dialog, trigger story).
## Perubahan langsung diterapkan ke NPC di map saat ini DAN otomatis bertahan antar-reload / save!
func set_npc_state(
	npc_name: String,
	state_name: String,
	config: Dictionary = {},
	auto_save: bool = false
) -> void:
	var existing: Dictionary = _npc_states.get(npc_name, {}).duplicate(true)
	existing["state"] = state_name

	for k in config.keys():
		var val = config[k]
		if val is Vector2:
			existing[k] = [val.x, val.y]
		elif val is PackedStringArray:
			var arr: Array = []
			for s in val:
				arr.append(s)
			existing[k] = arr
		else:
			existing[k] = val

	_npc_states[npc_name] = existing
	npc_state_changed.emit(npc_name, state_name, existing)

	var npc := find_npc(npc_name)
	if is_instance_valid(npc):
		apply_npc_state_to_node(npc)

	if auto_save and is_instance_valid(NpcRelation):
		NpcRelation.save_game(false)


## Ambil nama state story NPC saat ini (default `"normal"`).
func get_npc_state(npc_name: String) -> String:
	if _npc_states.has(npc_name):
		return str(_npc_states[npc_name].get("state", "normal"))
	return "normal"


## Ambil seluruh konfigurasi state story NPC.
func get_npc_config(npc_name: String) -> Dictionary:
	return _npc_states.get(npc_name, {}).duplicate(true)


## Pindahkan lokasi tetap NPC secara permanen (di map sekarang atau map lain).
func relocate_npc(
	npc_name: String,
	target_pos: Vector2,
	map_path: String = "",
	facing: String = "down",
	lock_ai: bool = true,
	state_name: String = "relocated"
) -> void:
	var cfg := {
		"home_pos": target_pos,
		"facing": facing,
		"lock_ai": lock_ai,
		"visible": true,
	}
	if map_path != "":
		cfg["map_path"] = map_path
	set_npc_state(npc_name, state_name, cfg)


## Ganti dialog default NPC secara permanen berdasarkan hasil story.
func set_npc_dialog(npc_name: String, lines: Array) -> void:
	var st := get_npc_state(npc_name)
	set_npc_state(npc_name, st, {"dialog_override": lines})


## Pasang pemicu story pada NPC: saat player berbicara dengannya, story `story_id` langsung mulai!
func set_npc_story_trigger(npc_name: String, story_id: String) -> void:
	var st := get_npc_state(npc_name)
	set_npc_state(npc_name, st, {"trigger_story": story_id})


## Sembunyikan NPC secara permanen (mis. pergi dari desa, diculik, atau pindah lokasi).
func hide_npc_permanently(npc_name: String, state_name: String = "absent") -> void:
	set_npc_state(npc_name, state_name, {"visible": false, "lock_ai": true})


## Kembalikan NPC ke perilaku & state normal (hapus override story).
func restore_npc(npc_name: String) -> void:
	_npc_states.erase(npc_name)
	var npc := find_npc(npc_name)
	if is_instance_valid(npc):
		npc.visible = true
		if npc.collision:
			npc.collision.set_deferred("disabled", false)
		if npc is VillageNpc:
			var v := npc as VillageNpc
			v.story_state = "normal"
			v.story_trigger_id = ""
			v.story_dialog_override = PackedStringArray()
			v.story_release_control()
			v.queue_redraw()
	npc_state_changed.emit(npc_name, "normal", {})


## Terapkan state story persisten ke semua NPC yang ada di scene aktif.
func apply_all_npc_states_in_scene() -> void:
	for npc in get_all_npcs():
		apply_npc_state_to_node(npc)


## Terapkan konfigurasi state story yang tersimpan ke satu node NPC.
func apply_npc_state_to_node(npc: BaseNpc) -> void:
	if not is_instance_valid(npc):
		return
	var key: String = (npc as VillageNpc).npc_name if npc is VillageNpc else String(npc.name)
	var cfg: Dictionary = {}
	if _npc_states.has(key):
		cfg = _npc_states[key]
	elif _npc_states.has(npc.name):
		cfg = _npc_states[npc.name]
	else:
		return

	var current_map := _get_current_map_path()
	var req_map := str(cfg.get("map_path", ""))
	var is_vis := bool(cfg.get("visible", true))
	if req_map != "" and current_map != "" and req_map != current_map:
		is_vis = false

	npc.visible = is_vis
	if npc.collision:
		npc.collision.set_deferred("disabled", not is_vis)

	if cfg.has("home_pos"):
		var hp = cfg["home_pos"]
		var pos := Vector2.ZERO
		if hp is Array and hp.size() >= 2:
			pos = Vector2(float(hp[0]), float(hp[1]))
		elif hp is Vector2:
			pos = hp
		npc.global_position = pos
		if npc is VillageNpc:
			(npc as VillageNpc).home_pos = pos

	if npc is VillageNpc:
		var v := npc as VillageNpc
		v.story_state = str(cfg.get("state", "normal"))
		if cfg.has("activity_role") and str(cfg["activity_role"]) != "":
			v.activity_role = str(cfg["activity_role"])
		if cfg.has("dialog_override") and cfg["dialog_override"] is Array:
			var packed := PackedStringArray()
			for line in cfg["dialog_override"]:
				packed.append(str(line))
			v.story_dialog_override = packed
		if cfg.has("trigger_story"):
			v.story_trigger_id = str(cfg["trigger_story"])
		var facing := str(cfg.get("facing", ""))
		if facing != "":
			v.story_set_facing(facing)
		if bool(cfg.get("lock_ai", false)):
			v.story_lock_in_place(facing)
		v.queue_redraw()


## Arahkan NPC berjalan ke `target_pos` menggunakan A* pathfinding `VillageNpc` dan tunggu sampai tiba!
func npc_walk_to(
	npc_name: String,
	target_pos: Vector2,
	speed_override: float = -1.0,
	arrive_dist: float = 6.0
) -> void:
	var npc := find_npc(npc_name)
	if not is_instance_valid(npc):
		push_warning("StoryManager.npc_walk_to: NPC '%s' tidak ditemukan di map aktif." % npc_name)
		return
	if npc is VillageNpc:
		var v := npc as VillageNpc
		var done := {"flag": false}
		var cb := func(_n: VillageNpc): done["flag"] = true
		v.story_move_finished.connect(cb, CONNECT_ONE_SHOT)
		v.story_walk_to(target_pos, speed_override, arrive_dist)
		var timeout := 15.0
		while not done["flag"] and timeout > 0.0 and is_instance_valid(v):
			await get_tree().process_frame
			timeout -= get_process_delta_time()
		if v.story_move_finished.is_connected(cb):
			v.story_move_finished.disconnect(cb)
	else:
		var dist := npc.global_position.distance_to(target_pos)
		var spd := speed_override if speed_override > 0.0 else maxf(40.0, npc.speed)
		var tw := create_tween()
		tw.tween_property(npc, "global_position", target_pos, maxf(0.1, dist / spd))
		await tw.finished


## Teleport NPC secara instan ke koordinat tertentu.
func npc_teleport(npc_name: String, target_pos: Vector2, facing: String = "") -> void:
	var npc := find_npc(npc_name)
	if not is_instance_valid(npc):
		return
	npc.global_position = target_pos
	if npc is VillageNpc and facing != "":
		(npc as VillageNpc).story_set_facing(facing)


## Arahkan hadap NPC ke `"up"|"down"|"left"|"right"`, `"player"`, nama NPC lain, atau `Node2D`.
func npc_face(npc_name: String, target_or_dir: Variant) -> void:
	var npc := find_npc(npc_name)
	if not is_instance_valid(npc) or not (npc is VillageNpc):
		return
	var v := npc as VillageNpc
	if target_or_dir is Node2D:
		v.face_target(target_or_dir as Node2D)
	elif target_or_dir is String:
		var s := (target_or_dir as String).strip_edges().to_lower()
		if s in ["up", "down", "left", "right"]:
			v.story_set_facing(s)
		elif s == "player":
			var root := get_tree().current_scene
			if root:
				for ch in root.get_children():
					if ch is BaseCharacter and ch.visible:
						v.face_target(ch)
						break
		else:
			var other := find_npc(s)
			if is_instance_valid(other):
				v.face_target(other)


## Buat NPC mengikuti player (mode escort) atau hentikan escort.
func npc_follow_player(
	npc_name: String,
	enable: bool = true,
	follow_dist: float = 26.0,
	speed_override: float = -1.0
) -> void:
	var npc := find_npc(npc_name)
	if is_instance_valid(npc) and npc is VillageNpc:
		(npc as VillageNpc).story_follow_player(enable, follow_dist, speed_override)


## Tampilkan balon teks melayang di atas kepala NPC tanpa memblokir gameplay.
func npc_say_overhead(
	npc_name: String,
	text: String,
	duration: float = 2.5,
	color: Color = Color(0.96, 0.97, 1.0)
) -> void:
	var npc := find_npc(npc_name)
	if is_instance_valid(npc) and npc is VillageNpc:
		(npc as VillageNpc).show_overhead_text(text, duration, color)


## Tampilkan / sembunyikan NPC secara langsung di scene saat ini.
func npc_set_visible(npc_name: String, is_visible: bool) -> void:
	var npc := find_npc(npc_name)
	if not is_instance_valid(npc):
		return
	npc.visible = is_visible
	if npc.collision:
		npc.collision.set_deferred("disabled", not is_visible)


## Lepas kontrol cutscene dari NPC agar kembali ke rutinitas normalnya.
func npc_release(npc_name: String) -> void:
	var npc := find_npc(npc_name)
	if is_instance_valid(npc) and npc is VillageNpc:
		(npc as VillageNpc).story_release_control()


# ---------------------------------------------------------------------------
# Cinematic UI: Fade, Chapter Banner & Objective Tracker
# ---------------------------------------------------------------------------

func _build_story_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 60
	add_child(_ui_layer)

	# Fullscreen fade overlay
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_fade_rect)

	# Centered chapter banner
	_banner_box = CenterContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.modulate.a = 0.0
	_banner_box.visible = false
	_ui_layer.add_child(_banner_box)

	_banner_panel = PanelContainer.new()
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color(0.05, 0.05, 0.09, 0.86)
	b_style.border_color = Color(0.88, 0.72, 0.34, 0.9)
	b_style.set_border_width_all(1)
	b_style.set_corner_radius_all(4)
	b_style.content_margin_left = 18
	b_style.content_margin_right = 18
	b_style.content_margin_top = 8
	b_style.content_margin_bottom = 8
	_banner_panel.add_theme_stylebox_override("panel", b_style)
	_banner_box.add_child(_banner_panel)

	var b_vbox := VBoxContainer.new()
	b_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	b_vbox.add_theme_constant_override("separation", 2)
	b_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_child(b_vbox)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 14)
	_banner_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
	_banner_title.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.05, 0.95))
	_banner_title.add_theme_constant_override("outline_size", 3)
	b_vbox.add_child(_banner_title)

	_banner_subtitle = Label.new()
	_banner_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_subtitle.add_theme_font_size_override("font_size", 9)
	_banner_subtitle.add_theme_color_override("font_color", Color(0.84, 0.88, 0.96))
	_banner_subtitle.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.05, 0.95))
	_banner_subtitle.add_theme_constant_override("outline_size", 2)
	b_vbox.add_child(_banner_subtitle)

	# Top-left compact objective tracker
	_objective_panel = PanelContainer.new()
	_objective_panel.position = Vector2(10, 48)
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.visible = false
	var o_style := StyleBoxFlat.new()
	o_style.bg_color = Color(0.06, 0.07, 0.12, 0.82)
	o_style.border_color = Color(0.52, 0.74, 1.0, 0.78)
	o_style.set_border_width_all(1)
	o_style.set_corner_radius_all(3)
	o_style.content_margin_left = 7
	o_style.content_margin_right = 7
	o_style.content_margin_top = 3
	o_style.content_margin_bottom = 3
	_objective_panel.add_theme_stylebox_override("panel", o_style)
	_ui_layer.add_child(_objective_panel)

	_objective_label = Label.new()
	_objective_label.add_theme_font_size_override("font_size", 8)
	_objective_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	_objective_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	_objective_label.add_theme_constant_override("outline_size", 2)
	_objective_panel.add_child(_objective_label)


func fade_out(duration: float = 0.5, color: Color = Color.BLACK) -> void:
	var target := Color(color.r, color.g, color.b, 1.0)
	_fade_rect.color = Color(color.r, color.g, color.b, _fade_rect.color.a)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color", target, maxf(0.05, duration))
	await tw.finished


func fade_in(duration: float = 0.5) -> void:
	var target := Color(_fade_rect.color.r, _fade_rect.color.g, _fade_rect.color.b, 0.0)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color", target, maxf(0.05, duration))
	await tw.finished


func show_banner(title: String, subtitle: String = "", hold_duration: float = 2.0) -> void:
	if title == "" and subtitle == "":
		return
	_banner_title.text = title
	_banner_subtitle.text = subtitle
	_banner_subtitle.visible = subtitle != ""
	_banner_box.visible = true
	_banner_box.modulate.a = 0.0

	var tw := create_tween()
	tw.tween_property(_banner_box, "modulate:a", 1.0, 0.35)
	tw.tween_interval(maxf(0.2, hold_duration))
	tw.tween_property(_banner_box, "modulate:a", 0.0, 0.45)
	await tw.finished
	_banner_box.visible = false


func set_objective(text: String) -> void:
	_current_objective = text
	if text == "":
		_objective_panel.visible = false
	else:
		_objective_label.text = "★ " + text
		_objective_panel.visible = true
	objective_changed.emit(text)


func clear_objective() -> void:
	set_objective("")
