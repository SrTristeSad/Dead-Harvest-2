extends RefCounted
## Native 2D author-supplied building art. The atlas is NOT a collision shape.
## Missing optional assets must never prevent a match from loading.
const ROOT := "res://assets/banners_realm/"
const EXPANSION := "res://assets/expansao_reino/sprites/"
const MILITARY := "res://assets/banners_militar/sprites/"
const CELL := Vector2i(192, 192)
const ANCHOR := Vector2(96, 184)
const FPS := 8.0
const HOUSE_FILES := [
	"moradias/casa_azul_alta.png",
	"moradias/casa_azul_grande.png",
	"moradias/casa_azul_media.png",
	"moradias/casa_palha_grande.png",
	"moradias/casa_palha_pequena.png",
	"moradias/casa_vermelha.png",
]
const BUILDINGS := {
	&"barracks": {"file": "construcoes/quartel_animado.png", "root": MILITARY, "columns": 4, "rows": 3, "frames": 12},
	&"tower": {"file": "construcoes/torre_animado.png", "root": MILITARY, "columns": 4, "rows": 3, "frames": 12},
	&"quarry": {"file": "construcoes/pedreira_animado.png", "root": EXPANSION, "columns": 4, "rows": 3, "frames": 12},
	&"forge": {"file": "construcoes/forja_animado.png", "root": EXPANSION, "columns": 4, "rows": 3, "frames": 12},
	&"granary": {"file": "construcoes/celeiro_animado.png", "root": EXPANSION, "columns": 4, "rows": 3, "frames": 12},
	&"warehouse": {"file": "construcoes/armazem_animado.png", "root": EXPANSION, "columns": 4, "rows": 3, "frames": 12},
	&"bakery": {"file": "construcoes/padaria_animado.png", "root": EXPANSION, "columns": 4, "rows": 3, "frames": 12},
	&"butcher": {"file": "construcoes/acougue_animado.png", "root": EXPANSION, "columns": 4, "rows": 3, "frames": 12},
	&"farm": {"file": "construcoes/fazenda.png", "columns": 1, "rows": 1, "frames": 1},
	&"cattle_pen": {"file": "construcoes/curral_animado.png", "columns": 10, "rows": 8, "frames": 80},
	&"sawmill": {"file": "construcoes/serraria_animado.png", "columns": 4, "rows": 2, "frames": 8},
	&"iron_mine": {"file": "construcoes/mina_ferro_animado.png", "columns": 4, "rows": 2, "frames": 8},
	&"iron_smelter": {"file": "construcoes/fundicao_ferro_animado.png", "columns": 4, "rows": 2, "frames": 8},
	&"windmill": {"file": "construcoes/moinho_animado.png", "columns": 4, "rows": 3, "frames": 12},
}
const WHEAT_FILE := "plantacoes/trigo_estagios.png"
const WHEAT_CELL := Vector2i(64, 64)
const WHEAT_ANCHOR := Vector2(32, 62)
static var _textures: Dictionary = {}
# Authored sheets are pose sets, not locomotion cycles. Only play the
# work row when a worker is actually stationary at a valid work site.
const WORKER_ROLES_2D := [&"lenhador", &"minerador", &"pedreiro", &"ferreiro", &"agricultor", &"carregador", &"construtor"]
const WORKER_ANCHOR_2D := Vector2(96, 136)
static var _worker_frames_2d: Dictionary = {}


static func worker_frame_region_2d(role: StringName, pose: int) -> Rect2:
	if role not in WORKER_ROLES_2D:
		return Rect2()
	var columns: int = 2 if role == &"construtor" else 4
	var frame: int = clampi(pose, 0, 1 if role == &"construtor" else 7)
	@warning_ignore("integer_division")
	var row: int = frame / columns
	return Rect2((frame % columns) * CELL.x, row * CELL.y, CELL.x, CELL.y)


static func worker_frames_2d(role: StringName) -> SpriteFrames:
	if role not in WORKER_ROLES_2D:
		return null
	if _worker_frames_2d.has(role):
		return _worker_frames_2d[role] as SpriteFrames
	var construction: bool = role == &"construtor"
	var atlas: Texture2D = _load_texture("trabalhadores/%s.png" % role, CELL * (Vector2i(2, 1) if construction else Vector2i(4, 2)), EXPANSION)
	if atlas == null:
		_worker_frames_2d[role] = null
		return null
	var frames := SpriteFrames.new()
	frames.add_animation(&"work")
	frames.set_animation_loop(&"work", true)
	frames.set_animation_speed(&"work", 4.0 if construction else 5.0)
	for pose in range(0 if construction else 4, 2 if construction else 8):
		var texture := AtlasTexture.new()
		texture.atlas = atlas
		texture.region = worker_frame_region_2d(role, pose)
		texture.filter_clip = true
		frames.add_frame(&"work", texture)
	_worker_frames_2d[role] = frames
	return frames


static func worker_role_for_2d(site: StringName, resource: StringName = &"") -> StringName:
	match resource:
		&"wood": return &"lenhador"
		&"stone", &"gold": return &"minerador"
	match site:
		&"farm", &"wheat_field", &"cattle_pen", &"windmill": return &"agricultor"
		&"sawmill": return &"lenhador"
		&"mine", &"iron_mine", &"quarry": return &"minerador"
		&"forge", &"iron_smelter": return &"ferreiro"
		&"stone_wall", &"stone_wall_vertical", &"realm_gate": return &"pedreiro"
		&"bakery", &"butcher", &"warehouse", &"granary": return &"carregador"
		_: return &""



static func building_spec(id: StringName) -> Dictionary:
	if id == &"house":
		return {"file": HOUSE_FILES[0], "root": EXPANSION, "columns": 1, "rows": 1, "frames": 1}
	return BUILDINGS.get(id, {}).duplicate(true)


static func _load_texture(relative_path: String, expected: Vector2i, root: String = ROOT) -> Texture2D:
	var path: String = root + relative_path
	if _textures.has(path):
		return _textures[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var texture: Texture2D = load(path) as Texture2D
	if texture == null or Vector2i(texture.get_size()) != expected:
		return null
	_textures[path] = texture
	return texture


static func frame_region(id: StringName, frame: int) -> Rect2:
	var spec: Dictionary = building_spec(id)
	if spec.is_empty():
		return Rect2()
	var count: int = int(spec.frames)
	var columns: int = int(spec.columns)
	var index: int = clampi(frame, 0, count - 1)
	@warning_ignore("integer_division")
	var row: int = index / columns
	return Rect2(Vector2(index % columns, row) * Vector2(CELL), Vector2(CELL))


const WALL_REGIONS_2D := {
	"reta_01": Rect2(18,40,61,48),
	"reta_02": Rect2(18,40,61,48),
	"reta_03": Rect2(14,45,68,43),
	"vertical": Rect2(36,35,23,53),
	"canto_01": Rect2(30,23,37,65),
	"canto_02": Rect2(24,29,49,59),
	"canto_interno": Rect2(17,32,62,56),
	"conexao_t_01": Rect2(15,25,66,63),
	"conexao_t_02": Rect2(17,25,62,63),
	"cruzamento": Rect2(20,20,57,68),
	"danificada_01": Rect2(18,44,60,44),
	"danificada_02": Rect2(16,44,63,44),
	"destruida": Rect2(20,37,55,51),
	"torre_conexao": Rect2(18,30,60,58),
}


static func wall_piece_texture_2d(piece: String) -> AtlasTexture:
	if not WALL_REGIONS_2D.has(piece):
		return null
	var texture: Texture2D = _load_texture("muralhas/%s.png" % piece, Vector2i(96, 96), EXPANSION)
	if texture == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = WALL_REGIONS_2D[piece]
	atlas.filter_clip = true
	return atlas


static func wall_body_piece_2d(id: StringName, stage: int, at: Vector2) -> String:
	if id == &"stone_wall_vertical":
		return "vertical"
	if stage == 1:
		return "danificada_01"
	if stage >= 2:
		return "danificada_02"
	return "reta_0%d" % (1 + posmod(roundi(at.x * 11.0) + roundi(at.y * 7.0), 3))


static func barrier_texture_2d(id: StringName, frame: int = 0) -> AtlasTexture:
	var path: String
	var region: Rect2
	if id == &"realm_gate":
		path = EXPANSION + "construcoes/portao_animado.png"
		var index: int = clampi(frame, 0, 7)
		@warning_ignore("integer_division")
		var row: int = index / 4
		region = Rect2((index % 4) * 192, row * 192, 192, 192)
	elif id in [&"stone_wall", &"stone_wall_vertical"]:
		return wall_piece_texture_2d("vertical" if id == &"stone_wall_vertical" else "reta_01")
	else:
		return null
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex == null or not Rect2(Vector2.ZERO, tex.get_size()).encloses(region):
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = region
	atlas.filter_clip = true
	return atlas


static func make_barrier_2d(id: StringName, pixel_footprint: Vector2, frame: int = 0) -> Sprite2D:
	var atlas: AtlasTexture = barrier_texture_2d(id, frame)
	if atlas == null:
		return null
	var sprite := Sprite2D.new()
	sprite.name = "BuildingSprite"
	sprite.texture = atlas
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	var region: Vector2 = atlas.region.size
	sprite.offset = -ANCHOR if id == &"realm_gate" else Vector2(-region.x * 0.5, -region.y)
	sprite.scale = Vector2.ONE * (pixel_footprint.x / (174.0 if id == &"realm_gate" else region.x))
	sprite.position.y = pixel_footprint.y * 0.5
	return sprite


static func house_variant_2d(at: Vector2) -> int:
	return posmod(roundi(at.x * 7.0) + roundi(at.y * 13.0), HOUSE_FILES.size())


static func building_texture(id: StringName, frame: int = 0) -> AtlasTexture:
	var spec: Dictionary = building_spec(id)
	if id == &"house":
		spec.file = HOUSE_FILES[posmod(frame, HOUSE_FILES.size())]
	if spec.is_empty():
		return null
	var texture: Texture2D = _load_texture(String(spec.file), CELL * Vector2i(int(spec.columns), int(spec.rows)), String(spec.get("root", ROOT)))
	if texture == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = frame_region(id, frame)
	atlas.filter_clip = true
	return atlas


static func wheat_texture(stage: int) -> AtlasTexture:
	# Wheat is four growth states, never an automatically looping animation.
	var texture: Texture2D = _load_texture(WHEAT_FILE, Vector2i(256, 64))
	if texture == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2(clampi(stage, 0, 3) * 64, 0), Vector2(WHEAT_CELL))
	atlas.filter_clip = true
	return atlas


static func make_building(id: StringName, pixel_footprint: Vector2, variant: int = 0) -> Sprite2D:
	var atlas: AtlasTexture = wheat_texture(0) if id == &"wheat_field" else building_texture(id, variant)
	if atlas == null:
		return null
	var sprite := Sprite2D.new()
	sprite.name = "BuildingSprite"
	sprite.texture = atlas
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.offset = -WHEAT_ANCHOR if id == &"wheat_field" else -ANCHOR
	var width: float = float(WHEAT_CELL.x if id == &"wheat_field" else CELL.x)
	sprite.scale = Vector2.ONE * (maxf(pixel_footprint.x, pixel_footprint.y) * 1.12 / width)
	sprite.position.y = pixel_footprint.y * 0.28
	# No faction shader: the provided workers and animals are baked into art.
	sprite.set_meta("realm_art", id)
	return sprite


static func update_frame(sprite: Sprite2D, id: StringName, elapsed: float, producing: bool) -> void:
	if not is_instance_valid(sprite) or not sprite.texture is AtlasTexture:
		return
	var spec: Dictionary = building_spec(id)
	if spec.is_empty():
		return
	var frame: int = posmod(floori(maxf(0.0, elapsed) * FPS), int(spec.frames)) if producing else 0
	var atlas: AtlasTexture = sprite.texture as AtlasTexture
	var region: Rect2 = frame_region(id, frame)
	if atlas.region != region:
		atlas.region = region
