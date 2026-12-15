extends RefCounted
## Authored spritesheets from the Banners of the Eight troops package.
## Do not borrow artwork from another unit type if a role is missing.
const ROOT := "res://assets/banners_tropas/"
const RealmArt := preload("res://scripts/visual/realm_art_2d.gd")
const CELL := Vector2i(192, 192)
static var _frames: Dictionary = {}
static var _worker: SpriteFrames


static func role_for(id: StringName, archetype: StringName, visual_role: String) -> String:
	if visual_role == "mounted_archer":
		return ""
	if visual_role == "mounted":
		return "mounted_lancer"
	if id == &"sunward_templar":
		return "elite_templar"
	if id in [&"kazran", &"berserkskin", &"pit_reaver", &"jarl_thane", &"skullpaint"]:
		return "axe_warrior"
	if visual_role == "monk":
		return "monk"
	if archetype == &"melee" and id not in [&"walking_oak", &"brassguard", &"husk_bearer", &"bone_reaver", &"hammerwright", &"tooth_and_claw"]:
		return "spearman"
	return ""


static func frames_for(id: StringName, archetype: StringName, visual_role: String) -> SpriteFrames:
	if archetype == &"builder":
		return worker_idle_frames()
	var role: String = role_for(id, archetype, visual_role)
	if role.is_empty():
		return null
	if not _frames.has(role):
		var path: String = ROOT + role + "/sprite_frames.tres"
		var frames: SpriteFrames = load(path) as SpriteFrames if ResourceLoader.exists(path) else null
		if frames != null and frames.has_animation(&"idle") and frames.has_animation(&"walk") and frames.has_animation(&"attack"):
			_frames[role] = frames
		else:
			_frames[role] = null
	return _frames[role] as SpriteFrames


static func worker_idle_frames() -> SpriteFrames:
	# The delivered worker sheets contain static poses, not walking
	# cycles. Use the first neutral carrying pose without inventing
	# locomotion frames; actual work still uses the dedicated work row.
	if _worker != null:
		return _worker
	var path: String = RealmArt.EXPANSION + "trabalhadores/carregador.png"
	if not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path) as Texture2D
	if sheet == null or Vector2i(sheet.get_size()) != CELL * Vector2i(4, 2):
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(0, 0, CELL.x, CELL.y)
	atlas.filter_clip = true
	_worker = SpriteFrames.new()
	for anim in [&"idle", &"walk", &"attack"]:
		_worker.add_animation(anim)
		_worker.add_frame(anim, atlas)
	return _worker
