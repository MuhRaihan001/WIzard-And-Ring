extends BaseForm
class_name YellowForm
## Topaz (Yellow Ring) — High-Speed Lightning Striker.
## Z: Lightning Dash | X: Thunder Bolt | C: Volt Surge | V: Thunder God Storm

const DASH_SPEED: float = 420.0
const DASH_DURATION: float = 0.2
const DASH_COOLDOWN: float = 0.9
const DASH_DAMAGE: float = 22.0
const DASH_HIT_RADIUS: float = 26.0

const AFTER_IMAGE_INTERVAL: float = 0.03
const AFTER_IMAGE_LIFETIME: float = 0.22
const AFTER_IMAGE_COLOR: Color = Color(1.0, 0.92, 0.15, 0.65)

var is_dashing: bool = false
var dash_timer: float = 0.0
var dash_direction: Vector2 = Vector2.ZERO
var after_image_timer: float = 0.0

var _saved_collision_mask: int = 0
var _dash_start_pos: Vector2 = Vector2.ZERO
var _last_after_image_pos: Vector2 = Vector2.ZERO
var _dash_hit_enemies: Array[BaseEnemy] = []


func get_theme_color() -> Color:
	return Color(1.0, 0.9, 0.15)


func get_element_type() -> String:
	return "lightning"


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Dash",
		"skill_2": "Thunder",
		"skill_3": "Volt Surge",
		"ultimate": "God Storm",
	}


func play_transform_activation() -> void:
	super.play_transform_activation()
	CombatFX.spawn_lightning(global_position + Vector2(-12, -140), global_position, get_theme_color(), 0.32)
	CombatFX.spawn_lightning(global_position + Vector2(14, -130), global_position, Color.WHITE, 0.24)


func on_form_exit() -> void:
	if is_dashing:
		_end_dash()
	super.on_form_exit()


# Z: Lightning Dash
func _use_skill_1() -> bool:
	if is_dashing or not is_skill_ready("skill_1"):
		return false
	if not try_consume_skill_stamina("skill_1"):
		return false
	start_cooldown("skill_1", DASH_COOLDOWN)
	_start_dash()
	return true


# X: Thunder Bolt (calls down sky lightning onto up to 3 nearby enemies + chain!)
func _use_skill_2() -> bool:
	if is_dashing or not is_skill_ready("skill_2"):
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	start_cooldown("skill_2", 2.2)
	play_skill_activation("THUNDER BOLT", 7.0, "skill_2", "topaz_thunder")
	var enemies := get_nearby_enemies(150.0)
	var prev_pos := global_position
	var hit_count := 0
	for e in enemies:
		if hit_count >= 3:
			break
		CombatFX.spawn_lightning(e.global_position + Vector2(randf_range(-10, 10), -135), e.global_position, get_theme_color(), 0.28)
		CombatFX.spawn_lightning(prev_pos, e.global_position, Color.WHITE, 0.2)
		var kb := (e.global_position - global_position).normalized()
		e.take_damage(24.0, kb, get_theme_color(), false)
		prev_pos = e.global_position
		hit_count += 1
	if hit_count == 0:
		var strike_pos := global_position + get_facing_vector() * 55.0
		CombatFX.spawn_lightning(strike_pos + Vector2(0, -135), strike_pos, get_theme_color(), 0.28)
		CombatFX.spawn_shockwave(strike_pos, 36.0, get_theme_color(), 0.26, 3.0)
	Camera.shake_camera(6.5, 0.16)
	return true


# C: Volt Surge (8 radial lightning bolts + shockwave)
func _use_skill_3() -> bool:
	if is_dashing or not is_skill_ready("skill_3"):
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	start_cooldown("skill_3", 3.5)
	play_skill_activation("VOLT SURGE", 9.0, "skill_3", "topaz_thunder")
	for i in range(8):
		var ang := float(i) * (TAU / 8.0)
		var end_pos := global_position + Vector2(cos(ang), sin(ang)) * 78.0
		CombatFX.spawn_lightning(global_position, end_pos, get_theme_color(), 0.26)
	CombatFX.spawn_shockwave(global_position, 82.0, get_theme_color(), 0.36, 4.0)
	CombatFX.spawn_hit_spark(global_position, Color.WHITE, 16, 130.0)
	Camera.shake_camera(8.5, 0.2)
	deal_aoe_damage(82.0, 28.0, get_theme_color())
	return true


# V: ULTIMATE — Thunder God Storm (rapid sky lightning storm!)
func _use_ultimate() -> bool:
	if is_dashing or not is_skill_ready("ultimate"):
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	start_cooldown("ultimate", 9.0)
	_cast_thunder_god_storm()
	return true


func _cast_thunder_god_storm() -> void:
	await play_ultimate_activation("THUNDER GOD STORM", "topaz_storm")
	var enemies := get_nearby_enemies(170.0)
	for i in range(6):
		var strike_pos: Vector2
		if i < enemies.size() and is_instance_valid(enemies[i]) and enemies[i].is_alive():
			strike_pos = enemies[i].global_position
		else:
			var ang := float(i) * (TAU / 6.0)
			strike_pos = global_position + Vector2(cos(ang), sin(ang)) * randf_range(32.0, 88.0)
		CombatFX.spawn_lightning(strike_pos + Vector2(randf_range(-16, 16), -150), strike_pos, get_theme_color(), 0.3)
		CombatFX.spawn_shockwave(strike_pos, 46.0, get_theme_color(), 0.3, 3.5)
		Camera.shake_camera(7.0, 0.14)
		await get_tree().create_timer(0.08, true, false, true).timeout

	CombatFX.screen_flash(Color(1.0, 0.96, 0.5, 0.55), 0.3)
	CombatFX.spawn_shockwave(global_position, 125.0, get_theme_color(), 0.48, 5.0)
	Camera.shake_camera(14.0, 0.3)
	CombatFX.hitstop(0.075)
	deal_aoe_damage(125.0, 62.0, get_theme_color(), true)


func _physics_process(delta: float) -> void:
	if is_dashing:
		dash_timer -= delta
		after_image_timer -= delta

		velocity = dash_direction * DASH_SPEED
		move_and_slide()

		for enemy in get_nearby_enemies(DASH_HIT_RADIUS):
			if enemy not in _dash_hit_enemies:
				_dash_hit_enemies.append(enemy)
				enemy.take_damage(DASH_DAMAGE, dash_direction, get_theme_color(), false)
				CombatFX.spawn_lightning(global_position, enemy.global_position, get_theme_color(), 0.2)

		if after_image_timer <= 0.0 and _last_after_image_pos.distance_to(global_position) >= 6.0:
			_spawn_after_image()
			_last_after_image_pos = global_position
			after_image_timer = AFTER_IMAGE_INTERVAL

		if dash_timer <= 0.0:
			_end_dash()

		if Input.is_action_just_pressed("transform") and current_char:
			_end_dash()
			current_char.transform_back(self)
		return

	super._physics_process(delta)


func _start_dash() -> void:
	is_dashing = true
	dash_timer = DASH_DURATION
	after_image_timer = 0.0
	_dash_start_pos = global_position
	_last_after_image_pos = global_position
	_dash_hit_enemies.clear()

	_saved_collision_mask = collision_mask
	collision_mask = 1 << 0

	var input_vector := get_input_vector()
	dash_direction = input_vector.normalized() if input_vector != Vector2.ZERO else get_facing_vector()

	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("activate"):
		animated_sprite.play("activate")
		animated_sprite.flip_h = dash_direction.x < 0.0

	SFX.play("topaz_dash", 0.5, 0.05)
	CombatFX.spawn_shockwave(global_position, 28.0, get_theme_color(), 0.2, 2.5)
	CombatFX.spawn_hit_spark(global_position, get_theme_color(), 8, 95.0)
	Camera.shake_camera(4.5, 0.12)


func _end_dash() -> void:
	is_dashing = false
	CombatFX.spawn_lightning(_dash_start_pos, global_position, get_theme_color(), 0.22)
	CombatFX.spawn_hit_spark(global_position, get_theme_color(), 8, 90.0)
	dash_direction = Vector2.ZERO
	_dash_hit_enemies.clear()
	if _saved_collision_mask != 0:
		collision_mask = _saved_collision_mask
		_saved_collision_mask = 0
	play_idle_animation()


func _spawn_after_image() -> void:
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
	after_image.global_position -= dash_direction.normalized() * 8.0

	var tween := after_image.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(after_image, "modulate:a", 0.0, AFTER_IMAGE_LIFETIME)
	tween.tween_callback(after_image.queue_free)
