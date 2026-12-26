extends StaticBody2D
class_name WorkstationProp
## Detailed pixel-art village workstation (oven, forge, market stall, pier, altar, etc.)
## that visually displays live crafted/harvested items from [VillageEconomy]
## neatly on top of its table, rack, cart, or counter instead of on bare ground.

@export var station_type: String = "bakery"
@export var linked_resource: String = ""
@export var station_title: String = ""

var _t: float = 0.0
var _item_count: int = 0

const OL := Color(0.08, 0.07, 0.11, 1.0)
const WOOD := Color(0.54, 0.35, 0.2, 1.0)
const WOOD_HI := Color(0.7, 0.48, 0.28, 1.0)
const WOOD_SH := Color(0.36, 0.22, 0.13, 1.0)
const STONE := Color(0.46, 0.49, 0.56, 1.0)
const STONE_HI := Color(0.64, 0.68, 0.76, 1.0)
const STONE_SH := Color(0.28, 0.3, 0.36, 1.0)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	y_sort_enabled = true
	z_index = 0

	# Compact foot-level collision so players/NPCs walk neatly around the workstation
	if get_child_count() == 0:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(28, 12)
		col.shape = shape
		col.position = Vector2(0, 4)
		add_child(col)

	if linked_resource != "":
		_item_count = mini(6, VillageEconomy.get_stock(linked_resource))
		VillageEconomy.resource_changed.connect(_on_resource_changed)
	queue_redraw()


func _on_resource_changed(res_id: String, new_amount: int) -> void:
	if res_id != linked_resource:
		return
	var next_cnt := mini(6, new_amount)
	if next_cnt != _item_count:
		_item_count = next_cnt
		queue_redraw()


func _process(delta: float) -> void:
	if station_type in ["bakery", "tavern", "forge", "alchemy", "arcane"]:
		_t += delta * 4.0
		queue_redraw()


func _box(r: Rect2, fill: Color, border: Color = OL) -> void:
	draw_rect(Rect2(r.position - Vector2(1, 1), r.size + Vector2(2, 2)), border)
	draw_rect(r, fill)


func _draw() -> void:
	# Soft ground contact shadow
	draw_rect(Rect2(-18, 7, 36, 5), Color(0.05, 0.05, 0.08, 0.35))

	match station_type:
		"bakery":
			_draw_bakery()
		"tavern":
			_draw_tavern()
		"forge":
			_draw_forge()
		"alchemy":
			_draw_alchemy()
		"market":
			_draw_market()
		"mine":
			_draw_mine()
		"arcane":
			_draw_arcane()
		"herbs":
			_draw_herbs()
		"farm":
			_draw_farm()
		"pier":
			_draw_pier()
		"courier":
			_draw_courier()
		"guard":
			_draw_guard()
		"dining_table":
			_draw_dining_table()


func _draw_bakery() -> void:
	# Brick oven (left) + wooden bread counter (right)
	_box(Rect2(-18, -14, 15, 22), STONE)
	draw_rect(Rect2(-17, -13, 13, 4), STONE_HI)
	# Glowing oven fire mouth
	var flick := 0.8 + 0.2 * sin(_t)
	_box(Rect2(-15, -4, 9, 8), Color(0.18, 0.08, 0.06))
	draw_rect(Rect2(-14, -2, 7, 5), Color(1.0 * flick, 0.48 * flick, 0.12))
	draw_rect(Rect2(-12, 0, 3, 3), Color(1.0, 0.88, 0.35))
	# Bread display counter
	_box(Rect2(-1, -4, 20, 12), WOOD)
	draw_rect(Rect2(-1, -4, 20, 3), WOOD_HI)
	draw_rect(Rect2(-1, 5, 20, 3), WOOD_SH)
	# Golden bread loaves neatly lined on counter
	for i in range(mini(4, _item_count)):
		var bx := 1.0 + float(i) * 4.5
		_box(Rect2(bx, -8, 4, 3), Color(0.94, 0.68, 0.24))
		draw_rect(Rect2(bx + 1, -8, 2, 1), Color(1.0, 0.9, 0.55))


func _draw_tavern() -> void:
	# Wooden kitchen counter + burgundy striped awning + steaming soup pot
	_box(Rect2(-18, -3, 36, 11), WOOD)
	draw_rect(Rect2(-18, -3, 36, 3), WOOD_HI)
	draw_rect(Rect2(-18, 5, 36, 3), WOOD_SH)
	# Awning posts & canopy
	draw_rect(Rect2(-17, -17, 2, 14), WOOD_SH)
	draw_rect(Rect2(15, -17, 2, 14), WOOD_SH)
	_box(Rect2(-19, -20, 38, 6), Color(0.68, 0.18, 0.26))
	for sx in range(-17, 17, 6):
		draw_rect(Rect2(sx, -20, 3, 6), Color(0.94, 0.88, 0.78))
	# Steaming soup cauldron on left of counter
	_box(Rect2(-14, -9, 10, 6), Color(0.24, 0.22, 0.28))
	draw_rect(Rect2(-13, -9, 8, 2), Color(0.96, 0.56, 0.18))
	var steam_y := -12.0 - fmod(_t, 3.0)
	draw_rect(Rect2(-10, steam_y, 2, 2), Color(1, 1, 1, 0.65))
	# Soup bowls served on counter
	for i in range(mini(4, _item_count)):
		var bx := -1.0 + float(i) * 4.5
		_box(Rect2(bx, -7, 4, 3), Color(0.88, 0.82, 0.72))
		draw_rect(Rect2(bx + 1, -7, 2, 1), Color(0.96, 0.56, 0.18))


func _draw_forge() -> void:
	# Glowing stone forge + anvil + wooden weapon rack
	_box(Rect2(-18, -12, 14, 20), STONE)
	var flick := 0.82 + 0.18 * sin(_t * 1.4)
	_box(Rect2(-15, -6, 8, 6), Color(1.0 * flick, 0.42 * flick, 0.1))
	draw_rect(Rect2(-13, -4, 4, 3), Color(1.0, 0.88, 0.35))
	# Iron anvil in center
	_box(Rect2(-2, -1, 10, 8), STONE_SH)
	draw_rect(Rect2(-3, -2, 12, 3), STONE_HI)
	# Weapon rack on right holding forged swords!
	_box(Rect2(10, -10, 10, 18), WOOD_SH)
	draw_rect(Rect2(11, -9, 8, 2), WOOD_HI)
	for i in range(mini(3, _item_count)):
		var sx := 12.0 + float(i) * 3.0
		draw_rect(Rect2(sx, -14, 1.5, 11), Color(0.82, 0.9, 1.0))
		draw_rect(Rect2(sx - 1, -4, 3.5, 1.5), Color(0.95, 0.75, 0.25))


func _draw_alchemy() -> void:
	# Apothecary table with emerald runner + potion shelf!
	_box(Rect2(-17, -4, 34, 12), WOOD)
	draw_rect(Rect2(-17, -4, 34, 3), WOOD_HI)
	draw_rect(Rect2(-6, -4, 12, 11), Color(0.18, 0.56, 0.48))
	# Glowing potion bottles neatly arranged on the table
	for i in range(mini(5, maxi(2, _item_count))):
		var px := -14.0 + float(i) * 6.0
		var col := Color(0.95, 0.36, 0.68) if i % 2 == 0 else Color(0.28, 0.9, 0.58)
		_box(Rect2(px, -9, 4, 5), col)
		draw_rect(Rect2(px + 1, -11, 2, 2), Color(0.82, 0.68, 0.48))
		draw_rect(Rect2(px + 1, -8, 1, 2), Color(1, 1, 1, 0.75))


func _draw_market() -> void:
	# Grand Market Stall with Teal & Gold striped awning + goods & gold stacks!
	_box(Rect2(-20, -3, 40, 11), WOOD)
	draw_rect(Rect2(-20, -3, 40, 3), WOOD_HI)
	draw_rect(Rect2(-20, 5, 40, 3), WOOD_SH)
	draw_rect(Rect2(-19, -18, 2, 15), WOOD_SH)
	draw_rect(Rect2(17, -18, 2, 15), WOOD_SH)
	_box(Rect2(-21, -21, 42, 6), Color(0.16, 0.52, 0.58))
	for sx in range(-19, 19, 6):
		draw_rect(Rect2(sx, -21, 3, 6), Color(0.96, 0.8, 0.26))
	# Displayed wares + gleaming gold coin stacks
	_box(Rect2(-16, -8, 7, 5), Color(0.92, 0.68, 0.26))
	_box(Rect2(-6, -8, 6, 5), Color(0.95, 0.38, 0.7))
	for i in range(mini(4, maxi(1, _item_count / 3))):
		var gx := 4.0 + float(i) * 4.0
		_box(Rect2(gx, -8, 3, 5), Color(1.0, 0.85, 0.22))


func _draw_mine() -> void:
	# Wooden mine ore cart on iron rails + ore chunks inside!
	draw_rect(Rect2(-20, 6, 40, 2), STONE_SH)
	_box(Rect2(-14, -6, 28, 12), WOOD_SH)
	draw_rect(Rect2(-13, -5, 26, 3), WOOD_HI)
	# Cart wheels
	_box(Rect2(-11, 5, 4, 4), STONE_HI)
	_box(Rect2(7, 5, 4, 4), STONE_HI)
	# Sparkling iron ore chunks heaped inside cart
	for i in range(mini(5, maxi(1, _item_count))):
		var ox := -11.0 + float(i) * 4.8
		_box(Rect2(ox, -10, 5, 4), STONE_HI)
		draw_rect(Rect2(ox + 1, -9, 2, 2), Color(0.82, 0.92, 1.0))


func _draw_arcane() -> void:
	# Carved stone arcane study pedestal with purple velvet cloth + floating rune crystals
	_box(Rect2(-13, -6, 26, 14), STONE)
	draw_rect(Rect2(-12, -5, 24, 3), STONE_HI)
	draw_rect(Rect2(-6, -5, 12, 12), Color(0.42, 0.18, 0.62))
	draw_rect(Rect2(-5, 5, 10, 2), Color(0.95, 0.8, 0.28))
	var bob := sin(_t) * 1.5
	for i in range(mini(4, maxi(1, _item_count))):
		var rx := -9.0 + float(i) * 5.5
		_box(Rect2(rx, -12 + bob, 4, 6), Color(0.68, 0.35, 1.0))
		draw_rect(Rect2(rx + 1, -10 + bob, 2, 2), Color(1.0, 0.94, 0.65))


func _draw_herbs() -> void:
	# Herbalist wooden workbench + flower planter box + herb baskets
	_box(Rect2(-16, -4, 32, 12), WOOD)
	draw_rect(Rect2(-16, -4, 32, 3), WOOD_HI)
	# Planter box on left
	_box(Rect2(-14, -9, 10, 5), Color(0.24, 0.66, 0.3))
	draw_rect(Rect2(-12, -10, 2, 2), Color(1.0, 0.88, 0.28))
	draw_rect(Rect2(-8, -10, 2, 2), Color(1.0, 0.55, 0.82))
	# Woven herb baskets on table
	for i in range(mini(3, maxi(1, _item_count))):
		var hx := -1.0 + float(i) * 6.0
		_box(Rect2(hx, -8, 5, 4), Color(0.66, 0.44, 0.22))
		draw_rect(Rect2(hx + 1, -10, 3, 2), Color(0.32, 0.82, 0.38))


func _draw_farm() -> void:
	# Wooden harvest crate & grain sack beside the barn
	_box(Rect2(-15, -5, 16, 13), WOOD)
	draw_rect(Rect2(-14, -4, 14, 3), WOOD_HI)
	for i in range(mini(4, maxi(1, _item_count))):
		var wx := -13.0 + float(i) * 3.5
		draw_rect(Rect2(wx, -10, 2.5, 6), Color(0.95, 0.82, 0.26))
	# Plump burlap grain sack on right
	_box(Rect2(4, -4, 10, 12), Color(0.76, 0.64, 0.44))
	draw_rect(Rect2(6, -6, 6, 2), Color(0.55, 0.42, 0.26))


func _draw_pier() -> void:
	# Lakeside wooden fishing dock jutting cleanly over the blue pond water + fish barrel!
	_box(Rect2(-24, -4, 40, 12), WOOD)
	for px in range(-22, 16, 5):
		draw_rect(Rect2(px, -4, 1, 12), WOOD_SH)
	# Support pilings into water
	draw_rect(Rect2(-22, 8, 3, 4), WOOD_SH)
	draw_rect(Rect2(-6, 8, 3, 4), WOOD_SH)
	# Wooden fish barrel on right (land side) of pier
	_box(Rect2(8, -10, 9, 11), WOOD_SH)
	draw_rect(Rect2(9, -9, 7, 2), STONE_HI)
	if _item_count > 0:
		draw_rect(Rect2(10, -12, 5, 3), Color(0.35, 0.8, 0.98))


func _draw_dining_table() -> void:
	# Left & Right wooden stools for customers!
	_box(Rect2(-22, 0, 7, 6), WOOD)
	draw_rect(Rect2(-22, 0, 7, 2), WOOD_HI)
	_box(Rect2(15, 0, 7, 6), WOOD)
	draw_rect(Rect2(15, 0, 7, 2), WOOD_HI)
	# Central wooden dining table with tablecloth + warm soup bowls & mugs
	_box(Rect2(-12, -5, 24, 13), WOOD)
	draw_rect(Rect2(-12, -5, 24, 3), WOOD_HI)
	draw_rect(Rect2(-12, 5, 24, 3), WOOD_SH)
	draw_rect(Rect2(-5, -5, 10, 11), Color(0.92, 0.88, 0.8))
	# Bowls & wooden mug on table
	_box(Rect2(-9, -8, 5, 3), Color(0.9, 0.85, 0.76))
	draw_rect(Rect2(-8, -8, 3, 1), Color(0.96, 0.56, 0.18))
	_box(Rect2(4, -8, 5, 3), Color(0.9, 0.85, 0.76))
	draw_rect(Rect2(5, -8, 3, 1), Color(0.96, 0.56, 0.18))
	_box(Rect2(-1, -9, 3, 4), WOOD_HI)


func _draw_courier() -> void:
	# Courier post with blue flag + stacked trade crates!
	draw_rect(Rect2(-16, -18, 3, 26), WOOD_SH)
	_box(Rect2(-13, -17, 10, 6), Color(0.22, 0.68, 0.92))
	_box(Rect2(-6, -4, 22, 12), WOOD)
	draw_rect(Rect2(-6, -4, 22, 3), WOOD_HI)
	for i in range(mini(3, maxi(1, _item_count))):
		var cx := -4.0 + float(i) * 7.0
		_box(Rect2(cx, -10, 6, 6), Color(0.72, 0.48, 0.26))
		draw_rect(Rect2(cx, -8, 6, 2), Color(0.32, 0.82, 0.98))


func _draw_guard() -> void:
	# Guard command post with crimson banner + shield rack!
	draw_rect(Rect2(-15, -19, 3, 27), WOOD_SH)
	_box(Rect2(-12, -18, 9, 12), Color(0.78, 0.18, 0.24))
	draw_rect(Rect2(-9, -15, 3, 5), Color(0.96, 0.82, 0.28))
	_box(Rect2(-1, -4, 17, 12), STONE)
	draw_rect(Rect2(0, -3, 15, 3), STONE_HI)
	_box(Rect2(4, -9, 7, 7), Color(0.78, 0.84, 0.94))
	draw_rect(Rect2(6, -7, 3, 3), Color(0.85, 0.22, 0.26))
