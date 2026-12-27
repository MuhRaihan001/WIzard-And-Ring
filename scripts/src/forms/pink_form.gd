extends BaseForm
class_name PinkForm
## Rose (Pink Ring) — Arcane Blossom Support & Sweeper.
## Z: Blossom Storm | X: Petal Cutter | C: Sanctuary | V: Sakura Tempest

const STORM_RADIUS: float = 68.0
const STORM_DAMAGE: float = 18.0
const HEAL_AMOUNT: float = 25.0


func get_theme_color() -> Color:
	return Color(1.0, 0.42, 0.78)


func get_element_type() -> String:
	return "bloom"


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Blossom",
		"skill_2": "Petals",
		"skill_3": "Sanctuary",
		"ultimate": "Tempest",
	}


func get_skill_stamina_cost(slot: String) -> float:
	match slot:
		"skill_1":
			return 20.0
		"skill_2":
			return 15.0
		"skill_3":
			return 25.0
		"ultimate":
			return 40.0
		_:
			return super.get_skill_stamina_cost(slot)


func play_transform_activation() -> void:
	super.play_transform_activation()
	for i in range(14):
		var offset := Vector2(randf_range(-22, 22), randf_range(-10, 12))
		CombatFX.spawn_aura_particle(global_position + offset, Color(1.0, 0.55, 0.85), 30.0, 3.5, 0.75)


# Z: Blossom Storm (+25 Heal + pink petal AoE)
func _use_skill_1() -> bool:
	if not is_skill_ready("skill_1"):
		return false
	if not try_consume_skill_stamina("skill_1"):
		return false
	start_cooldown("skill_1", 3.5)
	play_skill_activation("BLOSSOM STORM", 10.0, "activate", "rose_blossom")

	if is_instance_valid(current_char):
		heal(HEAL_AMOUNT)

	CombatFX.screen_flash(Color(1.0, 0.5, 0.8, 0.28), 0.22)
	CombatFX.spawn_shockwave(global_position, STORM_RADIUS, Color(1.0, 0.45, 0.78), 0.42, 3.5)
	CombatFX.spawn_shockwave(global_position, STORM_RADIUS * 0.55, Color(1.0, 0.85, 0.95), 0.3, 2.5)
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.55, 0.85), 16, 115.0)
	for i in range(10):
		var offset := Vector2(randf_range(-24, 24), randf_range(-16, 16))
		CombatFX.spawn_aura_particle(global_position + offset, Color(1.0, 0.55, 0.85), 26.0, 3.5, 0.65)

	Camera.shake_camera(5.5, 0.18)
	deal_aoe_damage(STORM_RADIUS, STORM_DAMAGE, get_theme_color())
	return true


# X: Petal Cutter (4 razor pink petal projectiles)
func _use_skill_2() -> bool:
	if not is_skill_ready("skill_2"):
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	start_cooldown("skill_2", 1.6)
	play_skill_activation("PETAL CUTTER", 5.0, "skill_2", "rose_blossom")
	var base_dir := get_facing_vector()
	for angle_deg in [-21.0, -7.0, 7.0, 21.0]:
		var dir := base_dir.rotated(deg_to_rad(angle_deg))
		CombatFX.spawn_projectile(global_position + dir * 10.0, dir, 245.0, Color(1.0, 0.48, 0.82), 13.0, 4.0, false, 0.95)
	Camera.shake_camera(3.0, 0.1)
	return true


# C: Sanctuary Aura (2s invulnerability + +15 Heal + pushback ring)
func _use_skill_3() -> bool:
	if not is_skill_ready("skill_3"):
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	start_cooldown("skill_3", 4.5)
	play_skill_activation("SANCTUARY", 8.0, "skill_3", "rose_sanctuary")
	if is_instance_valid(current_char):
		current_char.grant_invulnerability(2.0)
		heal(15.0)
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 56.0, Color(1.0, 0.55, 0.85), 0.9)
	CombatFX.spawn_shockwave(global_position, 85.0, Color(1.0, 0.72, 0.92), 0.45, 3.5)
	Camera.shake_camera(5.0, 0.16)
	deal_aoe_damage(85.0, 20.0, get_theme_color())
	return true


# V: ULTIMATE — Sakura Tempest (massive healing + petal cyclone!)
func _use_ultimate() -> bool:
	if not is_skill_ready("ultimate"):
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	start_cooldown("ultimate", 9.5)
	_cast_sakura_tempest()
	return true


func _cast_sakura_tempest() -> void:
	await play_ultimate_activation("SAKURA TEMPEST", "rose_tempest")
	if is_instance_valid(current_char):
		heal(35.0)
	CombatFX.screen_flash(Color(1.0, 0.65, 0.88, 0.48), 0.35)
	CombatFX.spawn_shockwave(global_position, 130.0, Color(1.0, 0.45, 0.8), 0.52, 5.0)
	CombatFX.spawn_shockwave(global_position, 86.0, Color(1.0, 0.9, 0.96), 0.38, 3.0)
	for i in range(24):
		var ang := float(i) * (TAU / 24.0)
		var pos := global_position + Vector2(cos(ang), sin(ang)) * randf_range(16.0, 75.0)
		CombatFX.spawn_aura_particle(pos, Color(1.0, 0.55, 0.85), 36.0, 4.0, 0.85)
	Camera.shake_camera(11.0, 0.28)
	CombatFX.hitstop(0.07)
	deal_aoe_damage(130.0, 55.0, get_theme_color(), true)
