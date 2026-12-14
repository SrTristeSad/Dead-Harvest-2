extends Node
const Mount := preload("res://scripts/visual/original_mounted_pixel_art.gd")
const Units := preload("res://scripts/visual/tiny_swords_unit.gd")
var failures: int = 0


func _ready() -> void:
	var blue: Image = Mount.render_frame("horse", 1, false, false, &"idle", 0)
	var red: Image = Mount.render_frame("horse", 2, false, false, &"idle", 0)
	var walking: Image = Mount.render_frame("horse", 1, false, false, &"walk", 1)
	_expect(blue.get_size() == Vector2i(96, 88), "Original sprite frame dimensions")
	_expect(blue.get_used_rect().has_area(), "Mount is not blank")
	_expect(blue.get_pixel(0, 0).a == 0.0, "Transparent background")
	_expect(blue.get_data() != red.get_data(), "Team colors differ")
	_expect(blue.get_data() != walking.get_data(), "Walking frame differs")
	for profile in ["boar", "stag", "wolf", "spectral", "mechanical"]:
		var art: Image = Mount.render_frame(profile, 1, false, false, &"idle", 0)
		_expect(art.get_used_rect().has_area() and art.get_data() != blue.get_data(), "Distinct mount: %s" % profile)
	var bow: Image = Mount.render_frame("horse", 1, true, false, &"attack", 2)
	_expect(bow.get_data() != blue.get_data(), "Mounted archer attack art")
	_expect(Units.role_for(&"lance_knight", &"cavalry") == "mounted", "Cavalry maps to mounted sprite")
	_expect(Units.role_for(&"horse_archer", &"ranged", true) == "mounted_archer", "Mounted ranged remains mounted")
	_expect(Units.role_for(&"master_oran", &"hero") == "monk", "Support hero visual")
	_expect(Units.role_for(&"kazran", &"hero") == "", "Axe hero retains fallback")
	var frames: SpriteFrames = Mount.frames_for(&"lance_knight", 1, false, false)
	_expect(frames.get_frame_count(&"walk") == 6, "Six walk frames")
	_expect(frames.get_frame_count(&"attack") == 4, "Four attack frames")
	_expect(not frames.get_animation_loop(&"attack"), "Attack does not loop")
	_expect(frames == Mount.frames_for(&"lance_knight", 1, false, false), "Frames cached")
	if failures == 0:
		print("[PASS] RTS2D original mounted art probe")
	get_tree().quit(0 if failures == 0 else 1)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
