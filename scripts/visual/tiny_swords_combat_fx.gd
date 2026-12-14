extends RefCounted
## Disposable cosmetics. Never add physics, gameplay groups or simulation timers.
const ROOT := "res://assets/tiny_swords_local/"
const SHEETS := {
	&"hit": ["Explosion_01.png", 192, 20.0],
	&"blast": ["Explosion_02.png", 192, 15.0],
	&"dust": ["Dust_02.png", 64, 14.0],
	&"fire": ["Fire_03.png", 64, 12.0],
}
const CORPSE_REGIONS := {
	"pawn": Rect2(69, 64, 52, 71),
	"warrior": Rect2(62, 48, 79, 89),
	"archer": Rect2(58, 48, 70, 88),
	"lancer": Rect2(115, 48, 69, 150),
	"monk": Rect2(67, 65, 58, 69),
	"mounted": Rect2(4, 0, 88, 77),
	"mounted_archer": Rect2(4, 0, 88, 77),
}
static var _cache: Dictionary = {}

static func enabled() -> bool:
	return DisplayServer.get_name().to_lower() != "headless"


static func frames_for(kind: StringName) -> SpriteFrames:
	if _cache.has(kind):
		return _cache[kind] as SpriteFrames
	if not SHEETS.has(kind):
		return null
	var spec: Array = SHEETS[kind]
	var path: String = ROOT + "Particle FX/" + String(spec[0])
	if not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path) as Texture2D
	var size: int = int(spec[1])
	if sheet == null or sheet.get_height() != size or sheet.get_width() % size != 0:
		return null
	var frames := SpriteFrames.new()
	frames.set_animation_loop(&"default", false)
	frames.set_animation_speed(&"default", float(spec[2]))
	for x in range(0, sheet.get_width(), size):
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		frame.region = Rect2(x, 0, size, size)
		frame.filter_clip = true
		frames.add_frame(&"default", frame)
	_cache[kind] = frames
	return frames


static func spawn(parent: Node, at: Vector3, kind: StringName, pixel_size: float) -> bool:
	if not enabled() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return false
	var frames: SpriteFrames = frames_for(kind)
	if frames == null:
		return false
	var fx := AnimatedSprite3D.new()
	fx.name = "TinySwordsParticle"
	fx.sprite_frames = frames
	fx.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fx.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.shaded = false
	fx.pixel_size = pixel_size
	fx.animation_finished.connect(fx.queue_free)
	parent.add_child(fx)
	fx.global_position = at
	fx.play(&"default")
	return true


static func corpse_visual(corpse: Node3D, source: AnimatedSprite3D) -> void:
	if not enabled() or not is_instance_valid(source) or not is_instance_valid(corpse):
		return
	var role: String = String(source.get_meta("tiny_role", ""))
	if not CORPSE_REGIONS.has(role) or not source.sprite_frames.has_animation(&"idle"):
		return
	var idle: Texture2D = source.sprite_frames.get_frame_texture(&"idle", 0)
	if idle == null:
		return
	var camera: Camera3D = corpse.get_viewport().get_camera_3d()
	if camera == null:
		return
	var crop: Rect2 = CORPSE_REGIONS[role]
	var tex := AtlasTexture.new()
	if idle is AtlasTexture:
		if idle.atlas == null:
			return
		tex.atlas = idle.atlas
		tex.region = Rect2(idle.region.position + crop.position, crop.size)
	else:
		tex.atlas = idle
		tex.region = crop
	tex.filter_clip = true
	var pivot := Node3D.new()
	pivot.name = "FallenUnitVisual"
	corpse.add_child(pivot)
	pivot.global_transform.basis = camera.global_transform.basis.orthonormalized()
	pivot.position.y += 0.12
	var sprite := Sprite3D.new()
	sprite.texture = tex
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.shaded = false
	sprite.pixel_size = source.pixel_size
	sprite.flip_h = source.flip_h
	sprite.offset.y = crop.size.y * 0.5
	pivot.add_child(sprite)
	var fall_angle: float = PI * 0.5 if source.flip_h else -PI * 0.5
	var tween := pivot.create_tween()
	tween.tween_property(sprite, "rotation:z", fall_angle, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(sprite, "modulate", Color(0.72, 0.72, 0.72, 1.0), 0.15)
	# Keep the visual brief; the original 45s gameplay corpse is untouched.
	tween.tween_interval(3.5)
	tween.tween_property(sprite, "modulate:a", 0.0, 0.45)
	tween.tween_callback(pivot.queue_free)


static func building_collapse(parent: Node, at: Vector3, footprint: Vector2, source: Sprite3D) -> void:
	if not enabled() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var size: float = maxf(footprint.x, footprint.y)
	if is_instance_valid(source) and source.texture != null:
		var ruin := Sprite3D.new()
		ruin.name = "CollapsingBuildingVisual"
		ruin.texture = source.texture
		ruin.offset = source.offset
		ruin.pixel_size = source.pixel_size
		ruin.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ruin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ruin.shaded = false
		ruin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(ruin)
		ruin.global_position = source.global_position
		var tween := ruin.create_tween().set_parallel(true)
		tween.tween_property(ruin, "scale", Vector3(1.0, 0.04, 1.0), 0.65)
		tween.tween_property(ruin, "modulate", Color(0.55, 0.45, 0.36, 0.0), 0.65)
		tween.chain().tween_callback(ruin.queue_free)
	spawn(parent, at + Vector3(0.0, 1.3, 0.0), &"blast", maxf(size / 106.0, 0.025))
	for offset in [Vector3(-0.28, 0.35, 0.12), Vector3(0.28, 0.35, -0.12), Vector3(0.0, 0.35, 0.28)]:
		spawn(parent, at + Vector3(offset.x * size, offset.y, offset.z * size), &"dust", maxf(size / 62.0, 0.025))
