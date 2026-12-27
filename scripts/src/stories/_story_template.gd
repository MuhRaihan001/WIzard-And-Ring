extends StoryMode
## Template cepat untuk membuat Story baru (`1 Story = 1 Script`).
##
## Cara pakai:
## 1. Duplikat file ini ke `res://scripts/src/stories/nama_story.gd` (TANPA awalan `_`).
## 2. Ubah `story_id`, `story_title`, `required_stories`, dan isi urutan adegan di `_play()`.
## 3. Jalankan dari NPC, trigger area, atau script lain dengan:
##      StoryManager.play("nama_story")

func _init() -> void:
	story_id = "nama_story"
	story_title = "Chapter X: Judul Story"
	story_subtitle = "Subjudul Opsional"
	required_stories = [] # Contoh: ["story_ch1_awakening"]
	required_flags = []   # Contoh: ["ch1_village_saved"]
	repeatable = false


func _play() -> void:
	await show_chapter_banner()

	await dialog([
		{"name": "Han", "text": "Tulis dialog adegan di sini..."},
	], true)

	# Contoh pindah map:
	# await go_to_map("res://scene/maps/ancient_ruins.tscn", Vector2(200, 200), Rect2i(), "Ancient Ruins")

	# Contoh spawn boss & tunggu kalah:
	# var boss := spawn_enemy("res://entity/enemy/boss_venuz.tscn", Vector2(260, 200))
	# await wait_enemies_defeated([boss], "Kalahkan Boss")

	# Contoh hadiah & flag:
	# give_gold(100)
	# set_flag("nama_flag", true)
	# chain_story("story_berikutnya")
