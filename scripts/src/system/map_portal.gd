extends Area2D
class_name MapPortal
## Area2D trigger that transitions the player to another map scene.
##
## Draws a subtle animated glowing waypoint on the ground so exits/portals
## are always clearly visible to the player.

@export_file("*.tscn") var target_map_path: String = ""
@export var spawn_position: Vector2 = Vector2(560, 200)
@export var map_limits: Rect2i = Rect2i(-13, 4, 72 * 16, 46 * 16)
@export var location_title: String = ""
@export var portal_color: Color = Color(0.35, 0.9, 1.0)

var _triggered: bool = false
var _t: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 << 1
	monitoring = true
	monitorable = false
	z_index = -1
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _process(delta: float) -> void:
	_t += delta * 3.0
	queue_redraw()


func _draw() -> void:
	var pulse: float = 0.55 + 0.35 * sin(_t)
	var r: float = 13.0 + 2.5 * sin(_t)
	var col := Color(portal_color.r, portal_color.g, portal_color.b, pulse)
	draw_circle(Vector2.ZERO, r, Color(portal_color.r, portal_color.g, portal_color.b, pulse * 0.25))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, col, 2.0)
	draw_arc(Vector2.ZERO, r * 0.55, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, pulse * 0.8), 1.2)


func _on_body_entered(body: Node2D) -> void:
	if _triggered or target_map_path == "" or TextBox.is_active:
		return
	if not (body is BaseCharacter) or not body.visible:
		return

	var root := get_tree().current_scene
	if not root or not root.has_method("transition_to_map"):
		return
	if root.get("is_transitioning_map"):
		return

	_triggered = true
	SFX.play("portal", -1.0, 0.03)
	root.transition_to_map(target_map_path, spawn_position, map_limits, location_title)


func _on_body_exited(body: Node2D) -> void:
	if body is BaseCharacter:
		_triggered = false
