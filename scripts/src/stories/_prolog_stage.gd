extends CanvasLayer
class_name PrologCinematicStage
## Stage visual & sound-design sinematik full-screen untuk Prolog `Wizard and Ring`.
## Digunakan oleh `story_prolog.gd` (`extends StoryMode`).
##
## Menyediakan:
## - 5 adegan visual animasi 60 FPS (Astral & 5 Cincin, Zaman Kuno -> Kutukan,
##   Montage Battle of Rings 5 Elemen, Rein & Mecha Ring, Clock Up Beyond Time, Title Card)
## - Procedural cinematic audio synthesizer (cosmic drone, sword clash, metal scrape,
##   sub-bass magic explosion, war drums/footsteps/battle cries, orchestral swell, clock-up warp)
## - Letterbox sinematik + tombol Skip yang aman

signal skip_requested

enum VisualMode {
	BLACK,
	THE_CREATOR,
	RINGS_DESCEND,
	ANCIENT_GIFT,
	CURSE_GREED,
	MONTAGE_RUBY,
	MONTAGE_SAPPHIRE,
	MONTAGE_TOPAZ,
	MONTAGE_ONYX,
	MONTAGE_ROSE,
	MONTAGE_ERAS,
	FIRST_VICTOR,
	MECHA_FORGE,
	BEYOND_TIME,
	WHITE_OUT,
	TITLE_CARD,
}

const RING_COLORS: Array[Color] = [
	Color(0.98, 0.22, 0.24), # Ruby
	Color(0.24, 0.78, 1.00), # Sapphire
	Color(1.00, 0.86, 0.22), # Topaz
	Color(0.62, 0.25, 0.96), # Onyx
	Color(1.00, 0.48, 0.78), # Rose
]
const MECHA_COLOR := Color(0.55, 0.96, 1.00)

var mode: VisualMode = VisualMode.BLACK
var _time: float = 0.0
var _mode_time: float = 0.0
var _rings_revealed: int = 0
var _world_time_scale: float = 1.0
var _rein_walk_progress: float = 0.0
var _shake_amount: float = 0.0
var _flash_alpha: float = 0.0
var _flash_color: Color = Color.WHITE
var _era_index: int = 0
var _title_alpha: float = 0.0
var _subtitle_alpha: float = 0.0

var _stars: Array[Dictionary] = []
var _embers: Array[Dictionary] = []
var _petals: Array[Dictionary] = []
var _bolts: Array[PackedVector2Array] = []
var _slash_trails: Array[Dictionary] = []

var _canvas: Control
var _skip_btn: Button
var _title_box: VBoxContainer
var _title_lbl: Label
var _sub_lbl: Label

# Procedural audio players
var _drone_player: AudioStreamPlayer
var _war_loop_player: AudioStreamPlayer
var _fx_players: Array[AudioStreamPlayer] = []
var _fx_cursor: int = 0
var _synth_cache: Dictionary = {}


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_seed_particles()
	_build_ui()
	_build_audio()


func _seed_particles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4209
	for i in range(130):
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"size": rng.randf_range(0.7, 2.2),
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.8, 2.6),
		})
	for i in range(75):
		_embers.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"vx": rng.randf_range(-0.025, 0.025),
			"vy": rng.randf_range(-0.09, -0.025),
			"size": rng.randf_range(1.2, 3.0),
			"hue": rng.randf(),
		})
	for i in range(55):
		_petals.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"vx": rng.randf_range(0.04, 0.14),
			"vy": rng.randf_range(-0.03, 0.05),
			"angle": rng.randf() * TAU,
			"size": rng.randf_range(2.0, 4.2),
		})


func _build_ui() -> void:
	_canvas = _StageDrawControl.new()
	_canvas.stage = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)

	# Title card overlay (Scene 5 finale)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_title_box = VBoxContainer.new()
	_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_box.add_theme_constant_override("separation", 6)
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.visible = false
	center.add_child(_title_box)

	_title_lbl = Label.new()
	_title_lbl.text = "WIZARD AND RING"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	_title_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08, 0.98))
	_title_lbl.add_theme_constant_override("outline_size", 4)
	_title_box.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "The Battle Has Only Just Begun."
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.add_theme_font_size_override("font_size", 10)
	_sub_lbl.add_theme_color_override("font_color", Color(0.84, 0.9, 1.0))
	_sub_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
	_sub_lbl.add_theme_constant_override("outline_size", 2)
	_title_box.add_child(_sub_lbl)

	# Subtle Skip Prolog button
	_skip_btn = Button.new()
	_skip_btn.text = "Skip Prolog >>"
	_skip_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_skip_btn.offset_left = -86
	_skip_btn.offset_right = -8
	_skip_btn.offset_top = 6
	_skip_btn.offset_bottom = 24
	_skip_btn.add_theme_font_size_override("font_size", 8)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.06, 0.1, 0.72)
	st.border_color = Color(0.85, 0.72, 0.38, 0.7)
	st.set_border_width_all(1)
	st.set_corner_radius_all(3)
	_skip_btn.add_theme_stylebox_override("normal", st)
	_skip_btn.pressed.connect(func(): skip_requested.emit())
	add_child(_skip_btn)


func _build_audio() -> void:
	_drone_player = AudioStreamPlayer.new()
	_drone_player.bus = "Master"
	_drone_player.volume_db = -14.0
	add_child(_drone_player)

	_war_loop_player = AudioStreamPlayer.new()
	_war_loop_player.bus = "Master"
	_war_loop_player.volume_db = -16.0
	add_child(_war_loop_player)

	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_fx_players.append(p)


# ---------------------------------------------------------------------------
# Public Stage Controls (dipanggil oleh `story_prolog.gd`)
# ---------------------------------------------------------------------------

func set_mode(new_mode: VisualMode) -> void:
	mode = new_mode
	_mode_time = 0.0
	if new_mode == VisualMode.MONTAGE_TOPAZ:
		_regenerate_lightning()
	elif new_mode == VisualMode.TITLE_CARD:
		_title_box.visible = true
		_title_alpha = 0.0
		_subtitle_alpha = 0.0
	else:
		_title_box.visible = false


func set_rings_revealed(count: int) -> void:
	_rings_revealed = clampi(count, 0, 5)


func set_era_index(idx: int) -> void:
	_era_index = idx


func set_world_time_scale(ts: float) -> void:
	_world_time_scale = clampf(ts, 0.0, 1.0)


func set_rein_walk_progress(prog: float) -> void:
	_rein_walk_progress = clampf(prog, 0.0, 1.0)


func trigger_flash(col: Color = Color.WHITE, alpha: float = 0.75) -> void:
	_flash_color = col
	_flash_alpha = clampf(alpha, 0.0, 1.0)


func trigger_shake(amount: float = 5.0) -> void:
	_shake_amount = maxf(_shake_amount, amount)


func add_slash_trail(from_norm: Vector2, to_norm: Vector2, col: Color) -> void:
	_slash_trails.append({
		"a": from_norm,
		"b": to_norm,
		"col": col,
		"life": 0.45,
		"max_life": 0.45,
	})


func animate_title_card() -> void:
	_title_box.visible = true
	_title_lbl.modulate.a = 0.0
	_sub_lbl.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_title_lbl, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.5)
	tw.tween_property(_sub_lbl, "modulate:a", 1.0, 1.2).set_trans(Tween.TRANS_SINE)
	await tw.finished


# ---------------------------------------------------------------------------
# Procedural Cinematic Sound Design
# ---------------------------------------------------------------------------

func start_cosmic_drone() -> void:
	var stream := _get_or_build_synth("cosmic_drone", _synth_cosmic_drone)
	_drone_player.stream = stream
	_drone_player.volume_db = -26.0
	_drone_player.play()
	var tw := create_tween()
	tw.tween_property(_drone_player, "volume_db", -11.0, 2.2)


func start_war_ambience() -> void:
	var stream := _get_or_build_synth("war_drums", _synth_war_drums_and_march)
	_war_loop_player.stream = stream
	_war_loop_player.volume_db = -22.0
	_war_loop_player.play()
	var tw := create_tween()
	tw.tween_property(_war_loop_player, "volume_db", -10.5, 0.9)


func stop_all_cinematic_loops(fade_sec: float = 1.0) -> void:
	var tw := create_tween()
	if _drone_player.playing:
		tw.parallel().tween_property(_drone_player, "volume_db", -45.0, fade_sec)
	if _war_loop_player.playing:
		tw.parallel().tween_property(_war_loop_player, "volume_db", -45.0, fade_sec)
	tw.tween_callback(func():
		_drone_player.stop()
		_war_loop_player.stop()
	)


func play_cinematic_sfx(kind: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	var stream: AudioStreamWAV = null
	match kind:
		"sword_clash":
			stream = _get_or_build_synth("sword_clash", _synth_sword_clash)
		"metal_scrape":
			stream = _get_or_build_synth("metal_scrape", _synth_metal_scrape)
		"bass_boom":
			stream = _get_or_build_synth("bass_boom", _synth_bass_boom)
		"war_cry":
			stream = _get_or_build_synth("war_cry", _synth_distant_war_cry)
		"mecha_forge":
			stream = _get_or_build_synth("mecha_forge", _synth_mecha_forge)
		"time_warp":
			stream = _get_or_build_synth("time_warp", _synth_time_warp)
		_:
			return
	if not stream or _fx_players.is_empty():
		return
	var p := _fx_players[_fx_cursor]
	_fx_cursor = (_fx_cursor + 1) % _fx_players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func _get_or_build_synth(key: String, builder: Callable) -> AudioStreamWAV:
	if _synth_cache.has(key):
		return _synth_cache[key]
	var wav: AudioStreamWAV = builder.call()
	_synth_cache[key] = wav
	return wav


func _make_wav(samples: PackedFloat32Array, mix_rate: int = 22050, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _synth_cosmic_drone() -> AudioStreamWAV:
	var rate := 22050
	var dur := 4.0
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(rate)
		var lfo := 0.5 + 0.5 * sin(TAU * 0.25 * t)
		var s := 0.35 * sin(TAU * 55.0 * t)
		s += 0.22 * sin(TAU * 82.41 * t + 0.4 * sin(TAU * 0.5 * t))
		s += 0.16 * sin(TAU * 110.0 * t) * (0.6 + 0.4 * lfo)
		s += 0.10 * sin(TAU * 164.81 * t) * lfo
		s += 0.06 * sin(TAU * 220.0 * t) * (0.4 + 0.6 * sin(TAU * 0.5 * t))
		buf[i] = s * 0.65
	return _make_wav(buf, rate, true)


func _synth_war_drums_and_march() -> AudioStreamWAV:
	var rate := 22050
	var dur := 2.0
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	var beat_times: Array[float] = [0.0, 0.25, 0.5, 0.875, 1.0, 1.25, 1.5, 1.75]
	for i in range(n):
		var t := float(i) / float(rate)
		var s := 0.0
		# Orchestral minor bass ostinato (D2 -> F2 -> C2 -> A1)
		var bass_hz := 73.42 if t < 0.5 else (87.31 if t < 1.0 else (65.41 if t < 1.5 else 55.0))
		s += 0.22 * sin(TAU * bass_hz * t) + 0.10 * sin(TAU * bass_hz * 2.0 * t)
		# Heavy war drums + marching boots
		for bt: float in beat_times:
			var dt: float = t - bt
			if dt >= 0.0 and dt < 0.22:
				var env := exp(-dt * 18.0)
				var freq := lerpf(115.0, 46.0, clampf(dt / 0.12, 0.0, 1.0))
				s += 0.52 * env * sin(TAU * freq * dt)
				s += 0.18 * exp(-dt * 35.0) * rng.randf_range(-1.0, 1.0)
		buf[i] = clampf(s * 0.72, -1.0, 1.0)
	return _make_wav(buf, rate, true)


func _synth_sword_clash() -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.75
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var partials: Array[float] = [1420.0, 2185.0, 3190.0, 4410.0, 5820.0]
	for i in range(n):
		var t := float(i) / float(rate)
		var impact := exp(-t * 48.0) * rng.randf_range(-1.0, 1.0) * 0.65
		var ring := 0.0
		for p_idx in range(partials.size()):
			var f: float = partials[p_idx]
			ring += sin(TAU * f * t + 0.3 * sin(TAU * 42.0 * t)) * exp(-t * (5.5 + p_idx * 2.4))
		# Echo tail
		var echo := 0.0
		if t > 0.18:
			var te := t - 0.18
			echo = 0.28 * sin(TAU * 2185.0 * te) * exp(-te * 7.5)
		buf[i] = clampf((impact + ring * 0.24 + echo) * 0.9, -1.0, 1.0)
	return _make_wav(buf, rate, false)


func _synth_metal_scrape() -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.6
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(n):
		var t := float(i) / float(rate)
		var env := sin(PI * clampf(t / dur, 0.0, 1.0))
		var sweep := lerpf(1600.0, 3900.0, t / dur)
		var grit := sin(TAU * sweep * t + 2.5 * sin(TAU * 310.0 * t))
		var noise := rng.randf_range(-1.0, 1.0) * 0.25
		buf[i] = clampf((grit * 0.35 + noise) * env * 0.85, -1.0, 1.0)
	return _make_wav(buf, rate, false)


func _synth_bass_boom() -> AudioStreamWAV:
	var rate := 22050
	var dur := 1.15
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(rate)
		var sub_f := lerpf(98.0, 32.0, clampf(t / 0.55, 0.0, 1.0))
		var sub := sin(TAU * sub_f * t) * exp(-t * 3.4) * 0.85
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.12)
		var rumble := lp * exp(-t * 4.2) * 0.65
		buf[i] = clampf(sub + rumble, -1.0, 1.0)
	return _make_wav(buf, rate, false)


func _synth_distant_war_cry() -> AudioStreamWAV:
	var rate := 22050
	var dur := 1.3
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var bp := 0.0
	for i in range(n):
		var t := float(i) / float(rate)
		var env := pow(sin(PI * clampf(t / dur, 0.0, 1.0)), 1.4)
		bp = lerpf(bp, rng.randf_range(-1.0, 1.0), 0.16)
		var formant := 0.35 * sin(TAU * lerpf(320.0, 440.0, t / dur) * t)
		formant += 0.22 * sin(TAU * lerpf(510.0, 620.0, t / dur) * t)
		buf[i] = clampf((bp * 0.45 + formant * 0.35) * env * 0.75, -1.0, 1.0)
	return _make_wav(buf, rate, false)


func _synth_mecha_forge() -> AudioStreamWAV:
	var rate := 22050
	var dur := 1.4
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(rate)
		var env := exp(-t * 2.1)
		var riser := lerpf(140.0, 880.0, clampf(t / 0.7, 0.0, 1.0))
		var mech := sin(TAU * riser * t + 1.8 * sin(TAU * 60.0 * t)) * 0.38
		var chime := sin(TAU * 1320.0 * t) * exp(-maxf(0.0, t - 0.35) * 4.5) * (1.0 if t > 0.35 else 0.0) * 0.35
		var sub := sin(TAU * 55.0 * t) * exp(-t * 2.8) * 0.55
		buf[i] = clampf((mech + chime + sub) * env, -1.0, 1.0)
	return _make_wav(buf, rate, false)


func _synth_time_warp() -> AudioStreamWAV:
	var rate := 22050
	var dur := 1.6
	var n := int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(rate)
		var drop_f := lerpf(620.0, 48.0, clampf(t / 0.9, 0.0, 1.0))
		var warp := sin(TAU * drop_f * t) * exp(-t * 2.2) * 0.55
		var crystal := sin(TAU * 1046.5 * t) * sin(PI * clampf(t / dur, 0.0, 1.0)) * 0.18
		buf[i] = clampf(warp + crystal, -1.0, 1.0)
	return _make_wav(buf, rate, false)


# ---------------------------------------------------------------------------
# Process & 60 FPS Visual Rendering
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_mode_time += delta
	_shake_amount = maxf(0.0, _shake_amount - delta * 18.0)
	_flash_alpha = maxf(0.0, _flash_alpha - delta * 2.4)

	var dt_world := delta * _world_time_scale
	for e in _embers:
		e["x"] = wrapf(float(e["x"]) + float(e["vx"]) * dt_world, 0.0, 1.0)
		e["y"] = wrapf(float(e["y"]) + float(e["vy"]) * dt_world, 0.0, 1.0)
	for p in _petals:
		p["x"] = wrapf(float(p["x"]) + float(p["vx"]) * dt_world, 0.0, 1.0)
		p["y"] = wrapf(float(p["y"]) + float(p["vy"]) * dt_world, 0.0, 1.0)
		p["angle"] = float(p["angle"]) + dt_world * 3.5

	for i in range(_slash_trails.size() - 1, -1, -1):
		_slash_trails[i]["life"] = float(_slash_trails[i]["life"]) - delta
		if float(_slash_trails[i]["life"]) <= 0.0:
			_slash_trails.remove_at(i)

	if mode == VisualMode.MONTAGE_TOPAZ and fmod(_mode_time, 0.28) < delta:
		_regenerate_lightning()

	if is_instance_valid(_canvas):
		_canvas.queue_redraw()


func _regenerate_lightning() -> void:
	_bolts.clear()
	for _b in range(3):
		var pts := PackedVector2Array()
		var x := randf_range(0.12, 0.88)
		var y := 0.05
		pts.append(Vector2(x, y))
		for _s in range(7):
			x = clampf(x + randf_range(-0.11, 0.11), 0.05, 0.95)
			y += randf_range(0.1, 0.14)
			pts.append(Vector2(x, minf(y, 0.92)))
		_bolts.append(pts)


func draw_stage(c: Control) -> void:
	var sz := c.get_viewport_rect().size
	var shake_off := Vector2(
		randf_range(-_shake_amount, _shake_amount),
		randf_range(-_shake_amount, _shake_amount)
	) if _shake_amount > 0.05 else Vector2.ZERO

	# Base black backdrop
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.015, 0.015, 0.025, 1.0))

	match mode:
		VisualMode.BLACK:
			pass
		VisualMode.THE_CREATOR, VisualMode.RINGS_DESCEND:
			_draw_creator_scene(c, sz, shake_off)
		VisualMode.ANCIENT_GIFT, VisualMode.CURSE_GREED:
			_draw_earth_scene(c, sz, shake_off)
		VisualMode.MONTAGE_RUBY:
			_draw_montage_ruby(c, sz, shake_off)
		VisualMode.MONTAGE_SAPPHIRE:
			_draw_montage_sapphire(c, sz, shake_off)
		VisualMode.MONTAGE_TOPAZ:
			_draw_montage_topaz(c, sz, shake_off)
		VisualMode.MONTAGE_ONYX:
			_draw_montage_onyx(c, sz, shake_off)
		VisualMode.MONTAGE_ROSE:
			_draw_montage_rose(c, sz, shake_off)
		VisualMode.MONTAGE_ERAS:
			_draw_montage_eras(c, sz, shake_off)
		VisualMode.FIRST_VICTOR, VisualMode.MECHA_FORGE:
			_draw_first_victor(c, sz, shake_off)
		VisualMode.BEYOND_TIME:
			_draw_beyond_time(c, sz, shake_off)
		VisualMode.WHITE_OUT:
			c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.92, 0.98, 1.0, 1.0))
		VisualMode.TITLE_CARD:
			_draw_title_backdrop(c, sz)

	# Active sword/energy slash trails
	for tr in _slash_trails:
		var a := Vector2(tr["a"]) * sz + shake_off
		var b := Vector2(tr["b"]) * sz + shake_off
		var frac := clampf(float(tr["life"]) / float(tr["max_life"]), 0.0, 1.0)
		var col: Color = tr["col"]
		c.draw_line(a, b, Color(col.r, col.g, col.b, frac * 0.9), 3.0 * frac + 1.0, true)
		c.draw_line(a, b, Color(1, 1, 1, frac), 1.2, true)

	# Cinematic screen flash
	if _flash_alpha > 0.01:
		c.draw_rect(Rect2(Vector2.ZERO, sz), Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_alpha))

	# Cinematic letterbox bars (top & bottom)
	var bar_h := sz.y * 0.095
	c.draw_rect(Rect2(0, 0, sz.x, bar_h), Color(0, 0, 0, 0.96))
	c.draw_rect(Rect2(0, sz.y - bar_h, sz.x, bar_h), Color(0, 0, 0, 0.96))
	c.draw_line(Vector2(0, bar_h), Vector2(sz.x, bar_h), Color(0.82, 0.68, 0.34, 0.35), 1.0)
	c.draw_line(Vector2(0, sz.y - bar_h), Vector2(sz.x, sz.y - bar_h), Color(0.82, 0.68, 0.34, 0.35), 1.0)


func _draw_stars(c: Control, sz: Vector2, alpha: float) -> void:
	for s in _stars:
		var tw := 0.45 + 0.55 * sin(_time * float(s["speed"]) + float(s["phase"]))
		var pos := Vector2(float(s["x"]) * sz.x, float(s["y"]) * sz.y)
		c.draw_circle(pos, float(s["size"]), Color(0.92, 0.95, 1.0, alpha * tw))


func _draw_creator_scene(c: Control, sz: Vector2, off: Vector2) -> void:
	var center := sz * 0.5 + Vector2(0, -sz.y * 0.06) + off
	var star_a := clampf(_mode_time * 0.6, 0.0, 1.0) if mode == VisualMode.THE_CREATOR else 1.0
	_draw_stars(c, sz, star_a)

	# Swirling cosmic nebula rings
	for r_i in range(4):
		var rad := 32.0 + r_i * 26.0 + sin(_time * 0.9 + r_i) * 4.0
		var col := Color(0.32 + r_i * 0.08, 0.24 + r_i * 0.09, 0.68, 0.14)
		c.draw_arc(center, rad, _time * (0.25 + r_i * 0.08), _time * (0.25 + r_i * 0.08) + TAU * 0.72, 36, col, 6.0 - r_i)

	# Divine Entity: Astral (radiant golden-white cosmic silhouette with sacred halos)
	var glow_pulse := 0.85 + 0.15 * sin(_time * 2.2)
	c.draw_circle(center, 46.0 * glow_pulse, Color(0.98, 0.9, 0.62, 0.12))
	c.draw_circle(center, 26.0 * glow_pulse, Color(1.0, 0.96, 0.82, 0.26))
	# Sacred geometric wings / rays
	for k in range(8):
		var ang := k * (TAU / 8.0) + _time * 0.15
		var p2 := center + Vector2(cos(ang), sin(ang)) * (54.0 if k % 2 == 0 else 36.0)
		c.draw_line(center, p2, Color(1.0, 0.93, 0.68, 0.32), 1.5, true)
	# Ethereal deity silhouette
	c.draw_circle(center + Vector2(0, -14), 8.5, Color(1.0, 0.98, 0.92, 0.95))
	var robe := PackedVector2Array([
		center + Vector2(-10, -4),
		center + Vector2(10, -4),
		center + Vector2(18, 28),
		center + Vector2(0, 22),
		center + Vector2(-18, 28),
	])
	c.draw_colored_polygon(robe, Color(0.96, 0.94, 1.0, 0.88))
	c.draw_arc(center + Vector2(0, -14), 14.0, 0, TAU, 28, Color(1.0, 0.88, 0.45, 0.85), 1.5)

	# 5 Legendary Rings orbiting Astral (or streaking down to Earth)
	var count := 5 if mode == VisualMode.RINGS_DESCEND else _rings_revealed
	for i in range(count):
		var rc := RING_COLORS[i]
		var rpos: Vector2
		if mode == VisualMode.RINGS_DESCEND:
			var t := clampf(_mode_time / 2.0, 0.0, 1.0)
			var start_ang := -PI * 0.5 + i * (TAU / 5.0)
			var start_p := center + Vector2(cos(start_ang), sin(start_ang)) * 52.0
			var end_p := Vector2(sz.x * (0.2 + i * 0.15), sz.y * 0.96)
			rpos = start_p.lerp(end_p, t * t)
			c.draw_line(start_p.lerp(end_p, maxf(0.0, t * t - 0.18)), rpos, Color(rc.r, rc.g, rc.b, 0.7), 3.0, true)
		else:
			var ang := -PI * 0.5 + i * (TAU / 5.0) + _time * 0.55
			rpos = center + Vector2(cos(ang) * 62.0, sin(ang) * 44.0)
		_draw_ring_icon(c, rpos, 7.0, rc)


func _draw_earth_scene(c: Control, sz: Vector2, off: Vector2) -> void:
	var is_curse := (mode == VisualMode.CURSE_GREED)
	var blend := clampf(_mode_time / 2.2, 0.0, 1.0) if is_curse else 0.0
	var sky_top := Color(0.08, 0.16, 0.34).lerp(Color(0.22, 0.03, 0.06), blend)
	var sky_bot := Color(0.32, 0.48, 0.52).lerp(Color(0.45, 0.10, 0.08), blend)
	c.draw_rect(Rect2(Vector2.ZERO, Vector2(sz.x, sz.y * 0.65)), sky_top)
	c.draw_rect(Rect2(Vector2(0, sz.y * 0.45), Vector2(sz.x, sz.y * 0.25)), Color(sky_bot.r, sky_bot.g, sky_bot.b, 0.55))

	# Distant mountains & rising ancient cities
	var ground_y := sz.y * 0.68
	var sil_col := Color(0.06, 0.10, 0.14).lerp(Color(0.08, 0.02, 0.03), blend)
	c.draw_rect(Rect2(Vector2(0, ground_y), Vector2(sz.x, sz.y - ground_y)), sil_col)

	# City towers & village roofs along horizon
	for i in range(9):
		var tx := sz.x * (0.08 + i * 0.105) + off.x
		var th := 22.0 + float((i * 19) % 28)
		c.draw_rect(Rect2(tx, ground_y - th, 18.0, th), sil_col)
		# Warm lights turn to fire/smoke in curse phase
		var win_col := Color(1.0, 0.88, 0.45, 0.85) if not is_curse else Color(1.0, 0.32, 0.12, 0.9)
		c.draw_rect(Rect2(tx + 5, ground_y - th + 6, 4, 5), win_col)

	# 5 Ring blessings above horizon (shifting from harmonious arc to tense fracture)
	for i in range(5):
		var spread := 0.15 if not is_curse else 0.17
		var rx := sz.x * (0.2 + i * spread) + off.x
		var ry := sz.y * (0.28 + sin(_time * 1.6 + i) * 0.02) + off.y
		_draw_ring_icon(c, Vector2(rx, ry), 6.5, RING_COLORS[i])

	if is_curse:
		_draw_embers(c, sz, Color(1.0, 0.35, 0.12, 0.85))


func _draw_montage_ruby(c: Control, sz: Vector2, off: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.18, 0.03, 0.02))
	var center := sz * 0.5 + off
	var rad := 26.0 + fmod(_mode_time * 95.0, 120.0)
	c.draw_circle(center, rad, Color(1.0, 0.35, 0.08, 0.32))
	c.draw_circle(center, rad * 0.55, Color(1.0, 0.82, 0.25, 0.45))
	_draw_warrior_silhouette(c, center + Vector2(0, 14), RING_COLORS[0], 1.15)
	_draw_embers(c, sz, Color(1.0, 0.55, 0.15, 0.95))


func _draw_montage_sapphire(c: Control, sz: Vector2, off: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.08, 0.18))
	var center := sz * 0.5 + off
	# Giant clockwork time-freeze rings
	c.draw_arc(center, 74.0, 0, TAU, 48, Color(0.35, 0.88, 1.0, 0.65), 2.0)
	c.draw_arc(center, 52.0, 0, TAU, 36, Color(0.55, 0.95, 1.0, 0.45), 1.5)
	for tick in range(12):
		var a := tick * (TAU / 12.0)
		c.draw_line(center + Vector2(cos(a), sin(a)) * 64.0, center + Vector2(cos(a), sin(a)) * 74.0, Color(0.6, 0.95, 1.0, 0.8), 1.5)
	# Clock hands frozen
	c.draw_line(center, center + Vector2(0, -44), Color(0.8, 0.98, 1.0, 0.9), 2.0)
	c.draw_line(center, center + Vector2(30, -14), Color(0.8, 0.98, 1.0, 0.9), 1.5)
	_draw_warrior_silhouette(c, center + Vector2(0, 14), RING_COLORS[1], 1.1)


func _draw_montage_topaz(c: Control, sz: Vector2, off: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.07, 0.02))
	for bolt in _bolts:
		for i in range(bolt.size() - 1):
			var p1 := bolt[i] * sz + off
			var p2 := bolt[i + 1] * sz + off
			c.draw_line(p1, p2, Color(1.0, 0.9, 0.25, 0.9), 3.0, true)
			c.draw_line(p1, p2, Color(1.0, 1.0, 0.95, 1.0), 1.2, true)
	# High-speed afterimages
	for ghost in range(4):
		var gx := sz.x * (0.22 + ghost * 0.18) + off.x
		_draw_warrior_silhouette(c, Vector2(gx, sz.y * 0.56 + off.y), Color(1.0, 0.88, 0.25, 0.25 + ghost * 0.22), 1.05)


func _draw_montage_onyx(c: Control, sz: Vector2, off: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.02, 0.10))
	var center := sz * 0.5 + off
	# Dark shadow eclipse
	c.draw_circle(center + Vector2(0, -24), 40.0, Color(0.62, 0.22, 0.98, 0.35))
	c.draw_circle(center + Vector2(0, -24), 30.0, Color(0.03, 0.01, 0.06, 1.0))
	# Shadow monster eyes rising in the dark
	for m in range(6):
		var mx := sz.x * (0.14 + m * 0.145) + off.x
		var my := sz.y * (0.64 + sin(_time * 2.5 + m) * 0.02) + off.y
		c.draw_circle(Vector2(mx - 4, my), 2.2, Color(0.92, 0.35, 1.0, 0.95))
		c.draw_circle(Vector2(mx + 4, my), 2.2, Color(0.92, 0.35, 1.0, 0.95))
	_draw_warrior_silhouette(c, center + Vector2(0, 14), RING_COLORS[3], 1.15)


func _draw_montage_rose(c: Control, sz: Vector2, off: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.14, 0.04, 0.10))
	var center := sz * 0.5 + off
	c.draw_arc(center, 58.0 + sin(_time * 4.0) * 6.0, 0, TAU, 36, Color(1.0, 0.58, 0.82, 0.65), 2.5)
	_draw_warrior_silhouette(c, center + Vector2(0, 14), RING_COLORS[4], 1.1)
	for p in _petals:
		var pos := Vector2(float(p["x"]) * sz.x, float(p["y"]) * sz.y) + off
		c.draw_circle(pos, float(p["size"]), Color(1.0, 0.62, 0.84, 0.85))


func _draw_montage_eras(c: Control, sz: Vector2, off: Vector2) -> void:
	var era_bgs: Array[Color] = [
		Color(0.14, 0.05, 0.04),
		Color(0.05, 0.06, 0.14),
		Color(0.12, 0.09, 0.03),
	]
	var era_bg: Color = era_bgs[_era_index % 3]
	c.draw_rect(Rect2(Vector2.ZERO, sz), era_bg)
	var center := sz * 0.5 + off
	# 5 rings rapidly orbiting and clashing
	for i in range(5):
		var a := i * (TAU / 5.0) + _time * 3.2
		var rp := center + Vector2(cos(a) * 68.0, sin(a) * 34.0)
		_draw_ring_icon(c, rp, 7.5, RING_COLORS[i])
	_draw_embers(c, sz, Color(1.0, 0.45, 0.2, 0.8))


func _draw_first_victor(c: Control, sz: Vector2, off: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.04, 0.06))
	var center := sz * 0.5 + Vector2(0, 8) + off
	var ground_y := sz.y * 0.74

	# Ruined battlefield ground + broken swords
	c.draw_rect(Rect2(0, ground_y, sz.x, sz.y - ground_y), Color(0.03, 0.025, 0.04))
	for b in range(7):
		var bx := sz.x * (0.1 + b * 0.13)
		c.draw_line(Vector2(bx, ground_y + 4), Vector2(bx + (6 if b % 2 == 0 else -6), ground_y - 16), Color(0.28, 0.26, 0.32, 0.7), 2.0)

	# Towering wish light pillar behind Rein
	var pillar_w := 68.0 if mode == VisualMode.MECHA_FORGE else 44.0
	c.draw_rect(Rect2(center.x - pillar_w * 0.5, 0, pillar_w, ground_y), Color(0.95, 0.92, 1.0, 0.10))
	c.draw_rect(Rect2(center.x - pillar_w * 0.22, 0, pillar_w * 0.44, ground_y), Color(1.0, 0.98, 1.0, 0.18))

	# Rein silhouette standing victorious
	_draw_warrior_silhouette(c, Vector2(center.x, ground_y - 22), Color(0.88, 0.92, 1.0), 1.3)

	# All 5 rings orbiting Rein
	for i in range(5):
		var a := i * (TAU / 5.0) + _time * 0.9
		var rp := Vector2(center.x, ground_y - 34) + Vector2(cos(a) * 44.0, sin(a) * 16.0)
		_draw_ring_icon(c, rp, 5.5, RING_COLORS[i])

	# Mecha Ring manifestation (hexagonal tech-arcane ring above Rein's hand)
	if mode == VisualMode.MECHA_FORGE:
		var mp := Vector2(center.x, ground_y - 68 + sin(_time * 3.0) * 3.0)
		# Rotating mechanical gear halo
		c.draw_arc(mp, 24.0, _time * 1.4, _time * 1.4 + TAU * 0.8, 18, Color(0.5, 0.95, 1.0, 0.65), 2.0)
		c.draw_arc(mp, 17.0, -_time * 2.0, -_time * 2.0 + TAU * 0.75, 6, Color(0.85, 0.98, 1.0, 0.9), 2.0)
		_draw_ring_icon(c, mp, 9.5, MECHA_COLOR)

	_draw_embers(c, sz, Color(0.75, 0.7, 0.8, 0.45))


func _draw_beyond_time(c: Control, sz: Vector2, off: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.06, 0.12))
	var center := sz * 0.5 + off

	# Giant frozen Clock Up rings across the screen
	c.draw_arc(center, 94.0, 0, TAU, 56, Color(0.32, 0.85, 1.0, 0.35), 2.0)
	c.draw_arc(center, 66.0, 0, TAU, 44, Color(0.52, 0.94, 1.0, 0.45), 1.5)

	# Frozen dust & embers (world_time_scale -> 0.0 stops them dead!)
	_draw_embers(c, sz, Color(0.65, 0.92, 1.0, 0.8))

	# Rein walking forward through frozen time into radiant future light
	var rein_x := lerpf(sz.x * 0.32, sz.x * 0.62, _rein_walk_progress) + off.x
	var rein_y := sz.y * 0.62 + off.y
	_draw_warrior_silhouette(c, Vector2(rein_x, rein_y), MECHA_COLOR, 1.25)
	# Subtle light portal ahead of Rein
	var portal_pos := Vector2(sz.x * 0.74, sz.y * 0.54)
	var portal_rad := 24.0 + _rein_walk_progress * 110.0
	c.draw_circle(portal_pos, portal_rad, Color(0.78, 0.96, 1.0, 0.25 + _rein_walk_progress * 0.55))


func _draw_title_backdrop(c: Control, sz: Vector2) -> void:
	_draw_stars(c, sz, 0.45)
	var center := sz * 0.5
	for i in range(6):
		var col := RING_COLORS[i] if i < 5 else MECHA_COLOR
		var a := i * (TAU / 6.0) + _time * 0.25
		var rp := center + Vector2(cos(a) * 118.0, sin(a) * 52.0)
		_draw_ring_icon(c, rp, 4.5, Color(col.r, col.g, col.b, 0.55))


func _draw_ring_icon(c: Control, pos: Vector2, rad: float, col: Color) -> void:
	c.draw_circle(pos, rad * 1.9, Color(col.r, col.g, col.b, 0.22))
	c.draw_arc(pos, rad, 0, TAU, 24, col, 2.5)
	c.draw_circle(pos + Vector2(0, -rad), rad * 0.42, Color(1.0, 0.98, 0.95, 0.95))


func _draw_warrior_silhouette(c: Control, base_pos: Vector2, aura_col: Color, sc: float) -> void:
	c.draw_circle(base_pos + Vector2(0, -10 * sc), 20.0 * sc, Color(aura_col.r, aura_col.g, aura_col.b, 0.22))
	# Head
	c.draw_circle(base_pos + Vector2(0, -20 * sc), 5.5 * sc, Color(0.06, 0.06, 0.09, 0.96))
	# Glowing eyes
	c.draw_circle(base_pos + Vector2(-2 * sc, -20 * sc), 1.2 * sc, aura_col)
	c.draw_circle(base_pos + Vector2(2 * sc, -20 * sc), 1.2 * sc, aura_col)
	# Cape & body silhouette
	var body := PackedVector2Array([
		base_pos + Vector2(-8 * sc, -13 * sc),
		base_pos + Vector2(8 * sc, -13 * sc),
		base_pos + Vector2(13 * sc, 16 * sc),
		base_pos + Vector2(-13 * sc, 16 * sc),
	])
	c.draw_colored_polygon(body, Color(0.07, 0.07, 0.11, 0.96))


func _draw_embers(c: Control, sz: Vector2, col: Color) -> void:
	for e in _embers:
		var pos := Vector2(float(e["x"]) * sz.x, float(e["y"]) * sz.y)
		c.draw_circle(pos, float(e["size"]), col)


class _StageDrawControl extends Control:
	var stage: PrologCinematicStage
	func _draw() -> void:
		if is_instance_valid(stage):
			stage.draw_stage(self)
