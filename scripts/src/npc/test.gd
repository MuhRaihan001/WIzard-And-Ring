extends BaseNpc
## Companion/Villager NPC that follows the active player and can talk via `ui_accept`.

@onready var player: BaseCharacter = get_node_or_null("../player")
@onready var change_character: Control = get_node_or_null("../change_character")

const FOLLOW_DISTANCE: float = 28.0


func _on_npc_ready() -> void:
	if animated_sprite:
		animated_sprite.play("idle_side")
	if change_character:
		change_character.character_changed.connect(_on_character_changed)
		if change_character.current_char:
			player = change_character.current_char as BaseCharacter


func _on_character_changed(new_player: BaseCharacter) -> void:
	player = new_player


func _physics_process(_delta: float) -> void:
	if not is_alive() or not is_instance_valid(player) or is_dialog_active:
		velocity = Vector2.ZERO
		return

	var target_position := player.global_position - Vector2(FOLLOW_DISTANCE, 0.0)
	var distance := global_position.distance_to(player.global_position)

	if distance > FOLLOW_DISTANCE:
		move_to(target_position)
	else:
		velocity = Vector2.ZERO
		face_target(player)


func _can_interact() -> bool:
	return true


func _interact_with_player() -> void:
	super._interact_with_player()
	var dialog := [
		{"name": "Villager", "text": "Hello traveler!"},
		{"name": "Villager", "text": "Welcome to our village."},
	]
	TextBox.start_dialog(dialog, false)
