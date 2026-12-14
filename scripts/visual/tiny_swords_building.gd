extends RefCounted
## Pure presentation. Width follows the existing collision footprint.
const ROOT := "res://assets/tiny_swords_local/Buildings/"
# Filename, visible width, bottom edge of the artwork in pixels.
const MODELS := {
	&"keep": ["Castle.png", 312, 249],
	&"barracks": ["Barracks.png", 184, 245],
	&"archery": ["Archery.png", 183, 240],
	&"tower": ["Tower.png", 120, 230],
	&"farm": ["House1.png", 112, 173],
}

static func make(role: StringName, team: int, footprint: Vector2) -> Sprite3D:
	if not MODELS.has(role) or not [1, 2].has(team):
		return null
	var entry: Array = MODELS[role]
	var color_name: String = "Blue" if team == 1 else "Red"
	var path: String = ROOT + color_name + " Buildings/" + String(entry[0])
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return null
	var sprite := Sprite3D.new()
	sprite.name = "TinySwordsBuilding"
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.pixel_size = maxf(footprint.x, footprint.y) * 1.12 / float(entry[1])
	# Align the artwork's bottom to the existing world-space footprint center.
	sprite.offset = Vector2(0.0, float(tex.get_height()) * 0.5 - float(entry[2]))
	sprite.position.y = 0.12
	return sprite
