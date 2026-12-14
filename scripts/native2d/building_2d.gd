extends StaticBody2D
## The original building catalog determines footprint, HP, cost and identity.
## This stage ports physical presence and sprite presentation. Production,
## damage and construction timers will migrate from Building in the next stage.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const Art := preload("res://scripts/visual/tiny_swords_building.gd")
var building_id: StringName
var team: int
var data: Dictionary = {}
var hp: int
var max_hp: int
var dead: bool = false
var under_construction: bool = false
var selected: bool = false
var _sprite: Sprite2D
var _owner: String


func setup(id: StringName, owner_team: int, instant: bool = true) -> void:
	building_id = id
	team = owner_team
	data = FactionDB.building(id).duplicate(true)
	max_hp = int(data.get("hp", 1))
	under_construction = not instant and float(data.get("build_time", 0.0)) > 0.0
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
	_make_sprite()


func _exit_tree() -> void:
	if not _owner.is_empty():
		NavSystem.release_area_2d(_owner)
	var player = GameState.get_player(team)
	if player != null:
		player.remove_building(self)


func world_position_2d() -> Vector2:
	return Coords.to_world(global_position)


func get_building_id() -> StringName:
	return building_id


func get_footprint() -> Vector2:
	return data.get("footprint", Vector2(2, 2))


func is_keep() -> bool:
	return data.get("kind", &"") == FactionDB.KIND_KEEP


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _make_sprite() -> void:
	var role: StringName = Art.role_for(building_id, FactionDB.base_producer_for(building_id))
	var spec: Dictionary = Art.asset_spec(role, team)
	if spec.is_empty():
		return
	var tex: Texture2D = Art.load_art(String(spec.path))
	if tex == null:
		return
	var region: Rect2 = spec.rect
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = region
	atlas.filter_clip = true
	_sprite = Sprite2D.new()
	_sprite.name = "BuildingSprite"
	_sprite.texture = atlas
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * (maxf(get_footprint().x, get_footprint().y) * Coords.PIXELS_PER_UNIT * 1.12 / region.size.x)
	_sprite.offset.y = -region.size.y * 0.5
	_sprite.position.y = get_footprint().y * Coords.PIXELS_PER_UNIT * 0.28
	add_child(_sprite)


func _draw() -> void:
	var size: Vector2 = Coords.to_pixels(get_footprint())
	var rect := Rect2(-size * 0.5, size)
	draw_rect(rect, Color(0.10, 0.10, 0.10, 0.25))
	if _sprite == null:
		var tint: Color = Color("#6587be") if team == GameState.human_team else Color("#af6157")
		draw_rect(rect.grow(-2.0), tint)
		draw_rect(rect.grow(-2.0), Color("#29292b"), false, 3.0)
		draw_rect(Rect2(-size.x * 0.14, -size.y * 0.10, size.x * 0.28, size.y * 0.60), Color("#343335"))
	if selected:
		draw_rect(rect.grow(4.0), Color("#aaff8e"), false, 2.0)
