extends Node
## Shared navigation core during migration. All path searches now use AStarGrid2D.
## Vector3 methods below are temporary compatibility shims for the legacy game.
signal grid_built
const Grid := preload("res://scripts/native2d/nav_grid_2d.gd")
const Coords := preload("res://scripts/native2d/world_coords.gd")
const CELL_SIZE := Grid.CELL_SIZE
const GRID_HALF_EXTENT := 90
const DISABLE_MARGIN_CELLS := Grid.DISABLE_MARGIN_CELLS
var grid = Grid.new()

func is_ready_for_queries() -> bool:
	return grid.is_ready()

func build_grid(map_half_extent_x: float = -1.0, map_half_extent_z: float = -1.0) -> void:
	grid.build_grid(float(GRID_HALF_EXTENT) if map_half_extent_x <= 0.0 else map_half_extent_x,
		float(GRID_HALF_EXTENT) if map_half_extent_z <= 0.0 else map_half_extent_z)
	grid_built.emit()

func find_path_2d(from: Vector2, to: Vector2) -> Array[Vector2]:
	return grid.find_path(from, to)

func reserve_area_2d(owner: String, centre: Vector2, footprint: Vector2) -> void:
	grid.reserve_area(owner, centre, footprint)

func release_area_2d(owner: String) -> void:
	grid.release_area(owner)

func has_line_of_sight_2d(from: Vector2, to: Vector2) -> bool:
	return grid.has_line_of_sight(from, to)

func get_revision() -> int:
	return grid.revision

func _legacy_key(centre: Vector3, fp_x: float, fp_z: float) -> String:
	return "legacy:%.4f:%.4f:%.4f:%.4f" % [centre.x, centre.z, fp_x, fp_z]

func disable_area(centre: Vector3, fp_x: float, fp_z: float) -> void:
	reserve_area_2d(_legacy_key(centre, fp_x, fp_z), Coords.from_legacy(centre), Vector2(fp_x, fp_z))

func enable_area(centre: Vector3, fp_x: float, fp_z: float) -> void:
	release_area_2d(_legacy_key(centre, fp_x, fp_z))

func find_path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for point in find_path_2d(Coords.from_legacy(from), Coords.from_legacy(to)):
		result.append(Coords.to_legacy(point))
	return result

func has_line_of_sight(from_world: Vector3, to_world: Vector3) -> bool:
	return has_line_of_sight_2d(Coords.from_legacy(from_world), Coords.from_legacy(to_world))
