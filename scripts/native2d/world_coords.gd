extends RefCounted
## Simulation distances stay in original map units; Godot 2D physics uses pixels.
## Only import/export compatibility uses the legacy three-component map format.
const PIXELS_PER_UNIT: float = 32.0

static func from_map_position(value: Variant) -> Vector2:
	if value is Array and value.size() >= 3:
		return Vector2(float(value[0]), float(value[2]))
	return Vector2.ZERO

static func to_pixels(pos: Vector2) -> Vector2:
	return pos * PIXELS_PER_UNIT

static func to_world(pos: Vector2) -> Vector2:
	return pos / PIXELS_PER_UNIT

static func to_legacy(pos: Vector2) -> Vector3:
	return Vector3(pos.x, 0.0, pos.y)

static func from_legacy(pos: Vector3) -> Vector2:
	return Vector2(pos.x, pos.z)
