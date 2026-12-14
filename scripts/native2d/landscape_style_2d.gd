extends Node2D
## Climate-specific, static surface details. This is not navigation terrain.
const PROFILES := {
	"forest": {"ground": Color("#f2f7e4"), "shadow": Color(0.08, 0.13, 0.09, 0.24), "detail": Color(0.71, 0.78, 0.45, 0.22), "direction": Vector2(0.75, 0.38)},
	"lowland": {"ground": Color("#fff5db"), "shadow": Color(0.14, 0.13, 0.07, 0.22), "detail": Color(0.85, 0.78, 0.48, 0.25), "direction": Vector2(0.60, 0.32)},
	"marsh": {"ground": Color("#dce9e1"), "shadow": Color(0.04, 0.12, 0.13, 0.24), "detail": Color(0.57, 0.69, 0.54, 0.22), "direction": Vector2(0.40, 0.28)},
	"oceanic": {"ground": Color("#e8f4ff"), "shadow": Color(0.08, 0.15, 0.20, 0.22), "detail": Color(0.75, 0.83, 0.72, 0.24), "direction": Vector2(0.65, 0.30)},
	"ash": {"ground": Color("#f7e2e0"), "shadow": Color(0.14, 0.06, 0.12, 0.30), "detail": Color(0.88, 0.64, 0.45, 0.22), "direction": Vector2(0.90, 0.40)},
	"desert": {"ground": Color("#fff1c9"), "shadow": Color(0.21, 0.13, 0.06, 0.25), "detail": Color(0.98, 0.85, 0.57, 0.26), "direction": Vector2(0.95, 0.45)},
	"glacier": {"ground": Color("#e0f3ff"), "shadow": Color(0.12, 0.24, 0.38, 0.22), "detail": Color(0.95, 0.99, 1.0, 0.45), "direction": Vector2(0.85, 0.40)},
	"alpine": {"ground": Color("#e8f2fa"), "shadow": Color(0.10, 0.17, 0.25, 0.26), "detail": Color(0.76, 0.82, 0.72, 0.24), "direction": Vector2(0.75, 0.38)},
}
const MAX_DETAILS: int = 480
var profile: Dictionary = {}
var details: Array[Vector3] = []
const DECOR_PATHS := [
	"res://assets/tiny_swords_cc0/terrain/deco_01.png",
	"res://assets/tiny_swords_cc0/terrain/deco_08.png",
	"res://assets/tiny_swords_cc0/terrain/deco_16.png",
]
var decor_textures: Array[Texture2D] = []
var decor_marks: Array[Vector3] = []
var climate: String = "forest"


static func profile_for(id: String) -> Dictionary:
	return PROFILES.get(id, PROFILES["forest"]).duplicate()


func setup(id: String, extent_pixels: Vector2, map_seed: int) -> void:
	climate = id
	profile = profile_for(id)
	details.clear()
	decor_marks.clear()
	decor_textures.clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for path in DECOR_PATHS:
		if ResourceLoader.exists(path):
			var texture := load(path) as Texture2D
			if texture != null:
				decor_textures.append(texture)
	z_index = -8
	if not extent_pixels.is_finite() or extent_pixels.x <= 0.0 or extent_pixels.y <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed ^ 0x61B3
	var count: int = clampi(roundi(extent_pixels.x * extent_pixels.y / 36000.0), 16, MAX_DETAILS)
	for i in range(count):
		details.append(Vector3(rng.randf_range(-extent_pixels.x * 0.49, extent_pixels.x * 0.49), rng.randf_range(-extent_pixels.y * 0.49, extent_pixels.y * 0.49), rng.randf_range(0.7, 1.4)))
	# Cluster decorative art rather than covering the entire map uniformly.
	# This RNG is independent of simulation and navigation.
	if climate in ["forest", "lowland", "marsh", "oceanic"] and not decor_textures.is_empty():
		var bounds := extent_pixels * 0.46
		for i in range(mini(floori(float(count) / 8.0), 48)):
			var center := Vector2(rng.randf_range(-bounds.x, bounds.x), rng.randf_range(-bounds.y, bounds.y))
			for j in range(rng.randi_range(2, 5)):
				var at := center + Vector2.from_angle(rng.randf_range(0.0, TAU)) * rng.randf_range(12.0, 55.0)
				if absf(at.x) < bounds.x and absf(at.y) < bounds.y:
					decor_marks.append(Vector3(at.x, at.y, float(rng.randi_range(0, decor_textures.size() - 1))))
	queue_redraw()


func _draw() -> void:
	if profile.is_empty():
		return
	for mark in decor_marks:
		var texture: Texture2D = decor_textures[int(mark.z)]
		var dimensions: Vector2 = texture.get_size()
		var display_size: Vector2 = dimensions * (24.0 / maxf(dimensions.x, dimensions.y))
		var at := Vector2(mark.x, mark.y)
		draw_texture_rect(texture, Rect2(at - display_size * 0.5, display_size), false, Color(1.0, 1.0, 1.0, 0.82))
	var tint: Color = profile.detail
	for mark in details:
		var at := Vector2(mark.x, mark.y)
		var scale_value: float = mark.z
		match climate:
			"forest", "lowland", "marsh":
				for side in [-1.0, 0.0, 1.0]:
					draw_line(at, at + Vector2(side * 5.0, -7.0 + absf(side) * 2.0) * scale_value, tint, 1.5)
			"desert", "oceanic":
				draw_line(at, at + Vector2(16.0, 2.0) * scale_value, tint, 2.0)
				draw_line(at + Vector2(4, 5), at + Vector2(12, 6) * scale_value, tint, 1.5)
			"glacier", "alpine":
				draw_line(at + Vector2(-4, 2) * scale_value, at + Vector2(5, -3) * scale_value, tint, 2.0)
				draw_circle(at + Vector2(6, 4), 1.5 * scale_value, tint)
			_:
				draw_circle(at, 2.5 * scale_value, tint)
				draw_circle(at + Vector2(7, -2), 1.4 * scale_value, tint)
