extends Node2D
## A non-colliding, consumable corpse record, independent of the dead actor.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const LIFETIME := 45.0
var time_left: float = LIFETIME
var consumed: bool = false
var _has_art: bool = false
var _tint: Color = Color("#69676f")

func setup(dead_unit: Node2D, source: AnimatedSprite2D) -> void:
	set_meta("unit_id", dead_unit.unit_id)
	set_meta("team", dead_unit.team)
	set_meta("faction", dead_unit.get_faction_id())
	position = dead_unit.global_position
	_tint = Color("#55729a") if dead_unit.team == GameState.human_team else Color("#966361")
	# Freeze the actual visible animation frame and animate a short fall.
	# This does not extend the actor lifetime or change corpse consumption.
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
				var angle: float = PI * 0.5 if source.flip_h else -PI * 0.5
				add_child(fallen)
				_has_art = true
				if DisplayServer.get_name().to_lower() == "headless":
					fallen.rotation = angle
					fallen.modulate = Color(0.72, 0.72, 0.72, 0.85)
				else:
					# Setup runs before the corpse enters the tree.
					_finish_fall.call_deferred(fallen, angle)


func _finish_fall(fallen: Sprite2D, angle: float) -> void:
	if not is_instance_valid(fallen) or consumed or not is_inside_tree():
		return
	var tween := fallen.create_tween().set_parallel(true)
	tween.tween_property(fallen, "rotation", angle, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(fallen, "modulate", Color(0.72, 0.72, 0.72, 0.85), 0.24)

func _ready() -> void:
	z_index = -1
	add_to_group("corpses")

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
	# Small readable fallen silhouette when the optional sprite pack is absent.
	draw_rect(Rect2(-14, -5, 24, 10), _tint)
	draw_rect(Rect2(-14, -5, 24, 10), Color("#37353c"), false, 2)
	draw_circle(Vector2(14, 0), 6, Color("#a99a86"))
