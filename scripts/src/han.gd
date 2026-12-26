extends BaseCharacter
class_name HanCharacter
## Playable character: Han (Ring Magician).

@onready var ring_list: Control = get_node_or_null("../ring_list")

var unlocked_rings: Dictionary = {
	"RedRing": true,
	"BlueRing": true,
	"YellowRing": true,
	"BlackRing": true,
	"PinkRing": true,
}


func _character_ready() -> void:
	allow_transform(true)
	var cam := get_node_or_null("Camera2D") as Camera2D
	if cam:
		Camera.set_camera(cam)
	call_deferred("_sync_ring_visibility")


## Unlocks or locks a transformation ring by button name (e.g. `"RedRing"`).
func set_ring_unlocked(ring_name: String, unlocked: bool) -> void:
	unlocked_rings[ring_name] = unlocked
	if ring_list and ring_list.has_method("set_ring_visible"):
		ring_list.set_ring_visible(ring_name, unlocked)


## Returns true if Han currently owns [param ring_name].
func has_ring(ring_name: String) -> bool:
	return bool(unlocked_rings.get(ring_name, false))


func _sync_ring_visibility() -> void:
	if not ring_list or not ring_list.has_method("set_ring_visible"):
		return
	for ring_name in unlocked_rings:
		ring_list.set_ring_visible(ring_name, unlocked_rings[ring_name])


func can_attack() -> bool:
	return true


func handle_special_input() -> bool:
	if not ring_list:
		return false
	if Input.is_action_just_pressed("ui_focus_next"):
		ring_list.toggle()
		return true
	if Input.is_action_just_pressed("ui_cancel") and ring_list.is_open():
		ring_list.close()
		return true
	return false
