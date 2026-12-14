extends RefCounted
## Only displays actual healing; does not grant health or change timing.
const ROOT := "res://assets/tiny_swords_local/Units/"
const EFFECT_NAME := "TinySwordsHealFx"
static var _cache: Dictionary = {}

static func spawn(unit: Node3D, team: int) -> void:
	if not is_instance_valid(unit) or not unit.is_inside_tree() or not [1, 2].has(team):
		return
	# Coalesce overlapping aura heals rather than stacking dozens of sprites.
	if unit.has_node(EFFECT_NAME):
		return
	var frames: SpriteFrames = _cache.get(team) as SpriteFrames
	if frames == null:
		var team_name: String = "Blue" if team == 1 else "Red"
		var path: String = ROOT + team_name + " Units/Monk/Heal_Effect.png"
		if not ResourceLoader.exists(path):
			return
		var sheet: Texture2D = load(path) as Texture2D
		if sheet == null or sheet.get_height() != 192 or sheet.get_width() % 192 != 0:
			return
		frames = SpriteFrames.new()
		frames.set_animation_loop(&"default", false)
		frames.set_animation_speed(&"default", 10.0)
		for x in range(0, sheet.get_width(), 192):
			var frame := AtlasTexture.new()
			frame.atlas = sheet
			frame.region = Rect2(x, 0, 192, 192)
			frame.filter_clip = true
			frames.add_frame(&"default", frame)
		_cache[team] = frames
	var fx := AnimatedSprite3D.new()
	fx.name = EFFECT_NAME
	fx.sprite_frames = frames
	fx.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fx.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	fx.shaded = false
	fx.pixel_size = 0.025
	fx.position.y = 1.2
	fx.animation_finished.connect(fx.queue_free)
	unit.add_child(fx)
	fx.play(&"default")
