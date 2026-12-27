extends BaseEnemy
class_name BossEnemy
## Boss Enemy AI with Top-Center Boss HP Bar, Phase 2 Enrage (< 50% HP),
## anti-spam Shadow Dodge + Counter-Slash, smart combat spacing (never gets stuck/glued),
## and 3 telegraphed unique skills (Void Barrage, Dark Nova, Abyss Meteors).

const BOSS_MIN_HP: float = 380.0
const BOSS_DODGE_SPEED: float = 285.0
const BOSS_DODGE_DURATION: float = 0.24
const BOSS_DODGE_COOLDOWN_P1: float = 2.8
const BOSS_DODGE_COOLDOWN_P2: float = 1.9
const SPAM_WINDOW: float = 1.35
const RAPID_SPAM_THRESHOLD: float = 0.34
const MIN_SEPARATION_DIST: float = 22.0
const IDEAL_STRAFE_MIN: float = 32.0
const IDEAL_STRAFE_MAX: float = 64.0

var is_enraged: bool = false
var _boss_bar_shown: bool = false
var _skill_cd_timer: float = 2.2
var _is_casting_boss_skill: bool = false
var _skill_index: int = 0
var _base_boss_speed: float = 64.0

# Anti-spam & Boss Dodge state
var _is_boss_dodging: bool = false
var _boss_dodge_timer: float = 0.0
var _boss_dodge_cd: float = 0.0
var _boss_dodge_dir: Vector2 = Vector2.ZERO
var _boss_dodge_fx_timer: float = 0.0
var _boss_invulnerable: bool = false
var _boss_saved_mask: int = 0

var _recent_hit_count: int = 0
var _recent_hit_decay: float = 0.0
var _time_since_last_hit: float = 10.0

# Smart strafing / anti-stuck
var _strafe_sign: float = 1.0
var _strafe_flip_timer: float = 1.4


func _ready() -> void:
	max_health = maxf(max_health, BOSS_MIN_HP)
	max_poise = 160.0
	attack_damage = maxf(attack_damage, 14.0)
	attack_cooldown = 1.05
	respawn_cooldown = 120.0
	_base_boss_speed = maxf(speed, 62.0)
	speed = _base_boss_speed
	super._ready()
	show_hp_bar_always = true
	knockback_resistance = 0.85


func _respawn() -> void:
	is_enraged = false
	_boss_bar_shown = false
	_is_casting_boss_skill = false
	_is_boss_dodging = false
	_boss_invulnerable = false
	_skill_cd_timer = 2.2
	_boss_dodge_cd = 0.0
	_recent_hit_count = 0
	speed = _base_boss_speed
	super._respawn()


func _exit_tree() -> void:
	if _boss_bar_shown:
		CombatFX.hide_boss_bar()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		super._physics_process(delta)
		return

	_time_since_last_hit += delta
	if _boss_dodge_cd > 0.0:
		_boss_dodge_cd = maxf(0.0, _boss_dodge_cd - delta)
	if _recent_hit_decay > 0.0:
		_recent_hit_decay -= delta
		if _recent_hit_decay <= 0.0:
			_recent_hit_count = 0

	_strafe_flip_timer -= delta
	if _strafe_flip_timer <= 0.0:
		_strafe_flip_timer = randf_range(1.1, 2.2)
		_strafe_sign = -_strafe_sign

	if is_instance_valid(target) and not _boss_bar_shown:
		_boss_bar_shown = true
		CombatFX.show_boss_bar(enemy_name, health, max_health)

	if _is_boss_dodging:
		_process_boss_dodge(delta)
		return

	if _is_casting_boss_skill:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# Prevent Boss from ever overlapping / getting glued onto the player!
	if is_instance_valid(target) and target.is_alive() and not TextBox.is_active:
		var sep := global_position - target.global_position
		var d := sep.length()
		if d > 0.01 and d < MIN_SEPARATION_DIST:
			var push_dir := sep.normalized()
			var saved := collision_mask
			collision_mask = 1 << 0
			move_and_collide(push_dir * (MIN_SEPARATION_DIST - d) * 0.65)
			collision_mask = saved

		if state != State.HURT and state != State.ATTACK:
			_skill_cd_timer -= delta
			if _skill_cd_timer <= 0.0:
				_trigger_next_boss_skill()
				return

	super._physics_process(delta)


func _process_chase() -> void:
	if not is_instance_valid(target) or not target.visible or not target.is_alive():
		target = null
		state = State.IDLE
		return

	if global_position.distance_to(home_position) > leash_radius:
		target = null
		_patrol_target = home_position
		_state_timer = 3.0
		state = State.PATROL
		return

	var to_target := target.global_position - global_position
	var dist := to_target.length()
	_update_facing_from_vec(to_target)

	if dist <= attack_range + 4.0 and _attack_cd_timer <= 0.0:
		_start_attack()
		return

	var dir := to_target.normalized() if dist > 0.01 else Vector2.DOWN
	var eff_speed := speed * (0.55 if frozen_timer > 0.0 else 1.0)

	# Smart combat spacing: if attack is on cooldown and already close, strafe/circle instead of gluing to player!
	if dist < IDEAL_STRAFE_MIN:
		var tangent := Vector2(-dir.y, dir.x) * _strafe_sign
		velocity = (-dir * 0.55 + tangent * 0.85).normalized() * (eff_speed * 0.9)
	elif dist <= IDEAL_STRAFE_MAX and _attack_cd_timer > 0.0:
		var tangent := Vector2(-dir.y, dir.x) * _strafe_sign
		velocity = tangent * (eff_speed * 0.85)
	else:
		velocity = dir * eff_speed

	_play_anim("walk")
	move_and_slide()


func take_damage(
	amount: float,
	knockback_dir: Vector2 = Vector2.ZERO,
	spark_color: Color = Color(1.0, 0.9, 0.4),
	is_crit: bool = false,
	element: String = "",
	poise_damage: float = 14.0
) -> void:
	if state == State.DEAD or amount <= 0.0:
		return

	# Boss is untouchable during Shadow Dodge i-frames!
	if _boss_invulnerable:
		CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "DODGED!", Color(0.75, 0.45, 1.0))
		return

	var adjusted_dmg := amount
	var adjusted_poise := poise_damage

	# Anti-spam adaptation: rapid button-mashing without staggering deals reduced damage
	# and charges the Boss's Shadow Dodge reflex!
	if not is_staggered:
		_recent_hit_count += 1
		_recent_hit_decay = SPAM_WINDOW
		if _time_since_last_hit < RAPID_SPAM_THRESHOLD and not is_crit:
			adjusted_dmg *= 0.55
			adjusted_poise *= 0.65
		_time_since_last_hit = 0.0

		var dodge_threshold := 2 if is_enraged else 3
		if _recent_hit_count >= dodge_threshold and _boss_dodge_cd <= 0.0 and not _is_casting_boss_skill and not _is_boss_dodging:
			_recent_hit_count = 0
			_start_boss_dodge(knockback_dir)
			return

	super.take_damage(adjusted_dmg, knockback_dir, spark_color, is_crit, element, adjusted_poise)
	if _boss_bar_shown:
		CombatFX.update_boss_bar(health, max_health, is_enraged)

	if not is_enraged and is_alive() and health <= max_health * 0.5:
		_enter_phase_2()


func _start_boss_dodge(incoming_kb_dir: Vector2) -> void:
	_is_boss_dodging = true
	_boss_invulnerable = true
	_boss_dodge_timer = BOSS_DODGE_DURATION
	_boss_dodge_cd = BOSS_DODGE_COOLDOWN_P2 if is_enraged else BOSS_DODGE_COOLDOWN_P1
	_boss_dodge_fx_timer = 0.0
	state = State.CHASE

	# Choose a smart flank/backstep direction away from the player
	var away := incoming_kb_dir.normalized() if incoming_kb_dir != Vector2.ZERO else Vector2.RIGHT
	if is_instance_valid(target):
		away = (global_position - target.global_position).normalized()
		if away == Vector2.ZERO:
			away = Vector2.RIGHT
	var flank_angle := (PI * 0.38 if randf() < 0.5 else -PI * 0.38)
	_boss_dodge_dir = away.rotated(flank_angle).normalized()

	_boss_saved_mask = collision_mask
	collision_mask = 1 << 0  # Only collide with world walls during Shadow Dodge so Boss never glues to player

	SFX.play("onyx_blink", 0.5, 0.05)
	CombatFX.spawn_floating_title(global_position + Vector2(0, -26), "SHADOW EVADE!", Color(0.78, 0.35, 1.0))
	CombatFX.spawn_shockwave(global_position, 34.0, Color(0.68, 0.22, 1.0), 0.24, 3.0)
	_spawn_boss_afterimage()


func _process_boss_dodge(delta: float) -> void:
	_boss_dodge_timer -= delta
	_boss_dodge_fx_timer -= delta

	var col := move_and_collide(_boss_dodge_dir * BOSS_DODGE_SPEED * delta)
	if col:
		# Bounce/slide cleanly off walls so Boss never gets stuck in a corner!
		_boss_dodge_dir = _boss_dodge_dir.bounce(col.get_normal()).normalized()

	if _boss_dodge_fx_timer <= 0.0:
		_boss_dodge_fx_timer = 0.045
		_spawn_boss_afterimage()

	if _boss_dodge_timer <= 0.0:
		_is_boss_dodging = false
		_boss_invulnerable = false
		if _boss_saved_mask != 0:
			collision_mask = _boss_saved_mask
			_boss_saved_mask = 0
		# Follow up Shadow Dodge with a fast counter-attack to punish spam!
		if is_instance_valid(target) and target.is_alive() and not _is_casting_boss_skill:
			_trigger_dodge_counter()


func _trigger_dodge_counter() -> void:
	if not is_instance_valid(target) or state == State.DEAD:
		return
	_is_casting_boss_skill = true
	var dist := global_position.distance_to(target.global_position)
	if dist <= 72.0:
		await _boss_skill_counter_slash()
	else:
		# Quick 3-bolt counter volley
		_play_anim("cast")
		var base_dir := (target.global_position - global_position).normalized()
		for deg in [-16.0, 0.0, 16.0]:
			var d := base_dir.rotated(deg_to_rad(deg))
			CombatFX.spawn_enemy_projectile(global_position + d * 12.0, d, 185.0, Color(0.95, 0.25, 0.85), 13.0, 5.0, 2.0)
		SFX.play("onyx_shadow", 0.0, 0.05)
		await get_tree().create_timer(0.22).timeout
	_is_casting_boss_skill = false


func _boss_skill_counter_slash() -> void:
	_play_anim("attack")
	var slash_radius := 56.0
	var windup := 0.34 if is_enraged else 0.42
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "COUNTER SLASH!", Color(1.0, 0.35, 0.55))
	CombatFX.spawn_telegraph_ring(global_position, slash_radius, Color(1.0, 0.25, 0.45), windup)
	await get_tree().create_timer(windup).timeout
	if state == State.DEAD or is_staggered:
		return
	var dir := (target.global_position - global_position).normalized() if is_instance_valid(target) else Vector2.DOWN
	CombatFX.spawn_slash(global_position, dir, Color(0.95, 0.22, 0.55), 38.0)
	CombatFX.spawn_shockwave(global_position, slash_radius, Color(0.95, 0.22, 0.55), 0.3, 4.0)
	SFX.play("slash_heavy", 1.5, 0.04)
	Camera.shake_camera(8.5, 0.2)
	if is_instance_valid(target) and global_position.distance_to(target.global_position) <= slash_radius:
		target.take_damage_from(18.0, self)
	await get_tree().create_timer(0.18).timeout


func _spawn_boss_afterimage() -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var ghost := Sprite2D.new()
	ghost.texture = animated_sprite.sprite_frames.get_frame_texture(
		animated_sprite.animation,
		animated_sprite.get_frame()
	)
	ghost.flip_h = animated_sprite.flip_h
	ghost.offset = animated_sprite.offset
	ghost.centered = animated_sprite.centered
	ghost.modulate = Color(0.75, 0.22, 1.0, 0.6)
	ghost.z_as_relative = false
	ghost.z_index = -1
	get_parent().add_child(ghost)
	ghost.global_transform = animated_sprite.global_transform
	var tw := ghost.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.24)
	tw.tween_callback(ghost.queue_free)


func _enter_phase_2() -> void:
	is_enraged = true
	speed = _base_boss_speed * 1.28
	poise = max_poise
	CombatFX.update_boss_bar(health, max_health, true)
	CombatFX.spawn_floating_title(global_position + Vector2(0, -28), "PHASE 2: ENRAGED!", Color(1.0, 0.2, 0.35))
	CombatFX.screen_flash(Color(0.85, 0.08, 0.25, 0.45), 0.35)
	CombatFX.spawn_shockwave(global_position, 92.0, Color(0.95, 0.18, 0.35), 0.48, 5.0)
	Camera.shake_camera(12.0, 0.3)


func _trigger_next_boss_skill() -> void:
	_is_casting_boss_skill = true
	_skill_cd_timer = 2.2 if is_enraged else 3.1

	# Smart distance-aware skill selection
	var dist := global_position.distance_to(target.global_position) if is_instance_valid(target) else 80.0
	var chosen: int
	if dist <= 62.0 and (_skill_index % 2 == 0):
		chosen = 1  # Dark Nova when player crowds Boss!
	elif is_enraged and (_skill_index % 3 == 2):
		chosen = 2  # Abyss Meteors in Phase 2
	else:
		chosen = _skill_index % (3 if is_enraged else 2)
	_skill_index += 1

	match chosen:
		0:
			await _boss_skill_void_barrage()
		1:
			await _boss_skill_dark_nova()
		_:
			await _boss_skill_shadow_meteors()

	_is_casting_boss_skill = false


# Boss Skill 1: 5-way fan of dark-violet void bolts (Parryable & Reflectable!)
func _boss_skill_void_barrage() -> void:
	_play_anim("cast")
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "VOID BARRAGE", Color(0.78, 0.28, 1.0))
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 34.0, Color(0.78, 0.28, 1.0), 0.55)
	await get_tree().create_timer(0.35).timeout
	if state == State.DEAD or not is_instance_valid(target):
		return

	var base_dir: Vector2 = (target.global_position - global_position).normalized()
	var angles := [-32.0, -16.0, 0.0, 16.0, 32.0] if is_enraged else [-22.0, 0.0, 22.0]
	for deg in angles:
		var dir := base_dir.rotated(deg_to_rad(deg))
		CombatFX.spawn_enemy_projectile(global_position + dir * 12.0, dir, 170.0, Color(0.82, 0.22, 1.0), 14.0, 5.0, 2.2)
	Camera.shake_camera(5.0, 0.16)
	await get_tree().create_timer(0.25).timeout


# Boss Skill 2: Telegraphed Dark Nova shockwave (Parryable!)
func _boss_skill_dark_nova() -> void:
	_play_anim("cast")
	var nova_radius := 84.0
	var windup := 0.56 if is_enraged else 0.65
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "DARK NOVA", Color(0.95, 0.2, 0.42))
	CombatFX.spawn_telegraph_ring(global_position, nova_radius, Color(0.95, 0.18, 0.35), windup)
	await get_tree().create_timer(windup).timeout
	if state == State.DEAD or is_staggered:
		return

	CombatFX.spawn_shockwave(global_position, nova_radius, Color(0.95, 0.18, 0.4), 0.4, 5.0)
	CombatFX.spawn_hit_spark(global_position, Color(0.95, 0.3, 0.5), 18, 140.0)
	Camera.shake_camera(10.0, 0.25)
	if is_instance_valid(target) and global_position.distance_to(target.global_position) <= nova_radius:
		target.take_damage_from(22.0, self)
	await get_tree().create_timer(0.22).timeout


# Boss Skill 3 (Phase 2): 4 Telegraphed Crimson Meteors!
func _boss_skill_shadow_meteors() -> void:
	_play_anim("cast")
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "ABYSS METEORS", Color(1.0, 0.22, 0.28))
	if not is_instance_valid(target):
		return

	var targets: Array[Vector2] = [target.global_position]
	for i in range(3):
		var ang := randf() * TAU
		targets.append(target.global_position + Vector2(cos(ang), sin(ang)) * randf_range(30.0, 58.0))

	for pos in targets:
		CombatFX.spawn_telegraph_ring(pos, 34.0, Color(1.0, 0.18, 0.25), 0.58)

	await get_tree().create_timer(0.58).timeout
	if state == State.DEAD or is_staggered:
		return

	for pos in targets:
		CombatFX.spawn_shockwave(pos, 38.0, Color(0.95, 0.18, 0.32), 0.35, 4.0)
		CombatFX.spawn_hit_spark(pos, Color(1.0, 0.35, 0.3), 12, 120.0)
		Camera.shake_camera(8.0, 0.16)
		if is_instance_valid(target) and pos.distance_to(target.global_position) <= 36.0:
			target.take_damage_from(18.0, self)
		await get_tree().create_timer(0.11).timeout


func _die() -> void:
	if _boss_bar_shown:
		CombatFX.hide_boss_bar()
		_boss_bar_shown = false
	CombatFX.spawn_ultimate_cutin(enemy_name, "BOSS DEFEATED!", Color(1.0, 0.82, 0.28))
	super._die()
