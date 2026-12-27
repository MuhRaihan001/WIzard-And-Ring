extends StoryMode
## Prolog Sinematik Resmi: **WIZARD AND RING**
## 1 Story = 1 Script (`extends StoryMode`) — dijalankan lewat `StoryManager.play("story_prolog")`.
##
## 5 Babak:
## - Scene 1: THE CREATOR (Astral & penciptaan 5 Cincin Legendaris)
## - Scene 2: THE GIFT BECOMES A CURSE (Zaman kuno & keserakahan manusia)
## - Scene 3: BATTLE OF RINGS (Montage peperangan 5 elemen lintas era + sound design intens)
## - Scene 4: THE FIRST VICTOR (Rein, pemenang pertama & lahirnya Mecha Ring)
## - Scene 5: BEYOND TIME (Clock Up menembus masa depan + Title Card)

const PROLOG_STAGE_SCRIPT = preload("res://scripts/src/stories/_prolog_stage.gd")

var _stage: PrologCinematicStage = null


func _init() -> void:
	story_id = "story_prolog"
	story_title = "PROLOG"
	story_subtitle = "Wizard and Ring"
	repeatable = false
	lock_player_on_start = true
	auto_save_on_complete = true


func _on_story_start() -> void:
	_stage = PROLOG_STAGE_SCRIPT.new()
	add_child(_stage)
	_stage.skip_requested.connect(_on_skip_pressed)
	BGM.duck(-24.0, 2.5)


func _on_skip_pressed() -> void:
	abort()
	if TextBox.is_active:
		TextBox.end_dialog()


func _cleanup_stage() -> void:
	if is_instance_valid(_stage):
		_stage.stop_all_cinematic_loops(0.35)
		_stage.queue_free()
		_stage = null


func _on_story_complete() -> void:
	_cleanup_stage()
	await fade_in(0.8)


func _on_story_abort() -> void:
	_cleanup_stage()
	StoryManager.set_flag("prolog_completed", true)
	StoryManager.mark_completed("story_prolog", true)
	await fade_in(0.35)


func _play() -> void:
	# =========================================================================
	# SCENE 1: THE CREATOR
	# =========================================================================
	_stage.set_mode(PrologCinematicStage.VisualMode.BLACK)
	await fade_out(0.05, Color.BLACK)
	_stage.start_cosmic_drone()
	await wait(1.0)

	_stage.set_mode(PrologCinematicStage.VisualMode.THE_CREATOR)
	await fade_in(1.6)
	await wait(0.9)

	await say("Narator", "Sebelum kerajaan berdiri, sebelum sejarah ditulis oleh darah... semesta hanyalah kehampaan yang sunyi.", "", true)
	if is_aborted:
		return

	_stage.trigger_flash(Color(1.0, 0.94, 0.72), 0.55)
	sfx("transform", -2.0, 0.0, 0.75)
	await wait(0.7)

	await say("Narator", "Dari tengah cahaya kosmik yang abadi, bangkitlah sosok ilahi sang Dewa Pencipta—Astral.", "", true)
	if is_aborted:
		return

	# Lima cincin legendaris muncul satu per satu mengorbit Astral
	var ring_intros := [
		["ruby_fire", Color(0.98, 0.25, 0.24), "Ruby Ring — api yang menyala tak pernah padam."],
		["sapphire_time_pulse", Color(0.25, 0.82, 1.0), "Sapphire Ring — kuasa atas aliran waktu itu sendiri."],
		["topaz_thunder", Color(1.0, 0.88, 0.24), "Topaz Ring — kecepatan dan amukan petir dari langit."],
		["onyx_shadow", Color(0.66, 0.28, 0.98), "Onyx Ring — kendali atas bayangan dan para monster."],
		["rose_blossom", Color(1.0, 0.52, 0.80), "Rose Ring — badai kelopak dan cahaya penyembuh kehidupan."],
	]
	for i in range(ring_intros.size()):
		if is_aborted:
			return
		_stage.set_rings_revealed(i + 1)
		sfx(str(ring_intros[i][0]), -2.5, 0.02, 1.0)
		_stage.trigger_flash(ring_intros[i][1], 0.32)
		await wait(0.45)

	await dialog([
		{"name": "Narator", "text": "Lima cincin legendaris ditempa dari kehendak sang pencipta: Ruby, Sapphire, Topaz, Onyx, dan Rose."},
		{"name": "Narator", "text": "Astral menganugerahkannya kepada umat manusia—dengan harapan mereka akan melindungi kehidupan dan membangun masa depan yang lebih baik."},
	], true)
	if is_aborted:
		return

	# Kelima cincin meluncur turun menuju bumi
	_stage.set_mode(PrologCinematicStage.VisualMode.RINGS_DESCEND)
	sfx("portal", 0.5, 0.0, 0.85)
	_stage.play_cinematic_sfx("bass_boom", -6.0, 0.9)
	await wait(1.9)
	await fade_out(0.7, Color.BLACK)
	if is_aborted:
		return

	# =========================================================================
	# SCENE 2: THE GIFT BECOMES A CURSE
	# =========================================================================
	_stage.set_mode(PrologCinematicStage.VisualMode.ANCIENT_GIFT)
	await fade_in(1.0)
	await wait(0.6)

	await say("Narator", "Di bumi pada zaman kuno, manusia menemukan kelima anugerah itu. Desa terlindungi, peradaban tumbuh, dan cahaya harapan menyinari dunia.", "", true)
	if is_aborted:
		return

	# Langit perlahan memerah gelap: keserakahan merasuki manusia
	_stage.set_mode(PrologCinematicStage.VisualMode.CURSE_GREED)
	_stage.play_cinematic_sfx("bass_boom", -5.0, 0.72)
	sfx("raid_alarm", -5.0, 0.0, 0.75)
	await wait(1.1)

	await dialog([
		{"name": "Narator", "text": "Namun hati manusia tak pernah puas. Para raja menginginkan takhta lebih luas, para petarung memuja kekuatan mutlak."},
		{"name": "Narator", "text": "Sungguh ironis—sesuatu yang diciptakan demi kedamaian justru menjadi alasan manusia saling menghancurkan."},
	], true)
	if is_aborted:
		return

	# =========================================================================
	# SCENE 3: BATTLE OF RINGS (Montage Intens + Sound Design Peperangan)
	# =========================================================================
	await fade_out(0.3, Color.BLACK)
	_stage.start_war_ambience()
	_stage.play_cinematic_sfx("war_cry", -5.0, 0.95)
	await wait(0.2)

	# 3A — RUBY: Ledakan api besar + benturan pedang
	_stage.set_mode(PrologCinematicStage.VisualMode.MONTAGE_RUBY)
	await fade_in(0.2)
	_stage.play_cinematic_sfx("sword_clash", -2.0, 1.0)
	_stage.add_slash_trail(Vector2(0.18, 0.72), Vector2(0.84, 0.26), Color(1.0, 0.45, 0.15))
	_stage.trigger_shake(7.5)
	await wait(0.32)
	sfx("ruby_meteor", 2.0, 0.02, 0.95)
	_stage.play_cinematic_sfx("bass_boom", -1.0, 0.88)
	_stage.trigger_flash(Color(1.0, 0.35, 0.1), 0.7)
	_stage.trigger_shake(10.0)
	await wait(0.85)
	if is_aborted:
		return

	# 3B — SAPPHIRE: Waktu membeku di tengah benturan baja
	_stage.set_mode(PrologCinematicStage.VisualMode.MONTAGE_SAPPHIRE)
	_stage.play_cinematic_sfx("metal_scrape", -2.5, 1.05)
	_stage.add_slash_trail(Vector2(0.82, 0.30), Vector2(0.22, 0.68), Color(0.35, 0.92, 1.0))
	await wait(0.28)
	sfx("clock_up", 2.0, 0.0, 1.0)
	_stage.play_cinematic_sfx("time_warp", -4.0, 1.0)
	_stage.trigger_flash(Color(0.3, 0.88, 1.0), 0.6)
	await wait(0.95)
	if is_aborted:
		return

	# 3C — TOPAZ: Kilat & kecepatan ekstrem
	_stage.set_mode(PrologCinematicStage.VisualMode.MONTAGE_TOPAZ)
	sfx("topaz_dash", 1.5, 0.04, 1.05)
	_stage.play_cinematic_sfx("sword_clash", -2.0, 1.18)
	_stage.add_slash_trail(Vector2(0.12, 0.52), Vector2(0.90, 0.44), Color(1.0, 0.92, 0.25))
	_stage.trigger_shake(7.0)
	await wait(0.32)
	sfx("topaz_storm", 2.0, 0.02, 1.0)
	_stage.trigger_flash(Color(1.0, 0.96, 0.45), 0.65)
	await wait(0.8)
	if is_aborted:
		return

	# 3D — ONYX: Pasukan bayangan & monster bangkit
	_stage.set_mode(PrologCinematicStage.VisualMode.MONTAGE_ONYX)
	sfx("onyx_eclipse", 2.0, 0.02, 0.92)
	_stage.play_cinematic_sfx("war_cry", -4.0, 0.82)
	_stage.play_cinematic_sfx("bass_boom", -2.0, 0.78)
	_stage.trigger_shake(8.5)
	await wait(1.05)
	if is_aborted:
		return

	# 3E — ROSE: Badai kelopak & cahaya penyembuh di tengah perang
	_stage.set_mode(PrologCinematicStage.VisualMode.MONTAGE_ROSE)
	_stage.play_cinematic_sfx("metal_scrape", -3.0, 0.92)
	sfx("rose_tempest", 1.5, 0.03, 1.0)
	_stage.add_slash_trail(Vector2(0.24, 0.24), Vector2(0.78, 0.76), Color(1.0, 0.55, 0.82))
	_stage.trigger_flash(Color(1.0, 0.62, 0.85), 0.5)
	await wait(1.0)
	if is_aborted:
		return

	# 3F — Pergantian era cepat + aturan Battle of Rings
	_stage.set_mode(PrologCinematicStage.VisualMode.MONTAGE_ERAS)
	for era in range(3):
		if is_aborted:
			return
		_stage.set_era_index(era)
		_stage.play_cinematic_sfx("sword_clash", -2.5, 0.9 + era * 0.14)
		_stage.trigger_flash(PrologCinematicStage.RING_COLORS[era], 0.35)
		_stage.trigger_shake(6.5)
		await wait(0.42)

	await dialog([
		{"name": "Narator", "text": "Kerajaan runtuh. Era berganti. Selama berabad-abad, perebutan kelima cincin melahirkan konflik abadi—Battle of Rings."},
		{"name": "Narator", "text": "Aturannya kejam namun sederhana: siapa pun yang kehilangan cincinnya, kehilangan seluruh kuasanya."},
		{"name": "Narator", "text": "Namun bagi satu orang yang sanggup mengumpulkan kelima cincin itu... dunia akan tunduk pada satu permohonannya."},
	], true)
	if is_aborted:
		return

	# =========================================================================
	# SCENE 4: THE FIRST VICTOR (Rein & Lahirnya Mecha Ring)
	# =========================================================================
	_stage.stop_all_cinematic_loops(1.2)
	await fade_out(0.85, Color.BLACK)
	if is_aborted:
		return

	_stage.set_mode(PrologCinematicStage.VisualMode.FIRST_VICTOR)
	_stage.start_cosmic_drone()
	await fade_in(1.3)
	await wait(0.9)

	await dialog([
		{"name": "Narator", "text": "Ketika debu peperangan panjang akhirnya mereda, tak ada lagi pasukan yang tersisa di medan yang hancur."},
		{"name": "Narator", "text": "Hanya satu pria yang berdiri tegak menggenggam kelima cincin sekaligus—Rein, petarung terkuat pada zamannya."},
	], true)
	if is_aborted:
		return

	await say("Rein", "Kekayaan... kedamaian... keabadian? Semua itu terlalu sempit.", "", true)
	if is_aborted:
		return

	await say("Rein", "Berikan aku kekuatan yang bahkan melampaui kelima cincin ini. Kekuatan yang tak terikat oleh aturan kalian.", "", true)
	if is_aborted:
		return

	# Permohonan dikabulkan -> MECHA RING tercipta!
	_stage.set_mode(PrologCinematicStage.VisualMode.MECHA_FORGE)
	_stage.play_cinematic_sfx("mecha_forge", -1.5, 1.0)
	sfx("mecha_cannon", 0.5, 0.0, 0.9)
	_stage.trigger_flash(Color(0.65, 0.96, 1.0), 0.85)
	_stage.trigger_shake(9.0)
	await wait(1.35)
	if is_aborted:
		return

	await dialog([
		{"name": "Narator", "text": "Cahaya mengabulkan ambisinya. Energi mekanis dan sihir kuno menyatu, melahirkan cincin keenam yang tak pernah diciptakan Astral."},
		{"name": "Narator", "text": "Mecha Ring. Sebuah anomali yang berdiri di luar sistem Battle of Rings."},
	], true)
	if is_aborted:
		return

	# =========================================================================
	# SCENE 5: BEYOND TIME (Clock Up Menuju Masa Depan)
	# =========================================================================
	await fade_out(0.6, Color.BLACK)
	_stage.set_mode(PrologCinematicStage.VisualMode.BEYOND_TIME)
	_stage.set_world_time_scale(1.0)
	_stage.set_rein_walk_progress(0.0)
	await fade_in(0.9)
	await wait(0.5)

	await say("Rein", "Clock Up.", "", true)
	if is_aborted:
		return

	# Dunia melambat dan membeku total sementara Rein tetap melangkah ke masa depan
	sfx("clock_up", 2.5, 0.0, 0.92)
	_stage.play_cinematic_sfx("time_warp", -2.0, 0.95)
	_stage.trigger_flash(Color(0.35, 0.92, 1.0), 0.7)

	var tw_freeze := create_tween()
	tw_freeze.tween_method(_stage.set_world_time_scale, 1.0, 0.0, 1.1).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	await tw_freeze.finished
	if is_aborted:
		return

	var tw_walk := create_tween()
	tw_walk.tween_method(_stage.set_rein_walk_progress, 0.0, 1.0, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw_walk.finished
	if is_aborted:
		return

	# Cahaya memenuhi layar -> Hitam -> Narasi Penutup
	_stage.set_mode(PrologCinematicStage.VisualMode.WHITE_OUT)
	sfx("portal", 1.0, 0.0, 1.1)
	await wait(0.75)
	await fade_out(1.1, Color.BLACK)
	_stage.set_mode(PrologCinematicStage.VisualMode.BLACK)
	await fade_in(0.2)
	if is_aborted:
		return

	await dialog([
		{"name": "Narator", "text": "Manusia telah mengubah anugerah sang pencipta menjadi kutukan bagi sesamanya."},
		{"name": "Narator", "text": "Dan ketika sejarah kembali berulang..."},
		{"name": "Narator", "text": "Seorang pemenang dari masa lalu akan kembali."},
		{"name": "Narator", "text": "Untuk memulai Battle of Rings sekali lagi."},
	], true)
	if is_aborted:
		return

	# Title Card: WIZARD AND RING — The Battle Has Only Just Begun.
	_stage.stop_all_cinematic_loops(2.5)
	_stage.set_mode(PrologCinematicStage.VisualMode.TITLE_CARD)
	_stage.play_cinematic_sfx("bass_boom", -4.0, 0.75)
	await _stage.animate_title_card()
	await wait(2.2)
	await fade_out(1.0, Color.BLACK)

	# Simpan hasil akhir prolog ke StoryManager state
	apply_outcome({
		"flags": {
			"prolog_completed": true,
			"mecha_ring_forged": true,
			"rein_arrived_future": true,
		},
		"world_state": {
			"era": "modern_battle_of_rings",
			"first_victor": "Rein",
		},
	})
