extends RefCounted
class_name VillagePathfinder
## Smart road-preferring A* grid pathfinder built on Godot 4.5's native [AStarGrid2D].
##
## Scans the active village map's `Ground`, `WaterAndCliffs`, `Structures`, and `Workstations`:
## - Village roads & cobblestone get low traversal cost (`1.0`) so NPCs naturally follow roads
## - Open grass gets higher cost (`3.4`) so NPCs only cut across grass when reaching a station
## - Ponds, cliffs, houses, barns, tree trunks, and workstations are marked solid obstacles

var astar: AStarGrid2D = AStarGrid2D.new()
var map_origin: Vector2 = Vector2.ZERO
var grid_w: int = 92
var grid_h: int = 60
var tile_size: float = 16.0


func build_from_map(map_root: Node2D) -> void:
	map_origin = map_root.global_position
	var ground := map_root.get_node_or_null("Ground") as TileMapLayer
	var wc := map_root.get_node_or_null("WaterAndCliffs") as TileMapLayer
	var decor := map_root.get_node_or_null("GroundDecor") as TileMapLayer
	var structs := map_root.get_node_or_null("Structures") as TileMapLayer

	if ground:
		var used := ground.get_used_rect()
		grid_w = maxi(72, used.end.x)
		grid_h = maxi(46, used.end.y)

	astar.region = Rect2i(0, 0, grid_w, grid_h)
	astar.cell_size = Vector2(tile_size, tile_size)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()

	# 1. Default grass cost = 3.4, Village roads (sand/dirt autotiles) = 1.0!
	for y in range(grid_h):
		for x in range(grid_w):
			var cell := Vector2i(x, y)
			var weight := 3.4
			if ground:
				var atlas := ground.get_cell_atlas_coords(cell)
				if atlas.x >= 25 and atlas.x <= 27 and atlas.y >= 12 and atlas.y <= 23:
					weight = 1.0
			if decor:
				var datlas := decor.get_cell_atlas_coords(cell)
				if datlas.x == 18 and datlas.y in [11, 13]:
					weight = 0.85
			astar.set_point_weight_scale(cell, weight)

	# 2. Mark solid tiles from WaterAndCliffs (ignoring walkable wooden stairs at ax 35..37, ay 4..5)
	if wc:
		for cell in wc.get_used_cells():
			if not _in_bounds(cell):
				continue
			var atlas := wc.get_cell_atlas_coords(cell)
			var is_stairs := (atlas.x >= 35 and atlas.x <= 37 and atlas.y in [4, 5])
			if not is_stairs:
				astar.set_point_solid(cell, true)

	# 3. Mark solid collidable tiles from Structures
	if structs and structs.tile_set:
		var src := structs.tile_set.get_source(0) as TileSetAtlasSource
		for cell in structs.get_used_cells():
			if not _in_bounds(cell):
				continue
			var atlas := structs.get_cell_atlas_coords(cell)
			if src and src.has_tile(atlas):
				var td := src.get_tile_data(atlas, 0)
				if td and td.get_collision_polygons_count(0) > 0:
					astar.set_point_solid(cell, true)

	# 4. Mark Workstations (leaving dining stools walkable)
	var ws_parent := map_root.get_node_or_null("Workstations")
	if ws_parent:
		for ws in ws_parent.get_children():
			if ws is Node2D:
				var c := world_to_cell(ws.global_position)
				if _in_bounds(c):
					astar.set_point_solid(c, true)


func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local := world_pos - map_origin
	return Vector2i(
		clampi(int(floor(local.x / tile_size)), 0, grid_w - 1),
		clampi(int(floor(local.y / tile_size)), 0, grid_h - 1)
	)


func cell_to_world(cell: Vector2i) -> Vector2:
	return map_origin + Vector2(cell.x * tile_size + tile_size * 0.5, cell.y * tile_size + tile_size * 0.5)


func find_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var start_c := _nearest_walkable(world_to_cell(from_world))
	var end_c := _nearest_walkable(world_to_cell(to_world))
	var id_path := astar.get_id_path(start_c, end_c)
	var out := PackedVector2Array()
	for i in range(1, id_path.size()):
		out.append(cell_to_world(id_path[i]))
	# Always end cleanly at the exact target coordinate (e.g. exact stool or workstation!)
	out.append(to_world)
	return out


func _nearest_walkable(c: Vector2i) -> Vector2i:
	if _in_bounds(c) and not astar.is_point_solid(c):
		return c
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cand := Vector2i(c.x + dx, c.y + dy)
				if _in_bounds(cand) and not astar.is_point_solid(cand):
					return cand
	return c


func _in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < grid_w and c.y < grid_h
