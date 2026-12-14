extends RefCounted
## Sprite presentation only. Never modifies navigation, groups or map data.
const ROOT := "res://assets/tiny_swords_local/Terrain/"
const TREE_META := [[256, 241, 190], [256, 249, 244], [192, 170, 147], [192, 168, 122]]
const BUSH_META := [[79, 67], [76, 46], [84, 78], [79, 46]]
const ROCK_META := [[51, 32], [53, 50], [52, 39], [56, 59]]
static var _frames: Dictionary = {}
static var _grass_tiles: Dictionary = {}
const CLIMATE_PALETTES := {
	"forest": 1, "interior_wild": 4, "lowland": 2, "marsh": 3,
	"oceanic": 5, "coastal": 5, "temperate": 2, "alpine": 4, "mountain": 4,
}

static func enabled() -> bool:
	return DisplayServer.get_name().to_lower() != "headless"

static func _variant(pos: Vector3) -> int:
	# Pure coordinate hash; no consumption of the match RNG.
	return posmod(roundi(pos.x * 7.0) * 31 + roundi(pos.z * 11.0), 4)

static func palette_for(climate: String) -> int:
	# Keep the upstream terrain for desert, snow and ash until matching art exists.
	return int(CLIMATE_PALETTES.get(climate, 0))


static func grass_texture(climate: String = "forest") -> Texture2D:
	var palette: int = palette_for(climate)
	if palette == 0:
		return null
	if _grass_tiles.has(palette):
		return _grass_tiles[palette] as Texture2D
	var path: String = ROOT + "Tileset/Tilemap_color%d.png" % palette
	if not ResourceLoader.exists(path):
		return null
	var atlas: Texture2D = load(path) as Texture2D
	if atlas == null:
		return null
	var image: Image = atlas.get_image()
	if image == null or image.is_empty():
		return null
	if image.is_compressed() and image.decompress() != OK:
		return null
	if image.get_width() < 128 or image.get_height() < 128:
		return null
	var tex: ImageTexture = ImageTexture.create_from_image(image.get_region(Rect2i(64, 64, 64, 64)))
	_grass_tiles[palette] = tex
	return tex


static func _animation(path: String, width: int, height: int) -> SpriteFrames:
	if _frames.has(path):
		return _frames[path] as SpriteFrames
	if not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path) as Texture2D
	if sheet == null or sheet.get_height() != height or sheet.get_width() % width != 0:
		return null
	var result := SpriteFrames.new()
	result.set_animation_speed(&"default", 6.0)
	result.set_animation_loop(&"default", true)
	for x in range(0, sheet.get_width(), width):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(x, 0, width, height)
		atlas.filter_clip = true
		result.add_frame(&"default", atlas)
	_frames[path] = result
	return result

static func _animated(path: String, width: int, height: int, bottom: int, pixel_size: float, phase: int) -> AnimatedSprite3D:
	var frames: SpriteFrames = _animation(path, width, height)
	if frames == null:
		return null
	var sprite := AnimatedSprite3D.new()
	sprite.name = "TinySwordsProp"
	sprite.sprite_frames = frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.pixel_size = pixel_size
	sprite.offset = Vector2(0.0, float(bottom) - float(height) * 0.5)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.play(&"default")
	sprite.frame = posmod(phase, frames.get_frame_count(&"default"))
	return sprite

static func tree(pos: Vector3, scale: float) -> AnimatedSprite3D:
	var i: int = _variant(pos)
	var meta: Array = TREE_META[i]
	return _animated(ROOT + "Resources/Wood/Trees/Tree%d.png" % (i + 1), 192, int(meta[0]), int(meta[1]), 4.2 * scale / float(meta[2]), roundi(pos.x + pos.z))

static func bush(pos: Vector3, scale: float) -> AnimatedSprite3D:
	var i: int = _variant(pos)
	var meta: Array = BUSH_META[i]
	return _animated(ROOT + "Decorations/Bushes/Bushe%d.png" % (i + 1), 128, 128, int(meta[0]), 1.1 * scale / float(meta[1]), roundi(pos.x - pos.z))

static func rock(pos: Vector3, scale: float) -> Sprite3D:
	var i: int = _variant(pos)
	var meta: Array = ROCK_META[i]
	var path: String = ROOT + "Decorations/Rocks/Rock%d.png" % (i + 1)
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return null
	var sprite := Sprite3D.new()
	sprite.name = "TinySwordsProp"
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.pixel_size = 1.2 * scale / float(meta[1])
	sprite.offset = Vector2(0.0, float(meta[0]) - 32.0)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sprite

static func replace_meshes(body: Node3D, sprite: Node3D) -> void:
	if sprite == null:
		return
	for child in body.get_children():
		if child is MeshInstance3D:
			child.hide()
	body.add_child(sprite)


static func water_texture() -> Texture2D:
	var path: String = ROOT + "Tileset/Water Background color.png"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

static func apply_water(mesh: MeshInstance3D, scale: float) -> void:
	var tex: Texture2D = water_texture()
	if tex == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_texture = tex
	material.albedo_color = Color.WHITE
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.uv1_scale = Vector3(maxf(scale * 3.0, 1.0), maxf(scale * 3.0, 1.0), 1.0)
	mesh.material_override = material
