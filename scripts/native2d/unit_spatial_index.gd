extends RefCounted
## Broadphase for native unit proximity. Rebuilt at most once per physics
## frame (or after a spawn/teleport). Exact positions checked at query time.
const CELL_SIZE := 8.0
const MOTION_MARGIN := 2.0
var _cells: Dictionary = {}
# Preserve original group traversal order for nearest-target ties.
var _order: Dictionary = {}
var last_candidates: int = 0
var indexed_count: int = 0


func _cell(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL_SIZE).floor())


func rebuild(actors: Array) -> void:
	_cells.clear()
	_order.clear()
	indexed_count = 0
	for actor in actors:
		if not is_instance_valid(actor) or not actor is Node2D or actor.dead:
			continue
		var cell: Vector2i = _cell(actor.world_position_2d())
		if not _cells.has(cell):
			_cells[cell] = []
		_cells[cell].append(actor)
		_order[actor.get_instance_id()] = indexed_count
		indexed_count += 1


func order_of(actor: Node) -> int:
	return int(_order.get(actor.get_instance_id(), 2147483647))


func nearby(at: Vector2, radius: float) -> Array:
	last_candidates = 0
	var out: Array = []
	if radius < 0.0:
		return out
	var padded: Vector2 = Vector2.ONE * (radius + MOTION_MARGIN)
	var low: Vector2i = _cell(at - padded)
	var high: Vector2i = _cell(at + padded)
	var radius2: float = radius * radius
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for actor in _cells.get(Vector2i(x, y), []):
				last_candidates += 1
				if is_instance_valid(actor) and not actor.dead and actor.world_position_2d().distance_squared_to(at) <= radius2:
					out.append(actor)
	return out
