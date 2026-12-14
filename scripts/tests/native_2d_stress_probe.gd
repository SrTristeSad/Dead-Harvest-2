extends Node
## Real native actors, fixed physics-frame workload, no graphical FPS claims.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const UnitBody := preload("res://scripts/native2d/unit_2d.gd")
const PAIRS := 100
const FRAMES := 180
var failures: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	MapSession.clear()
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	await get_tree().physics_frame
	var human: int = GameState.human_team
	var enemy: int = GameState.ai_team
	var memory_before: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var units: Array[Node] = []
	var initial: Dictionary = {}
	var starts: Dictionary = {}
	var pairs: int = 0
	# Place opposed units in accessible adjacent cells. Space pairs apart so
	# local steering, acquisition and simultaneous combat all run normally.
	for y in range(-48, 49, 5):
		for x in range(-48, 49, 5):
			if pairs >= PAIRS:
				break
			var a := Vector2(x, y)
			var b: Vector2 = a + Vector2(2, 0)
			if not NavSystem.has_line_of_sight_2d(a, b):
				continue
			var left: Node = world.spawn_unit_2d(&"thornblade", human, a)
			var right: Node = world.spawn_unit_2d(&"drudge", enemy, b)
			if not is_instance_valid(left) or not is_instance_valid(right):
				_expect(false, "Stress units spawn")
				continue
			for actor in [left, right]:
				units.append(actor)
				initial[actor.get_instance_id()] = actor.hp
				starts[actor.get_instance_id()] = actor.world_position_2d()
			left.attack_move_to_2d(b)
			right.attack_move_to_2d(a)
			pairs += 1
		if pairs >= PAIRS:
			break
	_expect(units.size() == PAIRS * 2, "Stress fixture contains 200 additional real units")
	var start_usec: int = Time.get_ticks_usec()
	var peak_physics_ms: float = 0.0
	var steady_samples: Array[float] = []
	var peak_memory: float = memory_before
	for tick in range(FRAMES):
		await get_tree().physics_frame
		var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		peak_physics_ms = maxf(peak_physics_ms, physics_ms)
		if tick >= 10:
			steady_samples.append(physics_ms)
		peak_memory = maxf(peak_memory, Performance.get_monitor(Performance.MEMORY_STATIC))
	var elapsed_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
	var changed: int = 0
	var moved: int = 0
	var alive: int = 0
	for actor in units:
		if not is_instance_valid(actor) or actor.dead:
			changed += 1
			continue
		alive += 1
		var id: int = actor.get_instance_id()
		if actor.hp < int(initial[id]):
			changed += 1
		if actor.world_position_2d().distance_to(starts[id]) > 0.1:
			moved += 1
		_expect(actor.world_position_2d().is_finite(), "Stress actor has finite coordinates")
	_expect(changed > 0, "Real battle inflicts damage")
	_expect(moved > 0 or changed > PAIRS, "Combatants move or resolve close combat")
	_expect(GameState.match_active, "Large battle leaves match simulation active")
	print("[STRESS] actors=%d frames=%d survivors=%d damaged_or_dead=%d moved_alive=%d elapsed_ms=%.2f peak_physics_ms=%.3f static_memory_before_mib=%.2f peak_static_memory_mib=%.2f nodes=%d" % [units.size(), FRAMES, alive, changed, moved, elapsed_ms, peak_physics_ms, memory_before / 1048576.0, peak_memory / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	steady_samples.sort()
	if not steady_samples.is_empty():
		var mid: int = floori(float(steady_samples.size() - 1) * 0.5)
		var p95: int = floori(float(steady_samples.size() - 1) * 0.95)
		print("[STRESS STEADY] samples=%d median_monitor_ms=%.3f p95_monitor_ms=%.3f max_monitor_ms=%.3f warmup_frames=10" % [steady_samples.size(), steady_samples[mid], steady_samples[p95], steady_samples[-1]])
	print("[STRESS NAV] ", NavSystem.grid.path_stats())
	# Verify visual suspension independent of the optional art pack.
	var sample: Node = world.spawn_unit_2d(&"thornblade", human, Vector2(-55, 55))
	if not is_instance_valid(sample._sprite):
		var sprite := AnimatedSprite2D.new()
		var frames := SpriteFrames.new()
		var texture := GradientTexture2D.new()
		texture.gradient = Gradient.new()
		for animation in [&"idle", &"walk", &"attack"]:
			frames.add_animation(animation)
			frames.add_frame(animation, texture)
		sprite.sprite_frames = frames
		sample.add_child(sprite)
		sample._sprite = sprite
	sample._set_animation_suspended(false)
	sample._play_animation(&"idle")
	sample._set_animation_suspended(true)
	_expect(not sample._sprite.is_playing(), "Suspension pauses sprite")
	sample._play_animation(&"walk")
	_expect(sample._requested_animation == &"walk" and not sample._sprite.is_playing(), "Offscreen animation changes are remembered without playback")
	sample.move_to_2d(Vector2(-55, 50))
	_expect(sample.state == UnitBody.STATE_MOVE, "Suspended visuals do not block movement orders")
	sample._set_animation_suspended(false)
	_expect(sample._sprite.is_playing() and sample._sprite.animation == &"walk", "Resuming restores requested animation")
	if failures == 0:
		print("[PASS] native 2D real army stress probe")
	get_tree().quit(0 if failures == 0 else 1)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
