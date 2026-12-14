extends AnimatedSprite3D
## Presentation only. No simulation, targeting or movement decisions.
const ROOT := "res://assets/tiny_swords_local/Units/"
const ROLES := {
	"pawn": ["Pawn/Pawn_Idle.png", "Pawn/Pawn_Run.png", "Pawn/Pawn_Interact Hammer.png"],
	"warrior": ["Warrior/Warrior_Idle.png", "Warrior/Warrior_Run.png", "Warrior/Warrior_Attack1.png"],
	"archer": ["Archer/Archer_Idle.png", "Archer/Archer_Run.png", "Archer/Archer_Shoot.png"],
}
const LANCER := {
	"idle": "Lancer/Lancer_Idle.png",
	"walk": "Lancer/Lancer_Run.png",
	"attack": "Lancer/Lancer_Right_Attack.png",
	"attack_up": "Lancer/Lancer_Up_Attack.png",
	"attack_up_right": "Lancer/Lancer_UpRight_Attack.png",
	"attack_down": "Lancer/Lancer_Down_Attack.png",
	"attack_down_right": "Lancer/Lancer_DownRight_Attack.png",
}
const PAWN_EXTRA := {
	"idle_gold": "Pawn/Pawn_Idle Gold.png",
	"walk_gold": "Pawn/Pawn_Run Gold.png",
	"idle_pickaxe": "Pawn/Pawn_Idle Pickaxe.png",
	"walk_pickaxe": "Pawn/Pawn_Run Pickaxe.png",
	"attack_pickaxe": "Pawn/Pawn_Interact Pickaxe.png",
}
const ANIMS := ["idle", "walk", "attack"]
static var _cache: Dictionary = {}

static func make(role: String, team: int) -> AnimatedSprite3D:
	if (not ROLES.has(role) and role != "lancer") or not [1, 2].has(team):
		return null
	var color_name: String = "Blue" if team == 1 else "Red"
	var key: String = color_name + "/" + role
	var frames: SpriteFrames = _cache.get(key) as SpriteFrames
	if frames == null:
		frames = SpriteFrames.new()
		frames.remove_animation(&"default")
		var paths: Dictionary = {}
		var frame_size: int = 320 if role == "lancer" else 192
		if role == "lancer":
			paths = LANCER.duplicate()
		else:
			var base_paths: Array = ROLES[role]
			for i in range(ANIMS.size()):
				paths[ANIMS[i]] = base_paths[i]
			if role == "pawn":
				paths.merge(PAWN_EXTRA)
		for logical in paths:
			var path: String = ROOT + color_name + " Units/" + String(paths[logical])
			var anim: StringName = StringName(logical)
			var sheet: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
			if sheet == null or sheet.get_height() != frame_size or sheet.get_width() % frame_size != 0:
				if ANIMS.has(logical):
					return null
				continue
			frames.add_animation(anim)
			frames.set_animation_speed(anim, 10.0)
			frames.set_animation_loop(anim, not String(logical).begins_with("attack"))
			for x in range(0, sheet.get_width(), frame_size):
				var atlas := AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(x, 0, frame_size, frame_size)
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
	# Lancer sheets are larger but share approximately the same body scale.
	if role == "lancer":
		sprite.offset.y = 64.0
	sprite.set_meta("tiny_role", role)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.play(&"idle")
	return sprite
