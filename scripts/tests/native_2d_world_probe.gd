extends Node
const Grid := preload("res://scripts/native2d/nav_grid_2d.gd")
const Coords := preload("res://scripts/native2d/world_coords.gd")
var failures: int = 0


func _ready() -> void:
	var grid = Grid.new()
	grid.build_grid(8, 5)
	_expect(grid.astar.region.size == Vector2i(17, 11), "Rectangular grid has unique native cells")
	grid.reserve_area("a", Vector2.ZERO, Vector2(2, 2))
	grid.reserve_area("b", Vector2(1, 0), Vector2(2, 2))
	_expect(not grid.is_cell_walkable(Vector2i.ZERO), "Building footprint blocks navigation")
	grid.release_area("a")
	_expect(not grid.is_cell_walkable(Vector2i.ZERO), "Overlapping reservation is preserved")
	grid.release_area("b")
	_expect(grid.is_cell_walkable(Vector2i.ZERO), "Last reservation releases the cell")
	grid.reserve_area("wall", Vector2.ZERO, Vector2(2, 2))
	var path: Array[Vector2] = grid.find_path(Vector2(-5, 0), Vector2(5, 0))
	_expect(path.size() > 2, "Route detours around footprint")
	for i in range(1, path.size()):
		_expect(grid.has_line_of_sight(path[i - 1], path[i]), "Smoothed segment does not cut blocked corner")
	var blocked: Array[Vector2] = grid.find_path(Vector2(-5, 0), Vector2.ZERO)
	_expect(not blocked.is_empty() and blocked[-1] != Vector2.ZERO, "Blocked destination is not appended")
	# Route cache uses canonical grid cells, but each caller owns its path.
	var repeated: Array[Vector2] = grid.find_path(Vector2(-5, 0), Vector2(5.2, 0.1))
	_expect(not repeated.is_empty() and repeated[-1].is_equal_approx(Vector2(5.2, 0.1)), "Cached route preserves fractional click")
	repeated.clear()
	var independent: Array[Vector2] = grid.find_path(Vector2(-5, 0), Vector2(5, 0))
	_expect(independent == path, "Caller mutations cannot corrupt cached route")
	var before: Dictionary = grid.path_stats()
	for i in range(240):
		var result: Array[Vector2] = grid.find_path(Vector2(-5, 0), Vector2(5, 0))
		_expect(result == path, "Repeated army routes remain deterministic")
	var after: Dictionary = grid.path_stats()
	_expect(int(after.cache_hits) - int(before.cache_hits) == 240 and after.astar_searches == before.astar_searches, "240 repeated requests avoid new A-star searches")
	grid.release_area("wall")
	var clear_path: Array[Vector2] = grid.find_path(Vector2(-5, 0), Vector2(5, 0))
	_expect(clear_path.size() == 2, "Obstacle removal invalidates detour and enables direct route")
	grid.reserve_area("wall", Vector2.ZERO, Vector2(2, 2))
	var restored: Array[Vector2] = grid.find_path(Vector2(-5, 0), Vector2(5, 0))
	_expect(restored.size() > 2, "Obstacle placement invalidates direct route")
	var stress = Grid.new()
	stress.build_grid(20, 20)
	for y in range(-15, 16):
		for x in range(-15, 16):
			stress.find_path(Vector2(x, y), Vector2(x, y))
	_expect(int(stress.path_stats().cached_routes) <= Grid.ROUTE_CACHE_LIMIT, "Route cache has a bounded capacity")
	stress.reserve_area("divider", Vector2.ZERO, Vector2(1, 45))
	var unreachable: Array[Vector2] = stress.find_path(Vector2(-5, 0), Vector2(5, 0))
	_expect(unreachable.is_empty(), "Disconnected regions have no route")
	var failed_before: Dictionary = stress.path_stats()
	_expect(stress.find_path(Vector2(-5, 0), Vector2(5, 0)).is_empty(), "Failed routes can be reused")
	_expect(stress.path_stats().astar_searches == failed_before.astar_searches, "Unreachable target avoids repeated expensive search")
	stress.release_area("divider")
	_expect(not stress.find_path(Vector2(-5, 0), Vector2(5, 0)).is_empty(), "Previously unreachable route becomes valid after terrain changes")
	print("[NAV CACHE] ", after)
	_expect(Coords.to_world(Coords.to_pixels(Vector2(-4, 7))).is_equal_approx(Vector2(-4, 7)), "Pixel conversion roundtrip")
	var packed: PackedScene = load("res://scenes/game_2d.tscn") as PackedScene
	var native = packed.instantiate()
	native.enable_ai = false
	native.enable_fog = false
	add_child(native)
	await get_tree().process_frame
	_expect(native.terrain is TileMapLayer, "Native tilemap exists")
	var patches: Node = native.get_node_or_null("GroundPatches")
	var authored: Array = native.map_data.get("ground", {}).get("patches", [])
	_expect(patches != null and patches.get_child_count() == authored.size(), "Authored ground patches are restored in native 2D")
	if patches != null:
		for patch in patches.get_children():
			_expect(patch is Polygon2D and patch.z_index == 0, "Ground patch is visual-only geometry")
			if patch is Polygon2D:
				_expect(patch.vertex_colors.size() == patch.polygon.size(), "Ground patch has per-vertex border fading")

	_expect(native.camera is Camera2D, "Native camera exists")
	_expect(_count_3d(native) == 0, "No 3D nodes in native scene")
	var units: Array = get_tree().get_nodes_in_group("team_%d" % GameState.human_team)
	_expect(units.size() == 10, "Original map spawns original human unit count")
	var group: Array = Selection.groups.get(1, [])
	_expect(group.size() == 8, "Original squad group is preserved")
	if not group.is_empty():
		var squad: Node = preload("res://scripts/core/squad.gd").for_unit(group[0])
		_expect(squad != null and squad.alive_members().size() == 8, "Original squad coordinator tracks all native members")
	var p = GameState.get_player(GameState.human_team)
	_expect(p != null and p.gold == 500, "Original starting economy is preserved")
	if not units.is_empty():
		var unit = units[0]
		_expect(unit is CharacterBody2D, "Native character body exists")
		var start: Vector2 = unit.world_position_2d()
		var goal: Vector2 = start + Vector2(0, 5)
		Selection.select_units([unit])
		_expect(Selection.has_units(), "Existing Selection accepts native unit")
		var response: Dictionary = CommandBus.submit_move_2d(GameState.human_team, [unit], goal)
		_expect(bool(response.get("ok", false)) and int(response.get("applied", 0)) == 1, "Original CommandBus dispatches native movement")
		for tick in range(180):
			await get_tree().physics_frame
			if unit.state == 0:
				break
		_expect(unit.world_position_2d().distance_to(goal) < 0.35, "Native movement reaches the commanded point")
	Selection.clear()
	if failures == 0:
		print("[PASS] native 2D navigation and world probe")
	get_tree().quit(0 if failures == 0 else 1)


func _count_3d(root: Node) -> int:
	var n: int = 1 if root is Node3D else 0
	for child in root.get_children():
		n += _count_3d(child)
	return n


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
