extends BaseForm
class_name MechaForm
## Mecha Form (Reinhard) — Heavy Cyber Assault Unit.
## Z: Overdrive Slam | X: Plasma Rockets | C: Aegis Boost | V: Hyper Plasma Cannon

const SLAM_RADIUS: float = 84.0
const SLAM_DAMAGE: float = 38.0


func get_theme_color() -> Color:
	return Color(0.25, 0.95, 0.85)


func get_element_type() -> String:
	return "heavy"


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Slam",
		"skill_2": "Rockets",
		"skill_3": "Aegis",
		"ultimate": "Cannon",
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
	if not animated_sprite:
		return
	_is_playing_skill_anim = true
	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("activate"):
		animated_sprite.play("activate")
	else:
		animated_sprite.play("attack_front")
	animated_sprite.position = _base_sprite_pos + Vector2(0, -34.0)
	animated_sprite.scale = _base_sprite_scale * Vector2(0.9, 1.18)
	modulate = Color(1.4, 2.0, 2.0, 1.0)

	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "position", _base_sprite_pos, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "modulate", Color.WHITE, 0.32)
	tween.chain().tween_callback(func() -> void:
		CombatFX.spawn_shockwave(global_position, 64.0, Color(1.0, 0.55, 0.15), 0.38, 4.0)
		Camera.shake_camera(11.0, 0.24)
	)
	tween.chain().tween_property(animated_sprite, "scale", _base_sprite_scale * Vector2(1.24, 0.8), 0.08)
	tween.chain().tween_property(animated_sprite, "scale", _base_sprite_scale, 0.15).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void:
		_is_playing_skill_anim = false
		if visible and not is_attacking:
			play_idle_animation()
	)


# Z: Overdrive Slam
func _use_skill_1() -> bool:
	if not is_skill_ready("skill_1"):
		return false
	if not try_consume_skill_stamina("skill_1"):
		return false
	start_cooldown("skill_1", 2.8)
	_cast_overdrive_slam()
	return true


# X: Plasma Rockets (twin cyber-orange plasma missiles)
func _use_skill_2() -> bool:
	if not is_skill_ready("skill_2"):
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	start_cooldown("skill_2", 2.2)
	play_skill_activation("PLASMA ROCKETS", 5.0, "skill_2")
	var dir := get_facing_vector()
	var perp := Vector2(-dir.y, dir.x)
	for side in [-8.0, 8.0]:
		CombatFX.spawn_projectile(global_position + perp * side + dir * 10.0, dir, 260.0, Color(1.0, 0.55, 0.15), 22.0, 5.5, false, 1.0)
	Camera.shake_camera(5.5, 0.14)
	return true


# C: Aegis Thruster (forward boost + 1.6s shield invulnerability + shockwave)
func _use_skill_3() -> bool:
	if not is_skill_ready("skill_3"):
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	start_cooldown("skill_3", 3.5)
	play_skill_activation("AEGIS THRUSTER", 6.0, "skill_3")
	if is_instance_valid(current_char):
		current_char.grant_invulnerability(1.6)
	var dir := get_input_vector().normalized() if get_input_vector() != Vector2.ZERO else get_facing_vector()
	var saved_mask := collision_mask
	collision_mask = 1 << 0
	move_and_collide(dir * 52.0)
	collision_mask = saved_mask
	CombatFX.spawn_shockwave(global_position, 64.0, get_theme_color(), 0.36, 4.0)
	CombatFX.spawn_hit_spark(global_position, Color(0.4, 1.0, 0.95), 14, 120.0)
	Camera.shake_camera(8.0, 0.2)
	deal_aoe_damage(66.0, 26.0, get_theme_color())
	return true


# V: ULTIMATE — Hyper Plasma Cannon (colossal directional laser beam!)
func _use_ultimate() -> bool:
	if not is_skill_ready("ultimate"):
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	start_cooldown("ultimate", 10.0)
	_cast_hyper_plasma_cannon()
	return true


func _cast_hyper_plasma_cannon() -> void:
	await play_ultimate_activation("HYPER PLASMA CANNON")
	var dir := get_facing_vector()
	CombatFX.screen_flash(Color(0.35, 1.0, 0.95, 0.55), 0.35)
	CombatFX.spawn_beam(global_position + dir * 10.0, dir, 220.0, Color(0.25, 0.95, 0.88), 22.0, 0.55)
	CombatFX.spawn_beam(global_position + dir * 10.0, dir, 220.0, Color(1.0, 0.6, 0.15), 10.0, 0.42)
	CombatFX.spawn_shockwave(global_position, 56.0, Color(1.0, 0.6, 0.15), 0.35, 3.5)
	CombatFX.spawn_hit_spark(global_position + dir * 14.0, Color(1.0, 0.75, 0.2), 20, 150.0)
	Camera.shake_camera(16.0, 0.38)
	CombatFX.hitstop(0.09)
	deal_line_damage(global_position, dir, 220.0, 24.0, 75.0, Color(1.0, 0.65, 0.2), true)


func _cast_overdrive_slam() -> void:
	if not animated_sprite:
		return
	_is_playing_skill_anim = true
	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("activate"):
		animated_sprite.play("activate")
	else:
		play_attack_animation()
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "OVERDRIVE SLAM", get_theme_color())

	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(animated_sprite, "position", _base_sprite_pos + Vector2(0, -16.0), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(animated_sprite, "position", _base_sprite_pos, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		CombatFX.screen_flash(Color(0.3, 0.95, 1.0, 0.35), 0.25)
		CombatFX.spawn_shockwave(global_position, SLAM_RADIUS, Color(0.25, 0.95, 0.88), 0.44, 5.0)
		CombatFX.spawn_shockwave(global_position, SLAM_RADIUS * 0.65, Color(1.0, 0.55, 0.15), 0.32, 3.5)
		CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.7, 0.2), 20, 150.0)
		Camera.shake_camera(13.0, 0.3)
		CombatFX.hitstop(0.06)
		deal_aoe_damage(SLAM_RADIUS, SLAM_DAMAGE, Color(1.0, 0.65, 0.2))
	)
	tween.tween_property(animated_sprite, "scale", _base_sprite_scale * Vector2(1.22, 0.82), 0.08)
	tween.tween_property(animated_sprite, "scale", _base_sprite_scale, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		_is_playing_skill_anim = false
		if visible and not is_attacking:
			play_idle_animation()
	)
