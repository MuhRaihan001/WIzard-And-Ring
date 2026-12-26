extends BaseEnemy
class_name BossEnemy
## Boss Enemy AI with Top-Center Boss HP Bar, Phase 2 Enrage (< 50% HP),
## and 3 telegraphed unique skills (Dark Nova, Void Barrage, Shadow Blink & Meteor Call).

var is_enraged: bool = false
var _boss_bar_shown: bool = false
var _skill_cd_timer: float = 2.4
var _is_casting_boss_skill: bool = false
var _skill_index: int = 0
var _base_boss_speed: float = 55.0


func _ready() -> void:
	max_poise = 120.0
	respawn_cooldown = 120.0
	_base_boss_speed = speed
	super._ready()
	show_hp_bar_always = true
	knockback_resistance = 0.78


func _respawn() -> void:
	is_enraged = false
	_boss_bar_shown = false
	_is_casting_boss_skill = false
	_skill_cd_timer = 2.4
	speed = _base_boss_speed
	super._respawn()


func _exit_tree() -> void:
	if _boss_bar_shown:
		CombatFX.hide_boss_bar()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	if is_instance_valid(target) and not _boss_bar_shown:
		_boss_bar_shown = true
		CombatFX.show_boss_bar(enemy_name, health, max_health)

	if _is_casting_boss_skill:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if is_instance_valid(target) and not TextBox.is_active:
		_skill_cd_timer -= delta
		if _skill_cd_timer <= 0.0:
			_trigger_next_boss_skill()
			return

	super._physics_process(delta)


func take_damage(
	amount: float,
	knockback_dir: Vector2 = Vector2.ZERO,
	spark_color: Color = Color(1.0, 0.9, 0.4),
	is_crit: bool = false,
	element: String = "",
	poise_damage: float = 14.0
) -> void:
	super.take_damage(amount, knockback_dir, spark_color, is_crit, element, poise_damage)
	if _boss_bar_shown:
		CombatFX.update_boss_bar(health, max_health, is_enraged)

	if not is_enraged and is_alive() and health <= max_health * 0.5:
		_enter_phase_2()


func _enter_phase_2() -> void:
	is_enraged = true
	speed *= 1.25
	CombatFX.update_boss_bar(health, max_health, true)
	CombatFX.spawn_floating_title(global_position + Vector2(0, -28), "PHASE 2: ENRAGED!", Color(1.0, 0.2, 0.35))
	CombatFX.screen_flash(Color(0.85, 0.08, 0.25, 0.45), 0.35)
	CombatFX.spawn_shockwave(global_position, 92.0, Color(0.95, 0.18, 0.35), 0.48, 5.0)
	Camera.shake_camera(12.0, 0.3)


func _trigger_next_boss_skill() -> void:
	_is_casting_boss_skill = true
	_skill_cd_timer = 2.6 if is_enraged else 3.6

	var skill_count := 3 if is_enraged else 2
	var chosen := _skill_index % skill_count
	_skill_index += 1

	match chosen:
		0:
			await _boss_skill_void_barrage()
		1:
			await _boss_skill_dark_nova()
		_:
			await _boss_skill_shadow_meteors()

	_is_casting_boss_skill = false


# Boss Skill 1: 5-way fan of dark-violet void bolts
func _boss_skill_void_barrage() -> void:
	_play_anim("cast")
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "VOID BARRAGE", Color(0.78, 0.28, 1.0))
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 34.0, Color(0.78, 0.28, 1.0), 0.55)
	await get_tree().create_timer(0.35).timeout
	if state == State.DEAD or not is_instance_valid(target):
		return

	var base_dir: Vector2 = (target.global_position - global_position).normalized()
	var angles := [-30.0, -15.0, 0.0, 15.0, 30.0] if is_enraged else [-22.0, 0.0, 22.0]
	for deg in angles:
		var dir := base_dir.rotated(deg_to_rad(deg))
		CombatFX.spawn_enemy_projectile(global_position + dir * 12.0, dir, 155.0, Color(0.82, 0.22, 1.0), 12.0, 5.0, 2.2)
	Camera.shake_camera(5.0, 0.16)
	await get_tree().create_timer(0.25).timeout


# Boss Skill 2: Telegraphed Dark Nova shockwave
func _boss_skill_dark_nova() -> void:
	_play_anim("cast")
	var nova_radius := 82.0
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "DARK NOVA", Color(0.95, 0.2, 0.42))
	CombatFX.spawn_telegraph_ring(global_position, nova_radius, Color(0.95, 0.18, 0.35), 0.65)
	await get_tree().create_timer(0.65).timeout
	if state == State.DEAD:
		return

	CombatFX.spawn_shockwave(global_position, nova_radius, Color(0.95, 0.18, 0.4), 0.4, 5.0)
	CombatFX.spawn_hit_spark(global_position, Color(0.95, 0.3, 0.5), 18, 140.0)
	Camera.shake_camera(10.0, 0.25)
	if is_instance_valid(target) and global_position.distance_to(target.global_position) <= nova_radius:
		target.take_damage(20.0)
	await get_tree().create_timer(0.25).timeout


# Boss Skill 3 (Phase 2): Shadow Blink + 3 Telegraphed Crimson Meteors!
func _boss_skill_shadow_meteors() -> void:
	_play_anim("cast")
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "ABYSS METEORS", Color(1.0, 0.22, 0.28))
	if not is_instance_valid(target):
		return

	var targets: Array[Vector2] = [target.global_position]
	for i in range(2):
		var ang := randf() * TAU
		targets.append(target.global_position + Vector2(cos(ang), sin(ang)) * randf_range(32.0, 56.0))

	for pos in targets:
		CombatFX.spawn_telegraph_ring(pos, 34.0, Color(1.0, 0.18, 0.25), 0.6)

	await get_tree().create_timer(0.6).timeout
	if state == State.DEAD:
		return

	for pos in targets:
		CombatFX.spawn_shockwave(pos, 38.0, Color(0.95, 0.18, 0.32), 0.35, 4.0)
		CombatFX.spawn_hit_spark(pos, Color(1.0, 0.35, 0.3), 12, 120.0)
		Camera.shake_camera(8.0, 0.16)
		if is_instance_valid(target) and pos.distance_to(target.global_position) <= 36.0:
			target.take_damage(16.0)
		await get_tree().create_timer(0.12).timeout


func _die() -> void:
	if _boss_bar_shown:
		CombatFX.hide_boss_bar()
		_boss_bar_shown = false
	CombatFX.spawn_ultimate_cutin(enemy_name, "BOSS DEFEATED!", Color(1.0, 0.82, 0.28))
	super._die()
