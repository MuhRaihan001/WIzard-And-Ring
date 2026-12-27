extends BaseForm
class_name MechaForm
## Mecha Form (Reinhard) — Prototype Ring Imitation Unit.
## Replicates all 5 Ring Forms' Z-skills using their original activation animations,
## at the cost of 20% Max HP overload recoil per activation!
## Z: Rage (Red) | X: Clock Up (Blue) | C: Dash (Yellow) | V: Nova (Black) | B: Blossom (Pink)

const IMITATION_HP_COST_RATIO: float = 0.20

# Red Imitation — Rage Mode
const RAGE_BONUS_DAMAGE: float = 12.0
const RAGE_LOW_HP_MAX_BONUS: float = 36.0
const RAGE_MIN_HEALTH: float = 5.0
const HEALTH_DRAIN_INTERVAL: float = 1.0
const HEALTH_DRAIN_AMOUNT: float = 1.0
const RAGE_BURST_RADIUS: float = 64.0
const RAGE_BURST_DAMAGE: float = 18.0

# Blue Imitation — Clock Up
const CLOCK_UP_TIME_SCALE: float = 0.05
const CLOCK_UP_STAMINA_DRAIN_PER_SEC: float = 10.0
const TRAIL_INTERVAL: float = 0.055

# Yellow Imitation — Lightning Dash
const DASH_SPEED: float = 420.0
const DASH_DURATION: float = 0.2
const DASH_COOLDOWN: float = 0.9
const DASH_DAMAGE: float = 22.0
const DASH_HIT_RADIUS: float = 26.0
const AFTER_IMAGE_INTERVAL: float = 0.03
const AFTER_IMAGE_LIFETIME: float = 0.22
const AFTER_IMAGE_COLOR: Color = Color(1.0, 0.92, 0.15, 0.65)

# Black Imitation — Shadow Nova
const NOVA_RADIUS: float = 78.0
const NOVA_DAMAGE: float = 32.0

# Pink Imitation — Blossom Storm
const STORM_RADIUS: float = 68.0
const STORM_DAMAGE: float = 18.0
const HEAL_AMOUNT: float = 25.0

# Ring Theme Colors
const COLOR_RED := Color(1.0, 0.28, 0.12)
const COLOR_BLUE := Color(0.2, 0.85, 1.0)
const COLOR_YELLOW := Color(1.0, 0.9, 0.15)
const COLOR_BLACK := Color(0.62, 0.25, 1.0)
const COLOR_PINK := Color(1.0, 0.42, 0.78)

# Active imitated states
var rage_mode: bool = false
var _rage_drain_timer: float = 0.0
var _ember_timer: float = 0.0
var _pulse_time: float = 0.0

var is_clock_up_active: bool = false
var _trail_timer: float = 0.0
var _last_trail_pos: Vector2 = Vector2.ZERO

var is_dashing: bool = false
var _dash_timer: float = 0.0
var _dash_direction: Vector2 = Vector2.ZERO
var _after_image_timer: float = 0.0
var _saved_dash_mask: int = 0
var _dash_start_pos: Vector2 = Vector2.ZERO
var _last_after_image_pos: Vector2 = Vector2.ZERO
var _dash_hit_enemies: Array[BaseEnemy] = []

var _active_element: String = "heavy"


func _ready() -> void:
	super._ready()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_mimic_animations()


func _register_mimic_animations() -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var sf: SpriteFrames = animated_sprite.sprite_frames.duplicate()
	var sources := {
		"mimic_red": "res://assets/characters/red_form/activate",
		"mimic_blue": "res://assets/characters/blue_form/activate",
		"mimic_yellow": "res://assets/characters/yellow_form/activate",
		"mimic_black": "res://assets/characters/black_form/activate",
		"mimic_pink": "res://assets/characters/pink_form/activate",
	}
	for anim_name in sources:
		if sf.has_animation(anim_name):
			continue
		var dir_path: String = sources[anim_name]
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, 12.0)
		sf.set_animation_loop(anim_name, false)
		for i in range(8):
			var frame_path := "%s/frame_%03d.png" % [dir_path, i]
			if ResourceLoader.exists(frame_path):
				var tex := load(frame_path) as Texture2D
				if tex:
					sf.add_frame(anim_name, tex)
	animated_sprite.sprite_frames = sf


func get_theme_color() -> Color:
	return Color(0.25, 0.95, 0.85)


func get_element_type() -> String:
	return _active_element


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Rage",
		"skill_2": "Clock Up",
		"skill_3": "Dash",
		"ultimate": "Nova",
		"skill_5": "Blossom",
	}


func get_skill_slot_color(slot: String) -> Color:
	match slot:
		"skill_1":
			return COLOR_RED
		"skill_2":
			return COLOR_BLUE
		"skill_3":
			return COLOR_YELLOW
		"ultimate":
			return COLOR_BLACK
		"skill_5":
			return COLOR_PINK
		_:
			return get_theme_color()


func get_skill_stamina_cost(slot: String) -> float:
	match slot:
		"skill_1":
			return 0.0 if rage_mode else 15.0
		"skill_2":
			return 0.0 if is_clock_up_active else 10.0
		"skill_3":
			return 15.0
		"ultimate":
			return 20.0
		"skill_5":
			return 20.0
		_:
			return super.get_skill_stamina_cost(slot)


func is_stamina_draining() -> bool:
	return is_clock_up_active


func is_health_draining() -> bool:
	return rage_mode


func play_transform_activation() -> void:
	super.play_transform_activation()
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(0.88)
	tw.tween_callback(func() -> void:
		CombatFX.spawn_shockwave(global_position, 64.0, Color(1.0, 0.55, 0.15), 0.38, 4.0)
	)


func on_form_exit() -> void:
	_reset_clock_up()
	if is_dashing:
		_end_dash()
	rage_mode = false
	_rage_drain_timer = 0.0
	_active_element = "heavy"
	super.on_form_exit()


func on_stamina_depleted() -> void:
	if is_clock_up_active:
		_reset_clock_up()
		SFX.play("clock_over", 0.5, 0.02)
		CombatFX.screen_flash(Color(0.75, 0.95, 1.0, 0.3), 0.2)
		CombatFX.spawn_floating_title(global_position + Vector2(0, -36), "CLOCK OVER", COLOR_BLUE)


func _start_attack() -> void:
	if rage_mode:
		is_attacking = true
		velocity = Vector2.ZERO
		play_attack_animation()
		CombatFX.spawn_slash(global_position, get_facing_vector(), COLOR_RED, 28.0)
		CombatFX.spawn_hit_spark(global_position + get_facing_vector() * 14.0, Color(1.0, 0.55, 0.1), 6, 70.0)
		Camera.shake_camera(4.5, 0.12)
		if not is_clock_up_active:
			move_and_slide()
		return
	super._start_attack()


# =============================================================================
# IMITATION OVERLOAD SIDE EFFECT (20% MAX HP PER SKILL ACTIVATION)
# =============================================================================
func _can_afford_imitation_hp() -> bool:
	if not is_instance_valid(current_char):
		return true
	var cost := BaseCharacter.MAX_HEALTH * IMITATION_HP_COST_RATIO
	if current_char.health <= cost:
		_show_stamina_notice("OVERLOAD! HP < 20%", Color(1.0, 0.25, 0.25))
		return false
	return true


func _apply_imitation_hp_cost() -> void:
	if not is_instance_valid(current_char):
		return
	var cost := BaseCharacter.MAX_HEALTH * IMITATION_HP_COST_RATIO
	current_char.health = maxf(1.0, current_char.health - cost)
	current_char.reset_health_regen_delay()
	current_char.health_changed.emit(current_char.health, BaseCharacter.MAX_HEALTH)
	_flash_hurt()
	CombatFX.spawn_damage_number(global_position + Vector2(0, -8), int(round(cost)), Color(1.0, 0.25, 0.28), false, "-")
	CombatFX.screen_flash(Color(1.0, 0.12, 0.18, 0.24), 0.16)


func _play_mimic_activation(skill_title: String, theme: Color, anim_name: String, sfx_name: String, hop_height: float = 8.0) -> void:
	if not animated_sprite:
		return
	_is_playing_skill_anim = true
	velocity = Vector2.ZERO
	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation(anim_name):
		animated_sprite.play(anim_name)
		animated_sprite.flip_h = false
	elif animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("activate"):
		animated_sprite.play("activate")
		animated_sprite.flip_h = false
	else:
		play_attack_animation()

	if sfx_name != "":
		SFX.play(sfx_name, 0.5, 0.05)
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 24.0, theme, 0.45)
	CombatFX.spawn_floating_title(global_position + Vector2(0, -22), skill_title, theme)

	modulate = Color(theme.r + 0.75, theme.g + 0.75, theme.b + 0.75, 1.0)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "scale", _base_sprite_scale * Vector2(1.15, 0.9), 0.1).set_ease(Tween.EASE_OUT)
	tween.tween_property(animated_sprite, "position", _base_sprite_pos + Vector2(0, -hop_height), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().set_parallel(true)
	tween.tween_property(animated_sprite, "scale", _base_sprite_scale, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(animated_sprite, "position", _base_sprite_pos, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "modulate", Color.WHITE, 0.22)
	tween.chain().tween_interval(0.2)
	tween.chain().tween_callback(func() -> void:
		_is_playing_skill_anim = false
		if visible and not is_attacking and not is_dashing:
			play_idle_animation()
	)


func _deal_mimic_aoe(radius: float, damage: float, color: Color, element: String) -> void:
	var prev_elem := _active_element
	_active_element = element
	deal_aoe_damage(radius, damage, color)
	_active_element = prev_elem


# =============================================================================
# Z (skill_1): RED IMITATION — RAGE MODE
# =============================================================================
func _use_skill_1() -> bool:
	if rage_mode:
		_deactivate_rage_mode()
		return true
	if not _can_afford_imitation_hp():
		return false
	if not try_consume_skill_stamina("skill_1"):
		return false
	_apply_imitation_hp_cost()

	rage_mode = true
	_rage_drain_timer = 0.0
	_ember_timer = 0.0
	_update_rage_bonus_damage()

	_play_mimic_activation("MIMIC: RAGE", COLOR_RED, "mimic_red", "ruby_rage", 10.0)
	CombatFX.screen_flash(Color(1.0, 0.25, 0.05, 0.35), 0.22)
	CombatFX.spawn_shockwave(global_position, RAGE_BURST_RADIUS, Color(1.0, 0.3, 0.1), 0.38, 4.0)
	CombatFX.spawn_shockwave(global_position, RAGE_BURST_RADIUS * 0.6, Color(1.0, 0.8, 0.2), 0.26, 2.5)
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.45, 0.1), 16, 130.0)
	Camera.shake_camera(9.0, 0.25)
	_deal_mimic_aoe(RAGE_BURST_RADIUS, RAGE_BURST_DAMAGE, COLOR_RED, "fire")
	return true


func _deactivate_rage_mode() -> void:
	if not rage_mode:
		return
	rage_mode = false
	_rage_drain_timer = 0.0
	modulate = Color.WHITE
	set_bonus_damage(0.0)


# =============================================================================
# X (skill_2): BLUE IMITATION — CLOCK UP
# =============================================================================
func _use_skill_2() -> bool:
	if is_clock_up_active:
		_deactivate_clock_up()
		return true
	if not _can_afford_imitation_hp():
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	_apply_imitation_hp_cost()
	_activate_clock_up()
	return true


func _activate_clock_up() -> void:
	if is_clock_up_active:
		return
	is_clock_up_active = true
	_trail_timer = 0.0
	_last_trail_pos = global_position
	Engine.time_scale = CLOCK_UP_TIME_SCALE
	if animated_sprite:
		animated_sprite.speed_scale = 1.0 / CLOCK_UP_TIME_SCALE

	_play_mimic_activation("MIMIC: CLOCK UP", COLOR_BLUE, "mimic_blue", "", 5.0)
	SFX.play("clock_up", 1.5, 0.02)
	CombatFX.screen_flash(Color(0.3, 0.9, 1.0, 0.4), 0.25)
	CombatFX.set_screen_tint(Color(0.05, 0.35, 0.55, 0.22), 0.25)
	CombatFX.spawn_shockwave(global_position, 90.0, COLOR_BLUE, 0.42, 4.0)
	CombatFX.spawn_shockwave(global_position, 52.0, Color.WHITE, 0.3, 2.5)
	CombatFX.spawn_hit_spark(global_position, Color(0.4, 0.95, 1.0), 14, 120.0)
	Camera.shake_camera(6.0, 0.18)


func _deactivate_clock_up() -> void:
	if not is_clock_up_active:
		return
	_reset_clock_up()
	SFX.play("clock_over", 0.5, 0.02)
	CombatFX.screen_flash(Color(0.75, 0.95, 1.0, 0.35), 0.2)
	CombatFX.spawn_shockwave(global_position, 64.0, Color(0.4, 0.9, 1.0), 0.3, 3.0)


func _reset_clock_up() -> void:
	is_clock_up_active = false
	Engine.time_scale = 1.0
	CombatFX.set_screen_tint(Color(0, 0, 0, 0), 0.2)
	if animated_sprite:
		animated_sprite.speed_scale = 1.0


# =============================================================================
# C (skill_3): YELLOW IMITATION — LIGHTNING DASH
# =============================================================================
func _use_skill_3() -> bool:
	if is_dashing or not is_skill_ready("skill_3"):
		return false
	if not _can_afford_imitation_hp():
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	_apply_imitation_hp_cost()
	start_cooldown("skill_3", DASH_COOLDOWN)
	_start_dash()
	return true


func _start_dash() -> void:
	is_dashing = true
	_dash_timer = DASH_DURATION
	_after_image_timer = 0.0
	_dash_start_pos = global_position
	_last_after_image_pos = global_position
	_dash_hit_enemies.clear()

	_saved_dash_mask = collision_mask
	collision_mask = 1 << 0

	var input_vector := get_input_vector()
	_dash_direction = input_vector.normalized() if input_vector != Vector2.ZERO else get_facing_vector()

	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("mimic_yellow"):
		animated_sprite.play("mimic_yellow")
		animated_sprite.flip_h = _dash_direction.x < 0.0

	SFX.play("topaz_dash", 0.5, 0.05)
	CombatFX.spawn_floating_title(global_position + Vector2(0, -22), "MIMIC: DASH", COLOR_YELLOW)
	CombatFX.spawn_shockwave(global_position, 28.0, COLOR_YELLOW, 0.2, 2.5)
	CombatFX.spawn_hit_spark(global_position, COLOR_YELLOW, 8, 95.0)
	Camera.shake_camera(4.5, 0.12)


func _step_dash(dt: float) -> void:
	_dash_timer -= dt
	_after_image_timer -= dt

	velocity = _dash_direction * DASH_SPEED
	if is_clock_up_active:
		move_and_collide(velocity * dt)
	else:
		move_and_slide()

	for enemy in get_nearby_enemies(DASH_HIT_RADIUS):
		if enemy not in _dash_hit_enemies:
			_dash_hit_enemies.append(enemy)
			enemy.take_damage(DASH_DAMAGE, _dash_direction, COLOR_YELLOW, false, "lightning", 18.0)
			CombatFX.spawn_lightning(global_position, enemy.global_position, COLOR_YELLOW, 0.2)

	if _after_image_timer <= 0.0 and _last_after_image_pos.distance_to(global_position) >= 6.0:
		_spawn_dash_after_image()
		_last_after_image_pos = global_position
		_after_image_timer = AFTER_IMAGE_INTERVAL

	if _dash_timer <= 0.0:
		_end_dash()


func _end_dash() -> void:
	is_dashing = false
	CombatFX.spawn_lightning(_dash_start_pos, global_position, COLOR_YELLOW, 0.22)
	CombatFX.spawn_hit_spark(global_position, COLOR_YELLOW, 8, 90.0)
	_dash_direction = Vector2.ZERO
	_dash_hit_enemies.clear()
	if _saved_dash_mask != 0:
		collision_mask = _saved_dash_mask
		_saved_dash_mask = 0
	play_idle_animation()


# =============================================================================
# V (ultimate): BLACK IMITATION — SHADOW NOVA
# =============================================================================
func _use_ultimate() -> bool:
	if is_dashing or not is_skill_ready("ultimate"):
		return false
	if not _can_afford_imitation_hp():
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	_apply_imitation_hp_cost()
	start_cooldown("ultimate", 2.2)
	_play_mimic_activation("MIMIC: SHADOW NOVA", COLOR_BLACK, "mimic_black", "onyx_shadow", 8.0)
	CombatFX.screen_flash(Color(0.35, 0.08, 0.65, 0.35), 0.24)
	CombatFX.spawn_shockwave(global_position, NOVA_RADIUS, Color(0.55, 0.18, 0.95), 0.42, 4.5)
	CombatFX.spawn_shockwave(global_position, NOVA_RADIUS * 0.65, Color(0.12, 0.04, 0.2), 0.32, 3.5)
	CombatFX.spawn_hit_spark(global_position, Color(0.7, 0.35, 1.0), 18, 140.0)
	Camera.shake_camera(10.0, 0.24)
	CombatFX.hitstop(0.045)
	_deal_mimic_aoe(NOVA_RADIUS, NOVA_DAMAGE, COLOR_BLACK, "shadow")
	return true


# =============================================================================
# B (skill_5): PINK IMITATION — BLOSSOM STORM
# =============================================================================
func _use_skill_5() -> bool:
	if is_dashing or not is_skill_ready("skill_5"):
		return false
	if not _can_afford_imitation_hp():
		return false
	if not try_consume_skill_stamina("skill_5"):
		return false
	_apply_imitation_hp_cost()
	start_cooldown("skill_5", 3.5)
	_play_mimic_activation("MIMIC: BLOSSOM", COLOR_PINK, "mimic_pink", "rose_blossom", 10.0)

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
	_deal_mimic_aoe(STORM_RADIUS, STORM_DAMAGE, COLOR_PINK, "bloom")
	return true


# =============================================================================
# PHYSICS & REAL-TIME LOOP (CLOCK UP + RAGE + LIGHTNING DASH)
# =============================================================================
func _physics_process(delta: float) -> void:
	if is_clock_up_active:
		return
	if is_dashing:
		_step_dash(delta)
		if Input.is_action_just_pressed("transform") and current_char:
			_end_dash()
			current_char.transform_back(self)
		return
	super._physics_process(delta)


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


func _process(delta: float) -> void:
	super._process(delta)
	var real_delta := clampf(delta / Engine.time_scale if Engine.time_scale > 0.0 else delta, 0.0, 0.05)

	# Rage Mode berserker scaling (lower HP = higher bonus damage!) & 1 HP/s drain
	if rage_mode and is_instance_valid(current_char):
		if current_char.health <= RAGE_MIN_HEALTH:
			_deactivate_rage_mode()
		else:
			_update_rage_bonus_damage()
			var missing := _get_missing_hp_ratio()
			_pulse_time += real_delta * (8.0 + missing * 8.0)
			var glow := 1.05 + (0.2 + missing * 0.25) * sin(_pulse_time)
			modulate = Color(glow + 0.25 + missing * 0.45, 0.85 - missing * 0.25, 0.78 - missing * 0.28, 1.0)
			_ember_timer -= real_delta
			if _ember_timer <= 0.0:
				_ember_timer = lerpf(0.075, 0.032, missing)
				var offset := Vector2(randf_range(-10, 10), randf_range(-4, 8))
				var ember_col := Color(1.0, randf_range(0.2, 0.65 - missing * 0.3), 0.08)
				CombatFX.spawn_aura_particle(global_position + offset, ember_col, 34.0 + missing * 22.0, 3.0 + missing * 1.4, 0.45)
			_rage_drain_timer += real_delta
			if _rage_drain_timer >= HEALTH_DRAIN_INTERVAL:
				_rage_drain_timer = 0.0
				current_char.health = maxf(1.0, current_char.health - HEALTH_DRAIN_AMOUNT)
				current_char.reset_health_regen_delay()
				current_char.health_changed.emit(current_char.health, BaseCharacter.MAX_HEALTH)

	# Clock Up real-time movement & stamina drain
	if not is_clock_up_active or _is_forced_detransforming:
		return
	drain_stamina(CLOCK_UP_STAMINA_DRAIN_PER_SEC * real_delta)
	if _is_forced_detransforming or not is_clock_up_active:
		return

	_process_clock_up_realtime(real_delta)

	_trail_timer -= real_delta
	if _trail_timer <= 0.0 and velocity.length() > 10.0 and _last_trail_pos.distance_to(global_position) >= 8.0:
		_trail_timer = TRAIL_INTERVAL
		_spawn_time_trail(velocity.normalized())
		_last_trail_pos = global_position


func _process_clock_up_realtime(real_delta: float) -> void:
	if _combo_reset_timer > 0.0:
		_combo_reset_timer = maxf(0.0, _combo_reset_timer - real_delta)
		if _combo_reset_timer <= 0.0:
			combo_step = 0
	if _dodge_cd_timer > 0.0:
		_dodge_cd_timer = maxf(0.0, _dodge_cd_timer - real_delta)
	if _burst_dash_cd_timer > 0.0:
		_burst_dash_cd_timer = maxf(0.0, _burst_dash_cd_timer - real_delta)
	if _parry_cd_timer > 0.0:
		_parry_cd_timer = maxf(0.0, _parry_cd_timer - real_delta)

	if is_dashing:
		_step_dash(real_delta)
		if Input.is_action_just_pressed("transform") and current_char:
			_end_dash()
			current_char.transform_back(self)
		return

	if not can_move or ShopUI.is_open():
		velocity = Vector2.ZERO
		if not is_attacking and not is_using_item and not _is_playing_skill_anim:
			play_idle_animation()
		return

	if is_parrying:
		_parry_timer -= real_delta
		velocity = Vector2.ZERO
		if _parry_timer <= 0.0:
			is_parrying = false
			modulate = Color.WHITE
			play_idle_animation()
		return

	if is_burst_dashing:
		_burst_dash_timer -= real_delta
		_burst_dash_fx_timer -= real_delta
		velocity = _burst_dash_dir * BURST_DASH_SPEED
		move_and_collide(velocity * real_delta)
		if _burst_dash_fx_timer <= 0.0:
			_burst_dash_fx_timer = 0.042
			_spawn_dodge_afterimage()
		if _burst_dash_timer <= 0.0:
			is_burst_dashing = false
			if _burst_dash_saved_mask != 0:
				collision_mask = _burst_dash_saved_mask
				_burst_dash_saved_mask = 0
			play_idle_animation()
		return

	if is_dodging:
		_dodge_timer -= real_delta
		velocity = _dodge_dir * DODGE_SPEED
		move_and_collide(velocity * real_delta)
		if _dodge_timer <= 0.0:
			is_dodging = false
			play_idle_animation()
		return

	if is_using_item:
		velocity = Vector2.ZERO
		return

	if Input.is_action_just_pressed("parry") and _try_parry():
		return
	if Input.is_action_just_pressed("dash") and _try_burst_dash():
		return
	if Input.is_action_just_pressed("dodge") and _try_dodge():
		return
	if handle_special_input():
		return
	if is_attacking:
		velocity = Vector2.ZERO
		return
	if can_attack() and Input.is_action_just_pressed("attack"):
		_start_attack()
		return

	var input_vector := get_input_vector()
	var direction := get_direction_from_vector(input_vector)
	var spd := super.calculate_speed()
	velocity = input_vector * spd

	if direction == Direction.IDLE:
		play_idle_animation()
	else:
		last_direction = direction
		play_walk_animation(direction)
		var motion := velocity * real_delta
		var col := move_and_collide(motion)
		if col:
			move_and_collide(col.get_remainder().slide(col.get_normal()))


func _spawn_time_trail(move_dir: Vector2) -> void:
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
	ghost.modulate = Color(0.25, 0.85, 1.0, 0.55)
	ghost.z_as_relative = false
	ghost.z_index = -1
	get_parent().add_child(ghost)
	ghost.global_transform = animated_sprite.global_transform
	ghost.global_position -= move_dir.normalized() * 8.0

	var tween := ghost.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_callback(ghost.queue_free)


func _spawn_dash_after_image() -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var after_image := Sprite2D.new()
	after_image.texture = animated_sprite.sprite_frames.get_frame_texture(
		animated_sprite.animation,
		animated_sprite.get_frame()
	)
	after_image.flip_h = animated_sprite.flip_h
	after_image.offset = animated_sprite.offset
	after_image.centered = animated_sprite.centered
	after_image.modulate = AFTER_IMAGE_COLOR
	after_image.z_as_relative = false
	after_image.z_index = -1
	get_parent().add_child(after_image)
	after_image.global_transform = animated_sprite.global_transform
	after_image.global_position -= _dash_direction.normalized() * 8.0

	var tween := after_image.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(after_image, "modulate:a", 0.0, AFTER_IMAGE_LIFETIME)
	tween.tween_callback(after_image.queue_free)
