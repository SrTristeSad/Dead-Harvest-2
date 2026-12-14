extends AnimatedSprite3D
## Presentation only. No simulation, targeting or movement decisions.
const ROOT := "res://assets/tiny_swords_local/Units/"
const ROLES := {
	"pawn": ["Pawn/Pawn_Idle.png", "Pawn/Pawn_Run.png", "Pawn/Pawn_Interact Hammer.png"],
	"warrior": ["Warrior/Warrior_Idle.png", "Warrior/Warrior_Run.png", "Warrior/Warrior_Attack1.png"],
	"archer": ["Archer/Archer_Idle.png", "Archer/Archer_Run.png", "Archer/Archer_Shoot.png"],
}
const ANIMS := ["idle", "walk", "attack"]
static var _cache: Dictionary = {}

static func make(role: String, team: int) -> AnimatedSprite3D:
	if not ROLES.has(role) or not [1, 2].has(team):
		return null
	var color_name: String = "Blue" if team == 1 else "Red"
	var key: String = color_name + "/" + role
	var frames: SpriteFrames = _cache.get(key) as SpriteFrames
	if frames == null:
		frames = SpriteFrames.new()
		frames.remove_animation(&"default")
		var paths: Array = ROLES[role]
		for i in range(ANIMS.size()):
			var path: String = ROOT + color_name + " Units/" + String(paths[i])
			if not ResourceLoader.exists(path):
				return null
			var sheet: Texture2D = load(path) as Texture2D
			if sheet == null or sheet.get_height() != 192 or sheet.get_width() % 192 != 0:
				return null
			var anim: StringName = StringName(ANIMS[i])
			frames.add_animation(anim)
			frames.set_animation_speed(anim, 10.0)
			frames.set_animation_loop(anim, anim != &"attack")
			for x in range(0, sheet.get_width(), 192):
				var atlas := AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(x, 0, 192, 192)
				atlas.filter_clip = true
				frames.add_frame(anim, atlas)
		_cache[key] = frames
	var sprite := AnimatedSprite3D.new()
	sprite.name = "TinySwordsVisual"
	sprite.sprite_frames = frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.shaded = false
	sprite.pixel_size = 0.022
	sprite.position.y = 0.9
	sprite.play(&"idle")
	return sprite
