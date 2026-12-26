extends BaseForm
class_name BlueForm
## Sapphire (Blue Ring) — Time & Frost Specialist.
## Z: Clock Up | X: Chrono Shards | C: Time Pulse | V: Absolute Zero

const CLOCK_UP_TIME_SCALE: float = 0.15
const CLOCK_UP_STAMINA_DRAIN_PER_SEC: float = 10.0
const TRAIL_INTERVAL: float = 0.055

var is_clock_up_active: bool = false
var _trail_timer: float = 0.0
var _last_trail_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	super._ready()
	process_mode = Node.PROCESS_MODE_ALWAYS


func get_theme_color() -> Color:
	return Color(0.2, 0.85, 1.0)


func get_element_type() -> String:
	return "ice"


func get_skill_names() -> Dictionary:
	return {
		"skill_1": "Clock Up",
		"skill_2": "Shards",
		"skill_3": "Time Pulse",
		"ultimate": "Zero",
	}


func get_skill_stamina_cost(slot: String) -> float:
	match slot:
		"skill_1":
			return 0.0 if is_clock_up_active else 10.0
		"skill_2":
			return 15.0
		"skill_3":
			return 25.0
		"ultimate":
			return 35.0
		_:
			return super.get_skill_stamina_cost(slot)


func is_stamina_draining() -> bool:
	return is_clock_up_active


func is_skill_locked(slot: String) -> bool:
	return (slot in ["skill_2", "skill_3", "ultimate"]) and not is_clock_up_active


func play_transform_activation() -> void:
	super.play_transform_activation()
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 40.0, Color(0.2, 0.9, 1.0), 0.8)


func on_form_exit() -> void:
	_reset_clock_up()
	super.on_form_exit()


# Z: Clock Up
func _use_skill_1() -> bool:
	if is_clock_up_active:
		_deactivate_clock_up()
	else:
		if not try_consume_skill_stamina("skill_1"):
			return false
		_activate_clock_up()
	return true


# X: Chrono Shards (3 piercing cyan ice shards — Clock Up only)
func _use_skill_2() -> bool:
	if not is_clock_up_active:
		_show_stamina_notice("CLOCK UP ONLY!", get_theme_color())
		return false
	if not is_skill_ready("skill_2"):
		return false
	if not try_consume_skill_stamina("skill_2"):
		return false
	start_cooldown("skill_2", 1.8)
	play_skill_activation("CHRONO SHARDS", 5.0, "skill_2")
	var base_dir := get_facing_vector()
	for angle_deg in [-12.0, 0.0, 12.0]:
		var dir := base_dir.rotated(deg_to_rad(angle_deg))
		CombatFX.spawn_projectile(global_position + dir * 10.0, dir, 270.0, Color(0.25, 0.9, 1.0), 15.0, 4.5, true, 0.9)
	Camera.shake_camera(3.5, 0.1)
	return true


# C: Time Pulse (expanding clock shockwave knockback — Clock Up only)
func _use_skill_3() -> bool:
	if not is_clock_up_active:
		_show_stamina_notice("CLOCK UP ONLY!", get_theme_color())
		return false
	if not is_skill_ready("skill_3"):
		return false
	if not try_consume_skill_stamina("skill_3"):
		return false
	start_cooldown("skill_3", 3.8)
	play_skill_activation("TIME PULSE", 7.0, "skill_3")
	CombatFX.spawn_magic_circle(global_position + Vector2(0, 6), 54.0, Color(0.2, 0.9, 1.0), 0.65)
	CombatFX.spawn_shockwave(global_position, 90.0, Color(0.25, 0.88, 1.0), 0.4, 4.0)
	CombatFX.spawn_hit_spark(global_position, Color(0.75, 0.98, 1.0), 14, 120.0)
	Camera.shake_camera(7.5, 0.2)
	deal_aoe_damage(90.0, 26.0, get_theme_color())
	return true


# V: ULTIMATE — Absolute Zero (8 radial frost beams + massive crystal shockwave — Clock Up only)
func _use_ultimate() -> bool:
	if not is_clock_up_active:
		_show_stamina_notice("CLOCK UP ONLY!", get_theme_color())
		return false
	if not is_skill_ready("ultimate"):
		return false
	if not try_consume_skill_stamina("ultimate"):
		return false
	start_cooldown("ultimate", 9.5)
	_cast_absolute_zero()
	return true


func _cast_absolute_zero() -> void:
	await play_ultimate_activation("ABSOLUTE ZERO")
	CombatFX.screen_flash(Color(0.55, 0.95, 1.0, 0.55), 0.35)
	CombatFX.spawn_shockwave(global_position, 132.0, Color(0.2, 0.88, 1.0), 0.52, 5.5)
	CombatFX.spawn_shockwave(global_position, 88.0, Color.WHITE, 0.38, 3.5)
	for i in range(8):
		var ang := float(i) * (TAU / 8.0)
		var dir := Vector2(cos(ang), sin(ang))
		CombatFX.spawn_beam(global_position, dir, 130.0, Color(0.3, 0.92, 1.0), 10.0, 0.38)
	CombatFX.spawn_hit_spark(global_position, Color(0.75, 0.98, 1.0), 24, 165.0)
	Camera.shake_camera(14.0, 0.32)
	CombatFX.hitstop(0.08)
	deal_aoe_damage(132.0, 60.0, get_theme_color(), true)


func _activate_clock_up() -> void:
	if is_clock_up_active:
		return
	is_clock_up_active = true
	_trail_timer = 0.0
	_last_trail_pos = global_position
	Engine.time_scale = CLOCK_UP_TIME_SCALE
	if animated_sprite:
		animated_sprite.speed_scale = 1.0 / CLOCK_UP_TIME_SCALE

	play_skill_activation("CLOCK UP", 5.0)
	CombatFX.screen_flash(Color(0.3, 0.9, 1.0, 0.4), 0.25)
	CombatFX.set_screen_tint(Color(0.05, 0.35, 0.55, 0.22), 0.25)
	CombatFX.spawn_shockwave(global_position, 90.0, Color(0.2, 0.85, 1.0), 0.42, 4.0)
	CombatFX.spawn_shockwave(global_position, 52.0, Color.WHITE, 0.3, 2.5)
	CombatFX.spawn_hit_spark(global_position, Color(0.4, 0.95, 1.0), 14, 120.0)
	Camera.shake_camera(6.0, 0.18)


func _deactivate_clock_up() -> void:
	if not is_clock_up_active:
		return
	_reset_clock_up()
	CombatFX.screen_flash(Color(0.75, 0.95, 1.0, 0.35), 0.2)
	CombatFX.spawn_shockwave(global_position, 64.0, Color(0.4, 0.9, 1.0), 0.3, 3.0)
	TextBox.say(name, "Clock Over")


func _reset_clock_up() -> void:
	is_clock_up_active = false
	Engine.time_scale = 1.0
	CombatFX.set_screen_tint(Color(0, 0, 0, 0), 0.2)
	if animated_sprite:
		animated_sprite.speed_scale = 1.0


func _process(delta: float) -> void:
	super._process(delta)
	if not is_clock_up_active or _is_forced_detransforming:
		return
	var real_delta := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	drain_stamina(CLOCK_UP_STAMINA_DRAIN_PER_SEC * real_delta)
	if _is_forced_detransforming:
		return

	_trail_timer -= real_delta
	if _trail_timer <= 0.0 and velocity.length() > 10.0 and _last_trail_pos.distance_to(global_position) >= 8.0:
		_trail_timer = TRAIL_INTERVAL
		_spawn_time_trail(velocity.normalized())
		_last_trail_pos = global_position


func _spawn_time_trail(move_dir: Vector2) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var ghost := Sprite2D.new()
	ghost.texture = animated_sprite.sprite_frames.get_frame_texture(
		animated_sprite.animation,
		animated_sprite.get_frame()
	)
	ghost.global_transform = animated_sprite.global_transform
	ghost.global_position -= move_dir * 8.0
	ghost.flip_h = animated_sprite.flip_h
	ghost.offset = animated_sprite.offset
	ghost.centered = animated_sprite.centered
	ghost.modulate = Color(0.25, 0.85, 1.0, 0.55)
	ghost.z_as_relative = false
	ghost.z_index = -1
	get_parent().add_child(ghost)

	var tween := ghost.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_callback(ghost.queue_free)


func calculate_speed() -> float:
	var spd := super.calculate_speed()
	if is_clock_up_active:
		spd /= CLOCK_UP_TIME_SCALE
	return spd
