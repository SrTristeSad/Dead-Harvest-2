extends StaticBody2D
## The original building catalog determines footprint, HP, cost and identity.
## Original construction, training, harvest capacity and base tower attack rules.
## Tower tiers and producer upgrades use the upstream rules; research is
## enabled only when every effect has a native implementation.
const Coords := preload("res://scripts/native2d/world_coords.gd")
var shadow_tint: Color = Color(0.08, 0.13, 0.09, 0.24)
var shadow_direction: Vector2 = Vector2(0.75, 0.38)
const Art := preload("res://scripts/visual/tiny_swords_building.gd")
const RealmArt := preload("res://scripts/visual/realm_art_2d.gd")
const FactionArt := preload("res://scripts/data/faction_catalog.gd")
const FactionPalette := preload("res://scripts/visual/faction_palette_2d.gd")
const NativeTech := preload("res://scripts/native2d/research_support.gd")
# Fixed recipe keys refer only to the owner's resource stocks.
const QUARRY_RADIUS_2D := 8.0
const REALM_RECIPES := {
	&"quarry": {"input": "", "amount": 0, "output": "stone", "yield": 6, "seconds": 12.0, "label": "Extrai até 6 pedras da rocha próxima"},
	&"forge": {"input": "iron", "amount": 2, "secondary_input": "planks", "secondary_amount": 1, "output": "tools", "yield": 2, "seconds": 14.0, "label": "2 ferro + 1 tábua → 2 ferramentas"},
	&"bakery": {"input": "flour", "amount": 2, "output": "bread", "yield": 3, "seconds": 10.0, "label": "2 farinha → 3 pães"},
	&"butcher": {"input": "meat", "amount": 2, "output": "prepared_meat", "yield": 2, "seconds": 12.0, "label": "2 carne crua → 2 porções preparadas"},
	&"sawmill": {"input": "wood", "amount": 4, "output": "planks", "yield": 3, "seconds": 10.0, "label": "4 madeira → 3 tábuas"},
	&"windmill": {"input": "grain", "amount": 3, "output": "flour", "yield": 2, "seconds": 12.0, "label": "3 grãos → 2 farinha"},
	&"iron_mine": {"input": "", "amount": 0, "output": "iron_ore", "yield": 3, "seconds": 16.0, "label": "Extração: 3 minério"},
	&"iron_smelter": {"input": "iron_ore", "amount": 3, "output": "iron", "yield": 2, "seconds": 15.0, "label": "3 minério → 2 ferro"},
}
const TIER_MAX := 3
const TIER_DMG_MULT: Array = [1.0, 1.8, 3.0]
const TIER_RANGE_MULT: Array = [1.0, 1.15, 1.30]
const TIER_HP_MULT: Array = [1.0, 1.5, 2.0]
const TIER_UPGRADE_COST: Array = [0, 200, 400]  # cost to *reach* this tier
var building_id: StringName
var team: int
var data: Dictionary = {}
var hp: int
var max_hp: int
var dead: bool = false
var under_construction: bool = false
var selected: bool = false
var _in_fog: bool = false
var _construction_fx_left: float = 0.0
var _sprite: Sprite2D
const WallLayout := preload("res://scripts/native2d/wall_layout_2d.gd")
var wall_damage_stage_2d: int = -1
var wall_body_piece_2d: String = ""
var wall_junctions_2d: Array[Dictionary] = []
var _wall_junction_layer: Node2D
var agriculture_progress: float = 0.0
var agriculture_active: bool = false
var _agriculture_art_clock: float = 0.0
var _storage_art_left: float = 0.0
# Presentation timer only; the authoritative attack cooldown is unchanged.
var _tower_fire_art_left: float = 0.0
var _owner: String
var gate_progress: float = 0.0
var gate_target_open: bool = false
const GATE_DURATION := 1.0
const SquadScript := preload("res://scripts/core/squad.gd")
signal died(building: Node)
signal build_progress(ratio: float)
signal build_complete
signal queue_changed
var build_time_left: float = 0.0
var queue: Array[StringName] = []
var queue_squad_tags: Array[StringName] = []
var current_train_left: float = 0.0
var has_rally: bool = false
var rally_point: Vector2 = Vector2.ZERO
var tier: int = 1
var upgrading_producer: bool = false
var researching_tech: bool = false
var producer_upgrade_left: float = 0.0
var _producer_upgrade_target: StringName = &""
var tech_research_left: float = 0.0
var _tech_research_target: StringName = &""
var _assigned_harvesters: Array = []
var _tower_cd_left: float = 0.0
var _train_speed_buffs: Array = []


func setup(id: StringName, owner_team: int, instant: bool = true) -> void:
	building_id = id
	team = owner_team
	data = FactionDB.building(id).duplicate(true)
	max_hp = int(data.get("hp", 1))
	under_construction = not instant and float(data.get("build_time", 0.0)) > 0.0
	build_time_left = float(data.get("build_time", 0.0)) if under_construction else 0.0
	@warning_ignore("integer_division")
	hp = maxi(1, max_hp / 10) if under_construction else max_hp


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Coords.to_pixels(get_footprint())
	shape.shape = rectangle
	add_child(shape)
	_owner = "native-building:%s" % str(get_instance_id())
	NavSystem.reserve_area_2d(_owner, world_position_2d(), get_footprint())
	add_to_group("buildings")
	add_to_group("buildings_team_%d" % team)
	if is_keep():
		add_to_group("keeps")
		add_to_group("keep_team_%d" % team)
	var player = GameState.get_player(team)
	if player != null:
		player.add_building(self)
	CommandBus.register_node(self, &"building")
	refresh_effective_max_hp()
	_make_sprite()
	if is_gate_2d():
		_sync_gate_2d()
	if is_stone_wall_2d():
		refresh_wall_damage_2d()
		_request_wall_layout_2d()
	if _sprite != null and under_construction:
		_sprite.modulate = Color(0.6, 0.6, 0.6, 0.75)


func _exit_tree() -> void:
	if not _owner.is_empty():
		NavSystem.release_area_2d(_owner)
	var player = GameState.get_player(team)
	if player != null:
		player.remove_building(self)


func is_stone_wall_2d() -> bool:
	return building_id in [&"stone_wall", &"stone_wall_vertical"]


func wall_footprint_2d() -> Rect2:
	return Rect2(world_position_2d() - get_footprint() * 0.5, get_footprint())


func _request_wall_layout_2d() -> void:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world") if is_inside_tree() else null
	if is_instance_valid(world) and world.has_method("request_wall_layout_2d"):
		world.request_wall_layout_2d()


func refresh_wall_damage_2d() -> void:
	if not is_stone_wall_2d():
		return
	var stage: int = WallLayout.damage_stage(hp, max_hp, under_construction)
	var piece: String = RealmArt.wall_body_piece_2d(building_id, stage, world_position_2d())
	if stage == wall_damage_stage_2d and piece == wall_body_piece_2d:
		return
	wall_damage_stage_2d = stage
	wall_body_piece_2d = piece
	var texture: AtlasTexture = RealmArt.wall_piece_texture_2d(piece)
	if is_instance_valid(_sprite) and texture != null:
		_sprite.texture = texture
		_sprite.offset = Vector2(-texture.region.size.x * 0.5, -texture.region.size.y)
		_sprite.scale = Vector2.ONE * (Coords.to_pixels(get_footprint()).x / texture.region.size.x)
	if is_instance_valid(_sprite):
		_sprite.modulate = Color(0.6, 0.6, 0.6, 0.75) if under_construction else (Color(0.80,0.77,0.70) if building_id == &"stone_wall_vertical" and stage == 1 else (Color(0.62,0.58,0.51) if building_id == &"stone_wall_vertical" and stage >= 2 else Color.WHITE))
	queue_redraw()


func set_wall_junctions_2d(junctions: Array[Dictionary]) -> void:
	if wall_junctions_2d == junctions:
		return
	wall_junctions_2d = junctions.duplicate(true)
	if is_instance_valid(_wall_junction_layer):
		remove_child(_wall_junction_layer)
		_wall_junction_layer.queue_free()
		_wall_junction_layer = null
	if junctions.is_empty() or under_construction or dead:
		return
	_wall_junction_layer = Node2D.new()
	_wall_junction_layer.name = "WallJunctions"
	add_child(_wall_junction_layer)
	for junction in junctions:
		var texture: AtlasTexture = RealmArt.wall_piece_texture_2d(String(junction.piece))
		if texture == null:
			continue
		var tile := Sprite2D.new()
		tile.texture = texture
		tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tile.centered = false
		tile.offset = Vector2(-texture.region.size.x * 0.5, -texture.region.size.y)
		tile.scale = Vector2.ONE * (Coords.PIXELS_PER_UNIT / 44.0)
		tile.position = Coords.to_pixels(Vector2(junction.at) - world_position_2d() + Vector2(0,0.5))
		tile.flip_h = bool(junction.flip)
		if tile.flip_h:
			# Center the flipped cropped texture using a centered origin.
			tile.centered = true
			tile.offset = Vector2(0, -texture.region.size.y * 0.5)
		_wall_junction_layer.add_child(tile)


func world_position_2d() -> Vector2:
	return Coords.to_world(global_position)


func get_building_id() -> StringName:
	return building_id


func get_footprint() -> Vector2:
	return data.get("footprint", Vector2(2, 2))


func blocks_siege_cell_2d(cell: Vector2i) -> bool:
	# Open gates have released their reservation. Other structures and
	# friendly obstacles are not automatically selected for breaching.
	return not dead and data.get("kind", &"") == FactionDB.KIND_BARRIER and NavSystem.grid.is_reserved_by(_owner, cell)


func combat_distance_2d(at: Vector2) -> float:
	# Exact distance to the axis-aligned physical footprint, not its
	# center or an approximation using the longest side.
	var offset: Vector2 = (at - world_position_2d()).abs() - get_footprint() * 0.5
	return Vector2(maxf(0.0, offset.x), maxf(0.0, offset.y)).length()


func combat_approach_candidates_2d(origin: Vector2, attack_range: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var center: Vector2 = world_position_2d()
	var half: Vector2 = get_footprint() * 0.5
	var local: Vector2 = origin - center
	var gap: float = maxf(0.0, attack_range - 0.18)
	# Sample each face, including the attacker's closest projection.
	# Long walls expose more positions on the long face than the end.
	for normal in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var side: Vector2 = Vector2(-normal.y, normal.x)
		var depth: float = half.x if normal.x != 0.0 else half.y
		var width: float = half.y if normal.x != 0.0 else half.x
		var face: Vector2 = center + normal * (depth + gap)
		points.append(face + side * clampf(local.dot(side), -width, width))
		var steps: int = clampi(ceili(width * 2.0), 1, 12)
		for i in range(steps + 1):
			points.append(face + side * lerpf(-width, width, float(i) / float(steps)))
	# Rounded corner positions allow approaches to square buildings and
	# diagonally adjacent wall ends without increasing weapon range.
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			var direction := Vector2(x, y)
			points.append(center + direction * half + direction.normalized() * gap)
	return points


func is_keep() -> bool:
	return data.get("kind", &"") == FactionDB.KIND_KEEP


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _make_sprite() -> void:
	set_process(false)
	if data.get("kind", &"") == FactionDB.KIND_BARRIER:
		_sprite = RealmArt.make_barrier_2d(building_id, Coords.to_pixels(get_footprint()), roundi(gate_progress * 7.0))
		if _sprite != null:
			add_child(_sprite)
		return
	var variant: int = RealmArt.house_variant_2d(world_position_2d()) if building_id == &"house" else 0
	var supplied: Sprite2D = RealmArt.make_building(building_id, Coords.to_pixels(get_footprint()), variant)
	if supplied != null:
		_sprite = supplied
		add_child(_sprite)
		set_process(int(RealmArt.building_spec(building_id).get("frames", 1)) > 1)
		refresh_agriculture_art_2d()
		return
	# An unillustrated structure retains its native procedural drawing.
	# Never silently substitute a third-party sprite in the 2D game.


func refresh_agriculture_art_2d() -> void:
	if building_id == &"wheat_field" and is_instance_valid(_sprite) and _sprite.has_meta("realm_art"):
		var atlas: AtlasTexture = _sprite.texture as AtlasTexture
		var stage: int = clampi(floori(agriculture_progress / 6.0),0,3)
		if atlas != null:
			atlas.region = Rect2(stage*64,0,64,64)
	queue_redraw()


func _tower_art_duration_2d() -> float:
	return float(RealmArt.building_spec(&"tower").get("frames", 1)) / RealmArt.FPS


func _process(delta: float) -> void:
	# Expire the visual shot even while obscured by fog. A revealed tower
	# must not replay a stale attack animation.
	_tower_fire_art_left = maxf(0.0, _tower_fire_art_left - delta)
	if _in_fog or not is_instance_valid(_sprite) or not _sprite.has_meta("realm_art"):
		return
	if building_id == &"tower":
		var firing: bool = not dead and not under_construction and GameState.match_active and _tower_fire_art_left > 0.0
		var elapsed: float = maxf(0.0, _tower_art_duration_2d() - _tower_fire_art_left) if firing else 0.0
		RealmArt.update_frame(_sprite, building_id, elapsed, firing)
		return
	# Living cattle can move independently of the meat production cycle.
	_storage_art_left = maxf(0.0, _storage_art_left - delta)
	var active: bool = not dead and not under_construction and GameState.match_active and (building_id == &"cattle_pen" or agriculture_active or _storage_art_left > 0.0 or (building_id == &"barracks" and not queue.is_empty()))
	if active:
		var frames: int = int(RealmArt.building_spec(building_id).get("frames", 1))
		_agriculture_art_clock = fposmod(_agriculture_art_clock + delta, float(frames) / RealmArt.FPS)
	else:
		_agriculture_art_clock = 0.0
	RealmArt.update_frame(_sprite, building_id, _agriculture_art_clock, active)


static func role_sign_2d(role: StringName) -> String:
	match role:
		&"barracks": return "Quartel"
		&"archery": return "Arqueiros"
		&"farm": return "Fazenda"
		&"wheat_field": return "Trigo"
		&"cattle_pen": return "Curral"
		&"realm_gate": return "Portão"
		&"windmill": return "Moinho"
		&"sawmill": return "Serraria"
		&"bakery": return "Padaria"
		&"butcher": return "Açougue"
		&"granary": return "Celeiro"
		&"warehouse": return "Armazém"
		&"house": return "Moradia"
		&"quarry": return "Pedreira"
		&"forge": return "Forja"
		&"iron_mine": return "Mina de ferro"
		&"iron_smelter": return "Fundição"
		&"stable", &"wind_stables": return "Estábulo"
		&"monastery": return "Mosteiro"
		_: return ""


func visual_profile_2d() -> Dictionary:
	var faction: Dictionary = FactionArt.faction(get_faction_id())
	return {"role": Art.role_for(building_id, FactionDB.base_producer_for(building_id)),
		"field": Color.from_string(str(faction.get("field", "#667780")), Color("#667780")),
		"charge": Color.from_string(str(faction.get("charge", "#d9c6a3")), Color("#d9c6a3")),
		"accent": Color.from_string(str(faction.get("accent", "#e6ddcc")), Color("#e6ddcc"))}


func _draw_fallback_structure(size: Vector2, profile: Dictionary) -> void:
	# Coordinates normalized to the existing footprint; no physics changes.
	var roof: Color = profile.field.lightened(0.22)
	var trim: Color = profile.charge
	var wall: Color = Color("#c4b69a").lerp(profile.field, 0.28)
	var outline := Color("#29292b")
	var role: StringName = profile.role
	if under_construction:
		wall = wall.darkened(0.22)
		roof = roof.darkened(0.22)
	draw_set_transform(Vector2.ZERO, 0.0, size)
	if role in [&"palisade", &"palisade_vertical", &"stone_wall", &"stone_wall_vertical", &"realm_gate"]:
		var wooden: bool = role in [&"palisade", &"palisade_vertical"]
		var tint: Color = Color("#906038") if wooden else Color("#a19e96")
		if role == &"realm_gate":
			for side in [-1.0, 1.0]:
				draw_rect(Rect2(side*0.41-0.09,-0.65,0.18,1.15),tint)
				var span: float = 0.32 * (1.0-gate_progress)
				if span > 0.0:
					draw_rect(Rect2(-0.32 if side < 0 else 0.32-span,-0.40,span,0.85),Color("#795233"))
		else:
			draw_rect(Rect2(-0.5,-0.5,1.0,1.0),tint)
			var vertical: bool = role in [&"palisade_vertical", &"stone_wall_vertical"]
			for i in range(1,5):
				var d: float = -0.5+float(i)*0.2
				draw_line(Vector2(-0.5,d) if vertical else Vector2(d,-0.5),Vector2(0.5,d) if vertical else Vector2(d,0.5),outline,0.025)
			draw_rect(Rect2(-0.5,-0.5,1.0,1.0),outline,false,0.025)
	elif role == &"wheat_field":
		draw_rect(Rect2(-0.48,-0.35,0.96,0.72),Color("#795635"))
		var growth: int = clampi(floori(agriculture_progress / 6.0),0,3)
		for row in range(4):
			for col in range(5):
				var at := Vector2(-0.37+float(col)*0.18,-0.27+float(row)*0.17)
				if growth > 0:
					draw_line(at,at-Vector2(0,0.04*float(growth)),Color("#d7b353") if growth == 3 else Color("#849e43"),0.025)
		draw_rect(Rect2(-0.48,-0.35,0.96,0.72),outline,false,0.025)
	elif role == &"cattle_pen":
		draw_rect(Rect2(-0.48,-0.33,0.96,0.66),Color("#74824c"))
		draw_rect(Rect2(-0.48,-0.33,0.96,0.66),Color("#795334"),false,0.05)
		for x in [-0.22,0.18]:
			draw_rect(Rect2(x-0.09,-0.10,0.22,0.16),Color("#e0c9a7"))
			draw_circle(Vector2(x+0.13,-0.04),0.07,Color("#76503c"))
	elif role in [&"granary", &"warehouse"]:
		var grain_store: bool = role == &"granary"
		draw_rect(Rect2(-0.46,-0.19,0.92,0.59),wall)
		draw_colored_polygon(PackedVector2Array([Vector2(-0.49,-0.20),Vector2(0,-0.54),Vector2(0.49,-0.20)]),roof)
		draw_rect(Rect2(-0.19,-0.04,0.38,0.44),outline)
		for i in range(3):
			var at := Vector2(-0.35+float(i)*0.32,0.43)
			if grain_store:
				draw_circle(at,0.10,Color("#d7bf82"))
				draw_line(at-Vector2(0.06,0.06),at+Vector2(0.06,-0.06),Color("#93744c"),0.018)
			else:
				draw_rect(Rect2(at-Vector2(0.12,0.10),Vector2(0.24,0.20)),Color("#a57b4d"))
				draw_rect(Rect2(at-Vector2(0.12,0.10),Vector2(0.24,0.20)),outline,false,0.018)
				draw_line(at-Vector2(0.10,0.08),at+Vector2(0.10,0.08),Color("#d6ae70"),0.025)
	elif role == &"bakery":
		draw_rect(Rect2(-0.44,-0.16,0.88,0.55),wall)
		draw_colored_polygon(PackedVector2Array([Vector2(-0.49,-0.17),Vector2(0,-0.50),Vector2(0.49,-0.17)]),roof)
		draw_rect(Rect2(0.24,-0.49,0.16,0.40),Color("#857568"))
		draw_rect(Rect2(-0.20,-0.03,0.40,0.35),outline)
		draw_rect(Rect2(-0.14,0.05,0.28,0.21),Color("#e6a150") if agriculture_active else Color("#604638"))
		for i in range(3):
			draw_circle(Vector2(-0.34+float(i)*0.13,0.39),0.065,Color("#deb16d"))
	elif role == &"butcher":
		draw_rect(Rect2(-0.44,-0.18,0.88,0.54),wall)
		draw_colored_polygon(PackedVector2Array([Vector2(-0.49,-0.19),Vector2(0,-0.46),Vector2(0.49,-0.19)]),roof)
		draw_rect(Rect2(-0.36,0.01,0.72,0.13),Color("#d6c3a1"))
		for i in range(3):
			draw_rect(Rect2(-0.33+float(i)*0.24,-0.03,0.19,0.08),Color("#a95045"))
		draw_rect(Rect2(-0.12,0.15,0.24,0.21),outline)
	elif role == &"quarry":
		draw_rect(Rect2(-0.46,-0.25,0.92,0.65),Color("#817f76"))
		draw_colored_polygon(PackedVector2Array([Vector2(-0.45,0.18),Vector2(-0.26,-0.45),Vector2(0.09,-0.32),Vector2(0.42,0.18)]),Color("#aaa9a0"))
		for i in range(3):
			draw_rect(Rect2(-0.39+float(i)*0.27,0.22,0.21,0.15),Color("#c0bcb0"))
	elif role == &"forge":
		draw_rect(Rect2(-0.45,-0.19,0.90,0.60),wall)
		draw_rect(Rect2(-0.48,-0.42,0.96,0.23),roof)
		draw_rect(Rect2(0.19,-0.54,0.18,0.39),Color("#77716a"))
		draw_rect(Rect2(-0.32,-0.02,0.38,0.30),outline)
		draw_rect(Rect2(-0.26,0.03,0.26,0.18),Color("#ed913d") if agriculture_active else Color("#59453b"))
		draw_rect(Rect2(0.10,0.19,0.30,0.10),Color("#969ca0"))
		draw_rect(Rect2(0.19,0.29,0.12,0.13),outline)
	elif role == &"sawmill":
		draw_rect(Rect2(-0.45,-0.30,0.90,0.65),Color("#906b42"))
		draw_rect(Rect2(-0.48,-0.43,0.96,0.20),roof)
		for i in range(3):
			draw_rect(Rect2(-0.39,0.02+float(i)*0.09,0.78,0.06),Color("#d3ab70"))
		draw_circle(Vector2(0.17,-0.10),0.13,Color("#a8b1b3"))
		draw_circle(Vector2(0.17,-0.10),0.035,outline)
	elif role == &"windmill":
		draw_rect(Rect2(-0.25,-0.36,0.50,0.75),wall)
		draw_colored_polygon(PackedVector2Array([Vector2(-0.30,-0.30),Vector2(0,-0.53),Vector2(0.30,-0.30)]),roof)
		for blade in range(4):
			var direction: Vector2 = Vector2.from_angle(float(blade)*PI/2.0+0.45)
			draw_line(Vector2(0,-0.13),Vector2(0,-0.13)+direction*0.43,trim,0.065)
		draw_circle(Vector2(0,-0.13),0.05,outline)
	elif role == &"iron_smelter":
		draw_rect(Rect2(-0.42,-0.23,0.84,0.60),wall)
		draw_rect(Rect2(0.10,-0.55,0.25,0.48),Color("#77706b"))
		draw_rect(Rect2(-0.25,-0.10,0.36,0.37),outline)
		draw_rect(Rect2(-0.20,0.01,0.26,0.21),Color("#ed802d") if agriculture_active else Color("#59453b"))
	elif role in [&"mine", &"iron_mine"]:
		draw_colored_polygon(PackedVector2Array([Vector2(-0.48,0.35), Vector2(-0.35,-0.28), Vector2(-0.10,-0.48), Vector2(0.35,-0.33), Vector2(0.47,0.34)]), Color("#777d80"))
		draw_arc(Vector2(0,0.28), 0.20, PI, TAU, 12, outline, 0.10)
		for i in range(3):
			draw_colored_polygon(PackedVector2Array([Vector2(-0.38+i*0.12,0.28), Vector2(-0.32+i*0.12,0.03), Vector2(-0.25+i*0.12,0.24)]), (Color("#e5b74c") if role == &"mine" else Color("#aab9c2")))
	elif role in [&"keep", &"tower"]:
		var width: float = 0.86 if role == &"keep" else 0.62
		draw_rect(Rect2(-width*0.5,-0.43,width,0.86), wall)
		draw_rect(Rect2(-width*0.5,-0.43,width,0.86), outline, false, 0.025)
		draw_rect(Rect2(-width*0.5,-0.43,width,0.22), roof)
		for i in range(3):
			draw_rect(Rect2(-width*0.5 + float(i)*width/3.0,-0.52,width*0.22,0.20), trim)
		draw_rect(Rect2(-0.12,0.08,0.24,0.35), outline)
		if role == &"keep":
			for side in [-1.0,1.0]:
				draw_rect(Rect2(side*0.35-0.12,-0.20,0.24,0.60), wall.lightened(0.1))
				draw_rect(Rect2(side*0.35-0.14,-0.27,0.28,0.16), roof)
		else:
			draw_rect(Rect2(-0.09,-0.11,0.18,0.14), outline)
	else:
		draw_rect(Rect2(-0.43,-0.12,0.86,0.56), wall)
		draw_rect(Rect2(-0.43,-0.12,0.86,0.56), outline, false, 0.025)
		var peak: float = -0.62 if role == &"monastery" else -0.46
		draw_colored_polygon(PackedVector2Array([Vector2(-0.49,-0.04),Vector2(0,peak),Vector2(0.49,-0.04),Vector2(0,0.17)]), roof)
		draw_colored_polygon(PackedVector2Array([Vector2(0,peak),Vector2(0.49,-0.04),Vector2(0,0.17)]), roof.darkened(0.25))
		draw_rect(Rect2(-0.10,0.14,0.20,0.30), outline)
		match role:
			&"house":
				for x in [-0.32, 0.23]:
					draw_rect(Rect2(x,0.05,0.15,0.17),Color("#e4bf79"))
					draw_line(Vector2(x+0.075,0.05),Vector2(x+0.075,0.22),outline,0.015)
			&"farm":
				for i in range(3):
					draw_rect(Rect2(-0.42+float(i)*0.29,0.31,0.21,0.12), Color("#bda35d"))
			&"archery":
				draw_circle(Vector2(0.28,0.20),0.12,trim)
				draw_circle(Vector2(0.28,0.20),0.065,outline)
			&"stable", &"wind_stables":
				draw_rect(Rect2(-0.33,0.08,0.23,0.35),outline)
				draw_rect(Rect2(0.10,0.08,0.23,0.35),outline)
			&"monastery":
				draw_circle(Vector2(0,-0.12),0.09,trim)
			_:
				draw_line(Vector2(-0.34,0.08),Vector2(-0.19,0.28),trim,0.055)
				draw_line(Vector2(-0.19,0.08),Vector2(-0.34,0.28),trim,0.055)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	var size: Vector2 = Coords.to_pixels(get_footprint())
	var rect := Rect2(-size * 0.5, size)
	var shadow_offset: Vector2 = shadow_direction * minf(size.x, size.y) * (0.35 if is_keep() or is_defense() else 0.22)
	var projected: Rect2 = Rect2(rect.position + shadow_offset, rect.size)
	for spread in [6.0, 3.0]:
		draw_rect(projected.grow(spread), Color(shadow_tint, shadow_tint.a * 0.18))
	draw_rect(projected, shadow_tint)
	draw_rect(rect, Color(0.10, 0.10, 0.10, 0.20))
	var profile: Dictionary = visual_profile_2d()
	if _sprite == null:
		_draw_fallback_structure(size, profile)
		if is_stone_wall_2d() and wall_damage_stage_2d > 0 and not under_construction:
			for crack in range(mini(wall_damage_stage_2d, 2)):
				var x: float = size.x * (-0.20 + 0.4 * float(crack))
				draw_polyline(PackedVector2Array([Vector2(x,-size.y*0.44),Vector2(x+4,-size.y*0.10),Vector2(x-3,size.y*0.12),Vector2(x+2,size.y*0.43)]),Color("#463c35"),2.0)
	# A ground-level faction pennant and ownership stripe remain readable
	# with either procedural or installed sprite art.
	var marker_size := Vector2(clampf(size.x*0.22, 14.0, 32.0), 9.0)
	var marker_at := Vector2(-marker_size.x*0.5, size.y*0.46)
	draw_rect(Rect2(marker_at-Vector2(2,2),marker_size+Vector2(4,4)),Color("#29292b"))
	draw_rect(Rect2(marker_at,marker_size),profile.field)
	draw_rect(Rect2(marker_at,Vector2(marker_size.x*0.28,marker_size.y)),profile.charge)
	var team_color: Color = Color("#4e9de3") if team == GameState.human_team else Color("#da6258")
	draw_line(marker_at+Vector2(0,marker_size.y+2),marker_at+Vector2(marker_size.x,marker_size.y+2),team_color,3.0)
	# The old CC0 edition shares house art across production roles.
	# A compact ground sign communicates the function without a floating
	# label over every building or changing its collision footprint.
	var role_sign: String = role_sign_2d(profile.role)
	if not role_sign.is_empty():
		var font: Font = ThemeDB.fallback_font
		var text_width: float = font.get_string_size(role_sign, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var plate := Rect2(-text_width * 0.5 - 6, marker_at.y + marker_size.y + 6, text_width + 12, 20)
		draw_rect(plate, Color("#30271f"))
		draw_rect(plate, Color(profile.charge, 0.85), false, 1.0)
		draw_string(font, Vector2(-text_width * 0.5, plate.position.y + 15), role_sign, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f7e6c6"))
	if selected:
		draw_rect(rect.grow(4.0), Color("#aaff8e"), false, 2.0)
	if is_defense() or bool(data.get("producer_upgrade", false)):
		var marker: String = ["I", "II", "III"][clampi(tier - 1, 0, 2)] if is_defense() else "★"
		draw_string(ThemeDB.fallback_font, Vector2(-12, -size.y * 0.5 - 23), marker, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#ffdb75"))
	if selected or under_construction or upgrading_producer or researching_tech or hp < max_hp or not queue.is_empty():
		var bar := Rect2(-size.x * 0.4, -size.y * 0.5 - 10, size.x * 0.8, 6)
		var ratio: float = 1.0 - build_time_left / maxf(0.001, float(data.get("build_time", 1.0))) if under_construction else float(hp) / maxf(1.0, float(max_hp))
		if upgrading_producer:
			ratio = producer_upgrade_progress_ratio()
		elif researching_tech:
			ratio = tech_research_progress_ratio()
		draw_rect(bar, Color("#34292b"))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(ratio, 0, 1), bar.size.y)), Color("#e4c16a") if under_construction or upgrading_producer or researching_tech else Color("#7bc96c"))
		if not queue.is_empty() and not under_construction and not upgrading_producer and not researching_tech:
			var duration: float = maxf(0.001, float(FactionDB.unit(queue[0]).get("train_time", 1.0)))
			var progress: float = clampf(1.0 - current_train_left / duration, 0.0, 1.0)
			var train_bar := Rect2(bar.position + Vector2(0, -9), Vector2(bar.size.x, 5))
			draw_rect(train_bar, Color("#34292b"))
			draw_rect(Rect2(train_bar.position, Vector2(train_bar.size.x * progress, train_bar.size.y)), Color("#e4c16a"))


func is_gate_2d() -> bool:
	return building_id == &"realm_gate"


func gate_passable_2d() -> bool:
	return is_gate_2d() and not dead and not under_construction and gate_target_open and gate_progress >= 1.0


func gate_clear_2d() -> bool:
	# Conservative margin protects units crossing or standing by the opening.
	var area := Rect2(world_position_2d() - get_footprint() * 0.5, get_footprint()).grow(0.85)
	for unit in get_tree().get_nodes_in_group("units"):
		if is_instance_valid(unit) and not unit.dead and area.has_point(unit.world_position_2d()):
			return false
	return true


func toggle_gate_2d() -> bool:
	if not is_gate_2d() or dead or under_construction or not GameState.match_active:
		return false
	if gate_target_open and not gate_clear_2d():
		return false
	gate_target_open = not gate_target_open
	_sync_gate_2d()
	return true


func _sync_gate_2d() -> void:
	if not is_gate_2d() or dead:
		return
	var passable: bool = gate_passable_2d()
	collision_layer = 0 if passable else 1
	if passable:
		NavSystem.release_area_2d(_owner)
	else:
		NavSystem.reserve_area_2d(_owner, world_position_2d(), get_footprint())
	if is_instance_valid(_sprite) and _sprite.texture is AtlasTexture:
		var atlas: AtlasTexture = _sprite.texture as AtlasTexture
		var index: int = clampi(floori(gate_progress * 8.0), 0, 7)
		@warning_ignore("integer_division")
		var row: int = index / 4
		atlas.region = Rect2((index % 4) * 192, row * 192, 192, 192)
	queue_redraw()


func tick_gate_2d(delta: float) -> void:
	if not is_gate_2d() or dead or under_construction or delta <= 0.0:
		return
	var next: float = move_toward(gate_progress, 1.0 if gate_target_open else 0.0, delta / GATE_DURATION)
	if not is_equal_approx(next, gate_progress):
		gate_progress = next
		_sync_gate_2d()


func _physics_process(delta: float) -> void:
	if dead or not GameState.match_active:
		return
	_tick_train_speed_buffs(delta)
	if under_construction:
		_construction_tick(delta)
	elif is_gate_2d():
		tick_gate_2d(delta)
	elif upgrading_producer:
		_producer_upgrade_tick(delta)
	elif researching_tech:
		_tech_research_tick(delta)
	elif data.kind == FactionDB.KIND_PRODUCER or data.kind == FactionDB.KIND_KEEP:
		_producer_tick(delta)
	elif data.kind == FactionDB.KIND_DEFENSE:
		_tower_tick(delta)


func _construction_tick(delta: float) -> void:
	build_time_left = maxf(0.0, build_time_left - delta)
	var ratio: float = 1.0 - build_time_left / maxf(0.001, float(data.build_time))
	hp = int(round(lerp(float(max_hp) / 10.0, float(max_hp), ratio)))
	build_progress.emit(ratio)
	_construction_fx_left -= delta
	if _construction_fx_left <= 0.0:
		_construction_fx_left = 0.6
		var world: Node = get_tree().get_first_node_in_group("native_rts_world")
		if is_instance_valid(world):
			world.emit_actor_ambient_2d(self, &"build", 3)
	if build_time_left <= 0.0:
		under_construction = false
		hp = max_hp
		if _sprite != null:
			_sprite.modulate = Color.WHITE
		if is_stone_wall_2d():
			refresh_wall_damage_2d()
			_request_wall_layout_2d()
		build_complete.emit()
		GameState.notify_building_completed(team, building_id)
	queue_redraw()


func _effective_train_speed_mult() -> float:
	var mult: float = 1.0
	for buff in _train_speed_buffs:
		mult *= max(0.01, float(buff.get("value", 1.0)))
	return mult


func _spawn_unit(uid: StringName, squad_tag: StringName = &"") -> void:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null:
		return
	var spawn_offset := Vector2(0, maxf(data.footprint.x, data.footprint.y) * 0.7 + 1.0)
	var unit: Node2D = world.spawn_unit_2d(uid, team, world_position_2d() + spawn_offset, squad_tag)
	if unit == null:
		return
	unit.move_to_2d(rally_point if has_rally else world_position_2d() + spawn_offset * 1.5)
	GameState.notify_unit_trained(team, uid)


func set_rally_2d(at: Vector2) -> void:
	rally_point = at
	has_rally = true


func _tower_target_2d(world: Node) -> Node2D:
	var reach: float = get_effective_range()
	var best: float = reach
	var nearest: Node2D
	var origin: Vector2 = world_position_2d()
	var enemy: int = GameState.enemy_team_of(team)
	var candidates: Array = world.nearby_units_2d(origin, reach) if is_instance_valid(world) else get_tree().get_nodes_in_group("team_%d" % enemy)
	for unit in candidates:
		if not is_instance_valid(unit) or not unit is Node2D or unit.dead or unit.team != enemy:
			continue
		var distance: float = origin.distance_to(unit.world_position_2d())
		# Keep the original strict range boundary and group-order tie
		# behavior, independent of the traversal order of spatial buckets.
		if distance >= reach or distance > best:
			continue
		if is_instance_valid(world) and not world.can_target_2d(team, unit):
			continue
		if distance == best and nearest != null:
			if not is_instance_valid(world) or world.unit_index.order_of(unit) >= world.unit_index.order_of(nearest):
				continue
		best = distance
		nearest = unit
	return nearest


func _tower_tick(delta: float) -> void:
	_tower_cd_left = maxf(0.0, _tower_cd_left - delta)
	if _tower_cd_left > 0.0:
		return
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var nearest: Node2D = _tower_target_2d(world)
	if nearest != null:
		if world != null:
			world.spawn_combat_fx_2d(self, nearest, true, Color("#f2c67e"))
		nearest.apply_damage(get_effective_damage(), self)
		_tower_cd_left = float(data.attack_cooldown)
		if building_id == &"tower":
			_tower_fire_art_left = _tower_art_duration_2d()
			if is_instance_valid(_sprite) and _sprite.has_meta("realm_art"):
				RealmArt.update_frame(_sprite, building_id, 0.0, true)


func can_demolish_2d() -> bool:
	return GameState.match_active and not dead and not is_keep()


func demolish_2d() -> bool:
	if not can_demolish_2d():
		return false
	apply_damage(hp)
	return dead


func relocation_state_reason_2d() -> String:
	if not can_demolish_2d():
		return "Estrutura protegida ou indisponível"
	if under_construction or upgrading_producer or researching_tech or not queue.is_empty() or active_harvester_count() > 0:
		return "Conclua a construção, produção ou trabalho antes de mover"
	if building_id == &"verdant_tree" or not FactionDB.placeable_building_ids().has(FactionDB.base_producer_for(building_id)):
		return "Esta estrutura não pode ser movida"
	if is_gate_2d() and (gate_target_open or gate_progress > 0.0):
		return "Feche o portão antes de mover"
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if not is_instance_valid(world):
		return "Mapa indisponível"
	for actor in get_tree().get_nodes_in_group("units"):
		if not is_instance_valid(actor) or actor.dead:
			continue
		if actor._repair_target == self or actor._build_spawned == self:
			return "Há trabalhadores usando esta estrutura"
		if Rect2(world_position_2d() - get_footprint() * 0.5, get_footprint()).grow(actor.body_radius_2d()).has_point(actor.world_position_2d()):
			return "Há unidades na área da construção"
	return ""


func relocate_2d(at: Vector2) -> bool:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if not is_instance_valid(world) or not world.relocation_block_reason_2d(self, at).is_empty():
		return false
	# Keep the existing entity, health, improvements, rally and owner.
	# Updating the reservation refreshes paths and the building index.
	NavSystem.release_area_2d(_owner)
	global_position = Coords.to_pixels(at)
	NavSystem.reserve_area_2d(_owner, at, get_footprint())
	if is_gate_2d():
		_sync_gate_2d()
	if is_stone_wall_2d():
		refresh_wall_damage_2d()
		_request_wall_layout_2d()
	queue_redraw()
	return true


func apply_damage(amount: int, source: Node = null) -> void:
	if dead or amount <= 0:
		return
	var killer: int = _combat_source_team(source)
	GameState.notify_base_under_attack(team, killer, building_id)
	var old_hp: int = hp
	hp = maxi(0, hp - amount)
	if is_stone_wall_2d():
		refresh_wall_damage_2d()
	var feedback_world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if is_instance_valid(feedback_world):
		feedback_world.spawn_combat_value_2d(self, old_hp - hp, false)
	queue_redraw()
	if hp == 0:
		if is_instance_valid(feedback_world):
			feedback_world.spawn_building_collapse_2d(self, _sprite, get_footprint())
			feedback_world.emit_actor_ambient_2d(self, &"rubble", 18)
		dead = true
		if is_stone_wall_2d():
			_request_wall_layout_2d()
		collision_layer = 0
		NavSystem.release_area_2d(_owner)
		for worker in _assigned_harvesters.duplicate():
			if is_instance_valid(worker):
				worker.stop()
		_assigned_harvesters.clear()
		died.emit(self)
		var player = GameState.get_player(team)
		if player != null:
			player.remove_building(self)
		GameState.record_building_destroyed(team, killer, is_keep())
		if is_keep():
			GameState.end_match(GameState.enemy_team_of(team))
		Selection.prune_invalid()
		queue_free()


func apply_builder_build_speed(multiplier: float) -> void:
	if not under_construction or multiplier <= 0.0:
		return
	var total_time: float = max(0.001, float(data.get("build_time", build_time_left)))
	var remaining_ratio: float = clampf(build_time_left / total_time, 0.0, 1.0)
	data = data.duplicate(true)
	data["build_time"] = max(0.001, total_time / multiplier)
	build_time_left = float(data.get("build_time", total_time)) * remaining_ratio

func get_faction_id() -> StringName:
	var p = GameState.get_player(team)
	if p == null:
		return &""
	return FactionDB.normalize_faction_id(p.faction_id)

func get_archetype() -> StringName:
	return &"building"

func is_economy() -> bool:
	return not data.is_empty() and data.kind == FactionDB.KIND_ECONOMY

func is_producer() -> bool:
	return not data.is_empty() and data.kind == FactionDB.KIND_PRODUCER

func is_harvest_source() -> bool:
	return is_economy() and not under_construction and not dead and (harvest_gold_per_second() > 0.0 or has_realm_recipe_2d())


func accepts_harvest_delivery_2d(resource: StringName) -> bool:
	if dead or under_construction:
		return false
	if is_keep():
		return resource in [&"gold", &"wood", &"stone"]
	return building_id == &"warehouse" and resource in [&"wood", &"stone"]


func note_storage_activity_2d() -> void:
	if not dead and not under_construction and building_id in [&"warehouse", &"granary"]:
		_storage_art_left = 1.65


func has_realm_recipe_2d() -> bool:
	return REALM_RECIPES.has(building_id)


func realm_recipe_2d() -> Dictionary:
	return REALM_RECIPES.get(building_id, {}).duplicate()


static func nearest_quarry_rock_2d(tree: SceneTree, at: Vector2) -> Node2D:
	var nearest: Node2D
	var distance: float = QUARRY_RADIUS_2D * QUARRY_RADIUS_2D
	for rock in tree.get_nodes_in_group("natural_resources_2d"):
		if not is_instance_valid(rock) or not rock.is_harvest_source() or rock.resource_kind_2d() != &"stone":
			continue
		var d: float = at.distance_squared_to(rock.world_position_2d())
		if d <= distance and (nearest == null or d < distance):
			nearest = rock
			distance = d
	return nearest


func quarry_source_2d() -> Node2D:
	return nearest_quarry_rock_2d(get_tree(), world_position_2d()) if is_inside_tree() and building_id == &"quarry" else null


func realm_material_ready_2d() -> bool:
	var recipe: Dictionary = realm_recipe_2d()
	var player = GameState.get_player(team)
	if recipe.is_empty() or player == null:
		return false
	if building_id == &"quarry":
		return is_instance_valid(quarry_source_2d())
	# Recheck at the actual production batch, not only when the AI
	# chooses a job. A house order may appear between strategic decisions.
	if building_id == &"sawmill" and not player.ai_can_process_wood_2d(int(recipe.amount)):
		return false
	if int(recipe.amount) > 0 and int(player.get(String(recipe.input))) < int(recipe.amount):
		return false
	var secondary: int = int(recipe.get("secondary_amount", 0))
	return secondary == 0 or int(player.get(String(recipe.get("secondary_input", "")))) >= secondary


func realm_output_space_2d() -> bool:
	var recipe: Dictionary = realm_recipe_2d()
	var player = GameState.get_player(team)
	return player != null and not recipe.is_empty() and player.can_store_food_2d(StringName(recipe.output), int(recipe["yield"]))


func realm_worker_present_2d() -> bool:
	_prune_harvesters()
	for worker in _assigned_harvesters:
		if worker.has_method("working_at_realm_site_2d") and worker.working_at_realm_site_2d(self):
			return true
	return false


func tick_realm_production_2d(delta: float) -> void:
	if not has_realm_recipe_2d():
		return
	var was_active: bool = agriculture_active
	agriculture_active = false
	var player = GameState.get_player(team)
	if delta > 0.0 and not dead and not under_construction and player != null and realm_worker_present_2d() and realm_material_ready_2d() and realm_output_space_2d():
		var recipe: Dictionary = REALM_RECIPES[building_id]
		var cycle: float = float(recipe.seconds)
		var remaining: float = delta
		agriculture_active = true
		while remaining > 0.0 and realm_material_ready_2d() and realm_output_space_2d():
			var step: float = minf(remaining, cycle - agriculture_progress)
			agriculture_progress += step
			remaining -= step
			if agriculture_progress < cycle - 0.00001:
				break
			agriculture_progress = 0.0
			if int(recipe.amount) > 0:
				player.set(String(recipe.input), int(player.get(String(recipe.input))) - int(recipe.amount))
			var secondary: int = int(recipe.get("secondary_amount", 0))
			if secondary > 0:
				var key: String = String(recipe.secondary_input)
				player.set(key, int(player.get(key)) - secondary)
			var produced: int = int(recipe["yield"])
			if building_id == &"quarry":
				var rock: Node2D = quarry_source_2d()
				produced = rock.extract_quarry_stone_2d(self, produced) if is_instance_valid(rock) else 0
			player.set(String(recipe.output), int(player.get(String(recipe.output))) + produced)
			if StringName(recipe.output) in player.FOOD_RESOURCES_2D:
				player.note_food_storage_2d(world_position_2d())
		# No extra work time is banked while input or storage is unavailable.
		agriculture_active = realm_material_ready_2d() and realm_output_space_2d()
	if was_active != agriculture_active:
		queue_redraw()

func harvest_gold_per_second() -> float:
	return float(data.get("gold_per_sec", 0.0))

func harvest_worker_capacity() -> int:
	return max(0, int(data.get("harvest_capacity", 0)))

func can_accept_harvester(worker: Node) -> bool:
	if worker == null or not is_instance_valid(worker):
		return false
	if not is_harvest_source():
		return false
	if "team" in worker and int(worker.get("team")) != team:
		return false
	_prune_harvesters()
	if _assigned_harvesters.has(worker):
		return true
	return _assigned_harvesters.size() < harvest_worker_capacity()

func assign_harvester(worker: Node) -> bool:
	if not can_accept_harvester(worker):
		return false
	if not _assigned_harvesters.has(worker):
		_assigned_harvesters.append(worker)
	return true

func active_harvester_count() -> int:
	_prune_harvesters()
	return _assigned_harvesters.size()


func unassign_harvester(worker: Node) -> void:
	_assigned_harvesters.erase(worker)

func _prune_harvesters() -> void:
	for i in range(_assigned_harvesters.size() - 1, -1, -1):
		var worker = _assigned_harvesters[i]
		if not is_instance_valid(worker):
			_assigned_harvesters.remove_at(i)
			continue
		if "state" in worker and bool(worker.get("dead")):
			_assigned_harvesters.remove_at(i)

func training_block_reason(uid: StringName) -> String:
	uid = FactionDB.normalize_unit_id(uid)
	if dead:
		return "Construção destruída"
	if under_construction:
		return "Construção em andamento"
	if upgrading_producer or researching_tech:
		return "Produção temporariamente ocupada"
	if data.kind != FactionDB.KIND_PRODUCER and data.kind != FactionDB.KIND_KEEP:
		return "Não é um produtor"
	var udata: Dictionary = FactionDB.unit(uid)
	if udata.is_empty():
		return "Unidade desconhecida"
	var p = GameState.get_player(team)
	if p == null:
		return "Jogador indisponível"
	var options: Array[StringName] = FactionDB.producer_units(p.faction_id, building_id)
	if not options.has(uid):
		return "Unidade indisponível neste produtor"
	if not FactionDB.unit_unlocked(team, uid):
		return "Requisitos ainda não atendidos"
	if udata.archetype == FactionDB.ARCH_HERO and GameState.native_hero_owned_or_pending(team, uid):
		return "Herói já vivo, na fila ou aguardando retorno"
	var batch_count: int = FactionDB.unit_train_batch_count(uid)
	var train_cost: int = FactionDB.unit_train_cost(uid)
	if queue.size() + batch_count > 8:
		return "Fila sem espaço para %d unidade(s)" % batch_count
	if not p.has_population_space_2d(batch_count):
		return "Moradias insuficientes (%d/%d incluindo fila)" % [p.population_used_2d() + p.population_reserved_2d(), p.population_capacity_2d()]
	if not GameState.can_afford(team, train_cost):
		return "Ouro insuficiente (faltam %d)" % maxi(0, train_cost - p.gold)
	return ""


func can_enqueue_unit(uid: StringName) -> bool:
	return training_block_reason(uid).is_empty()


func enqueue_unit(uid: StringName) -> bool:
	uid = FactionDB.normalize_unit_id(uid)
	if not can_enqueue_unit(uid):
		return false
	var udata: Dictionary = FactionDB.unit(uid)
	var batch_count: int = FactionDB.unit_train_batch_count(uid)
	if not GameState.spend(team, FactionDB.unit_train_cost(uid)):
		return false
	var was_empty: bool = queue.is_empty()
	var squad_tag: StringName = SquadScript.next_training_tag(team) if batch_count > 1 else &""
	for _i in range(batch_count):
		queue.append(uid)
		queue_squad_tags.append(squad_tag)
	if was_empty:
		current_train_left = udata.train_time
	queue_redraw()
	queue_changed.emit()
	return true

func _producer_tick(delta: float) -> void:
	if queue.is_empty():
		return
	current_train_left = max(0.0, current_train_left - delta * _effective_train_speed_mult())
	queue_redraw()
	if current_train_left <= 0.0:
		var owner = GameState.get_player(team)
		# Existing paid queues are preserved if homes are lost during training.
		if owner != null and owner.population_used_2d() >= owner.population_capacity_2d():
			return
		var uid: StringName = queue.pop_front()
		var squad_tag: StringName = queue_squad_tags.pop_front() if not queue_squad_tags.is_empty() else &""
		_spawn_unit(uid, squad_tag)
		queue_changed.emit()
		if not queue.is_empty():
			var next_data := FactionDB.unit(queue[0])
			current_train_left = next_data.train_time if not next_data.is_empty() else 1.0

func heal(amount: int) -> void:
	if dead or under_construction or amount <= 0:
		return
	var old_hp: int = hp
	hp = min(max_hp, hp + amount)
	if is_stone_wall_2d():
		refresh_wall_damage_2d()
	var feedback_world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if is_instance_valid(feedback_world):
		feedback_world.spawn_combat_value_2d(self, hp - old_hp, true)
	queue_redraw()

func _combat_source_team(source: Object) -> int:
	if source != null and is_instance_valid(source) and "team" in source:
		return int(source.get("team"))
	return GameState.TEAM_NEUTRAL


func is_defense() -> bool:
	return not data.is_empty() and data.kind == FactionDB.KIND_DEFENSE


func get_effective_damage() -> int:
	return int(round(float(data.damage) * float(TIER_DMG_MULT[tier - 1])))


func get_effective_range() -> float:
	return float(data.attack_range) * float(TIER_RANGE_MULT[tier - 1])


func get_effective_max_hp() -> int:
	var mult: float = float(TIER_HP_MULT[tier - 1])
	if _has_pirust_council_seal_bonus():
		mult *= 1.5
	return int(round(float(data.hp) * mult))


func refresh_effective_max_hp() -> void:
	var prev_max: int = max_hp
	max_hp = get_effective_max_hp()
	if prev_max > 0 and prev_max != max_hp:
		hp = int(round(float(hp) * float(max_hp) / float(prev_max)))
	hp = clampi(hp, 1, max_hp)


func can_upgrade_tier() -> bool:
	return is_defense() and not under_construction and not dead and tier < TIER_MAX


func next_tier_cost() -> int:
	if tier >= TIER_MAX:
		return -1
	return int(TIER_UPGRADE_COST[tier])  # cost for tier+1 (index = (tier+1) - 1 = tier)


func upgrade_tier() -> bool:
	if not can_upgrade_tier():
		return false
	var cost: int = next_tier_cost()
	if not GameState.can_afford(team, cost):
		return false
	if not GameState.spend(team, cost):
		return false
	var prev_max: int = max_hp
	tier += 1
	max_hp = get_effective_max_hp()
	# Scale current HP up by the same ratio so we don't punish upgrades.
	if prev_max > 0:
		hp = int(round(float(hp) * float(max_hp) / float(prev_max)))
	hp = min(max_hp, hp)
	queue_redraw()
	GameState.notify_building_upgrade_completed(team, building_id)
	return true


func can_upgrade_producer() -> bool:
	if not is_producer() or under_construction or dead or upgrading_producer or researching_tech:
		return false
	var faction_id: StringName = get_faction_id()
	if faction_id == &"":
		return false
	return FactionDB.producer_upgrade_for_faction(faction_id, building_id) != &""


func next_producer_upgrade_target() -> StringName:
	if not is_producer():
		return &""
	return FactionDB.producer_upgrade_for_faction(get_faction_id(), building_id)


func next_producer_upgrade_cost() -> int:
	if not can_upgrade_producer():
		return -1
	return FactionDB.producer_upgrade_cost_for_faction(get_faction_id(), building_id)


func next_producer_upgrade_time() -> float:
	if not can_upgrade_producer():
		return -1.0
	return FactionDB.producer_upgrade_time_for_faction(get_faction_id(), building_id)


func current_producer_upgrade_target() -> StringName:
	return _producer_upgrade_target


func producer_upgrade_progress_ratio() -> float:
	if not upgrading_producer:
		return 0.0
	var duration: float = FactionDB.producer_upgrade_time_for_faction(get_faction_id(), FactionDB.base_producer_for(_producer_upgrade_target))
	if duration <= 0.0:
		return 1.0
	return clampf(1.0 - (producer_upgrade_left / duration), 0.0, 1.0)


func upgrade_producer() -> bool:
	if not can_upgrade_producer():
		return false
	var target_id: StringName = next_producer_upgrade_target()
	var cost: int = next_producer_upgrade_cost()
	var duration: float = next_producer_upgrade_time()
	if target_id == &"" or cost < 0 or duration < 0.0:
		return false
	if not GameState.can_afford(team, cost):
		return false
	if not GameState.spend(team, cost):
		return false
	_producer_upgrade_target = target_id
	producer_upgrade_left = duration
	upgrading_producer = true
	_refresh_work_look()
	queue_changed.emit()
	return true


func tech_research_options() -> Array[StringName]:
	if not is_producer():
		return [] as Array[StringName]
	return FactionDB.tech_ids_for_building(get_faction_id(), building_id)


func can_research_tech(tech_id: StringName) -> bool:
	if not is_producer() or under_construction or dead or upgrading_producer or researching_tech:
		return false
	if not NativeTech.supported(tech_id) or not FactionDB.can_research_tech(team, tech_id):
		return false
	var player = GameState.get_player(team)
	if player == null:
		return false
	for building in player.buildings:
		if is_instance_valid(building) and building != self and not building.dead and building.researching_tech and building.current_tech_research_target() == tech_id:
			return false
	var tech_data: Dictionary = FactionDB.tech(tech_id)
	if tech_data.is_empty():
		return false
	var required_building: StringName = tech_data.get("building", &"")
	return FactionDB.building_satisfies_requirement(building_id, required_building)


func start_research_tech(tech_id: StringName) -> bool:
	if not can_research_tech(tech_id):
		return false
	var cost: int = FactionDB.research_cost(tech_id)
	var duration: float = FactionDB.research_time(tech_id)
	if cost < 0 or duration < 0.0:
		return false
	if not GameState.can_afford(team, cost):
		return false
	if not GameState.spend(team, cost):
		return false
	_tech_research_target = tech_id
	tech_research_left = duration
	researching_tech = true
	_refresh_work_look()
	queue_changed.emit()
	return true


func current_tech_research_target() -> StringName:
	return _tech_research_target


func tech_research_progress_ratio() -> float:
	if not researching_tech:
		return 0.0
	var duration: float = FactionDB.research_time(_tech_research_target)
	if duration <= 0.0:
		return 1.0
	return clampf(1.0 - (tech_research_left / duration), 0.0, 1.0)


func _tech_research_tick(delta: float) -> void:
	if not researching_tech:
		return
	tech_research_left = max(0.0, tech_research_left - delta)
	var duration: float = FactionDB.research_time(_tech_research_target)
	var ratio: float = 1.0
	if duration > 0.0:
		ratio = 1.0 - (tech_research_left / duration)
	build_progress.emit(ratio)
	queue_redraw()
	if tech_research_left <= 0.0:
		_finish_tech_research()


func _finish_tech_research() -> void:
	var completed_id: StringName = _tech_research_target
	researching_tech = false
	tech_research_left = 0.0
	_tech_research_target = &""
	_refresh_work_look()
	if completed_id == &"":
		queue_changed.emit()
		return
	var p = GameState.get_player(team)
	if p != null and p.has_method("add_researched_tech"):
		p.add_researched_tech(completed_id)
		for u in p.units:
			if is_instance_valid(u) and u.has_method("apply_researched_tech"):
				u.apply_researched_tech(completed_id)
	queue_changed.emit()
	queue_redraw()


func _producer_upgrade_tick(delta: float) -> void:
	if not upgrading_producer:
		return
	producer_upgrade_left = max(0.0, producer_upgrade_left - delta)
	var duration: float = FactionDB.producer_upgrade_time_for_faction(get_faction_id(), FactionDB.base_producer_for(_producer_upgrade_target))
	var ratio: float = 1.0
	if duration > 0.0:
		ratio = 1.0 - (producer_upgrade_left / duration)
	build_progress.emit(ratio)
	queue_redraw()
	if producer_upgrade_left <= 0.0:
		_finish_producer_upgrade()


func _finish_producer_upgrade() -> void:
	if _producer_upgrade_target == &"":
		upgrading_producer = false
		producer_upgrade_left = 0.0
		return
	var upgraded_data: Dictionary = FactionDB.building(_producer_upgrade_target)
	if upgraded_data.is_empty():
		upgrading_producer = false
		producer_upgrade_left = 0.0
		_producer_upgrade_target = &""
		_refresh_work_look()
		return
	var prev_max: int = max_hp
	building_id = _producer_upgrade_target
	data = upgraded_data.duplicate(true)
	max_hp = get_effective_max_hp()
	if prev_max > 0:
		hp = int(round(float(hp) * float(max_hp) / float(prev_max)))
	hp = clampi(hp, 1, max_hp)
	upgrading_producer = false
	producer_upgrade_left = 0.0
	_producer_upgrade_target = &""
	if is_instance_valid(_sprite):
		remove_child(_sprite)
		_sprite.queue_free()
		_sprite = null
	_make_sprite()
	_refresh_work_look()
	queue_changed.emit()
	GameState.notify_building_upgrade_completed(team, building_id)
	queue_redraw()


func _refresh_work_look() -> void:
	if is_instance_valid(_sprite):
		_sprite.modulate = Color(0.75, 0.75, 0.65, 0.85) if upgrading_producer or researching_tech else Color.WHITE
	queue_redraw()

func add_train_speed_buff(value: float, duration: float) -> void:
	if value <= 0.0 or duration <= 0.0:
		return
	_train_speed_buffs.append({"value": value, "time_left": duration})

func _tick_train_speed_buffs(delta: float) -> void:
	if _train_speed_buffs.is_empty():
		return
	var still_active: Array = []
	for buff in _train_speed_buffs:
		buff.time_left -= delta
		if buff.time_left > 0.0:
			still_active.append(buff)
	_train_speed_buffs = still_active



func set_fog_visible(value: bool) -> void:
	_in_fog = not value
	# Hidden buildings keep their static collision/navigation reservation.
	visible = value and not dead

func _has_pirust_council_seal_bonus() -> bool:
	if get_faction_id() != &"pirust":
		return false
	var p = GameState.get_player(team)
	if p == null:
		return false
	for u in p.units:
		if not is_instance_valid(u):
			continue
		if not ("unit_id" in u) or u.get("unit_id") != &"the_brass_judge":
			continue
		if "state" in u and int(u.get("state")) == Unit.STATE_DEAD:
			continue
		return true
	return false

