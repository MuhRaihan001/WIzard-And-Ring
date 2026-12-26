# Wizard And Ring (`no.1-magician`) — API Reference

Panduan singkat & praktis untuk menggunakan semua sistem, *autoload*, *base class*, *collision layer*, dan *z-index* di project ini. Semua method publik juga sudah dilengkapi doc-comment `##` agar langsung muncul di **Godot Script Editor (`F1` / Ctrl+Click)**.

---

## 1. Standar Collision Layer & Mask (`project.godot`)

| Layer | Bit | Nama | Dipakai Oleh |
| :---: | :---: | :--- | :--- |
| **1** | `1` (`1 << 0`) | `World` | TileMap (`WaterAndCliffs`, `Structures`), `MapBounds` |
| **2** | `2` (`1 << 1`) | `Player` | `Han`, `Reinhard`, semua `BaseForm` |
| **3** | `4` (`1 << 2`) | `NPC` | `BaseNpc` & turunannya |
| **4** | `8` (`1 << 3`) | `Hitbox` | `HitBox` (`Area2D` serangan/skill) |

**Aturan Mask Default:**
- **Player / Form:** `layer = 2`, `mask = 1 | 4` (`5` → tabrak World & NPC, tidak saling tabrak antar-karakter playable).
- **NPC:** `layer = 4`, `mask = 1 | 2` (`3` → tabrak World & Player).
- **NPC Interaction `Area2D`:** `layer = 0`, `mask = 2` (hanya mendeteksi Player).
- **HitBox:** `layer = 8`, `mask = 2 | 4` (`6` → mendeteksi Player & NPC, otomatis abaikan `owner_node`).

---

## 2. Standar Z-Index & Y-Sort

| Layer / Node | `z_index` | `y_sort_enabled` | Keterangan |
| :--- | :---: | :---: | :--- |
| `MainMap/Ground` | `-3` | `false` | Rumput, jalan, ladang |
| `MainMap/WaterAndCliffs` | `-2` | `false` | Kolam air, tebing, gua, tangga |
| `MainMap/GroundDecor` | `-1` | `false` | Bunga, batu pijakan, alang-alang, jamur |
| `MainMap/Structures` & Entities (`Player`, `Rein`, `NPC`, `Forms`) | `0` | `true` | Rumah, lumbung, pagar, batang pohon, & karakter saling Y-Sort |
| After-Image (`YellowForm`) | `-1` | `false` | Selalu di belakang karakter |
| `MainMap/Canopy` | `2` | `false` | Tajuk pohon & puncak atap (karakter lewat di belakangnya) |

---

## 3. Autoload: `Camera` (`scripts/src/system/camera.gd`)

Kontrol kamera global. Semua animasi bersifat **awaitable** dan otomatis menghentikan tween sebelumnya agar tidak bentrok.

```gdscript
# Registrasi & batas map
Camera.set_camera($Camera2D)
Camera.set_limits(left, top, right, bottom)
Camera.set_limits_from_rect(Rect2i(-13, 4, 72 * 16, 46 * 16))

# Gerak & zoom (bisa di-await)
await Camera.move_camera(Vector2(100, 0), true, 0.5)
await Camera.set_zoom(Vector2(2.0, 2.0), true, 0.3)
await Camera.move_camera_with_zoom(Vector2.ZERO, Vector2(1.5, 1.5), true, 0.4)
await Camera.return_camera_to_normal_state(true, 0.4)

# Efek sinematik
await Camera.shake_camera(12.0, 0.3)
await Camera.showcase_zoom(Vector2(2.5, 2.5), 0.4, 0.6)
```

---

## 4. Autoload: `TextBox` (`scripts/src/system/dialog.gd`)

Menampilkan dialog 1 baris maupun percakapan panjang dengan gambar/cutscene.

```gdscript
# 1 baris cepat
TextBox.say("Han", "Ayo kita periksa gua di utara!")

# Multi-baris + gambar opsional
TextBox.start_dialog([
    {"name": "Villager", "text": "Halo petualang!"},
    {"name": "Venuz", "text": "Menyerahlah!", "image": "res://cutscenes/prolog/han.png"},
], true) # true = tampilkan tombol Skip

# Cek status & tutup paksa
if TextBox.is_open():
    TextBox.close()
```

**Signals:** `TextBox.textbox_start`, `TextBox.textbox_end`

---

## 5. `BaseCharacter` (`scripts/src/base/BaseChar.gd`)

Parent class untuk semua karakter playable (`Han`, `Reinhard`, dan `BaseForm`).

### Method & Properti Utama
| API | Kegunaan |
| :--- | :--- |
| `take_damage(amount)` / `heal(amount)` | Kurangi/tambah HP (emit `health_changed` & `died`) |
| `is_alive() -> bool` | Cek apakah `health > 0` |
| `set_bonus_damage(amount)` / `get_total_damage()` | Tambah bonus damage serangan |
| `give_damage()` | Emit `damage_trigger(get_total_damage())` |
| `get_facing_vector() -> Vector2` | Arah hadap karakter (`LEFT`, `RIGHT`, `UP`, `DOWN`) |
| `allow_transform(bool)` | Izinkan/larang transformasi |
| `await transform(form)` / `await transform_back()` | Transformasi dengan shake + showcase zoom |
| `set_character_active(bool)` | Aktif/nonaktifkan physics, visibility, & collision |

**Signals:** `damage_trigger(total_damage)`, `health_changed(current, max_hp)`, `died`

---

## 6. `BaseForm` (`scripts/src/base/BaseForm.gd`)

Parent class untuk semua form transformasi. Sudah otomatis menonaktifkan `_process` & `_physics_process` saat tidak aktif.

### Template Membuat Form Baru
```gdscript
extends BaseForm
class_name MyNewForm

func on_form_enter() -> void:
    # Dipanggil otomatis saat baru berubah ke form ini
    set_bonus_damage(5.0)

func on_form_exit() -> void:
    # Dipanggil otomatis sebelum kembali ke karakter asal (reset buff/timer di sini!)
    super.on_form_exit()

func handle_special_input() -> bool:
    if Input.is_action_just_pressed("skill_1"):
        TextBox.say(name, "Skill aktif!")
        return true
    return super.handle_special_input() # wajib dipanggil agar tombol "transform" tetap jalan
```

---

## 7. `BaseNpc` (`scripts/src/base/BaseNpc.gd`)

Parent class untuk NPC pasif/interaktif. Pastikan scene NPC memiliki child `Area2D` + `CollisionShape2D` untuk radius interaksi.

### Method & Properti Utama
| API | Kegunaan |
| :--- | :--- |
| `@export max_health`, `speed`, `attack_detection_radius`, `is_attackable` | Konfigurasi langsung dari Inspector |
| `take_damage(amount)` / `heal(amount)` / `is_alive()` | Manajemen HP NPC (otomatis stop physics & hide saat mati) |
| `move_to(goal: Vector2, threshold := 5.0) -> bool` | Gerakkan NPC ke koordinat target + animasi jalan |
| `face_target(target: Node2D)` | Hadapkan animasi idle ke target |

### Template Membuat NPC Baru
```gdscript
extends BaseNpc

func _can_interact() -> bool:
    return true

func _interact_with_player() -> void:
    super._interact_with_player()
    TextBox.start_dialog([
        {"name": "Penjaga", "text": "Hati-hati di dekat gua utara!"},
    ])
```

**Signals:** `npc_dead`, `health_changed(current, max_hp)`

---

## 8. `HitBox` (`scripts/src/system/hitbox.gd`)

Komponen `Area2D` untuk serangan melee/skill. Otomatis memanggil `take_damage(damage)` pada target yang tersentuh.

```gdscript
# Contoh pemakaian di dalam karakter atau form:
@onready var attack_hitbox: HitBox = $HitBox

func _start_attack() -> void:
    super._start_attack()
    attack_hitbox.enable_hitbox(0.25, get_total_damage()) # aktif 0.25 detik lalu mati otomatis
```

**Signal:** `hitbox_hit_something(target: Node2D)`

---

## 9. `ChangeCharacterController` & `SelectRingUI`

- **`ChangeCharacterController`** (`scripts/src/system/change_character.gd`):
  - `switch_to(next_char: BaseCharacter)` — Pindah karakter (otomatis `transform_back` dulu jika sedang berubah form).
  - `get_current_character() -> BaseCharacter`
  - `is_busy() -> bool`
  - **Signals:** `character_changed(new_player)`, `main_char(char)`
- **`SelectRingUI`** (`scripts/src/system/select_ring.gd`):
  - `open()`, `close()`, `toggle()`, `is_open()`
  - `set_ring_visible(ring_name: String, is_visible: bool)`
- **`HanCharacter`** (`scripts/src/han.gd`):
  - `set_ring_unlocked("RedRing", true)` / `has_ring("RedRing")`

---

## 10. `BaseEnemy` (`scripts/src/base/BaseEnemy.gd`)

Parent class untuk musuh dengan AI *patrol → chase → melee attack → hurt/knockback → death* serta *floating HP bar* otomatis.

```gdscript
# Contoh instance musuh (entity/enemy/slime.tscn)
# Semua parameter bisa langsung diubah lewat Inspector:
# - enemy_name, max_health, speed, attack_damage
# - detection_radius, leash_radius, attack_range, attack_cooldown
# - show_hp_bar_always (aktifkan untuk Mini-Boss / Boss)

enemy.take_damage(25.0, knockback_dir)
```

**Signals:** `enemy_died(enemy)`, `health_changed(current_health, max_hp)`

---

## 11. `MapPortal` & Transisi Map (`scripts/src/system/map_portal.gd`)

Untuk berpindah antar-map tanpa mereset status pemain, pasang node `Area2D` dengan script `MapPortal` + `CollisionShape2D`, lalu isi di Inspector:
- `target_map_path` (contoh: `"res://scene/maps/wilderness_map.tscn"`)
- `spawn_position` (posisi muncul pemain di map tujuan)
- `map_limits` (`Rect2i` batas kamera map tujuan)
- `location_title` (nama area yang muncul saat masuk map)

Atau panggil langsung lewat skrip dari mana saja:
```gdscript
get_tree().current_scene.transition_to_map(
    "res://scene/maps/wilderness_map.tscn",
    Vector2(563, 100),
    Rect2i(-13, 4, 1152, 736),
    "Outer Forest"
)
```

---

## 12. Autoload: `CombatFX` (`scripts/src/system/combat_fx.gd`)

Sistem efek visual prosedural & *combat juice* tanpa aset eksternal tambahan.

```gdscript
# Hitstop & efek layar
await CombatFX.hitstop(0.05)
CombatFX.screen_flash(Color(1, 0.3, 0.1, 0.35), 0.2)
CombatFX.set_screen_tint(Color(0.05, 0.35, 0.55, 0.22), 0.25)

# Efek serangan & skill
CombatFX.spawn_slash(global_position, get_facing_vector(), get_theme_color(), 24.0)
CombatFX.spawn_hit_spark(pos, Color.YELLOW, 12, 120.0)
CombatFX.spawn_shockwave(pos, 70.0, Color.CYAN, 0.4, 4.0)
CombatFX.spawn_lightning(from_pos, to_pos, Color.YELLOW, 0.2)
CombatFX.spawn_transform_burst(pos, form.get_theme_color())
CombatFX.spawn_damage_number(pos, 32, Color.GOLD, true, "CRIT ")
```

### Ringkasan Skill Semua Form (`Z` / `X` / `C` / `V`)
| Form | `Z` (Skill 1) | `X` (Skill 2) | `C` (Skill 3) | `V` (Ultimate) |
| :--- | :--- | :--- | :--- | :--- |
| **Ruby** (`RedForm`) | *Rage Mode* | *Fireball Volley* (3 bola api) | *Flame Spin* (putaran api AoE) | *Crimson Meteor* (hujan 5 meteor) |
| **Sapphire** (`BlueForm`) | *Clock Up* | *Chrono Shards* (3 es tembus) | *Time Pulse* (gelombang waktu) | *Absolute Zero* (8 laser es + ledakan) |
| **Topaz** (`YellowForm`) | *Lightning Dash* | *Thunder Bolt* (petir berantai) | *Volt Surge* (8 petir radial) | *Thunder God Storm* (badai 6 petir langit) |
| **Onyx** (`BlackForm`) | *Shadow Nova* | *Void Orbs* (3 bola bayangan) | *Phantom Blink* (teleport + tebas) | *Eclipse Singularity* (tarik + ledakan gelap) |
| **Rose** (`PinkForm`) | *Blossom Storm* | *Petal Cutter* (4 kelopak tajam) | *Sanctuary* (kebal 2s + heal) | *Sakura Tempest* (badai kelopak + heal +35) |
| **Mecha** (`MechaForm`) | *Overdrive Slam* | *Plasma Rockets* (2 misil) | *Aegis Thruster* (boost + kebal) | *Hyper Plasma Cannon* (laser raksasa) |

---

## 13. `HealthHUD` (`UI/health_hud.tscn` · `scripts/src/system/health_hud.gd`)

HUD bar HP otomatis di pojok kiri atas layar:
- Otomatis menyinkronkan HP saat ganti karakter, berubah form, terkena damage, atau menerima heal (HP form selalu terhubung ke HP karakter utama).
- Menampilkan nama karakter/form + strip warna tema, *damage-trail* kuning tertunda, angka `HP / MaxHP`, serta efek kedip merah saat HP ≤ 25%.
- Method publik: `set_character(character: BaseCharacter)`, `refresh()`.
