extends Node2D
## A non-colliding, consumable corpse record, independent of the dead actor.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const LIFETIME := 45.0
var time_left: float = LIFETIME
var consumed: bool = false
var _has_art: bool = false
var _authored_death: AnimatedSprite2D
var _mounted: bool = false
var _hero: bool = false
var _fall_direction: float = 1.0
var _tint: Color = Color("#69676f")

func setup(dead_unit: Node2D, source: AnimatedSprite2D) -> void:
	set_meta("unit_id", dead_unit.unit_id)
	set_meta("team", dead_unit.team)
	set_meta("faction", dead_unit.get_faction_id())
	position = dead_unit.global_position
	_mounted = dead_unit.get_archetype() == &"cavalry" or bool(dead_unit.data.get("mounted_visual", false))
	_hero = dead_unit.is_hero()
	if is_instance_valid(source):
		_mounted = _mounted or String(source.get_meta("role", "")) in ["mounted", "mounted_archer"]
		_fall_direction = 1.0 if source.flip_h else -1.0
	_tint = Color("#55729a") if dead_unit.team == GameState.human_team else Color("#966361")
	# Use the author's actual death sequence when the source has one.
	# The corpse remains immediately consumable; art has no simulation role.
	if _setup_authored_death(source):
		return
	# Other roles retain the visible-frame fall until their own death
	# spritesheets are supplied. No substitute unit animation.
	if is_instance_valid(source) and source.sprite_frames != null:
		var frames: SpriteFrames = source.sprite_frames
		var anim: StringName = source.animation
		if not frames.has_animation(anim) or frames.get_frame_count(anim) == 0:
			anim = &"idle"
		if frames.has_animation(anim) and frames.get_frame_count(anim) > 0:
			var index: int = clampi(source.frame, 0, frames.get_frame_count(anim) - 1)
			var tex: Texture2D = frames.get_frame_texture(anim, index)
			if tex != null:
				var fallen := Sprite2D.new()
				fallen.name = "FallenUnit"
				fallen.texture = tex
				fallen.material = source.material
				fallen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				fallen.scale = source.scale
				fallen.flip_h = source.flip_h
				fallen.offset = source.offset
				fallen.flip_v = source.flip_v
				fallen.position = source.position
				fallen.centered = source.centered
				var angle: float = _fall_direction * (PI * 0.40 if _mounted else PI * 0.50)
				var landing: Vector2 = fallen.position + Vector2(_fall_direction * (10.0 if _mounted else 4.0), 3.0 if _mounted else 1.0)
				add_child(fallen)
				_has_art = true
				if DisplayServer.get_name().to_lower() == "headless":
					fallen.rotation = angle
					fallen.position = landing
					fallen.modulate = Color(0.72, 0.72, 0.72, 0.85)
				else:
					# Setup runs before the corpse enters the tree.
					_finish_fall.call_deferred(fallen, angle, landing)


func _setup_authored_death(source: AnimatedSprite2D) -> bool:
	if not is_instance_valid(source) or not source.get_meta("original_art", false):
		return false
	var frames: SpriteFrames = source.sprite_frames
	if frames == null or not frames.has_animation(&"death") or frames.get_frame_count(&"death") == 0 or frames.get_animation_loop(&"death"):
		return false
	var fallen := AnimatedSprite2D.new()
	fallen.name = "AuthoredDeath"
	fallen.sprite_frames = frames
	fallen.material = source.material
	fallen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fallen.scale = source.scale
	fallen.offset = source.offset
	fallen.position = source.position
	fallen.centered = source.centered
	fallen.flip_h = source.flip_h
	fallen.flip_v = source.flip_v
	fallen.animation = &"death"
	add_child(fallen)
	_authored_death = fallen
	_has_art = true
	if DisplayServer.get_name().to_lower() == "headless":
		# Headless tests and servers use the exact last supplied pose.
		fallen.frame = frames.get_frame_count(&"death") - 1
		fallen.modulate = Color(0.72, 0.72, 0.72, 0.85)
	else:
		fallen.animation_finished.connect(_settle_authored_death)
	return true


func _settle_authored_death() -> void:
	if is_instance_valid(_authored_death) and not consumed:
		_authored_death.modulate = Color(0.72, 0.72, 0.72, 0.85)


func _finish_fall(fallen: Sprite2D, angle: float, landing: Vector2) -> void:
	if not is_instance_valid(fallen) or consumed or not is_inside_tree():
		return
	# Mounted units have a heavier fall and a short visual slide.
	# Only the child sprite moves: the consumable corpse stays at the kill point.
	var duration: float = 0.38 if _mounted else (0.30 if _hero else 0.24)
	var tween := fallen.create_tween()
	tween.tween_property(fallen,"rotation",angle*0.16,0.055).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(fallen,"modulate",Color(0.90,0.88,0.84,1.0),0.055)
	tween.tween_property(fallen,"rotation",angle*1.04,duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(fallen,"position",landing,duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(fallen,"modulate",Color(0.72,0.72,0.72,0.85),duration)
	tween.tween_property(fallen,"rotation",angle,0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _ready() -> void:
	z_index = -1
	add_to_group("corpses")
	if is_instance_valid(_authored_death) and DisplayServer.get_name().to_lower() != "headless":
		_authored_death.play(&"death")

func world_position_2d() -> Vector2:
	return Coords.to_world(global_position)

func available() -> bool:
	return not consumed and time_left > 0.0 and not is_queued_for_deletion()

func consume() -> bool:
	if not available():
		return false
	consumed = true
	remove_from_group("corpses")
	hide()
	queue_free()
	return true

func _physics_process(delta: float) -> void:
	if GameState.match_active:
		tick_lifetime(delta)

func tick_lifetime(delta: float) -> void:
	if consumed:
		return
	time_left = maxf(0.0, time_left - delta)
	if time_left <= 0.0:
		consumed = true
		remove_from_group("corpses")
		hide()
		queue_free()
	elif time_left < 5.0:
		modulate.a = time_left / 5.0

func _draw() -> void:
	if _has_art:
		return
	# Small readable fallen silhouettes when no unit artwork exists.
	var shadow := Color(0.12,0.10,0.11,0.24)
	draw_set_transform(Vector2.ZERO,0.0,Vector2(1.0,0.42))
	draw_circle(Vector2.ZERO,26.0 if _mounted else 17.0,shadow)
	draw_set_transform(Vector2.ZERO)
	if _mounted:
		draw_colored_polygon(PackedVector2Array([Vector2(-25,-6),Vector2(-15,-12),Vector2(9,-10),Vector2(23,-3),Vector2(24,8),Vector2(-20,9)]),Color("#76604d"))
		draw_line(Vector2(-14,7),Vector2(-25,14),Color("#57463c"),4.0)
		draw_line(Vector2(10,7),Vector2(18,14),Color("#57463c"),4.0)
		draw_rect(Rect2(-9,-8,18,9),_tint.darkened(0.12))
	draw_rect(Rect2(-14,-5,24,10),_tint)
	draw_rect(Rect2(-14,-5,24,10),Color("#37353c"),false,2)
	draw_circle(Vector2(14,0),6,Color("#a99a86"))
	if _hero:
		draw_line(Vector2(-10,-7),Vector2(7,-7),Color("#cbb176"),2.0)
