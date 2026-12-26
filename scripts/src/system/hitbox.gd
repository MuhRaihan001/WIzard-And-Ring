extends Area2D
class_name HitBox
## Reusable melee/skill hitbox component.
##
## Attach as a child of any character or skill with a [CollisionShape2D].
## Call [method enable_hitbox] during an attack frame; colliding targets
## that implement `take_damage(amount)` will receive damage automatically.

signal hitbox_hit_something(target: Node2D)

@export var damage: float = 15.0
@export var one_shot: bool = true

var owner_node: Node2D = null
var _already_hit: Array[Node2D] = []


func _ready() -> void:
	# Layer 4 = Hitbox, Mask 2|3 = Player & NPC (override in Inspector as needed)
	if collision_layer == 1:
		collision_layer = 1 << 3
	if collision_mask == 1:
		collision_mask = (1 << 1) | (1 << 2)

	owner_node = get_parent() as Node2D
	monitoring = false
	monitorable = false
	body_entered.connect(_on_body_entered)


## Enables the hitbox. If [param duration] > 0, automatically disables after that delay.
func enable_hitbox(duration: float = 0.0, custom_damage: float = -1.0) -> void:
	if custom_damage >= 0.0:
		damage = custom_damage
	_already_hit.clear()
	monitoring = true
	monitorable = true

	if duration > 0.0:
		await get_tree().create_timer(duration).timeout
		disable_hitbox()


## Immediately disables the hitbox.
func disable_hitbox() -> void:
	monitoring = false
	monitorable = false
	_already_hit.clear()


func _on_body_entered(body: Node2D) -> void:
	if body == owner_node or body in _already_hit:
		return

	_already_hit.append(body)
	if body.has_method("take_damage"):
		body.take_damage(damage)
	elif body.has_method("_receive_damage"):
		body._receive_damage(damage)

	hitbox_hit_something.emit(body)

	if one_shot:
		call_deferred("disable_hitbox")
