extends RefCounted
## Shared visual catalog for the world, HUD and placement preview.
const ROOT := "res://assets/tiny_swords_local/"
# Actual opaque bounds in the free pack; right/bottom exclusive.
const MODELS := {
	&"keep": ["Castle.png", Rect2(4, 41, 312, 208)],
	&"barracks": ["Barracks.png", Rect2(4, 58, 184, 187)],
	&"archery": ["Archery.png", Rect2(3, 61, 183, 179)],
	&"tower": ["Tower.png", Rect2(4, 46, 120, 184)],
	&"farm": ["House1.png", Rect2(8, 16, 112, 157)],
	&"stable": ["House2.png", Rect2(0, 23, 128, 155)],
	&"wind_stables": ["House3.png", Rect2(3, 37, 122, 135)],
	&"monastery": ["Monastery.png", Rect2(16, 45, 160, 265)],
	&"mine": ["Terrain/Resources/Gold/Gold Stones/Gold Stone 6.png", Rect2(17, 17, 92, 81)],
}
const SPECIAL := {
	&"greenheart_chapel": &"monastery",
	&"sanctified_barracks": &"monastery",
	&"wind_stables": &"wind_stables",
}
static var _textures: Dictionary = {}


static func role_for(id: StringName, base: StringName) -> StringName:
	if SPECIAL.has(id):
		return StringName(SPECIAL[id])
	return base


static var _bundled_specs: Dictionary = {}


static func _bundled_spec(role: StringName, team: int) -> Dictionary:
	if not [1, 2].has(team):
		return {}
	var key: String = "%s/%d" % [role, team]
	if _bundled_specs.has(key):
		return _bundled_specs[key]
	var name_str: String = "house"
	match role:
		&"keep": name_str = "castle"
		&"tower": name_str = "tower"
		&"mine": name_str = "mine"
		&"barracks", &"archery", &"farm", &"stable", &"wind_stables", &"monastery": name_str = "house"
		_: return {}
	var path: String = "res://assets/tiny_swords_cc0/buildings/%s%s.png" % [name_str, "" if role == &"mine" else ("_blue" if team == 1 else "_red")]
	var tex: Texture2D = load_art(path)
	if tex == null:
		return {}
	var img: Image = tex.get_image()
	if img == null:
		return {}
	if img.is_compressed():
		img.decompress()
	var bounds: Rect2i = img.get_used_rect()
	if not bounds.has_area():
		return {}
	var spec: Dictionary = {"path": path, "rect": Rect2(bounds)}
	_bundled_specs[key] = spec
	return spec


static func asset_spec(role: StringName, team: int) -> Dictionary:
	var bundled: Dictionary = _bundled_spec(role, team)
	if not bundled.is_empty():
		return bundled
	if not MODELS.has(role) or not [1, 2].has(team):
		return {}
	var e: Array = MODELS[role]
	var color_name: String = "Blue" if team == 1 else "Red"
	var path: String = ROOT + "Buildings/" + color_name + " Buildings/" + String(e[0])
	if role == &"mine":
		path = ROOT + String(e[0])
	return {"path": path, "rect": e[1]}


static func load_art(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex != null:
		_textures[path] = tex
	return tex


static func make(role: StringName, team: int, footprint: Vector2) -> Sprite3D:
	var spec: Dictionary = asset_spec(role, team)
	if spec.is_empty():
		return null
	var tex: Texture2D = load_art(String(spec.path))
	var rect: Rect2 = spec.rect
	if tex == null or not Rect2(Vector2.ZERO, tex.get_size()).encloses(rect):
		return null
	var sprite := Sprite3D.new()
	sprite.name = "TinySwordsBuilding"
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.pixel_size = maxf(footprint.x, footprint.y) * 1.12 / rect.size.x
	sprite.offset = Vector2(float(tex.get_width()) * 0.5 - rect.get_center().x,
		rect.end.y - float(tex.get_height()) * 0.5)
	sprite.position.y = 0.12
	sprite.set_meta("art_height", rect.size.y * sprite.pixel_size)
	return sprite


static func marker(sprite: Sprite3D, marker_text: String) -> Label3D:
	var label := Label3D.new()
	label.name = "BuildingUpgradeMarker"
	label.text = marker_text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.pixel_size = 0.018
	label.outline_size = 8
	label.modulate = Color(1.0, 0.82, 0.35)
	label.position.y = float(sprite.get_meta("art_height", 3.0)) + 0.2
	sprite.add_child(label)
	return label
