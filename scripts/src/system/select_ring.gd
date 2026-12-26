extends Control
class_name SelectRingUI
## Ring selection menu UI for transforming Han into elemental forms.

@onready var change_character: Control = get_node_or_null("../change_character")
@onready var canvas_layer: CanvasLayer = $CanvasLayer

@onready var ring_buttons: Dictionary = {
	"RedRing": $CanvasLayer/MarginContainer/background/RedRing,
	"YellowRing": $CanvasLayer/MarginContainer/background/YellowRing,
	"BlackRing": $CanvasLayer/MarginContainer/background/BlackRing,
	"PinkRing": $CanvasLayer/MarginContainer/background/PinkRing,
	"BlueRing": $CanvasLayer/MarginContainer/background/BlueRing,
}

@onready var ring_forms: Dictionary = {
	"RedRing": get_node_or_null("../Ruby"),
	"YellowRing": get_node_or_null("../Topaz"),
	"BlackRing": get_node_or_null("../Onyx"),
	"PinkRing": get_node_or_null("../Rose"),
	"BlueRing": get_node_or_null("../Sapphire"),
}

@export var player: BaseCharacter = null


func _ready() -> void:
	canvas_layer.visible = false
	for ring_name in ring_buttons:
		var button: Button = ring_buttons[ring_name]
		if button:
			button.pressed.connect(_on_ring_pressed.bind(ring_name))

	if change_character:
		change_character.character_changed.connect(_on_character_changed)
		player = change_character.current_char as BaseCharacter


## Opens the ring selection overlay.
func open() -> void:
	canvas_layer.visible = true


## Closes the ring selection overlay.
func close() -> void:
	canvas_layer.visible = false


## Toggles the ring selection overlay visibility.
func toggle() -> void:
	canvas_layer.visible = not canvas_layer.visible


## Returns true if the ring menu is currently visible.
func is_open() -> bool:
	return canvas_layer.visible


## Shows or hides a specific ring button (e.g. `"RedRing"`).
func set_ring_visible(ring_name: String, is_visible: bool) -> void:
	var button: Button = ring_buttons.get(ring_name)
	if button:
		button.visible = is_visible


func _on_ring_pressed(ring_name: String) -> void:
	if not is_instance_valid(player):
		push_error("SelectRingUI: player is not assigned!")
		return
	if not player.can_transform or player.is_transformed:
		close()
		return

	var target_form: CharacterBody2D = ring_forms.get(ring_name)
	if not is_instance_valid(target_form):
		push_error("SelectRingUI: form not found for " + ring_name)
		return

	close()
	await player.transform(target_form)


func _on_character_changed(new_player: BaseCharacter) -> void:
	player = new_player
	close()
