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
const AIController := preload("res://scripts/ai/ai_controller.gd")
const NativeTech := preload("res://scripts/native2d/research_support.gd")
const NativePowers := preload("res://scripts/native2d/hero_power_support.gd")
const CorpseBody := preload("res://scripts/native2d/corpse_2d.gd")
const FogBody := preload("res://scripts/native2d/fog_2d.gd")
const BlockerBody := preload("res://scripts/native2d/temporary_blocker_2d.gd")
const NativeSave := preload("res://scripts/native2d/native_match_save.gd")
const MinimapBody := preload("res://scripts/native2d/minimap_2d.gd")
const SpatialIndex := preload("res://scripts/native2d/unit_spatial_index.gd")
const AmbientFX := preload("res://scripts/native2d/ambient_fx_2d.gd")
const LandscapeStyle := preload("res://scripts/native2d/landscape_style_2d.gd")
var landscape_profile: Dictionary = LandscapeStyle.profile_for("forest")
var _landscape_details: Node2D
var _ambient_fx: Node2D
var _ambient_weather_left: float = 0.0
var _ambient_weather_index: int = 0

const RecruitArt := preload("res://scripts/visual/tiny_swords_unit.gd")
const OriginalTroops := preload("res://scripts/visual/original_troops_art.gd")
const RecruitMounted := preload("res://scripts/visual/original_mounted_pixel_art.gd")
const RecruitFaction := preload("res://scripts/data/faction_catalog.gd")
var _recruit_icons: Dictionary = {}
const BuildArt := preload("res://scripts/visual/tiny_swords_building.gd")
const RealmArt := preload("res://scripts/visual/realm_art_2d.gd")
var _build_icons: Dictionary = {}
var _placement_feedback: String = ""
var minimap: Control
var unit_index = SpatialIndex.new()
var _unit_index_frame: int = -1
var building_index = SpatialIndex.new()
var _building_index_revision: int = -1
const WallLayout := preload("res://scripts/native2d/wall_layout_2d.gd")
var _wall_layout_pending_2d: bool = false
var _building_index_max_radius: float = 0.0
var _animation_view_frame: int = -1
var _animation_view_rect: Rect2
const ANIMATION_VIEW_MARGIN: float = 160.0

var _idle_worker_cursor: int = -1
var _idle_button: Button
var auto_collect_enabled_2d: bool = false
var _auto_collect_left: float = 0.0
const AUTO_BALANCED_2D := 0
const AUTO_MATERIALS_2D := 1
const AUTO_WORKSHOPS_2D := 2
const AUTO_NATURAL_RADIUS_2D := 24.0
const AUTO_ROUTE_CANDIDATES_2D := 6
const AUTO_WORKER_ATTEMPTS_2D := 8
var auto_collect_mode_2d: int = AUTO_BALANCED_2D
var _auto_worker_cursor_2d: int = 0
var _agriculture_accum: float = 0.0
var _queue_details: Label
var _hud_refresh_left: float = 0.0
var _attack_move_mode: bool = false
var _plain_move_mode: bool = false
var _relocating: Node2D
var _demolish_target: Node2D
var _demolish_confirm: ConfirmationDialog
var _formation_mode_2d: StringName = &"compact"
const FORMATION_MODES_2D := [&"compact", &"line", &"column"]
var _patrol_mode: bool = false
var _pending_husk_rebirths: Array[Dictionary] = []
var _save_slot_picker: OptionButton
var _save_feedback: Label
var _results_button: Button
var _exit_confirm: ConfirmationDialog
var _leaving_match: bool = false
var _power_mode: StringName = &""
var _faction_power_mode: StringName = &""
var _faction_buttons: Dictionary = {}
var _faction_points_label: Label
var _power_caster: Node2D
var _command_signature: String = ""

@export var enable_ai: bool = true
@export var enable_fog: bool = true
var fog: Node2D
var ai_controller: Node

var actors: Node2D
var terrain: TileMapLayer
var camera: Camera2D
var map_data: Dictionary = {}
var _squad_counter: int = 0
var _drag_start: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _overlay: Control
var _status: Label
var _resource_panel: PanelContainer
var _resource_values_2d: Dictionary = {}
var _save_panel_2d: PanelContainer
const ECONOMY_GROUPS_2D := [
	{"name": "TESOURO E MATERIAIS", "color": "#e7c488", "width": 104, "entries": [["gold", "Ouro"], ["wood", "Madeira"], ["stone", "Pedra"], ["planks", "Tábuas"]]},
	{"name": "ALIMENTOS", "color": "#b4cd91", "width": 126, "entries": [["grain", "Grãos"], ["meat", "Carne crua"], ["flour", "Farinha"], ["bread", "Pães"], ["prepared_meat", "Carne prep."]]},
	{"name": "INDÚSTRIA", "color": "#a9c7d7", "width": 114, "entries": [["iron_ore", "Minério"], ["iron", "Ferro"], ["tools", "Ferram."]]},
]
const CONSTRUCTION_CATEGORIES_2D := [&"build", &"build_materials", &"build_civic", &"build_defense", &"build_military"]
var _notice_label: Label
var _match_notices: Array[Dictionary] = []
const NOTICE_LIMIT: int = 4
const NOTICE_DURATION: float = 5.0
var _floating_values: Dictionary = {}
const FLOATING_VALUE_LIMIT: int = 64

var _command_panel: HBoxContainer
var _command_scroll_2d: ScrollContainer
var _command_tabs: HBoxContainer
var _active_command_category: StringName = &""
var _command_context: String = ""
var _minimap_panel: PanelContainer
var _save_controls: HBoxContainer
const TutorialBody := preload("res://scripts/native2d/tutorial_2d.gd")
var tutorial: PanelContainer
var _selection_scroll: ScrollContainer
var _selection_strip: HBoxContainer
var _selection_buttons: Dictionary = {}
var _selection_strip_signature: Array = []
var _selection_panel: PanelContainer

var _details: Label
var _build_mode: StringName = &""
var _match_result: String = ""


func _ready() -> void:
	if MultiplayerState.has_multiplayer_match():
		push_error("Native 2D migration scene does not support LAN yet.")
		return
	var pending: Dictionary = MapSession.pending_native_2d_snapshot
	MapSession.pending_native_2d_snapshot = {}
	if not pending.is_empty():
		var checked: Dictionary = NativeSave.validate(pending)
		if checked.ok:
			MapSession.native_skirmish = true
			MapSession.selected_map_path = MapCatalog.builtin_map_path(String(pending.map.get("id", "")))
			MapSession.selected_native_seed = int(pending.map.get("seed", 0))
			enable_ai = bool(pending.get("enable_ai", true))
			enable_fog = bool(pending.get("enable_fog", true))
			build_world(pending.map, pending)
			GameState.start_match(float(pending.get("time", 0.0)))
			return
		push_error("Native save rejected: " + String(checked.error))
	var path: String = MapSession.selected_map_path if not MapSession.selected_map_path.is_empty() else DEFAULT_MAP
	var result: Dictionary = MapRegistry.load_map_path(path)
	if not bool(result.get("ok", false)):
		push_error("Native map could not load: %s" % str(result.get("errors", [])))
		return
	MapSession.selected_map_path = path
	MapSession.native_skirmish = true
	var map: Dictionary = result.map.duplicate(true)
	if MapSession.selected_native_seed >= 0:
		map["seed"] = MapSession.selected_native_seed
	else:
		MapSession.selected_native_seed = int(map.get("seed", 0))
	build_world(map)
	GameState.start_match()


func build_world(map: Dictionary, snapshot: Dictionary = {}) -> void:
	map_data = map.duplicate(true)
	Selection.clear()
	Selection.groups.clear()
	if snapshot.is_empty():
		Rules.register_players(map)
	else:
		NativeSave.restore_players(snapshot)
	GameState.native_2d_match = true
	add_to_group("native_rts_world")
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
	# Reserve static footprints before any movement is possible.
	if snapshot.is_empty():
		for obj in map.get("objects", []):
			if obj.get("type", "") == "building":
				_spawn_building(obj)
			elif obj.get("type", "") == "prop":
				_spawn_prop(obj)
		for obj in map.get("objects", []):
			if obj.get("type", "") == "unit":
				_spawn_units(obj)
	else:
		NativeSave.restore_actors(self, snapshot)
	refresh_wall_layout_2d()
	camera = CameraBody.new()
	camera.name = "RTSCamera2D"
	camera.bounds = Rect2(-Coords.to_pixels(extent) * 0.5, Coords.to_pixels(extent))
	camera.position = Coords.to_pixels(human_start)
	add_child(camera)
	if not snapshot.is_empty():
		camera.position = snapshot.camera_at
		camera.zoom = snapshot.camera_zoom
	if enable_fog:
		fog = FogBody.new()
		fog.name = "FogOfWar2D"
		fog.setup(extent, GameState.human_team)
		add_child(fog)
		if not snapshot.is_empty():
			NativeSave.restore_fog(fog, snapshot)
		fog.update_visibility()
	_build_overlay()
	if enable_ai:
		_build_ai()
		if is_instance_valid(ai_controller):
			if not snapshot.is_empty():
				NativeSave.restore_ai(ai_controller, snapshot)
			ai_controller._refresh_native_logistics_access_2d()
	GameState.match_ended.connect(_on_native_match_ended)


func _build_ai() -> void:
	if is_instance_valid(ai_controller) or MultiplayerState.has_multiplayer_match():
		return
	var p = GameState.get_player(GameState.ai_team)
	if p == null or int(p.kind) != GameState.AI:
		return
	var controller = AIController.new()
	controller.name = "AIController"
	controller.team = GameState.ai_team
	controller.native_2d = true
	controller.native_match_seed = int(map_data.get("seed", 0))
	controller.difficulty = 1.0
	controller.difficulty_level = AIController.difficulty_label_from_id(MapSession.selected_ai_difficulty)
	for keep in p.buildings:
		if is_instance_valid(keep) and keep.is_keep() and not keep.dead:
			controller.keep_path = keep.get_path()
			break
	add_child(controller)
	ai_controller = controller


func _build_terrain(map: Dictionary, extent: Vector2) -> void:
	var catalog: Dictionary = MapCatalog.builtin_map(String(map.get("id", "")))
	var climate: String = String(catalog.get("climate", "forest"))
	landscape_profile = LandscapeStyle.profile_for(climate)
	# Native procedural terrain until an original tileset is supplied.
	var texture: Texture2D = null
	var coord := Vector2i.ZERO
	if texture == null:
		var image := Image.create_empty(256, 64, false, Image.FORMAT_RGBA8)
		var ground: Dictionary = map.get("ground", {})
		var colors := {"ash": "#51434a", "desert": "#94713d", "glacier": "#a8b0b8"}
		var base := Color(String(colors.get(climate, ground.get("base_color", "#526b47"))))
		var rng := RandomNumberGenerator.new()
		rng.seed = int(map.get("seed", 0))
		for tile in range(4):
			var shade: Color = base.lightened(float(tile) * 0.025)
			image.fill_rect(Rect2i(tile * 64, 0, 64, 64), shade)
			for i in range(36):
				var px: int = tile * 64 + rng.randi_range(2, 58)
				var py: int = rng.randi_range(2, 60)
				var tint: Color = shade.darkened(0.09) if i % 2 == 0 else shade.lightened(0.08)
				image.fill_rect(Rect2i(px, py, rng.randi_range(2, 4), 2), tint)
		texture = ImageTexture.create_from_image(image)
		coord = Vector2i.ZERO
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(64, 64)
	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = Vector2i(64, 64)
	tiles.add_source(source, 0)
	source.create_tile(coord)
	var generated: bool = coord == Vector2i.ZERO
	if generated:
		for i in range(1, 4):
			source.create_tile(Vector2i(i, 0))
	terrain = TileMapLayer.new()
	terrain.name = "Terrain"
	terrain.tile_set = tiles
	terrain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	terrain.position = -Coords.to_pixels(extent) * 0.5 + Vector2(32, 32) - terrain.map_to_local(Vector2i.ZERO)
	terrain.z_index = -10
	terrain.self_modulate = landscape_profile.ground
	add_child(terrain)
	var count: Vector2i = Vector2i(ceili(extent.x * Coords.PIXELS_PER_UNIT / 64.0),
		ceili(extent.y * Coords.PIXELS_PER_UNIT / 64.0))
	for y in range(count.y):
		for x in range(count.x):
			var cell_coord: Vector2i = Vector2i(posmod(x * 17 + y * 31 + x * y, 4), 0) if generated else coord
			terrain.set_cell(Vector2i(x, y), 0, cell_coord)

	_build_ground_patches(map)
	if DisplayServer.get_name().to_lower() != "headless":
		_landscape_details = LandscapeStyle.new()
		_landscape_details.name = "LandscapeDetails"
		_landscape_details.setup(climate, Coords.to_pixels(extent), int(map.get("seed", 0)))
		add_child(_landscape_details)
	if DisplayServer.get_name().to_lower() != "headless":
		_ambient_fx = AmbientFX.new()
		_ambient_fx.name = "AmbientFX"
		_ambient_fx.setup(climate, int(map.get("seed", 0)))
		add_child(_ambient_fx)


func _build_ground_patches(map: Dictionary) -> void:
	# Restore authored surface patches as visual-only native geometry.
	# No new collisions, map objects, navigation costs or simulation RNG.
	var layer := Node2D.new()
	layer.name = "GroundPatches"
	layer.z_index = -9
	layer.modulate = landscape_profile.ground
	add_child(layer)
	var ground: Dictionary = map.get("ground", {})
	var patch_index: int = -1
	for patch in ground.get("patches", []):
		patch_index += 1
		var dims: Array = patch.get("size", [])
		if dims.size() < 2:
			continue
		var radius: Vector2 = Coords.to_pixels(Vector2(float(dims[0]), float(dims[1]))) * 0.5
		if radius.x <= 0.0 or radius.y <= 0.0:
			continue
		var shape := Polygon2D.new()
		shape.position = Coords.to_pixels(Coords.from_map_position(patch.get("pos", [])))
		shape.rotation = -deg_to_rad(float(patch.get("rot_y", 0.0)))
		var color := Color(String(patch.get("color", "#526b47")))
		var points := PackedVector2Array([Vector2.ZERO])
		var colors := PackedColorArray([Color(color, 0.72)])
		var triangles: Array[PackedInt32Array] = []
		var segments: int = 48
		var phase: float = float(posmod(patch_index * 17 + int(map.get("seed", 0)), 97)) * TAU / 97.0
		var factors := [0.38, 0.68, 0.86, 1.0]
		var opacity := [0.70, 0.56, 0.24, 0.0]
		for ring in range(factors.size()):
			for i in range(segments):
				var angle: float = TAU * float(i) / float(segments)
				var edge: float = 1.0 + 0.06 * sin(angle * 3.0 + phase) + 0.045 * sin(angle * 7.0 - phase) + 0.025 * cos(angle * 11.0 + phase)
				var factor: float = float(factors[ring])
				var shade: Color = color.lerp(color.lightened(0.08), 0.5 + 0.5 * sin(angle * 3.0 + phase))
				points.append(Vector2(cos(angle), sin(angle)) * radius * edge * factor)
				colors.append(Color(shade, float(opacity[ring])))
		for i in range(segments):
			var next: int = (i + 1) % segments
			triangles.append(PackedInt32Array([0, 1 + i, 1 + next]))
			for ring in range(factors.size() - 1):
				var inner: int = 1 + ring * segments
				var outer: int = inner + segments
				triangles.append(PackedInt32Array([inner+i, outer+i, outer+next]))
				triangles.append(PackedInt32Array([inner+i, outer+next, inner+next]))
		shape.polygon = points
		shape.vertex_colors = colors
		shape.polygons = triangles
		layer.add_child(shape)
		# Only explicitly authored long terrain features receive a surface
		# accent. No automatic roads across keeps, blockers or rivers.
		var feature: StringName = ground_feature_kind_2d(String(map.get("id", "")), patch_index)
		if feature != &"":
			_add_ground_feature_2d(layer, shape.position, shape.rotation, radius, feature)


static func ground_feature_kind_2d(map_id: String, patch_index: int) -> StringName:
	match map_id:
		"salt_river_bend":
			if patch_index == 0:
				return &"river"
		"ulpian_capital":
			if patch_index == 4:
				return &"coast"
		"spine_pass":
			if patch_index == 0:
				return &"rocky_trail"
		"idrisar_caravan":
			if patch_index == 0:
				return &"sand_trail"
	return &""


func _add_ground_feature_2d(layer: Node2D, at: Vector2, angle: float, radius: Vector2, feature: StringName) -> void:
	var surface := Node2D.new()
	surface.position = at
	surface.rotation = angle
	layer.add_child(surface)
	var water: bool = feature in [&"river", &"coast"]
	var long_axis: bool = radius.y >= radius.x
	var length: float = maxf(radius.x, radius.y)
	var width: float = minf(radius.x, radius.y)
	var axis := Vector2(0, 1) if long_axis else Vector2(1, 0)
	var side := Vector2(axis.y, -axis.x)
	var curve := PackedVector2Array()
	for i in range(25):
		var t: float = float(i) / 24.0
		var along: float = (t * 2.0 - 1.0) * length * 0.82
		var shift: float = sin(t * TAU) * width * 0.13
		curve.append(axis * along + side * shift)
	var bank := Line2D.new()
	bank.points = curve
	bank.width = width * (1.10 if water else 0.80)
	bank.default_color = Color("#768c83") if water else Color("#77694e")
	bank.default_color.a = 0.50
	bank.begin_cap_mode = Line2D.LINE_CAP_ROUND
	bank.end_cap_mode = Line2D.LINE_CAP_ROUND
	bank.joint_mode = Line2D.LINE_JOINT_ROUND
	surface.add_child(bank)
	var inner := Line2D.new()
	inner.points = curve
	inner.width = width * (0.82 if water else 0.56)
	inner.default_color = Color("#527e8b") if water else (Color("#ab8b56") if feature == &"sand_trail" else Color("#77746b"))
	inner.default_color.a = 0.66
	inner.begin_cap_mode = Line2D.LINE_CAP_ROUND
	inner.end_cap_mode = Line2D.LINE_CAP_ROUND
	inner.joint_mode = Line2D.LINE_JOINT_ROUND
	surface.add_child(inner)
	for i in range(2, 23, 3):
		var mark := Line2D.new()
		var center: Vector2 = curve[i]
		mark.points = PackedVector2Array([center - side * width * 0.10, center + side * width * 0.10 + axis * 4.0])
		mark.width = 2.0
		mark.default_color = Color(0.76, 0.88, 0.87, 0.35) if water else Color(0.85, 0.76, 0.61, 0.22)
		surface.add_child(mark)


func _spawn_building(obj: Dictionary) -> void:
	spawn_building_2d(StringName(obj.get("id", "")), int(obj.get("team", 0)), Coords.from_map_position(obj.get("pos", [])), bool(obj.get("instant", false)))


func request_wall_layout_2d() -> void:
	if _wall_layout_pending_2d:
		return
	_wall_layout_pending_2d = true
	call_deferred("refresh_wall_layout_2d")


func refresh_wall_layout_2d() -> void:
	_wall_layout_pending_2d = false
	var horizontals: Array[Node2D] = []
	var verticals: Array[Node2D] = []
	for wall in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(wall) or wall.dead or wall.under_construction or not wall.is_stone_wall_2d():
			continue
		if wall.building_id == &"stone_wall":
			horizontals.append(wall)
		else:
			verticals.append(wall)
	# Recompute only when walls are built or destroyed, not per frame.
	# One junction per team and contact point, even with four arms.
	var contacts: Dictionary = {}
	for horizontal in horizontals:
		var h: Rect2 = horizontal.wall_footprint_2d()
		for vertical in verticals:
			if horizontal.team != vertical.team:
				continue
			var v: Rect2 = vertical.wall_footprint_2d()
			var mask: int = WallLayout.connection_mask(h, v)
			if mask == 0:
				continue
			var at := Vector2(v.get_center().x, h.get_center().y)
			var key: String = "%d:%d:%d" % [horizontal.team, roundi(at.x * 100.0), roundi(at.y * 100.0)]
			if contacts.has(key):
				contacts[key]["mask"] = int(contacts[key].mask) | mask
			else:
				contacts[key] = {"owner": horizontal, "at": at, "mask": mask}
	var by_owner: Dictionary = {}
	for contact in contacts.values():
		var junction: Dictionary = WallLayout.junction_piece(int(contact.mask))
		if junction.is_empty():
			continue
		junction["at"] = contact.at
		var owner_id: int = contact.owner.get_instance_id()
		if not by_owner.has(owner_id):
			by_owner[owner_id] = []
		by_owner[owner_id].append(junction)
	for horizontal in horizontals:
		var junctions: Array[Dictionary] = []
		junctions.assign(by_owner.get(horizontal.get_instance_id(), []))
		horizontal.set_wall_junctions_2d(junctions)


func spawn_building_2d(id: StringName, team: int, at: Vector2, instant: bool) -> Node2D:
	var body = BuildingBody.new()
	body.setup(id, team, instant)
	body.shadow_tint = landscape_profile.shadow
	body.shadow_direction = landscape_profile.direction
	if body.data.is_empty():
		body.free()
		return null
	body.position = Coords.to_pixels(at)
	actors.add_child(body)
	if is_instance_valid(fog):
		fog.refresh_actor(body)
	return body


func spawn_unit_2d(id: StringName, team: int, at: Vector2, squad_id: StringName = &"") -> Node2D:
	var unit = UnitBody.new()
	unit.setup(id, team)
	if unit.data.is_empty():
		unit.free()
		return null
	unit.position = Coords.to_pixels(at)
	unit.squad_id = squad_id
	actors.add_child(unit)
	if squad_id != &"":
		SquadScript.assign(unit)
	if is_instance_valid(fog):
		fog.refresh_actor(unit)
	return unit


func _find_summon_position_2d(at: Vector2) -> Variant:
	if not NavSystem.is_ready_for_queries() or not at.is_finite():
		return null
	var grid = NavSystem.grid
	var center: Vector2i = grid.world_to_cell(at)
	# Deterministic bounded search, with one-cell spacing between actors.
	# Summons must never materialize inside buildings, trees or map borders.
	for radius in range(7):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := center + Vector2i(x, y)
				if not grid.is_cell_walkable(cell):
					continue
				var candidate: Vector2 = at if radius == 0 else grid.cell_to_world(cell)
				if not contains_world_point_2d(candidate):
					continue
				var clear: bool = true
				for actor in get_tree().get_nodes_in_group("units"):
					if is_instance_valid(actor) and actor is Node2D and not actor.dead and actor.world_position_2d().distance_squared_to(candidate) < 0.81:
						clear = false
						break
				if clear:
					return candidate
	return null


func spawn_temporary_unit_2d(id: StringName, team: int, at: Vector2, lifetime: float, decoy_hp: int = 0) -> Node2D:
	if not GameState.match_active or lifetime <= 0.0 or not is_instance_valid(actors) or GameState.get_player(team) == null:
		return null
	var found: Variant = _find_summon_position_2d(at)
	if found == null:
		return null
	var unit = UnitBody.new()
	unit.setup(id, team)
	if unit.data.is_empty():
		unit.free()
		return null
	# Set before _ready: Player excludes temporary troops from combat counts.
	unit.set_meta("temporary_summon", true)
	unit.set_meta("temporary_lifetime", lifetime)
	unit.set_meta("husk_rebirthed", true)
	unit.temporary_time_left = lifetime
	if decoy_hp > 0:
		unit.set_meta("mirage_decoy", true)
		unit.data["hp"] = decoy_hp
		unit.data["damage"] = 0
		unit.data["attack_range"] = 0.0
		unit.data["can_build"] = false
		unit.data["display_name"] = "Mirage Decoy"
		unit.max_hp = decoy_hp
		unit.hp = decoy_hp
	var pos: Vector2 = found
	unit.position = Coords.to_pixels(pos)
	actors.add_child(unit)
	if is_instance_valid(fog):
		fog.refresh_actor(unit)
	return unit


func summon_power_units_2d(team: int, at: Vector2, radius: float, spec: Dictionary) -> int:
	var lifetime: float = float(spec.get("magnitude", 60))
	var spawned: int = 0
	var attempted: int = 0
	for entry in spec.get("summon_units", []):
		if not entry is Array or entry.size() < 2:
			continue
		var id: StringName = StringName(entry[0])
		var count: int = int(entry[1])
		for i in range(count):
			# Original radial placement, with collision-safe positions.
			var angle: float = float(attempted) * TAU / float(maxi(1, count + attempted))
			attempted += 1
			var offset := Vector2(cos(angle), sin(angle)) * maxf(1.0, radius)
			if spawn_temporary_unit_2d(id, team, at + offset, lifetime) != null:
				spawned += 1
	return spawned


func record_corpse_2d(dead_unit: Node2D, source: AnimatedSprite2D = null) -> Node2D:
	if not is_instance_valid(actors) or not is_instance_valid(dead_unit):
		return null
	if dead_unit.has_meta("temporary_summon") or dead_unit.has_meta("mirage_decoy"):
		return null
	var corpse = CorpseBody.new()
	corpse.name = "Corpse_%s" % String(dead_unit.unit_id)
	corpse.setup(dead_unit, source)
	actors.add_child(corpse)
	corpse.global_position = dead_unit.global_position
	if is_instance_valid(fog):
		corpse.visible = fog.point_visible(corpse.world_position_2d())
	if corpse.visible and animation_on_screen_2d(corpse.global_position) and DisplayServer.get_name().to_lower() != "headless":
		AudioDirector.play_native_event(&"unit_death", dead_unit.get_faction_id(), 0.70 if dead_unit.is_hero() else 0.35)
	return corpse


func reanimate_corpses_2d(team: int, at: Vector2, radius: float, count: int, lifetime: float) -> int:
	if count <= 0 or lifetime <= 0.0:
		return 0
	var candidates: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group("corpses"):
		if not is_instance_valid(node) or not node is Node2D or not node.has_method("available") or not node.available():
			continue
		var distance: float = node.world_position_2d().distance_to(at)
		if distance <= radius:
			candidates.append({"node": node, "distance": distance})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.distance) < float(b.distance)
	)
	var raised: int = 0
	for entry in candidates:
		if raised >= count:
			break
		var corpse: Node2D = entry.node
		if not is_instance_valid(corpse) or not corpse.available():
			continue
		var husk: Node2D = spawn_temporary_unit_2d(&"husk_bearer", team, corpse.world_position_2d(), lifetime)
		if husk == null:
			continue
		husk.set_meta("reanimated_husk", true)
		corpse.consume()
		raised += 1
	return raised


func schedule_husk_rebirth_2d(team: int, at: Vector2, delay: float, hp_ratio: float) -> void:
	_pending_husk_rebirths.append({"team": team, "at": at, "left": delay, "hp_ratio": hp_ratio})


func _physics_process(delta: float) -> void:
	if not GameState.match_active or not GameState.native_2d_match:
		return
	if auto_collect_enabled_2d and not _leaving_match:
		_auto_collect_left -= delta
		if _auto_collect_left <= 0.0:
			_auto_collect_left = 1.0
			assign_idle_harvesters_2d()
	_agriculture_accum += delta
	if _agriculture_accum >= 1.0:
		var step: float = _agriculture_accum
		_agriculture_accum = 0.0
		tick_agriculture_2d(step)
		for player in GameState.players.values():
			var previous_shortage: int = player.food_shortage_cycles_2d
			player.tick_population_food_2d(step)
			if player.team == GameState.human_team:
				if previous_shortage == 0 and player.food_shortage_cycles_2d > 0:
					_push_match_notice("food_shortage", "Faltam rações para as tropas! Produza alimentos.", true)
				elif previous_shortage <= Player.FOOD_GRACE_CYCLES_2D and player.food_shortage_cycles_2d > Player.FOOD_GRACE_CYCLES_2D:
					_push_match_notice("food_starvation", "FOME: os soldados estão perdendo vida!", true)
				elif previous_shortage > 0 and player.food_supplied_2d:
					_push_match_notice("food_restored", "Abastecimento das tropas restabelecido.")
	var pending: Array[Dictionary] = []
	for entry in _pending_husk_rebirths:
		entry.left = float(entry.left) - delta
		if float(entry.left) > 0.0:
			pending.append(entry)
			continue
		var found: Variant = _find_summon_position_2d(entry.at)
		if found == null:
			entry.left = 0.5
			pending.append(entry)
			continue
		var husk: Node2D = spawn_unit_2d(&"husk_bearer", int(entry.team), found)
		if is_instance_valid(husk):
			husk.set_meta("husk_rebirthed", true)
			husk.hp = maxi(1, roundi(float(husk.max_hp) * float(entry.hp_ratio)))
	_pending_husk_rebirths = pending



func tick_agriculture_2d(delta: float) -> void:
	if not GameState.match_active or delta <= 0.0:
		return
	# A staffed farm supports one field and one pen within 10 world units.
	# Each plot is allocated once, so overlapping farm radii never double output.
	for player in GameState.players.values():
		var farms: Array[Node2D] = []
		var plots: Array[Node2D] = []
		for building in player.buildings:
			if not is_instance_valid(building) or building.dead or building.under_construction:
				continue
			if building.building_id == &"farm" and building.active_harvester_count() > 0:
				farms.append(building)
			elif building.building_id in [&"wheat_field",&"cattle_pen"]:
				building.agriculture_active = false
				plots.append(building)
		var allocated: Dictionary = {}
		for plot in plots:
			var best: Node2D
			var distance: float = 10.0
			for farm in farms:
				var key: String = "%d:%s" % [farm.get_instance_id(),plot.building_id]
				if allocated.has(key):
					continue
				var d: float = plot.world_position_2d().distance_to(farm.world_position_2d())
				if d <= distance:
					distance = d
					best = farm
			if best == null:
				continue
			allocated["%d:%s" % [best.get_instance_id(),plot.building_id]] = true
			var grain_plot: bool = plot.building_id == &"wheat_field"
			var resource: StringName = &"grain" if grain_plot else &"meat"
			var amount: int = 6 if grain_plot else 4
			var cycle: float = 24.0 if grain_plot else 30.0
			var remaining: float = delta
			while remaining > 0.0 and player.can_store_food_2d(resource, amount):
				var step: float = minf(remaining, cycle - plot.agriculture_progress)
				plot.agriculture_progress += step
				remaining -= step
				if plot.agriculture_progress < cycle - 0.00001:
					break
				plot.agriculture_progress = 0.0
				player.set(String(resource), int(player.get(String(resource))) + amount)
				player.note_food_storage_2d(plot.world_position_2d())
			plot.agriculture_active = player.can_store_food_2d(resource, amount)
			plot.refresh_agriculture_art_2d()
		for building in player.buildings:
			if is_instance_valid(building) and building.has_realm_recipe_2d():
				building.tick_realm_production_2d(delta)


func _auto_economy_sources_2d(player: Object) -> Array[Node2D]:
	var sources: Array[Node2D] = []
	if auto_collect_mode_2d != AUTO_MATERIALS_2D:
		for building in player.buildings:
			if not is_instance_valid(building) or not building.is_harvest_source():
				continue
			if building.has_realm_recipe_2d() and (not building.realm_material_ready_2d() or not building.realm_output_space_2d()):
				continue
			sources.append(building)
	if auto_collect_mode_2d != AUTO_WORKSHOPS_2D:
		for source in get_tree().get_nodes_in_group("natural_resources_2d"):
			if not is_instance_valid(source) or not source.is_harvest_source():
				continue
			if is_instance_valid(fog) and not fog.point_visible(source.world_position_2d()):
				continue
			sources.append(source)
	return sources


func _auto_job_candidates_2d(worker: Node2D, player: Object, sources: Array[Node2D]) -> Array[Dictionary]:
	var shortlist: Array[Dictionary] = []
	var at: Vector2 = worker.world_position_2d()
	for source in sources:
		if not is_instance_valid(source) or not source.is_harvest_source() or not source.can_accept_harvester(worker):
			continue
		var distance: float = at.distance_to(source.world_position_2d())
		var score: float = maxf(distance, 0.25)
		if source.has_method("resource_kind_2d"):
			if auto_collect_mode_2d == AUTO_WORKSHOPS_2D or distance > AUTO_NATURAL_RADIUS_2D:
				continue
			if is_instance_valid(fog) and not fog.point_visible(source.world_position_2d()):
				continue
			if auto_collect_mode_2d == AUTO_BALANCED_2D:
				var stock: int = int(player.get(String(source.resource_kind_2d())))
				# Prefer a nearby scarce material without sending workers
				# across the whole map solely because a stock is empty.
				if stock < 24:
					score *= 0.55
				elif stock < 60:
					score *= 0.8
		else:
			if auto_collect_mode_2d == AUTO_MATERIALS_2D:
				continue
			if source.has_realm_recipe_2d() and (not source.realm_material_ready_2d() or not source.realm_output_space_2d()):
				continue
		var entry := {"source": source, "score": score, "distance": distance}
		var insert_at: int = shortlist.size()
		for i in range(shortlist.size()):
			if score < float(shortlist[i].score):
				insert_at = i
				break
		if insert_at >= AUTO_ROUTE_CANDIDATES_2D:
			continue
		shortlist.insert(insert_at, entry)
		if shortlist.size() > AUTO_ROUTE_CANDIDATES_2D:
			shortlist.pop_back()
	return shortlist


func assign_idle_harvesters_2d(limit: int = 4) -> int:
	# Opt-in civilian assistance only. Never recruit, attack, build, spend,
	# interrupt current orders, or touch the enemy economy.
	if not auto_collect_enabled_2d or not GameState.match_active or _leaving_match or MultiplayerState.has_multiplayer_match():
		return 0
	var player = GameState.get_player(GameState.human_team)
	var budget: int = clampi(limit, 0, 8)
	if player == null or player.units.is_empty() or budget == 0:
		return 0
	var sources: Array[Node2D] = _auto_economy_sources_2d(player)
	var assigned: int = 0
	var attempted: int = 0
	var count: int = player.units.size()
	var visited: int = 0
	_auto_worker_cursor_2d = posmod(_auto_worker_cursor_2d, count)
	while visited < count and assigned < budget and attempted < AUTO_WORKER_ATTEMPTS_2D:
		var worker = player.units[_auto_worker_cursor_2d]
		_auto_worker_cursor_2d = (_auto_worker_cursor_2d + 1) % count
		visited += 1
		if not is_instance_valid(worker) or not worker.can_auto_harvest_2d():
			continue
		attempted += 1
		# Cargo from a cancelled or exhausted job must be delivered first.
		# Never mix material types or lock a new source while carrying old cargo.
		if worker.harvest_cargo() > 0:
			if worker.start_cargo_delivery_2d():
				assigned += 1
			continue
		for entry in _auto_job_candidates_2d(worker, player, sources):
			var source: Node2D = entry.source
			if not is_finite(worker.harvest_route_length_2d(source)):
				continue
			if worker.start_harvest(source):
				assigned += 1
				break
	return assigned

func can_place_2d(id: StringName, team: int, at: Vector2, builder: Node = null, ignore_keep_radius: bool = false) -> bool:
	return placement_block_reason_2d(id, team, at, builder, ignore_keep_radius).is_empty()


func placement_block_reason_2d(id: StringName, team: int, at: Vector2, builder: Node = null, ignore_keep_radius: bool = false, moving: Node = null) -> String:
	if not at.is_finite():
		return "Posição inválida"
	var spec: Dictionary = FactionDB.building(id)
	if spec.is_empty() or not FactionDB.placeable_building_ids().has(id) or id == &"verdant_tree":
		return "Estrutura indisponível"
	var size: Array = map_data.get("size", [140, 140])
	var extent := Vector2(float(size[0]), float(size[1]))
	var fp: Vector2 = moving.get_footprint() if is_instance_valid(moving) else spec.footprint
	var rect := Rect2(at - fp * 0.5, fp)
	if not Rect2(-extent * 0.5, extent).encloses(rect):
		return "Fora dos limites do mapa"
	var radius: float = 60.0
	if is_instance_valid(builder) and builder.get_unit_id() == &"wayfarer" and builder.get_faction_id() == &"sahanar":
		radius *= 1.5
	var within_radius: bool = false
	for keep in get_tree().get_nodes_in_group("keep_team_%d" % team):
		if is_instance_valid(keep) and not keep.dead and at.distance_to(keep.world_position_2d()) <= radius:
			within_radius = true
			break
	if not within_radius and not ignore_keep_radius:
		return "Fora da área de construção do castelo"
	for building in get_tree().get_nodes_in_group("buildings"):
		if building == moving or not is_instance_valid(building) or not building is Node2D or building.dead:
			continue
		var other: Vector2 = building.get_footprint()
		if rect.intersects(Rect2(building.world_position_2d() - other * 0.5, other)):
			return "Local ocupado"
	# Planned sites are reserved without charging gold before arrival.
	for worker in get_tree().get_nodes_in_group("units"):
		if worker == builder or not is_instance_valid(worker) or not worker.has_method("pending_build_order_2d"):
			continue
		var order: Dictionary = worker.pending_build_order_2d()
		if order.is_empty():
			continue
		var other_fp: Vector2 = FactionDB.building(StringName(order.id)).get("footprint", Vector2(2, 2))
		var other_at: Vector2 = order.position
		if rect.intersects(Rect2(other_at - other_fp * 0.5, other_fp)):
			return "Local reservado ou ocupado"
	for blocker in get_tree().get_nodes_in_group("temporary_path_blockers"):
		if is_instance_valid(blocker) and blocker is Node2D and not blocker.expired:
			var block_at: Vector2 = Coords.to_world(blocker.global_position)
			var block_size: Vector2 = Vector2.ONE * float(blocker.radius) * 2.0
			if rect.intersects(Rect2(block_at - block_size * 0.5, block_size)):
				return "Local bloqueado"
	# Buildings also cannot be placed on physical tree/rock blockers.
	for actor in actors.get_children():
		if actor is StaticBody2D and actor.has_method("_make_art") and actor.collision_layer == 1:
			var radius_world: float = float(actor.get("_block_radius"))
			var pos: Vector2 = Coords.to_world(actor.global_position)
			if rect.intersects(Rect2(pos - Vector2.ONE * radius_world, Vector2.ONE * radius_world * 2.0)):
				return "Terreno obstruído"
	if id == &"quarry" and BuildingBody.nearest_quarry_rock_2d(get_tree(), at) == null:
		return "Precisa de rocha natural a até 8 unidades"
	return ""


func _spawn_prop(obj: Dictionary) -> void:
	var body = PropBody.new()
	body.setup(StringName(obj.get("id", "")), float(obj.get("scale", 1.0)))
	body.shadow_tint = landscape_profile.shadow
	body.shadow_direction = landscape_profile.direction
	body.position = Coords.to_pixels(Coords.from_map_position(obj.get("pos", [])))
	if body.prop_id in [&"water_pool", &"lava_pool", &"snow_patch", &"ground_patch", &"dune"]:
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
	var resource_panel := PanelContainer.new()
	_resource_panel = resource_panel
	resource_panel.name = "NativeEconomyPanel"
	resource_panel.position = Vector2(12, 10)
	resource_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var resource_frame := StyleBoxFlat.new()
	resource_frame.bg_color = Color("#26241ff2")
	resource_frame.border_color = Color("#b69b65")
	resource_frame.set_border_width_all(1)
	resource_frame.set_corner_radius_all(6)
	resource_frame.content_margin_left = 14.0
	resource_frame.content_margin_right = 14.0
	resource_frame.content_margin_top = 8.0
	resource_frame.content_margin_bottom = 8.0
	resource_panel.add_theme_stylebox_override("panel", resource_frame)
	layer.add_child(resource_panel)
	var economy_column := VBoxContainer.new()
	economy_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	economy_column.add_theme_constant_override("separation", 5)
	resource_panel.add_child(economy_column)
	_build_economy_groups_2d(economy_column)
	var economy_divider := HSeparator.new()
	economy_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	economy_column.add_child(economy_divider)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 17)
	_status.add_theme_color_override("font_color", Color("#f1e2bd"))
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.text = "População · Trabalhadores · Alimentação"
	economy_column.add_child(_status)
	_notice_label = Label.new()
	_notice_label.position = Vector2(20, 150)
	_notice_label.add_theme_font_size_override("font_size", 17)
	_notice_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_notice_label.add_theme_constant_override("outline_size", 4)
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_notice_label)
	GameState.base_under_attack.connect(_notice_base_attack)
	GameState.building_completed.connect(_notice_building_complete)
	GameState.unit_trained.connect(_notice_unit_trained)
	GameState.hero_leveled.connect(_notice_hero_level)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_selection)
	_build_command_panel(layer)
	_build_minimap_panel(layer)
	_build_faction_panel(layer)
	_build_save_panel(layer)
	resource_panel.resized.connect(_layout_economy_hud_2d)
	_layout_economy_hud_2d()
	tutorial = TutorialBody.new()
	layer.add_child(tutorial)
	Selection.selection_changed.connect(_refresh_commands)
	Selection.selection_changed.connect(_native_selection_sound)
	CommandBus.command_applied.connect(_native_command_sound)
	CommandBus.command_rejected.connect(_native_rejected_sound)
	_refresh_commands()


func _build_economy_groups_2d(parent: VBoxContainer) -> void:
	var groups := HBoxContainer.new()
	groups.name = "ResourceGroups"
	groups.mouse_filter = Control.MOUSE_FILTER_IGNORE
	groups.add_theme_constant_override("separation", 9)
	parent.add_child(groups)
	for group in ECONOMY_GROUPS_2D:
		var section := VBoxContainer.new()
		section.mouse_filter = Control.MOUSE_FILTER_IGNORE
		section.add_theme_constant_override("separation", 3)
		groups.add_child(section)
		var heading := Label.new()
		heading.text = String(group.name)
		heading.add_theme_font_size_override("font_size", 14)
		heading.add_theme_color_override("font_color", Color(String(group.color)))
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		section.add_child(heading)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_theme_constant_override("h_separation", 5)
		grid.add_theme_constant_override("v_separation", 2)
		section.add_child(grid)
		for entry in group.entries:
			var key: String = String(entry[0])
			var cell := Label.new()
			cell.name = key
			cell.set_meta("resource_name", String(entry[1]))
			cell.custom_minimum_size.x = float(group.width)
			cell.add_theme_font_size_override("font_size", 16)
			cell.clip_text = true
			cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.text = "%s  0" % String(entry[1])
			grid.add_child(cell)
			_resource_values_2d[key] = cell


func _layout_economy_hud_2d() -> void:
	if not is_instance_valid(_resource_panel) or not is_instance_valid(_notice_label):
		return
	var bottom: float = _resource_panel.position.y + _resource_panel.size.y
	_notice_label.position = Vector2(20, bottom + 8.0)
	# Reserve the notice area so save controls never move when a new alert arrives.
	if is_instance_valid(_save_panel_2d):
		_save_panel_2d.position = Vector2(16, maxf(180.0, bottom + 100.0))


func _refresh_resource_values_2d(player: Object) -> void:
	var capacity: int = player.food_capacity_2d()
	for key in _resource_values_2d:
		var cell: Label = _resource_values_2d[key]
		var amount: int = int(player.get(key))
		var next_text: String = "%s  %d" % [cell.get_meta("resource_name"), amount]
		if cell.text != next_text:
			cell.text = next_text
		var color := Color("#f1e2bd")
		if StringName(key) in player.FOOD_RESOURCES_2D and amount >= capacity:
			color = Color("#e7b56f")
		elif amount == 0:
			color = Color("#b4aca0")
		if cell.get_theme_color("font_color") != color:
			cell.add_theme_color_override("font_color", color)


func _push_match_notice(key: String, message: String, urgent: bool = false) -> void:
	if not GameState.match_active:
		return
	for notice in _match_notices:
		if notice.key == key:
			notice.count += 1
			notice.left = NOTICE_DURATION
			_refresh_match_notices()
			return
	if _match_notices.size() >= NOTICE_LIMIT:
		var remove_index: int = 0
		for i in range(_match_notices.size()):
			if not bool(_match_notices[i].urgent):
				remove_index = i
				break
		if not urgent and bool(_match_notices[remove_index].urgent):
			return
		_match_notices.remove_at(remove_index)
	_match_notices.append({"key": key, "message": message, "urgent": urgent, "count": 1, "left": NOTICE_DURATION})
	_refresh_match_notices()


func _refresh_match_notices() -> void:
	if not is_instance_valid(_notice_label):
		return
	var lines: Array[String] = []
	var urgent: bool = false
	for notice in _match_notices:
		var line: String = str(notice.message)
		if int(notice.count) > 1:
			line += " ×%d" % int(notice.count)
		lines.append(line)
		urgent = urgent or bool(notice.urgent)
	_notice_label.text = "\n".join(lines)
	_notice_label.modulate = Color("#ffb1a0") if urgent else Color("#f1dfb7")


func _tick_match_notices(delta: float) -> void:
	if _match_notices.is_empty():
		return
	var changed: bool = false
	for i in range(_match_notices.size() - 1, -1, -1):
		_match_notices[i].left -= delta
		if float(_match_notices[i].left) <= 0.0:
			_match_notices.remove_at(i)
			changed = true
	if changed:
		_refresh_match_notices()


func _native_selection_sound() -> void:
	if Selection.has_building() or not _commandable_units().is_empty():
		AudioDirector.play_native_event(&"unit_select", GameState.faction_for_human(), 0.4)


func _native_command_sound(command: Dictionary, result: Dictionary) -> void:
	if int(command.get("team", 0)) != GameState.human_team:
		return
	var kind: StringName = StringName(command.get("kind", ""))
	if int(result.get("applied", 0)) <= 0:
		AudioDirector.play_native_event(&"ui_error", GameState.faction_for_human(), 0.4)
		return
	var cue: StringName = &"ui_confirm"
	match kind:
		&"move", &"rally", &"patrol": cue = &"order_move"
		&"attack_move", &"attack_target": cue = &"order_attack"
		&"hero_power", &"faction_power": cue = &"hero_power"
		&"build_structure": cue = &"build_started"
	AudioDirector.play_native_event(cue, GameState.faction_for_human(), 0.6)


func _native_rejected_sound(command: Dictionary, _reason: String) -> void:
	if int(command.get("team", 0)) == GameState.human_team:
		AudioDirector.play_native_event(&"ui_error", GameState.faction_for_human(), 0.4)


func _notice_base_attack(team: int, _attacker_team: int, id: StringName) -> void:
	if team == GameState.human_team:
		AudioDirector.play_native_event(&"base_attack", GameState.faction_for_human(), 0.75)
		_push_match_notice("base_attack", "ATENÇÃO: %s sob ataque!" % str(FactionDB.building(id).get("display_name", id)), true)


func _notice_building_complete(team: int, id: StringName) -> void:
	if team == GameState.human_team:
		AudioDirector.play_native_event(&"build_complete", GameState.faction_for_human(), 0.75)
		_push_match_notice("building:" + String(id), "Construção concluída: %s" % str(FactionDB.building(id).get("display_name", id)))


func _notice_unit_trained(team: int, id: StringName) -> void:
	if team == GameState.human_team:
		AudioDirector.play_native_event(&"unit_trained", GameState.faction_for_human(), 0.75)
		_push_match_notice("unit:" + String(id), "Tropa recrutada: %s" % str(FactionDB.unit(id).get("display_name", id)))


func _notice_hero_level(team: int, id: StringName, new_level: int) -> void:
	if team == GameState.human_team:
		AudioDirector.play_native_event(&"hero_level", GameState.faction_for_human(), 0.75)
		_push_match_notice("hero:%s:%d" % [id, new_level], "%s alcançou nível %d" % [FactionDB.unit(id).get("display_name", id), new_level])


func _draw_selection() -> void:
	if _dragging:
		var rect := Rect2(_drag_start, get_viewport().get_mouse_position() - _drag_start).abs()
		_overlay.draw_rect(rect, Color(0.5, 1.0, 0.6, 0.12))
		_overlay.draw_rect(rect, Color("#b4f5a7"), false, 2.0)


func _unhandled_input(event: InputEvent) -> void:
	if actors == null or _leaving_match:
		return
	if not GameState.match_active:
		return
	if event is InputEventMouseButton:
		if is_instance_valid(_relocating) and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_finish_relocation_2d(Coords.to_world(get_global_mouse_position()))
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_relocating = null
				queue_redraw()
				return
		if _attack_move_mode and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if _patrol_mode:
					issue_patrol_order_2d(Coords.to_world(get_global_mouse_position()))
				else:
					issue_ground_order_2d(Coords.to_world(get_global_mouse_position()), not _plain_move_mode)
				_attack_move_mode = false
				_patrol_mode = false
				queue_redraw()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_attack_move_mode = false
				_patrol_mode = false
				queue_redraw()
				return
		if _faction_power_mode != &"" and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				CommandBus.submit_native_2d(&"faction_power", GameState.human_team, [], null, Coords.to_world(get_global_mouse_position()), {"power_id": String(_faction_power_mode)})
				_clear_power_mode()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_clear_power_mode()
				return
		if _power_mode != &"" and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_cast_selected_power()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_clear_power_mode()
				return
		if _build_mode != &"" and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_place_selected_building()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_build_mode = &""
				queue_redraw()
				return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag_start = event.position
				_dragging = true
			elif _dragging:
				_dragging = false
				_select_area(Rect2(_drag_start, event.position - _drag_start).abs(), event.shift_pressed)
			_overlay.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_issue_context_order()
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
		elif key == KEY_H:
			_hold_selected()
		elif key == KEY_P:
			_start_patrol()
		elif key == KEY_HOME:
			_focus_home_keep()
		elif key == KEY_ESCAPE:
			_relocating = null
			_attack_move_mode = false
			_patrol_mode = false
			_clear_power_mode()
			_build_mode = &""
			Selection.clear()
		elif key == KEY_S and event.ctrl_pressed:
			CommandBus.submit_native_2d(&"stop", GameState.human_team, _commandable_units())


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
				if b is Node2D and can_target_2d(GameState.human_team, b) and Rect2(b.global_position - Coords.to_pixels(b.get_footprint()) * 0.5, Coords.to_pixels(b.get_footprint())).has_point(at):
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


func _exit_tree() -> void:
	if GameState.native_2d_match:
		GameState.match_active = false
		GameState.native_2d_match = false


func _on_native_match_ended(winner: int) -> void:
	_match_result = "VITÓRIA" if winner == GameState.human_team else "DERROTA"
	_match_notices.clear()
	_refresh_match_notices()
	_attack_move_mode = false
	_patrol_mode = false
	_build_mode = &""
	_clear_power_mode()
	MapSession.last_match_winner_team = winner
	MapSession.last_match_human_team = GameState.human_team
	MapSession.last_match_time = GameState.match_time
	MapSession.last_match_stats = GameState.match_stats_snapshot()
	if is_instance_valid(_results_button):
		_results_button.visible = true


func _commandable_units() -> Array:
	Selection.prune_invalid()
	return Selection.units.filter(func(unit): return is_instance_valid(unit) and unit.team == GameState.human_team and unit.has_method("move_to_2d") and not unit.dead)


func _pick_actor(at: Vector2) -> Node2D:
	var best: float = 28.0 / camera.zoom.x
	var result: Node2D
	for unit in get_tree().get_nodes_in_group("units"):
		if not unit is Node2D or not can_target_2d(GameState.human_team, unit):
			continue
		var d: float = unit.global_position.distance_to(at)
		if d < best:
			best = d
			result = unit
	if result != null:
		return result
	for b in get_tree().get_nodes_in_group("buildings"):
		if not b is Node2D or not can_target_2d(GameState.human_team, b):
			continue
		var fp: Vector2 = Coords.to_pixels(b.get_footprint())
		if Rect2(b.global_position - fp * 0.5, fp).has_point(at):
			return b
	return null


func _pick_natural_resource_2d(at: Vector2) -> Node2D:
	var best: Node2D
	var distance: float = INF
	for source in get_tree().get_nodes_in_group("natural_resources_2d"):
		if not is_instance_valid(source) or not source.is_harvest_source():
			continue
		if is_instance_valid(fog) and not fog.point_visible(source.world_position_2d()):
			continue
		var local: Vector2 = at - source.global_position
		var radius: float = maxf(18.0, Coords.PIXELS_PER_UNIT * source.harvest_edge_radius_2d())
		# Click the trunk/base, or the visible canopy of a tree.
		var height: float = radius * (3.0 if source.resource_kind_2d() == &"wood" else 1.0)
		if absf(local.x) <= radius and local.y >= -height and local.y <= radius:
			var d: float = local.length_squared()
			if d < distance:
				best = source
				distance = d
	return best


func _issue_context_order() -> void:
	var pos: Vector2 = Coords.to_world(get_global_mouse_position())
	var clicked: Node2D = _pick_actor(get_global_mouse_position())
	var units: Array = _commandable_units()
	var team: int = GameState.human_team
	if not units.is_empty():
		if clicked != null and clicked.team != team:
			CommandBus.submit_native_2d(&"attack_target", team, units, clicked)
		elif clicked != null and clicked.has_method("is_harvest_source") and clicked.is_harvest_source():
			CommandBus.submit_native_2d(&"harvest", team, units, clicked)
		elif clicked != null and clicked.has_method("get_footprint") and clicked.hp < clicked.max_hp and not clicked.under_construction:
			CommandBus.submit_native_2d(&"repair", team, units, clicked)
		else:
			var natural: Node2D = _pick_natural_resource_2d(get_global_mouse_position()) if clicked == null else null
			var builders: Array = units.filter(func(unit): return unit.can_build())
			if natural != null and not builders.is_empty():
				CommandBus.submit_native_2d(&"harvest", team, builders, natural)
			else:
				issue_ground_order_2d(pos)
	elif Selection.has_building() and Selection.building.team == team:
		CommandBus.submit_native_2d(&"rally", team, [], Selection.building, pos)


func _build_command_panel(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -186
	_selection_panel = panel
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#30271f")
	frame.border_color = Color("#b69b65")
	frame.border_width_top = 3
	frame.content_margin_left = 12.0
	frame.content_margin_right = 12.0
	frame.content_margin_top = 4.0
	frame.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	panel.add_child(col)
	_details = Label.new()
	_details.add_theme_font_size_override("font_size", 20)
	_details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_details)
	_queue_details = Label.new()
	_queue_details.add_theme_font_size_override("font_size", 17)
	_queue_details.add_theme_color_override("font_color", Color("#dfc797"))
	_queue_details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_queue_details)
	_selection_scroll = ScrollContainer.new()
	_selection_scroll.custom_minimum_size.y = 60
	_selection_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_selection_scroll.visible = false
	col.add_child(_selection_scroll)
	_selection_strip = HBoxContainer.new()
	_selection_scroll.add_child(_selection_strip)
	_command_tabs = HBoxContainer.new()
	_command_tabs.add_theme_constant_override("separation", 8)
	col.add_child(_command_tabs)
	var scroll := ScrollContainer.new()
	_command_scroll_2d = scroll
	scroll.custom_minimum_size.y = 78
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_command_panel = HBoxContainer.new()
	scroll.add_child(_command_panel)


func selection_roster_2d() -> Dictionary:
	# Never expand a selection to unselected units, or expose enemy stats.
	var groups: Dictionary = {}
	for unit in Selection.units:
		if not is_instance_valid(unit) or unit.dead or unit.team != GameState.human_team or not unit.has_method("get_unit_id"):
			continue
		var id: StringName = unit.get_unit_id()
		if not groups.has(id):
			groups[id] = {"count": 0, "hp": 0, "max_hp": 0, "affected": 0, "role": unit.get_archetype()}
		var row: Dictionary = groups[id]
		row.count += 1
		row.hp += unit.hp
		row.max_hp += unit.max_hp
		if not unit._status_effects.is_empty() or not unit._buffs.is_empty():
			row.affected += 1
	return groups


func _filter_selected_type(id: StringName) -> void:
	var filtered: Array = []
	for unit in Selection.units:
		if is_instance_valid(unit) and not unit.dead and unit.team == GameState.human_team and unit.has_method("get_unit_id") and unit.get_unit_id() == id:
			filtered.append(unit)
	if not filtered.is_empty():
		Selection.select_units(filtered)


func _refresh_selection_strip() -> void:
	if not is_instance_valid(_selection_strip):
		return
	var roster: Dictionary = selection_roster_2d()
	var ids: Array = roster.keys()
	ids.sort()
	_selection_scroll.visible = not ids.is_empty()
	_selection_panel.offset_top = -246 if not ids.is_empty() else -186
	if is_instance_valid(_minimap_panel):
		_minimap_panel.offset_bottom = _selection_panel.offset_top - 8
		_minimap_panel.offset_top = _minimap_panel.offset_bottom - 300
	if ids != _selection_strip_signature:
		_selection_strip_signature = ids.duplicate()
		_selection_buttons.clear()
		for child in _selection_strip.get_children():
			_selection_strip.remove_child(child)
			child.queue_free()
		for id in ids:
			var button := Button.new()
			button.custom_minimum_size = Vector2(142, 48)
			button.add_theme_font_size_override("font_size", 15)
			button.icon = _recruit_icon(id, GameState.human_team)
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", 32)
			button.pressed.connect(_filter_selected_type.bind(id))
			_selection_strip.add_child(button)
			_selection_buttons[id] = button
	for id in ids:
		var row: Dictionary = roster[id]
		var button: Button = _selection_buttons[id]
		var name_text: String = str(FactionDB.unit(id).get("display_name", id))
		var percent: int = roundi(float(row.hp) * 100.0 / maxf(1.0, float(row.max_hp)))
		button.text = "%s ×%d\nVida %d%%%s" % [name_text, row.count, percent, " · Efeitos %d" % row.affected if row.affected > 0 else ""]
		button.tooltip_text = "%s\n%d selecionados · Vida %d/%d\n%d com efeitos ativos\nClique para selecionar somente este tipo." % [name_text, row.count, row.hp, row.max_hp, row.affected]
		button.modulate = Color("#f2bbab") if percent < 35 else Color.WHITE


func _refresh_commands() -> void:
	if not is_instance_valid(_command_panel):
		return
	var context: String = "none"
	if Selection.has_building():
		context = "building:%s" % Selection.building.get_instance_id()
	elif not Selection.units.is_empty():
		var hero: Node2D = _selected_hero()
		context = "army"
		if hero != null:
			context = "hero:%s" % hero.get_instance_id()
		else:
			for unit in _commandable_units():
				if unit.can_build():
					context = "worker"
					break
	if context != _command_context:
		_relocating = null
		_active_command_category = &""
		if is_instance_valid(_command_scroll_2d):
			_command_scroll_2d.scroll_horizontal = 0
		_command_context = context
	_populate_commands()
	_rebuild_command_tabs()


func _populate_commands() -> void:
	if _command_panel == null:
		return
	_refresh_selection_strip()
	for child in _command_panel.get_children():
		_command_panel.remove_child(child)
		child.queue_free()
	var team: int = GameState.human_team
	var hero: Node2D = _selected_hero()
	if hero != null:
		for power_id in FactionDB.powers_for_hero(hero.unit_id):
			var spec: Dictionary = FactionDB.power(power_id)
			var label: String = String(spec.get("display_name", power_id))
			if not NativePowers.supported(power_id):
				label += "\nPorte pendente"
			elif hero.level < int(spec.get("level_required", 1)):
				label += "\nNível %d" % int(spec.level_required)
			elif GameState.native_hero_power_once_used(team, hero.unit_id, power_id):
				label += "\nUtilizado"
			elif hero.get_power_cooldown(power_id) > 0.0:
				label += "\n%ds" % ceili(hero.get_power_cooldown(power_id))
			_add_action(label, _set_power_mode.bind(power_id), not hero.can_use_power(power_id), &"", &"", &"powers")
		_add_action("Mover", _start_plain_move)
		_add_action("Ataque-mover", _start_attack_move)
		_add_action("Manter posição (H)", _hold_selected)
		_add_action("Patrulhar (P)", _start_patrol)
		_add_action("Parar", _stop_selected)
		_add_formation_action_2d()
		return
	for unit in Selection.units:
		if is_instance_valid(unit) and unit.team == team and unit.can_build():
			for id in FactionDB.placeable_building_ids():
				if unit.can_build_structure(id):
					var spec: Dictionary = FactionDB.building(id)
					_add_build_action(id, spec)
			_add_action("Equipar ferramenta\n+25% coleta natural", _equip_selected_tools_2d, false, &"equip_tool")
			_add_action("Mover", _start_plain_move)
			_add_action("Ataque-mover", _start_attack_move)
			_add_action("Manter posição (H)", _hold_selected)
			_add_action("Patrulhar (P)", _start_patrol)
			_add_action("Parar", _stop_selected)
			_add_formation_action_2d()
			return
	if Selection.has_building() and Selection.building.team == team:
		var building = Selection.building
		if building.can_demolish_2d():
			_add_action("Mover construção", _start_relocation_2d, false, &"relocate")
			_add_action("Demolir", _request_demolition_2d, false, &"demolish")
		var p = GameState.get_player(team)
		if p != null and not building.under_construction:
			if building.is_gate_2d():
				_add_action("Fechar portão" if building.gate_target_open else "Abrir portão", _toggle_selected_gate_2d, false, &"gate")
				return
			if building.upgrading_producer or building.researching_tech:
				return
			if building.can_upgrade_tier():
				_add_action("Torre nível %d\n%d ouro" % [building.tier + 1, building.next_tier_cost()], _upgrade_selected.bind(&"upgrade_tower"), false, &"tower")
			if building.can_upgrade_producer():
				var upgrade: Dictionary = FactionDB.building(building.next_producer_upgrade_target())
				_add_action("%s\n%d ouro" % [upgrade.get("display_name", "Evoluir"), building.next_producer_upgrade_cost()], _upgrade_selected.bind(&"upgrade_producer"), false, &"upgrade")
			for tech_id in building.tech_research_options():
				if p.has_researched_tech(tech_id):
					continue
				var research: Dictionary = FactionDB.tech(tech_id)
				if not NativeTech.supported(tech_id):
					_add_action("%s\nPorte pendente" % research.get("display_name", tech_id), Callable(), true, &"", &"", &"research")
				else:
					_add_action("%s\n%d ouro" % [research.get("display_name", tech_id), FactionDB.research_cost(tech_id)], _research_selected.bind(tech_id), false, &"research", tech_id)
			for id in FactionDB.producer_units(p.faction_id, building.building_id):
				_add_recruit_action(id, building)
	elif not Selection.units.is_empty():
		_add_action("Mover", _start_plain_move)
		_add_action("Ataque-mover", _start_attack_move)
		_add_action("Manter posição (H)", _hold_selected)
		_add_action("Patrulhar (P)", _start_patrol)
		_add_action("Parar", _stop_selected)
		_add_formation_action_2d()


func _formation_label_2d() -> String:
	match _formation_mode_2d:
		&"line": return "Linha"
		&"column": return "Coluna"
		_: return "Compacta"


func _add_formation_action_2d() -> void:
	if _commandable_units().size() < 2:
		return
	_add_action("Formação\n" + _formation_label_2d(), _cycle_formation_2d, false, &"", &"formation")
	var button: Button = _command_panel.get_child(_command_panel.get_child_count() - 1)
	button.tooltip_text = "Alternar entre compacta, linha de batalha e coluna de marcha. Afeta a próxima ordem de movimento, ataque-mover ou patrulha."


func _cycle_formation_2d() -> void:
	if _commandable_units().size() < 2:
		return
	var index: int = FORMATION_MODES_2D.find(_formation_mode_2d)
	_formation_mode_2d = FORMATION_MODES_2D[(index + 1) % FORMATION_MODES_2D.size()]
	for button in _command_panel.get_children():
		if button.get_meta("action_id", &"") == &"formation":
			button.text = "Formação\n" + _formation_label_2d()


func _recruit_caption(id: StringName) -> String:
	var spec: Dictionary = FactionDB.unit(id)
	var batch: int = FactionDB.unit_train_batch_count(id)
	return "%s%s\n%d ouro · %.0fs" % [spec.get("display_name", id), " ×%d" % batch if batch > 1 else "", FactionDB.unit_train_cost(id), float(spec.get("train_time", 0.0)) * batch]


func _recruit_tooltip(id: StringName, building: Node) -> String:
	var spec: Dictionary = FactionDB.unit(id)
	var batch: int = FactionDB.unit_train_batch_count(id)
	var role_names := {&"builder": "Trabalhador", &"melee": "Infantaria", &"ranged": "Ataque à distância", &"cavalry": "Cavalaria", &"hero": "Herói"}
	var lines: Array[String] = [str(spec.get("display_name", id)), str(role_names.get(spec.get("archetype", &""), "Unidade")), "%d ouro · %d unidade(s) · %.1fs por unidade" % [FactionDB.unit_train_cost(id), batch, float(spec.get("train_time", 0.0))], "Vida: %d | Dano: %d | Alcance: %.1f" % [int(spec.get("hp", 0)), int(spec.get("damage", 0)), float(spec.get("attack_range", 0.0))], "Velocidade: %.1f | Intervalo de ataque: %.1fs" % [float(spec.get("move_speed", 0.0)), float(spec.get("attack_cooldown", 0.0))]]
	var req: StringName = spec.get("requires", &"")
	if req != &"":
		lines.append("Requer: %s" % FactionDB.building(req).get("display_name", req))
	if int(spec.get("requires_towers", 0)) > 0:
		lines.append("Requer %d torre(s) concluída(s)" % int(spec.requires_towers))
	if int(spec.get("requires_tier3_towers", 0)) > 0:
		lines.append("Requer %d torre(s) de nível III" % int(spec.requires_tier3_towers))
	var reason: String = building.training_block_reason(id)
	lines.append("Disponível para recrutar" if reason.is_empty() else reason)
	return "\n".join(lines)


func _recruit_icon(id: StringName, team: int) -> Texture2D:
	var key: String = "%d:%s" % [team, id]
	if _recruit_icons.has(key):
		return _recruit_icons[key]
	var spec: Dictionary = FactionDB.unit(id)
	var archetype: StringName = spec.get("archetype", &"")
	var role: String = RecruitArt.role_for(id, archetype, bool(spec.get("mounted_visual", false)))
	var frames: SpriteFrames = OriginalTroops.frames_for(id, archetype, role)
	if frames == null and role in ["mounted", "mounted_archer"]:
		frames = RecruitMounted.frames_for(id, team, role == "mounted_archer", archetype == &"hero")
	var icon: Texture2D
	if frames != null and frames.has_animation(&"idle") and frames.get_frame_count(&"idle") > 0:
		icon = RecruitArt.portrait_for(frames)
	else:
		# Small original role glyphs, using canonical faction colors.
		var faction: Dictionary = RecruitFaction.faction(spec.get("faction", &""))
		var field: String = str(faction.get("field", "#667780"))
		var charge: String = str(faction.get("charge", "#d9c6a3"))
		var shape: String
		match archetype:
			&"builder": shape = '<path d="M18 49 L42 17 M26 17 H51 V27 H26 Z" fill="none" stroke="%s" stroke-width="7"/>' % charge
			&"ranged": shape = '<path d="M25 10 Q58 32 25 54 M25 10 V54 M16 32 H49" fill="none" stroke="%s" stroke-width="4"/>' % charge
			&"cavalry": shape = '<path d="M14 49 L23 24 L42 11 L48 29 L39 38 L51 49 Z" fill="%s"/>' % charge
			&"hero": shape = '<path d="M12 23 L23 35 L32 12 L41 35 L52 23 L46 49 H18 Z" fill="%s"/>' % charge
			_: shape = '<path d="M13 15 H51 V34 Q48 48 32 55 Q16 48 13 34 Z" fill="%s"/><path d="M32 20 V46" stroke="%s" stroke-width="5"/>' % [charge, field]
		var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><rect x="3" y="3" width="58" height="58" rx="9" fill="%s" stroke="#25272c" stroke-width="3"/>%s</svg>' % [field, shape]
		var img := Image.new()
		if img.load_svg_from_string(svg) == OK:
			icon = ImageTexture.create_from_image(img)
	if icon != null:
		_recruit_icons[key] = icon
	return icon


func _add_recruit_action(id: StringName, building: Node) -> void:
	_add_action(_recruit_caption(id), _train_selected.bind(id), false, &"train", id)
	var button: Button = _command_panel.get_child(_command_panel.get_child_count() - 1)
	button.custom_minimum_size.x = 210
	button.icon = _recruit_icon(id, building.team)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 44)
	button.tooltip_text = _recruit_tooltip(id, building)


static func construction_category_2d(id: StringName) -> StringName:
	match id:
		&"farm", &"wheat_field", &"cattle_pen", &"windmill", &"bakery", &"butcher":
			return &"build"
		&"mine", &"sawmill", &"iron_mine", &"iron_smelter", &"quarry", &"forge":
			return &"build_materials"
		&"granary", &"warehouse", &"house":
			return &"build_civic"
		&"palisade", &"palisade_vertical", &"stone_wall", &"stone_wall_vertical", &"realm_gate", &"tower":
			return &"build_defense"
		_:
			return &"build_military"


static func building_name_2d(id: StringName) -> String:
	var translated := {&"farm": "Fazenda", &"mine": "Mina de ouro", &"barracks": "Quartel", &"archery": "Campo de arqueiros", &"stable": "Estábulo", &"tower": "Torre", &"keep": "Castelo"}
	return String(translated.get(id, FactionDB.building(id).get("display_name", id)))


static func command_category_2d(kind: StringName) -> StringName:
	match kind:
		&"build": return &"build"
		&"train": return &"train"
		&"research", &"tower", &"upgrade": return &"research"
		_: return &"orders"


func _rebuild_command_tabs() -> void:
	for child in _command_tabs.get_children():
		_command_tabs.remove_child(child)
		child.queue_free()
	var categories: Array[StringName] = []
	var labels: Dictionary = {&"build": "Alimentos", &"build_materials": "Materiais", &"build_civic": "Infraestrutura", &"build_defense": "Defesas", &"build_military": "Militar", &"train": "Recrutar", &"research": "Melhorias", &"powers": "Poderes", &"orders": "Ordens"}
	var order: Array = CONSTRUCTION_CATEGORIES_2D.duplicate()
	order.append_array([&"train", &"research", &"powers", &"orders"])
	for category in order:
		for child in _command_panel.get_children():
			if child.get_meta("command_category", &"orders") == category:
				categories.append(category)
				break
	if not categories.has(_active_command_category):
		_active_command_category = categories[0] if not categories.is_empty() else &""
	for category in categories:
		var tab := Button.new()
		tab.text = String(labels[category])
		tab.toggle_mode = true
		tab.button_pressed = category == _active_command_category
		tab.set_meta("command_category", category)
		tab.custom_minimum_size = Vector2(128, 32)
		tab.pressed.connect(_select_command_category.bind(category))
		_command_tabs.add_child(tab)
	_select_command_category(_active_command_category)


func _select_command_category(category: StringName) -> void:
	if category != _active_command_category and is_instance_valid(_command_scroll_2d):
		_command_scroll_2d.scroll_horizontal = 0
	_active_command_category = category
	for tab in _command_tabs.get_children():
		tab.set_pressed_no_signal(tab.get_meta("command_category") == category)
	for child in _command_panel.get_children():
		child.visible = child.get_meta("command_category", &"orders") == category


func _add_action(caption: String, action: Callable, disabled: bool = false, kind: StringName = &"", id: StringName = &"", category: StringName = &"") -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(132, 64)
	button.add_theme_font_size_override("font_size", 17)
	button.set_meta("action_kind", kind)
	button.set_meta("action_id", id)
	button.set_meta("command_category", category if category != &"" else command_category_2d(kind))
	button.disabled = disabled or (kind != &"" and not _action_available(kind, id))
	if action.is_valid():
		button.pressed.connect(action)
	_command_panel.add_child(button)


func _build_icon(id: StringName, team: int) -> Texture2D:
	var key: String = "%d:%s" % [team, id]
	if _build_icons.has(key):
		return _build_icons[key]
	var supplied: Texture2D = RealmArt.wheat_texture(3) if id == &"wheat_field" else RealmArt.building_texture(id)
	if supplied == null:
		supplied = RealmArt.barrier_texture_2d(id)
	if supplied != null:
		_build_icons[key] = supplied
		return supplied
	var role: StringName = BuildArt.role_for(id, FactionDB.base_producer_for(id))
	var icon: Texture2D
	if icon == null:
		var player = GameState.get_player(team)
		var faction: Dictionary = RecruitFaction.faction(player.faction_id) if player != null else {}
		var field: String = str(faction.get("field", "#667780"))
		var charge: String = str(faction.get("charge", "#d9c6a3"))
		var shape: String
		match role:
			&"tower": shape = '<path d="M20 54 V18 H14 V9 H25 V18 H39 V9 H50 V18 H44 V54 Z" fill="%s"/>' % charge
			&"mine": shape = '<path d="M8 53 L16 25 L32 12 L48 22 L56 53 Z" fill="#888b8f"/><path d="M23 53 V36 Q32 21 41 36 V53 Z" fill="#29292b"/><circle cx="16" cy="43" r="5" fill="#e5b74c"/>'
			&"farm": shape = '<path d="M9 53 V27 L32 10 L55 27 V53 Z" fill="%s"/><path d="M15 46 H49 M15 37 H49" stroke="%s" stroke-width="4"/>' % [charge, field]
			&"archery": shape = '<circle cx="32" cy="32" r="22" fill="%s"/><circle cx="32" cy="32" r="13" fill="%s"/><circle cx="32" cy="32" r="5" fill="%s"/>' % [charge, field, charge]
			&"stable": shape = '<path d="M10 54 V25 L32 9 L54 25 V54 Z" fill="%s"/><path d="M18 54 V31 H29 V54 M35 54 V31 H46 V54" stroke="%s" stroke-width="5"/>' % [charge, field]
			_: shape = '<path d="M10 54 V25 L32 9 L54 25 V54 Z" fill="%s"/><path d="M24 54 V33 H40 V54" fill="%s"/>' % [charge, field]
		var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect x="3" y="3" width="58" height="58" rx="8" fill="%s"/>%s</svg>' % [field, shape]
		var img := Image.new()
		if img.load_svg_from_string(svg) == OK:
			icon = ImageTexture.create_from_image(img)
	if icon != null:
		_build_icons[key] = icon
	return icon


func _add_build_action(id: StringName, spec: Dictionary) -> void:
	_add_action("%s\n%s · %.0fs" % [building_name_2d(id), GameState.building_cost_text_2d(id), float(spec.get("build_time", 0.0))], _set_build_mode.bind(id), false, &"build", id, construction_category_2d(id))
	var button: Button = _command_panel.get_child(_command_panel.get_child_count() - 1)
	button.custom_minimum_size.x = 190
	button.icon = _build_icon(id, GameState.human_team)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 44)
	var fp: Vector2 = spec.footprint
	button.tooltip_text = "%s\nVida: %d | Área: %.0f × %.0f\nCusto: %s | Tempo: %.0fs" % [building_name_2d(id), int(spec.get("hp", 0)), fp.x, fp.y, GameState.building_cost_text_2d(id), float(spec.get("build_time", 0.0))]
	if id == &"house":
		button.tooltip_text += "\n+8 vagas para a população"
	elif id == &"granary":
		button.tooltip_text += "\n+120 de capacidade para cada tipo de alimento"
	elif id == &"warehouse":
		button.tooltip_text += "\nRecebe madeira e pedra dos trabalhadores"
	if BuildingBody.REALM_RECIPES.has(id):
		var recipe: Dictionary = BuildingBody.REALM_RECIPES[id]
		button.tooltip_text += "\n%s / %.0fs · 1 trabalhador" % [recipe.label, float(recipe.seconds)]
	button.set_meta("base_build_tooltip", button.tooltip_text)
	_refresh_build_tooltip_2d(button, id)


func _refresh_build_tooltip_2d(button: Button, id: StringName) -> void:
	var reason: String = GameState.building_cost_block_reason_2d(GameState.human_team, id)
	var message: String = String(button.get_meta("base_build_tooltip", ""))
	message += "\n" + ("Materiais disponíveis" if reason.is_empty() else reason)
	if button.tooltip_text != message:
		button.tooltip_text = message


func build_preview_reason_2d(id: StringName, at: Vector2) -> String:
	if not GameState.match_active:
		return "Partida encerrada"
	var spec: Dictionary = FactionDB.building(id)
	if spec.is_empty():
		return "Estrutura indisponível"
	var cost_reason: String = GameState.building_cost_block_reason_2d(GameState.human_team, id)
	if not cost_reason.is_empty():
		return cost_reason
	var reason: String = "Selecione um trabalhador apto"
	for unit in _commandable_units():
		if not unit.can_build_structure(id):
			continue
		reason = placement_block_reason_2d(id, GameState.human_team, at, unit)
		if reason.is_empty():
			return ""
	return reason


func relocation_block_reason_2d(building: Node, at: Vector2) -> String:
	if not is_instance_valid(building) or not building.has_method("relocation_state_reason_2d"):
		return "Selecione uma construção"
	var reason: String = building.relocation_state_reason_2d()
	if not reason.is_empty():
		return reason
	if building.world_position_2d().distance_to(at) < 0.5:
		return "Escolha uma nova posição"
	reason = placement_block_reason_2d(FactionDB.base_producer_for(building.building_id), building.team, at, null, false, building)
	if not reason.is_empty():
		return reason
	var fp: Vector2 = building.get_footprint()
	var area := Rect2(at - fp * 0.5, fp)
	for unit in get_tree().get_nodes_in_group("units"):
		if is_instance_valid(unit) and not unit.dead and area.grow(unit.body_radius_2d()).has_point(unit.world_position_2d()):
			return "Local ocupado por unidades"
	return ""


func _start_relocation_2d() -> void:
	if not _action_available(&"relocate", &""):
		return
	_attack_move_mode = false
	_patrol_mode = false
	_build_mode = &""
	_clear_power_mode()
	_relocating = Selection.building
	queue_redraw()


func _finish_relocation_2d(at: Vector2) -> bool:
	if not is_instance_valid(_relocating) or not Selection.has_building() or Selection.building != _relocating:
		_relocating = null
		return false
	_placement_feedback = relocation_block_reason_2d(_relocating, at)
	if not _placement_feedback.is_empty():
		return false
	var result: Dictionary = CommandBus.submit_native_2d(&"relocate_structure", GameState.human_team, [], _relocating, at)
	if int(result.get("applied", 0)) <= 0:
		return false
	_relocating = null
	_refresh_commands()
	queue_redraw()
	return true


func _request_demolition_2d() -> void:
	if not _action_available(&"demolish", &""):
		return
	_relocating = null
	_demolish_target = Selection.building
	if not is_instance_valid(_demolish_confirm):
		_demolish_confirm = ConfirmationDialog.new()
		_demolish_confirm.title = "Demolir construção"
		_demolish_confirm.ok_button_text = "Demolir"
		add_child(_demolish_confirm)
		_demolish_confirm.confirmed.connect(_confirm_demolition_2d)
	_demolish_confirm.dialog_text = "Destruir %s? Os materiais gastos não serão devolvidos." % building_name_2d(_demolish_target.building_id)
	_demolish_confirm.popup_centered()


func _confirm_demolition_2d() -> void:
	var target: Node = _demolish_target
	_demolish_target = null
	if is_instance_valid(target) and target.team == GameState.human_team:
		CommandBus.submit_native_2d(&"demolish_structure", GameState.human_team, [], target)
	_refresh_commands()


func _set_build_mode(id: StringName) -> void:
	_relocating = null
	_attack_move_mode = false
	_patrol_mode = false
	_clear_power_mode()
	_build_mode = id
	_placement_feedback = ""
	queue_redraw()


func _place_selected_building() -> void:
	var id: StringName = _build_mode
	var at: Vector2 = Coords.to_world(get_global_mouse_position())
	_placement_feedback = build_preview_reason_2d(id, at)
	if not _placement_feedback.is_empty():
		return
	var result: Dictionary = CommandBus.submit_native_2d(&"build_structure", GameState.human_team, _commandable_units(), null, at, {"building_id": String(id)})
	if int(result.get("applied", 0)) > 0:
		_build_mode = &""
	queue_redraw()


func _toggle_selected_gate_2d() -> void:
	if Selection.has_building() and Selection.building.team == GameState.human_team and Selection.building.is_gate_2d():
		var result: Dictionary = CommandBus.submit_native_2d(&"toggle_gate", GameState.human_team, [], Selection.building)
		if not result.get("ok", false):
			_push_match_notice("gate_occupied", "Não é possível fechar: passagem ocupada.", false)
		_refresh_commands()


func _train_selected(id: StringName) -> void:
	if GameState.match_active and Selection.has_building() and Selection.building.team == GameState.human_team:
		CommandBus.submit_native_2d(&"train_unit", GameState.human_team, [], Selection.building, Vector2.ZERO, {"unit_id": String(id)})


func _upgrade_selected(kind: StringName) -> void:
	if GameState.match_active and Selection.has_building() and Selection.building.team == GameState.human_team:
		CommandBus.submit_native_2d(kind, GameState.human_team, [], Selection.building)
		_refresh_commands()


func _research_selected(id: StringName) -> void:
	if GameState.match_active and Selection.has_building() and Selection.building.team == GameState.human_team:
		CommandBus.submit_native_2d(&"research_tech", GameState.human_team, [], Selection.building, Vector2.ZERO, {"tech_id": String(id)})
		_refresh_commands()


func _hold_selected() -> void:
	_attack_move_mode = false
	_patrol_mode = false
	_build_mode = &""
	_clear_power_mode()
	CommandBus.submit_native_2d(&"hold_position", GameState.human_team, _commandable_units())
	queue_redraw()


func _start_patrol() -> void:
	_start_attack_move()
	_patrol_mode = _attack_move_mode
	queue_redraw()


func issue_patrol_order_2d(at: Vector2) -> void:
	if not GameState.match_active or _leaving_match or not contains_world_point_2d(at):
		return
	var units: Array = _commandable_units()
	if units.is_empty():
		return
	var result: Dictionary = CommandBus.submit_native_2d(&"patrol", GameState.human_team, units, null, at, {"formation": String(_formation_mode_2d)})
	if bool(result.get("ok", false)):
		_show_ground_order_2d(units, true)


func _stop_selected() -> void:
	_attack_move_mode = false
	_patrol_mode = false
	queue_redraw()
	CommandBus.submit_native_2d(&"stop", GameState.human_team, _commandable_units())


func _process(delta: float) -> void:
	if _status == null:
		return
	_tick_match_notices(delta)
	_tick_ambient_weather(delta)
	if _power_mode != &"":
		if not is_instance_valid(_power_caster) or _selected_hero() != _power_caster or not _power_caster.can_use_power(_power_mode):
			_clear_power_mode()
		else:
			queue_redraw()
	if _attack_move_mode and (_commandable_units().is_empty() or not GameState.match_active):
		_attack_move_mode = false
		_patrol_mode = false
		queue_redraw()
	if is_instance_valid(_relocating) and (not Selection.has_building() or Selection.building != _relocating or not GameState.match_active):
		_relocating = null
	if _build_mode != &"" or _faction_power_mode != &"" or _attack_move_mode or is_instance_valid(_relocating):
		queue_redraw()
	_hud_refresh_left -= delta
	if _hud_refresh_left > 0.0:
		return
	_hud_refresh_left = 0.15
	_refresh_match_hud()


func _refresh_match_hud() -> void:
	var p = GameState.get_player(GameState.human_team)
	if p == null:
		return
	var army: int = 0
	var workers: int = 0
	var idle: int = 0
	var cargo: int = 0
	var temporary: int = 0
	for actor in p.units:
		if not is_instance_valid(actor) or actor.dead:
			continue
		if actor.has_meta("temporary_summon"):
			temporary += 1
		elif actor.can_build():
			workers += 1
			cargo += actor.harvest_cargo()
			if actor.state == UnitBody.STATE_IDLE and not actor.holding_position:
				idle += 1
		else:
			army += 1
	_refresh_resource_values_2d(p)
	@warning_ignore("integer_division")
	var minutes: int = int(GameState.match_time) / 60
	_status.text = "Pop. %d/%d (+%d)  |  Tropas %d  |  Trabalhadores %d (%d livres)  |  %02d:%02d" % [p.population_used_2d(), p.population_capacity_2d(), p.population_reserved_2d(), army, workers, idle, minutes, int(GameState.match_time) % 60]
	if temporary > 0:
		_status.text += "  |  Invoc. %d" % temporary
	var supply_state: String = "Abastecimento normal"
	var demand: int = p.food_demand_2d()
	if demand == 0:
		supply_state = "Sem tropas"
	elif p.food_shortage_cycles_2d > Player.FOOD_GRACE_CYCLES_2D:
		supply_state = "FOME: tropas perdendo vida"
	elif p.food_shortage_cycles_2d > 0:
		var left: float = float(Player.FOOD_GRACE_CYCLES_2D + 1 - p.food_shortage_cycles_2d) * Player.FOOD_INTERVAL_2D - p.food_cycle_elapsed_2d
		supply_state = "Falta comida · dano em %ds" % maxi(0, ceili(left))
	elif p.edible_stock_2d() < demand:
		supply_state = "Estoque insuficiente"
	_status.text += "\nRações %d · Tropas consomem %d/30s · %s\nEstoque máx. %d por tipo" % [p.edible_stock_2d(), demand, supply_state, p.food_capacity_2d()]
	if not _match_result.is_empty():
		_status.text += "\n" + _match_result
	if is_instance_valid(_idle_button):
		_idle_button.text = "Ociosos: %d" % idle
		_idle_button.disabled = idle == 0 or not GameState.match_active
	_queue_details.text = "Recursos em transporte: %d  ·  Botão direito: dar ordem" % cargo
	if Selection.has_building():
		var b = Selection.building
		_details.text = "%s   |   HP %d/%d" % [building_name_2d(b.building_id), b.hp, b.max_hp]
		if b.is_defense():
			_details.text += "   |   Nível %d" % b.tier
		if b.team == GameState.human_team:
			if b.under_construction:
				var percent: int = roundi(100.0 * (1.0 - b.build_time_left / maxf(0.001, float(b.data.get("build_time", 1.0)))))
				_queue_details.text = "Construção: %d%% — %.1fs" % [clampi(percent, 0, 100), b.build_time_left]
			elif b.upgrading_producer:
				_queue_details.text = "Evolução: %d%% — %.1fs" % [roundi(b.producer_upgrade_progress_ratio() * 100), b.producer_upgrade_left]
			elif b.researching_tech:
				var spec: Dictionary = FactionDB.tech(b.current_tech_research_target())
				_queue_details.text = "Pesquisa: %s — %d%% — %.1fs" % [spec.get("display_name", b.current_tech_research_target()), roundi(b.tech_research_progress_ratio() * 100), b.tech_research_left]
			elif not b.queue.is_empty():
				var item: Dictionary = FactionDB.unit(b.queue[0])
				var duration: float = maxf(0.001, float(item.get("train_time", 1.0)))
				var progress: int = roundi(100.0 * (1.0 - b.current_train_left / duration))
				var next: Array[String] = []
				for i in range(1, b.queue.size()):
					next.append(String(FactionDB.unit(b.queue[i]).get("display_name", b.queue[i])))
				_queue_details.text = "Treinando: %s %d%% (%.1fs) | Fila %d/8%s" % [item.get("display_name", b.queue[0]), clampi(progress, 0, 100), b.current_train_left, b.queue.size(), " | Depois: " + ", ".join(next) if not next.is_empty() else ""]
				if b.current_train_left <= 0.0 and p.kind == GameState.HUMAN and p.population_used_2d() >= p.population_capacity_2d():
					_queue_details.text += " · Aguardando moradia"
			elif b.building_id in [&"wheat_field",&"cattle_pen"]:
				var duration: float = 24.0 if b.building_id == &"wheat_field" else 30.0
				var resource: StringName = &"grain" if b.building_id == &"wheat_field" else &"meat"
				var amount: int = 6 if resource == &"grain" else 4
				var plot_status: String = "Em atividade" if b.agriculture_active else ("Armazenamento cheio" if not p.can_store_food_2d(resource, amount) else "Precisa de fazenda próxima com trabalhador")
				_queue_details.text = "Produção: %d%% · %s" % [floori(b.agriculture_progress*100.0/duration),plot_status]
			elif b.building_id == &"house":
				_queue_details.text = "Moradia: +8 vagas · População %d/%d · Reservadas %d" % [p.population_used_2d(), p.population_capacity_2d(), p.population_reserved_2d()]
			elif b.building_id == &"granary":
				_queue_details.text = "Capacidade por alimento: %d · Grãos %d | Carne %d | Farinha %d | Pães %d | Porções %d" % [p.food_capacity_2d(), p.grain, p.meat, p.flour, p.bread, p.prepared_meat]
			elif b.building_id == &"warehouse":
				_queue_details.text = "Depósito de madeira e pedra · Trabalhadores escolhem a entrega mais próxima"
			elif b.is_gate_2d():
				_queue_details.text = "Portão: %s" % ("Aberto" if b.gate_passable_2d() else ("Abrindo" if b.gate_target_open else ("Fechando" if b.gate_progress > 0.0 else "Fechado")))
				if b.gate_target_open and not b.gate_clear_2d():
					_queue_details.text += " · passagem ocupada"
			elif b.has_realm_recipe_2d():
				var recipe: Dictionary = b.realm_recipe_2d()
				var status: String = "Em atividade" if b.agriculture_active else ("Aguardando trabalhador" if not b.realm_worker_present_2d() else ("Armazenamento cheio" if not b.realm_output_space_2d() else "Falta matéria-prima"))
				if b.building_id == &"quarry":
					var rock: Node2D = b.quarry_source_2d()
					status += " · Reserva próxima: %d" % int(rock.resource_remaining) if is_instance_valid(rock) else " · Sem rochas próximas"
				_queue_details.text = "%s · %d%% · %s" % [recipe.label, floori(b.agriculture_progress * 100.0 / float(recipe.seconds)), status]
			elif b.is_harvest_source():
				_queue_details.text = "Coleta: %.1f ouro/s por trabalhador | Vagas %d/%d" % [b.harvest_gold_per_second(), b.active_harvester_count(), b.harvest_worker_capacity()]
		var active_research: Array[String] = []
		for other in p.buildings:
			if is_instance_valid(other) and other.researching_tech:
				active_research.append(String(other.current_tech_research_target()))
		var signature: String = "%s/%s/%d/%s/%s/%s/%s" % [b.get_instance_id(), b.building_id, b.tier, b.under_construction, b.upgrading_producer, active_research, p.researched_tech_ids()]
		if signature != _command_signature:
			_command_signature = signature
			_refresh_commands()
	else:
		var hero: Node2D = _selected_hero()
		if hero != null:
			_details.text = "%s | Nível %d | XP %d/%s | HP %d/%d" % [hero.data.get("display_name", hero.unit_id), hero.level, hero.xp, str(hero.get_xp_to_next()) if hero.get_xp_to_next() >= 0 else "MAX", hero.hp, hero.max_hp]
			var parts: Array[String] = []
			for id in FactionDB.powers_for_hero(hero.unit_id):
				parts.append("%s:%d:%s" % [id, ceili(hero.get_power_cooldown(id)), hero.can_use_power(id)])
			var signature: String = "%s/%d/%s" % [hero.get_instance_id(), hero.level, parts]
			if signature != _command_signature:
				_command_signature = signature
				_refresh_commands()
		elif not Selection.units.is_empty():
			var total_hp: int = 0
			var max_total: int = 0
			var count: int = 0
			var carried: int = 0
			for actor in Selection.units:
				if is_instance_valid(actor) and not actor.dead:
					count += 1
					total_hp += actor.hp
					max_total += actor.max_hp
					if actor.can_build():
						carried += actor.harvest_cargo()
			_details.text = "%d selecionados | HP %d/%d | Carga %d" % [count, total_hp, max_total, carried]
			if count == 1 and is_instance_valid(Selection.units[0]):
				var unit = Selection.units[0]
				var states: Array[String] = ["Ocioso", "Movendo", "Ataque-mover", "Atacando", "Morto", "Construindo", "Reparando", "Coletando"]
				_details.text = "%s | HP %d/%d | %s | Carga %d" % [unit.data.get("display_name", unit.unit_id), unit.hp, unit.max_hp, ("Mantendo posição" if unit.holding_position else ("Patrulhando" if unit.patrol_active else states[clampi(unit.state, 0, 7)])), carried]
				if unit.can_build() and Selection.units.size() == 1:
					var role: StringName = unit.worker_activity_2d()
					var labels := {&"lenhador": "Lenhador", &"minerador": "Minerador", &"pedreiro": "Pedreiro", &"ferreiro": "Ferreiro", &"agricultor": "Agricultor", &"carregador": "Carregador", &"construtor": "Construtor"}
					if labels.has(role):
						_details.text += " · " + String(labels[role])
					if carried > 0:
						var resource_names := {&"gold": "ouro", &"wood": "madeira", &"stone": "pedra"}
						_details.text += " " + String(resource_names.get(unit.harvest_resource_2d(), ""))
					if unit.tool_equipped_2d:
						_details.text += " · Ferramenta equipada"
		else:
			_details.text = "Selecione uma unidade ou construção"
	if is_instance_valid(_relocating):
		var reason: String = relocation_block_reason_2d(_relocating, Coords.to_world(get_global_mouse_position()))
		_queue_details.text = "MOVER CONSTRUÇÃO: " + ("Clique no destino; direito cancela." if reason.is_empty() else reason + " — direito cancela.")
	elif _attack_move_mode:
		_queue_details.text = "PATRULHA: escolha destino; direito cancela." if _patrol_mode else ("MOVER: escolha destino; direito cancela." if _plain_move_mode else "ATAQUE-MOVER: escolha destino com o esquerdo; direito cancela.")
	elif _build_mode != &"":
		var reason: String = build_preview_reason_2d(_build_mode, Coords.to_world(get_global_mouse_position()))
		_queue_details.text = "CONSTRUÇÃO: " + ("Local disponível — clique para ordenar; direito cancela." if reason.is_empty() else reason + " — direito cancela.")
	elif _power_mode != &"" or _faction_power_mode != &"":
		_queue_details.text = "PODER: escolha o alvo; direito cancela."
	_refresh_selection_strip()
	_refresh_action_availability()
	_refresh_faction_panel()



func _draw() -> void:
	if is_instance_valid(_relocating):
		var mouse_at: Vector2 = get_global_mouse_position()
		var size: Vector2 = Coords.to_pixels(_relocating.get_footprint())
		var rect := Rect2(to_local(mouse_at) - size * 0.5, size)
		var valid: bool = relocation_block_reason_2d(_relocating, Coords.to_world(mouse_at)).is_empty()
		var tint := Color("#90e998") if valid else Color("#f16a66")
		draw_rect(rect, Color(tint, 0.22))
		draw_rect(rect, tint, false, 2.0)
		return
	if _attack_move_mode:
		var at: Vector2 = to_local(get_global_mouse_position())
		draw_arc(at, 18.0, 0.0, TAU, 24, Color("#f08d6f"), 2.0)
		draw_line(at - Vector2(28, 0), at + Vector2(28, 0), Color("#f08d6f"), 2.0)
		draw_line(at - Vector2(0, 28), at + Vector2(0, 28), Color("#f08d6f"), 2.0)
		return
	if _faction_power_mode != &"":
		var radius: float = clampf(float(FactionDB.faction_power(_faction_power_mode).get("radius", 0.0)), 0.6, 30.0) * Coords.PIXELS_PER_UNIT
		var at: Vector2 = to_local(get_global_mouse_position())
		draw_circle(at, radius, Color(0.95, 0.8, 0.3, 0.1))
		draw_arc(at, radius, 0.0, TAU, 64, Color("#f0d18a"), 2.0)
		return
	if _power_mode != &"" and is_instance_valid(_power_caster):
		var radius: float = minf(30.0, _power_caster._power_radius(FactionDB.power(_power_mode))) * Coords.PIXELS_PER_UNIT
		var at: Vector2 = to_local(get_global_mouse_position())
		draw_circle(at, radius, Color(0.5, 0.75, 1.0, 0.08))
		draw_arc(at, radius, 0.0, TAU, 64, Color("#a2dcff"), 2.0)
		return
	if _build_mode == &"" or actors == null:
		return
	var spec: Dictionary = FactionDB.building(_build_mode)
	if spec.is_empty():
		return
	var at: Vector2 = get_global_mouse_position()
	var size: Vector2 = Coords.to_pixels(spec.footprint)
	var valid: bool = build_preview_reason_2d(_build_mode, Coords.to_world(at)).is_empty()
	var tint: Color = Color("#90e998") if valid else Color("#f16a66")
	var rect := Rect2(to_local(at) - size * 0.5, size)
	draw_rect(rect, Color(tint, 0.22))
	var icon: Texture2D = _build_icon(_build_mode, GameState.human_team)
	if icon != null:
		var ratio: float = minf(size.x / maxf(1.0, icon.get_width()), size.y / maxf(1.0, icon.get_height()))
		var preview_size: Vector2 = icon.get_size() * ratio
		draw_texture_rect(icon, Rect2(rect.get_center() - preview_size * 0.5, preview_size), false, Color(tint, 0.60))
	draw_rect(rect, tint, false, 2.0)


func _selected_hero() -> Node2D:
	if Selection.units.size() != 1:
		return null
	var actor = Selection.units[0]
	if is_instance_valid(actor) and actor is Node2D and actor.team == GameState.human_team and not actor.dead and actor.has_method("is_hero") and actor.is_hero():
		return actor
	return null


func _set_power_mode(id: StringName) -> void:
	var hero: Node2D = _selected_hero()
	if hero == null or not hero.can_use_power(id):
		return
	_build_mode = &""
	_attack_move_mode = false
	_patrol_mode = false
	_faction_power_mode = &""
	_power_caster = hero
	_power_mode = id
	queue_redraw()


func _clear_power_mode() -> void:
	_faction_power_mode = &""
	_power_mode = &""
	_power_caster = null
	queue_redraw()


func _cast_selected_power() -> void:
	if is_instance_valid(_power_caster) and _selected_hero() == _power_caster:
		CommandBus.submit_native_2d(&"hero_power", GameState.human_team, [], _power_caster, Coords.to_world(get_global_mouse_position()), {"power_id": String(_power_mode)})
	_clear_power_mode()
	_refresh_commands()


func contains_world_point_2d(at: Vector2) -> bool:
	var size: Array = map_data.get("size", [140, 140])
	var extent := Vector2(float(size[0]), float(size[1]))
	return at.is_finite() and Rect2(-extent * 0.5, extent).has_point(at)


func combat_fx_visible_2d(source: Node, victim: Node) -> bool:
	if not is_instance_valid(source) or not is_instance_valid(victim):
		return false
	if not is_instance_valid(fog):
		return true
	return fog.actor_visible(source) and fog.actor_visible(victim)


func emit_actor_ambient_2d(actor: Node2D, kind: StringName, count: int = 2) -> void:
	if not is_instance_valid(_ambient_fx) or not is_instance_valid(actor):
		return
	if not combat_value_visible_2d(actor) or not animation_on_screen_2d(actor.global_position):
		return
	_ambient_fx.emit_at(to_local(actor.global_position), kind, count)


func _tick_ambient_weather(delta: float) -> void:
	if not is_instance_valid(_ambient_fx) or not is_instance_valid(camera):
		return
	if not GameState.match_active or _ambient_fx.climate not in ["ash", "glacier", "alpine", "desert"]:
		return
	_ambient_weather_left -= delta
	if _ambient_weather_left > 0.0:
		return
	_ambient_weather_left = 0.18
	# Screen-local, public weather only; never sample hidden unit locations.
	var extent: Vector2 = get_viewport_rect().size / camera.zoom
	var center: Vector2 = camera.get_screen_center_position()
	for i in range(3):
		_ambient_weather_index += 1
		var offset := Vector2(fposmod(float(_ambient_weather_index) * 0.6180339, 1.0) - 0.5, fposmod(float(_ambient_weather_index) * 0.4142136, 1.0) - 0.5)
		var at: Vector2 = center + offset * extent
		if contains_world_point_2d(Coords.to_world(at)):
			_ambient_fx.emit_at(to_local(at), &"weather", 1)


func combat_value_visible_2d(actor: Node2D) -> bool:
	return is_instance_valid(actor) and (not is_instance_valid(fog) or fog.actor_visible(actor))


func spawn_combat_value_2d(actor: Node2D, amount: int, healing: bool) -> void:
	if amount <= 0 or not combat_value_visible_2d(actor):
		return
	if not animation_on_screen_2d(actor.global_position):
		return
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var key: String = "%d:%s" % [actor.get_instance_id(), healing]
	if _floating_values.has(key):
		var previous: Dictionary = _floating_values[key]
		if is_instance_valid(previous.label) and Time.get_ticks_msec() - int(previous.created) <= 180:
			previous.amount += amount
			previous.label.text = ("%s%d" % ["+" if healing else "-", int(previous.amount)])
			return
	if _floating_values.size() >= FLOATING_VALUE_LIMIT and not _floating_values.has(key):
		return
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 8
	label.position = to_local(actor.global_position) + Vector2(-12, -42)
	label.text = "%s%d" % ["+" if healing else "-", amount]
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color("#a6ed94") if healing else Color("#ffb0a0"))
	label.add_theme_color_override("font_outline_color", Color("#252028"))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	# Replace any older entry for the same actor and effect, preventing
	# unbounded labels even during rapid damage-over-time ticks.
	if _floating_values.has(key):
		var previous: Dictionary = _floating_values[key]
		if is_instance_valid(previous.label):
			previous.label.queue_free()
	_floating_values[key] = {"label": label, "amount": amount, "created": Time.get_ticks_msec()}
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position", label.position + Vector2(0, -30), 0.65)
	tween.tween_property(label, "modulate:a", 0.0, 0.65)
	tween.chain().tween_callback(func():
		if _floating_values.has(key) and _floating_values[key].label == label:
			_floating_values.erase(key)
		label.queue_free())


static func projectile_kind_2d(id: StringName) -> StringName:
	match id:
		&"pyre_lobber": return &"fire"
		&"axe_caster": return &"axe"
		&"stone_thrower": return &"stone"
		&"bone_slinger": return &"bone"
		&"crank_bowyer": return &"bolt"
	return &"arrow"


func spawn_combat_fx_2d(source: Node2D, victim: Node2D, ranged: bool, tint: Color) -> void:
	# Presentation only: damage already resolves through the simulation.
	if DisplayServer.get_name().to_lower() == "headless" or not combat_fx_visible_2d(source, victim):
		return
	if not animation_on_screen_2d(source.global_position) and not animation_on_screen_2d(victim.global_position):
		return
	var layer: Node2D = get_node_or_null("CombatVisuals") as Node2D
	if layer == null:
		layer = Node2D.new()
		layer.name = "CombatVisuals"
		layer.z_index = 5
		add_child(layer)
	if layer.get_child_count() >= 96:
		return
	var kind: StringName = &"arrow"
	if ranged:
		if "unit_id" in source:
			kind = projectile_kind_2d(StringName(source.get("unit_id")))
		else:
			kind = &"bolt"
		match kind:
			&"fire": tint = Color("#ff9b48")
			&"axe": tint = Color("#b8d0df")
			&"stone": tint = Color("#b7a58e")
			&"bone": tint = Color("#e8d9af")
			&"bolt": tint = Color("#d8bc77")
	var faction: StringName = source.get_faction_id() if source.has_method("get_faction_id") else GameState.faction_for_human()
	var start: Vector2 = to_local(source.global_position) + Vector2(0, -18)
	var end: Vector2 = to_local(victim.global_position) + Vector2(0, -18)
	var root := Node2D.new()
	layer.add_child(root)
	var impact := Node2D.new()
	impact.position = end
	root.add_child(impact)
	var flash := Polygon2D.new()
	var points := PackedVector2Array()
	for i in range(12):
		var angle: float = TAU * float(i) / 12.0
		points.append(Vector2.from_angle(angle) * (11.0 if i % 2 == 0 else 3.5))
	flash.polygon = points
	flash.color = tint.lerp(Color("#fff3d2"),0.72)
	impact.add_child(flash)
	var sparks: Array[Line2D] = []
	for i in range(6):
		var spark := Line2D.new()
		var direction := Vector2.from_angle(float(i)*TAU/6.0 + (end-start).angle())
		spark.points = PackedVector2Array([direction*4.0,direction*10.0])
		spark.width = 2.0
		spark.default_color = tint.lightened(0.35)
		impact.add_child(spark)
		sparks.append(spark)
	impact.scale = Vector2.ONE * 0.65
	var tween := root.create_tween()
	if ranged:
		if animation_on_screen_2d(source.global_position):
			AudioDirector.play_native_event(&"projectile_launch", faction, 0.25)
		impact.hide()
		var shot := Node2D.new()
		shot.position = start
		root.add_child(shot)
		var trail := Line2D.new()
		trail.points = PackedVector2Array([Vector2(-22,0),Vector2.ZERO])
		trail.width = 2.0
		trail.default_color = Color(tint,0.42)
		shot.add_child(trail)
		var core := Line2D.new()
		core.points = PackedVector2Array([Vector2(-12,0),Vector2(3,0)])
		core.width = 3.0
		core.default_color = tint.lightened(0.35)
		shot.add_child(core)
		match kind:
			&"fire", &"stone":
				core.hide()
				var orb := Polygon2D.new()
				var vertices := PackedVector2Array()
				for j in range(10):
					vertices.append(Vector2.from_angle(float(j)*TAU/10.0)* (6.0 if kind == &"fire" else 4.5))
				orb.polygon = vertices
				orb.color = tint
				shot.add_child(orb)
			&"axe":
				core.default_color = Color("#806044")
				var blade := Polygon2D.new()
				blade.polygon = PackedVector2Array([Vector2(-2,-2),Vector2(-5,-8),Vector2(5,-8),Vector2(7,-2)])
				blade.color = tint
				shot.add_child(blade)
			_:
				var head := Polygon2D.new()
				head.polygon = PackedVector2Array([Vector2(7,0),Vector2(0,-3),Vector2(0,3)])
				head.color = tint.lightened(0.35)
				shot.add_child(head)
		var speed: float = 650.0 if kind in [&"fire", &"axe", &"stone"] else 1200.0
		var flight: float = clampf(start.distance_to(end) / speed, 0.08, 0.45)
		var rise: float = minf(38.0,start.distance_to(end)*0.18) if kind in [&"fire", &"axe", &"stone"] else minf(16.0,start.distance_to(end)*0.05)
		tween.tween_method(func(t: float):
			shot.position = start.lerp(end,t) + Vector2(0,-sin(t*PI)*rise)
			var tangent: Vector2 = end-start + Vector2(0,-cos(t*PI)*PI*rise)
			shot.rotation = t * TAU * 2.0 if kind == &"axe" else tangent.angle()
		,0.0,1.0,flight)
		tween.tween_callback(shot.hide)
		tween.tween_callback(impact.show)
		var impact_cue: StringName = &"fire_impact" if kind == &"fire" else (&"heavy_impact" if kind in [&"axe", &"stone"] else &"projectile_impact")
		var impact_world: Vector2 = victim.global_position
		tween.tween_callback(func():
			if animation_on_screen_2d(impact_world) and (not is_instance_valid(fog) or fog.point_visible(Coords.to_world(impact_world))):
				AudioDirector.play_native_event(impact_cue, faction, 0.45))
	else:
		AudioDirector.play_native_event(&"combat_hit", faction, 0.35)
		var slash := Line2D.new()
		slash.width = 4.0
		slash.default_color = tint.lerp(Color("#fff3d2"),0.55)
		var angle: float = (start-end).angle()
		for i in range(11):
			slash.add_point(Vector2.from_angle(angle-1.0+float(i)*0.2)*20.0)
		slash.position = end
		root.add_child(slash)
	tween.tween_property(impact,"scale",Vector2.ONE*1.7,0.20)
	tween.parallel().tween_property(flash,"modulate:a",0.0,0.10)
	tween.parallel().tween_property(root,"modulate:a",0.0,0.20)
	for spark in sparks:
		tween.parallel().tween_property(spark,"scale",Vector2.ONE*1.5,0.20)
	tween.tween_callback(root.queue_free)


func spawn_building_collapse_2d(building: Node2D, source: Sprite2D, footprint: Vector2) -> void:
	# Capture the visual before the building frees its navigation reservation.
	# All descendants are cosmetic and never enter the actor registry.
	if DisplayServer.get_name().to_lower() == "headless" or not combat_value_visible_2d(building):
		return
	if not animation_on_screen_2d(building.global_position):
		return
	var layer := get_node_or_null("CollapseVisuals") as Node2D
	if layer == null:
		layer = Node2D.new()
		layer.name = "CollapseVisuals"
		layer.z_index = 1
		add_child(layer)
	if layer.get_child_count() >= 24:
		return
	var root := Node2D.new()
	layer.add_child(root)
	root.global_position = building.global_position
	AudioDirector.play_native_event(&"keep_destroyed" if building.is_keep() else &"building_destroyed", building.get_faction_id(), 0.85)
	var size_value: Vector2 = footprint * Coords.PIXELS_PER_UNIT
	var span: float = clampf(maxf(size_value.x,size_value.y),24.0,220.0)
	# Reuse the existing faction-colored artwork instead of a generic building.
	if is_instance_valid(source) and source.texture != null:
		var falling := Sprite2D.new()
		falling.texture = source.texture
		falling.material = source.material
		falling.texture_filter = source.texture_filter
		falling.offset = source.offset
		falling.centered = source.centered
		falling.flip_h = source.flip_h
		falling.flip_v = source.flip_v
		root.add_child(falling)
		falling.global_transform = source.global_transform
		falling.modulate = source.modulate
		var fall := falling.create_tween().set_parallel(true)
		fall.tween_property(falling,"scale",falling.scale*Vector2(1.08,0.10),0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_property(falling,"modulate",Color(0.70,0.63,0.54,0.0),0.58)
		fall.chain().tween_callback(falling.queue_free)
	# Ground debris, retained briefly after the collapse, without collisions.
	var debris := Node2D.new()
	root.add_child(debris)
	debris.modulate.a = 0.0
	if building.building_id == &"stone_wall":
		var ruin: AtlasTexture = RealmArt.wall_piece_texture_2d("destruida")
		if ruin != null:
			var rubble_sprite := Sprite2D.new()
			rubble_sprite.texture = ruin
			rubble_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rubble_sprite.centered = false
			rubble_sprite.offset = Vector2(-ruin.region.size.x * 0.5, -ruin.region.size.y)
			rubble_sprite.scale = Vector2.ONE * (size_value.x / ruin.region.size.x)
			rubble_sprite.position.y = size_value.y * 0.5
			debris.add_child(rubble_sprite)
	for i in range(12):
		var piece := Polygon2D.new()
		var angle: float = float(i)*2.39996323
		var radius: float = span*(0.08+0.03*float(i%6))
		var size_piece: float = clampf(span*(0.055+0.012*float(i%3)),3.0,13.0)
		piece.position = Vector2.from_angle(angle)*radius*Vector2(1.0,0.62)
		piece.rotation = angle
		piece.polygon = PackedVector2Array([Vector2(-1,-0.4),Vector2(-0.3,-0.9),Vector2(0.85,-0.5),Vector2(0.7,0.7),Vector2(-0.7,0.6)])
		piece.scale = Vector2.ONE*size_piece
		piece.color = Color("#8c7e6b").lightened(float(i%4)*0.065)
		debris.add_child(piece)
	var life := root.create_tween()
	life.tween_property(debris,"modulate:a",0.90,0.48)
	life.tween_interval(2.0)
	life.tween_property(debris,"modulate:a",0.0,0.55)
	life.tween_callback(root.queue_free)
	if is_instance_valid(_ambient_fx):
		_ambient_fx.emit_at(to_local(building.global_position),&"dust",12)


func spawn_power_fx_2d(at: Vector2, radius: float, tint: Color, kind: String = "") -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	if is_instance_valid(fog) and not fog.point_visible(at):
		return
	if not animation_on_screen_2d(Coords.to_pixels(at)):
		return
	var layer := get_node_or_null("PowerVisuals") as Node2D
	if layer == null:
		layer = Node2D.new()
		layer.name = "PowerVisuals"
		layer.z_index = 5
		add_child(layer)
	if layer.get_child_count() >= 32:
		return
	var root := Node2D.new()
	root.position = Coords.to_pixels(at)
	layer.add_child(root)
	var extent: float = maxf(1.0,minf(radius,30.0))*Coords.PIXELS_PER_UNIT
	var motif: String = "burst"
	match kind:
		"heal", "heal_buff_damage", "repair_burst", "civic_light":
			motif = "heal"
		"ice_aura", "root", "damage_root":
			motif = "spikes"
		"summon_units", "reanimate", "greenheart_call", "mirage":
			motif = "summon"
		"buff_damage", "buff_damage_speed", "overdrive", "move_speed_aura", "self_speed", "calibrate", "rally_train", "first_pack", "global_fire_move":
			motif = "rally"
		"sandstorm", "reveal":
			motif = "swirl"
		"life_drain", "fear", "ash_voice":
			motif = "drain"
	var cue: StringName = &"hero_power"
	match motif:
		"heal": cue = &"power_restore"
		"summon": cue = &"power_summon"
		"spikes", "drain", "swirl": cue = &"power_control"
	AudioDirector.play_native_event(cue, GameState.faction_for_human(), 0.65)
	var ring := Line2D.new()
	ring.width = 3.0
	ring.closed = true
	ring.default_color = tint
	for i in range(64):
		ring.add_point(Vector2.from_angle(TAU*float(i)/64.0)*extent)
	root.add_child(ring)
	var inner := Line2D.new()
	inner.closed = true
	inner.width = 2.0
	inner.default_color = Color(tint.lightened(0.35),0.65)
	var vertices: int = 6 if motif == "summon" else 48
	for i in range(vertices):
		inner.add_point(Vector2.from_angle(TAU*float(i)/float(vertices))*extent*0.68)
	root.add_child(inner)
	for i in range(8):
		var angle: float = TAU*float(i)/8.0
		var mark := Line2D.new()
		mark.width = 3.0
		mark.default_color = tint.lightened(0.4)
		mark.position = Vector2.from_angle(angle)*extent*0.82
		var size_value: float = clampf(extent*0.12,5.0,16.0)
		match motif:
			"heal":
				mark.points = PackedVector2Array([Vector2(-1,0),Vector2(1,0),Vector2.ZERO,Vector2(0,-1),Vector2(0,1)])
			"spikes":
				mark.points = PackedVector2Array([Vector2(-0.6,0.6),Vector2(0,-1.2),Vector2(0.6,0.6)])
				mark.rotation = angle+PI*0.5
			"summon":
				mark.points = PackedVector2Array([Vector2(-0.7,0),Vector2(0,-1),Vector2(0.7,0),Vector2(0,1),Vector2(-0.7,0)])
			"rally":
				mark.points = PackedVector2Array([Vector2(-0.7,0.6),Vector2(0,-0.7),Vector2(0.7,0.6)])
				mark.rotation = angle+PI*0.5
			"swirl":
				mark.points = PackedVector2Array([Vector2(-1,0.4),Vector2(0,-0.4),Vector2(1,0)])
				mark.rotation = angle+PI*0.5
			_:
				mark.points = PackedVector2Array([Vector2(0,-0.8),Vector2(0,0.8)])
				mark.rotation = angle+PI*0.5
		var scaled := PackedVector2Array()
		for point in mark.points:
			scaled.append(point*size_value)
		mark.points = scaled
		root.add_child(mark)
	var tween := root.create_tween().set_parallel(true)
	tween.tween_property(root,"modulate:a",0.0,0.65)
	tween.tween_property(root,"scale",Vector2.ONE*(0.72 if motif == "drain" else 1.12),0.65)
	tween.tween_property(inner,"rotation",PI/3.0 if motif in ["summon","swirl"] else 0.0,0.65)
	tween.chain().tween_callback(root.queue_free)


func can_target_2d(viewer: int, actor: Node) -> bool:
	if not is_instance_valid(actor) or not actor is Node2D or actor.dead:
		return false
	# As in the upstream single-player controller, AI does not use human fog.
	if viewer != GameState.human_team or not is_instance_valid(fog):
		return true
	return fog.actor_visible(actor)


func reveal_area_2d(team: int, at: Vector2, radius: float, duration: float) -> bool:
	if not is_instance_valid(fog):
		return false
	return fog.add_reveal(team, at, radius, duration)


func spawn_temporary_blocker_2d(at: Vector2, radius: float, lifetime: float) -> Node2D:
	if not contains_world_point_2d(at) or lifetime <= 0.0 or radius <= 0.0:
		return null
	var obstacle = BlockerBody.new()
	obstacle.position = Coords.to_pixels(at)
	obstacle.radius = radius
	obstacle.time_left = lifetime
	actors.add_child(obstacle)
	return obstacle


func summon_walking_oaks_2d(team: int, origin: Vector2, lifetime: float) -> int:
	var count: int = 0
	# The original Greenheart's Call animates one temporary oak per tree.
	for tree in get_tree().get_nodes_in_group("trees"):
		if not is_instance_valid(tree) or not tree is Node2D:
			continue
		var oak: Node2D = spawn_temporary_unit_2d(&"walking_oak", team, Coords.to_world(tree.global_position), lifetime)
		if oak != null:
			oak.set_meta("walking_oak_path_blocker", true)
			count += 1
	if count == 0:
		var oak: Node2D = spawn_temporary_unit_2d(&"walking_oak", team, origin + Vector2(2, 0), lifetime)
		if oak != null:
			oak.set_meta("walking_oak_path_blocker", true)
			count = 1
	return count


func can_plant_faction_tree_2d(at: Vector2) -> bool:
	if not contains_world_point_2d(at):
		return false
	if not NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(at)):
		return false
	for actor in get_tree().get_nodes_in_group("units"):
		if is_instance_valid(actor) and actor is Node2D and not actor.dead and actor.world_position_2d().distance_to(at) < 1.2:
			return false
	return true


func spawn_faction_tree_2d(team: int, at: Vector2) -> Node2D:
	if not can_plant_faction_tree_2d(at):
		return null
	var body = PropBody.new()
	body.setup(&"tree", 1.0)
	body.position = Coords.to_pixels(at)
	body.set_meta("team", team)
	body.add_to_group("regrown_trees")
	actors.add_child(body)
	return body


func spawn_faction_batch_2d(team: int, id: StringName, count: int, at: Vector2, lifetime: float) -> int:
	var spawned: int = 0
	for i in range(count):
		var offset := Vector2(float(i % 3) * 1.5, float(i) / 3.0 * 1.5)
		var wanted: Vector2 = at + offset
		var unit: Node2D
		if lifetime > 0.0:
			unit = spawn_temporary_unit_2d(id, team, wanted, lifetime)
		else:
			var found: Variant = _find_summon_position_2d(wanted)
			if found != null:
				unit = spawn_unit_2d(id, team, found)
		if unit != null:
			spawned += 1
	return spawned


func summon_faction_oaks_2d(team: int, origin: Vector2, lifetime: float) -> int:
	var spawned: int = 0
	for tree in get_tree().get_nodes_in_group("trees"):
		if not is_instance_valid(tree) or not tree is Node2D:
			continue
		if tree.has_meta("team") and int(tree.get_meta("team")) != team:
			continue
		spawned += spawn_faction_batch_2d(team, &"walking_oak", 1, Coords.to_world(tree.global_position), lifetime)
		if spawned >= 12:
			break
	if spawned == 0:
		spawned = spawn_faction_batch_2d(team, &"walking_oak", 1, origin, lifetime)
	return spawned


func _build_faction_panel(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -220
	panel.offset_right = -12
	panel.offset_top = 12
	var column := VBoxContainer.new()
	panel.add_child(column)
	_faction_points_label = Label.new()
	column.add_child(_faction_points_label)
	for id in FactionDB.faction_power_ids(GameState.faction_for_human()):
		var power: Dictionary = FactionDB.faction_power(id)
		var button := Button.new()
		button.custom_minimum_size = Vector2(200, 32)
		button.tooltip_text = String(power.get("description", ""))
		button.pressed.connect(_set_faction_mode.bind(id))
		column.add_child(button)
		_faction_buttons[id] = button
	_refresh_faction_panel()


func _refresh_faction_panel() -> void:
	if not is_instance_valid(_faction_points_label):
		return
	var team: int = GameState.human_team
	var track: Dictionary = FactionDB.faction_power_track(GameState.faction_for_human())
	_faction_points_label.text = "Pontos: %d / %d" % [GameState.faction_power_points_for_team(team), int(track.get("cap", 20))]
	for id in _faction_buttons:
		var button: Button = _faction_buttons[id]
		var power: Dictionary = FactionDB.faction_power(id)
		var cooldown: float = GameState.faction_power_cooldown(team, id)
		button.text = "%s [%d]%s" % [power.get("display_name", id), int(power.get("cost", 0)), " %ds" % ceili(cooldown) if cooldown > 0.0 else ""]
		button.disabled = not GameState.can_use_faction_power(team, id)


func _set_faction_mode(id: StringName) -> void:
	if not GameState.can_use_faction_power(GameState.human_team, id):
		return
	_clear_power_mode()
	_attack_move_mode = false
	_patrol_mode = false
	_build_mode = &""
	_faction_power_mode = id
	queue_redraw()


func _build_save_panel(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	_save_panel_2d = panel
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(16, 220)
	var col := VBoxContainer.new()
	panel.add_child(col)
	var toggle := Button.new()
	toggle.text = "Partida / Salvar"
	col.add_child(toggle)
	var row := HBoxContainer.new()
	_save_controls = row
	row.visible = false
	col.add_child(row)
	toggle.pressed.connect(func() -> void: row.visible = not row.visible)
	_save_slot_picker = OptionButton.new()
	row.add_child(_save_slot_picker)
	_refresh_save_slots()
	var save_button := Button.new()
	save_button.text = "Salvar"
	save_button.pressed.connect(_save_current_slot)
	row.add_child(save_button)
	var load_button := Button.new()
	load_button.text = "Carregar"
	load_button.pressed.connect(_load_current_slot)
	row.add_child(load_button)
	var leave := Button.new()
	leave.text = "Menu"
	leave.pressed.connect(_request_exit_to_menu)
	row.add_child(leave)
	_results_button = Button.new()
	_results_button.text = "Resultados"
	_results_button.visible = false
	_results_button.pressed.connect(_open_match_results)
	col.add_child(_results_button)
	_save_feedback = Label.new()
	col.add_child(_save_feedback)


func _refresh_save_slots() -> void:
	var current: int = maxi(0, _save_slot_picker.selected)
	_save_slot_picker.clear()
	for slot in range(1, NativeSave.SLOT_COUNT + 1):
		_save_slot_picker.add_item("Slot %d%s" % [slot, " • salvo" if NativeSave.slot_exists(slot) else " • vazio"], slot)
	_save_slot_picker.select(current)


func _save_current_slot() -> void:
	var result: Dictionary = NativeSave.save_slot(self, _save_slot_picker.get_selected_id())
	_save_feedback.text = "Partida salva" if result.ok else String(result.error)
	_refresh_save_slots()


func _load_current_slot() -> void:
	if _leaving_match:
		return
	var result: Dictionary = NativeSave.read_slot(_save_slot_picker.get_selected_id())
	if not result.ok:
		_save_feedback.text = String(result.error)
		return
	MapSession.pending_native_2d_snapshot = result.snapshot
	_leaving_match = true
	var error: Error = get_tree().reload_current_scene()
	if error != OK:
		_leaving_match = false
		MapSession.pending_native_2d_snapshot = {}
		_save_feedback.text = "Não foi possível recarregar a cena"


func _open_match_results() -> void:
	if not _leaving_match and not GameState.match_active and not _match_result.is_empty():
		_leaving_match = true
		SceneTransition.go("res://scenes/results_screen.tscn")


func _request_exit_to_menu() -> void:
	if _leaving_match:
		return
	if not GameState.match_active:
		_leaving_match = true
		SceneTransition.go("res://scenes/main_menu.tscn")
		return
	if not is_instance_valid(_exit_confirm):
		_exit_confirm = ConfirmationDialog.new()
		_exit_confirm.title = "Sair da partida"
		_exit_confirm.dialog_text = "A partida continuará somente a partir do último salvamento. Voltar ao menu?"
		_exit_confirm.ok_button_text = "Sair"
		add_child(_exit_confirm)
		_exit_confirm.confirmed.connect(func() -> void:
			_leaving_match = true
			SceneTransition.go("res://scenes/main_menu.tscn")
		)
	_exit_confirm.popup_centered()


func _build_minimap_panel(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	panel.name = "NativeMinimapPanel"
	_minimap_panel = panel
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 12
	panel.offset_right = 320
	panel.offset_top = -494
	panel.offset_bottom = -194
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)
	var title := Label.new()
	title.text = String(map_data.get("display_name", "Campo de batalha"))
	title.add_theme_font_size_override("font_size", 19)
	column.add_child(title)
	minimap = MinimapBody.new()
	minimap.name = "NativeMinimap"
	var extent: Array = map_data.get("size", [140, 140])
	var span := Vector2(float(extent[0]), float(extent[1]))
	minimap.setup(self, Rect2(-span * 0.5, span))
	minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(minimap)
	var legend := Label.new()
	legend.text = "Azul: aliados  |  Vermelho: inimigos"
	legend.add_theme_font_size_override("font_size", 14)
	column.add_child(legend)
	var row := HBoxContainer.new()
	column.add_child(row)
	_idle_button = Button.new()
	_idle_button.text = "Ociosos"
	_idle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_idle_button.pressed.connect(select_idle_worker_2d)
	row.add_child(_idle_button)
	var home := Button.new()
	home.text = "Castelo"
	home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home.pressed.connect(_focus_home_keep)
	row.add_child(home)
	var auto_row := HBoxContainer.new()
	column.add_child(auto_row)
	var automatic := CheckButton.new()
	automatic.text = "Automação"
	automatic.button_pressed = false
	automatic.tooltip_text = "Opcional: apenas trabalhadores ociosos. Use Manter posição (H) para excluir um trabalhador. Desligar não interrompe serviços já iniciados."
	automatic.toggled.connect(func(enabled: bool):
		auto_collect_enabled_2d = enabled
		_auto_collect_left = 0.0)
	auto_row.add_child(automatic)
	var mode := OptionButton.new()
	mode.name = "NativeAutoCollectMode"
	mode.fit_to_longest_item = false
	mode.clip_text = true
	mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode.add_theme_font_size_override("font_size", 14)
	mode.add_item("Equilibrada", AUTO_BALANCED_2D)
	mode.add_item("Materiais", AUTO_MATERIALS_2D)
	mode.add_item("Oficinas", AUTO_WORKSHOPS_2D)
	mode.select(auto_collect_mode_2d)
	mode.tooltip_text = "Equilibrada: madeira, pedra, ouro e produção. Materiais: árvores e rochas visíveis. Oficinas: fazendas, ouro e produção. Cargas pendentes são entregues em qualquer modo."
	mode.item_selected.connect(func(index: int):
		auto_collect_mode_2d = mode.get_item_id(index)
		_auto_collect_left = 0.0)
	auto_row.add_child(mode)


func center_camera_2d(at: Vector2) -> void:
	if is_instance_valid(camera) and at.is_finite():
		camera.global_position = Coords.to_pixels(at).clamp(camera.bounds.position, camera.bounds.end)
		camera.force_update_scroll()


func _focus_home_keep() -> void:
	var p = GameState.get_player(GameState.human_team)
	if p == null:
		return
	for actor in p.buildings:
		if is_instance_valid(actor) and not actor.dead and actor.is_keep():
			center_camera_2d(actor.world_position_2d())
			return


func select_idle_worker_2d() -> void:
	if not GameState.match_active or _leaving_match:
		return
	var p = GameState.get_player(GameState.human_team)
	if p == null or p.units.is_empty():
		return
	for offset in range(1, p.units.size() + 1):
		var i: int = posmod(_idle_worker_cursor + offset, p.units.size())
		var actor = p.units[i]
		if is_instance_valid(actor) and not actor.dead and actor.can_build() and not actor.has_meta("temporary_summon") and actor.state == UnitBody.STATE_IDLE and not actor.holding_position:
			_idle_worker_cursor = i
			_attack_move_mode = false
			_patrol_mode = false
			_build_mode = &""
			_clear_power_mode()
			Selection.select_units([actor])
			center_camera_2d(actor.world_position_2d())
			return


func _start_plain_move() -> void:
	_start_attack_move()
	_plain_move_mode = _attack_move_mode


func _start_attack_move() -> void:
	_plain_move_mode = false
	_relocating = null
	if not GameState.match_active or _commandable_units().is_empty():
		return
	_build_mode = &""
	_clear_power_mode()
	_attack_move_mode = true
	_patrol_mode = false
	queue_redraw()


func issue_ground_order_2d(at: Vector2, attack_move: bool = false) -> void:
	if not GameState.match_active or _leaving_match or not contains_world_point_2d(at):
		return
	var units: Array = _commandable_units()
	if not units.is_empty():
		var kind: StringName = &"attack_move" if attack_move else &"move"
		var result: Dictionary = CommandBus.submit_native_2d(kind, GameState.human_team, units, null, at, {"formation": String(_formation_mode_2d)})
		if bool(result.get("ok", false)):
			_show_ground_order_2d(units, attack_move)
	elif not attack_move and Selection.has_building() and Selection.building.team == GameState.human_team:
		CommandBus.submit_native_2d(&"rally", GameState.human_team, [], Selection.building, at)


func _show_ground_order_2d(units: Array, attack_move: bool) -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var previous: Node = get_node_or_null("GroundOrderMarkers")
	if previous != null:
		remove_child(previous)
		previous.queue_free()
	var markers := Node2D.new()
	markers.name = "GroundOrderMarkers"
	markers.z_index = 4
	add_child(markers)
	var tint := Color("#f4b35f") if attack_move else Color("#a1e8a1")
	for unit in units:
		if not is_instance_valid(unit):
			continue
		var ring := Line2D.new()
		ring.closed = true
		ring.width = 2.0
		ring.default_color = tint
		ring.position = Coords.to_pixels(unit.move_target)
		for i in range(16):
			ring.add_point(Vector2.from_angle(TAU * float(i) / 16.0) * 10.0)
		markers.add_child(ring)
	var tween := markers.create_tween()
	tween.tween_property(markers, "modulate:a", 0.0, 0.8)
	tween.tween_callback(markers.queue_free)


func issue_minimap_order_2d(at: Vector2) -> void:
	if is_instance_valid(_relocating):
		_relocating = null
		queue_redraw()
		return
	if _build_mode != &"" or _power_mode != &"" or _faction_power_mode != &"":
		_build_mode = &""
		_clear_power_mode()
		return
	if _patrol_mode:
		issue_patrol_order_2d(at)
	else:
		issue_ground_order_2d(at, _attack_move_mode and not _plain_move_mode)
	_attack_move_mode = false
	_patrol_mode = false
	queue_redraw()


func _equip_selected_tools_2d() -> void:
	CommandBus.submit_native_2d(&"equip_tool", GameState.human_team, _commandable_units())
	_refresh_commands()


func _action_available(kind: StringName, id: StringName) -> bool:
	if not GameState.match_active or _leaving_match:
		return false
	var team: int = GameState.human_team
	if kind == &"equip_tool":
		for unit in _commandable_units():
			if unit.can_equip_tool_2d():
				return true
		return false
	if kind == &"build":
		for actor in Selection.units:
			if is_instance_valid(actor) and not actor.dead and actor.team == team and actor.can_build_structure(id):
				return GameState.building_cost_block_reason_2d(team, id).is_empty()
		return false
	if not Selection.has_building() or Selection.building.team != team:
		return false
	var b = Selection.building
	match kind:
		&"relocate": return b.relocation_state_reason_2d().is_empty()
		&"demolish": return b.can_demolish_2d()
		&"gate": return b.is_gate_2d() and not b.under_construction and (not b.gate_target_open or b.gate_clear_2d())
		&"train": return b.can_enqueue_unit(id)
		&"tower": return b.can_upgrade_tier() and GameState.can_afford(team, b.next_tier_cost())
		&"upgrade": return b.can_upgrade_producer() and GameState.can_afford(team, b.next_producer_upgrade_cost())
		&"research": return b.can_research_tech(id) and GameState.can_afford(team, FactionDB.research_cost(id))
	return false


func _refresh_action_availability() -> void:
	for button in _command_panel.get_children():
		var kind: StringName = button.get_meta("action_kind", &"")
		if kind != &"":
			var available: bool = _action_available(kind, button.get_meta("action_id", &""))
			button.disabled = not available
			if kind == &"train" and Selection.has_building():
				button.tooltip_text = _recruit_tooltip(button.get_meta("action_id", &""), Selection.building)
			elif kind == &"build":
				_refresh_build_tooltip_2d(button, button.get_meta("action_id", &""))


func animation_on_screen_2d(at: Vector2) -> bool:
	# A generous margin avoids stopping large sprites at the screen edge.
	# This only affects animation playback, never fog, physics or combat.
	if not is_instance_valid(camera) or not camera.is_current():
		return true
	var frame: int = Engine.get_physics_frames()
	if _animation_view_frame != frame:
		var size: Vector2 = get_viewport().get_visible_rect().size / camera.zoom
		var center: Vector2 = camera.get_screen_center_position()
		_animation_view_rect = Rect2(center - size * 0.5, size).grow(ANIMATION_VIEW_MARGIN)
		_animation_view_frame = frame
	return _animation_view_rect.has_point(at)


func invalidate_unit_spatial_index() -> void:
	_unit_index_frame = -1


func nearby_buildings_2d(at: Vector2, radius: float, owner_team: int) -> Array:
	# Buildings are static. Their reservations change the nav revision on
	# creation/destruction, so a single shared broadphase serves all units.
	var revision: int = NavSystem.get_revision()
	if _building_index_revision != revision:
		var buildings: Array = get_tree().get_nodes_in_group("buildings")
		building_index.rebuild(buildings)
		_building_index_max_radius = 0.0
		for building in buildings:
			if is_instance_valid(building) and building is Node2D and not building.dead:
				var fp: Vector2 = building.get_footprint()
				_building_index_max_radius = maxf(_building_index_max_radius, fp.length() * 0.5)
		_building_index_revision = revision
	var result: Array = []
	for building in building_index.nearby(at, radius + _building_index_max_radius):
		if building.team != owner_team:
			continue
		if building.combat_distance_2d(at) <= radius:
			result.append(building)
	return result


func nearby_units_2d(at: Vector2, radius: float) -> Array:
	var frame: int = Engine.get_physics_frames()
	if _unit_index_frame != frame:
		unit_index.rebuild(get_tree().get_nodes_in_group("units"))
		_unit_index_frame = frame
	return unit_index.nearby(at, radius)
