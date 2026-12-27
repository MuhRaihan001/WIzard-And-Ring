extends Node
## Random Village Monster Raid Event Manager (`VillageRaid`).
##
## Periodically spawns monster raids inside active villages (`main_map` / `suncrest_village`).
## Guard and Mage NPCs automatically switch to DEFENDING state and fight alongside the player!
## Press `F8` anytime in a village to trigger a raid immediately.

signal raid_started(raider_count: int)
signal raid_ended(victory: bool)

const SLIME_SCENE := preload("res://entity/enemy/slime.tscn")
const GOBLIN_SCENE := preload("res://entity/enemy/goblin.tscn")

var _raid_active: bool = false
var _active_raiders: Array[BaseEnemy] = []
var _next_raid_timer: float = 85.0
var _raid_map_root: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_next_raid_timer = randf_range(75.0, 105.0)


func is_raid_active() -> bool:
	_prune_raiders()
	return _raid_active and not _active_raiders.is_empty()


func get_nearest_raider(from_pos: Vector2) -> BaseEnemy:
	_prune_raiders()
	var best: BaseEnemy = null
	var best_d := INF
	for r in _active_raiders:
		var d := from_pos.distance_to(r.global_position)
		if d < best_d:
			best_d = d
			best = r
	return best


func _process(delta: float) -> void:
	if TextBox.is_active or ShopUI.is_open():
		return

	if _raid_active:
		_prune_raiders()
		if _active_raiders.is_empty():
			_finish_raid_victory()
		return

	var rd := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	_next_raid_timer -= rd
	if _next_raid_timer <= 0.0:
		_next_raid_timer = randf_range(85.0, 120.0)
		try_start_raid()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_F8 and not TextBox.is_active and not ShopUI.is_open():
			try_start_raid()
			get_viewport().set_input_as_handled()


## Starts a village monster raid if the player is currently inside a village map.
func try_start_raid() -> bool:
	if _raid_active:
		return false
	var village_npcs := _find_village_npcs()
	if village_npcs.size() < 2:
		return false

	var player := _find_active_player()
	if not is_instance_valid(player):
		return false

	var map_root := village_npcs[0].get_parent().get_parent()
	if not is_instance_valid(map_root):
		return false

	_raid_map_root = map_root
	_raid_active = true
	_active_raiders.clear()

	# Spawn 3 raiders near the player's village area (offset ~110..145 px away)
	var count := 3
	for i in range(count):
		var scene: PackedScene = GOBLIN_SCENE if (i % 2 == 1) else SLIME_SCENE
		var enemy := scene.instantiate() as BaseEnemy
		if not enemy:
			continue
		var ang := float(i) * (TAU / float(count)) + randf_range(-0.3, 0.3)
		var spawn_pos := player.global_position + Vector2(cos(ang), sin(ang)) * randf_range(105.0, 140.0)
		enemy.global_position = spawn_pos
		enemy.detection_radius = 420.0
		enemy.leash_radius = 600.0
		enemy.can_respawn = false
		enemy.enemy_name = "Goblin Penyerbu" if (i % 2 == 1) else "Slime Penyerbu"
		map_root.add_child(enemy)
		_active_raiders.append(enemy)

	SFX.play("raid_alarm", 1.0, 0.0)
	CombatFX.screen_flash(Color(0.95, 0.18, 0.15, 0.35), 0.35)
	Camera.shake_camera(10.0, 0.3)
	CombatFX.spawn_floating_title(
		player.global_position + Vector2(0, -32),
		"SERANGAN MONSTER! Lindungi Desa!",
		Color(1.0, 0.28, 0.24)
	)
	raid_started.emit(_active_raiders.size())
	return true


func _finish_raid_victory() -> void:
	_raid_active = false
	_next_raid_timer = randf_range(95.0, 130.0)

	var player := _find_active_player()
	if is_instance_valid(player):
		NpcRelation.set_active_player(player)
		PlayerInventory.add_gold(50)
		SFX.play("relation_up", 1.0, 0.0)
		CombatFX.screen_flash(Color(1.0, 0.92, 0.45, 0.3), 0.3)
		CombatFX.spawn_floating_title(
			player.global_position + Vector2(0, -32),
			"DESA SELAMAT! +50 G & Relasi Warga +10!",
			Color(0.45, 1.0, 0.62)
		)

	for npc in _find_village_npcs():
		NpcRelation.change_score(
			npc.npc_name,
			10,
			false,
			"Kamu menolong desa dari serangan monster!",
			false
		)

	NpcRelation.save_game(false)
	raid_ended.emit(true)


func _prune_raiders() -> void:
	var alive: Array[BaseEnemy] = []
	for r in _active_raiders:
		if is_instance_valid(r) and r.is_alive():
			alive.append(r)
	_active_raiders = alive


func _find_village_npcs() -> Array[VillageNpc]:
	var out: Array[VillageNpc] = []
	var root := get_tree().current_scene
	if root:
		_collect_npcs(root, out)
	return out


func _collect_npcs(node: Node, out: Array[VillageNpc]) -> void:
	if node is VillageNpc and node.is_alive():
		out.append(node as VillageNpc)
	for c in node.get_children():
		_collect_npcs(c, out)


func _find_active_player() -> BaseCharacter:
	var root := get_tree().current_scene
	if not root:
		return null
	return _find_player_rec(root)


func _find_player_rec(node: Node) -> BaseCharacter:
	if node is BaseCharacter and node.visible and node.is_physics_processing() and node.is_alive():
		return node as BaseCharacter
	for c in node.get_children():
		var f := _find_player_rec(c)
		if f:
			return f
	return null
