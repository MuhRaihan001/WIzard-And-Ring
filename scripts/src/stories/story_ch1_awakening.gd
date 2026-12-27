extends StoryMode
## Contoh Story Chapter 1 — 1 Story = 1 Script (`extends StoryMode`).
## Jalankan dari mana saja lewat: `StoryManager.play("story_ch1_awakening")`

func _init() -> void:
	story_id = "story_ch1_awakening"
	story_title = "Chapter 1: Kebangkitan Penyihir"
	story_subtitle = "Ancaman di Perbatasan Desa"
	repeatable = false
	lock_player_on_start = true


func _play() -> void:
	# 1) Banner judul chapter sinematik
	await show_chapter_banner()

	# 2) Arahkan Elder Marcus berjalan menghampiri player sambil memanggil
	npc_say_overhead("Elder Marcus", "Han! Tunggu sebentar!", 2.4, Color(1.0, 0.9, 0.45))
	await npc_walk_to_player("Elder Marcus", 30.0, 62.0)

	# 3) Dialog pembuka
	await dialog([
		{"name": "Elder Marcus", "text": "Han! Rasakan hawa dingin yang tak biasa di sekitar desa..."},
		{"name": "Han", "text": "Aura sihir gelap? Apa monster dari hutan selatan mendekat lagi?"},
	], true)

	# 4) Pilihan interaktif yang mempengaruhi flag & respons
	var choice := await choose("Elder Marcus", "Apakah kau siap menghadapi sergapan mereka sekarang?", [
		"Tentu! Aku akan melindungi desa ini.",
		"Beri aku waktu sebentar untuk bersiap... tapi aku ikut!",
	])

	if choice == 0:
		set_flag("ch1_brave_answer", true)
		change_relation("Elder Marcus", 8, "Berani melindungi desa tanpa ragu")
		await say("Elder Marcus", "Semangat sejati seorang penyihir! Bersiaplah!")
	else:
		set_flag("ch1_cautious_answer", true)
		await say("Elder Marcus", "Kehati-hatian itu bijak, Han. Tapi mereka sudah tiba!")

	# 5) Efek dramatis + spawn monster di dekat player
	duck_bgm(-5.0, 1.0)
	sfx("stagger", 1.0)
	flash(Color(0.35, 0.85, 1.0, 0.35), 0.25)
	await shake(9.0, 0.3)

	var player := get_player()
	var origin := player.global_position if is_instance_valid(player) else Vector2(554, 323)
	var ambush: Array[BaseEnemy] = []
	var wolf := spawn_enemy("res://entity/enemy/frost_wolf.tscn", origin + Vector2(96, -24))
	var goblin := spawn_enemy("res://entity/enemy/goblin.tscn", origin + Vector2(-96, 28))
	if wolf:
		ambush.append(wolf)
	if goblin:
		ambush.append(goblin)

	# 6) Fase pertarungan (otomatis unlock player + tampilkan tracker objektif)
	await wait_enemies_defeated(ambush, "Kalahkan monster penyerang")

	# 7) Penutup: Elder Marcus kembali menghampiri lalu hasil akhir story disimpan ke state!
	await wait(0.4)
	await npc_walk_to_player("Elder Marcus", 32.0, 56.0)
	await say("Elder Marcus", "Luar biasa, Han! Aku akan berjaga di gerbang desa sambil menunggumu siap ke Reruntuhan.")

	# Terapkan seluruh hasil akhir story ke state dunia, NPC, relasi, & reward sekaligus!
	apply_outcome({
		"flags": {"ch1_village_saved": true},
		"world_state": {"village_status": "alert", "ruins_unlocked": true},
		"npc_states": {
			"Elder Marcus": {
				"state": "guarding_gate",
				"home_pos": origin + Vector2(64, -40),
				"facing": "down",
				"lock_ai": true,
				"dialog_override": [
					"Terima kasih atas keberanianmu tadi, Han.",
					"Jika kau sudah siap menuju Reruntuhan Kuno, bicaralah padaku lagi!",
				],
				# Pasang tanda "!" emas di atas Elder Marcus untuk memicu Chapter 2 saat diajak bicara:
				"trigger_story": "story_ch2_ruins",
			},
		},
		"gold": 60,
		"items": {"potion": 2},
	})
