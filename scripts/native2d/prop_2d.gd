extends StaticBody2D
## Native replacement for the initial map's decorative props.
## Tree/rock clearance is now represented in the same 2D grid as buildings.
const Coords := preload("res://scripts/native2d/world_coords.gd")
var shadow_tint: Color = Color(0.08, 0.13, 0.09, 0.24)
var shadow_direction: Vector2 = Vector2(0.75, 0.38)
const ROOT := "res://assets/tiny_swords_local/Terrain/"
var prop_id: StringName
var size_multiplier: float = 1.0
var _block_radius: float = 0.0
var _owner: String = ""
var _sprite: CanvasItem
var resource_remaining: int = 0
var _resource_workers: Array = []

func setup(id: StringName, multiplier: float) -> void:
	prop_id = id
	size_multiplier = maxf(multiplier, 0.1)
	resource_remaining = maxi(1, roundi(40.0 * size_multiplier)) if resource_kind_2d() == &"wood" else (maxi(1, roundi(60.0 * size_multiplier)) if resource_kind_2d() == &"stone" else 0)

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
	if is_natural_resource_2d():
		add_to_group("natural_resources_2d")

func world_position_2d() -> Vector2:
	return Coords.to_world(global_position)


func resource_kind_2d() -> StringName:
	if prop_id in [&"tree", &"pine_tree", &"palm_tree", &"dead_tree"]:
		return &"wood"
	if prop_id == &"rock":
		return &"stone"
	return &""


func is_natural_resource_2d() -> bool:
	return resource_kind_2d() != &"" and not is_in_group("regrown_trees") and not has_meta("team")


func is_harvest_source() -> bool:
	return is_natural_resource_2d() and resource_remaining > 0 and not is_queued_for_deletion()


func harvest_edge_radius_2d() -> float:
	return _block_radius


func harvest_rate_2d() -> float:
	return 4.0 if resource_kind_2d() == &"wood" else 3.0


func _prune_resource_workers() -> void:
	for index in range(_resource_workers.size() - 1, -1, -1):
		var worker = _resource_workers[index]
		if not is_instance_valid(worker) or worker.dead:
			_resource_workers.remove_at(index)


func can_accept_harvester(worker: Node) -> bool:
	_prune_resource_workers()
	return is_harvest_source() and is_instance_valid(worker) and not worker.dead and worker.can_build() and (_resource_workers.is_empty() or _resource_workers.has(worker))


func assign_harvester(worker: Node) -> bool:
	if not can_accept_harvester(worker):
		return false
	if not _resource_workers.has(worker):
		_resource_workers.append(worker)
	return true


func unassign_harvester(worker: Node) -> void:
	_resource_workers.erase(worker)


func take_resource_2d(worker: Node, amount: int) -> int:
	if not is_harvest_source() or not _resource_workers.has(worker):
		return 0
	return _take_available_resource_2d(amount)


func extract_quarry_stone_2d(quarry: Node, amount: int) -> int:
	if not is_harvest_source() or resource_kind_2d() != &"stone" or not is_instance_valid(quarry) or not quarry.has_method("quarry_source_2d"):
		return 0
	if quarry.dead or quarry.under_construction or quarry.quarry_source_2d() != self or not quarry.realm_worker_present_2d():
		return 0
	return _take_available_resource_2d(amount)


func _take_available_resource_2d(amount: int) -> int:
	var taken: int = mini(resource_remaining, maxi(0, amount))
	resource_remaining -= taken
	if resource_remaining == 0:
		# Release the footprint immediately; the worker still deposits its
		# last partial load after the depleted object disappears.
		if not _owner.is_empty():
			NavSystem.release_area_2d(_owner)
			_owner = ""
		collision_layer = 0
		if is_in_group("trees"):
			remove_from_group("trees")
		remove_from_group("natural_resources_2d")
		hide()
		queue_free()
	return taken


func _exit_tree() -> void:
	if not _owner.is_empty():
		NavSystem.release_area_2d(_owner)

# Frame metadata from the existing Tiny Swords visual catalog.
const TREE_META := [[256, 241, 190], [256, 249, 244], [192, 170, 147], [192, 168, 122]]
const BUSH_META := [[79, 67], [76, 46], [84, 78], [79, 46]]
const ROCK_META := [[51, 32], [53, 50], [52, 39], [56, 59]]
static var _frames_cache: Dictionary = {}
var _water_phase: float = 0.0
var _water_elapsed: float = 0.0
var _surface_outline: PackedVector2Array = PackedVector2Array()
var _surface_variant: int = 0
var _surface_world: Node


func _make_art() -> void:
	var variant: int = posmod(roundi(position.x * 0.31) * 31 + roundi(position.y * 0.19), 4)
	if not _try_bundled_art(variant):
		if not _try_art(variant) and variant != 0:
			_try_art(0)
	set_process(prop_id in [&"water_pool", &"lava_pool"] and DisplayServer.get_name() != "headless")
	_water_phase = float(variant) * 0.8
	_surface_variant = variant
	_surface_world = get_tree().get_first_node_in_group("native_rts_world")
	if prop_id in [&"water_pool", &"lava_pool"]:
		_surface_outline = surface_outline_2d(Coords.PIXELS_PER_UNIT * size_multiplier, variant)


func _try_bundled_art(variant: int) -> bool:
	if prop_id != &"tree":
		return false
	var path: String = "res://assets/tiny_swords_cc0/terrain/tree.png"
	if not ResourceLoader.exists(path):
		return false
	var frames: SpriteFrames = _frames_cache.get(path) as SpriteFrames
	if frames == null:
		var sheet: Texture2D = load(path) as Texture2D
		if sheet == null or sheet.get_width() < 768 or sheet.get_height() < 384:
			return false
		frames = SpriteFrames.new()
		frames.set_animation_speed(&"default", 5.0)
		for i in range(6):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2((i % 4) * 192, (i / 4) * 192, 192, 192)
			atlas.filter_clip = true
			frames.add_frame(&"default", atlas)
		_frames_cache[path] = frames
	var anim := AnimatedSprite2D.new()
	anim.sprite_frames = frames
	anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shape := Vector2(0.86 + float(variant) * 0.09, 0.92 + float(posmod(variant * 3, 4)) * 0.065)
	anim.scale = shape * 4.2 * Coords.PIXELS_PER_UNIT * size_multiplier / 172.0
	anim.flip_h = variant % 2 == 1
	anim.modulate = [Color("#ffffff"), Color("#e5f0c9"), Color("#d2e5b8"), Color("#f0e5c8")][variant]
	anim.offset.y = -82.0
	add_child(anim)
	anim.play(&"default")
	anim.frame = variant
	_sprite = anim
	return true


func _try_art(variant: int) -> bool:
	var path: String
	var frame_size: Vector2i
	var bottom: int
	var visible_height: int
	var display_height: float
	match prop_id:
		&"tree":
			path = ROOT + "Resources/Wood/Trees/Tree%d.png" % (variant + 1)
			frame_size = Vector2i(192, int(TREE_META[variant][0]))
			bottom = int(TREE_META[variant][1])
			visible_height = int(TREE_META[variant][2])
			display_height = 4.2
		&"bush":
			path = ROOT + "Decorations/Bushes/Bushe%d.png" % (variant + 1)
			frame_size = Vector2i(128, 128)
			bottom = int(BUSH_META[variant][0])
			visible_height = int(BUSH_META[variant][1])
			display_height = 1.1
		&"rock":
			path = ROOT + "Decorations/Rocks/Rock%d.png" % (variant + 1)
			frame_size = Vector2i(64, 64)
			bottom = int(ROCK_META[variant][0])
			visible_height = int(ROCK_META[variant][1])
			display_height = 1.2
		_: return false
	if not ResourceLoader.exists(path):
		return false
	var frames: SpriteFrames = _frames_cache.get(path) as SpriteFrames
	if frames == null:
		var sheet: Texture2D = load(path) as Texture2D
		if sheet == null or sheet.get_height() != frame_size.y or sheet.get_width() % frame_size.x != 0:
			return false
		frames = SpriteFrames.new()
		frames.set_animation_speed(&"default", 6.0)
		for x in range(0, sheet.get_width(), frame_size.x):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(x, 0, frame_size.x, frame_size.y)
			atlas.filter_clip = true
			frames.add_frame(&"default", atlas)
		_frames_cache[path] = frames
	var anim := AnimatedSprite2D.new()
	anim.sprite_frames = frames
	anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim.scale = Vector2.ONE * display_height * Coords.PIXELS_PER_UNIT * size_multiplier / float(visible_height)
	anim.offset.y = float(frame_size.y) * 0.5 - float(bottom)
	add_child(anim)
	anim.play(&"default")
	anim.frame = posmod(roundi(position.x + position.y), frames.get_frame_count(&"default"))
	_sprite = anim
	return true

static func surface_outline_2d(scale_value: float, variant: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(40):
		var angle: float = TAU * float(i) / 40.0
		var radius: float = 2.2 * scale_value * (1.0 + 0.07 * sin(angle * 5.0 + float(variant)) + 0.035 * cos(angle * 9.0))
		points.append(Vector2(cos(angle), sin(angle) * 0.78) * radius)
	return points


func _surface_ring(factor: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in _surface_outline:
		points.append(point * factor)
	return points


func _process(delta: float) -> void:
	if is_instance_valid(_surface_world) and not _surface_world.animation_on_screen_2d(global_position):
		return
	_water_elapsed += delta
	if _water_elapsed >= 0.125:
		_water_phase = fposmod(_water_phase + _water_elapsed, TAU)
		_water_elapsed = 0.0
		queue_redraw()

func _draw() -> void:
	var s: float = Coords.PIXELS_PER_UNIT * size_multiplier
	if prop_id in [&"tree", &"pine_tree", &"palm_tree", &"dead_tree", &"rock", &"bush", &"cactus"]:
		var tall: bool = prop_id in [&"tree", &"pine_tree", &"palm_tree", &"dead_tree", &"cactus"]
		var length_scale: float = 1.45 if tall else 0.85
		draw_set_transform(shadow_direction * s * (0.65 if tall else 0.22), shadow_direction.angle(), Vector2(length_scale, 0.42))
		draw_circle(Vector2.ZERO, s*0.91, Color(shadow_tint, shadow_tint.a * 0.32))
		draw_circle(Vector2.ZERO, s*0.72, shadow_tint)
		draw_set_transform(Vector2.ZERO)
	if _sprite != null:
		return
	match prop_id:
		&"water_pool", &"lava_pool":
			var lava: bool = prop_id == &"lava_pool"
			var shore := Color("#423538") if lava else Color("#766f53")
			var shallow := Color("#ba512c") if lava else Color("#629ca1")
			var deep := Color("#963420") if lava else Color("#326d87")
			var light := Color("#ffc264") if lava else Color("#b9e1dc")
			if _surface_outline.is_empty():
				_surface_outline = surface_outline_2d(s, _surface_variant)
			# Keep every visual band inside the existing surface footprint.
			draw_colored_polygon(_surface_outline, shore.darkened(0.12))
			draw_colored_polygon(_surface_ring(0.975), shore.lightened(0.16))
			draw_colored_polygon(_surface_ring(0.92), shallow.lightened(0.15))
			draw_colored_polygon(_surface_ring(0.84), shallow)
			draw_colored_polygon(_surface_ring(0.73), shallow.lerp(deep, 0.55))
			draw_colored_polygon(_surface_ring(0.63), deep)
			draw_colored_polygon(_surface_ring(0.42), deep.darkened(0.08))
			# Stable, irregular shoreline details; no match RNG or collision changes.
			for i in range(0, _surface_outline.size(), 3):
				var edge: Vector2 = _surface_outline[i]
				var tangent: Vector2 = (_surface_outline[(i+1)%_surface_outline.size()] - edge).normalized()
				var pattern: int = posmod(i * 7 + _surface_variant * 3, 11)
				if not lava and pattern < 4:
					var root: Vector2 = edge * 0.952
					for blade in range(3):
						var start: Vector2 = root + tangent * (float(blade)-1.0) * s * 0.075
						var tip: Vector2 = start + Vector2((float(blade)-1.0)*s*0.07, -s*(0.20+float(pattern)*0.035))
						draw_line(start, tip, Color("#526d45").lightened(float(blade)*0.09), maxf(1.0,s*0.045))
				elif pattern < 8:
					var at: Vector2 = edge * 0.953
					var pebble_color: Color = shore.lightened(0.25 if pattern % 2 == 0 else 0.07)
					draw_circle(at, s*(0.045+float(pattern%3)*0.018), pebble_color)
				else:
					var at: Vector2 = edge * 0.865
					draw_line(at-tangent*s*0.12, at+tangent*s*0.12, Color(light,0.45), maxf(1.0,s*0.035))
			# Short animated ripples stay inside the central basin, rather
			# than overflowing irregular banks.
			for i in range(7):
				var y: float = (float(i) - 3.0) * s * 0.33
				var x: float = sin(float(i) * 2.4 + _water_phase) * s * 0.42
				var half_length: float = s * (0.18 + 0.20 * (1.0 - absf(float(i)-3.0)/3.0))
				var opacity: float = 0.25 + 0.28 * (0.5 + 0.5 * sin(_water_phase * 2.0 + float(i)))
				draw_line(Vector2(x-half_length,y), Vector2(x+half_length,y+0.025*s), Color(light,opacity), maxf(1.0,s*0.06))
			for i in range(0, _surface_outline.size(), 5):
				var a: Vector2 = _surface_outline[i] * 0.84
				var b: Vector2 = _surface_outline[(i+1)%_surface_outline.size()] * 0.84
				draw_line(a,b,Color(light,0.48 if not lava else 0.68),maxf(1.0,s*0.05))
		&"pine_tree":
			var width_factor: float = 0.86 + float(_surface_variant) * 0.08
			var height_factor: float = 0.90 + float(posmod(_surface_variant * 3, 4)) * 0.08
			draw_rect(Rect2(-s * 0.14, -s, s * 0.28, s), Color("#795742"))
			for i in range(4):
				var y: float = -s * (0.55 + float(i) * 0.56) * height_factor
				var w: float = s * (1.02 - float(i) * 0.18) * width_factor
				var tip := Vector2(0, y-s*1.24*height_factor)
				var edge := PackedVector2Array([Vector2(-w,y), Vector2(-w*0.75,y-s*0.25), tip, Vector2(w*0.75,y-s*0.25), Vector2(w,y), Vector2(0,y+s*0.12)])
				var shade := Color("#345a50").lightened(float(i)*0.07)
				draw_colored_polygon(edge, shade)
				draw_colored_polygon(PackedVector2Array([tip, Vector2(-w*0.75,y-s*0.25), Vector2(-w,y), Vector2(0,y+s*0.12)]), shade.lightened(0.12))
				draw_line(Vector2(-w*0.7,y-s*0.08), Vector2(-w*0.25,y-s*0.38), shade.lightened(0.24), maxf(1.0,s*0.065))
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
		&"ruins_column":
			var stone := Color("#938a78")
			var courses: int = 3 + _surface_variant
			draw_set_transform(Vector2(s*0.24,s*0.13),0.0,Vector2(1.0,0.42))
			draw_circle(Vector2.ZERO,s*0.82,shadow_tint)
			draw_set_transform(Vector2.ZERO)
			draw_rect(Rect2(-s*0.48,-s*0.17,s*0.96,s*0.25),stone.darkened(0.28))
			draw_rect(Rect2(-s*0.40,-s*0.25,s*0.80,s*0.18),stone.lightened(0.14))
			for row in range(courses):
				var y: float = -s*(0.25+float(row+1)*0.28)
				var width: float = s*(0.65-0.025*float(row))
				var block_color: Color = stone.lightened(0.04*float(posmod(row+_surface_variant,3)))
				draw_rect(Rect2(-width*0.5,y,width,s*0.265),block_color)
				draw_rect(Rect2(width*0.24,y,width*0.26,s*0.265),block_color.darkened(0.25))
				draw_line(Vector2(-width*0.5,y),Vector2(width*0.5,y),block_color.lightened(0.24),maxf(1.0,s*0.035))
				if (row+_surface_variant)%3 == 0:
					draw_line(Vector2(-width*0.1,y),Vector2(width*0.06,y+s*0.12),stone.darkened(0.35),maxf(1.0,s*0.035))
			var top: float = -s*(0.25+float(courses)*0.28)
			draw_colored_polygon(PackedVector2Array([Vector2(-s*0.32,top),Vector2(-s*0.19,top-s*0.09),Vector2(s*0.06,top-s*0.03),Vector2(s*0.24,top-s*0.12),Vector2(s*0.30,top)]),stone.lightened(0.22))
			for i in range(3):
				var at := Vector2((float(i)-1.0)*s*0.46,s*(0.13+0.08*float(posmod(i+_surface_variant,3))))
				draw_colored_polygon(PackedVector2Array([at+Vector2(-0.13,0)*s,at+Vector2(-0.07,-0.13)*s,at+Vector2(0.12,-0.08)*s,at+Vector2(0.16,0.05)*s]),stone.darkened(0.12))
		&"totem_post":
			var wood := Color("#806044")
			draw_rect(Rect2(-s*0.28,-s*1.8,s*0.56,s*1.8),wood)
			draw_rect(Rect2(-s*0.28,-s*1.8,s*0.13,s*1.8),wood.lightened(0.22))
			for i in range(3):
				var y: float = -s*(0.5+float(i)*0.48)
				draw_rect(Rect2(-s*0.36,y,s*0.72,s*0.14),wood.darkened(0.33))
				draw_colored_polygon(PackedVector2Array([Vector2(0,y-s*0.25),Vector2(s*0.17,y-s*0.12),Vector2(0,y),Vector2(-s*0.17,y-s*0.12)]),Color("#c6a36c"))
		&"brass_pipe":
			var metal := Color("#a38c68")
			draw_rect(Rect2(-s*0.28,-s*1.4,s*0.56,s*1.4),metal)
			draw_rect(Rect2(-s*0.17,-s*1.4,s*0.12,s*1.4),metal.lightened(0.32))
			for y in [-1.4,-0.7,-0.12]:
				draw_rect(Rect2(-s*0.36,s*float(y),s*0.72,s*0.16),metal.darkened(0.22))
			draw_set_transform(Vector2(0,-s*1.4),0.0,Vector2(1.0,0.42))
			draw_circle(Vector2.ZERO,s*0.36,metal.lightened(0.25))
			draw_circle(Vector2.ZERO,s*0.23,metal.darkened(0.65))
			draw_set_transform(Vector2.ZERO)
		&"bone_pile":
			for i in range(4):
				var offset := Vector2((float(i)-1.5)*s*0.24, sin(float(i)*2.0)*s*0.2)
				draw_line(offset-Vector2(s*0.27,s*0.13),offset+Vector2(s*0.27,s*0.13),Color("#cbbda3"),s*0.13)
		&"tree":
			draw_rect(Rect2(-s*0.15,-s*1.2,s*0.3,s*1.2),Color("#795742"))
			draw_circle(Vector2(0,-s*1.4),s*0.9,Color("#34593b"))
			draw_circle(Vector2(-s*0.45,-s*1.65),s*0.65,Color("#426d43"))
			draw_circle(Vector2(s*0.43,-s*1.75),s*0.62,Color("#4a7947"))
			draw_circle(Vector2(-s*0.08,-s*2.02),s*0.62,Color("#59874d"))
			draw_circle(Vector2(-s*0.22,-s*2.18),s*0.24,Color("#759958"))
			draw_circle(Vector2(s*0.48,-s*1.82),s*0.17,Color("#759958"))
		&"bush":
			var shade := Color("#65914c").lightened(float(_surface_variant)*0.035)
			draw_circle(Vector2(0,-s*0.22),s*0.52,shade.darkened(0.22))
			draw_circle(Vector2(-s*0.36,-s*0.26),s*0.32,shade)
			draw_circle(Vector2(s*0.33,-s*0.28),s*0.37,shade)
			draw_circle(Vector2(0,-s*0.46),s*0.36,shade.lightened(0.12))
			draw_circle(Vector2(-s*0.12,-s*0.58),s*0.10,shade.lightened(0.30))
		&"rock":
			draw_circle(Vector2.ZERO,s*0.6,Color("#8c8983"))
		_:
			draw_circle(Vector2.ZERO,s*0.5,Color("#9c886a"))
