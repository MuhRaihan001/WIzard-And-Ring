# Wizard And Ring (`no.1-magician`) — API Reference & Ready-to-Use Templates

Panduan lengkap semua **Autoload**, **Base Class**, **Sistem Combat/Ekonomi/Sosial**, **Kontrol**, dan **Template GDScript siap copy-paste** untuk project **Wizard And Ring** (Godot 4.5.1).

---

## 0. Daftar Kontrol & Input Actions (`project.godot`)

| Input Action / Key | Tombol Default | Fungsi |
| :--- | :---: | :--- |
| `ui_up/down/left/right` | `W A S D` / Arrow | Gerak 4 arah |
| `run` | `Shift` | Lari |
| `attack` | `Klik Kanan` | Serangan melee 3-hit combo |
| `dodge` | `Q` | Dodge pendek + i-frames (`18 ST`) |
| `dash` | `E` | Burst Dash elemental menembus musuh (`16 ST`) |
| `parry` | `R` | Parry stance (`10 ST`) — balas stagger / pantul proyektil + pulih `30 ST` |
| `skill_1` / `skill_2` / `skill_3` / `ultimate` / `skill_5` | `Z` / `X` / `C` / `V` / `B` | Skill form (`B` khusus slot ke-5 Mecha Form) |
| `transform` | `Shift + F` | Berubah / kembali ke wujud manusia |
| `change_char` | `Tab` | Buka menu ganti karakter (Han ↔ Reinhard lintas map) |
| Inventory / Save / Raid / Mute | `I` / `F5` / `F8` / `M` | Buka tas / Quick Save / Trigger Raid Desa / Mute BGM |

---

## 1. Standar Collision Layer & Mask

| Layer | Bit | Nama | Dipakai Oleh |
| :---: | :---: | :--- | :--- |
| **1** | `1` (`1 << 0`) | `World` | TileMap (`WaterAndCliffs`, `Structures`), `MapBounds` |
| **2** | `2` (`1 << 1`) | `Player` | `Han`, `Reinhard`, semua `BaseForm` |
| **3** | `4` (`1 << 2`) | `NPC` | `BaseNpc`, `VillageNpc`, `BaseEnemy`, `BossEnemy` |
| **4** | `8` (`1 << 3`) | `Hitbox` | `HitBox` (`Area2D` serangan/skill) |

### Template Setup Collision
```gdscript
# Player / Form
collision_layer = 1 << 1
collision_mask = (1 << 0) | (1 << 2)

# Enemy / Boss
collision_layer = 1 << 2
collision_mask = (1 << 0) | (1 << 1) | (1 << 2)

# Area2D Pendeteksi Player (Portal / Interaksi NPC)
collision_layer = 0
collision_mask = 1 << 1
```

---

## 2. Autoload: `Camera` (`scripts/src/system/camera.gd`)

Kontrol kamera global. Semua animasi bersifat **awaitable**.

### Template Siap Pakai
```gdscript
# Set batas kamera sesuai ukuran map
Camera.set_limits_from_rect(Rect2i(-13, 4, 92 * 16, 60 * 16))

# Efek getar & zoom sinematik
await Camera.shake_camera(10.0, 0.25)
await Camera.set_zoom(Camera.default_zoom * 1.25, true, 0.2)
await Camera.showcase_zoom(Vector2(2.5, 2.5), 0.4, 0.6)
await Camera.return_camera_to_normal_state(true, 0.3)
```

---

## 3. Autoload: `TextBox` (`scripts/src/system/dialog.gd`)

Dialog 1 baris, multi-baris dengan cutscene, hingga dialog pilihan interaktif.

### Template Siap Pakai
```gdscript
# 1) Dialog cepat 1 baris
TextBox.say("Han", "Ayo kita periksa reruntuhan selatan!")

# 2) Dialog multi-baris + gambar opsional
TextBox.start_dialog([
    {"name": "Elder Marcus", "text": "Selamat datang di Magician's Village."},
    {"name": "Han", "text": "Terima kasih, tetua!", "image": "res://cutscenes/prolog/han.png"},
], true) # true = tampilkan tombol Skip

# 3) Dialog interaktif dengan pilihan (tombol 1-4)
TextBox.start_choice_dialog("Bram", "Mau bantu panen gandum hari ini?", [
    {"label": "Tentu, ayo!", "callback": func(): NpcRelation.change_score("Bram", 10, true, "Membantu panen")},
    {"label": "Maaf, sedang sibuk.", "callback": func(): TextBox.say("Bram", "Tidak apa-apa, lain kali ya.")},
])
```

**Signals:** `TextBox.textbox_start`, `TextBox.textbox_end`

---

## 4. Autoload: `SFX` (`scripts/src/system/sfx_manager.gd`)

Pemutar sound effect stereo prosedural dengan pitch jitter & pool audio player.

### Template Siap Pakai
```gdscript
# Format: SFX.play(sfx_name, volume_db, pitch_jitter, base_pitch)
SFX.play("slash", 0.0, 0.04, 1.0)
SFX.play("slash_heavy", 2.0, 0.03)
SFX.play("hit", 0.5, 0.06)
SFX.play("hit_heavy", 1.5, 0.04)
SFX.play("crit", 1.5, 0.03)
SFX.play("stagger", 2.0, 0.02)
SFX.play("dodge", -1.0, 0.06)
SFX.play("transform", 2.5, 0.0)
SFX.play("portal", -1.0, 0.03)

# SFX Elemental Form:
# ruby_rage, ruby_fire, ruby_meteor
# clock_up, clock_over, sapphire_shards, sapphire_time_pulse, sapphire_zero
# topaz_dash, topaz_thunder, topaz_storm
# onyx_shadow, onyx_blink, onyx_eclipse
# rose_blossom, rose_sanctuary, rose_tempest
# mecha_slam, mecha_rockets, mecha_cannon
```

---

## 5. Autoload: `BGM` (`scripts/src/system/bgm_manager.gd`)

Manajemen musik latar otomatis (crossfade *Village Lo-Fi* ↔ *Dark Battle*, ducking saat Ultimate/Transform, dan toggle mute `M`).

### Template Siap Pakai
```gdscript
# Turunkan volume BGM sementara saat momen epik (Ultimate / Transform)
BGM.duck(-6.5, 1.1)

# Toggle mute secara programatik
BGM.toggle_mute()
```

---

## 6. Autoload: `CombatFX` (`scripts/src/system/combat_fx.gd`)

Semua VFX prosedural, proyektil, laser beam, meteor, telegraph ring, hitstop, combo counter, dan Boss HP bar.

### Template Siap Pakai
```gdscript
# Hitstop (aman dengan Clock Up time_scale!) & Screen Flash
CombatFX.hitstop(0.06)
CombatFX.screen_flash(Color(0.3, 0.9, 1.0, 0.35), 0.25)
CombatFX.set_screen_tint(Color(0.05, 0.35, 0.55, 0.22), 0.25) # alpha 0 untuk reset

# Efek visual instan
CombatFX.spawn_slash(global_position, get_facing_vector(), get_theme_color(), 26.0)
CombatFX.spawn_hit_spark(global_position, Color.GOLD, 14, 125.0)
CombatFX.spawn_shockwave(global_position, 80.0, Color.CYAN, 0.4, 4.0)
CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 44.0, Color.MAGENTA, 0.7)
CombatFX.spawn_lightning(from_pos, to_pos, Color.YELLOW, 0.25)
CombatFX.spawn_damage_number(global_position, 45, Color.GOLD, true, "CRIT ")
CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "PARRY!", Color.GOLD)

# Serangan proyektil / beam / meteor player (otomatis abaikan Ally!)
CombatFX.spawn_projectile(global_position, dir, 250.0, Color.ORANGE, 18.0, 5.0, false, 1.0)
CombatFX.spawn_beam(global_position, dir, 210.0, Color.PURPLE, 20.0, 0.45)
CombatFX.spawn_meteor_strike(target_pos, Color.ORANGE_RED, 46.0, 32.0)

# Serangan musuh / boss (otomatis bisa di-Parry & dipantulkan player!)
CombatFX.spawn_telegraph_ring(global_position, 72.0, Color(1.0, 0.2, 0.25), 0.55)
CombatFX.spawn_enemy_projectile(global_position, dir, 165.0, Color.MAGENTA, 14.0, 5.0, 2.2)

# Boss HUD & Ultimate Cut-In
CombatFX.show_boss_bar("Lord Venuz", hp, max_hp)
CombatFX.update_boss_bar(hp, max_hp, is_enraged)
CombatFX.hide_boss_bar()
CombatFX.spawn_ultimate_cutin("Onyx", "SHADOW EXPLOSION", Color(0.62, 0.25, 1.0))
```

---

## 7. `BaseCharacter` (`scripts/src/base/BaseChar.gd`)

Parent class untuk `Han`, `Reinhard`, dan semua `BaseForm`. Sudah mencakup:
- **3-hit Melee Combo**, **Dodge (`Q`)**, **Burst Dash (`E`)**, **Parry (`R`)**
- **Stamina System** + regen otomatis
- **Health Regeneration** (`4.0 HP/s` setelah `4.5s` tidak terkena damage/recoil)
- **Damage/Heal/Invulnerability/Revive** + Transformasi

### Template Membuat Karakter Playable Baru
```gdscript
extends BaseCharacter
class_name MyPlayableChar

func _character_ready() -> void:
    allow_transform(true)

func can_attack() -> bool:
    return true

func get_theme_color() -> Color:
    return Color(0.4, 0.9, 1.0)

func handle_special_input() -> bool:
    if Input.is_action_just_pressed("transform") and can_transform:
        # Panggil transform ke form tujuan
        return true
    return false
```

### Method Penting `BaseCharacter`
```gdscript
# Damage (dengan dukungan Parry otomatis!)
player.take_damage_from(15.0, attacker_node)
player.take_damage(15.0)
player.heal(25.0)
player.grant_invulnerability(1.2)
player.reset_health_regen_delay()

# Stamina
if player.has_stamina(20.0):
    player.consume_stamina(20.0)
player.add_stamina(30.0)

# Cari musuh hostile sekitar (otomatis abaikan Ally/Shadow Summon!)
var foes: Array[BaseEnemy] = player.get_nearby_enemies(110.0)
```

---

## 8. `BaseForm` (`scripts/src/base/BaseForm.gd`)

Parent class semua form transformasi. Mendukung hingga **5 slot skill (`Z, X, C, V, B`)**, cooldown real-time, stamina cost per slot, warna aksen HUD per slot, Form Break (`30% HP` kembali ke manusia jika kena lethal hit), dan animasi `transform_in` / `activate` / `skill_2` / `skill_3` / `ultimate`.

### Template Membuat Form Transformasi Baru
```gdscript
extends BaseForm
class_name EmeraldForm

func get_theme_color() -> Color:
    return Color(0.2, 0.92, 0.55)

func get_element_type() -> String:
    return "bloom" # "fire" | "ice" | "lightning" | "shadow" | "bloom" | "heavy"

func get_skill_names() -> Dictionary:
    return {
        "skill_1": "Gale",
        "skill_2": "Blades",
        "skill_3": "Cyclone",
        "ultimate": "Tempest",
        # Opsional tambah "skill_5": "Extra" untuk tombol B!
    }

func get_skill_stamina_cost(slot: String) -> float:
    match slot:
        "skill_1": return 15.0
        "skill_2": return 20.0
        "skill_3": return 25.0
        "ultimate": return 40.0
        _: return super.get_skill_stamina_cost(slot)

func _use_skill_1() -> bool:
    if not is_skill_ready("skill_1") or not try_consume_skill_stamina("skill_1"):
        return false
    start_cooldown("skill_1", 2.0)
    play_skill_activation("GALE BURST", 8.0, "activate", "rose_blossom")
    CombatFX.spawn_shockwave(global_position, 72.0, get_theme_color(), 0.35, 4.0)
    deal_aoe_damage(72.0, 26.0, get_theme_color())
    return true

func _use_ultimate() -> bool:
    if not is_skill_ready("ultimate") or not try_consume_skill_stamina("ultimate"):
        return false
    start_cooldown("ultimate", 9.0)
    _cast_ult()
    return true

func _cast_ult() -> void:
    await play_ultimate_activation("EMERALD TEMPEST", "rose_tempest")
    deal_aoe_damage(130.0, 65.0, get_theme_color(), true)
```

### Ringkasan Skill Semua Form Saat Ini
| Form | `Z` (Skill 1) | `X` (Skill 2) | `C` (Skill 3) | `V` (Ultimate) | `B` (Skill 5) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Ruby** (`RedForm`) | *Rage Mode* (Low HP = makin sakit, hingga `+48` dmg & `2×` skill) | *Fireball Volley* | *Flame Spin* | *Crimson Meteor* | — |
| **Sapphire** (`BlueForm`) | *Clock Up* (dunia `0.05×`, player mulus `1×` 60 FPS) | *Chrono Shards* (Clock Up) | *Time Pulse* (Clock Up) | *Absolute Zero* (Clock Up) | — |
| **Topaz** (`YellowForm`) | *Lightning Dash* | *Thunder Bolt* | *Volt Surge* | *Thunder God Storm* | — |
| **Onyx** (`BlackForm`) | *Shadow Dominate* (jadikan monster ally, kecuali Boss) | *Shadow Summon* (`ARISE!` spawn monster shadow) | *Shadow Beam* | *Shadow Explosion* | — |
| **Rose** (`PinkForm`) | *Blossom Storm* (+25 Heal) | *Petal Cutter* | *Sanctuary* | *Sakura Tempest* | — |
| **Mecha** (`MechaForm`) | *Mimic: Rage* (`-20% HP`) | *Mimic: Clock Up* (`-20% HP`) | *Mimic: Dash* (`-20% HP`) | *Mimic: Nova* (`-20% HP`) | *Mimic: Blossom* (`-20% HP`) |

### Elemental Combo Synergies (Otomatis di `BaseEnemy.take_damage`)
| Status Awal | Serangan Pemicu | Reaksi | Efek |
| :--- | :--- | :--- | :--- |
| **Frozen** (`ice`) | `shadow` / `heavy` | **SHATTER!** | `2.0×` Damage + `35` bonus Poise dmg |
| **Wet** (`ice` / `bloom`) | `lightning` | **ELECTROCUTE!** | `1.75×` Damage + `18` bonus Poise dmg |
| **Frozen** (`ice`) | `fire` | **MELT!** | `1.65×` Damage |
| **Burning** (`fire`) | `lightning` | **OVERLOAD!** | `1.55×` Damage + ledakan + `22` Poise dmg |
| **Wet** (`ice` / `bloom`) | `bloom` | **BLOOM!** | `1.5×` Damage + Heal `+10 HP` ke player |

---

## 9. `BaseEnemy` & `BossEnemy` (`scripts/src/base/BaseEnemy.gd`, `BossEnemy.gd`)

Sistem musuh dengan Poise/Stagger (`1.65×` damage saat stagger), respawn cooldown persisten antar-reload map, sistem **Temporary Ally / Shadow Summon**, dan AI Boss (anti-stuck, strafe, anti-spam armor, Shadow Dodge + Counter-Slash).

### Template Membuat Musuh / Boss Baru
```gdscript
extends BaseEnemy
class_name GoblinShaman

func _ready() -> void:
    enemy_name = "Goblin Shaman"
    max_health = 70.0
    max_poise = 50.0
    speed = 62.0
    attack_damage = 11.0
    respawn_cooldown = 45.0
    super._ready()
```

### Template Mengubah Monster Jadi Ally / Shadow Summon
```gdscript
# Jadikan monster di sekitar sebagai temporary ally (14 detik, non-Boss)
if enemy.convert_to_ally(player, 14.0, false):
    print("Berhasil mendominasi ", enemy.enemy_name)

# Spawn Shadow Summon dari PackedScene monster (18 detik, texture shadow)
var summon := load("res://entity/enemy/goblin.tscn").instantiate() as BaseEnemy
get_tree().current_scene.get_node("Map").add_child(summon)
summon.global_position = player.global_position + Vector2(24, 0)
summon.convert_to_ally(player, 18.0, true)
```

---

## 10. `MainScene`, `MapPortal`, & `ChangeCharacterController`

Mendukung transisi map dengan screen fade sekaligus **memori posisi & map terpisah** untuk Han dan Reinhard.

### Template Pindah Map & Ganti Karakter
```gdscript
# 1) Pindah map lewat skrip
var main_scene := get_tree().current_scene
main_scene.transition_to_map(
    "res://scene/maps/suncrest_village.tscn",
    Vector2(110, 444),
    Rect2i(-13, 4, 1472, 960),
    "Suncrest Town"
)

# 2) Ganti karakter (otomatis pindah ke map tempat Han/Rein berada!)
var switcher: ChangeCharacterController = main_scene.get_node("change_character")
switcher.switch_to(main_scene.rein_char)

# 3) Simpan / baca lokasi terakhir karakter
main_scene.save_character_location(main_scene.han_char)
var loc: Dictionary = main_scene.get_character_location(main_scene.rein_char)
# loc = { "map_path", "position", "map_limits", "location_title" }
```

---

## 11. Autoload Ekonomi, Inventori, Toko, Sosial & Raid

### `PlayerInventory` (`scripts/src/system/player_inventory.gd`) & `ShopUI` (`shop_inventory_ui.gd`)
```gdscript
# Kelola Gold & Item
PlayerInventory.add_gold(50)
if PlayerInventory.spend_gold(30):
    PlayerInventory.add_item("bread", 2)

if PlayerInventory.has_item("potion", 1):
    PlayerInventory.use_item("potion", active_player)

# Buka menu toko NPC (harga otomatis dipengaruhi relasi NPC!) atau Inventori
ShopUI.open_shop("Milo", "Bakery", ["bread", "cake"])
ShopUI.open_inventory()
```

### `NpcRelation` (`scripts/src/system/npc_relation.gd`)
Relasi terpisah antara `Han` dan `Rein`, sistem hari game, memori kejadian, gosip antar-NPC, misi ekonomi, cooldown respawn musuh, dan Auto-Save JSON (`user://save_data.json`).
```gdscript
# Ubah & baca skor relasi untuk karakter aktif (Han atau Rein)
var score: int = NpcRelation.get_score("Bram")
NpcRelation.change_score("Bram", 10, true, "Menolong desa dari slime")

# Cek status & simpan/muat manual
NpcRelation.save_game(true)
NpcRelation.load_game()
```

### `VillageEconomy` (`scripts/src/system/village_economy.gd`) & `VillageRaid` (`village_raid.gd`)
```gdscript
# Cek & ubah stok sumber daya desa
var stock: int = VillageEconomy.get_stock("bread")
VillageEconomy.add_stock("wheat", 3)
VillageEconomy.consume_stock("wheat", 1)

# Picu event serangan monster ke desa secara manual (atau tekan F8)
VillageRaid.trigger_raid()
```

---

## 12. `BaseNpc`, `VillageNpc`, `HitBox`, & `HealthHUD`

### Template NPC Interaktif Sederhana (`BaseNpc`)
```gdscript
extends BaseNpc

func _can_interact() -> bool:
    return true

func _interact_with_player() -> void:
    super._interact_with_player()
    TextBox.say("Penjaga", "Hati-hati, monster makin agresif di hutan selatan!")
```

### Template `HitBox` (`scripts/src/system/hitbox.gd`)
```gdscript
@onready var attack_hitbox: HitBox = $HitBox

func _start_attack() -> void:
    super._start_attack()
    attack_hitbox.enable_hitbox(0.25, get_total_damage())
```

### Template `HealthHUD` (`scripts/src/system/health_hud.gd`)
```gdscript
# Re-bind HUD ke karakter / form aktif atau refresh bar HP & Stamina
health_hud.set_character(active_character)
health_hud.refresh()
```

---

## 13. Story Mode API: `StoryMode` & `StoryManager` (`StoryMode.gd`, `story_manager.gd`)

Sistem cerita modular **1 Story = 1 Script** berbasis coroutine (`await`). Semua script `.gd` di dalam `res://scripts/src/stories/` (kecuali yang diawali `_`) otomatis terdaftar saat game mulai, dan progres (`completed` + `flags`) otomatis ikut tersimpan di `user://save_data.json`.

### Template Membuat Story Baru (`res://scripts/src/stories/story_ch2_ruins.gd`)
```gdscript
extends StoryMode

func _init() -> void:
    story_id = "story_ch2_ruins"
    story_title = "Chapter 2: Reruntuhan Kuno"
    story_subtitle = "Misteri Cincin Pertama"
    required_stories = ["story_ch1_awakening"]
    required_flags = ["ch1_village_saved"]
    repeatable = false

func _play() -> void:
    await show_chapter_banner()
    await dialog([
        {"name": "Han", "text": "Jadi ini gerbang Reruntuhan Kuno..."},
        {"name": "Rein", "text": "Hati-hati, ada aura kuat di depan!"},
    ], true)

    var pilihan := await choose("Rein", "Kita maju lewat mana?", [
        "Gerbang Utama (Langsung bertarung)",
        "Jalur Samping (Hati-hati)",
    ])
    set_flag("ch2_route", pilihan)

    await go_to_map("res://scene/maps/ancient_ruins.tscn", Vector2(200, 220), Rect2i(), "Ancient Ruins")
    var boss := spawn_enemy("res://entity/enemy/boss_venuz.tscn", Vector2(320, 220))
    await wait_enemies_defeated([boss], "Kalahkan Void Archmage Venuz")

    give_gold(150)
    give_item("potion", 3)
    change_relation("Elder Marcus", 15, "Menaklukkan Reruntuhan Kuno")
    chain_story("story_ch3_finale")
```

### Memicu & Mengecek Story lewat `StoryManager`
```gdscript
# Jalankan berdasarkan story_id (otomatis dicari di res://scripts/src/stories/)
StoryManager.play("story_ch1_awakening")

# Atau langsung pakai path script
StoryManager.play("res://scripts/src/stories/story_ch1_awakening.gd")

# Paksa putar ulang meski sudah selesai (abaikan can_start)
StoryManager.play("story_ch1_awakening", true)

# Cek status & story flags
if StoryManager.is_completed("story_ch1_awakening"):
    print("Chapter 1 selesai!")
if StoryManager.has_flag("ch1_village_saved"):
    print("Desa sudah diselamatkan!")
StoryManager.set_flag("met_venuz", true)
```

### Daftar Helper Built-In di `StoryMode`
| Kategori | Method |
| :--- | :--- |
| **Dialog & UI** | `await say(speaker, text, image, skip)`, `await dialog(lines, skip)`, `await choose(speaker, prompt, options) -> int`, `await show_chapter_banner(title, subtitle, dur)`, `set_objective(text)`, `clear_objective()` |
| **Transisi & VFX** | `await wait(sec)`, `await fade_out(dur, color)`, `await fade_in(dur)`, `flash(color, dur)`, `tint(color, dur)`, `clear_tint(dur)` |
| **Kamera & Audio** | `await shake(intensity, dur)`, `await zoom(vec, dur)`, `await reset_camera(dur)`, `sfx(name, db, jitter, pitch)`, `duck_bgm(db, dur)` |
| **World & Combat** | `lock_player()`, `unlock_player()`, `await go_to_map(path, pos, limits, title)`, `switch_character("Han" / "Rein")`, `await move_node_to(node, pos, dur)`, `spawn_enemy(path, pos, name)`, `await wait_enemies_defeated(enemies, prefix)`, `await wait_player_reach(pos, radius, objective)` |
| **Kontrol NPC (Live)** | `find_npc(name)`, `await npc_walk_to(name, pos, spd, dist)`, `await npc_walk_to_player(name, dist)`, `await npc_walk_to_npc(a, b, dist)`, `npc_teleport(name, pos, facing)`, `npc_face(name, dir_or_target)`, `npc_follow_player(name, enable, dist)`, `npc_say_overhead(name, text, dur, col)`, `npc_set_visible(name, vis)`, `npc_release(name)`, `await wait_talk_to_npc(name, objective)` |
| **State NPC & Outcome** | `set_npc_state(name, state, cfg)`, `get_npc_state(name)`, `relocate_npc(name, pos, map, facing, lock_ai)`, `set_npc_dialog(name, lines)`, `set_npc_story_trigger(name, story_id)`, `hide_npc_permanently(name, state)`, `restore_npc(name)`, `set_world_state(k, v)`, `get_world_state(k, def)`, `apply_outcome(dict)` |
| **Progres & Reward** | `give_gold(n)`, `give_item(id, qty)`, `change_relation(npc, delta, memory)`, `set_flag(k, v)`, `get_flag(k, def)`, `has_flag(k)`, `is_story_completed(id)`, `chain_story(next_id)` |

### Contoh Mengatur NPC & Hasil Akhir Story -> State (`apply_outcome`)
```gdscript
# Gerakkan NPC pakai A* pathfinding saat cutscene / escort
await npc_walk_to("Elder Marcus", Vector2(420, 300), 60.0)
npc_follow_player("Lyra", true, 28.0) # Lyra ikut mengawal player
await wait_talk_to_npc("Bram", "Bicara dengan Bram di ladang")

# Simpan hasil akhir story ke state dunia & NPC (otomatis tersimpan di save_data.json!)
apply_outcome({
    "flags": {"ch1_village_saved": true},
    "world_state": {"village_status": "alert", "ruins_unlocked": true},
    "npc_states": {
        "Elder Marcus": {
            "state": "waiting_at_ruins",
            "map_path": "res://scene/maps/ancient_ruins.tscn", # Pindah map permanen
            "home_pos": Vector2(180, 240),
            "facing": "down",
            "lock_ai": true,
            "dialog_override": ["Kita sudah sampai di Reruntuhan, Han."],
            "trigger_story": "story_ch2_ruins", # Muncul tanda "!" emas di atas kepala NPC
        },
        "Bram": {"state": "hiding", "visible": false}, # Sembunyikan permanen
    },
    "relations": {"Elder Marcus": {"delta": 15, "memory": "Melindungi desa"}},
    "gold": 100,
    "items": {"potion": 2},
})
```

**Signals `StoryManager`:** `story_started(story_id)`, `story_completed(story_id)`, `story_aborted(story_id)`, `flag_changed(key, value)`, `objective_changed(text)`, `npc_state_changed(npc_name, state_name, config)`, `world_state_changed(key, value)`, `npc_interacted(npc_name, npc)`

### Daftar Story Bawaan (`res://scripts/src/stories/`)
- `story_prolog` (`story_prolog.gd` + `_prolog_stage.gd`) — Prolog sinematik 5 babak (*The Creator*, *The Gift Becomes a Curse*, *Battle of Rings*, *The First Victor*, *Beyond Time* + Title Card), diputar otomatis oleh `scene/prolog.tscn` atau manual via `StoryManager.play("story_prolog", true)`.
- `story_ch1_awakening` (`story_ch1_awakening.gd`) — Contoh Chapter 1 lengkap dengan gerakan NPC, pilihan bercabang, ambush monster, dan `apply_outcome(...)`.
