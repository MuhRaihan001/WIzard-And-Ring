extends BaseForm
class_name RedForm
## Ruby (Red Ring) — Fire & Rage Fighter.
## Z: Rage Mode | X: Fireball Volley | C: Flame Spin | V: Crimson Meteor

const RAGE_BONUS_DAMAGE: float = 12.0
const RAGE_LOW_HP_MAX_BONUS: float = 36.0
const RAGE_MIN_HEALTH: float = 5.0
const HEALTH_DRAIN_INTERVAL: float = 1.0
const HEALTH_DRAIN_AMOUNT: float = 1.0
const RAGE_BURST_RADIUS: float = 64.0
const RAGE_BURST_DAMAGE: float = 18.0

var rage_mode: bool = false
var health_drain_timer: float = 0.0
var _ember_timer: float = 0.0
var _pulse_time: float = 0.0


func get_theme_color() -> Color:
	return Color(1.0, 0.28, 0.12)


func get_element_type() -> String:
	return "fire"


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Rage",
		"skill_2": "Fireball",
		"skill_3": "Flame Spin",
		"ultimate": "Meteor",
	}


func get_skill_stamina_cost(slot: String) -> float:
	if slot == "skill_1":
		return 0.0 if rage_mode else 15.0
	return super.get_skill_stamina_cost(slot)


func is_health_draining() -> bool:
	return rage_mode


func play_transform_activation() -> void:
	super.play_transform_activation()
	for i in range(12):
		var offset := Vector2(randf_range(-18, 18), randf_range(-8, 10))
		CombatFX.spawn_aura_particle(global_position + offset, Color(1.0, randf_range(0.25, 0.7), 0.1), 42.0, 3.5, 0.6)


func on_form_exit() -> void:
	rage_mode = false
	health_drain_timer = 0.0
	super.on_form_exit()


func _start_attack() -> void:
	is_attacking = true
	velocity = Vector2.ZERO
	play_attack_animation()
	var slash_r := 28.0 if rage_mode else 20.0
	CombatFX.spawn_slash(global_position, get_facing_vector(), get_theme_color(), slash_r)
	if rage_mode:
		CombatFX.spawn_hit_spark(global_position + get_facing_vector() * 14.0, Color(1.0, 0.55, 0.1), 6, 70.0)
		Camera.shake_camera(4.5, 0.12)
	else:
		Camera.shake_camera(2.5, 0.1)
	move_and_slide()


# Z: Rage Mode
func _use_skill_1() -> bool:
	if rage_mode:
		_deactivate_rage_mode(false)
		return true
	return _activate_rage_mode()


# X: Fireball Volley (3-way fan of blazing fireballs)
func _use_skill_2() -> bool:
	if not is_skill_ready("skill_2"):
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	start_cooldown("skill_2", 2.0)
	play_skill_activation("FIREBALL VOLLEY", 6.0, "skill_2", "ruby_fire")
	var base_dir := get_facing_vector()
	var dmg := 14.0 * _get_rage_skill_multiplier()
	for angle_deg in [-18.0, 0.0, 18.0]:
		var dir := base_dir.rotated(deg_to_rad(angle_deg))
		CombatFX.spawn_projectile(global_position + dir * 10.0, dir, 230.0, Color(1.0, 0.4, 0.1), dmg, 5.0, false, 0.95)
	Camera.shake_camera(4.0, 0.12)
	return true


# C: Flame Spin (fiery spinning burst forward)
func _use_skill_3() -> bool:
	if not is_skill_ready("skill_3"):
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	start_cooldown("skill_3", 3.2)
	play_skill_activation("FLAME SPIN", 10.0, "skill_3", "ruby_fire")
	var dir := get_facing_vector()
	for i in range(4):
		var ang := float(i) * (PI * 0.5)
		CombatFX.spawn_slash(global_position, Vector2(cos(ang), sin(ang)), Color(1.0, 0.35, 0.1), 30.0)
	CombatFX.spawn_shockwave(global_position, 68.0, Color(1.0, 0.45, 0.1), 0.35, 4.0)
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.75, 0.2), 16, 130.0)
	Camera.shake_camera(7.0, 0.2)
	deal_aoe_damage(68.0, 24.0 * _get_rage_skill_multiplier(), get_theme_color())
	velocity = dir * 120.0
	move_and_slide()
	return true


# V: ULTIMATE — Crimson Meteor (5 meteors rain down!)
func _use_ultimate() -> bool:
	if not is_skill_ready("ultimate"):
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	start_cooldown("ultimate", 9.0)
	_cast_crimson_meteor()
	return true


func _cast_crimson_meteor() -> void:
	await play_ultimate_activation("CRIMSON METEOR", "ruby_meteor")
	var enemies := get_nearby_enemies(180.0)
	var targets: Array[Vector2] = []
	for e in enemies:
		if targets.size() < 3:
			targets.append(e.global_position)
	while targets.size() < 5:
		var ang := randf() * TAU
		var dist := randf_range(28.0, 82.0)
		targets.append(global_position + Vector2(cos(ang), sin(ang)) * dist)

	for pos in targets:
		CombatFX.spawn_meteor_strike(pos, Color(1.0, 0.28, 0.08), 46.0, 28.0 * _get_rage_skill_multiplier())
		await get_tree().create_timer(0.11, true, false, true).timeout

	CombatFX.spawn_shockwave(global_position, 95.0, Color(1.0, 0.3, 0.1), 0.45, 5.0)
	Camera.shake_camera(14.0, 0.32)


func _activate_rage_mode() -> bool:
	if rage_mode or not is_instance_valid(current_char):
		return false
	if current_char.health <= RAGE_MIN_HEALTH:
		TextBox.say(current_char.name, "Too exhausted to enter Rage Mode!")
		return false
	if not try_consume_skill_stamina("skill_1"):
		return false

	rage_mode = true
	health_drain_timer = 0.0
	_ember_timer = 0.0
	_update_rage_bonus_damage()

	play_skill_activation("RAGE MODE", 10.0, "activate", "ruby_rage")
	CombatFX.screen_flash(Color(1.0, 0.25, 0.05, 0.35), 0.22)
	CombatFX.spawn_shockwave(global_position, RAGE_BURST_RADIUS, Color(1.0, 0.3, 0.1), 0.38, 4.0)
	CombatFX.spawn_shockwave(global_position, RAGE_BURST_RADIUS * 0.6, Color(1.0, 0.8, 0.2), 0.26, 2.5)
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.45, 0.1), 16, 130.0)
	Camera.shake_camera(9.0, 0.25)
	deal_aoe_damage(RAGE_BURST_RADIUS, RAGE_BURST_DAMAGE, Color(1.0, 0.35, 0.1))
	return true


func _deactivate_rage_mode(exhausted: bool = false) -> void:
	if not rage_mode:
		return
	rage_mode = false
	health_drain_timer = 0.0
	modulate = Color.WHITE
	set_bonus_damage(0.0)

	if exhausted and is_instance_valid(current_char):
		CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "RAGE ENDED!", get_theme_color())


func _get_missing_hp_ratio() -> float:
	if not is_instance_valid(current_char):
		return 0.0
	return clampf(1.0 - (current_char.health / BaseCharacter.MAX_HEALTH), 0.0, 1.0)


func _update_rage_bonus_damage() -> void:
	if not rage_mode:
		set_bonus_damage(0.0)
		return
	var missing := _get_missing_hp_ratio()
	set_bonus_damage(RAGE_BONUS_DAMAGE + RAGE_LOW_HP_MAX_BONUS * missing)


func _get_rage_skill_multiplier() -> float:
	if not rage_mode:
		return 1.0
	return 1.25 + 0.75 * _get_missing_hp_ratio()


func _process(delta: float) -> void:
	super._process(delta)
	if not rage_mode or not is_instance_valid(current_char):
		return

	if current_char.health <= RAGE_MIN_HEALTH:
		_deactivate_rage_mode(true)
		return

	_update_rage_bonus_damage()
	var missing := _get_missing_hp_ratio()
	_pulse_time += delta * (8.0 + missing * 8.0)
	var glow := 1.05 + (0.2 + missing * 0.25) * sin(_pulse_time)
	modulate = Color(glow + 0.25 + missing * 0.45, 0.85 - missing * 0.25, 0.78 - missing * 0.28, 1.0)

	_ember_timer -= delta
	if _ember_timer <= 0.0:
		_ember_timer = lerpf(0.075, 0.032, missing)
		var offset := Vector2(randf_range(-10, 10), randf_range(-4, 8))
		var ember_col := Color(1.0, randf_range(0.2, 0.65 - missing * 0.3), 0.08)
		CombatFX.spawn_aura_particle(global_position + offset, ember_col, 34.0 + missing * 22.0, 3.0 + missing * 1.4, 0.45)

	health_drain_timer += delta
	if health_drain_timer >= HEALTH_DRAIN_INTERVAL:
		health_drain_timer = 0.0
		current_char.take_damage(HEALTH_DRAIN_AMOUNT)
