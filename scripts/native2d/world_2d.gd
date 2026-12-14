extends Node2D
## Actual native 2D migration scene. Reads the original validated map JSON,
## not a second handcrafted map. No Node3D, mesh, or 3D camera is instantiated.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const Rules := preload("res://scripts/maps/map_match_rules.gd")
const UnitBody := preload("res://scripts/native2d/unit_2d.gd")
const BuildingBody := preload("res://scripts/native2d/building_2d.gd")
const PropBody := preload("res://scripts/native2d/prop_2d.gd")
const CameraBody := preload("res://scripts/native2d/rts_camera_2d.gd")
const SquadScript := preload("res://scripts/core/squad.gd")
const MapCatalog := preload("res://scripts/data/map_catalog.gd")
const DEFAULT_MAP := "res://maps/forest_crossing.json"

var actors: Node2D
var terrain: TileMapLayer
var camera: Camera2D
var map_data: Dictionary = {}
var _squad_counter: int = 0
var _drag_start: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _overlay: Control
var _status: Label


func _ready() -> void:
	# Do not start the old GameState simulation clock here: its faction-power
	# and respawn paths still instantiate 3D actors. This is a migration scene.
	if MultiplayerState.has_multiplayer_match():
		push_error("Native 2D migration scene does not support LAN yet.")
		return
	var result: Dictionary = MapRegistry.load_map_path(DEFAULT_MAP)
	if not bool(result.get("ok", false)):
		push_error("Native map could not load: %s" % str(result.get("errors", [])))
		return
	build_world(result.map)


func build_world(map: Dictionary) -> void:
	map_data = map.duplicate(true)
	Selection.clear()
	Selection.groups.clear()
	Rules.register_players(map)
	var size: Array = map.get("size", [140.0, 140.0])
	var extent := Vector2(float(size[0]), float(size[1]))
	NavSystem.build_grid(extent.x * 0.5, extent.y * 0.5)
	_build_terrain(map, extent)
	actors = Node2D.new()
	actors.name = "Actors"
	actors.y_sort_enabled = true
	add_child(actors)
	var human_start: Vector2 = Vector2.ZERO
	for player in map.get("players", []):
		if int(player.get("team", 0)) == GameState.human_team:
			human_start = Coords.from_map_position(player.get("start", []))
	# Reserve all static footprints before any movement is possible.
	for obj in map.get("objects", []):
		if obj.get("type", "") == "building":
			_spawn_building(obj)
		elif obj.get("type", "") == "prop":
			_spawn_prop(obj)
	for obj in map.get("objects", []):
		if obj.get("type", "") == "unit":
			_spawn_units(obj)
	camera = CameraBody.new()
	camera.name = "RTSCamera2D"
	camera.bounds = Rect2(-Coords.to_pixels(extent) * 0.5, Coords.to_pixels(extent))
	camera.position = Coords.to_pixels(human_start)
	add_child(camera)
	_build_overlay()


func _build_terrain(map: Dictionary, extent: Vector2) -> void:
	var catalog: Dictionary = MapCatalog.builtin_map(String(map.get("id", "")))
	var climate: String = String(catalog.get("climate", "forest"))
	var palettes := {"forest": 1, "lowland": 2, "marsh": 3, "alpine": 4, "oceanic": 5}
	var palette: int = int(palettes.get(climate, 0))
	var path: String = "res://assets/tiny_swords_local/Terrain/Tileset/Tilemap_color%d.png" % palette
	var texture: Texture2D = null
	var coord := Vector2i(1, 1)
	if palette != 0 and ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	if texture == null:
		var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		var ground: Dictionary = map.get("ground", {})
		image.fill(Color(String(ground.get("base_color", "#526b47"))))
		texture = ImageTexture.create_from_image(image)
		coord = Vector2i.ZERO
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(64, 64)
	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = Vector2i(64, 64)
	tiles.add_source(source, 0)
	source.create_tile(coord)
	terrain = TileMapLayer.new()
	terrain.name = "Terrain"
	terrain.tile_set = tiles
	terrain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	terrain.position = -Coords.to_pixels(extent) * 0.5 + Vector2(32, 32) - terrain.map_to_local(Vector2i.ZERO)
	terrain.z_index = -10
	add_child(terrain)
	var count: Vector2i = Vector2i(ceili(extent.x * Coords.PIXELS_PER_UNIT / 64.0),
		ceili(extent.y * Coords.PIXELS_PER_UNIT / 64.0))
	for y in range(count.y):
		for x in range(count.x):
			terrain.set_cell(Vector2i(x, y), 0, coord)


func _spawn_building(obj: Dictionary) -> void:
	var body = BuildingBody.new()
	body.setup(StringName(obj.get("id", "")), int(obj.get("team", 0)), bool(obj.get("instant", false)))
	if body.data.is_empty():
		body.free()
		return
	body.position = Coords.to_pixels(Coords.from_map_position(obj.get("pos", [])))
	actors.add_child(body)


func _spawn_prop(obj: Dictionary) -> void:
	var body = PropBody.new()
	body.setup(StringName(obj.get("id", "")), float(obj.get("scale", 1.0)))
	body.position = Coords.to_pixels(Coords.from_map_position(obj.get("pos", [])))
	if body.prop_id == &"water_pool":
		body.z_index = -2
	actors.add_child(body)


func _spawn_units(obj: Dictionary) -> void:
	var team: int = int(obj.get("team", 0))
	var id: StringName = Rules.resolve_unit_id_for_team(StringName(obj.get("id", "")), team)
	var count: int = maxi(1, int(obj.get("count", 1)))
	var center: Vector2 = Coords.from_map_position(obj.get("pos", []))
	var group: int = int(obj.get("group", 0))
	var spawned: Array = []
	var squad_id: StringName = &""
	if bool(obj.get("squad", false)) and count > 1:
		squad_id = StringName("native_squad_%d_%s_%d" % [team, id, _squad_counter])
		_squad_counter += 1
	for i in range(count):
		var unit = UnitBody.new()
		unit.setup(id, team)
		if unit.data.is_empty():
			unit.free()
			continue
		unit.position = Coords.to_pixels(_formation_offset(center, i, count))
		unit.squad_id = squad_id
		actors.add_child(unit)
		if squad_id != &"":
			SquadScript.assign(unit)
		spawned.append(unit)
	if team == GameState.human_team and group >= 1 and group <= 9:
		Selection.groups[group] = spawned


static func _formation_offset(center: Vector2, idx: int, total: int) -> Vector2:
	# Same spawn formation as the original MapWorldBuilder.
	if total <= 1:
		return center
	var ring: int = ceili(sqrt(float(total)))
	var step: float = 2.0
	var col: int = idx % ring
	@warning_ignore("integer_division")
	var row: int = idx / ring
	return center + Vector2(float(col) * step - float(ring - 1) * step * 0.5, float(row) * step)


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_status = Label.new()
	_status.position = Vector2(20, 18)
	_status.add_theme_font_size_override("font_size", 22)
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 5)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.text = "MIGRAÇÃO 2D | selecionar com o botão esquerdo · mover com o direito · WASD / roda"
	layer.add_child(_status)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_selection)


func _draw_selection() -> void:
	if _dragging:
		var rect := Rect2(_drag_start, get_viewport().get_mouse_position() - _drag_start).abs()
		_overlay.draw_rect(rect, Color(0.5, 1.0, 0.6, 0.12))
		_overlay.draw_rect(rect, Color("#b4f5a7"), false, 2.0)


func _unhandled_input(event: InputEvent) -> void:
	if actors == null:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag_start = event.position
				_dragging = true
			elif _dragging:
				_dragging = false
				_select_area(Rect2(_drag_start, event.position - _drag_start).abs(), event.shift_pressed)
			_overlay.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			Selection.prune_invalid()
			var commandable: Array = Selection.units.filter(func(u): return u.team == GameState.human_team and u.has_method("move_to_2d"))
			if not commandable.is_empty():
				CommandBus.submit_move_2d(GameState.human_team, commandable, Coords.to_world(get_global_mouse_position()))
	elif event is InputEventMouseMotion and _dragging:
		_overlay.queue_redraw()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode
		if key >= KEY_1 and key <= KEY_9:
			var idx: int = key - KEY_1 + 1
			if event.ctrl_pressed:
				Selection.assign_group(idx)
			else:
				Selection.recall_group(idx, event.shift_pressed)
		elif key == KEY_ESCAPE:
			Selection.clear()


func _select_area(rect: Rect2, additive: bool) -> void:
	var picked: Array = []
	var canvas: Transform2D = get_viewport().get_canvas_transform()
	if rect.size.length() < 10.0:
		var at: Vector2 = canvas.affine_inverse() * rect.get_center()
		var best_distance: float = 30.0 / camera.zoom.x
		var best: Node2D
		for u in get_tree().get_nodes_in_group("units"):
			if u is Node2D and u.team == GameState.human_team:
				var distance: float = u.global_position.distance_to(at)
				if distance < best_distance:
					best_distance = distance
					best = u
		if best != null:
			picked.append(best)
		elif not additive:
			for b in get_tree().get_nodes_in_group("buildings"):
				if b is Node2D and Rect2(b.global_position - Coords.to_pixels(b.get_footprint()) * 0.5, Coords.to_pixels(b.get_footprint())).has_point(at):
					Selection.select_building(b)
					return
	else:
		for u in get_tree().get_nodes_in_group("units"):
			if u is Node2D and u.team == GameState.human_team and rect.has_point(canvas * u.global_position):
				picked.append(u)
	var expanded: Array = []
	for unit in picked:
		var squad: Node = SquadScript.for_unit(unit)
		if squad != null:
			for member in squad.alive_members():
				if not expanded.has(member):
					expanded.append(member)
		elif not expanded.has(unit):
			expanded.append(unit)
	if additive:
		Selection.add_units(expanded)
	else:
		Selection.select_units(expanded)
