extends RefCounted
## Lightweight cropped portraits from the same local art as world units.
## Missing assets never disable commands or change HUD layout contracts.
const UnitVisual := preload("res://scripts/visual/tiny_swords_unit.gd")
const MountedPixelArt := preload("res://scripts/visual/original_mounted_pixel_art.gd")
const VisualProfile := preload("res://scripts/visual/visual_profile.gd")
const BuildingVisual := preload("res://scripts/visual/tiny_swords_building.gd")
const ROOT := "res://assets/tiny_swords_local/"
const UNIT_REGIONS := {
	"pawn": ["Pawn/Pawn_Idle.png", Rect2(63, 58, 64, 84)],
	"warrior": ["Warrior/Warrior_Idle.png", Rect2(56, 42, 92, 102)],
	"archer": ["Archer/Archer_Idle.png", Rect2(52, 42, 82, 100)],
	"lancer": ["Lancer/Lancer_Idle.png", Rect2(107, 40, 85, 166)],
	"monk": ["Monk/Idle.png", Rect2(67, 65, 58, 69)],
}
static var _cache: Dictionary = {}

static func _crop(path: String, rect: Rect2) -> Texture2D:
	if _cache.has(path):
		return _cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		_cache[path] = null
		return null
	var source: Texture2D = load(path) as Texture2D
	if source == null or not Rect2(Vector2.ZERO, source.get_size()).encloses(rect):
		_cache[path] = null
		return null
	var result := AtlasTexture.new()
	result.atlas = source
	result.region = rect
	result.filter_clip = true
	_cache[path] = result
	return result

static func gold() -> Texture2D:
	return _crop(ROOT + "Terrain/Resources/Gold/Gold Resource/Gold_Resource.png", Rect2(49, 47, 28, 30))

static func unit_icon(id: StringName, team: int, data: Dictionary) -> Texture2D:
	if not [1, 2].has(team):
		return null
	var role: String = UnitVisual.role_for(id, StringName(data.get("archetype", "")), bool(data.get("mounted_visual", false)))
	if role in ["mounted", "mounted_archer"] and VisualProfile.lightweight():
		return MountedPixelArt.portrait(id, team, role == "mounted_archer", StringName(data.get("archetype", "")) == &"hero")
	if not UNIT_REGIONS.has(role):
		return null
	var e: Array = UNIT_REGIONS[role]
	var color_name: String = "Blue" if team == 1 else "Red"
	return _crop(ROOT + "Units/" + color_name + " Units/" + String(e[0]), e[1])

static func building_icon(id: StringName, team: int) -> Texture2D:
	var role: StringName = BuildingVisual.role_for(id, FactionDB.base_producer_for(id))
	var spec: Dictionary = BuildingVisual.asset_spec(role, team)
	if spec.is_empty():
		return null
	return _crop(String(spec.path), spec.rect)


static func image_control(tex: Texture2D, dimensions: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = dimensions
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

static func set_button_icon(btn: Button, tex: Texture2D) -> void:
	if tex == null:
		return
	btn.icon = tex
	btn.expand_icon = true
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.add_theme_constant_override("icon_max_width", 26)
	btn.add_theme_constant_override("h_separation", 5)
