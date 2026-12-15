extends RefCounted
## Native 2D author-supplied building art. The atlas is NOT a collision shape.
## Missing optional assets must never prevent a match from loading.
const ROOT := "res://assets/banners_realm/"
const EXPANSION := "res://assets/expansao_reino/sprites/"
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
		path = EXPANSION + "muralhas/" + ("vertical.png" if id == &"stone_wall_vertical" else "reta_01.png")
		region = Rect2(36,35,23,53) if id == &"stone_wall_vertical" else Rect2(18,40,61,48)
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
