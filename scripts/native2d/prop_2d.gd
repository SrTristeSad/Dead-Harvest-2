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
		&"water_pool", &"lava_pool":
			var lava: bool = prop_id == &"lava_pool"
			var outline := Color("#503c36") if lava else Color("#526457")
			var deep := Color("#b84425") if lava else Color("#347d99")
			var light := Color("#ffb34a") if lava else Color("#86c9cf")
			var points := PackedVector2Array()
			for i in range(24):
				var angle: float = TAU * float(i) / 24.0
				var radius: float = 2.2 * s * (1.0 + 0.08 * sin(angle * 5.0))
				points.append(Vector2(cos(angle), sin(angle) * 0.78) * radius)
			draw_colored_polygon(points, outline)
			var inner := PackedVector2Array()
			for p in points:
				inner.append(p * 0.88)
			draw_colored_polygon(inner, deep)
			for i in range(5):
				var y: float = (float(i) - 2.0) * s * 0.48
				var x: float = sin(float(i) * 2.4) * s * 0.5
				draw_line(Vector2(x - s * 0.45, y), Vector2(x + s * 0.45, y), light, maxf(1.0, s * 0.07))
		&"pine_tree":
			draw_rect(Rect2(-s * 0.14, -s, s * 0.28, s), Color("#795742"))
			for i in range(3):
				var y: float = -s * (0.7 + float(i) * 0.62)
				var w: float = s * (0.95 - float(i) * 0.16)
				draw_colored_polygon(PackedVector2Array([Vector2(-w,y), Vector2(0,y-s*1.35), Vector2(w,y)]), Color("#345a50").lightened(float(i)*0.09))
		&"palm_tree":
			draw_line(Vector2.ZERO, Vector2(s*0.25,-s*2.3), Color("#94704b"), s*0.24)
			for i in range(7):
				var angle: float = PI + float(i)*PI/6.0
				var top := Vector2(s*0.25,-s*2.3)
				var tip: Vector2 = top + Vector2(cos(angle),sin(angle)*0.55+0.28)*s*1.25
				draw_colored_polygon(PackedVector2Array([top, (top+tip)*0.5+Vector2(0,-s*0.23),tip,(top+tip)*0.5+Vector2(0,s*0.18)]), Color("#56834b").lightened(float(i%3)*0.09))
		&"dead_tree":
			draw_line(Vector2.ZERO,Vector2(s*0.12,-s*2.2),Color("#665044"),s*0.28)
			for i in range(4):
				var side: float = -1.0 if i%2 == 0 else 1.0
				var root := Vector2(s*0.07,-s*(0.7+float(i)*0.36))
				draw_line(root,root+Vector2(side*s*0.65,-s*0.6),Color("#806957"),s*0.13)
		&"cactus":
			draw_line(Vector2.ZERO,Vector2(0,-s*1.6),Color("#507e50"),s*0.38)
			for side in [-1.0,1.0]:
				draw_polyline(PackedVector2Array([Vector2(0,-s*0.65),Vector2(side*s*0.45,-s*0.65),Vector2(side*s*0.45,-s*1.1)]),Color("#659653"),s*0.24)
		&"snow_patch", &"ground_patch", &"dune":
			var color := Color("#d6e3e6") if prop_id == &"snow_patch" else (Color("#c4a36a") if prop_id == &"dune" else Color(0.32,0.27,0.19,0.28))
			draw_colored_polygon(PackedVector2Array([Vector2(-s,0),Vector2(-s*0.45,-s*0.45),Vector2(s*0.55,-s*0.36),Vector2(s,0),Vector2(s*0.3,s*0.35),Vector2(-s*0.6,s*0.28)]),color)
		&"ruins_column", &"totem_post", &"brass_pipe":
			var color := Color("#a38c68") if prop_id == &"brass_pipe" else Color("#8c8170")
			draw_rect(Rect2(-s*0.35,-s*1.5,s*0.7,s*1.5),color)
			draw_rect(Rect2(-s*0.46,-s*1.55,s*0.92,s*0.22),color.lightened(0.18))
			draw_rect(Rect2(-s*0.35,-s*1.3,s*0.16,s*1.3),color.darkened(0.25))
		&"bone_pile":
			for i in range(4):
				var offset := Vector2((float(i)-1.5)*s*0.24, sin(float(i)*2.0)*s*0.2)
				draw_line(offset-Vector2(s*0.27,s*0.13),offset+Vector2(s*0.27,s*0.13),Color("#cbbda3"),s*0.13)
		&"tree":
			draw_rect(Rect2(-s*0.15,-s*1.2,s*0.3,s*1.2),Color("#795742"))
			draw_circle(Vector2(0,-s*1.4),s*0.9,Color("#426d43"))
		&"bush":
			draw_circle(Vector2(0,-s*0.2),s*0.5,Color("#65914c"))
		&"rock":
			draw_circle(Vector2.ZERO,s*0.6,Color("#8c8983"))
		_:
			draw_circle(Vector2.ZERO,s*0.5,Color("#9c886a"))
