extends Node2D
## Bounded batched cosmetic particles. Never owns simulation state or RNG.
const LIMIT: int = 192
const STEP: float = 1.0 / 30.0
var particles: Array[Dictionary] = []
var climate: String = "forest"
var _clock: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(map_climate: String, seed_value: int) -> void:
	climate = map_climate
	_rng.seed = seed_value ^ 0x4A17
	z_index = 3


func surface_color() -> Color:
	match climate:
		"desert": return Color("#d8b87c")
		"glacier", "alpine": return Color("#d3e6ec")
		"ash": return Color("#a89ba9")
		"marsh": return Color("#96967d")
		"oceanic": return Color("#c4c9b3")
		_: return Color("#b7ad83")


func emit_at(at: Vector2, kind: StringName, count: int) -> int:
	if not at.is_finite():
		return 0
	var added: int = 0
	for i in range(clampi(count, 0, 24)):
		if particles.size() >= LIMIT:
			break
		var direction: Vector2 = Vector2.from_angle(_rng.randf_range(0.0, TAU))
		var life: float = _rng.randf_range(0.30, 0.62)
		var tint: Color = surface_color()
		var speed: float = _rng.randf_range(12.0, 38.0)
		var radius: float = _rng.randf_range(2.0, 5.0)
		if kind == &"rubble":
			tint = Color("#b1a18a") if i % 2 == 0 else Color("#716455")
			speed *= 2.3
			life *= 1.35
		elif kind == &"build":
			tint = Color("#e0c698")
			speed *= 0.7
		elif kind == &"weather":
			speed = _rng.randf_range(8.0, 22.0)
			direction = Vector2(0.65, 0.75)
			life = _rng.randf_range(1.2, 2.0)
			radius = _rng.randf_range(1.0, 2.5)
		particles.append({"at": at + direction * 5.0, "velocity": direction * speed + Vector2(0, -12), "life": life, "total": life, "radius": radius, "tint": tint, "kind": kind})
		added += 1
	return added


func tick_particles(delta: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		p.life -= delta
		if float(p.life) <= 0.0:
			particles.remove_at(i)
			continue
		p.at += p.velocity * delta
		if p.kind == &"rubble":
			p.velocity += Vector2(0, 120.0) * delta
		else:
			p.velocity *= maxf(0.0, 1.0 - delta * 1.8)
	queue_redraw()


func _process(delta: float) -> void:
	if particles.is_empty():
		return
	_clock += delta
	if _clock >= STEP:
		var step: float = _clock
		_clock = 0.0
		tick_particles(step)


func _draw() -> void:
	for p in particles:
		var ratio: float = clampf(float(p.life) / float(p.total), 0.0, 1.0)
		var tint: Color = p.tint
		tint.a = ratio * (0.8 if p.kind == &"rubble" else 0.42)
		var radius: float = float(p.radius)
		var at: Vector2 = p.at
		if p.kind == &"rubble":
			draw_rect(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), tint)
		else:
			draw_circle(at, radius * (1.0 + (1.0 - ratio) * 0.7), tint)
