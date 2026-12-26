extends Control
class_name ChangeCharacterController
## Manages switching control and camera between playable party members.

@onready var node_2d: Node2D = $".."
@onready var canvas_layer: CanvasLayer = $CanvasLayer
@onready var char_1: Button = $CanvasLayer/char1
@onready var char_2: Button = $CanvasLayer/char2
@onready var han: BaseCharacter = $"../player"
@onready var rein: BaseCharacter = $"../Rein"

var current_char: BaseCharacter
var is_transitioning: bool = false
var target_position: Vector2
var target_char: BaseCharacter

signal character_changed(new_player: BaseCharacter)
signal main_char(char: BaseCharacter)

const TRANSITION_SPEED: float = 300.0
const TRANSITION_THRESHOLD: float = 5.0


func _ready() -> void:
	char_1.pressed.connect(func() -> void: switch_to(han))
	char_2.pressed.connect(func() -> void: switch_to(rein))

	current_char = han
	NpcRelation.set_active_player(han)
	character_changed.emit(han)
	main_char.emit(han)
	_activate_character(han)
	_deactivate_character(rein)


## Returns the currently active base character.
func get_current_character() -> BaseCharacter:
	return current_char


## Returns true while a camera transition between characters is in progress.
func is_busy() -> bool:
	return is_transitioning


## Smoothly switches control and camera to [param next_char].
## Automatically reverts any active transformation form first.
func switch_to(next_char: BaseCharacter) -> void:
	if not is_instance_valid(next_char) or next_char == current_char or is_transitioning:
		return

	canvas_layer.visible = false
	node_2d.can_open_menu = false
	is_transitioning = true

	# Safely revert active character's form before switching
	if is_instance_valid(current_char) and current_char.is_transformed:
		await current_char.transform_back(current_char.get_current_form())

	next_char.is_attacking = false
	_deactivate_character(current_char)

	Camera.return_camera_to_normal_state(true)
	target_position = next_char.global_position
	target_char = next_char


func _process(delta: float) -> void:
	if not is_transitioning or not is_instance_valid(target_char):
		return
	_update_camera_transition(delta)


func _update_camera_transition(delta: float) -> void:
	var cam := Camera.get_camera()
	if not cam:
		_complete_transition()
		return

	var distance := cam.global_position.distance_to(target_position)
	if distance > TRANSITION_THRESHOLD:
		var direction := (target_position - cam.global_position).normalized()
		cam.global_position += direction * TRANSITION_SPEED * delta
	else:
		_complete_transition()


func _complete_transition() -> void:
	var cam := Camera.get_camera()
	var old_char := current_char
	current_char = target_char

	if cam:
		cam.global_position = target_position
		_reparent_camera(current_char, old_char)
	else:
		_activate_character(current_char)
		_deactivate_character(old_char)

	target_char = null
	is_transitioning = false
	node_2d.can_open_menu = true
	NpcRelation.set_active_player(current_char)
	character_changed.emit(current_char)
	main_char.emit(current_char)


func _reparent_camera(new_parent: BaseCharacter, old_parent: BaseCharacter) -> void:
	var cam := Camera.get_camera()
	if not cam:
		return

	cam.reparent(new_parent, false)
	cam.position = Camera.default_position
	cam.make_current()

	_activate_character(new_parent)
	_deactivate_character(old_parent)


func _activate_character(character: BaseCharacter) -> void:
	if not is_instance_valid(character):
		return
	character.set_physics_process(true)
	character.can_move = true


func _deactivate_character(character: BaseCharacter) -> void:
	if not is_instance_valid(character):
		return
	character.set_physics_process(false)
	character.velocity = Vector2.ZERO
	character.move_and_slide()
	character.play_idle_animation()
	character.can_move = false
