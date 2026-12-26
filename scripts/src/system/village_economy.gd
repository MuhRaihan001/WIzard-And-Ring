extends Node
## Global Village Economy & Interconnected Ecosystem autoload (`VillageEconomy`).
##
## Tracks live shared resources produced and consumed by NPCs across BOTH
## Magician's Village and Suncrest Town so every NPC's work directly affects others.

signal resource_changed(resource_id: String, new_amount: int)

var stock: Dictionary = {
	"wheat": 3,    # Bram (Farmer) -> Milo (Baker)
	"bread": 2,    # Milo (Baker) -> Nora (Cook) & Elena (Merchant)
	"fish": 3,     # Sera (Fisher) -> Nora (Cook)
	"meal": 2,     # Nora (Cook) -> boosts all Magician's Village morale!
	"herbs": 3,    # Lyra (Gatherer) -> Elder Marcus & Aria (Suncrest Alchemist)
	"rune": 2,     # Elder Marcus -> Master Kael (Suncrest Blacksmith)
	"ore": 3,      # Doran (Miner) -> Master Kael (Blacksmith)
	"weapon": 2,   # Master Kael -> Captain Thorne & Elena (Merchant)
	"potion": 2,   # Aria (Alchemist) -> Captain Thorne & Elena (Merchant)
	"parcel": 2,   # Vex (Courier) -> boosts cross-village deliveries!
	"gold": 10,    # Elena (Merchant) -> town prosperity!
	"patrol": 0,   # Captain Thorne -> town safety!
}

const ITEM_LABELS: Dictionary = {
	"wheat": "Gandum",
	"bread": "Roti Hangat",
	"fish": "Ikan Segar",
	"meal": "Sup Desa",
	"herbs": "Herbal",
	"rune": "Kristal Rune",
	"ore": "Bijih Besi",
	"weapon": "Pedang Sihir",
	"potion": "Ramuan Heal",
	"parcel": "Paket Dagang",
	"gold": "Koin Desa",
	"patrol": "Patroli Aman",
}


func get_stock(resource_id: String) -> int:
	return int(stock.get(resource_id, 0))


func add_resource(resource_id: String, amount: int = 1) -> void:
	if resource_id == "" or amount <= 0:
		return
	stock[resource_id] = get_stock(resource_id) + amount
	resource_changed.emit(resource_id, stock[resource_id])


func try_consume(resource_id: String, amount: int = 1) -> bool:
	if resource_id == "":
		return true
	var cur := get_stock(resource_id)
	if cur >= amount:
		stock[resource_id] = cur - amount
		resource_changed.emit(resource_id, stock[resource_id])
		return true
	return false


func get_label(resource_id: String) -> String:
	return str(ITEM_LABELS.get(resource_id, resource_id))


## Global morale speed multiplier: cooking meals & courier deliveries speed up nearby villagers!
func get_village_morale_multiplier() -> float:
	var bonus: float = 0.0
	if get_stock("meal") > 0:
		bonus += 0.2
	if get_stock("parcel") > 0:
		bonus += 0.15
	return 1.0 + bonus
