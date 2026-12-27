extends BaseForm
class_name BlackForm
## Onyx (Black Ring) — Shadow Monarch & Monster Summoner.
## Z: Shadow Dominate (turns nearby non-Boss monsters into temporary allies)
## X: Shadow Summon (spawns a Shadow-textured copy of a previously dominated monster)
## C: Shadow Beam (piercing dark energy beam)
## V: Shadow Explosion (colossal dark explosion)

const DOMINATE_RADIUS: float = 125.0
const DOMINATE_DURATION: float = 14.0
const SUMMON_DURATION: float = 18.0
const MAX_ACTIVE_SUMMONS: int = 3
const BEAM_LENGTH: float = 210.0
const BEAM_HALF_WIDTH: float = 20.0
const BEAM_DAMAGE: float = 38.0
const EXPLOSION_RADIUS: float = 148.0
const EXPLOSION_DAMAGE: float = 74.0

## Remembers every monster scene dominated via Z across form switches & maps!
static var captured_monster_scenes: Array[String] = []
static var _summon_cursor: int = 0
static var _active_summons: Array[BaseEnemy] = []


func get_theme_color() -> Color:
	return Color(0.62, 0.25, 1.0)


func get_element_type() -> String:
	return "shadow"


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Dominate",
		"skill_2": "Summon",
		"skill_3": "Beam",
		"ultimate": "Explosion",
	}


func get_skill_stamina_cost(slot: String) -> float:
	match slot:
		"skill_1":
			return 20.0
		"skill_2":
			return 25.0
		"skill_3":
			return 25.0
		"ultimate":
			return 40.0
		_:
			return super.get_skill_stamina_cost(slot)


func play_transform_activation() -> void:
	super.play_transform_activation()
	CombatFX.spawn_shockwave(global_position, 44.0, Color(0.12, 0.04, 0.2), 0.45, 4.0)
	for i in range(10):
		var offset := Vector2(randf_range(-20, 20), randf_range(-10, 10))
		CombatFX.spawn_aura_particle(global_position + offset, Color(0.55, 0.2, 0.95), 32.0, 3.5, 0.6)


# Z: Shadow Dominate — turns nearby non-Boss monsters into temporary allies and stores them for X Summon!
func _use_skill_1() -> bool:
	if not is_skill_ready("skill_1"):
		return false
	if not try_consume_skill_stamina("skill_1"):
		return false
	start_cooldown("skill_1", 3.5)

	play_skill_activation("SHADOW DOMINATE", 8.0, "activate", "onyx_shadow")
	CombatFX.screen_flash(Color(0.35, 0.08, 0.65, 0.32), 0.24)
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), DOMINATE_RADIUS * 0.65, Color(0.62, 0.22, 1.0), 0.65)
	CombatFX.spawn_shockwave(global_position, DOMINATE_RADIUS, Color(0.58, 0.18, 0.98), 0.44, 4.5)
	CombatFX.spawn_hit_spark(global_position, Color(0.75, 0.38, 1.0), 16, 130.0)
	Camera.shake_camera(8.0, 0.2)

	var dominated_count := 0
	for enemy in get_nearby_enemies(DOMINATE_RADIUS):
		if enemy is BossEnemy:
			# Bosses cannot be dominated, but still take shadow shockwave damage!
			CombatFX.spawn_floating_title(enemy.global_position + Vector2(0, -28), "IMMUNE!", Color(0.95, 0.3, 0.5))
			var kb := (enemy.global_position - global_position).normalized()
			enemy.take_damage(22.0, kb, get_theme_color(), false, "shadow", 20.0)
			continue

		var scene_path := enemy.scene_file_path
		if enemy.convert_to_ally(self, DOMINATE_DURATION, false):
			dominated_count += 1
			if scene_path != "" and scene_path not in captured_monster_scenes:
				captured_monster_scenes.append(scene_path)
			CombatFX.spawn_magic_circle(enemy.global_position + Vector2(0, 4), 22.0, Color(0.68, 0.25, 1.0), 0.55)
			CombatFX.spawn_floating_title(enemy.global_position + Vector2(0, -24), "ALLY!", Color(0.75, 0.38, 1.0))

	if dominated_count > 0:
		CombatFX.spawn_floating_title(global_position + Vector2(0, -34), "DOMINATED x%d!" % dominated_count, Color(0.82, 0.48, 1.0))
	return true


# X: Shadow Summon ("ARISE!") — spawns a Shadow-textured monster from previously dominated monsters!
func _use_skill_2() -> bool:
	if not is_skill_ready("skill_2"):
		return false
	if captured_monster_scenes.is_empty():
		_show_stamina_notice("DOMINATE MONSTER (Z) DULU!", get_theme_color())
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	start_cooldown("skill_2", 4.2)

	play_skill_activation("ARISE!", 7.0, "skill_2", "onyx_blink")
	_prune_dead_summons()

	# Enforce max active summons by dissolving the oldest one if full
	while _active_summons.size() >= MAX_ACTIVE_SUMMONS:
		var oldest := _active_summons.pop_front() as BaseEnemy
		if is_instance_valid(oldest):
			CombatFX.spawn_shockwave(oldest.global_position, 24.0, Color(0.45, 0.12, 0.85), 0.24, 2.0)
			oldest.queue_free()

	var scene_path := captured_monster_scenes[_summon_cursor % captured_monster_scenes.size()]
	_summon_cursor += 1
	var packed := load(scene_path) as PackedScene
	if not packed:
		return false

	var spawn_parent := get_tree().current_scene.get_node_or_null("Map")
	if not spawn_parent:
		spawn_parent = get_parent()

	var facing := get_facing_vector()
	var spawn_pos := global_position + facing * 26.0 + Vector2(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0))
	var summon := packed.instantiate() as BaseEnemy
	if not summon:
		return false

	summon.name = "Shadow_%s_%d" % [summon.enemy_name, Time.get_ticks_msec() % 10000]
	summon.can_respawn = false
	spawn_parent.add_child(summon)
	summon.global_position = spawn_pos
	summon.home_position = spawn_pos
	summon.convert_to_ally(self, SUMMON_DURATION, true)
	_active_summons.append(summon)

	CombatFX.spawn_magic_circle(spawn_pos + Vector2(0, 6), 28.0, Color(0.55, 0.18, 0.95), 0.7)
	CombatFX.spawn_transform_pillar(spawn_pos, Color(0.42, 0.1, 0.82), 0.4)
	CombatFX.spawn_shockwave(spawn_pos, 42.0, Color(0.62, 0.22, 1.0), 0.34, 3.0)
	CombatFX.spawn_hit_spark(spawn_pos, Color(0.75, 0.4, 1.0), 14, 110.0)
	Camera.shake_camera(5.5, 0.16)
	return true


func _prune_dead_summons() -> void:
	var alive: Array[BaseEnemy] = []
	for s in _active_summons:
		if is_instance_valid(s) and s.is_alive():
			alive.append(s)
	_active_summons = alive


# C: Shadow Beam — piercing dark-violet beam in facing direction!
func _use_skill_3() -> bool:
	if not is_skill_ready("skill_3"):
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	start_cooldown("skill_3", 3.0)

	var dir := get_facing_vector()
	play_skill_activation("SHADOW BEAM", 6.0, "skill_3", "onyx_shadow")
	CombatFX.screen_flash(Color(0.35, 0.08, 0.65, 0.3), 0.22)
	CombatFX.spawn_beam(global_position + dir * 10.0, dir, BEAM_LENGTH, Color(0.55, 0.14, 0.95), 22.0, 0.48)
	CombatFX.spawn_beam(global_position + dir * 10.0, dir, BEAM_LENGTH, Color(0.1, 0.02, 0.2), 10.0, 0.38)
	CombatFX.spawn_shockwave(global_position + dir * 10.0, 36.0, get_theme_color(), 0.28, 3.0)
	CombatFX.spawn_hit_spark(global_position + dir * 14.0, Color(0.75, 0.4, 1.0), 16, 130.0)
	Camera.shake_camera(9.5, 0.22)
	CombatFX.hitstop(0.05)
	deal_line_damage(global_position, dir, BEAM_LENGTH, BEAM_HALF_WIDTH, BEAM_DAMAGE, get_theme_color(), false)
	return true


# V: ULTIMATE — Shadow Explosion (vortex pull + colossal dark explosion!)
func _use_ultimate() -> bool:
	if not is_skill_ready("ultimate"):
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	start_cooldown("ultimate", 9.5)
	_cast_shadow_explosion()
	return true


func _cast_shadow_explosion() -> void:
	await play_ultimate_activation("SHADOW EXPLOSION", "onyx_eclipse")
	# Pull nearby hostile enemies inward before detonating
	for e in get_nearby_enemies(EXPLOSION_RADIUS):
		var pull := (global_position - e.global_position).normalized()
		e.global_position += pull * 24.0

	CombatFX.screen_flash(Color(0.38, 0.05, 0.65, 0.65), 0.4)
	CombatFX.spawn_shockwave(global_position, EXPLOSION_RADIUS, Color(0.65, 0.2, 1.0), 0.58, 6.5)
	CombatFX.spawn_shockwave(global_position, EXPLOSION_RADIUS * 0.72, Color(0.08, 0.02, 0.16), 0.45, 5.5)
	CombatFX.spawn_shockwave(global_position, EXPLOSION_RADIUS * 0.42, Color.WHITE, 0.3, 3.0)
	CombatFX.spawn_hit_spark(global_position, Color(0.82, 0.45, 1.0), 30, 185.0)
	for i in range(16):
		var ang := float(i) * (TAU / 16.0)
		var pos := global_position + Vector2(cos(ang), sin(ang)) * randf_range(22.0, 80.0)
		CombatFX.spawn_aura_particle(pos, Color(0.55, 0.15, 0.95), 40.0, 4.2, 0.75)

	Camera.shake_camera(16.0, 0.38)
	CombatFX.hitstop(0.1)
	deal_aoe_damage(EXPLOSION_RADIUS, EXPLOSION_DAMAGE, get_theme_color(), true)
