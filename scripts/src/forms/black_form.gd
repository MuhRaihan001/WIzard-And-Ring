extends BaseForm
class_name BlackForm
## Onyx (Black Ring) — Shadow & Void Assassin.
## Z: Shadow Nova | X: Void Orbs | C: Phantom Blink | V: Eclipse Singularity

const NOVA_RADIUS: float = 78.0
const NOVA_DAMAGE: float = 32.0


func get_theme_color() -> Color:
	return Color(0.62, 0.25, 1.0)


func get_element_type() -> String:
	return "shadow"


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Nova",
		"skill_2": "Void Orbs",
		"skill_3": "Blink",
		"ultimate": "Eclipse",
	}


func get_skill_stamina_cost(slot: String) -> float:
	match slot:
		"skill_1":
			return 20.0
		"skill_2":
			return 15.0
		"skill_3":
			return 20.0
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


# Z: Shadow Nova
func _use_skill_1() -> bool:
	if not is_skill_ready("skill_1"):
		return false
	if not try_consume_skill_stamina("skill_1"):
		return false
	start_cooldown("skill_1", 2.2)
	play_skill_activation("SHADOW NOVA", 8.0, "activate", "onyx_shadow")
	CombatFX.screen_flash(Color(0.35, 0.08, 0.65, 0.35), 0.24)
	CombatFX.spawn_shockwave(global_position, NOVA_RADIUS, Color(0.55, 0.18, 0.95), 0.42, 4.5)
	CombatFX.spawn_shockwave(global_position, NOVA_RADIUS * 0.65, Color(0.12, 0.04, 0.2), 0.32, 3.5)
	CombatFX.spawn_hit_spark(global_position, Color(0.7, 0.35, 1.0), 18, 140.0)
	Camera.shake_camera(10.0, 0.24)
	CombatFX.hitstop(0.045)
	deal_aoe_damage(NOVA_RADIUS, NOVA_DAMAGE, get_theme_color())
	return true


# X: Void Orbs (3 piercing shadow spheres)
func _use_skill_2() -> bool:
	if not is_skill_ready("skill_2"):
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	start_cooldown("skill_2", 2.0)
	play_skill_activation("VOID ORBS", 6.0, "skill_2", "onyx_shadow")
	var base_dir := get_facing_vector()
	for angle_deg in [-16.0, 0.0, 16.0]:
		var dir := base_dir.rotated(deg_to_rad(angle_deg))
		CombatFX.spawn_projectile(global_position + dir * 10.0, dir, 210.0, Color(0.62, 0.22, 1.0), 18.0, 6.0, true, 1.0)
	Camera.shake_camera(4.5, 0.12)
	return true


# C: Phantom Blink (shadow warp forward + dark slash burst on arrival)
func _use_skill_3() -> bool:
	if not is_skill_ready("skill_3"):
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	start_cooldown("skill_3", 3.0)
	var dir := get_input_vector().normalized() if get_input_vector() != Vector2.ZERO else get_facing_vector()
	CombatFX.spawn_shockwave(global_position, 28.0, Color(0.2, 0.05, 0.35), 0.25, 3.0)
	CombatFX.spawn_hit_spark(global_position, get_theme_color(), 10, 90.0)

	# Move safely using move_and_collide so we never blink inside a wall!
	var saved_mask := collision_mask
	collision_mask = 1 << 0
	move_and_collide(dir * 78.0)
	collision_mask = saved_mask

	play_skill_activation("PHANTOM BLINK", 6.0, "skill_3", "onyx_blink")
	CombatFX.spawn_slash(global_position, dir, get_theme_color(), 30.0)
	CombatFX.spawn_shockwave(global_position, 56.0, get_theme_color(), 0.34, 3.5)
	Camera.shake_camera(7.0, 0.18)
	deal_aoe_damage(58.0, 28.0, get_theme_color())
	return true


# V: ULTIMATE — Eclipse Singularity (vortex pull + dark eclipse detonation!)
func _use_ultimate() -> bool:
	if not is_skill_ready("ultimate"):
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	start_cooldown("ultimate", 10.0)
	_cast_eclipse_singularity()
	return true


func _cast_eclipse_singularity() -> void:
	await play_ultimate_activation("ECLIPSE SINGULARITY", "onyx_eclipse")
	# Pull nearby enemies slightly toward Onyx before detonating
	for e in get_nearby_enemies(140.0):
		var pull := (global_position - e.global_position).normalized()
		e.global_position += pull * 22.0

	CombatFX.screen_flash(Color(0.35, 0.05, 0.6, 0.6), 0.38)
	CombatFX.spawn_shockwave(global_position, 138.0, Color(0.65, 0.22, 1.0), 0.55, 6.0)
	CombatFX.spawn_shockwave(global_position, 96.0, Color(0.08, 0.02, 0.14), 0.42, 5.0)
	CombatFX.spawn_hit_spark(global_position, Color(0.8, 0.45, 1.0), 26, 170.0)
	Camera.shake_camera(15.0, 0.35)
	CombatFX.hitstop(0.09)
	deal_aoe_damage(138.0, 68.0, get_theme_color(), true)
