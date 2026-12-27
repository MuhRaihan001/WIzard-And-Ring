extends CharacterBody2D
class_name BaseCharacter
## Base class for all playable characters (e.g., Han, Reinhard) and [BaseForm]s.
##
## Handles 4-directional movement, running, attacking, health/damage,
## dialog locking, and transformation sequences.

const SPEED: float = 100.0
const RUN_BONUS: float = 50.0
const MAX_HEALTH: float = 100.0
const HEALTH_REGEN_RATE: float = 4.0
const HEALTH_REGEN_DELAY: float = 4.5
const MAX_STAMINA: float = 100.0
const STAMINA_REGEN_RATE: float = 18.0
const STAMINA_REGEN_DELAY: float = 0.75
const MIN_TRANSFORM_STAMINA: float = 10.0
const DODGE_STAMINA_COST: float = 18.0
const DODGE_SPEED: float = 310.0
const DODGE_DURATION: float = 0.18
const DODGE_COOLDOWN: float = 0.52
const BURST_DASH_STAMINA_COST: float = 16.0
const BURST_DASH_SPEED: float = 390.0
const BURST_DASH_DURATION: float = 0.22
const BURST_DASH_COOLDOWN: float = 0.62
const PARRY_STAMINA_COST: float = 10.0
const PARRY_WINDOW: float = 0.26
const PARRY_COOLDOWN: float = 0.65
const PARRY_STAMINA_REWARD: float = 30.0
const PARRY_COUNTER_DAMAGE: float = 22.0
const PARRY_POISE_DAMAGE: float = 70.0
const BASE_DAMAGE: float = 15.0

const TRANSFORM_SHAKE_STRENGTH: float = 15.0
const TRANSFORM_SHAKE_DURATION: float = 0.4
const TRANSFORM_ZOOM_SCALE: Vector2 = Vector2(2.5, 2.5)
const TRANSFORM_ZOOM_IN_TIME: float = 0.5
const TRANSFORM_ZOOM_HOLD_TIME: float = 0.8

const TRANSFORM_BACK_SHAKE_STRENGTH: float = 12.0
const TRANSFORM_BACK_SHAKE_DURATION: float = 0.3

enum Direction { DOWN, UP, LEFT, RIGHT, IDLE }

signal radius_range
signal damage_trigger(total_damage: float)
signal health_changed(current_health: float, max_health: float)
signal stamina_changed(current_stamina: float, max_stamina: float)
signal died

var is_attacking: bool = false
var is_using_item: bool = false
var is_dodging: bool = false
var _dodge_timer: float = 0.0
var _dodge_cd_timer: float = 0.0
var _dodge_dir: Vector2 = Vector2.ZERO
var is_burst_dashing: bool = false
var _burst_dash_timer: float = 0.0
var _burst_dash_cd_timer: float = 0.0
var _burst_dash_dir: Vector2 = Vector2.ZERO
var _burst_dash_fx_timer: float = 0.0
var _burst_dash_saved_mask: int = 0
var is_parrying: bool = false
var _parry_timer: float = 0.0
var _parry_cd_timer: float = 0.0
var can_move: bool = true
var can_transform: bool = false
var is_transformed: bool = false
var current_form: CharacterBody2D = null
var last_direction: Direction = Direction.DOWN
var health: float = MAX_HEALTH
var _health_regen_delay_timer: float = 0.0
var stamina: float = MAX_STAMINA
var _stamina_regen_delay_timer: float = 0.0
var bonus_damage: float = 0.0
var is_invulnerable: bool = false
var combo_step: int = 0
var _combo_reset_timer: float = 0.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D
@onready var change_character: Control = get_node_or_null("../change_character")


func _ready() -> void:
	# Standardized collision: Layer 2 (Player), Mask 1 (World) | 3 (NPC)
	collision_layer = 1 << 1
	collision_mask = (1 << 0) | (1 << 2)
	y_sort_enabled = true
	z_index = 0

	if animated_sprite:
		animated_sprite.play("idle_front")
		if not animated_sprite.animation_finished.is_connected(_on_animation_finished):
			animated_sprite.animation_finished.connect(_on_animation_finished)

	if not TextBox.textbox_start.is_connected(_on_textbox_start):
		TextBox.textbox_start.connect(_on_textbox_start)
	if not TextBox.textbox_end.is_connected(_on_textbox_finish):
		TextBox.textbox_end.connect(_on_textbox_finish)

	_character_ready()


## Override in subclasses for character-specific initialization.
func _character_ready() -> void:
	pass


func _on_textbox_start() -> void:
	can_move = false
	velocity = Vector2.ZERO
	if not is_attacking:
		play_idle_animation()


func _on_textbox_finish() -> void:
	can_move = true


func _on_animation_finished() -> void:
	if is_using_item:
		is_using_item = false
		play_idle_animation()
		return
	if is_attacking:
		is_attacking = false
		play_idle_animation()


## Plays a dedicated item-use animation (`"eat_bread"`, `"drink_potion"`, `"use_rune"`, `"equip_weapon"`).
func play_item_animation(anim_name: String) -> bool:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return false
	if not animated_sprite.sprite_frames.has_animation(anim_name):
		return false
	is_using_item = true
	is_attacking = false
	velocity = Vector2.ZERO
	last_direction = Direction.DOWN
	animated_sprite.flip_h = false
	animated_sprite.play(anim_name)
	return true


func play_idle_animation() -> void:
	if not animated_sprite:
		return
	match last_direction:
		Direction.LEFT:
			animated_sprite.play("idle_side")
			animated_sprite.flip_h = _get_side_flip_h(Direction.LEFT)
		Direction.RIGHT:
			animated_sprite.play("idle_side")
			animated_sprite.flip_h = _get_side_flip_h(Direction.RIGHT)
		Direction.UP:
			animated_sprite.play("idle_back")
			animated_sprite.flip_h = false
		_:
			animated_sprite.play("idle_front")
			animated_sprite.flip_h = false


func play_attack_animation() -> void:
	if not animated_sprite:
		return
	match last_direction:
		Direction.LEFT:
			animated_sprite.play("attack_side")
			animated_sprite.flip_h = _get_side_flip_h(Direction.LEFT)
		Direction.RIGHT:
			animated_sprite.play("attack_side")
			animated_sprite.flip_h = _get_side_flip_h(Direction.RIGHT)
		Direction.UP:
			animated_sprite.play("attack_back")
			animated_sprite.flip_h = false
		_:
			animated_sprite.play("attack_front")
			animated_sprite.flip_h = false


func play_walk_animation(direction: Direction) -> void:
	if not animated_sprite:
		return
	match direction:
		Direction.LEFT:
			animated_sprite.play("walk_side")
			animated_sprite.flip_h = _get_side_flip_h(Direction.LEFT)
		Direction.RIGHT:
			animated_sprite.play("walk_side")
			animated_sprite.flip_h = _get_side_flip_h(Direction.RIGHT)
		Direction.DOWN:
			animated_sprite.play("walk_front")
			animated_sprite.flip_h = false
		Direction.UP:
			animated_sprite.play("walk_back")
			animated_sprite.flip_h = false


## Override if a character's side sprite naturally faces LEFT instead of RIGHT.
func _get_side_flip_h(direction: Direction) -> bool:
	return direction == Direction.LEFT


func get_input_vector() -> Vector2:
	return Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")


## Returns the unit [Vector2] for the character's current facing direction.
func get_facing_vector() -> Vector2:
	match last_direction:
		Direction.LEFT:
			return Vector2.LEFT
		Direction.RIGHT:
			return Vector2.RIGHT
		Direction.UP:
			return Vector2.UP
		_:
			return Vector2.DOWN


func get_direction_from_vector(input_vector: Vector2) -> Direction:
	if input_vector == Vector2.ZERO:
		return Direction.IDLE
	if abs(input_vector.x) >= abs(input_vector.y):
		return Direction.RIGHT if input_vector.x > 0 else Direction.LEFT
	return Direction.DOWN if input_vector.y > 0 else Direction.UP


func calculate_speed() -> float:
	if Input.is_action_pressed("run") and can_run():
		return SPEED + RUN_BONUS
	return SPEED


## Override to handle character-specific skills or transform inputs.
func handle_special_input() -> bool:
	return false


## Override to enable or disable basic attacks.
func can_attack() -> bool:
	return false


## Override to enable or disable running.
func can_run() -> bool:
	return true


func _physics_process(delta: float) -> void:
	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			combo_step = 0
	if _dodge_cd_timer > 0.0:
		_dodge_cd_timer = maxf(0.0, _dodge_cd_timer - delta)
	if _burst_dash_cd_timer > 0.0:
		_burst_dash_cd_timer = maxf(0.0, _burst_dash_cd_timer - delta)
	if _parry_cd_timer > 0.0:
		_parry_cd_timer = maxf(0.0, _parry_cd_timer - delta)
	if not is_transformed:
		_update_stamina_regen(delta, STAMINA_REGEN_RATE)
		_update_health_regen(delta, HEALTH_REGEN_RATE)
	if not can_move or ShopUI.is_open():
		velocity = Vector2.ZERO
		if not is_attacking and not is_using_item:
			play_idle_animation()
		return
	if is_parrying:
		_parry_timer -= delta
		velocity = Vector2.ZERO
		move_and_slide()
		if _parry_timer <= 0.0:
			is_parrying = false
			modulate = Color.WHITE
			play_idle_animation()
		return
	if is_burst_dashing:
		_process_burst_dash(delta)
		return
	if is_dodging:
		_dodge_timer -= delta
		velocity = _dodge_dir * DODGE_SPEED
		move_and_slide()
		if _dodge_timer <= 0.0:
			is_dodging = false
			play_idle_animation()
		return
	if is_using_item:
		velocity = Vector2.ZERO
		move_and_slide()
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
		move_and_slide()
		return
	if can_attack() and Input.is_action_just_pressed("attack"):
		_start_attack()
		return

	var input_vector := get_input_vector()
	var direction := get_direction_from_vector(input_vector)

	velocity = input_vector * calculate_speed()

	if direction == Direction.IDLE:
		play_idle_animation()
	else:
		last_direction = direction
		play_walk_animation(direction)

	move_and_slide()


func _start_attack() -> void:
	is_attacking = true
	velocity = Vector2.ZERO
	combo_step = (combo_step % 3) + 1
	_combo_reset_timer = 0.72
	play_attack_animation()

	var facing := get_facing_vector()
	var theme := get_theme_color()
	if combo_step == 3:
		# 3rd-hit Combo Finisher: huge crescent slash + mini shockwave + heavy cleave SFX!
		SFX.play("slash_heavy", 2.0, 0.03, 1.0)
		CombatFX.spawn_slash(global_position, facing, theme.lightened(0.25), 32.0)
		CombatFX.spawn_shockwave(global_position + facing * 14.0, 32.0, theme, 0.22, 3.0)
		Camera.shake_camera(5.5, 0.14)
	elif combo_step == 2:
		SFX.play("slash", 0.5, 0.04, 1.1)
		CombatFX.spawn_slash(global_position, facing, theme, 25.0)
		Camera.shake_camera(3.2, 0.11)
	else:
		SFX.play("slash", 0.0, 0.04, 1.0)
		CombatFX.spawn_slash(global_position, facing, theme, 20.0)
		Camera.shake_camera(2.2, 0.09)
	move_and_slide()


## Returns the damage multiplier for the current 3-hit melee combo step.
func get_combo_damage_multiplier() -> float:
	match combo_step:
		3:
			return 1.65
		2:
			return 1.2
		_:
			return 1.0


## Override in forms/characters to define their signature VFX color.
func get_theme_color() -> Color:
	return Color(0.75, 0.92, 1.0)


## Override in forms to define elemental type ("ice", "water", "fire", "lightning", "shadow", "heavy").
func get_element_type() -> String:
	return ""


## Attempts a stamina-costing invulnerable dodge dash in the input/facing direction.
func _try_dodge() -> bool:
	if is_dodging or _dodge_cd_timer > 0.0:
		return false
	if not has_stamina(DODGE_STAMINA_COST):
		CombatFX.spawn_floating_title(global_position + Vector2(0, -22), "LOW STAMINA!", Color(1.0, 0.72, 0.25))
		return false

	consume_stamina(DODGE_STAMINA_COST)
	is_dodging = true
	is_attacking = false
	_dodge_timer = DODGE_DURATION
	_dodge_cd_timer = DODGE_COOLDOWN
	var inp := get_input_vector()
	_dodge_dir = inp.normalized() if inp != Vector2.ZERO else get_facing_vector()
	last_direction = get_direction_from_vector(_dodge_dir)
	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("dodge"):
		animated_sprite.play("dodge")
		animated_sprite.flip_h = _dodge_dir.x < 0.0
	grant_invulnerability(0.32)
	SFX.play("dodge", -1.0, 0.06)
	CombatFX.spawn_shockwave(global_position, 22.0, get_theme_color(), 0.18, 2.0)
	_spawn_dodge_afterimage()
	return true


## High-speed elemental Burst Dash (`E`) with dedicated `dash` sprite animation & themed VFX trail!
func _try_burst_dash() -> bool:
	if is_burst_dashing or is_dodging or _burst_dash_cd_timer > 0.0:
		return false
	if not has_stamina(BURST_DASH_STAMINA_COST):
		CombatFX.spawn_floating_title(global_position + Vector2(0, -22), "LOW STAMINA!", Color(1.0, 0.72, 0.25))
		return false

	consume_stamina(BURST_DASH_STAMINA_COST)
	is_burst_dashing = true
	is_attacking = false
	_burst_dash_timer = BURST_DASH_DURATION
	_burst_dash_cd_timer = BURST_DASH_COOLDOWN
	_burst_dash_fx_timer = 0.0
	var inp := get_input_vector()
	_burst_dash_dir = inp.normalized() if inp != Vector2.ZERO else get_facing_vector()
	last_direction = get_direction_from_vector(_burst_dash_dir)

	_burst_dash_saved_mask = collision_mask
	collision_mask = 1 << 0  # Pass through enemies/NPCs safely during burst dash!

	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("dash"):
		animated_sprite.play("dash")
		animated_sprite.flip_h = _burst_dash_dir.x < 0.0

	var col := get_theme_color()
	var elem := get_element_type()
	SFX.play("topaz_dash" if elem == "lightning" else "dodge", 1.0, 0.05)
	CombatFX.spawn_shockwave(global_position, 32.0, col, 0.24, 3.0)
	CombatFX.spawn_hit_spark(global_position, col, 10, 95.0)
	Camera.shake_camera(3.5, 0.1)
	_spawn_dodge_afterimage()
	return true


func _process_burst_dash(delta: float) -> void:
	_burst_dash_timer -= delta
	_burst_dash_fx_timer -= delta
	velocity = _burst_dash_dir * BURST_DASH_SPEED
	move_and_slide()

	if _burst_dash_fx_timer <= 0.0:
		_burst_dash_fx_timer = 0.042
		_spawn_dodge_afterimage()
		var col := get_theme_color()
		var elem := get_element_type()
		if elem == "lightning":
			CombatFX.spawn_lightning(global_position - _burst_dash_dir * 16.0, global_position, col, 0.16)
		elif elem == "fire":
			CombatFX.spawn_aura_particle(global_position - _burst_dash_dir * 6.0, Color(1.0, 0.42, 0.12), 28.0, 3.5, 0.35)
		elif elem == "bloom":
			CombatFX.spawn_aura_particle(global_position - _burst_dash_dir * 6.0, Color(1.0, 0.55, 0.85), 22.0, 3.2, 0.4)
		elif elem == "ice":
			CombatFX.spawn_aura_particle(global_position - _burst_dash_dir * 6.0, Color(0.45, 0.95, 1.0), 20.0, 3.0, 0.35)
		elif elem == "shadow":
			CombatFX.spawn_aura_particle(global_position - _burst_dash_dir * 6.0, Color(0.6, 0.2, 1.0), 22.0, 3.2, 0.38)
		else:
			CombatFX.spawn_aura_particle(global_position - _burst_dash_dir * 6.0, col, 24.0, 2.8, 0.3)

	if _burst_dash_timer <= 0.0:
		is_burst_dashing = false
		if _burst_dash_saved_mask != 0:
			collision_mask = _burst_dash_saved_mask
			_burst_dash_saved_mask = 0
		CombatFX.spawn_shockwave(global_position, 22.0, get_theme_color(), 0.18, 2.0)
		play_idle_animation()


func _spawn_dodge_afterimage(move_dir: Vector2 = Vector2.ZERO) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var dir := move_dir
	if dir == Vector2.ZERO:
		if is_burst_dashing and _burst_dash_dir != Vector2.ZERO:
			dir = _burst_dash_dir
		elif is_dodging and _dodge_dir != Vector2.ZERO:
			dir = _dodge_dir
		else:
			dir = get_facing_vector()

	var ghost := Sprite2D.new()
	ghost.texture = animated_sprite.sprite_frames.get_frame_texture(
		animated_sprite.animation,
		animated_sprite.get_frame()
	)
	ghost.flip_h = animated_sprite.flip_h
	ghost.offset = animated_sprite.offset
	ghost.centered = animated_sprite.centered
	var col := get_theme_color()
	ghost.modulate = Color(col.r, col.g, col.b, 0.55)
	ghost.z_as_relative = false
	ghost.z_index = -1
	get_parent().add_child(ghost)
	ghost.global_transform = animated_sprite.global_transform
	ghost.global_position -= dir.normalized() * 6.0
	var tw := ghost.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tw.tween_callback(ghost.queue_free)


## Returns all living [BaseEnemy] instances within [param radius] pixels of this character.
func get_nearby_enemies(radius: float) -> Array[BaseEnemy]:
	var result: Array[BaseEnemy] = []
	var root := get_tree().current_scene
	if not root:
		return result
	_collect_enemies_recursive(root, radius, result)
	return result


func _collect_enemies_recursive(node: Node, radius: float, out: Array[BaseEnemy]) -> void:
	if node is BaseEnemy and node.is_alive() and not node.is_ally:
		if global_position.distance_to(node.global_position) <= radius:
			out.append(node)
	for child in node.get_children():
		_collect_enemies_recursive(child, radius, out)


func allow_transform(option: bool) -> void:
	can_transform = option


func get_current_form() -> CharacterBody2D:
	return current_form


## Transforms this character into [param form] with camera shake & showcase zoom. Awaitable.
func transform(form: CharacterBody2D) -> void:
	if not form or is_transformed or not can_transform:
		return
	if stamina < MIN_TRANSFORM_STAMINA:
		CombatFX.spawn_floating_title(global_position + Vector2(0, -22), "LOW STAMINA!", Color(1.0, 0.72, 0.25))
		return
	is_transformed = true
	current_form = form
	can_move = false
	velocity = Vector2.ZERO
	form.global_position = global_position
	form.last_direction = last_direction
	if form is BaseForm:
		form._set_current_char(self)
	await _transformation_sequence(form)
	can_move = true


func _transformation_sequence(form: CharacterBody2D) -> void:
	await Camera.shake_camera(TRANSFORM_SHAKE_STRENGTH, TRANSFORM_SHAKE_DURATION)
	_transfer_camera(form)
	form._set_character_active(true)
	BGM.duck(-6.5, 1.15)
	SFX.play("transform", 2.5, 0.0)
	var theme_col: Color = form.get_theme_color() if form is BaseCharacter else Color.WHITE
	CombatFX.spawn_transform_burst(form.global_position, theme_col, form.name)
	if form is BaseForm:
		form.on_form_enter()
		form.play_transform_activation()
	if change_character:
		change_character.character_changed.emit(form)
	_set_character_active(false)
	await Camera.showcase_zoom(TRANSFORM_ZOOM_SCALE, TRANSFORM_ZOOM_IN_TIME, TRANSFORM_ZOOM_HOLD_TIME)


## Reverts from the active form back to this base character. Awaitable.
func transform_back(form: CharacterBody2D = null) -> void:
	if not is_transformed:
		return
	var target_form: CharacterBody2D = form if form else current_form
	if not target_form:
		push_error("transform_back: no valid form to return to")
		return
	can_move = false
	await _transform_back_sequence(target_form)
	can_move = true


func _transform_back_sequence(form: CharacterBody2D) -> void:
	SFX.play("detransform", 0.0, 0.03)
	if form is BaseForm:
		form.on_form_exit()
	await Camera.shake_camera(TRANSFORM_BACK_SHAKE_STRENGTH, TRANSFORM_BACK_SHAKE_DURATION)
	is_transformed = false
	current_form = null
	_sync_position_and_direction(form)
	_set_character_active(true)
	CombatFX.spawn_shockwave(global_position, 40.0, Color.WHITE, 0.3, 2.5)
	CombatFX.spawn_hit_spark(global_position, Color.WHITE, 10, 90.0)
	if change_character:
		change_character.character_changed.emit(self)
	form._set_character_active(false)
	_transfer_camera(self)
	play_idle_animation()
	await Camera.return_camera_to_normal_state(true)


## Enables or disables physics, visibility, and collision for this character.
func set_character_active(active: bool) -> void:
	_set_character_active(active)


func _set_character_active(active: bool) -> void:
	set_physics_process(active)
	visible = active
	if collision:
		collision.disabled = not active


func _transfer_camera(target: CharacterBody2D) -> void:
	var cam := Camera.get_camera()
	if not cam or not is_instance_valid(target):
		return
	cam.reparent(target, false)
	cam.position = Camera.default_position
	cam.make_current()


func _sync_position_and_direction(from_char: CharacterBody2D) -> void:
	global_position = from_char.global_position
	last_direction = from_char.last_direction


## Heals the character up to [constant MAX_HEALTH].
func heal(amount: float) -> void:
	add_health(amount)


func add_health(amount: float) -> void:
	if amount <= 0.0:
		return
	health = clampf(health + amount, 0.0, MAX_HEALTH)
	health_changed.emit(health, MAX_HEALTH)
	CombatFX.spawn_damage_number(global_position, int(round(amount)), Color(0.35, 1.0, 0.45), false, "+")


## Returns the [BaseCharacter] that owns the active stamina pool.
func get_stamina_source() -> BaseCharacter:
	return self


## Returns current stamina value.
func get_stamina() -> float:
	return get_stamina_source().stamina


## Returns true if the character has at least [param amount] stamina.
func has_stamina(amount: float) -> bool:
	return get_stamina_source().stamina >= amount


## Consumes [param amount] stamina and resets the regen delay timer.
## Returns true if stamina was successfully consumed.
func consume_stamina(amount: float, allow_partial: bool = false) -> bool:
	var src := get_stamina_source()
	if amount <= 0.0:
		return true
	if not allow_partial and src.stamina < amount:
		return false
	src.stamina = clampf(src.stamina - amount, 0.0, MAX_STAMINA)
	src._stamina_regen_delay_timer = STAMINA_REGEN_DELAY
	src.stamina_changed.emit(src.stamina, MAX_STAMINA)
	return true


## Restores stamina up to [constant MAX_STAMINA].
func add_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	var src := get_stamina_source()
	var prev := src.stamina
	src.stamina = clampf(src.stamina + amount, 0.0, MAX_STAMINA)
	if not is_equal_approx(prev, src.stamina):
		src.stamina_changed.emit(src.stamina, MAX_STAMINA)


func _update_health_regen(delta: float, regen_rate: float) -> void:
	if not is_alive():
		return
	if _health_regen_delay_timer > 0.0:
		_health_regen_delay_timer = maxf(0.0, _health_regen_delay_timer - delta)
		return
	if health < MAX_HEALTH and regen_rate > 0.0:
		health = clampf(health + regen_rate * delta, 0.0, MAX_HEALTH)
		health_changed.emit(health, MAX_HEALTH)


func reset_health_regen_delay() -> void:
	_health_regen_delay_timer = HEALTH_REGEN_DELAY


func _update_stamina_regen(delta: float, regen_rate: float) -> void:
	if not is_alive():
		return
	if _stamina_regen_delay_timer > 0.0:
		_stamina_regen_delay_timer = maxf(0.0, _stamina_regen_delay_timer - delta)
		return
	if stamina < MAX_STAMINA and regen_rate > 0.0:
		stamina = clampf(stamina + regen_rate * delta, 0.0, MAX_STAMINA)
		stamina_changed.emit(stamina, MAX_STAMINA)


## Grants temporary invulnerability (e.g. after form break) with subtle blink feedback.
func grant_invulnerability(duration: float = 1.2) -> void:
	if duration <= 0.0:
		return
	is_invulnerable = true
	var tween := create_tween()
	var flashes := maxi(2, int(duration / 0.16))
	for i in range(flashes):
		tween.tween_property(self, "modulate:a", 0.45, 0.08)
		tween.tween_property(self, "modulate:a", 1.0, 0.08)
	tween.tween_callback(func() -> void:
		is_invulnerable = false
		modulate.a = 1.0
	)


## Raises a timed Parry stance (`R`). Perfect timing deflects melee/projectiles, restores stamina, and staggers!
func _try_parry() -> bool:
	if is_parrying or is_dodging or is_burst_dashing or _parry_cd_timer > 0.0:
		return false
	if not has_stamina(PARRY_STAMINA_COST):
		CombatFX.spawn_floating_title(global_position + Vector2(0, -22), "LOW STAMINA!", Color(1.0, 0.72, 0.25))
		return false

	consume_stamina(PARRY_STAMINA_COST)
	is_parrying = true
	is_attacking = false
	velocity = Vector2.ZERO
	_parry_timer = PARRY_WINDOW
	_parry_cd_timer = PARRY_COOLDOWN

	if animated_sprite and animated_sprite.sprite_frames:
		if animated_sprite.sprite_frames.has_animation("dodge"):
			animated_sprite.play("dodge")
			animated_sprite.pause()
			animated_sprite.frame = 0
		else:
			play_idle_animation()

	modulate = Color(1.35, 1.25, 0.85, 1.0)
	SFX.play("dodge", -2.0, 0.04, 1.38)
	CombatFX.spawn_shockwave(global_position, 24.0, Color(1.0, 0.92, 0.35), 0.24, 2.5)
	return true


## Checks if an incoming hit/projectile is deflected by an active Parry stance.
## Returns true when parried (negates all incoming damage, restores stamina, and counters!).
func try_parry_incoming(attacker: Node2D = null, incoming_dir: Vector2 = Vector2.ZERO, incoming_damage: float = 0.0) -> bool:
	if not is_parrying:
		return false

	is_parrying = false
	_parry_timer = 0.0
	_parry_cd_timer = 0.0  # Instant reset for chain-parrying!
	modulate = Color.WHITE
	grant_invulnerability(0.45)
	var host := get("current_char") as BaseCharacter
	if is_instance_valid(host):
		host.grant_invulnerability(0.45)
	add_stamina(PARRY_STAMINA_REWARD)

	SFX.play("crit", 2.0, 0.02)
	SFX.play("stagger", 1.5, 0.03)
	CombatFX.hitstop(0.09)
	CombatFX.screen_flash(Color(1.0, 0.94, 0.45, 0.38), 0.2)
	CombatFX.spawn_shockwave(global_position, 58.0, Color(1.0, 0.92, 0.3), 0.32, 4.5)
	CombatFX.spawn_shockwave(global_position, 36.0, Color.WHITE, 0.22, 3.0)
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.92, 0.35), 18, 150.0)
	CombatFX.spawn_floating_title(global_position + Vector2(0, -28), "PARRY!", Color(1.0, 0.92, 0.28))
	Camera.shake_camera(9.0, 0.2)

	if is_instance_valid(attacker) and attacker is BaseEnemy and attacker.is_alive():
		var kb := (attacker.global_position - global_position).normalized()
		attacker.take_damage(PARRY_COUNTER_DAMAGE, kb, Color(1.0, 0.92, 0.3), true, get_element_type(), PARRY_POISE_DAMAGE)
	elif incoming_dir != Vector2.ZERO:
		var reflect_dir := -incoming_dir.normalized()
		CombatFX.spawn_projectile(
			global_position + reflect_dir * 8.0,
			reflect_dir,
			265.0,
			Color(1.0, 0.9, 0.25),
			maxf(24.0, incoming_damage * 2.2),
			6.0,
			true,
			1.4
		)

	play_idle_animation()
	return true


## Applies damage from a specific [param attacker], checking for Perfect Parry first.
func take_damage_from(amount: float, attacker: Node2D = null) -> void:
	if try_parry_incoming(attacker, Vector2.ZERO, amount):
		return
	take_damage(amount)


## Applies damage to the character and triggers death if health reaches 0.
func take_damage(amount: float) -> void:
	if amount <= 0.0 or not is_alive() or is_invulnerable:
		return
	health = clampf(health - amount, 0.0, MAX_HEALTH)
	_health_regen_delay_timer = HEALTH_REGEN_DELAY
	health_changed.emit(health, MAX_HEALTH)
	SFX.play("player_hurt", 0.5, 0.06)
	CombatFX.spawn_damage_number(global_position, int(round(amount)), Color(1.0, 0.3, 0.3), false, "-")
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.3, 0.25), 7, 80.0)
	CombatFX.screen_flash(Color(1.0, 0.1, 0.1, 0.22), 0.16)
	_flash_hurt()
	if health <= 0.0:
		_on_death()


func _on_death() -> void:
	can_move = false
	is_attacking = false
	velocity = Vector2.ZERO
	set_physics_process(false)
	if collision:
		collision.set_deferred("disabled", true)

	# Dramatic defeat feedback
	CombatFX.hitstop(0.12)
	CombatFX.screen_flash(Color(0.85, 0.05, 0.05, 0.55), 0.45)
	CombatFX.spawn_shockwave(global_position, 52.0, Color(0.95, 0.2, 0.2), 0.45, 3.5)
	CombatFX.spawn_hit_spark(global_position, Color(1.0, 0.3, 0.3), 16, 125.0)
	Camera.shake_camera(13.0, 0.35)

	# Collapse visual
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "rotation", PI * 0.5, 0.35).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate", Color(0.45, 0.35, 0.35, 0.85), 0.35)

	died.emit()


## Revives the character with full (or custom) HP and restores movement/collision.
func revive(hp_ratio: float = 1.0) -> void:
	health = clampf(MAX_HEALTH * hp_ratio, 1.0, MAX_HEALTH)
	health_changed.emit(health, MAX_HEALTH)
	stamina = MAX_STAMINA
	_stamina_regen_delay_timer = 0.0
	stamina_changed.emit(stamina, MAX_STAMINA)
	rotation = 0.0
	modulate = Color.WHITE
	visible = true
	is_attacking = false
	can_move = true
	velocity = Vector2.ZERO
	set_physics_process(true)
	if collision:
		collision.disabled = false
	play_idle_animation()
	grant_invulnerability(1.5)


func _flash_hurt() -> void:
	modulate = Color(1.8, 0.45, 0.45, 1.0)
	var tween := create_tween()
	tween.tween_property(self, "modulate", Color.WHITE, 0.18)


## Sets bonus attack damage added to [constant BASE_DAMAGE].
func set_bonus_damage(amount: float) -> void:
	bonus_damage = amount


func _set_bonus_damage(amount: float) -> void:
	set_bonus_damage(amount)


## Returns total outgoing attack damage ([constant BASE_DAMAGE] + [member bonus_damage] + weapon upgrades).
func get_total_damage() -> float:
	return BASE_DAMAGE + bonus_damage + PlayerInventory.equipped_weapon_bonus


func give_damage() -> void:
	damage_trigger.emit(get_total_damage())


func is_alive() -> bool:
	return health > 0.0
