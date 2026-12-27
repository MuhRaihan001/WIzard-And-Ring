extends BaseCharacter
class_name BaseForm
## Base class for all transformation forms (Ruby, Sapphire, Topaz, Onyx, Rose, Mecha).
##
## Provides unified 4-skill input routing (`skill_1` Z, `skill_2` X, `skill_3` C, `ultimate` V),
## real-time cooldown tracking, `"activate"` sprite animations, AoE/line damage helpers,
## and automatic Form Break (30% HP revert to human form on lethal damage).

const FORM_SPEED: float = 150.0
const FORM_RUN_BONUS: float = 70.0
const FORM_STAMINA_REGEN_RATE: float = 8.0

const DEFAULT_SKILL_STAMINA_COSTS: Dictionary = {
	"skill_1": 15.0,
	"skill_2": 20.0,
	"skill_3": 25.0,
	"ultimate": 40.0,
	"skill_5": 20.0,
}

var current_char: BaseCharacter = null
var _is_forced_detransforming: bool = false
var _pending_stamina_depletion: bool = false
var _is_playing_skill_anim: bool = false
var _stamina_notice_cooldown: float = 0.0
var _base_sprite_scale: Vector2 = Vector2.ONE
var _base_sprite_pos: Vector2 = Vector2.ZERO

var skill_cooldowns: Dictionary = {
	"skill_1": 0.0,
	"skill_2": 0.0,
	"skill_3": 0.0,
	"ultimate": 0.0,
	"skill_5": 0.0,
}

var skill_max_cooldowns: Dictionary = {
	"skill_1": 1.0,
	"skill_2": 2.0,
	"skill_3": 3.5,
	"ultimate": 9.5,
	"skill_5": 3.5,
}


func _ready() -> void:
	super._ready()
	if animated_sprite:
		_base_sprite_scale = animated_sprite.scale
		_base_sprite_pos = animated_sprite.position
	_set_character_active(false)


func _set_character_active(active: bool) -> void:
	super._set_character_active(active)
	set_process(active)


func _process(delta: float) -> void:
	var real_delta := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	if _stamina_notice_cooldown > 0.0:
		_stamina_notice_cooldown = maxf(0.0, _stamina_notice_cooldown - real_delta)
	for slot in skill_cooldowns:
		if skill_cooldowns[slot] > 0.0:
			skill_cooldowns[slot] = maxf(0.0, skill_cooldowns[slot] - real_delta)

	if _is_forced_detransforming or not is_instance_valid(current_char):
		return

	if _pending_stamina_depletion:
		if not _is_playing_skill_anim:
			_trigger_stamina_depletion()
		return

	if not is_stamina_draining():
		current_char._update_stamina_regen(real_delta, FORM_STAMINA_REGEN_RATE)
	if not is_health_draining():
		current_char._update_health_regen(real_delta, HEALTH_REGEN_RATE)


func _update_stamina_regen(_delta: float, _regen_rate: float) -> void:
	# Handled in BaseForm._process() using real_delta on current_char.
	pass


func _update_health_regen(_delta: float, _regen_rate: float) -> void:
	# Handled in BaseForm._process() using real_delta on current_char.
	pass


func get_stamina_source() -> BaseCharacter:
	if is_instance_valid(current_char):
		return current_char
	return self


## Override to customize per-skill stamina costs for a specific form.
func get_skill_stamina_cost(slot: String) -> float:
	return float(DEFAULT_SKILL_STAMINA_COSTS.get(slot, 15.0))


## Override in forms with continuous stamina drain (e.g., BlueForm Clock Up).
func is_stamina_draining() -> bool:
	return false


## Override in forms with continuous HP drain (e.g., RedForm / MechaForm Rage Mode).
func is_health_draining() -> bool:
	return false


## Override in forms where certain skills require a special state (e.g., Clock Up).
func is_skill_locked(_slot: String) -> bool:
	return false


## Attempts to pay the stamina cost for [param slot].
## Shows floating feedback if stamina is insufficient, and queues detransform if stamina hits 0.
func try_consume_skill_stamina(slot: String) -> bool:
	if _is_forced_detransforming:
		return false
	var cost := get_skill_stamina_cost(slot)
	if cost <= 0.0:
		return true
	var src := get_stamina_source()
	if src.stamina < cost:
		_show_stamina_notice("LOW STAMINA!", Color(1.0, 0.72, 0.25))
		return false
	consume_stamina(cost)
	if src.stamina <= 0.0:
		_pending_stamina_depletion = true
	return true


## Continuously drains stamina (e.g. per-second drain). Reverts to normal form when depleted.
func drain_stamina(amount: float) -> void:
	if amount <= 0.0 or _is_forced_detransforming:
		return
	consume_stamina(amount, true)
	if get_stamina_source().stamina <= 0.0:
		_pending_stamina_depletion = true
		if not _is_playing_skill_anim:
			_trigger_stamina_depletion()


func _show_stamina_notice(text: String, color: Color) -> void:
	if _stamina_notice_cooldown > 0.0:
		return
	_stamina_notice_cooldown = 0.45
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), text, color)


## Override to return display names for the skill slots shown on the Skill HUD.
func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Skill 1",
		"skill_2": "Skill 2",
		"skill_3": "Skill 3",
		"ultimate": "Ultimate",
	}


## Override to tint individual skill slot accents on the Skill HUD.
func get_skill_slot_color(_slot: String) -> Color:
	return get_theme_color()


func is_skill_ready(slot: String) -> bool:
	return float(skill_cooldowns.get(slot, 0.0)) <= 0.0


func start_cooldown(slot: String, duration: float) -> void:
	skill_cooldowns[slot] = duration
	skill_max_cooldowns[slot] = maxf(0.1, duration)


func get_cooldown_ratio(slot: String) -> float:
	var max_cd: float = maxf(0.1, float(skill_max_cooldowns.get(slot, 1.0)))
	return clampf(float(skill_cooldowns.get(slot, 0.0)) / max_cd, 0.0, 1.0)


func on_form_enter() -> void:
	_is_forced_detransforming = false
	_pending_stamina_depletion = false
	_is_playing_skill_anim = false
	_stamina_notice_cooldown = 0.0
	for slot in skill_cooldowns:
		skill_cooldowns[slot] = 0.0
	if animated_sprite:
		animated_sprite.scale = _base_sprite_scale
		animated_sprite.position = _base_sprite_pos


func on_form_exit() -> void:
	_is_playing_skill_anim = false
	_pending_stamina_depletion = false
	if animated_sprite:
		animated_sprite.scale = _base_sprite_scale
		animated_sprite.position = _base_sprite_pos
	modulate = Color.WHITE
	set_bonus_damage(0.0)


## Plays the form's dramatic armor-materializing transformation animation upon transforming.
func play_transform_activation() -> void:
	if not animated_sprite:
		return
	var theme := get_theme_color()
	_is_playing_skill_anim = true
	animated_sprite.flip_h = false
	animated_sprite.position = _base_sprite_pos
	animated_sprite.scale = _base_sprite_scale

	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("transform_in"):
		animated_sprite.play("transform_in")
		CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 28.0, theme, 1.15)
		var tween := create_tween()
		tween.set_ignore_time_scale(true)
		tween.tween_interval(0.88)
		tween.tween_callback(func() -> void:
			CombatFX.spawn_shockwave(global_position, 54.0, theme, 0.36, 3.5)
			CombatFX.spawn_hit_spark(global_position, theme.lightened(0.25), 14, 115.0)
			Camera.shake_camera(7.5, 0.18)
		)
		tween.tween_interval(0.36)
		tween.tween_callback(func() -> void:
			_is_playing_skill_anim = false
			if visible and not is_attacking:
				play_idle_animation()
		)
		return

	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("activate"):
		animated_sprite.play("activate")
	else:
		animated_sprite.play("attack_front")

	animated_sprite.scale = _base_sprite_scale * Vector2(0.75, 1.2)
	animated_sprite.position = _base_sprite_pos + Vector2(0, -8.0)
	modulate = Color(theme.r + 1.1, theme.g + 1.1, theme.b + 1.1, 1.0)

	var fallback_tw := create_tween()
	fallback_tw.set_ignore_time_scale(true)
	fallback_tw.set_parallel(true)
	fallback_tw.tween_property(animated_sprite, "scale", _base_sprite_scale * Vector2(1.12, 0.92), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fallback_tw.tween_property(animated_sprite, "position", _base_sprite_pos, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fallback_tw.tween_property(self, "modulate", Color.WHITE, 0.35)
	fallback_tw.chain().tween_property(animated_sprite, "scale", _base_sprite_scale, 0.14).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	fallback_tw.chain().tween_interval(0.22)
	fallback_tw.chain().tween_callback(func() -> void:
		_is_playing_skill_anim = false
		if visible and not is_attacking:
			play_idle_animation()
	)


## Plays a dedicated skill sprite animation (`"activate"`, `"skill_2"`, `"skill_3"`)
## with squash/stretch, glow, magic circle, and themed SFX.
func play_skill_activation(skill_title: String = "", hop_height: float = 8.0, anim_name: String = "activate", sfx_name: String = "skill_cast") -> void:
	if not animated_sprite:
		return
	_is_playing_skill_anim = true
	velocity = Vector2.ZERO
	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation(anim_name):
		animated_sprite.play(anim_name)
		animated_sprite.flip_h = (anim_name == "skill_2" and last_direction == Direction.LEFT)
	elif animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("activate"):
		animated_sprite.play("activate")
		animated_sprite.flip_h = false
	else:
		play_attack_animation()

	var theme := get_theme_color()
	if sfx_name != "":
		SFX.play(sfx_name, 0.5, 0.05)
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 22.0, theme, 0.45)
	if skill_title != "":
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
		if visible and not is_attacking:
			play_idle_animation()
	)


## Plays a cinematic Ultimate activation (Cut-In banner + pillar + double magic circle + zoom punch).
## Awaitable: resolves right at the moment of impact (~0.32s).
func play_ultimate_activation(ult_title: String, sfx_name: String = "ultimate") -> void:
	if not animated_sprite:
		return
	_is_playing_skill_anim = true
	velocity = Vector2.ZERO
	if is_instance_valid(current_char):
		current_char.grant_invulnerability(0.9)

	var theme := get_theme_color()
	if animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("ultimate"):
		animated_sprite.play("ultimate")
		animated_sprite.flip_h = false
	elif animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("activate"):
		animated_sprite.play("activate")
	else:
		animated_sprite.play("attack_front")

	CombatFX.spawn_ultimate_cutin(name, ult_title, theme)
	BGM.duck(-6.0, 0.9)
	if sfx_name != "":
		SFX.play(sfx_name, 2.0, 0.02)
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 44.0, theme, 0.9)
	CombatFX.spawn_transform_pillar(global_position, theme, 0.55)
	CombatFX.screen_flash(Color(theme.r, theme.g, theme.b, 0.45), 0.3)
	Camera.set_zoom(Camera.default_zoom * 1.25, true, 0.18)

	modulate = Color(theme.r + 1.2, theme.g + 1.2, theme.b + 1.2, 1.0)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "position", _base_sprite_pos + Vector2(0, -14.0), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(animated_sprite, "scale", _base_sprite_scale * Vector2(1.22, 1.22), 0.18)
	await tween.finished

	var land := create_tween()
	land.set_ignore_time_scale(true)
	land.set_parallel(true)
	land.tween_property(animated_sprite, "position", _base_sprite_pos, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	land.tween_property(animated_sprite, "scale", _base_sprite_scale, 0.16)
	land.tween_property(self, "modulate", Color.WHITE, 0.25)
	Camera.return_camera_to_normal_state(true, 0.3)
	await land.finished
	_is_playing_skill_anim = false
	if visible and not is_attacking:
		play_idle_animation()


func can_attack() -> bool:
	return true


func can_run() -> bool:
	return true


func _set_current_char(character: CharacterBody2D) -> void:
	current_char = character as BaseCharacter


## Routes damage taken while transformed directly to the host character's HP pool.
## If lethal damage is taken while transformed, shatters the form and reverts to human form at 30% HP!
func take_damage(amount: float) -> void:
	if _is_forced_detransforming or amount <= 0.0:
		return

	if is_instance_valid(current_char):
		if current_char.is_invulnerable:
			return
		current_char.global_position = global_position
		if current_char.health - amount <= 0.0:
			_trigger_form_break()
			return
		current_char.take_damage(amount)
		_flash_hurt()
	else:
		super.take_damage(amount)


func _trigger_form_break() -> void:
	_is_forced_detransforming = true
	var host := current_char
	SFX.play("stagger", 2.0, 0.02)

	CombatFX.hitstop(0.08)
	CombatFX.screen_flash(Color(1.0, 0.25, 0.25, 0.45), 0.3)
	CombatFX.spawn_shockwave(global_position, 58.0, get_theme_color(), 0.38, 4.0)
	CombatFX.spawn_hit_spark(global_position, get_theme_color(), 18, 135.0)
	CombatFX.spawn_damage_number(global_position, int(round(BaseCharacter.MAX_HEALTH * 0.3)), Color(1.0, 0.65, 0.2), true, "BREAK! ")

	host.health = BaseCharacter.MAX_HEALTH * 0.30
	host.health_changed.emit(host.health, BaseCharacter.MAX_HEALTH)
	host.grant_invulnerability(1.4)

	await host.transform_back(self)
	_is_forced_detransforming = false


func _trigger_stamina_depletion() -> void:
	if _is_forced_detransforming or not is_instance_valid(current_char):
		return
	_pending_stamina_depletion = false

	# Stop stamina-draining states (e.g. BlueForm Clock Up) without reverting to human form!
	on_stamina_depleted()

	CombatFX.screen_flash(Color(1.0, 0.75, 0.25, 0.25), 0.22)
	CombatFX.spawn_shockwave(global_position, 44.0, Color(1.0, 0.8, 0.3), 0.3, 2.5)
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.85, 0.4), 10, 95.0)
	CombatFX.spawn_floating_title(global_position + Vector2(0, -24), "STAMINA HABIS!", Color(1.0, 0.72, 0.25))


## Override in subclasses to cleanly stop active stamina-draining abilities when stamina hits 0.
func on_stamina_depleted() -> void:
	pass


func add_health(amount: float) -> void:
	if is_instance_valid(current_char):
		current_char.global_position = global_position
		current_char.add_health(amount)
	else:
		super.add_health(amount)


func is_alive() -> bool:
	if is_instance_valid(current_char):
		return current_char.is_alive()
	return super.is_alive()


func handle_special_input() -> bool:
	if _is_playing_skill_anim:
		velocity = Vector2.ZERO
		return true
	if Input.is_action_just_pressed("transform") and current_char:
		current_char.transform_back(self)
		return true
	if Input.is_action_just_pressed("skill_1") and _use_skill_1():
		return true
	if Input.is_action_just_pressed("skill_2") and _use_skill_2():
		return true
	if Input.is_action_just_pressed("skill_3") and _use_skill_3():
		return true
	if Input.is_action_just_pressed("ultimate") and _use_ultimate():
		return true
	if Input.is_action_just_pressed("skill_5") and _use_skill_5():
		return true
	return false


## Virtual skill hooks — override in each form subclass.
func _use_skill_1() -> bool:
	return false


func _use_skill_2() -> bool:
	return false


func _use_skill_3() -> bool:
	return false


func _use_ultimate() -> bool:
	return false


func _use_skill_5() -> bool:
	return false


func calculate_speed() -> float:
	var total_speed := FORM_SPEED
	if Input.is_action_pressed("run") and can_run():
		total_speed += FORM_RUN_BONUS
	return total_speed


## Deals AoE skill damage & knockback to all enemies within [param radius].
func deal_aoe_damage(
	radius: float,
	damage: float,
	hit_color: Color = Color.WHITE,
	is_crit: bool = false
) -> int:
	var enemies := get_nearby_enemies(radius)
	var elem := get_element_type()
	var poise_dmg := 28.0 if is_crit else 18.0
	for enemy in enemies:
		var kb := (enemy.global_position - global_position).normalized()
		enemy.take_damage(damage, kb, hit_color, is_crit, elem, poise_dmg)
	return enemies.size()


## Deals damage to all enemies along a directional beam/line segment.
func deal_line_damage(
	origin: Vector2,
	direction: Vector2,
	length: float,
	half_width: float,
	damage: float,
	hit_color: Color = Color.WHITE,
	is_crit: bool = false
) -> int:
	var dir := direction.normalized()
	var elem := get_element_type()
	var poise_dmg := 34.0 if is_crit else 22.0
	var count := 0
	for enemy in get_nearby_enemies(length + half_width):
		var rel := enemy.global_position - origin
		var proj := rel.dot(dir)
		if proj >= -10.0 and proj <= length + 10.0:
			var perp := absf(rel.cross(dir))
			if perp <= half_width:
				enemy.take_damage(damage, dir, hit_color, is_crit, elem, poise_dmg)
				count += 1
	return count
