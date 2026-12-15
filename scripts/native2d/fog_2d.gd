extends Node2D
## Port of the original human-perspective FogController.
## A CPU visibility grid stores explored terrain; exact source circles decide
## actor visibility. The original AI intentionally bypasses human fog.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const LegacyFog := preload("res://scripts/scenes/fog_controller.gd")
const TICK_INTERVAL := LegacyFog.TICK_INTERVAL
const CELL_SIZE := 1.0
const SOURCE_BUCKET_SIZE := 12.0
const UNKNOWN := Color(0.018, 0.024, 0.035, 1.0)
const EXPLORED := Color(0.035, 0.045, 0.055, 0.58)
const VISIBLE := Color(0, 0, 0, 0)
var human_team: int = 1
var world_bounds: Rect2
var dimensions: Vector2i
var _cell_size: Vector2
var _explored: PackedByteArray
var _visible: PackedByteArray
var _sources_pos: PackedVector2Array
var _sources_range: PackedFloat32Array
# Each bucket lists the circles whose bounding boxes intersect it.
# Rebuilt with the visibility snapshot, not on each point query.
var _source_buckets: Dictionary = {}
var last_source_candidates: int = 0
var _reveals: Array[Dictionary] = []
var _texture: ImageTexture
var _tick_left: float = 0.0
var visibility_revision: int = 0


func setup(extent: Vector2, viewer: int) -> void:
	human_team = viewer
	world_bounds = Rect2(-extent * 0.5, extent)
	dimensions = Vector2i(maxi(1, ceili(extent.x / CELL_SIZE)), maxi(1, ceili(extent.y / CELL_SIZE)))
	_cell_size = extent / Vector2(dimensions)
	_explored.resize(dimensions.x * dimensions.y)
	_explored.fill(0)
	_visible.resize(_explored.size())
	_visible.fill(0)
	z_index = 20
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _physics_process(delta: float) -> void:
	if not GameState.match_active:
		return
	tick_reveals(delta)
	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left = TICK_INTERVAL
		update_visibility()


func add_reveal(owner: int, at: Vector2, radius: float, duration: float) -> bool:
	if owner <= GameState.TEAM_NEUTRAL or not world_bounds.has_point(at) or radius <= 0.0 or duration <= 0.0:
		return false
	_reveals.append({"team": owner, "at": at, "radius": radius, "left": duration})
	update_visibility()
	return true


func tick_reveals(delta: float) -> void:
	var active: Array[Dictionary] = []
	var expired: bool = false
	for entry in _reveals:
		entry.left = float(entry.left) - delta
		if float(entry.left) > 0.0001:
			active.append(entry)
		else:
			expired = true
	_reveals = active
	if expired:
		update_visibility()


func _source_bucket(at: Vector2) -> Vector2i:
	return Vector2i(((at - world_bounds.position) / SOURCE_BUCKET_SIZE).floor())


func _add_source(at: Vector2, radius: float) -> void:
	if radius <= 0.0:
		return
	var source_index: int = _sources_pos.size()
	_sources_pos.append(at)
	_sources_range.append(radius)
	# Use the stored precision for bounds as well as exact tests.
	var reach: Vector2 = Vector2.ONE * _sources_range[source_index]
	var low: Vector2i = _source_bucket(at - reach).max(Vector2i.ZERO)
	var high: Vector2i = _source_bucket(at + reach).min(_source_bucket(world_bounds.end))
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var key := Vector2i(x, y)
			if not _source_buckets.has(key):
				_source_buckets[key] = []
			_source_buckets[key].append(source_index)


func unit_vision(actor: Node) -> float:
	var base: float = LegacyFog.VISION_UNIT_DEFAULT
	if actor.can_build():
		base = LegacyFog.VISION_UNIT_BUILDER
	elif actor.is_hero():
		base = LegacyFog.VISION_UNIT_HERO
	return actor.get_effective_vision_range(base)


func building_vision(actor: Node) -> float:
	if actor.is_keep():
		return LegacyFog.VISION_BUILDING_KEEP
	if actor.is_defense():
		return actor.get_effective_range() + LegacyFog.VISION_BUILDING_DEFENSE_BONUS
	if actor.is_producer():
		return LegacyFog.VISION_BUILDING_PRODUCER
	if actor.is_economy():
		return LegacyFog.VISION_BUILDING_ECONOMY
	return LegacyFog.VISION_BUILDING_DEFAULT


func _live(actor: Variant) -> bool:
	return is_instance_valid(actor) and actor is Node2D and actor.has_method("world_position_2d") and not actor.dead


func _collect_sources() -> void:
	_sources_pos.clear()
	_sources_range.clear()
	_source_buckets.clear()
	for actor in get_tree().get_nodes_in_group("team_%d" % human_team):
		if _live(actor):
			_add_source(actor.world_position_2d(), unit_vision(actor))
	for actor in get_tree().get_nodes_in_group("buildings_team_%d" % human_team):
		if _live(actor):
			_add_source(actor.world_position_2d(), building_vision(actor))
	for entry in _reveals:
		if int(entry.team) == human_team:
			_add_source(entry.at, float(entry.radius))


func point_visible(at: Vector2) -> bool:
	last_source_candidates = 0
	if not world_bounds.has_point(at):
		return false
	for i in _source_buckets.get(_source_bucket(at), []):
		last_source_candidates += 1
		var radius: float = _sources_range[i]
		if _sources_pos[i].distance_squared_to(at) <= radius * radius:
			return true
	return false


func _index(at: Vector2) -> int:
	if not world_bounds.has_point(at):
		return -1
	var cell: Vector2i = Vector2i(((at - world_bounds.position) / _cell_size).floor())
	return cell.y * dimensions.x + cell.x


func point_explored(at: Vector2) -> bool:
	var index: int = _index(at)
	return index >= 0 and _explored[index] != 0


func actor_visible(actor: Node) -> bool:
	if not _live(actor):
		return false
	if actor.team == human_team:
		return true
	if not point_visible(actor.world_position_2d()):
		return false
	if actor.has_method("is_camouflaged_from_team") and actor.is_camouflaged_from_team(human_team):
		return false
	return true


func refresh_actor(actor: Node) -> void:
	if _live(actor) and actor.has_method("set_fog_visible"):
		actor.set_fog_visible(actor_visible(actor))


func update_visibility() -> void:
	if dimensions.x <= 0 or not is_inside_tree():
		return
	_collect_sources()
	_visible.fill(0)
	for i in range(_sources_pos.size()):
		_raster_circle(_sources_pos[i], _sources_range[i])
	for group in ["units", "buildings"]:
		for actor in get_tree().get_nodes_in_group(group):
			refresh_actor(actor)
	for corpse in get_tree().get_nodes_in_group("corpses"):
		if is_instance_valid(corpse) and corpse is Node2D and corpse.has_method("available"):
			corpse.visible = corpse.available() and point_visible(corpse.world_position_2d())
	Selection.prune_invalid()
	visibility_revision += 1
	# Headless CI still evaluates the exact grid; no GPU texture is needed.
	if DisplayServer.get_name().to_lower() != "headless":
		_update_texture()


func _raster_circle(at: Vector2, radius: float) -> void:
	var center: Vector2 = (at - world_bounds.position) / _cell_size
	var reach: Vector2 = Vector2.ONE * radius / _cell_size
	var low: Vector2i = Vector2i((center - reach).floor()).max(Vector2i.ZERO)
	var high: Vector2i = Vector2i((center + reach).ceil()).min(dimensions - Vector2i.ONE)
	var r2: float = radius * radius
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var index: int = y * dimensions.x + x
			# A cell already revealed by another circle cannot become
			# more visible. Avoid repeated distance math in dense armies.
			if _visible[index] != 0:
				continue
			var point: Vector2 = world_bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * _cell_size
			if point.distance_squared_to(at) <= r2:
				_visible[index] = 1
				_explored[index] = 1


func _update_texture() -> void:
	var image := Image.create_empty(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var index: int = y * dimensions.x + x
			var tint: Color = VISIBLE if _visible[index] else (EXPLORED if _explored[index] else UNKNOWN)
			image.set_pixel(x, y, tint)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	else:
		_texture.update(image)
	queue_redraw()


func _draw() -> void:
	if _texture != null:
		draw_texture_rect(_texture, Rect2(Coords.to_pixels(world_bounds.position), Coords.to_pixels(world_bounds.size)), false)


func mask_texture() -> Texture2D:
	return _texture
