extends Node
## Real native actors, fixed physics-frame workload, no graphical FPS claims.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const UnitBody := preload("res://scripts/native2d/unit_2d.gd")
const DEFAULT_ARMY_SIZE := 200
const SCALE_ARMY_SIZES := [400, 800]
const FRAMES := 180
var failures: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var army_size: int = DEFAULT_ARMY_SIZE
	var frame_count: int = FRAMES
	var fog_mode: bool = false
	var ai_mode: bool = false
	for arg in OS.get_cmdline_user_args():
		if arg == "--ai":
			ai_mode = true
			continue
		if arg == "--fog":
			fog_mode = true
			continue
		if arg == "--extended":
			frame_count = 720
			continue
		if not arg.begins_with("--army="):
			continue
		var requested: String = arg.trim_prefix("--army=")
		if not requested.is_valid_int() or int(requested) not in SCALE_ARMY_SIZES:
			push_error("Invalid scale probe army size: use 400 or 800")
			get_tree().quit(1)
			return
		army_size = int(requested)
	var pair_goal: int = army_size / 2
	var scale_mode: bool = army_size != DEFAULT_ARMY_SIZE
	if (frame_count != FRAMES or fog_mode or ai_mode) and not scale_mode:
		push_error("Extended/fog probe requires --army=400 or --army=800")
		get_tree().quit(1)
		return
	if ai_mode and (not fog_mode or frame_count == FRAMES):
		push_error("AI scale probe requires --extended --fog")
		get_tree().quit(1)
		return
	MapSession.clear()
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = ai_mode
	world.enable_fog = fog_mode
	add_child(world)
	var ai_orders: Dictionary = {}
	if ai_mode:
		CommandBus.command_applied.connect(func(command: Dictionary, result: Dictionary) -> void:
			if int(command.get("team", -1)) == GameState.ai_team and int(result.get("applied", 0)) > 0:
				var kind: String = String(command.get("kind", ""))
				ai_orders[kind] = int(ai_orders.get(kind, 0)) + 1
		)
	await get_tree().physics_frame
	var human: int = GameState.human_team
	var enemy: int = GameState.ai_team
	var memory_before: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var units: Array[Node] = []
	var initial: Dictionary = {}
	var starts: Dictionary = {}
	var pairs: int = 0
	# Keep the original 200-actor regression unchanged. Expanded tests
	# use two armed rosters, with the same spacing and actual map navigation.
	var anchors: Array[Vector2] = []
	if scale_mode:
		# Two checkerboard passes distribute both workloads across the
		# map instead of crowding one corner with the first 200 pairs.
		for parity in range(2):
			for row in range(25):
				for col in range(25):
					if (row + col) % 2 == parity:
						anchors.append(Vector2(-60 + col * 5, -60 + row * 5))
	else:
		for y in range(-48, 49, 5):
			for x in range(-48, 49, 5):
				anchors.append(Vector2(x, y))
	var opponent: StringName = &"pit_reaver" if scale_mode else &"drudge"
	for a in anchors:
		if pairs >= pair_goal:
			break
		var b: Vector2 = a + Vector2(2, 0)
		if not NavSystem.has_line_of_sight_2d(a, b):
			continue
		var left: Node = world.spawn_unit_2d(&"thornblade", human, a)
		var right: Node = world.spawn_unit_2d(opponent, enemy, b)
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
	_expect(units.size() == army_size, "Stress fixture contains %d additional real units" % army_size)
	if units.size() != army_size:
		get_tree().quit(1)
		return
	if fog_mode:
		_expect(is_instance_valid(world.fog), "Fog is active in scale probe")
		world.fog.update_visibility()
		_check_fog_snapshot(world.fog)
	if ai_mode:
		_expect(is_instance_valid(world.ai_controller), "Normal enemy strategy controller is active")
		_expect(world.ai_controller._native_base_threat() == _exhaustive_base_threat(enemy), "Optimized threat search matches original military defense rule")
	var start_usec: int = Time.get_ticks_usec()
	var peak_physics_ms: float = 0.0
	var steady_samples: Array[float] = []
	var peak_memory: float = memory_before
	for tick in range(frame_count):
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
	var damaged_by_side: Array[int] = [0, 0]
	for index in range(units.size()):
		var actor = units[index]
		if not is_instance_valid(actor) or actor.dead:
			changed += 1
			damaged_by_side[index % 2] += 1
			continue
		alive += 1
		var id: int = actor.get_instance_id()
		if actor.hp < int(initial[id]):
			changed += 1
			damaged_by_side[index % 2] += 1
		if actor.world_position_2d().distance_to(starts[id]) > 0.1:
			moved += 1
		_expect(actor.world_position_2d().is_finite(), "Stress actor has finite coordinates")
	_expect(changed > 0, "Real battle inflicts damage")
	_expect(moved > 0 or changed > pair_goal, "Combatants move or resolve close combat")
	if scale_mode:
		_expect(damaged_by_side[0] > 0 and damaged_by_side[1] > 0, "Both armed armies inflict and receive real combat damage")
		if frame_count > FRAMES:
			_expect(alive < units.size(), "Extended battle includes actual unit deaths and target release")
	_expect(GameState.match_active, "Large battle leaves match simulation active")
	print("[STRESS] actors=%d frames=%d survivors=%d damaged_or_dead=%d moved_alive=%d elapsed_ms=%.2f peak_physics_ms=%.3f static_memory_before_mib=%.2f peak_static_memory_mib=%.2f nodes=%d" % [units.size(), frame_count, alive, changed, moved, elapsed_ms, peak_physics_ms, memory_before / 1048576.0, peak_memory / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	steady_samples.sort()
	if not steady_samples.is_empty():
		var mid: int = floori(float(steady_samples.size() - 1) * 0.5)
		var p95: int = floori(float(steady_samples.size() - 1) * 0.95)
		print("[STRESS STEADY] samples=%d median_monitor_ms=%.3f p95_monitor_ms=%.3f max_monitor_ms=%.3f warmup_frames=10" % [steady_samples.size(), steady_samples[mid], steady_samples[p95], steady_samples[-1]])
	print("[STRESS NAV] ", NavSystem.grid.path_stats())
	if fog_mode:
		world.fog.update_visibility()
		_check_fog_snapshot(world.fog)
	if ai_mode:
		_expect(world.ai_controller._native_base_threat() == _exhaustive_base_threat(enemy), "Defense threat remains exact after mass combat")
		_expect(not ai_orders.is_empty(), "Strategic AI issued successful commands during battle")
		_expect(GameState.get_player(enemy).gold >= 0, "Strategic AI maintains nonnegative gold")
		print("[STRESS AI] commands=%s gold=%d surviving_units=%d" % [str(ai_orders), GameState.get_player(enemy).gold, GameState.get_player(enemy).units.size()])
	if scale_mode:
		# Separate fresh-process workloads from the local regression
		# fixtures below, which rely on the original sparse 200-unit map.
		print("[STRESS SCALE] actors=%d pairs=%d frames=%d human_damaged_or_dead=%d enemy_damaged_or_dead=%d wall_ms_per_frame=%.3f peak_static_memory_mib=%.2f" % [units.size(), pairs, frame_count, damaged_by_side[0], damaged_by_side[1], elapsed_ms / float(frame_count), peak_memory / 1048576.0])
		if failures == 0:
			if ai_mode:
				print("[PASS] native 2D AI fog scale probe: %d units / %d frames" % [army_size, frame_count])
			elif fog_mode:
				print("[PASS] native 2D fog scale probe: %d units / %d frames" % [army_size, frame_count])
			elif frame_count > FRAMES:
				print("[PASS] native 2D extended scale probe: %d units / %d frames" % [army_size, frame_count])
			else:
				print("[PASS] native 2D scale probe: %d additional armed units" % army_size)
		get_tree().quit(0 if failures == 0 else 1)
		return
	# Compare actual tower acquisition to the previous exhaustive scan.
	# Place equidistant targets on opposite sides of a spatial bucket.
	var tower_at := Vector2(48, 48)
	var tower = world.spawn_building_2d(&"tower", enemy, tower_at, true)
	var first = world.spawn_unit_2d(&"footguard", human, tower_at + Vector2(0, 1))
	var second = world.spawn_unit_2d(&"footguard", human, tower_at - Vector2(0, 1))
	var friendly = world.spawn_unit_2d(&"drudge", enemy, tower_at + Vector2(0.5, 0))
	var boundary = world.spawn_unit_2d(&"footguard", human, tower_at + Vector2(tower.get_effective_range(), 0))
	world.invalidate_unit_spatial_index()
	var expected: Node2D
	var closest: float = tower.get_effective_range()
	for actor in get_tree().get_nodes_in_group("team_%d" % human):
		if not is_instance_valid(actor) or actor.dead or not world.can_target_2d(enemy, actor):
			continue
		var distance: float = tower_at.distance_to(actor.world_position_2d())
		if distance < closest:
			closest = distance
			expected = actor
	var actual: Node2D = tower._tower_target_2d(world)
	var tower_candidates: int = world.unit_index.last_candidates
	_expect(expected == first and actual == expected, "Indexed tower preserves closest-target and original tie order")
	_expect(actual != friendly and actual != boundary, "Tower excludes allies and exact range boundary")
	_expect(tower_candidates < world.unit_index.indexed_count, "Tower considers local candidates rather than whole army")
	var first_hp: int = first.hp
	var second_hp: int = second.hp
	# Footguards receive their original Banner Discipline reduction,
	# including from themselves. Test effective damage, not raw damage.
	_expect(first._has_banner_discipline(), "Dardanor retains banner discipline under tower fire")
	var expected_damage: int = maxi(1, roundi(float(tower.get_effective_damage()) * UnitBody.BANNER_DISCIPLINE_DAMAGE_MULT))
	tower._tower_tick(0.016)
	_expect(first.hp == first_hp - expected_damage and second.hp == second_hp, "Indexed tower respects original effective damage")
	tower._tower_tick(0.016)
	_expect(first.hp == first_hp - expected_damage, "Tower cooldown remains unchanged")
	first.apply_damage(first.hp * 3)
	_expect(first.dead and tower._tower_target_2d(world) == second, "Dead targets are excluded immediately")
	second.apply_damage(second.hp * 3)
	_expect(tower._tower_target_2d(world) != boundary, "Strict range edge remains excluded")
	# Count living allies of the same type and preserve Houndar's exact
	# existing pack formula, including self exclusion and enemy filtering.
	var pack_at := Vector2(48, 30)
	var pack = world.spawn_unit_2d(&"tooth_and_claw", human, pack_at)
	var pack_ally = world.spawn_unit_2d(&"tooth_and_claw", human, pack_at + Vector2(2, 0))
	var pack_edge = world.spawn_unit_2d(&"tooth_and_claw", human, pack_at + Vector2(4, 0))
	var pack_enemy = world.spawn_unit_2d(&"tooth_and_claw", enemy, pack_at + Vector2(1, 0))
	var pack_far = world.spawn_unit_2d(&"tooth_and_claw", human, pack_at + Vector2(5, 0))
	world.invalidate_unit_spatial_index()
	_expect(pack._nearby_same_unit_count(4.0) == 3, "Same-unit count includes self and exact boundary, excludes enemies")
	_expect(is_equal_approx(pack._pack_damage_multiplier(), 1.2), "Pack bonus counts two nearby allied Houndar")
	_expect(world.unit_index.last_candidates < world.unit_index.indexed_count, "Pack bonus queries local candidates")
	pack_ally.apply_damage(pack_ally.hp)
	_expect(pack._nearby_same_unit_count(4.0) == 2 and is_equal_approx(pack._pack_damage_multiplier(), 1.1), "Dead pack member no longer contributes")
	pack_far.position = Coords.to_pixels(pack_at + Vector2(3, 0))
	world.invalidate_unit_spatial_index()
	_expect(is_equal_approx(pack._pack_damage_multiplier(), 1.2), "Repositioned ally restores pack bonus")
	var pack_candidates: int = world.unit_index.last_candidates
	# Area effects use exact current distances and stable traversal order.
	# Compare both teams with the exhaustive implementation, including
	# a remote center that is not the casting unit's current position.
	for center in [pack_at, tower_at, Vector2(-40, -40)]:
		for radius in [0.0, 4.0, 12.0, 999.0]:
			for owner in [human, enemy]:
				var exhaustive: Array = []
				for actor in get_tree().get_nodes_in_group("team_%d" % owner):
					if is_instance_valid(actor) and not actor.dead and actor.world_position_2d().distance_to(center) <= radius:
						exhaustive.append(actor)
				_expect(pack._units_in_radius(owner, center, radius) == exhaustive, "Indexed area query preserves exact membership and group order")
	pack._units_in_radius(human, pack_at, 4.0)
	var aura_candidates: int = world.unit_index.last_candidates
	_expect(aura_candidates < world.unit_index.indexed_count, "Local aura avoids full army traversal")
	print("[STRESS LOCAL] tower_candidates=%d total_indexed=%d pack_candidates=%d aura_candidates=%d" % [tower_candidates, world.unit_index.indexed_count, pack_candidates, aura_candidates])
	# Compare actual splash effects against the original exhaustive
	# center-distance rule, including immunity and primary-target exclusion.
	var splash_at := Vector2(48, 10)
	var splash_caster = world.spawn_unit_2d(&"axe_caster", human, splash_at + Vector2(-4, 0))
	var splash_primary = world.spawn_unit_2d(&"drudge", enemy, splash_at)
	var splash_near = world.spawn_unit_2d(&"drudge", enemy, splash_at + Vector2(1, 0))
	var splash_edge = world.spawn_unit_2d(&"drudge", enemy, splash_at + Vector2(0, 3))
	var splash_immune = world.spawn_unit_2d(&"drudge", enemy, splash_at + Vector2(-1, 0))
	var splash_outside = world.spawn_unit_2d(&"drudge", enemy, splash_at + Vector2(0, -4))
	var splash_ally = world.spawn_unit_2d(&"drudge", human, splash_at + Vector2(0, 1))
	var splash_tower = world.spawn_building_2d(&"tower", enemy, splash_at + Vector2(3, 0), true)
	var outside_tower = world.spawn_building_2d(&"tower", enemy, splash_at + Vector2(-4, 0), true)
	splash_immune.add_status_effect(&"ignore_splash", 1.0, 10.0)
	world.invalidate_unit_spatial_index()
	var splash_expected: Array = []
	var splash_health: Dictionary = {}
	for group in ["team_%d" % enemy, "buildings_team_%d" % enemy]:
		for actor in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(actor) or actor.dead or actor == splash_primary or actor.world_position_2d().distance_to(splash_at) > 3.0:
				continue
			if actor.has_method("is_native_rts_unit") and splash_caster._ignores_splash_damage(actor):
				continue
			splash_expected.append(actor)
			splash_health[actor] = actor.hp
	var unaffected: Array[Node] = [splash_primary, splash_immune, splash_outside, splash_ally, outside_tower]
	var unaffected_health: Dictionary = {}
	for actor in unaffected:
		unaffected_health[actor] = actor.hp
	var splash_result: Array = splash_caster._apply_area_damage(splash_at, 3.0, 5, splash_primary)
	_expect(splash_result == splash_expected and splash_result.has(splash_near) and splash_result.has(splash_edge) and splash_result.has(splash_tower), "Indexed splash matches original membership and effect order")
	for actor in splash_result:
		_expect(actor.hp < int(splash_health[actor]), "Area attack damages each eligible target")
	for actor in unaffected:
		_expect(actor.hp == int(unaffected_health[actor]), "Splash leaves excluded targets and outside building centers unchanged")
	var limited: Array = splash_caster._apply_limited_area_damage(splash_at, 3.0, 5, splash_primary, 1)
	_expect(limited == [splash_near], "Limited cleave preserves nearest eligible target and hit limit")
	# Remote single-target power searches retain unit/building order,
	# visibility and the original strict distance threshold.
	for center in [splash_at, splash_at + Vector2(2, 0), splash_at + Vector2(12, 0)]:
		for radius in [0.0, 1.0, 4.0, 999.0]:
			var nearest: Node
			var distance: float = radius + 0.0001
			for group in ["team_%d" % enemy, "buildings_team_%d" % enemy]:
				for actor in get_tree().get_nodes_in_group(group):
					if not is_instance_valid(actor) or actor.dead or not world.can_target_2d(human, actor):
						continue
					var d: float = center.distance_to(actor.world_position_2d())
					if d < distance:
						distance = d
						nearest = actor
			_expect(splash_caster._nearest_enemy_at(center, radius) == nearest, "Indexed power targeting matches exhaustive search")
	var immune_hp: int = splash_immune.hp
	splash_caster._apply_hammerfall_2d(splash_at, 1.0, 5)
	_expect(splash_immune.hp < immune_hp, "Hammerfall remains direct damage against splash-immune units")
	# The line uses a rectangular hit region, including the far corner
	# outside the radius of the length alone.
	var line_at := Vector2(40, -10)
	var line_caster = world.spawn_unit_2d(&"axe_caster", human, line_at)
	var line_corner = world.spawn_unit_2d(&"drudge", enemy, line_at + Vector2(6, 2))
	var line_outside = world.spawn_unit_2d(&"drudge", enemy, line_at + Vector2(6, 3))
	var line_behind = world.spawn_unit_2d(&"drudge", enemy, line_at + Vector2(-1, 0))
	var line_tower = world.spawn_building_2d(&"tower", enemy, line_at + Vector2(4, 0), true)
	world.invalidate_unit_spatial_index()
	var corner_hp: int = line_corner.hp
	var side_hp: int = line_outside.hp
	var behind_hp: int = line_behind.hp
	var line_tower_hp: int = line_tower.hp
	line_caster._apply_strike_line_2d(line_at + Vector2(6, 0), 6.0, 5, {"line_width": 2.0})
	_expect(line_corner.hp < corner_hp, "Line strike includes far rectangular corner")
	_expect(line_outside.hp == side_hp and line_behind.hp == behind_hp and line_tower.hp == line_tower_hp, "Line excludes lateral, rear and building targets")
	# Reaping Tithe retains both-team behavior and recipient-specific reach.
	var reap_at := Vector2(-45, 45)
	var ashen_near = world.spawn_unit_2d(&"husk_bearer", human, reap_at + Vector2(12, 0))
	var ashen_surge = world.spawn_unit_2d(&"husk_bearer", enemy, reap_at + Vector2(18, 0))
	var ashen_far = world.spawn_unit_2d(&"husk_bearer", enemy, reap_at + Vector2(13, 0))
	for actor in [ashen_near, ashen_surge, ashen_far]:
		actor.hp = actor.max_hp - 20
	ashen_surge.add_status_effect(&"reaping_surge", 1.0, 10.0)
	world.invalidate_unit_spatial_index()
	splash_caster._apply_reaping_tithe_2d(reap_at)
	_expect(ashen_near.hp == ashen_near.max_hp - 20 + maxi(1, roundi(float(ashen_near.max_hp) * UnitBody.REAPING_TITHE_HEAL_RATIO)), "Ashen ally heals at original boundary")
	_expect(ashen_surge.hp == ashen_surge.max_hp - 20 + maxi(1, roundi(float(ashen_surge.max_hp) * UnitBody.REAPING_TITHE_HEAL_RATIO)), "Enemy Ashen with surge heals at extended boundary")
	_expect(ashen_far.hp == ashen_far.max_hp - 20, "Ashen without surge remains outside original radius")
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


func _exhaustive_base_threat(owner: int) -> Node2D:
	var player = GameState.get_player(owner)
	var best: Node2D
	var best_score: float = INF
	for actor in get_tree().get_nodes_in_group("team_%d" % GameState.enemy_team_of(owner)):
		if not is_instance_valid(actor) or actor.dead or not actor.can_attack():
			continue
		var at: Vector2 = actor.world_position_2d()
		var distance: float = INF
		for building in player.buildings:
			if is_instance_valid(building) and not building.dead:
				var fp: Vector2 = building.get_footprint()
				distance = minf(distance, maxf(0.0, at.distance_to(building.world_position_2d()) - maxf(fp.x, fp.y) * 0.5))
		for worker in player.units:
			if is_instance_valid(worker) and not worker.dead and worker.can_build():
				distance = minf(distance, at.distance_to(worker.world_position_2d()) + 2.0)
		if distance <= 9.0 and distance < best_score:
			best_score = distance
			best = actor
	return best


func _check_fog_snapshot(fog: Node) -> void:
	var total: int = fog._sources_pos.size()
	var candidates: int = 0
	var samples: int = 0
	var exact: bool = true
	for y in range(-65, 66, 5):
		for x in range(-65, 66, 5):
			var at := Vector2(x, y) + Vector2(0.25, 0.25)
			var expected: bool = false
			for i in range(total):
				var radius: float = fog._sources_range[i]
				if fog._sources_pos[i].distance_squared_to(at) <= radius * radius:
					expected = true
					break
			if fog.point_visible(at) != expected:
				exact = false
			candidates += fog.last_source_candidates
			samples += 1
	_expect(total > 0 and exact, "Large battle preserves exact circle visibility")
	_expect(candidates < total * samples, "Fog spatial queries reduce source checks")
	print("[STRESS FOG] sources=%d queries=%d source_checks=%d exhaustive_upper_bound=%d revision=%d" % [total, samples, candidates, total * samples, fog.visibility_revision])


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
