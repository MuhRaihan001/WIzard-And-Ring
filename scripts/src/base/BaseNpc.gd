extends CharacterBody2D
class_name BaseNpc
## Base class for passive and interactive NPCs.
##
## Attach an [Area2D] child named `Area2D` for player proximity detection.
## Override [method _on_npc_ready], [method _interact_with_player], and
## [method _can_interact] to customize behavior.

@export var max_health: float = 100.0
@export var speed: float = 100.0
@export var attack_detection_radius: float = 50.0
@export var is_attackable: bool = true

var health: float = 100.0
var player_nearby: BaseCharacter = null
var is_dialog_active: bool = false
var interaction_cooldown: float = 0.0

signal npc_dead
signal health_changed(current_health: float, max_hp: float)

@onready var collision: CollisionShape2D = $CollisionShape2D
@onready var animated_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")


func _ready() -> void:
	# Standardized collision: Layer 3 (NPC), Mask 1 (World) | 2 (Player)
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1)
	y_sort_enabled = true
	z_index = 0

	health = max_health
	_setup_interaction_area()
	_on_npc_ready()

	if not TextBox.textbox_end.is_connected(_on_dialog_end):
		TextBox.textbox_end.connect(_on_dialog_end)
	if not TextBox.textbox_start.is_connected(_on_dialog_start):
		TextBox.textbox_start.connect(_on_dialog_start)
	if not npc_dead.is_connected(_on_npc_dead):
		npc_dead.connect(_on_npc_dead)


func _process(delta: float) -> void:
	if interaction_cooldown > 0.0:
		interaction_cooldown = maxf(0.0, interaction_cooldown - delta)


func _setup_interaction_area() -> void:
	var interaction_area := get_node_or_null("Area2D") as Area2D
	if interaction_area:
		# Detect Layer 2 (Player)
		interaction_area.collision_layer = 0
		interaction_area.collision_mask = 1 << 1
		if not interaction_area.body_entered.is_connected(_on_body_entered):
			interaction_area.body_entered.connect(_on_body_entered)
		if not interaction_area.body_exited.is_connected(_on_body_exited):
			interaction_area.body_exited.connect(_on_body_exited)
	else:
		push_warning("Area2D (interaction area) not found in " + name)


func _on_body_entered(body: Node2D) -> void:
	if body is BaseCharacter:
		player_nearby = body
		if not body.damage_trigger.is_connected(_receive_damage):
			body.damage_trigger.connect(_receive_damage)


func _on_body_exited(body: Node2D) -> void:
	if body is BaseCharacter and body == player_nearby:
		if body.damage_trigger.is_connected(_receive_damage):
			body.damage_trigger.disconnect(_receive_damage)
		player_nearby = null


## Applies damage to this NPC and emits [signal npc_dead] at 0 HP.
func take_damage(amount: float) -> void:
	_receive_damage(amount)


## Restores NPC health up to [member max_health].
func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)
	health_changed.emit(health, max_health)


## Returns true if the NPC still has health above 0.
func is_alive() -> bool:
	return health > 0.0


func _receive_damage(total_damage: float) -> void:
	if not is_alive() or total_damage <= 0.0:
		return
	health = clampf(health - total_damage, 0.0, max_health)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		npc_dead.emit()


## Override in subclasses for NPC-specific setup.
func _on_npc_ready() -> void:
	pass


func _set_npc_health(health_amount: float) -> void:
	max_health = health_amount
	health = health_amount
	health_changed.emit(health, max_health)


## Override to allow or block pressing `ui_accept` to talk to this NPC.
func _can_interact() -> bool:
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not is_alive() or not is_instance_valid(player_nearby):
		return

	var distance := global_position.distance_to(player_nearby.global_position)

	if (
		_can_interact()
		and event.is_action_pressed("ui_accept")
		and not is_dialog_active
		and interaction_cooldown <= 0.0
		and not TextBox.is_active
	):
		_interact_with_player()
		get_viewport().set_input_as_handled()
		return

	if (
		is_attackable
		and distance <= attack_detection_radius
		and player_nearby.can_attack()
		and event.is_action_pressed("attack")
	):
		player_nearby.give_damage()


func _on_npc_dead() -> void:
	visible = false
	velocity = Vector2.ZERO
	set_physics_process(false)
	set_process_unhandled_input(false)
	if collision:
		collision.disabled = true


func _interact_with_player() -> void:
	is_dialog_active = true


func _on_dialog_start() -> void:
	if is_instance_valid(player_nearby):
		_face_player()


func _on_dialog_end() -> void:
	is_dialog_active = false
	interaction_cooldown = 0.3


## Turns the NPC's idle animation toward [param target].
func face_target(target: Node2D) -> void:
	if not is_instance_valid(target):
		return
	var direction := target.global_position - global_position
	_update_facing(_get_facing_direction(direction))


func _face_player() -> void:
	if is_instance_valid(player_nearby):
		face_target(player_nearby)


func _get_facing_direction(direction: Vector2) -> String:
	if abs(direction.x) > abs(direction.y):
		return "right" if direction.x > 0.0 else "left"
	return "down" if direction.y > 0.0 else "up"


func _update_facing(direction: String) -> void:
	if not animated_sprite:
		return
	match direction:
		"up":
			animated_sprite.play("idle_back")
			animated_sprite.flip_h = false
		"down":
			animated_sprite.play("idle_front")
			animated_sprite.flip_h = false
		"left":
			animated_sprite.play("idle_side")
			animated_sprite.flip_h = true
		"right":
			animated_sprite.play("idle_side")
			animated_sprite.flip_h = false


## Moves the NPC smoothly toward [param goal]. Returns true once within [param arrival_threshold].
func move_to(goal: Vector2, arrival_threshold: float = 5.0) -> bool:
	var direction := goal - global_position
	var distance := direction.length()

	if distance <= arrival_threshold:
		velocity = Vector2.ZERO
		move_and_slide()
		return true

	direction = direction.normalized()
	velocity = direction * speed
	move_and_slide()
	_update_movement_animation(_get_facing_direction(direction))
	return false


func _move_npc_to_coords(goal: Vector2) -> bool:
	return move_to(goal)


func _update_movement_animation(direction: String) -> void:
	if not animated_sprite:
		return
	match direction:
		"up":
			animated_sprite.play("walk_back")
			animated_sprite.flip_h = false
		"down":
			animated_sprite.play("walk_front")
			animated_sprite.flip_h = false
		"left":
			animated_sprite.play("walk_side")
			animated_sprite.flip_h = true
		"right":
			animated_sprite.play("walk_side")
			animated_sprite.flip_h = false
