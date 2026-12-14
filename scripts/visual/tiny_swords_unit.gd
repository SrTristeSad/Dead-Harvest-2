extends AnimatedSprite3D
## Presentation only. No simulation, targeting or movement decisions.
const ROOT := "res://assets/tiny_swords_local/Units/"
const ROLES := {
	"pawn": ["Pawn/Pawn_Idle.png", "Pawn/Pawn_Run.png", "Pawn/Pawn_Interact Hammer.png"],
	"warrior": ["Warrior/Warrior_Idle.png", "Warrior/Warrior_Run.png", "Warrior/Warrior_Attack1.png"],
	"archer": ["Archer/Archer_Idle.png", "Archer/Archer_Run.png", "Archer/Archer_Shoot.png"],
	"monk": ["Monk/Idle.png", "Monk/Run.png", "Monk/Heal.png"],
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

static func role_for(id: StringName, archetype: StringName, mounted: bool = false) -> String:
	if mounted or archetype == &"cavalry":
		return "mounted_archer" if archetype == &"ranged" else "mounted"
	if id == &"pyre_lobber":
		return "tnt"
	if id == &"mira_lampbearer":
		return "torch"
	match archetype:
		&"builder":
			return "pawn"
		&"melee":
			if id in [&"pit_reaver", &"berserkskin", &"hammerwright", &"tooth_and_claw"]:
				return "lancer"
			return "warrior"
		&"ranged":
			return "archer"
		&"hero":
			if id == &"kazran":
				return "" # Distinct axe hero retains the existing model.
			if id in [&"master_oran", &"aldorr_keeper", &"master_korrin", &"elder_yarra"]:
				return "monk"
			if id == &"lance_orin":
				return "lancer"
			return "warrior"
	return ""


static func _bundled_frames(role: String, team: int) -> SpriteFrames:
	if not [1, 2].has(team):
		return null
	var old_role: String = role
	if role in ["lancer", "monk", ""]:
		old_role = "warrior"
	if old_role not in ["pawn", "warrior", "archer", "torch", "tnt"]:
		return null
	var color_name: String = "blue" if team == 1 else "red"
	var key: String = "cc0/%s/%s" % [role, color_name]
	if _cache.has(key):
		return _cache[key] as SpriteFrames
	var path: String = "res://assets/tiny_swords_cc0/units/%s_%s.png" % [old_role, color_name]
	if not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path) as Texture2D
	if sheet == null or sheet.get_width() < 1152 or sheet.get_height() < 576:
		return null
	var rows: Dictionary = {"idle": [0, 6], "walk": [1, 6], "attack": [2, 6]}
	if old_role == "warrior":
		rows.merge({"attack_up": [6, 6], "attack_down": [4, 6], "attack_up_right": [2, 6], "attack_down_right": [3, 6]})
	elif old_role == "archer":
		rows["attack"] = [4, 8]
		rows.merge({"attack_up": [2, 8], "attack_down": [6, 8], "attack_up_right": [3, 8], "attack_down_right": [5, 8]})
	elif old_role == "torch":
		rows["idle"] = [0, 7]
		rows.merge({"attack_down": [3, 6], "attack_up": [4, 6]})
	elif old_role == "tnt":
		rows["attack"] = [2, 7]
	elif old_role == "pawn":
		rows.merge({"idle_pickaxe": [0, 6], "walk_pickaxe": [1, 6], "attack_pickaxe": [2, 6], "idle_gold": [4, 6], "walk_gold": [5, 6]})
	var result := SpriteFrames.new()
	result.remove_animation(&"default")
	for name_key in rows:
		var info: Array = rows[name_key]
		var row: int = int(info[0])
		var count: int = int(info[1])
		if (row + 1) * 192 > sheet.get_height() or count * 192 > sheet.get_width():
			continue
		var animation: StringName = StringName(name_key)
		result.add_animation(animation)
		result.set_animation_speed(animation, 10.0)
		result.set_animation_loop(animation, not String(name_key).begins_with("attack"))
		for col in range(count):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(col * 192, row * 192, 192, 192)
			atlas.filter_clip = true
			result.add_frame(animation, atlas)
	_cache[key] = result
	return result


## Presentation proportions only; do not change body radius or combat.
static func silhouette_scale_2d(archetype: StringName, hp: int, role: String) -> Vector2:
	if role in ["mounted", "mounted_archer"]:
		return Vector2.ONE
	if archetype == &"hero":
		return Vector2(1.06, 1.16) if hp >= 400 else Vector2(0.96, 1.10)
	if archetype == &"melee" and hp >= 85:
		return Vector2(1.12, 1.04)
	if archetype == &"ranged":
		return Vector2(0.92, 1.02)
	return Vector2.ONE


static func portrait_for(frames: SpriteFrames) -> Texture2D:
	if frames == null or not frames.has_animation(&"idle") or frames.get_frame_count(&"idle") == 0:
		return null
	var original: Texture2D = frames.get_frame_texture(&"idle", 0)
	if original == null:
		return null
	var pixels: Image
	if original is AtlasTexture:
		var atlas: AtlasTexture = original as AtlasTexture
		pixels = atlas.atlas.get_image()
		if pixels != null:
			if pixels.is_compressed():
				pixels.decompress()
			pixels = pixels.get_region(Rect2i(atlas.region))
	else:
		pixels = original.get_image()
	if pixels == null:
		return original
	if pixels.is_compressed():
		pixels.decompress()
	var bounds: Rect2i = pixels.get_used_rect()
	if not bounds.has_area():
		return original
	return ImageTexture.create_from_image(pixels.get_region(bounds))


static func frames_for(role: String, team: int) -> SpriteFrames:
	var bundled: SpriteFrames = _bundled_frames(role, team)
	if bundled != null:
		return bundled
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
	return frames


static func make(role: String, team: int, hero: bool = false) -> AnimatedSprite3D:
	var frames: SpriteFrames = frames_for(role, team)
	if frames == null:
		return null
	var sprite := AnimatedSprite3D.new()
	sprite.name = "TinySwordsVisual"
	sprite.sprite_frames = frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.shaded = false
	sprite.pixel_size = 0.022 * (1.20 if hero else 1.0)
	# Body feet sit about 40px below the center in both sheet formats.
	# Positive Sprite3D offsets move the artwork up; don't add a second
	# 64px displacement just because the lancer sheet is wider.
	sprite.offset.y = 40.0
	sprite.position.y = 0.06
	if hero:
		var emblem := Label3D.new()
		emblem.name = "HeroMarker"
		emblem.text = "★"
		emblem.font_size = 32
		emblem.pixel_size = 0.018
		emblem.modulate = Color(1.0, 0.78, 0.24)
		emblem.outline_size = 6
		emblem.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		emblem.position.y = 2.85
		sprite.add_child(emblem)
	sprite.set_meta("tiny_role", role)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.play(&"idle")
	return sprite
