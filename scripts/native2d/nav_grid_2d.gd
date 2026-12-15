extends RefCounted
## Port of upstream NavSystem: cardinal A*, obstacle footprints, Bresenham
## line-of-sight smoothing. Native cells are now Vector2i, including negative IDs.
const CELL_SIZE := 1.0
const DISABLE_MARGIN_CELLS := 0.5
var astar: AStarGrid2D
var revision: int = 0
var _owners: Dictionary = {}
var _counts: Dictionary = {}
const ROUTE_CACHE_LIMIT: int = 512
var _route_cache: Dictionary = {}
var _route_order: Array[Vector4i] = []
var _route_revision: int = -1
var _path_queries: int = 0
var _path_cache_hits: int = 0
var _direct_routes: int = 0
var _astar_searches: int = 0


func path_stats() -> Dictionary:
	return {"queries": _path_queries, "cache_hits": _path_cache_hits, "direct_routes": _direct_routes, "astar_searches": _astar_searches, "cached_routes": _route_cache.size()}


func _reset_route_cache() -> void:
	_route_cache.clear()
	_route_order.clear()
	_route_revision = revision


func _store_route(key: Vector4i, route: Array[Vector2]) -> void:
	if _route_order.size() >= ROUTE_CACHE_LIMIT:
		_route_cache.erase(_route_order.pop_front())
	_route_order.append(key)
	_route_cache[key] = route



func build_grid(half_x: float, half_y: float) -> void:
	var hx: int = maxi(1, ceili(half_x / CELL_SIZE))
	var hy: int = maxi(1, ceili(half_y / CELL_SIZE))
	astar = AStarGrid2D.new()
	astar.region = Rect2i(-hx, -hy, 2 * hx + 1, 2 * hy + 1)
	astar.cell_size = Vector2.ONE * CELL_SIZE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	_owners.clear()
	_counts.clear()
	revision += 1
	_reset_route_cache()
	_path_queries = 0
	_path_cache_hits = 0
	_direct_routes = 0
	_astar_searches = 0


func is_ready() -> bool:
	return astar != null


func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(roundi(pos.x / CELL_SIZE), roundi(pos.y / CELL_SIZE))


func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL_SIZE


func is_cell_walkable(cell: Vector2i) -> bool:
	return is_ready() and astar.region.has_point(cell) and not astar.is_point_solid(cell)


func reserve_area(owner: String, centre: Vector2, footprint: Vector2) -> void:
	if not is_ready() or owner.is_empty():
		return
	var cells: Array[Vector2i] = _cells_in_rect(centre, footprint)
	if _owners.has(owner) and _owners[owner] == cells:
		return
	release_area(owner)
	_owners[owner] = cells
	for cell in cells:
		_counts[cell] = int(_counts.get(cell, 0)) + 1
		astar.set_point_solid(cell, true)
	revision += 1


func release_area(owner: String) -> void:
	if not is_ready() or not _owners.has(owner):
		return
	var cells: Array = _owners[owner]
	for raw in cells:
		var cell: Vector2i = raw
		var count: int = int(_counts.get(cell, 0)) - 1
		if count <= 0:
			_counts.erase(cell)
			astar.set_point_solid(cell, false)
		else:
			_counts[cell] = count
	_owners.erase(owner)
	revision += 1


func _cells_in_rect(centre: Vector2, footprint: Vector2) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var half: Vector2 = footprint.abs() * 0.5 + Vector2.ONE * CELL_SIZE * DISABLE_MARGIN_CELLS
	var low: Vector2 = (centre - half) / CELL_SIZE
	var high: Vector2 = (centre + half) / CELL_SIZE
	var min_x: int = maxi(ceili(low.x), astar.region.position.x)
	var min_y: int = maxi(ceili(low.y), astar.region.position.y)
	var max_x: int = mini(floori(high.x), astar.region.end.x - 1)
	var max_y: int = mini(floori(high.y), astar.region.end.y - 1)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			result.append(Vector2i(x, y))
	return result


func _nearest_walkable(pos: Vector2) -> Variant:
	if not is_ready():
		return null
	var cell: Vector2i = world_to_cell(pos)
	if is_cell_walkable(cell):
		return cell
	cell.x = clampi(cell.x, astar.region.position.x, astar.region.end.x - 1)
	cell.y = clampi(cell.y, astar.region.position.y, astar.region.end.y - 1)
	var best: Variant = null
	var best_distance: float = INF
	var extent: int = maxi(astar.region.size.x, astar.region.size.y)
	# Scan concentric borders; deterministic ordering resolves equal distances.
	for radius in range(extent):
		var x0: int = maxi(cell.x - radius, astar.region.position.x)
		var x1: int = mini(cell.x + radius, astar.region.end.x - 1)
		var y0: int = maxi(cell.y - radius, astar.region.position.y)
		var y1: int = mini(cell.y + radius, astar.region.end.y - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				if maxi(absi(x - cell.x), absi(y - cell.y)) != radius:
					continue
				var candidate := Vector2i(x, y)
				if not is_cell_walkable(candidate):
					continue
				var d: float = cell_to_world(candidate).distance_squared_to(pos)
				if d < best_distance:
					best_distance = d
					best = candidate
		# A candidate outside the next ring cannot beat this distance.
		if best != null and float(radius) * CELL_SIZE > sqrt(best_distance):
			break
	return best


func find_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not is_ready() or not from.is_finite() or not to.is_finite():
		return out
	_path_queries += 1
	if _route_revision != revision:
		_reset_route_cache()
	var first: Variant = _nearest_walkable(from)
	var last: Variant = _nearest_walkable(to)
	if first == null or last == null:
		return out
	var start_cell: Vector2i = first
	var end_cell: Vector2i = last
	var key := Vector4i(start_cell.x, start_cell.y, end_cell.x, end_cell.y)
	if _route_cache.has(key):
		_path_cache_hits += 1
		out.assign(_route_cache[key])
	else:
		var start_at: Vector2 = cell_to_world(start_cell)
		var end_at: Vector2 = cell_to_world(end_cell)
		if start_cell == end_cell:
			out.append(start_at)
			_direct_routes += 1
		elif has_line_of_sight(start_at, end_at):
			out.append(start_at)
			out.append(end_at)
			_direct_routes += 1
		else:
			_astar_searches += 1
			var ids: Array[Vector2i] = astar.get_id_path(start_cell, end_cell)
			for cell in ids:
				out.append(cell_to_world(cell))
			out = _smooth_path(out)
		# Store a separate array: exact click tails must not mutate the cache.
		_store_route(key, out.duplicate())
	if out.is_empty():
		return out
	# Preserve exact clicks, never append a blocked or out-of-bounds target.
	if is_cell_walkable(world_to_cell(to)) and out[-1].distance_to(to) > 0.01:
		if out.size() >= 2 and has_line_of_sight(out[-2], to):
			out[-1] = to
		else:
			out.append(to)
	return out


func _smooth_path(path: Array[Vector2]) -> Array[Vector2]:
	# Same greedy lookahead as the previous remove_at loop, but without
	# repeatedly shifting the remaining elements.
	if path.size() <= 2:
		return path.duplicate()
	var points: Array[Vector2] = [path[0]]
	for i in range(1, path.size() - 1):
		if not has_line_of_sight(points[-1], path[i + 1]):
			points.append(path[i])
	points.append(path[-1])
	return points


func is_reserved_by(owner: String, cell: Vector2i) -> bool:
	return _owners.has(owner) and _owners[owner].has(cell)


func has_line_of_sight(from: Vector2, to: Vector2) -> bool:
	return is_ready() and from.is_finite() and to.is_finite() and first_blocked_cell(from, to) == null


func first_blocked_cell(from: Vector2, to: Vector2) -> Variant:
	# Same traversal and corner protection used by navigation smoothing.
	if not is_ready() or not from.is_finite() or not to.is_finite():
		return null
	var a: Vector2i = world_to_cell(from)
	var b: Vector2i = world_to_cell(to)
	var dx: int = absi(b.x - a.x)
	var dy: int = absi(b.y - a.y)
	var sx: int = 1 if a.x < b.x else -1
	var sy: int = 1 if a.y < b.y else -1
	var err: int = dx - dy
	var current: Vector2i = a
	while true:
		if not is_cell_walkable(current):
			return current
		if current == b:
			return null
		var e2: int = err * 2
		var step_x: bool = e2 > -dy
		var step_y: bool = e2 < dx
		# Preserve upstream corner protection when smoothing.
		if step_x and step_y:
			if not is_cell_walkable(current + Vector2i(sx, 0)):
				return current + Vector2i(sx, 0)
			if not is_cell_walkable(current + Vector2i(0, sy)):
				return current + Vector2i(0, sy)
		if step_x:
			err -= dy
			current.x += sx
		if step_y:
			err += dx
			current.y += sy
	return null
