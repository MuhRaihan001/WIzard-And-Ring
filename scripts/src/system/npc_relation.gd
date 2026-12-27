extends Node
## Global NPC Relationship, Memory, Gossip, Economy Requests & Save/Load Manager (`NpcRelation`).
##
## Features:
## - Game Day clock with 1x/day positive chat gain cap per NPC
## - Personality-driven choices (no obvious color giveaways)
## - Persistent event memories referenced in future dialogs
## - Economy-triggered villager requests (e.g. Doran's mine golem clearing when ore is low)
## - Supply-chain gossip propagation to connected suppliers & customers
## - Automatic JSON Save/Load (`user://save_data.json`) + `F5` manual quick-save

enum Tier { HOSTILE, COLD, NEUTRAL, FRIENDLY, TRUSTED }

signal relation_changed(npc_id: String, new_score: int, delta: int, tier_name: String)
signal day_changed(new_day: int)
signal quest_updated(quest: Dictionary)

const MIN_SCORE: int = -100
const MAX_SCORE: int = 100
const DAY_LENGTH_SECONDS: float = 90.0
const SAVE_PATH: String = "user://save_data.json"

## Connected supply-chain gossip links (suppliers & customers share news!)
const GOSSIP_LINKS: Dictionary = {
	"Bram": ["Milo", "Sera"],
	"Milo": ["Bram", "Nora", "Elena"],
	"Sera": ["Nora", "Bram"],
	"Nora": ["Milo", "Sera", "Lyra"],
	"Lyra": ["Elder Marcus", "Aria", "Nora"],
	"Elder Marcus": ["Lyra", "Master Kael"],
	"Doran": ["Master Kael", "Captain Thorne"],
	"Master Kael": ["Doran", "Captain Thorne", "Elena"],
	"Aria": ["Lyra", "Captain Thorne", "Elena"],
	"Elena": ["Milo", "Master Kael", "Aria", "Vex"],
	"Captain Thorne": ["Master Kael", "Aria", "Doran"],
	"Vex": ["Elena", "Milo", "Nora"],
}

var current_day: int = 1
var _day_timer: float = 0.0
var active_player_id: String = "Han"  # "Han" or "Rein"

var _scores: Dictionary = {}          # "Han::Bram" / "Rein::Bram" -> int
var _memories: Dictionary = {}        # "Han::Bram" / "Rein::Bram" -> Array[String]
var _daily_gain_day: Dictionary = {}  # "Han::Bram" / "Rein::Bram" -> int
var _question_cursor: Dictionary = {} # "Han::Bram" / "Rein::Bram" -> int
var active_request: Dictionary = {}   # {npc_id, title, target_count, progress, reward_gold, reward_resource, reward_qty}
var enemy_respawn_at: Dictionary = {} # spawn_id -> unix timestamp (float) when enemy may respawn


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("load_game")


func _process(delta: float) -> void:
	if TextBox.is_active or ShopUI.is_open():
		return
	var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	_day_timer += rd
	if _day_timer >= DAY_LENGTH_SECONDS:
		_day_timer = 0.0
		current_day += 1
		day_changed.emit(current_day)
		save_game(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_F5:
			save_game(true)
			get_viewport().set_input_as_handled()


func resolve_player_id(character: BaseCharacter) -> String:
	if not is_instance_valid(character):
		return active_player_id
	var base_char: BaseCharacter = character
	if character is BaseForm and is_instance_valid(character.current_char):
		base_char = character.current_char
	if base_char is ReinhardCharacter or base_char.name == "Rein":
		return "Rein"
	return "Han"


func set_active_player(character: BaseCharacter) -> void:
	active_player_id = resolve_player_id(character)


func get_active_player_name() -> String:
	return "Reinhard" if active_player_id == "Rein" else "Han"


func _rel_key(npc_id: String, player_id: String = "") -> String:
	var pid := player_id if player_id != "" else active_player_id
	return "%s::%s" % [pid, npc_id]


func get_score(npc_id: String, player_id: String = "") -> int:
	return int(_scores.get(_rel_key(npc_id, player_id), 0))


func can_gain_chat_relation_today(npc_id: String, player_id: String = "") -> bool:
	return int(_daily_gain_day.get(_rel_key(npc_id, player_id), 0)) < current_day


## Changes relationship score for [param npc_id] with the currently active character (Han or Rein).
## Respects the 1x/day positive chat limit when [param from_chat] is true,
## propagates gossip to connected NPCs, and auto-saves.
func change_score(
	npc_id: String,
	delta: int,
	from_chat: bool = false,
	memory_text: String = "",
	allow_gossip: bool = true,
	player_id: String = ""
) -> int:
	var pid := player_id if player_id != "" else active_player_id
	var key := _rel_key(npc_id, pid)
	var applied_delta := delta
	if from_chat and applied_delta > 0:
		if not can_gain_chat_relation_today(npc_id, pid):
			applied_delta = 0
		else:
			_daily_gain_day[key] = current_day

	var old_score := get_score(npc_id, pid)
	var new_score := clampi(old_score + applied_delta, MIN_SCORE, MAX_SCORE)
	_scores[key] = new_score

	if memory_text != "":
		record_memory(npc_id, memory_text, pid)

	if applied_delta != 0:
		if allow_gossip:
			SFX.play("relation_up" if applied_delta > 0 else "relation_down", -1.5, 0.03)
		relation_changed.emit(npc_id, new_score, new_score - old_score, get_tier_label(new_score))
		if allow_gossip and absi(applied_delta) >= 8:
			_propagate_gossip(npc_id, applied_delta, pid)
		save_game(false)

	return new_score


func _propagate_gossip(source_npc: String, delta: int, pid: String) -> void:
	var neighbors: Array = GOSSIP_LINKS.get(source_npc, [])
	var ripple := int(round(float(delta) * 0.35))
	if ripple == 0:
		return
	for peer_name in neighbors:
		var peer := str(peer_name)
		var peer_key := _rel_key(peer, pid)
		var peer_old := get_score(peer, pid)
		var peer_new := clampi(peer_old + ripple, MIN_SCORE, MAX_SCORE)
		_scores[peer_key] = peer_new
		if ripple <= -4:
			record_memory(peer, "Kudengar dari %s sikapmu kurang menyenangkan." % source_npc, pid)
		elif ripple >= 4:
			record_memory(peer, "%s bercerita hal baik tentangmu." % source_npc, pid)
		relation_changed.emit(peer, peer_new, peer_new - peer_old, get_tier_label(peer_new))


func record_memory(npc_id: String, text: String, player_id: String = "") -> void:
	if text == "":
		return
	var key := _rel_key(npc_id, player_id)
	var arr: Array = _memories.get(key, [])
	if text in arr:
		arr.erase(text)
	arr.append(text)
	if arr.size() > 4:
		arr.pop_front()
	_memories[key] = arr


func get_latest_memory(npc_id: String, player_id: String = "") -> String:
	var arr: Array = _memories.get(_rel_key(npc_id, player_id), [])
	if arr.is_empty():
		return ""
	return str(arr[arr.size() - 1])


func get_tier(score: int) -> Tier:
	if score <= -50:
		return Tier.HOSTILE
	if score <= -15:
		return Tier.COLD
	if score < 20:
		return Tier.NEUTRAL
	if score < 55:
		return Tier.FRIENDLY
	return Tier.TRUSTED


func get_npc_tier(npc_id: String) -> Tier:
	return get_tier(get_score(npc_id))


func get_tier_label(score: int) -> String:
	match get_tier(score):
		Tier.HOSTILE:
			return "Bermusuhan"
		Tier.COLD:
			return "Dingin"
		Tier.NEUTRAL:
			return "Netral"
		Tier.FRIENDLY:
			return "Akrab"
		Tier.TRUSTED:
			return "Sahabat"
	return "Netral"


func get_badge_text(npc_id: String) -> String:
	var sc := get_score(npc_id)
	var sign_str := "+" if sc > 0 else ""
	return "[%s] %s (%s%d) · H%d" % [active_player_id, get_tier_label(sc), sign_str, sc, current_day]


func get_tier_color(score: int) -> Color:
	match get_tier(score):
		Tier.HOSTILE:
			return Color(0.95, 0.24, 0.24)
		Tier.COLD:
			return Color(0.95, 0.54, 0.24)
		Tier.NEUTRAL:
			return Color(0.82, 0.88, 0.96)
		Tier.FRIENDLY:
			return Color(0.4, 0.92, 0.56)
		Tier.TRUSTED:
			return Color(1.0, 0.84, 0.32)
	return Color.WHITE


func get_tier_greeting(npc_id: String, base_greeting: String) -> String:
	var mem := get_latest_memory(npc_id)
	var mem_suffix := (" (%s)" % mem) if mem != "" else ""
	match get_npc_tier(npc_id):
		Tier.HOSTILE:
			return "Kau lagi... Jangan dekat-dekat kalau cuma mau bikin rusuh!" + mem_suffix
		Tier.COLD:
			return "Oh, kau... Cepat bicara, aku sedang sibuk." + mem_suffix
		Tier.FRIENDLY:
			return "Hai, senang melihatmu lagi! " + base_greeting + mem_suffix
		Tier.TRUSTED:
			return "Sahabatku! Kehadiranmu selalu menenangkan desa ini. " + base_greeting + mem_suffix
		_:
			return base_greeting + mem_suffix


# ---------------------------------------------------------------------------
# Economy-Driven Villager Requests
# ---------------------------------------------------------------------------

## Checks if [param npc_id] currently needs help based on low [VillageEconomy] stock.
func get_available_economy_request(npc_id: String, role: String) -> Dictionary:
	if not active_request.is_empty():
		return {}
	match role:
		"mining":
			if VillageEconomy.get_stock("ore") <= 3:
				return {
					"npc_id": npc_id,
					"title": "Bersihkan Tambang (Kalahkan 2 Monster)",
					"prompt": "Stok bijih besi menipis dan golem mulai berkeliaran di luar! Mau bantu kalahkan 2 monster agar jalur tambang aman?",
					"target_count": 2,
					"progress": 0,
					"reward_gold": 65,
					"reward_resource": "ore",
					"reward_qty": 3,
				}
		"gather_herbs", "alchemy":
			if VillageEconomy.get_stock("herbs") <= 3 or VillageEconomy.get_stock("potion") <= 2:
				return {
					"npc_id": npc_id,
					"title": "Amankan Hutan Herbal (Kalahkan 2 Monster)",
					"prompt": "Slime dan goblin mengganggu tempat kami memetik herbal! Bisa bantu kalahkan 2 monster di luar desa?",
					"target_count": 2,
					"progress": 0,
					"reward_gold": 55,
					"reward_resource": "herbs",
					"reward_qty": 3,
				}
		"farming", "baking":
			if VillageEconomy.get_stock("wheat") <= 3 or VillageEconomy.get_stock("bread") <= 2:
				return {
					"npc_id": npc_id,
					"title": "Jaga Pasokan Panen (Kalahkan 2 Monster)",
					"prompt": "Stok gandum & roti desa mulai menipis karena gangguan monster luar! Mau bantu kalahkan 2 monster?",
					"target_count": 2,
					"progress": 0,
					"reward_gold": 55,
					"reward_resource": "wheat",
					"reward_qty": 3,
				}
	return {}


func accept_economy_request(req: Dictionary) -> void:
	active_request = req.duplicate(true)
	quest_updated.emit(active_request)
	save_game(false)


func notify_enemy_killed(_enemy_name: String) -> void:
	if active_request.is_empty():
		return
	var prog: int = int(active_request.get("progress", 0))
	var target_cnt: int = int(active_request.get("target_count", 2))
	if prog >= target_cnt:
		return
	prog += 1
	active_request["progress"] = prog
	quest_updated.emit(active_request)
	save_game(false)


func is_request_ready_to_turn_in(npc_id: String) -> bool:
	if active_request.is_empty():
		return false
	return str(active_request.get("npc_id", "")) == npc_id and int(active_request.get("progress", 0)) >= int(active_request.get("target_count", 2))


func complete_active_request() -> Dictionary:
	var req := active_request.duplicate(true)
	active_request = {}
	var reward_g: int = int(req.get("reward_gold", 50))
	var res_id: String = str(req.get("reward_resource", ""))
	var res_qty: int = int(req.get("reward_qty", 2))
	var giver: String = str(req.get("npc_id", ""))

	PlayerInventory.add_gold(reward_g)
	if res_id != "":
		VillageEconomy.add_resource(res_id, res_qty)
	change_score(giver, 18, false, "Kamu menolongku menyelesaikan masalah pasokan desa!")
	quest_updated.emit(active_request)
	save_game(false)
	return req


# ---------------------------------------------------------------------------
# Personality-Driven Interactive Prompts (No Green/Red Color Giveaways!)
# ---------------------------------------------------------------------------

func get_interactive_prompt(npc_id: String, role: String, is_approach: bool = false) -> Dictionary:
	var tier := get_npc_tier(npc_id)
	var pool := _get_prompt_pool(role, tier, is_approach)
	var key := _rel_key(npc_id)
	var idx := int(_question_cursor.get(key, 0)) % pool.size()
	_question_cursor[key] = idx + 1
	return pool[idx]


func _get_prompt_pool(role: String, tier: Tier, is_approach: bool) -> Array:
	if tier == Tier.HOSTILE:
		return [
			{
				"prompt": "Kenapa kau masih mengajakku bicara? Apa kau benar-benar ingin memperbaiki sikapmu?",
				"choices": [
					{
						"label": "Maaf, aku memang salah. Aku akan buktikan lewat tindakanku.",
						"tone": "neutral",
						"delta": 18,
						"memory": "Kamu tulus meminta maaf atas kesalahanmu.",
						"reply": "...Baiklah. Aku hargai kejujuranmu. Buktikan saja nanti.",
					},
					{
						"label": "Aku cuma lewat, tidak ada urusan pribadi.",
						"tone": "neutral",
						"delta": 2,
						"memory": "",
						"reply": "Bagus. Jangan buat masalah di sini.",
					},
					{
						"label": "Jangan terlalu sensitif, santai saja.",
						"tone": "neutral",
						"delta": -15,
						"memory": "Kamu kembali meremehkan perasaanku.",
						"reply": "Cih! Benar-benar tidak berubah. Pergi sana!",
					},
				],
			},
		]

	# Personality-specific prompts! Notice the best answer varies by NPC character!
	match role:
		"patrol_guard":
			# Captain Thorne: LOVES blunt honesty & tactical realism; DISLIKES empty flattery!
			return [
				{
					"prompt": "Laporan lapangan! Jujur saja padaku, seberapa berbahaya monster di luar gerbang sekarang?",
					"choices": [
						{
							"label": "Tenang Kapten, denganmu di sini semua monster pasti takut!",
							"tone": "neutral",
							"delta": -8,
							"memory": "Kamu cuma memberi sanjungan kosong saat patroli.",
							"reply": "Jangan menjilat! Sanjungan kosong bisa bikin prajurit lengah dan tewas.",
						},
						{
							"label": "Cukup berbahaya—mereka menyerang berpola, kita butuh disiplin dan persiapan.",
							"tone": "neutral",
							"delta": 15,
							"memory": "Kamu memberi laporan tempur yang jujur dan tajam.",
							"reply": "Nah! Itu baru jawaban jujur yang kubutuhkan. Aku menghargai keterusteranganmu.",
						},
						{
							"label": "Entahlah, aku tidak terlalu memperhatikan.",
							"tone": "neutral",
							"delta": -10,
							"memory": "Kamu tampak acuh terhadap keamanan desa.",
							"reply": "Hmph. Kewaspadaan itu kunci bertahan hidup, anak muda.",
						},
					],
				},
			]
		"merchant":
			# Elena: LOVES sharp bargaining & trade instincts; DISLIKES gullible answers!
			return [
				{
					"prompt": "Kalau kau menemukan kristal langka di hutan, berapa harga yang pantas kau tawarkan padaku?",
					"choices": [
						{
							"label": "Terserah kamu saja deh, aku terima harga berapa pun.",
							"tone": "neutral",
							"delta": -6,
							"memory": "Kamu terlalu mudah mengalah saat berdagang.",
							"reply": "Aduh, jangan polos begitu dong! Pedagang menghargai rekan yang paham nilai barang.",
						},
						{
							"label": "Kita lihat stok desa dulu—kalau langka, aku tawar 20% lebih tinggi lalu kita bagi untung.",
							"tone": "neutral",
							"delta": 15,
							"memory": "Kamu punya insting tawar-menawar yang tajam!",
							"reply": "Hahaha! Suka sekali caramu berpikir! Kapan-kapan kita berbisnis besar ya!",
						},
						{
							"label": "Pedagang cuma cari untung sendiri, mending kusimpan.",
							"tone": "neutral",
							"delta": -16,
							"memory": "Kamu menuduhku pedagang licik.",
							"reply": "Hei! Tanpa jaringan dagangku, kedua desa ini tidak bakal dapat pasokan!",
						},
					],
				},
			]
		"blacksmith", "mining":
			# Master Kael & Doran: respect grit, sweat & practical steel; dislike flowery talk
			return [
				{
					"prompt": "Besi dari tambang ini keras luar biasa. Menurutmu apa yang paling menentukan kualitas senjata?",
					"choices": [
						{
							"label": "Tentu saja bentuknya yang berkilau dan keren dilihat!",
							"tone": "neutral",
							"delta": -7,
							"memory": "Kamu cuma mementingkan tampilan senjata daripada kekuatannya.",
							"reply": "Heh, pedang hiasan bakal patah di ayunan pertama! Dasar anak kota.",
						},
						{
							"label": "Keringat penempa, keseimbangan bilah, dan ketahanan saat dipakai bertarung.",
							"tone": "neutral",
							"delta": 15,
							"memory": "Kamu paham beratnya kerja keras di bengkel dan tambang.",
							"reply": "Hahaha! Tepat sasaran! Senang bertemu petarung yang paham logam sejati!",
						},
						{
							"label": "Sihir jauh lebih penting, besi biasa tidak berguna.",
							"tone": "neutral",
							"delta": -16,
							"memory": "Kamu meremehkan hasil tempaan dan tambang kami.",
							"reply": "Cih! Coba saja bertarung saat manamu habis tanpa baja di tangan!",
						},
					],
				},
			]
		"study_magic", "alchemy":
			# Elder Marcus & Aria: respect curiosity, discipline & balance
			return [
				{
					"prompt": "Energi sihir di sekitar desa terasa bergejolak. Menurutmu bagaimana cara terbaik menguasainya?",
					"choices": [
						{
							"label": "Dengan mempelajari keseimbangan dan mengendalikannya untuk melindungi warga.",
							"tone": "neutral",
							"delta": 15,
							"memory": "Kamu punya pandangan bijak soal keseimbangan sihir.",
							"reply": "Sangat bijak. Pemahaman seperti itulah yang membedakan penyihir sejati.",
						},
						{
							"label": "Langsung dipakai bertarung saja, nanti juga terbiasa.",
							"tone": "neutral",
							"delta": 2,
							"memory": "",
							"reply": "Pengalaman lapangan penting, tapi jangan abaikan teorinya.",
						},
						{
							"label": "Paksakan kekuatan maksimal supaya tidak ada yang berani melawan!",
							"tone": "neutral",
							"delta": -16,
							"memory": "Kamu terobsesi pada kekuatan tanpa kendali.",
							"reply": "Berbahaya sekali... ambisi buta seperti itu pernah menghancurkan banyak penyihir.",
						},
					],
				},
			]
		"baking", "cooking":
			return [
				{
					"prompt": "Roti dan sup hari ini baru matang! Jujur, bagaimana menurutmu rasa hidangan kami?",
					"choices": [
						{
							"label": "Hangat dan pas bumbunya—benar-benar bikin tenaga pulih!",
							"tone": "neutral",
							"delta": 14,
							"memory": "Kamu memuji hasil masakanku dengan tulus.",
							"reply": "Aduh, senang sekali dengarnya! Mampir kapan saja ya!",
						},
						{
							"label": "Lumayan mengenyangkan untuk bekal jalan.",
							"tone": "neutral",
							"delta": 3,
							"memory": "",
							"reply": "Syukurlah kalau masih cocok buat bekalmu.",
						},
						{
							"label": "Agak hambar dan keras, kurang enak.",
							"tone": "neutral",
							"delta": -17,
							"memory": "Kamu pernah menghina roti dan masakanku.",
							"reply": "Ugh... sakit hati dengarnya. Aku bangun subuh demi memasak ini padahal.",
						},
					],
				},
			]
		_:
			return [
				{
					"prompt": "Hari ini pekerjaan desa lumayan padat. Bagaimana menurutmu suasana kedua desa kita?",
					"choices": [
						{
							"label": "Sangat hidup! Aku kagum melihat semua warga saling membantu.",
							"tone": "neutral",
							"delta": 14,
							"memory": "Kamu menghargai kerja sama warga desa.",
							"reply": "Haha, betul! Karena saling dukung, desa ini selalu hangat.",
						},
						{
							"label": "Cukup tenang untuk istirahat sebelum keluar desa.",
							"tone": "neutral",
							"delta": 3,
							"memory": "",
							"reply": "Betul, jangan lupa istirahat ya.",
						},
						{
							"label": "Lambat dan membosankan.",
							"tone": "neutral",
							"delta": -15,
							"memory": "Kamu menganggap kehidupan desa kami membosankan.",
							"reply": "Oh... begitu ya. Maaf kalau desa kami tidak sesuai seleramu.",
						},
					],
				},
			]


## Records that an enemy with [param spawn_id] died and cannot respawn until [param cooldown_seconds] pass.
func register_enemy_death(spawn_id: String, cooldown_seconds: float) -> void:
	if spawn_id == "" or cooldown_seconds <= 0.0:
		return
	enemy_respawn_at[spawn_id] = Time.get_unix_time_from_system() + cooldown_seconds
	save_game(false)


## Returns remaining seconds until [param spawn_id] may respawn (0.0 if ready to be alive).
func get_enemy_respawn_remaining(spawn_id: String) -> float:
	if spawn_id == "" or not enemy_respawn_at.has(spawn_id):
		return 0.0
	var rem := float(enemy_respawn_at[spawn_id]) - Time.get_unix_time_from_system()
	if rem <= 0.0:
		enemy_respawn_at.erase(spawn_id)
		return 0.0
	return rem


# ---------------------------------------------------------------------------
# Persistent JSON Save / Load (`user://save_data.json`)
# ---------------------------------------------------------------------------

func save_game(show_toast: bool = false) -> void:
	var payload := {
		"version": 1,
		"current_day": current_day,
		"scores": _scores,
		"memories": _memories,
		"daily_gain_day": _daily_gain_day,
		"active_request": active_request,
		"enemy_respawn_at": enemy_respawn_at,
		"gold": PlayerInventory.gold,
		"items": PlayerInventory.items,
		"equipped_weapon_bonus": PlayerInventory.equipped_weapon_bonus,
		"village_stock": VillageEconomy.stock,
		"story_progress": StoryManager.export_save_data() if is_instance_valid(StoryManager) else {},
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(payload, "\t"))
		file.close()
		if show_toast:
			var root := get_tree().current_scene
			if root:
				for ch in root.get_children():
					if ch is BaseCharacter and ch.visible:
						CombatFX.spawn_floating_title(ch.global_position + Vector2(0, -28), "Game Tersimpan! (F5)", Color(0.45, 0.95, 1.0))
						break


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return

	current_day = int(parsed.get("current_day", 1))
	if parsed.get("scores") is Dictionary:
		_scores = parsed["scores"]
	if parsed.get("memories") is Dictionary:
		_memories = parsed["memories"]
	if parsed.get("daily_gain_day") is Dictionary:
		_daily_gain_day = parsed["daily_gain_day"]
	if parsed.get("active_request") is Dictionary:
		active_request = parsed["active_request"]
	if parsed.get("enemy_respawn_at") is Dictionary:
		enemy_respawn_at = parsed["enemy_respawn_at"]

	if parsed.has("gold"):
		PlayerInventory.gold = int(parsed["gold"])
		PlayerInventory.gold_changed.emit(PlayerInventory.gold, 0)
	if parsed.get("items") is Dictionary:
		PlayerInventory.items = parsed["items"]
		PlayerInventory.inventory_changed.emit()
	if parsed.has("equipped_weapon_bonus"):
		PlayerInventory.equipped_weapon_bonus = float(parsed["equipped_weapon_bonus"])
	if parsed.get("village_stock") is Dictionary:
		for k in parsed["village_stock"]:
			VillageEconomy.stock[k] = int(parsed["village_stock"][k])
	if parsed.get("story_progress") is Dictionary and is_instance_valid(StoryManager):
		StoryManager.import_save_data(parsed["story_progress"])

	day_changed.emit(current_day)
	quest_updated.emit(active_request)
