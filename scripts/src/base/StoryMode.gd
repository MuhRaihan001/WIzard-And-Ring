extends Node
class_name StoryMode
## Base class untuk sistem Story Mode (`1 Story = 1 Script`).
##
## Cara pakai: buat file baru di `res://scripts/src/stories/` yang meng-extend `StoryMode`,
## isi metadata (`story_id`, `story_title`, dll.), lalu override `func _play() -> void:`
## menggunakan helper `await` seperti `say()`, `dialog()`, `choose()`, `spawn_enemy()`,
## `wait_enemies_defeated()`, `go_to_map()`, `give_gold()`, dll.
##
## Jalankan lewat `StoryManager.play("story_id")` atau `StoryManager.play("res://scripts/src/stories/nama.gd")`.

signal story_started(story_id: String)
signal story_finished(story_id: String)
signal story_aborted(story_id: String)

## ID unik story. Jika dibiarkan kosong, otomatis diambil dari nama file script.
@export var story_id: String = ""
## Judul chapter / story yang tampil di banner sinematik.
@export var story_title: String = ""
## Subjudul opsional yang tampil di bawah judul banner.
@export var story_subtitle: String = ""
## Daftar `story_id` yang wajib selesai sebelum story ini bisa dimulai.
@export var required_stories: Array[String] = []
## Daftar flag yang wajib bernilai truthy di `StoryManager` sebelum story ini bisa dimulai.
@export var required_flags: Array[String] = []
## Jika `false`, story tidak akan diputar ulang setelah selesai (kecuali `force = true`).
@export var repeatable: bool = false
## Otomatis mengunci gerakan & menu player saat story dimulai (bisa dibuka manual dengan `unlock_player()`).
@export var lock_player_on_start: bool = true
## Otomatis simpan progres ke `user://save_data.json` saat story selesai.
@export var auto_save_on_complete: bool = true

var is_running: bool = false
var is_aborted: bool = false

var _next_story_id: String = ""
var _locked_characters: Array[BaseCharacter] = []
var _spawned_nodes: Array[Node] = []
var _player_locked: bool = false


## Mengembalikan ID story yang sudah di-resolve (fallback ke nama file script).
func get_resolved_id() -> String:
	if story_id != "":
		return story_id
	var scr: Script = get_script()
	if scr and scr.resource_path != "":
		return scr.resource_path.get_file().get_basename()
	return name


## Cek apakah story ini memenuhi syarat untuk dijalankan.
## Override untuk syarat kustom (mis. relasi NPC tertentu, hari tertentu, item tertentu).
func can_start() -> bool:
	var sid := get_resolved_id()
	if not repeatable and StoryManager.is_completed(sid):
		return false
	for req_id in required_stories:
		if not StoryManager.is_completed(req_id):
			return false
	for req_flag in required_flags:
		if not StoryManager.has_flag(req_flag):
			return false
	return true


## Dipanggil internal oleh `StoryManager` untuk menjalankan lifecycle story secara lengkap.
func run_story() -> void:
	if is_running:
		return
	var sid := get_resolved_id()
	is_running = true
	is_aborted = false
	_next_story_id = ""

	if lock_player_on_start:
		lock_player()

	story_started.emit(sid)
	await _on_story_start()
	if not is_aborted:
		await _play()

	is_running = false
	unlock_player()
	StoryManager.clear_objective()

	if is_aborted:
		await _on_story_abort()
		story_aborted.emit(sid)
		return

	StoryManager.mark_completed(sid, auto_save_on_complete)
	await _on_story_complete()
	story_finished.emit(sid)

	if _next_story_id != "":
		var chained := _next_story_id
		_next_story_id = ""
		StoryManager.call_deferred("play", chained)


## Membatalkan story yang sedang berjalan.
func abort() -> void:
	if not is_running or is_aborted:
		return
	is_aborted = true
	unlock_player()
	StoryManager.clear_objective()


# ---------------------------------------------------------------------------
# Virtual Lifecycle Hooks — Override di script story turunan
# ---------------------------------------------------------------------------

## Hook opsional sebelum `_play()` dijalankan.
func _on_story_start() -> void:
	pass


## WAJIB DI-OVERRIDE: isi urutan adegan story menggunakan `await`.
func _play() -> void:
	push_warning("StoryMode (%s): _play() belum di-override." % get_resolved_id())


## Hook opsional setelah `_play()` selesai normal.
func _on_story_complete() -> void:
	pass


## Hook opsional jika story dibatalkan di tengah jalan.
func _on_story_abort() -> void:
	pass


# ---------------------------------------------------------------------------
# Dialog & Pilihan (Awaitable)
# ---------------------------------------------------------------------------

## Menampilkan 1 baris dialog dan menunggu sampai ditutup player.
func say(speaker: String, text: String, image_path: String = "", can_skip: bool = false) -> void:
	if is_aborted:
		return
	TextBox.say(speaker, text, image_path, can_skip)
	await TextBox.textbox_end


## Menampilkan rangkaian dialog multi-baris (`[{"name": "...", "text": "...", "image": "..."}]`)
## dan menunggu sampai selesai.
func dialog(lines: Array, can_skip: bool = false) -> void:
	if is_aborted or lines.is_empty():
		return
	TextBox.start_dialog(lines, can_skip)
	await TextBox.textbox_end


## Menampilkan dialog pilihan interaktif dan mengembalikan index pilihan (`0`, `1`, `2`, ...).
func choose(speaker: String, prompt: String, options: Array[String]) -> int:
	if is_aborted or options.is_empty():
		return -1
	var result := {"index": -1, "done": false}
	var choice_entries: Array = []
	for i in range(options.size()):
		var idx := i
		choice_entries.append({
			"label": options[i],
			"callback": func():
				result["index"] = idx
				result["done"] = true
		})
	TextBox.start_choice_dialog(speaker, prompt, choice_entries)
	while not result["done"] and not is_aborted and is_inside_tree():
		if not TextBox.is_active:
			break
		await get_tree().process_frame
	return int(result["index"])


## Menampilkan banner judul chapter sinematik di tengah layar.
func show_chapter_banner(title: String = "", subtitle: String = "", duration: float = 2.2) -> void:
	if is_aborted:
		return
	var t := title if title != "" else story_title
	var sub := subtitle if subtitle != "" else story_subtitle
	await StoryManager.show_banner(t, sub, duration)


# ---------------------------------------------------------------------------
# Timing, Fade & Efek Layar
# ---------------------------------------------------------------------------

## Menunggu sekian detik (real-time, aman dari perubahan `Engine.time_scale`).
func wait(seconds: float) -> void:
	if is_aborted or seconds <= 0.0:
		return
	await get_tree().create_timer(seconds, true, false, true).timeout


## Fade layar ke warna gelap (default hitam).
func fade_out(duration: float = 0.5, color: Color = Color.BLACK) -> void:
	if is_aborted:
		return
	await StoryManager.fade_out(duration, color)


## Fade layar kembali terang.
func fade_in(duration: float = 0.5) -> void:
	if is_aborted:
		return
	await StoryManager.fade_in(duration)


## Efek screen flash instan lewat `CombatFX`.
func flash(color: Color = Color(1.0, 1.0, 1.0, 0.45), duration: float = 0.25) -> void:
	CombatFX.screen_flash(color, duration)


## Set tint layar lewat `CombatFX`.
func tint(color: Color, duration: float = 0.25) -> void:
	CombatFX.set_screen_tint(color, duration)


## Hapus tint layar.
func clear_tint(duration: float = 0.25) -> void:
	CombatFX.set_screen_tint(Color(0, 0, 0, 0), duration)


# ---------------------------------------------------------------------------
# Kamera & Audio
# ---------------------------------------------------------------------------

## Getarkan kamera.
func shake(intensity: float = 8.0, duration: float = 0.25) -> void:
	if is_aborted:
		return
	await Camera.shake_camera(intensity, duration)


## Zoom kamera ke skala tertentu.
func zoom(target_zoom: Vector2, duration: float = 0.3) -> void:
	if is_aborted:
		return
	await Camera.set_zoom(target_zoom, true, duration)


## Kembalikan kamera ke kondisi normal.
func reset_camera(duration: float = 0.3) -> void:
	if is_aborted:
		return
	await Camera.return_camera_to_normal_state(true, duration)


## Putar efek suara lewat `SFX`.
func sfx(sfx_name: String, volume_db: float = 0.0, pitch_jitter: float = 0.04, base_pitch: float = 1.0) -> void:
	SFX.play(sfx_name, volume_db, pitch_jitter, base_pitch)


## Turunkan volume BGM sementara untuk momen dramatis.
func duck_bgm(target_db: float = -6.5, duration: float = 1.1) -> void:
	BGM.duck(target_db, duration)


# ---------------------------------------------------------------------------
# World, Map, Karakter & Cutscene Movement
# ---------------------------------------------------------------------------

## Mengembalikan `MainScene` aktif (root gameplay scene).
func get_main_scene() -> Node2D:
	var root := get_tree().current_scene
	if root is Node2D:
		return root
	return null


## Mengembalikan node `Map` yang sedang aktif di dalam `MainScene`.
func get_current_map() -> Node:
	var main := get_main_scene()
	if main:
		var m := main.get_node_or_null("Map")
		if m:
			return m
	return get_tree().current_scene


## Mengembalikan karakter player yang sedang aktif (`Han`, `Rein`, atau `BaseForm`).
func get_player() -> BaseCharacter:
	var root := get_tree().current_scene
	if not root:
		return null
	for child in root.get_children():
		if child is BaseCharacter and child.visible and child.is_physics_processing():
			return child
	for child in root.get_children():
		if child is BaseCharacter and child.visible:
			return child
	return null


## Mengembalikan node `Han` dari `MainScene`.
func get_han() -> BaseCharacter:
	var main := get_main_scene()
	if main and "han_char" in main:
		return main.han_char
	return null


## Mengembalikan node `Reinhard` dari `MainScene`.
func get_rein() -> BaseCharacter:
	var main := get_main_scene()
	if main and "rein_char" in main:
		return main.rein_char
	return null


## Mengunci kontrol player & menu selama cutscene berlangsung.
func lock_player() -> void:
	if _player_locked:
		return
	_player_locked = true
	_locked_characters.clear()
	var main := get_main_scene()
	if main and "can_open_menu" in main:
		main.can_open_menu = false
	var root := get_tree().current_scene
	if root:
		for child in root.get_children():
			if child is BaseCharacter and child.is_physics_processing():
				child.velocity = Vector2.ZERO
				child.set_physics_process(false)
				_locked_characters.append(child)


## Membuka kembali kontrol player (mis. saat masuk fase pertarungan atau eksplorasi).
func unlock_player() -> void:
	if not _player_locked:
		return
	_player_locked = false
	for ch in _locked_characters:
		if is_instance_valid(ch) and ch.visible:
			ch.set_physics_process(true)
	_locked_characters.clear()
	var main := get_main_scene()
	if main and "can_open_menu" in main:
		main.can_open_menu = true


## Pindah map menggunakan sistem transisi bawaan `MainScene`.
func go_to_map(
	map_path: String,
	spawn_pos: Vector2,
	limits: Rect2i = Rect2i(),
	title: String = ""
) -> void:
	if is_aborted:
		return
	var main := get_main_scene()
	if main and main.has_method("transition_to_map"):
		var resolved_limits := limits
		if resolved_limits.size == Vector2i.ZERO and "DEFAULT_MAP_LIMITS" in main:
			resolved_limits = main.DEFAULT_MAP_LIMITS
		await main.transition_to_map(map_path, spawn_pos, resolved_limits, title)
	else:
		push_warning("StoryMode: MainScene.transition_to_map() tidak ditemukan.")


## Ganti karakter aktif (`"Han"` atau `"Rein"`).
func switch_character(target_id: String) -> void:
	var main := get_main_scene()
	if not main or not ("change_character" in main):
		return
	var switcher = main.change_character
	if not is_instance_valid(switcher) or not switcher.has_method("switch_to"):
		return
	if target_id.to_lower().begins_with("rein") and main.rein_char:
		switcher.switch_to(main.rein_char)
	elif main.han_char:
		switcher.switch_to(main.han_char)


## Menggerakkan node (NPC, Player, Enemy, atau props) ke posisi tujuan dengan mulus.
func move_node_to(node: Node2D, target_pos: Vector2, duration: float = 1.0) -> void:
	if is_aborted or not is_instance_valid(node):
		return
	var tween := create_tween()
	tween.tween_property(node, "global_position", target_pos, maxf(0.05, duration))\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished


## Menampilkan teks objektif story di pojok kiri atas HUD.
func set_objective(text: String) -> void:
	StoryManager.set_objective(text)


## Menghapus teks objektif story dari HUD.
func clear_objective() -> void:
	StoryManager.clear_objective()


# ---------------------------------------------------------------------------
# Combat, Spawn & Event Waiters
# ---------------------------------------------------------------------------

## Spawn musuh / boss dari scene path (mis. `"res://entity/enemy/frost_wolf.tscn"`) ke map aktif.
## Musuh yang di-spawn oleh story default-nya `can_respawn = false`.
func spawn_enemy(
	scene_path: String,
	pos: Vector2,
	custom_name: String = "",
	allow_respawn: bool = false
) -> BaseEnemy:
	var packed := load(scene_path) as PackedScene
	if not packed:
		push_error("StoryMode: gagal memuat enemy scene '%s'" % scene_path)
		return null
	var inst := packed.instantiate()
	var parent := get_current_map()
	parent.add_child(inst)
	if inst is Node2D:
		inst.global_position = pos
	_spawned_nodes.append(inst)
	if inst is BaseEnemy:
		var enemy := inst as BaseEnemy
		enemy.can_respawn = allow_respawn
		if custom_name != "":
			enemy.enemy_name = custom_name
		return enemy
	return null


## Membuka kontrol player dan menunggu sampai seluruh musuh di `enemies` dikalahkan.
func wait_enemies_defeated(enemies: Array[BaseEnemy], objective_prefix: String = "") -> void:
	if is_aborted or enemies.is_empty():
		return
	var was_locked := _player_locked
	unlock_player()

	var total := enemies.size()
	while not is_aborted and is_inside_tree():
		var alive := 0
		for e in enemies:
			if is_instance_valid(e) and e.state != BaseEnemy.State.DEAD:
				alive += 1
		if objective_prefix != "":
			set_objective("%s (%d/%d)" % [objective_prefix, total - alive, total])
		if alive == 0:
			break
		await get_tree().create_timer(0.15, true, false, true).timeout

	if was_locked and not is_aborted:
		lock_player()


## Membuka kontrol player dan menunggu sampai player mendekati koordinat `target_pos`.
func wait_player_reach(target_pos: Vector2, radius: float = 28.0, objective_text: String = "") -> void:
	if is_aborted:
		return
	var was_locked := _player_locked
	unlock_player()
	if objective_text != "":
		set_objective(objective_text)

	while not is_aborted and is_inside_tree():
		var player := get_player()
		if is_instance_valid(player) and player.global_position.distance_to(target_pos) <= radius:
			break
		await get_tree().create_timer(0.1, true, false, true).timeout

	if was_locked and not is_aborted:
		lock_player()


## Hapus semua node yang sebelumnya di-spawn oleh story ini.
func cleanup_spawned() -> void:
	for n in _spawned_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_spawned_nodes.clear()


# ---------------------------------------------------------------------------
# Reward, Relasi, Flags & Chaining
# ---------------------------------------------------------------------------

## Beri Gold ke player dengan efek teks melayang.
func give_gold(amount: int) -> void:
	PlayerInventory.add_gold(amount)
	var player := get_player()
	if is_instance_valid(player):
		CombatFX.spawn_floating_title(player.global_position + Vector2(0, -24), "+%d Gold" % amount, Color(1.0, 0.88, 0.3))


## Beri Item ke inventori player.
func give_item(item_id: String, qty: int = 1) -> void:
	PlayerInventory.add_item(item_id, qty)
	var player := get_player()
	if is_instance_valid(player):
		CombatFX.spawn_floating_title(player.global_position + Vector2(0, -34), "+%dx %s" % [qty, item_id.capitalize()], Color(0.55, 0.95, 1.0))


## Ubah relasi NPC + catat memori kejadian.
func change_relation(npc_id: String, delta: int, memory: String = "") -> void:
	NpcRelation.change_score(npc_id, delta, false, memory)


## Set story flag persisten di `StoryManager`.
func set_flag(key: String, value: Variant = true) -> void:
	StoryManager.set_flag(key, value)


## Baca story flag dari `StoryManager`.
func get_flag(key: String, default: Variant = false) -> Variant:
	return StoryManager.get_flag(key, default)


## Cek apakah story flag bernilai truthy.
func has_flag(key: String) -> bool:
	return StoryManager.has_flag(key)


## Cek apakah story lain sudah selesai.
func is_story_completed(id: String) -> bool:
	return StoryManager.is_completed(id)


## Jadwalkan story berikutnya agar otomatis berjalan begitu story ini selesai.
func chain_story(next_story_id_or_path: String) -> void:
	_next_story_id = next_story_id_or_path


# ---------------------------------------------------------------------------
# Kontrol NPC, Arah Pergi, Escort & Hasil Akhir Story -> State
# ---------------------------------------------------------------------------

## Cari NPC di map aktif berdasarkan `npc_name` (mis. `"Elder Marcus"`, `"Bram"`).
func find_npc(npc_name: String) -> BaseNpc:
	return StoryManager.find_npc(npc_name)


## Arahkan NPC berjalan ke koordinat tujuan (pakai A* pathfinding `VillageNpc`) dan tunggu sampai tiba.
func npc_walk_to(
	npc_name: String,
	target_pos: Vector2,
	speed_override: float = -1.0,
	arrive_dist: float = 6.0
) -> void:
	if is_aborted:
		return
	await StoryManager.npc_walk_to(npc_name, target_pos, speed_override, arrive_dist)


## Arahkan NPC berjalan menghampiri player aktif.
func npc_walk_to_player(npc_name: String, stop_dist: float = 28.0, speed_override: float = -1.0) -> void:
	if is_aborted:
		return
	var player := get_player()
	if not is_instance_valid(player):
		return
	await StoryManager.npc_walk_to(npc_name, player.global_position, speed_override, stop_dist)
	StoryManager.npc_face(npc_name, player)


## Arahkan NPC berjalan menghampiri NPC lain.
func npc_walk_to_npc(
	npc_name: String,
	other_npc_name: String,
	stop_dist: float = 24.0,
	speed_override: float = -1.0
) -> void:
	if is_aborted:
		return
	var other := find_npc(other_npc_name)
	if not is_instance_valid(other):
		return
	await StoryManager.npc_walk_to(npc_name, other.global_position, speed_override, stop_dist)
	StoryManager.npc_face(npc_name, other)


## Teleport NPC secara instan ke koordinat tujuan.
func npc_teleport(npc_name: String, target_pos: Vector2, facing: String = "") -> void:
	StoryManager.npc_teleport(npc_name, target_pos, facing)


## Ubah arah hadap NPC (`"up"|"down"|"left"|"right"`, `"player"`, atau nama NPC lain).
func npc_face(npc_name: String, target_or_dir: Variant) -> void:
	StoryManager.npc_face(npc_name, target_or_dir)


## Buat NPC mengikuti player (escort) atau hentikan.
func npc_follow_player(
	npc_name: String,
	enable: bool = true,
	follow_dist: float = 26.0,
	speed_override: float = -1.0
) -> void:
	StoryManager.npc_follow_player(npc_name, enable, follow_dist, speed_override)


## Tampilkan teks balon di atas kepala NPC tanpa memblokir gameplay.
func npc_say_overhead(
	npc_name: String,
	text: String,
	duration: float = 2.5,
	color: Color = Color(0.96, 0.97, 1.0)
) -> void:
	StoryManager.npc_say_overhead(npc_name, text, duration, color)


## Tampilkan / sembunyikan NPC saat cutscene berlangsung.
func npc_set_visible(npc_name: String, is_visible: bool) -> void:
	StoryManager.npc_set_visible(npc_name, is_visible)


## Lepas kendali cutscene dari NPC agar kembali ke rutinitas desanya.
func npc_release(npc_name: String) -> void:
	StoryManager.npc_release(npc_name)


## Buka kontrol player dan tunggu sampai player menghampiri & berbicara dengan `npc_name`.
func wait_talk_to_npc(npc_name: String, objective_text: String = "") -> void:
	if is_aborted:
		return
	var was_locked := _player_locked
	unlock_player()
	if objective_text != "":
		set_objective(objective_text)
	var needle := npc_name.strip_edges().to_lower()
	var talked := {"done": false}
	var cb := func(interacted_name: String, _npc: BaseNpc):
		if interacted_name.strip_edges().to_lower() == needle:
			talked["done"] = true
	StoryManager.npc_interacted.connect(cb)
	while not talked["done"] and not is_aborted and is_inside_tree():
		await get_tree().process_frame
	if StoryManager.npc_interacted.is_connected(cb):
		StoryManager.npc_interacted.disconnect(cb)
	if was_locked and not is_aborted:
		lock_player()


## Ubah state persisten NPC (lokasi/map baru, dialog baru, trigger story berikutnya, dsb.).
func set_npc_state(npc_name: String, state_name: String, config: Dictionary = {}) -> void:
	StoryManager.set_npc_state(npc_name, state_name, config)


## Baca state story NPC saat ini.
func get_npc_state(npc_name: String) -> String:
	return StoryManager.get_npc_state(npc_name)


## Pindahkan NPC secara permanen ke posisi baru (di map sekarang atau map lain).
func relocate_npc(
	npc_name: String,
	target_pos: Vector2,
	map_path: String = "",
	facing: String = "down",
	lock_ai: bool = true,
	state_name: String = "relocated"
) -> void:
	StoryManager.relocate_npc(npc_name, target_pos, map_path, facing, lock_ai, state_name)


## Ganti dialog default NPC secara permanen setelah story selesai.
func set_npc_dialog(npc_name: String, lines: Array) -> void:
	StoryManager.set_npc_dialog(npc_name, lines)


## Pasang pemicu story berikutnya pada NPC (akan muncul tanda `!` emas di atas kepalanya).
func set_npc_story_trigger(npc_name: String, next_story_id: String) -> void:
	StoryManager.set_npc_story_trigger(npc_name, next_story_id)


## Sembunyikan NPC secara permanen (mis. pergi berpetualang / diculik).
func hide_npc_permanently(npc_name: String, state_name: String = "absent") -> void:
	StoryManager.hide_npc_permanently(npc_name, state_name)


## Kembalikan NPC ke rutinitas & state normal.
func restore_npc(npc_name: String) -> void:
	StoryManager.restore_npc(npc_name)


## Simpan state dunia persisten sebagai hasil akhir story.
func set_world_state(key: String, value: Variant) -> void:
	StoryManager.set_world_state(key, value)


## Baca state dunia.
func get_world_state(key: String, default: Variant = null) -> Variant:
	return StoryManager.get_world_state(key, default)


## Terapkan seluruh paket hasil akhir story sekaligus (`flags`, `world_state`, `npc_states`, `relations`, `gold`, `items`, `next_story`).
func apply_outcome(outcome: Dictionary) -> void:
	var next_id := str(outcome.get("next_story", ""))
	if next_id != "":
		chain_story(next_id)
	var sanitized := outcome.duplicate(true)
	sanitized.erase("next_story")
	StoryManager.apply_story_outcome(sanitized, false)
