extends Control
## CPU-drawn strategic map. Reuses the native fog mask, not a second viewport.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const BG := Color("#25352b")
const FRIEND := Color("#6bbcf1")
const ENEMY := Color("#e76659")
const NEUTRAL := Color("#b4b5a3")
const FRAME := Color("#d4b77d")
const REFRESH_INTERVAL := 0.12
var _world: Node
var _bounds: Rect2
var _terrain_color: Color = BG
var _marks: Array[Dictionary] = []
var _props: Array[Dictionary] = []
var _dragging: bool = false
var _refresh_left: float = 0.0
var _last_fog_revision: int = -1
var _camera_stamp: Rect2


func setup(world: Node, bounds: Rect2) -> void:
	_world = world
	_bounds = bounds
	_terrain_color = Color(String(world.map_data.get("ground", {}).get("base_color", "#526b47")))
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	custom_minimum_size = Vector2(280, 216)
	tooltip_text = "Esquerdo: mover câmera. Direito: enviar unidades ou definir reunião."
	refresh_marks()


func map_rect() -> Rect2:
	if not _bounds.has_area() or size.x <= 8.0 or size.y <= 8.0:
		return Rect2()
	var available: Vector2 = size - Vector2(8, 8)
	var scale_factor: float = minf(available.x / _bounds.size.x, available.y / _bounds.size.y)
	var fitted: Vector2 = _bounds.size * scale_factor
	return Rect2((size - fitted) * 0.5, fitted)


func world_to_minimap(at: Vector2) -> Vector2:
	var rect: Rect2 = map_rect()
	if not rect.has_area():
		return Vector2.ZERO
	return rect.position + ((at - _bounds.position) / _bounds.size) * rect.size


func minimap_to_world(at: Vector2) -> Vector2:
	var rect: Rect2 = map_rect()
	if not rect.has_area():
		return _bounds.get_center()
	var uv: Vector2 = ((at - rect.position) / rect.size).clamp(Vector2.ZERO, Vector2.ONE * 0.999999)
	return _bounds.position + uv * _bounds.size


func _process(delta: float) -> void:
	if not is_instance_valid(_world):
		return
	_refresh_left -= delta
	var revision: int = _world.fog.visibility_revision if is_instance_valid(_world.fog) else -1
	if _refresh_left <= 0.0 or revision != _last_fog_revision:
		_refresh_left = REFRESH_INTERVAL
		_last_fog_revision = revision
		refresh_marks()
	var current: Rect2 = camera_world_rect()
	if current != _camera_stamp:
		_camera_stamp = current
		queue_redraw()


func refresh_marks() -> void:
	_marks.clear()
	_props.clear()
	if not is_instance_valid(_world):
		return
	var viewer: int = GameState.human_team
	for group in ["buildings", "units"]:
		for actor in _world.get_tree().get_nodes_in_group(group):
			if not is_instance_valid(actor) or not actor is Node2D or not _world.can_target_2d(viewer, actor):
				continue
			var at: Vector2 = actor.world_position_2d()
			if not _bounds.has_point(at):
				continue
			var keep: bool = group == "buildings" and actor.is_keep()
			_marks.append({"id": actor.get_instance_id(), "at": at, "team": actor.team,
				"building": group == "buildings", "keep": keep,
				"hero": group == "units" and actor.is_hero(), "selected": actor.selected})
	for prop in _world.actors.get_children():
		if not is_instance_valid(prop) or not prop is Node2D or not ("prop_id" in prop):
			continue
		var at: Vector2 = Coords.to_world(prop.global_position)
		if is_instance_valid(_world.fog):
			if not _world.fog.point_explored(at):
				continue
			# Dynamic regrowth may not reveal new changes under old exploration.
			if prop.is_in_group("regrown_trees") and not _world.fog.point_visible(at):
				continue
		var tint: Color = Color("#43633d")
		var r: float = 1.6
		match String(prop.prop_id):
			"water_pool":
				tint = Color("#438caa")
				r = 4.0
			"lava_pool":
				tint = Color("#b75f33")
				r = 4.0
			"rock", "ruins_column", "brass_pipe", "bone_pile":
				tint = Color("#a59b84")
			"snow_patch":
				tint = Color("#c3d3d9")
			"dune":
				tint = Color("#bfa274")
		_props.append({"at": at, "tint": tint, "radius": r})
	queue_redraw()


func visible_actor_ids() -> Array[int]:
	var ids: Array[int] = []
	for mark in _marks:
		ids.append(int(mark.id))
	return ids


func camera_world_rect() -> Rect2:
	if not is_instance_valid(_world) or not is_instance_valid(_world.camera):
		return Rect2()
	var viewport: Viewport = _world.get_viewport()
	var inverse: Transform2D = viewport.get_canvas_transform().affine_inverse()
	var screen: Rect2 = viewport.get_visible_rect()
	var a: Vector2 = Coords.to_world(inverse * screen.position)
	var b: Vector2 = Coords.to_world(inverse * screen.end)
	return Rect2(a, b - a).abs().intersection(_bounds)


func pan_to(local_pos: Vector2) -> void:
	if is_instance_valid(_world):
		_world.center_camera_2d(minimap_to_world(local_pos))


func _gui_input(event: InputEvent) -> void:
	if not is_instance_valid(_world):
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.pressed:
				pan_to(event.position)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed and map_rect().has_point(event.position):
				_world.issue_minimap_order_2d(minimap_to_world(event.position))
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		pan_to(event.position)
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#151b18"))
	var rect: Rect2 = map_rect()
	if not rect.has_area() or not is_instance_valid(_world):
		return
	draw_rect(rect, _terrain_color.darkened(0.16))
	for prop in _props:
		draw_circle(world_to_minimap(prop.at), float(prop.radius), prop.tint)
	if is_instance_valid(_world.fog):
		var texture: Texture2D = _world.fog.mask_texture()
		if texture != null:
			draw_texture_rect(texture, rect, false)
	for mark in _marks:
		var p: Vector2 = world_to_minimap(mark.at)
		var tint: Color = FRIEND if int(mark.team) == GameState.human_team else (NEUTRAL if int(mark.team) == GameState.TEAM_NEUTRAL else ENEMY)
		if mark.building:
			var s: float = 9.0 if mark.keep else 5.0
			var box := Rect2(p - Vector2.ONE * s * 0.5, Vector2.ONE * s)
			draw_rect(box, tint)
			if mark.keep or mark.selected:
				draw_rect(box, FRAME, false, 1.2)
		elif mark.hero:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), tint)
		else:
			draw_circle(p, 2.1, tint)
		if mark.selected and not mark.building:
			draw_arc(p, 4.8, 0.0, TAU, 12, Color("#f9f0bb"), 1.0)
	var view: Rect2 = camera_world_rect()
	if view.has_area():
		var top: Vector2 = world_to_minimap(view.position)
		var bottom: Vector2 = world_to_minimap(view.end)
		draw_rect(Rect2(top, bottom - top), Color("#f1e2b4"), false, 1.5)
	draw_rect(rect, FRAME, false, 1.5)
