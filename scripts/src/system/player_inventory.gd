extends Node
## Global Player Economy & Inventory autoload (`PlayerInventory`).
##
## Tracks player gold, owned items, usable consumables/gear, enemy loot drops,
## and relationship-adjusted buy/sell prices for every village NPC.

signal gold_changed(new_gold: int, delta: int)
signal inventory_changed()
signal weapon_upgraded(total_bonus: float)

const ITEMS: Dictionary = {
	"wheat": {
		"name": "Gandum",
		"category": "consumable",
		"base_price": 10,
		"sell_price": 6,
		"heal_hp": 0.0,
		"heal_stamina": 15.0,
		"desc": "Hasil panen ladang. (+15 ST)",
		"color": Color(0.95, 0.82, 0.3),
	},
	"bread": {
		"name": "Roti Hangat",
		"category": "consumable",
		"base_price": 22,
		"sell_price": 13,
		"heal_hp": 25.0,
		"heal_stamina": 30.0,
		"desc": "Roti panggang desa. (+25 HP, +30 ST)",
		"color": Color(0.96, 0.72, 0.36),
	},
	"fish": {
		"name": "Ikan Segar",
		"category": "consumable",
		"base_price": 18,
		"sell_price": 10,
		"heal_hp": 18.0,
		"heal_stamina": 20.0,
		"desc": "Ikan sungai segar. (+18 HP, +20 ST)",
		"color": Color(0.38, 0.86, 1.0),
	},
	"meal": {
		"name": "Sup Desa",
		"category": "consumable",
		"base_price": 38,
		"sell_price": 22,
		"heal_hp": 55.0,
		"heal_stamina": 60.0,
		"desc": "Hidangan hangat penuh gizi. (+55 HP, +60 ST)",
		"color": Color(1.0, 0.62, 0.28),
	},
	"herbs": {
		"name": "Herbal",
		"category": "consumable",
		"base_price": 16,
		"sell_price": 9,
		"heal_hp": 22.0,
		"heal_stamina": 10.0,
		"desc": "Daun obat alami. (+22 HP, +10 ST)",
		"color": Color(0.38, 0.92, 0.48),
	},
	"potion": {
		"name": "Ramuan Heal",
		"category": "consumable",
		"base_price": 45,
		"sell_price": 26,
		"heal_hp": 75.0,
		"heal_stamina": 35.0,
		"desc": "Ramuan alkemis. (+75 HP, +35 ST)",
		"color": Color(1.0, 0.36, 0.68),
	},
	"rune": {
		"name": "Kristal Rune",
		"category": "consumable",
		"base_price": 55,
		"sell_price": 32,
		"heal_hp": 25.0,
		"heal_stamina": 100.0,
		"desc": "Energi mana murni. (+25 HP, +100 ST)",
		"color": Color(0.68, 0.45, 1.0),
	},
	"ore": {
		"name": "Bijih Besi",
		"category": "material",
		"base_price": 24,
		"sell_price": 15,
		"heal_hp": 0.0,
		"heal_stamina": 0.0,
		"desc": "Bahan tambang bernilai jual.",
		"color": Color(0.75, 0.82, 0.92),
	},
	"weapon": {
		"name": "Pedang Sihir",
		"category": "gear",
		"base_price": 110,
		"sell_price": 65,
		"damage_bonus": 6.0,
		"desc": "Tempaan ahli. Pakai: +6 ATK permanen!",
		"color": Color(0.35, 0.95, 0.9),
	},
	"parcel": {
		"name": "Paket Dagang",
		"category": "consumable",
		"base_price": 34,
		"sell_price": 20,
		"heal_hp": 35.0,
		"heal_stamina": 45.0,
		"desc": "Bekal perjalanan kurir. (+35 HP, +45 ST)",
		"color": Color(0.5, 0.85, 1.0),
	},
	"slime_gel": {
		"name": "Inti Monster",
		"category": "material",
		"base_price": 22,
		"sell_price": 18,
		"heal_hp": 0.0,
		"heal_stamina": 0.0,
		"desc": "Drop monster. Jual ke NPC untuk koin!",
		"color": Color(0.55, 1.0, 0.65),
	},
}

var gold: int = 120
var items: Dictionary = {
	"bread": 2,
	"potion": 1,
}
var equipped_weapon_bonus: float = 0.0


func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	SFX.play("coin", -1.5, 0.05)
	gold_changed.emit(gold, amount)


func spend_gold(amount: int) -> bool:
	if amount <= 0:
		return true
	if gold < amount:
		return false
	gold -= amount
	gold_changed.emit(gold, -amount)
	return true


func add_item(item_id: String, qty: int = 1) -> void:
	if item_id == "" or qty <= 0 or not ITEMS.has(item_id):
		return
	items[item_id] = get_item_count(item_id) + qty
	inventory_changed.emit()


func remove_item(item_id: String, qty: int = 1) -> bool:
	if qty <= 0:
		return true
	var cur := get_item_count(item_id)
	if cur < qty:
		return false
	var left := cur - qty
	if left <= 0:
		items.erase(item_id)
	else:
		items[item_id] = left
	inventory_changed.emit()
	return true


func get_item_count(item_id: String) -> int:
	return int(items.get(item_id, 0))


func get_item_info(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {})


func get_item_name(item_id: String) -> String:
	var info := get_item_info(item_id)
	return str(info.get("name", item_id))


## Returns the buy price multiplier based on the player's relationship with [param npc_id].
func get_buy_multiplier(npc_id: String) -> float:
	match NpcRelation.get_npc_tier(npc_id):
		NpcRelation.Tier.TRUSTED:
			return 0.75
		NpcRelation.Tier.FRIENDLY:
			return 0.88
		NpcRelation.Tier.NEUTRAL:
			return 1.00
		NpcRelation.Tier.COLD:
			return 1.20
		NpcRelation.Tier.HOSTILE:
			return 1.50
	return 1.00


## Returns the sell price multiplier based on the player's relationship with [param npc_id].
func get_sell_multiplier(npc_id: String) -> float:
	match NpcRelation.get_npc_tier(npc_id):
		NpcRelation.Tier.TRUSTED:
			return 1.20
		NpcRelation.Tier.FRIENDLY:
			return 1.10
		NpcRelation.Tier.NEUTRAL:
			return 1.00
		NpcRelation.Tier.COLD:
			return 0.80
		NpcRelation.Tier.HOSTILE:
			return 0.60
	return 1.00


## Returns the final gold cost to buy [param item_id] from [param npc_id].
func get_buy_price(item_id: String, npc_id: String) -> int:
	var base: int = int(get_item_info(item_id).get("base_price", 20))
	return maxi(1, int(round(float(base) * get_buy_multiplier(npc_id))))


## Returns the final gold earned when selling [param item_id] to [param npc_id].
func get_sell_price(item_id: String, npc_id: String) -> int:
	var base: int = int(get_item_info(item_id).get("sell_price", 10))
	return maxi(1, int(round(float(base) * get_sell_multiplier(npc_id))))


## Returns a short Indonesian badge explaining the current price modifier for [param npc_id].
func get_price_modifier_label(npc_id: String) -> String:
	match NpcRelation.get_npc_tier(npc_id):
		NpcRelation.Tier.TRUSTED:
			return "Sahabat: Diskon 25%"
		NpcRelation.Tier.FRIENDLY:
			return "Akrab: Diskon 12%"
		NpcRelation.Tier.NEUTRAL:
			return "Netral: Harga Normal"
		NpcRelation.Tier.COLD:
			return "Dingin: +20% Mahal"
		NpcRelation.Tier.HOSTILE:
			return "Bermusuhan: +50% Mahal"
	return "Harga Normal"


## Returns the list of item IDs sold/distributed by an NPC based on their role & output.
func get_npc_shop_items(role: String, produces_resource: String) -> Array[String]:
	var result: Array[String] = []
	match role:
		"farming":
			result = ["wheat"]
		"baking":
			result = ["bread", "wheat"]
		"fishing":
			result = ["fish"]
		"cooking":
			result = ["meal", "bread", "fish"]
		"gather_herbs":
			result = ["herbs", "potion"]
		"study_magic":
			result = ["rune", "herbs"]
		"mining":
			result = ["ore"]
		"blacksmith":
			result = ["weapon", "ore"]
		"alchemy":
			result = ["potion", "herbs", "rune"]
		"courier":
			result = ["parcel", "bread", "potion"]
		"merchant":
			result = ["bread", "meal", "potion", "rune", "weapon"]
		"patrol_guard":
			result = ["potion", "bread", "weapon"]
		_:
			if produces_resource != "" and ITEMS.has(produces_resource):
				result = [produces_resource]
			else:
				result = ["bread", "potion"]

	if produces_resource != "" and ITEMS.has(produces_resource) and produces_resource not in result:
		result.push_front(produces_resource)
	return result


## Returns the character animation name corresponding to [param item_id].
func get_item_anim_name(item_id: String) -> String:
	match item_id:
		"bread", "wheat", "fish", "meal", "parcel":
			return "eat_bread"
		"potion", "herbs":
			return "drink_potion"
		"rune":
			return "use_rune"
		"weapon":
			return "equip_weapon"
		_:
			return "eat_bread"


## Uses a consumable or gear item on [param player]. Returns a status message.
func use_item(item_id: String, player: BaseCharacter) -> String:
	if get_item_count(item_id) <= 0:
		return "Item tidak tersedia."
	var info := get_item_info(item_id)
	var cat: String = str(info.get("category", "material"))
	if cat == "material":
		return "Bahan ini hanya untuk dijual ke NPC."
	if not is_instance_valid(player):
		return "Karakter tidak ditemukan."

	var anim_name := get_item_anim_name(item_id)

	if cat == "gear":
		var bonus := float(info.get("damage_bonus", 5.0))
		remove_item(item_id, 1)
		equipped_weapon_bonus += bonus
		weapon_upgraded.emit(equipped_weapon_bonus)
		player.play_item_animation(anim_name)
		SFX.play("equip", 0.5, 0.03)
		CombatFX.spawn_shockwave(player.global_position, 42.0, Color(0.35, 0.95, 0.9), 0.35, 3.0)
		CombatFX.spawn_floating_title(player.global_position + Vector2(0, -24), "+%d ATK!" % int(bonus), Color(0.35, 0.95, 0.9))
		return "ATK naik +%d! (Total bonus: +%d)" % [int(bonus), int(equipped_weapon_bonus)]

	var hp_gain := float(info.get("heal_hp", 0.0))
	var st_gain := float(info.get("heal_stamina", 0.0))
	remove_item(item_id, 1)
	player.play_item_animation(anim_name)
	match anim_name:
		"eat_bread":
			SFX.play("eat", 0.0, 0.06)
		"use_rune":
			SFX.play("skill_cast", 0.0, 0.04)
		_:
			SFX.play("potion", -0.5, 0.04)
	if hp_gain > 0.0:
		player.add_health(hp_gain)
	if st_gain > 0.0:
		player.add_stamina(st_gain)
	CombatFX.spawn_shockwave(player.global_position, 32.0, Color(0.4, 0.95, 0.55), 0.28, 2.5)
	CombatFX.spawn_floating_title(player.global_position + Vector2(0, -22), "Pakai %s" % get_item_name(item_id), Color(0.45, 1.0, 0.6))
	return "Memakai %s!" % get_item_name(item_id)
