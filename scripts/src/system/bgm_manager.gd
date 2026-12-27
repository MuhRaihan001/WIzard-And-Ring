extends Node
## Global Dynamic BGM Manager autoload (`BGM`).
##
## Plays cozy Lo-Fi music in villages (`village_lofi.wav`) and smoothly crossfades
## into dark, eerie battle music (`battle_dark.wav`) whenever combat, a boss,
## or a Village Monster Raid is active. Supports momentary ducking for Ultimates & Henshin.

enum Track { VILLAGE, BATTLE }

const VILLAGE_PATH: String = "res://assets/audio/bgm/village_lofi.wav"
const BATTLE_PATH: String = "res://assets/audio/bgm/battle_dark.wav"

const VILLAGE_TARGET_DB: float = -10.5
const BATTLE_TARGET_DB: float = -9.5
const SILENT_DB: float = -60.0
const CROSSFADE_SPEED: float = 0.85  # ~1.2s full crossfade

var _village_player: AudioStreamPlayer
var _battle_player: AudioStreamPlayer

var _current_track: Track = Track.VILLAGE
var _blend: float = 0.0  # 0.0 = 100% Village Lo-Fi, 1.0 = 100% Dark Battle
var _combat_hold_timer: float = 0.0
var _scan_timer: float = 0.0
var _duck_db: float = 0.0
var _duck_timer: float = 0.0
var is_muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_village_player = AudioStreamPlayer.new()
	_village_player.bus = "Master"
	_village_player.volume_db = VILLAGE_TARGET_DB
	add_child(_village_player)

	_battle_player = AudioStreamPlayer.new()
	_battle_player.bus = "Master"
	_battle_player.volume_db = SILENT_DB
	add_child(_battle_player)

	call_deferred("_start_streams")


func _start_streams() -> void:
	if ResourceLoader.exists(VILLAGE_PATH):
		var v_stream := load(VILLAGE_PATH)
		_enable_wav_loop(v_stream)
		_village_player.stream = v_stream
		_village_player.play()

	if ResourceLoader.exists(BATTLE_PATH):
		var b_stream := load(BATTLE_PATH)
		_enable_wav_loop(b_stream)
		_battle_player.stream = b_stream
		_battle_player.play()


func _enable_wav_loop(stream: Resource) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels := 2 if wav.stereo else 1
		wav.loop_end = wav.data.size() / maxi(1, bytes_per_sample * channels)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_M and not TextBox.is_active and not ShopUI.is_open():
			is_muted = not is_muted
			_apply_volumes()
			get_viewport().set_input_as_handled()


## Momentarily lowers BGM volume so Henshin bass drops & Ultimates hit with maximum contrast.
func duck(amount_db: float = -6.0, duration: float = 0.65) -> void:
	_duck_db = minf(_duck_db, amount_db)
	_duck_timer = maxf(_duck_timer, duration)


func _process(delta: float) -> void:
	var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta

	if _duck_timer > 0.0:
		_duck_timer -= rd
		if _duck_timer <= 0.0:
			_duck_db = 0.0
	else:
		_duck_db = move_toward(_duck_db, 0.0, 14.0 * rd)

	_scan_timer -= rd
	if _scan_timer <= 0.0:
		_scan_timer = 0.35
		if _is_combat_active():
			_current_track = Track.BATTLE
			_combat_hold_timer = 3.5
		elif _combat_hold_timer > 0.0:
			_combat_hold_timer -= 0.35
		else:
			_current_track = Track.VILLAGE

	var target_blend := 1.0 if _current_track == Track.BATTLE else 0.0
	_blend = move_toward(_blend, target_blend, CROSSFADE_SPEED * rd)
	_apply_volumes()


func _apply_volumes() -> void:
	if is_muted:
		_village_player.volume_db = SILENT_DB
		_battle_player.volume_db = SILENT_DB
		return

	var v_lin := clampf(1.0 - _blend, 0.0, 1.0)
	var b_lin := clampf(_blend, 0.0, 1.0)
	_village_player.volume_db = (VILLAGE_TARGET_DB + linear_to_db(v_lin) + _duck_db) if v_lin > 0.002 else SILENT_DB
	_battle_player.volume_db = (BATTLE_TARGET_DB + linear_to_db(b_lin) + _duck_db) if b_lin > 0.002 else SILENT_DB


func _is_combat_active() -> bool:
	if VillageRaid.is_raid_active():
		return true
	var root := get_tree().current_scene
	if not root:
		return false
	var player := _find_player(root)
	return _has_active_threat(root, player)


func _find_player(node: Node) -> BaseCharacter:
	if node is BaseCharacter and node.visible and node.is_physics_processing() and node.is_alive():
		return node as BaseCharacter
	for c in node.get_children():
		var f := _find_player(c)
		if f:
			return f
	return null


func _has_active_threat(node: Node, player: BaseCharacter) -> bool:
	if node is BaseEnemy and node.is_alive():
		var en := node as BaseEnemy
		if en is BossEnemy:
			return true
		if en.state in [BaseEnemy.State.CHASE, BaseEnemy.State.ATTACK, BaseEnemy.State.HURT]:
			return true
		if is_instance_valid(player) and en.global_position.distance_to(player.global_position) <= 210.0:
			return true
	for c in node.get_children():
		if _has_active_threat(c, player):
			return true
	return false
