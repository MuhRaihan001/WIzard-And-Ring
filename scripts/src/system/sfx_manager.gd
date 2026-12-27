extends Node
## Global Sound Effects autoload (`SFX`).
##
## Manages a 12-channel AudioStreamPlayer pool for zero-cutoff overlapping SFX
## across combat, transformations, skills, dialog, economy, items, and raids.

const SFX_DIR: String = "res://assets/audio/sfx/"
const POOL_SIZE: int = 12

const SFX_NAMES: Array[String] = [
	"slash", "slash_heavy", "hit", "hit_heavy", "crit", "stagger", "dodge", "player_hurt", "enemy_die",
	"transform", "detransform", "skill_cast", "ultimate", "clock_up", "clock_over",
	"ui_click", "dialog_blip", "coin", "eat", "potion", "equip",
	"relation_up", "relation_down", "raid_alarm", "portal",
	"ruby_rage", "ruby_fire", "ruby_meteor",
	"sapphire_shards", "sapphire_time_pulse", "sapphire_zero",
	"topaz_dash", "topaz_thunder", "topaz_storm",
	"onyx_shadow", "onyx_blink", "onyx_eclipse",
	"rose_blossom", "rose_sanctuary", "rose_tempest",
	"mecha_slam", "mecha_rockets", "mecha_cannon",
]

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var master_volume_db: float = -4.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)

	for sfx_name in SFX_NAMES:
		var path := SFX_DIR + sfx_name + ".wav"
		if ResourceLoader.exists(path):
			_streams[sfx_name] = load(path)


## Plays a named SFX with optional volume offset (dB), pitch jitter, and base pitch.
func play(sfx_name: String, volume_db: float = 0.0, pitch_jitter: float = 0.05, base_pitch: float = 1.0) -> void:
	var stream: AudioStream = _streams.get(sfx_name, null)
	if stream == null or _pool.is_empty():
		return

	# Pick an idle player if available, otherwise round-robin
	var player: AudioStreamPlayer = null
	for p in _pool:
		if not p.playing:
			player = p
			break
	if player == null:
		player = _pool[_pool_cursor]
		_pool_cursor = (_pool_cursor + 1) % _pool.size()

	player.stream = stream
	player.volume_db = master_volume_db + volume_db
	player.pitch_scale = base_pitch + (randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 0.0)
	player.play()
