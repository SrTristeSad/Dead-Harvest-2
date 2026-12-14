extends StaticBody2D
## Native replacement for the initial map's decorative props.
## Tree/rock clearance is now represented in the same 2D grid as buildings.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const ROOT := "res://assets/tiny_swords_local/Terrain/"
var prop_id: StringName
var size_multiplier: float = 1.0
var _block_radius: float = 0.0
var _owner: String = ""
var _sprite: CanvasItem

func setup(id: StringName, multiplier: float) -> void:
	prop_id = id
	size_multiplier = maxf(multiplier, 0.1)

func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	match prop_id:
		&"tree", &"pine_tree", &"palm_tree", &"dead_tree": _block_radius = 0.65 * size_multiplier
		&"rock": _block_radius = maxf(0.6, 1.2 * 0.55 * size_multiplier)
	if _block_radius > 0.0:
		collision_layer = 1
		var c := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = _block_radius * Coords.PIXELS_PER_UNIT
		c.shape = circle
		add_child(c)
		_owner = "native-prop:%s" % str(get_instance_id())
		NavSystem.reserve_area_2d(_owner, Coords.to_world(global_position), Vector2.ONE * _block_radius * 2.0)
	if prop_id in [&"tree", &"pine_tree", &"palm_tree", &"dead_tree"]:
		add_to_group("trees")
	_make_art()

func _exit_tree() -> void:
	if not _owner.is_empty():
		NavSystem.release_area_2d(_owner)

func _make_art() -> void:
	# Use the first verified sheet of each prop. Alternate variants can be
	# migrated later from the existing terrain catalog.
	var path: String
	var frame_size: Vector2i
	var bottom: int
	var display_height: float
	match prop_id:
		&"tree":
			path = ROOT + "Resources/Wood/Trees/Tree1.png"
			frame_size = Vector2i(192, 256)
			bottom = 241
			display_height = 4.2 * Coords.PIXELS_PER_UNIT * size_multiplier
		&"bush":
			path = ROOT + "Decorations/Bushes/Bushe1.png"
			frame_size = Vector2i(128, 128)
			bottom = 79
			display_height = 1.5 * Coords.PIXELS_PER_UNIT * size_multiplier
		&"rock":
			path = ROOT + "Decorations/Rocks/Rock1.png"
			frame_size = Vector2i(64, 64)
			bottom = 51
			display_height = 1.5 * Coords.PIXELS_PER_UNIT * size_multiplier
		_: return
	if not ResourceLoader.exists(path):
		return
	var sheet: Texture2D = load(path) as Texture2D
	if sheet == null or sheet.get_height() != frame_size.y or sheet.get_width() % frame_size.x != 0:
		return
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 6.0)
	for x in range(0, sheet.get_width(), frame_size.x):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(x, 0, frame_size.x, frame_size.y)
		atlas.filter_clip = true
		frames.add_frame(&"default", atlas)
	var anim := AnimatedSprite2D.new()
	anim.sprite_frames = frames
	anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim.scale = Vector2.ONE * display_height / float(frame_size.y)
	anim.offset.y = float(frame_size.y) * 0.5 - float(bottom)
	add_child(anim)
	anim.play(&"default")
	_sprite = anim

func _draw() -> void:
	if _sprite != null:
		return
	var s: float = Coords.PIXELS_PER_UNIT * size_multiplier
	match prop_id:
		&"tree", &"pine_tree", &"palm_tree", &"dead_tree":
			draw_rect(Rect2(-s * 0.15, -s * 1.2, s * 0.3, s * 1.2), Color("#795742"))
			draw_circle(Vector2(0, -s * 1.4), s * 0.9, Color("#426d43"))
		&"water_pool":
			draw_circle(Vector2.ZERO, s * 2.2, Color("#539cb0"))
		&"bush":
			draw_circle(Vector2(0, -s * 0.2), s * 0.5, Color("#65914c"))
		&"rock":
			draw_circle(Vector2.ZERO, s * 0.6, Color("#8c8983"))
		_:
			draw_circle(Vector2.ZERO, s * 0.5, Color("#9c886a"))
