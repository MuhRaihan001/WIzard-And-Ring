extends BaseCharacter
class_name ReinhardCharacter
## Playable character: Reinhard (Knight-Mage).
## Can fight directly in normal human form and transform into Mecha Form.

@onready var form: CharacterBody2D = get_node_or_null("../mecha_form")


func _character_ready() -> void:
	set_physics_process(false)
	allow_transform(true)


func get_theme_color() -> Color:
	return Color(0.45, 0.88, 1.0)


func can_attack() -> bool:
	return true


func handle_special_input() -> bool:
	if Input.is_action_just_pressed("transform") and form:
		transform(form)
		return true
	return false
