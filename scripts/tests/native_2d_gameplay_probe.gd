extends Node
const Coords := preload("res://scripts/native2d/world_coords.gd")
var failures: int = 0

func _ready() -> void:
	var scene: PackedScene = load("res://scenes/game_2d.tscn")
	var world = scene.instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	await get_tree().process_frame
	var team: int = GameState.human_team
	var enemy: int = GameState.enemy_team_of(team)
	var p = GameState.get_player(team)
	_expect(GameState.match_active and GameState.native_2d_match, "Native match started")
	var keep: Node2D
	var farm: Node2D
	var worker: Node2D
	for b in p.buildings:
		if b.is_keep():
			keep = b
		elif b.building_id == &"farm" and farm == null:
			farm = b
	for unit in p.units:
		if unit.can_build():
			worker = unit
			break
	_expect(keep != null and farm != null and worker != null, "Original map economic actors")
	if keep == null or farm == null or worker == null:
		get_tree().quit(1)
		return
	# Drive the original-rule state handlers deterministically, without waiting
	# real seconds for each resource and training timer.
	var gold: int = p.gold
	worker.global_position = farm.global_position + Coords.to_pixels(Vector2(-2.6, 0))
	var gather: Dictionary = CommandBus.submit_native_2d(&"harvest", team, [worker], farm)
	_expect(int(gather.get("applied", 0)) == 1, "Harvest accepted through original command bus")
	worker._harvest_tick(20.0 / farm.harvest_gold_per_second())
	_expect(worker.harvest_cargo() == 20 and p.gold == gold, "20 cargo collected; no premature deposit")
	worker.global_position = keep.global_position + Coords.to_pixels(Vector2(4, 0))
	worker._harvest_tick(0.1)
	_expect(p.gold == gold + 20 and worker.harvest_cargo() == 0, "Cargo deposited at keep")
	worker.stop()
	var at: Vector2 = keep.world_position_2d() + Vector2(0, 10)
	gold = p.gold
	var build: Dictionary = CommandBus.submit_native_2d(&"build_structure", team, [worker], null, at, {"building_id": "barracks"})
	_expect(int(build.get("applied", 0)) == 1 and p.gold == gold, "Build order defers spending")
	worker.global_position = Coords.to_pixels(at + Vector2(0, 2.9))
	worker._build_tick(0.1)
	var barracks: Node2D
	for building in p.buildings:
		if building.building_id == &"barracks":
			barracks = building
	_expect(barracks != null and p.gold == gold - int(FactionDB.building(&"barracks").cost), "Construction starts and charges catalog cost")
	if barracks != null:
		barracks._construction_tick(float(barracks.data.build_time))
		_expect(not barracks.under_construction and barracks.hp == barracks.max_hp, "Construction completes at catalog time")
		var options: Array[StringName] = FactionDB.producer_units(p.faction_id, &"barracks")
		if not options.is_empty():
			var id: StringName = options[0]
			var count: int = p.units.size()
			gold = p.gold
			var order: Dictionary = CommandBus.submit_native_2d(&"train_unit", team, [], barracks, Vector2.ZERO, {"unit_id": String(id)})
			_expect(int(order.get("applied", 0)) == 1 and p.gold == gold - FactionDB.unit_train_cost(id), "Training charges original batch cost")
			if not barracks.queue.is_empty():
				barracks._producer_tick(barracks.current_train_left)
				_expect(p.units.size() == count + 1, "Training spawns native unit")
	var attackers: Array = p.units.filter(func(unit): return unit.can_attack())
	if not attackers.is_empty():
		var attacker = attackers[0]
		var target = world.spawn_unit_2d(&"drudge", enemy, attacker.world_position_2d() + Vector2(0.5, 0))
		var before: int = target.hp
		var expected: int = FactionDB.damage_after_bonus(attacker.get_archetype(), target.get_archetype(), int(attacker.data.damage), attacker.get_faction_id(), target.get_faction_id())
		var order: Dictionary = CommandBus.submit_native_2d(&"attack_target", team, [attacker], target)
		_expect(int(order.get("applied", 0)) == 1, "Native attack order")
		attacker._attack_tick(0.1)
		_expect(target.hp == maxi(0, before - expected), "Original base damage and counter table")
	# Approaching a shared target should distribute attackers without changing reach.
	var center := Vector2(-60, -60)
	var shared = world.spawn_unit_2d(&"drudge", enemy, center)
	var first = world.spawn_unit_2d(&"thornblade", team, center + Vector2(4.0, 0))
	var second = world.spawn_unit_2d(&"thornblade", team, center + Vector2(4.0, 0.05))
	_expect(first.attack_target_2d(shared) and second.attack_target_2d(shared), "Shared target orders accepted")
	var reach: float = float(first.data.attack_range)
	first._attack_tick(0.016)
	second._attack_tick(0.016)
	_expect(first._approach_goal.is_finite() and second._approach_goal.is_finite(), "Attackers select approach positions")
	_expect(first._approach_goal.distance_to(second._approach_goal) > 0.5, "Nearby attackers choose separate positions")
	_expect(first._approach_goal.distance_to(center) <= reach and second._approach_goal.distance_to(center) <= reach, "Approach positions preserve attack range")
	_expect(NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(first._approach_goal)), "Approach position is walkable")
	first.stop()
	_expect(not first._approach_goal.is_finite(), "Stop clears cached attack approach")
	second.stop()
	# A holding unit can attack within range but must not chase a retreating enemy.
	var guard_at := Vector2(-60, 60)
	var guard = world.spawn_unit_2d(&"thornblade", team, guard_at)
	var intruder = world.spawn_unit_2d(&"drudge", enemy, guard_at + Vector2(1, 0))
	var hold: Dictionary = CommandBus.submit_native_2d(&"hold_position", team, [guard])
	_expect(int(hold.get("applied", 0)) == 1 and guard.holding_position, "Hold order accepted")
	_expect(guard._try_auto_acquire_enemy(), "Guard acquires an enemy in range")
	var previous_hp: int = intruder.hp
	guard._attack_tick(0.016)
	_expect(intruder.hp < previous_hp, "Guard still attacks")
	intruder.position = Coords.to_pixels(guard_at + Vector2(5, 0))
	guard._attack_tick(0.016)
	_expect(guard.holding_position and guard.state == 0 and guard.world_position_2d().is_equal_approx(guard_at), "Guard does not chase retreating enemy")
	# Reacquisition after a retreat must not reuse another victim's slot.
	var replacement = world.spawn_unit_2d(&"drudge", enemy, guard_at + Vector2(-float(guard.data.attack_range), 0))
	world.invalidate_unit_spatial_index()
	guard._approach_goal = guard_at + Vector2(3, 0)
	guard._approach_target_at = guard_at
	guard._approach_refresh_left = 1.0
	_expect(guard._try_auto_acquire_enemy() and guard.target == replacement, "Guard acquires replacement at attack range boundary")
	_expect(not guard._approach_goal.is_finite() and guard._approach_refresh_left == 0.0, "New victim invalidates cached approach")
	guard.move_to_2d(guard_at + Vector2(0, -4))
	_expect(not guard.holding_position, "Explicit movement releases hold")
	var patrol: Dictionary = CommandBus.submit_native_2d(&"patrol", team, [guard], null, guard_at + Vector2(0, -5))
	_expect(int(patrol.get("applied", 0)) == 1 and guard.patrol_active, "Patrol accepted")
	guard._patrol_next_leg()
	_expect(guard.patrol_returning and guard._attack_move_goal.is_equal_approx(guard_at), "Patrol returns to origin")
	guard._patrol_next_leg()
	_expect(not guard.patrol_returning and guard._attack_move_goal.is_equal_approx(guard.patrol_destination), "Patrol repeats outbound leg")
	guard.stop()
	_expect(not guard.patrol_active and not guard.holding_position, "Stop cancels tactical order")
	# Passive search cooldown must not affect explicit combat orders.
	var scan_at := Vector2(60, -60)
	var scanner = world.spawn_unit_2d(&"thornblade", team, scan_at)
	var scan_target = world.spawn_unit_2d(&"drudge", enemy, scan_at + Vector2(1, 0))
	scanner._acquire_left = 0.08
	_expect(not scanner._scan_for_enemy(0.016) and scanner.target == null, "Passive scan waits for its scheduled interval")
	_expect(scanner._scan_for_enemy(0.10) and scanner.target == scan_target, "Passive scan acquires target after interval")
	scanner.stop()
	scanner._acquire_left = 1.0
	_expect(scanner.attack_target_2d(scan_target), "Explicit attack bypasses passive scan interval")
	scanner._refresh_visual_if_changed()
	_expect(not scanner._refresh_visual_if_changed(), "Unchanged visual data avoids redundant redraw")
	scanner.hp = maxi(1, scanner.hp - 1)
	_expect(scanner._refresh_visual_if_changed(), "Health change refreshes visual overlay")
	scanner.selected = true
	_expect(scanner._refresh_visual_if_changed(), "Selection change refreshes visual overlay")
	_expect(not scanner._refresh_visual_if_changed(), "Stable selection does not repeatedly redraw")
	# Attack orders must not calculate a redundant path to a victim's center.
	var path_count: int = int(NavSystem.grid.path_stats().queries)
	scanner.stop()
	_expect(scanner.attack_target_2d(scan_target), "Attack order accepted without eager route")
	_expect(int(NavSystem.grid.path_stats().queries) == path_count, "Attack order defers route to approach planner")
	scanner.stop()
	# An enemy fleeing an automatic engagement must not pull a marching
	# soldier indefinitely away from the assigned destination.
	var march_goal: Vector2 = scan_at + Vector2(-8, 0)
	scanner.attack_move_to_2d(march_goal)
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == scan_target, "March acquires nearby enemy")
	_expect(scanner._march_engagement_origin == scan_at, "March records local engagement origin")
	scan_target.position = Coords.to_pixels(scan_at + Vector2(0, 25))
	scanner._attack_tick(0.016)
	_expect(scanner.state == scanner.STATE_ATTACK_MOVE and scanner.target == null and scanner.move_target == march_goal, "Fleeing enemy releases march to original destination")
	_expect(scanner._march_engagement_origin == null and scanner._acquire_left >= 0.7, "March resumes with a short reacquisition delay")
	_expect(scanner.attack_target_2d(scan_target), "Direct attack can pursue distant target")
	scanner._attack_tick(0.016)
	_expect(scanner.state == scanner.STATE_ATTACK and scanner.target == scan_target, "Direct attack is not restricted by march leash")
	scanner.stop()
	scanner.position = Coords.to_pixels(scan_at)
	scan_target.position = Coords.to_pixels(scan_at + Vector2(1, 0))
	world.invalidate_unit_spatial_index()
	scanner.patrol_to_2d(march_goal)
	_expect(scanner._try_auto_acquire_enemy(), "Patrol engages nearby enemy")
	scan_target.position = Coords.to_pixels(scan_at + Vector2(0, 25))
	scanner._attack_tick(0.016)
	_expect(scanner.patrol_active and scanner.state == scanner.STATE_ATTACK_MOVE and scanner.move_target == march_goal, "Patrol resumes its current leg")
	scanner.stop()
	# Support heroes preserve the protection provided by an actual
	# fighting escort without changing direct attack orders.
	var support_at := Vector2(52, 52)
	var support_hero = world.spawn_unit_2d(&"captain_lieutenant", team, support_at)
	var escort = world.spawn_unit_2d(&"footguard", team, support_at + Vector2(1.5, 0))
	var support_enemy = world.spawn_unit_2d(&"pit_reaver", enemy, support_at + Vector2(2.6, 0))
	var support_goal := support_at + Vector2(10, 0)
	var continuing_archer = world.spawn_unit_2d(&"briar_caster", team, support_at + Vector2(-2, 2))
	var support_group: Array[Node] = [support_hero, escort, continuing_archer]
	for actor in support_group:
		actor.data = actor.data.duplicate(true)
	support_hero.data["move_speed"] = 1.0
	escort.data["move_speed"] = 3.0
	continuing_archer.data["move_speed"] = 5.0
	support_hero.attack_move_to_2d(support_goal)
	escort.attack_move_to_2d(support_goal + Vector2(0, 2))
	continuing_archer.attack_move_to_2d(support_goal + Vector2(0, -2))
	CommandBus._coordinate_native_march(support_group)
	_expect(is_equal_approx(continuing_archer.march_move_speed_2d(), support_hero.get_effective_move_speed()), "March initially includes slow support hero")
	world.invalidate_unit_spatial_index()
	_expect(support_hero.support_radius_2d() > 0.0 and escort.support_radius_2d() == 0.0, "Shared support classification follows hero abilities")
	_expect(support_hero._try_auto_acquire_enemy() and support_hero.target == support_enemy, "Hero can engage normally before escort reaches combat")
	escort.target = support_enemy
	escort.state = escort.STATE_ATTACK
	_expect(support_hero._support_escort_engaged_2d(), "Nearby fighting infantry provides cover")
	support_hero._attack_tick(0.016)
	_expect(support_hero.state == support_hero.STATE_ATTACK_MOVE and support_hero.target == null and support_hero._attack_move_goal == support_goal, "Support hero abandons distant chase while preserving offensive")
	support_hero._acquire_left = 0.0
	support_hero._attack_move_tick(0.016)
	_expect(support_hero.state == support_hero.STATE_ATTACK_MOVE and support_hero.target == null and support_hero.velocity == Vector2.ZERO, "Support hero waits behind fighting infantry")
	_expect(is_equal_approx(continuing_archer.march_move_speed_2d(), continuing_archer.get_effective_move_speed()), "Waiting support hero does not slow remaining marching soldiers")
	# Shift the engaged escort and enemy behind the hero, with the hero
	# standing ahead of the soldier along its actual attack direction.
	escort.position = Coords.to_pixels(support_at + Vector2(-3, 0))
	support_enemy.position = Coords.to_pixels(support_at + Vector2(-2, 0))
	_expect(not support_hero._support_escort_engaged_2d(), "Fighting escort behind hero is not frontal cover")
	escort.position = Coords.to_pixels(support_at + Vector2(1.5, 0))
	support_enemy.position = Coords.to_pixels(support_at + Vector2(2.6, 0))
	_expect(support_hero._support_escort_engaged_2d(), "Forward escort restores protection")
	support_enemy.position = Coords.to_pixels(support_at + Vector2(1, 0))
	world.invalidate_unit_spatial_index()
	_expect(support_hero._try_auto_acquire_enemy() and support_hero.target == support_enemy, "Protected support still defends itself in weapon range")
	support_enemy.position = Coords.to_pixels(support_at + Vector2(2.6, 0))
	world.invalidate_unit_spatial_index()
	support_hero._attack_tick(0.016)
	escort._finish_engagement_2d()
	_expect(not support_hero._support_escort_engaged_2d(), "Disengaged escort no longer holds hero")
	_expect(is_equal_approx(continuing_archer.march_move_speed_2d(), support_hero.get_effective_move_speed()), "Resuming support hero rejoins shared marching pace")
	_expect(support_hero._try_auto_acquire_enemy() and support_hero.target == support_enemy, "Hero resumes ordinary engagement when cover ends")
	escort.target = support_enemy
	escort.state = escort.STATE_ATTACK
	_expect(support_hero.attack_target_2d(support_enemy), "Explicit hero attack is accepted")
	support_hero._attack_tick(0.016)
	_expect(support_hero.state == support_hero.STATE_ATTACK and support_hero.target == support_enemy and not support_hero._support_escort_engaged_2d(), "Explicit attack is never restricted by support policy")
	support_hero.stop()
	escort.stop()
	continuing_archer.stop()
	for actor in [support_hero, escort, support_enemy, continuing_archer]:
		actor.set_meta("temporary_summon", true)
		actor.apply_damage(actor.hp * 3)
	# Automatic combat prioritizes armed enemies already within reach,
	# without forcing a chase or overriding an explicitly ordered target.
	scanner.position = Coords.to_pixels(scan_at)
	scan_target.position = Coords.to_pixels(scan_at + Vector2(0.5, 0))
	var armed_enemy = world.spawn_unit_2d(&"pit_reaver", enemy, scan_at + Vector2(0, 1.25))
	world.invalidate_unit_spatial_index()
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == armed_enemy, "Automatic combat prioritizes an armed enemy in reach over a closer worker")
	scanner.stop()
	scanner.hold_position_2d()
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == armed_enemy, "Stationary defenders prioritize armed enemies in reach")
	scanner.stop()
	armed_enemy.position = Coords.to_pixels(scan_at + Vector2(0, 2.0))
	world.invalidate_unit_spatial_index()
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == scan_target, "Immediate attack takes precedence over an armed enemy outside reach")
	scanner.stop()
	armed_enemy.position = Coords.to_pixels(scan_at + Vector2(0, 1.25))
	world.invalidate_unit_spatial_index()
	_expect(scanner.attack_target_2d(scan_target) and scanner.target == scan_target, "Explicit attack overrides automatic threat priority")
	scanner.stop()
	# Existing military advantages affect only automatic selection among
	# armed enemies that can be hit immediately.
	armed_enemy.position = Coords.to_pixels(scan_at + Vector2(0, 0.75))
	var counter_enemy = world.spawn_unit_2d(&"tusker_rider", enemy, scan_at + Vector2(0, 1.25))
	world.invalidate_unit_spatial_index()
	_expect(scanner._matchup_damage_2d(counter_enemy) > int(scanner.data.damage), "Infantry retains its cavalry matchup bonus")
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == counter_enemy, "Infantry prefers a reachable cavalry counter over closer infantry")
	scanner.stop()
	counter_enemy.add_status_effect(&"counter_immunity", 1.0, 5.0)
	_expect(scanner._matchup_damage_2d(counter_enemy) == int(scanner.data.damage), "Immunity cancels the matchup bonus")
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == armed_enemy, "Immune counter target does not receive bonus priority")
	scanner.stop()
	counter_enemy._status_effects.clear()
	counter_enemy.position = Coords.to_pixels(scan_at + Vector2(0, 2.0))
	world.invalidate_unit_spatial_index()
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == armed_enemy, "Counter preference never overrides immediate range")
	scanner.stop()
	var matchup_archer = world.spawn_unit_2d(&"briar_caster", team, scan_at + Vector2(-3, 0))
	var matchup_cavalry = world.spawn_unit_2d(&"stagrider", team, scan_at + Vector2(-6, 0))
	var enemy_archer = world.spawn_unit_2d(&"bone_slinger", enemy, scan_at + Vector2(-6, 1))
	var mechanical = world.spawn_unit_2d(&"steam_walker", enemy, scan_at + Vector2(-9, 0))
	_expect(matchup_archer._matchup_damage_2d(armed_enemy) > int(matchup_archer.data.damage), "Ranged units retain infantry counter bonus")
	_expect(matchup_cavalry._matchup_damage_2d(enemy_archer) > int(matchup_cavalry.data.damage), "Cavalry retains ranged counter bonus")
	_expect(scanner._matchup_damage_2d(mechanical) == int(scanner.data.damage), "Pirust mechanical exception remains intact")
	_expect(mechanical._matchup_damage_2d(matchup_archer) == int(mechanical.data.damage), "Pirust attacks retain flat counter math")
	# Coordinated siege priorities apply only to deployed AI attack-move
	# orders, and still prioritize armed enemies in immediate reach.
	var assault_at := Vector2(0, 55)
	var siege_archer = world.spawn_unit_2d(&"briar_caster", enemy, assault_at)
	var siege_infantry = world.spawn_unit_2d(&"pit_reaver", enemy, assault_at + Vector2(7, 2))
	var siege_worker = world.spawn_unit_2d(&"mason", team, assault_at + Vector2(1, 0))
	var nearer_tower = world.spawn_building_2d(&"tower", team, assault_at + Vector2(-5, 0), false)
	var supported_tower = world.spawn_building_2d(&"tower", team, assault_at + Vector2(7, 0), true)
	var siege_objective: Vector2 = supported_tower.world_position_2d()
	var siege_goal := assault_at + Vector2(0, -12)
	world.invalidate_unit_spatial_index()
	_expect(siege_archer._try_auto_acquire_enemy() and siege_archer.target == siege_worker, "Ordinary automatic target selection is unchanged")
	siege_archer.attack_move_to_2d(siege_goal)
	siege_archer.set_meta("ai_wave_objective", siege_objective)
	_expect(siege_archer._try_auto_acquire_enemy() and siege_archer.target == supported_tower, "Deployed archers prioritize active defenses over civilians and unfinished towers")
	nearer_tower._construction_tick(float(nearer_tower.data.build_time))
	siege_archer.attack_move_to_2d(siege_goal)
	_expect(siege_archer._try_auto_acquire_enemy() and siege_archer.target == nearer_tower, "Without infantry engagement choose nearest active defense")
	siege_infantry.set_meta("ai_wave_objective", siege_objective)
	_expect(siege_infantry.attack_target_2d(supported_tower), "Infantry engages same siege objective")
	_expect(siege_infantry._combat_distance_to_2d(supported_tower, siege_infantry.world_position_2d()) <= float(siege_infantry.data.attack_range), "Infantry is within actual tower attack reach")
	siege_archer.attack_move_to_2d(siege_goal)
	_expect(siege_archer._try_auto_acquire_enemy() and siege_archer.target == supported_tower, "Archers concentrate fire on the tower engaged by nearby infantry")
	var focused_hp: int = supported_tower.hp
	var other_hp: int = nearer_tower.hp
	siege_archer.attack_cooldown_left = 0.0
	siege_archer._attack_tick(0.016)
	_expect(supported_tower.hp < focused_hp and nearer_tower.hp == other_hp, "Concentrated siege uses normal ranged damage")
	var intercept = world.spawn_unit_2d(&"footguard", team, assault_at + Vector2(0, 3))
	world.invalidate_unit_spatial_index()
	siege_archer.attack_move_to_2d(siege_goal)
	_expect(siege_archer._try_auto_acquire_enemy() and siege_archer.target == intercept, "Armed defenders retain priority over towers")
	intercept.position = Coords.to_pixels(assault_at + Vector2(0, -15))
	world.invalidate_unit_spatial_index()
	siege_archer.attack_move_to_2d(siege_goal)
	_expect(siege_archer._try_auto_acquire_enemy() and siege_archer.target == supported_tower, "Out-of-range defenders do not interrupt siege fire")
	siege_infantry.position = Coords.to_pixels(assault_at + Vector2(7, 8))
	world.invalidate_unit_spatial_index()
	siege_archer.attack_move_to_2d(siege_goal)
	_expect(siege_archer._try_auto_acquire_enemy() and siege_archer.target == nearer_tower, "Infantry merely chasing tower no longer grants concentrated priority")
	_expect(siege_archer.attack_target_2d(siege_worker) and siege_archer.target == siege_worker, "Explicit orders bypass siege priorities")
	for actor in [siege_archer, siege_infantry, siege_worker, intercept]:
		actor.apply_damage(actor.hp * 3)
	for defense in [nearer_tower, supported_tower]:
		defense.apply_damage(defense.hp * 3)
	# Deployed cavalry may intercept exposed foot archers beyond normal
	# auto-acquisition reach, without chasing through terrain or screens.
	var cavalry_at := Vector2(25, 55)
	var cavalry_goal := Vector2(25, 42)
	var cavalry = world.spawn_unit_2d(&"tusker_rider", enemy, cavalry_at)
	var cavalry_target = world.spawn_unit_2d(&"longbow_marshal", team, cavalry_at + Vector2(5, 0))
	world.invalidate_unit_spatial_index()
	cavalry.attack_move_to_2d(cavalry_goal)
	_expect(not cavalry._try_auto_acquire_enemy(), "Ordinary march does not widen cavalry acquisition")
	cavalry.set_meta("ai_wave_objective", cavalry_goal)
	_expect(cavalry._try_auto_acquire_enemy() and cavalry.target == cavalry_target, "Deployed cavalry identifies exposed ranged target")
	var ranged_hp: int = cavalry_target.hp
	cavalry._attack_tick(0.016)
	_expect(cavalry_target.hp == ranged_hp, "Interception grants no extra weapon reach")
	cavalry_target.position = Coords.to_pixels(cavalry_at + Vector2(10, 0))
	cavalry._attack_tick(0.016)
	_expect(cavalry.state == cavalry.STATE_ATTACK_MOVE and cavalry.target == null and cavalry._attack_move_goal == cavalry_goal, "Existing chase leash resumes original offensive")
	cavalry.position = Coords.to_pixels(cavalry_at)
	cavalry_target.position = Coords.to_pixels(cavalry_at + Vector2(5, 0))
	var cavalry_screen = world.spawn_unit_2d(&"footguard", team, cavalry_at + Vector2(3, 0))
	world.invalidate_unit_spatial_index()
	cavalry.attack_move_to_2d(cavalry_goal)
	_expect(not cavalry._try_auto_acquire_enemy(), "Infantry screening the charge lane prevents interception")
	cavalry_screen.position = Coords.to_pixels(cavalry_at + Vector2(0, -12))
	world.invalidate_unit_spatial_index()
	cavalry.attack_move_to_2d(cavalry_goal)
	_expect(cavalry._try_auto_acquire_enemy() and cavalry.target == cavalry_target, "Removing infantry screen opens interception")
	var cavalry_tower = world.spawn_building_2d(&"tower", team, cavalry_at + Vector2(5, -5), true)
	cavalry.attack_move_to_2d(cavalry_goal)
	_expect(not cavalry._try_auto_acquire_enemy(), "Active tower covering archer prevents interception")
	cavalry_tower.apply_damage(cavalry_tower.hp * 3)
	NavSystem.reserve_area_2d("cavalry-intercept-test", cavalry_at + Vector2(3, 0), Vector2(1, 3))
	cavalry.attack_move_to_2d(cavalry_goal)
	_expect(not cavalry._try_auto_acquire_enemy(), "Blocked approach prevents interception")
	NavSystem.release_area_2d("cavalry-intercept-test")
	cavalry_target.add_status_effect(&"counter_immunity", 1.0, 5.0)
	cavalry.attack_move_to_2d(cavalry_goal)
	_expect(not cavalry._try_auto_acquire_enemy(), "Counter immunity removes opportunistic matchup preference")
	cavalry_target._status_effects.clear()
	cavalry_screen.position = Coords.to_pixels(cavalry_at + Vector2(1, 0))
	world.invalidate_unit_spatial_index()
	cavalry.attack_move_to_2d(cavalry_goal)
	_expect(cavalry._try_auto_acquire_enemy() and cavalry.target == cavalry_screen, "Immediate armed opponent takes priority")
	_expect(cavalry.attack_target_2d(cavalry_target), "Direct orders still allow explicit attacks on protected archers")
	for actor in [cavalry, cavalry_target, cavalry_screen]:
		actor.apply_damage(actor.hp * 3)
	# Horizontal walls are thin rectangles: melee cannot hit the broad
	# face from the old inflated circular radius. Conversely the long
	# face and corners still provide reachable perimeter positions.
	var siege_at := Vector2(-50, 45)
	var wall = world.spawn_building_2d(&"stone_wall", enemy, siege_at, true)
	var besieger = world.spawn_unit_2d(&"thornblade", team, siege_at + Vector2(0, 2.75))
	_expect(is_equal_approx(wall.combat_distance_2d(besieger.world_position_2d()), 2.25), "Wall range uses its narrow physical face")
	_expect(not world.nearby_buildings_2d(besieger.world_position_2d(), float(besieger.data.attack_range), enemy).has(wall), "Building broadphase excludes wall outside true reach")
	_expect(besieger.attack_target_2d(wall), "Explicit siege order accepted")
	var wall_hp: int = wall.hp
	besieger._attack_tick(0.016)
	_expect(wall.hp == wall_hp, "Melee cannot damage wall outside true reach")
	_expect(besieger._approach_goal.is_finite() and wall.combat_distance_2d(besieger._approach_goal) <= float(besieger.data.attack_range), "Siege planner selects a position within true wall reach")
	besieger.position = Coords.to_pixels(siege_at + Vector2(0, 1.75))
	besieger.attack_cooldown_left = 0.0
	besieger._attack_tick(0.016)
	_expect(wall.hp < wall_hp, "Melee can damage wall from its reachable face")
	besieger.stop()
	# Reserve a complete divider to create an unreachable target in an
	# isolated grid, then release it and verify automatic recovery.
	var saved_grid = NavSystem.grid
	var isolated = preload("res://scripts/native2d/nav_grid_2d.gd").new()
	isolated.build_grid(10, 10)
	isolated.reserve_area("test-divider", Vector2.ZERO, Vector2(1, 22))
	NavSystem.grid = isolated
	scanner.position = Coords.to_pixels(Vector2(-5, 0))
	var unreachable_goal := Vector2(5, 0)
	scanner.move_to_2d(unreachable_goal)
	var initial_queries: int = int(isolated.path_stats().queries)
	for i in range(10):
		_expect(not scanner._travel_to(unreachable_goal, 0.016), "No path does not count as arrival")
	_expect(int(isolated.path_stats().queries) == initial_queries, "Unreachable route retries are throttled")
	isolated.release_area("test-divider")
	scanner._travel_to(unreachable_goal, 0.016)
	_expect(not scanner._path.is_empty(), "Topology change immediately retries unreachable route")
	# A real wall fills the center of an otherwise complete divider.
	# Only attacking the enemy wall can open a route to the objective.
	isolated.reserve_area("breach-left", Vector2(-7, 0), Vector2(8, 1))
	isolated.reserve_area("breach-right", Vector2(7, 0), Vector2(8, 1))
	var breach_wall = world.spawn_building_2d(&"stone_wall", enemy, Vector2.ZERO, true)
	var invasion_start := Vector2(0, 5)
	var invasion_goal := Vector2(0, -5)
	scanner.stop()
	scanner.position = Coords.to_pixels(invasion_start)
	world._building_index_revision = -1
	world.invalidate_unit_spatial_index()
	scanner.move_to_2d(invasion_goal)
	_expect(scanner._path.is_empty() and scanner._blocked_march_barrier_2d() == null, "Ordinary movement never initiates a siege")
	scanner.patrol_to_2d(invasion_goal)
	_expect(scanner._blocked_march_barrier_2d() == null, "Patrol does not initiate a distant breach")
	scanner.attack_move_to_2d(invasion_goal)
	_expect(scanner._path.is_empty(), "Enemy wall blocks invasion route")
	_expect(scanner._blocked_march_barrier_2d() == breach_wall, "Blocked attack-move identifies the enemy wall beyond acquisition range")
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == breach_wall and scanner._resume_attack_move, "Breach order preserves invasion objective")
	_expect(scanner._breach_engagement, "Automatic breach is distinguished from direct attacks")
	var before_recheck: int = int(isolated.path_stats().queries)
	for i in range(10):
		_expect(not scanner._try_resume_breach_2d(), "Unchanged defense keeps current breach order")
	_expect(int(isolated.path_stats().queries) == before_recheck, "Breach route is not searched again without topology change")
	# Replace part of the divider with an actual closed gate. A topology
	# change that leaves the route blocked must not cancel the siege.
	var alternate_gate = world.spawn_building_2d(&"realm_gate", enemy, Vector2(-5, 0), true)
	isolated.reserve_area("breach-left-edge", Vector2(-9, 0), Vector2(3, 1))
	isolated.release_area("breach-left")
	_expect(not scanner._try_resume_breach_2d() and scanner.target == breach_wall, "Closed alternate gate does not cancel siege")
	var ally_breacher = world.spawn_unit_2d(&"thornblade", team, Vector2(0, 5.5))
	ally_breacher.attack_move_to_2d(Vector2(0, -6))
	_expect(ally_breacher._try_auto_acquire_enemy() and ally_breacher._breach_engagement, "Second soldier joins blocked offensive")
	var siege_group: Array[Node] = [scanner, ally_breacher]
	# The two actors already share the invasion objective; record health
	# before opening the alternate route to ensure no further wall hit.
	var intact_hp: int = breach_wall.hp
	_expect(alternate_gate.toggle_gate_2d(), "Alternate gate opens")
	alternate_gate.tick_gate_2d(1.0)
	for soldier in siege_group:
		soldier._attack_tick(0.016)
		_expect(soldier.state == soldier.STATE_ATTACK_MOVE and not soldier._path.is_empty() and not soldier._breach_engagement, "Soldier resumes invasion when another route opens")
	_expect(breach_wall.hp == intact_hp, "No unnecessary damage to original wall after opening")
	_expect(scanner.attack_target_2d(breach_wall), "Explicit wall attack remains available")
	scanner._attack_tick(0.016)
	_expect(scanner.target == breach_wall and scanner.state == scanner.STATE_ATTACK and not scanner._breach_engagement, "Explicit siege does not abandon its target for alternate path")
	scanner.stop()
	ally_breacher.stop()
	ally_breacher.queue_free()
	alternate_gate.apply_damage(alternate_gate.hp)
	isolated.release_area("breach-left-edge")
	isolated.reserve_area("breach-left", Vector2(-7, 0), Vector2(8, 1))
	scanner.position = Coords.to_pixels(invasion_start)
	world._building_index_revision = -1
	world.invalidate_unit_spatial_index()
	scanner.attack_move_to_2d(invasion_goal)
	_expect(scanner._try_auto_acquire_enemy() and scanner.target == breach_wall, "Closed route requires breach again")
	scanner.position = Coords.to_pixels(Vector2(0, 1.75))
	breach_wall.hp = 1
	scanner.attack_cooldown_left = 0.0
	scanner._attack_tick(0.016)
	_expect(breach_wall.dead and isolated.is_cell_walkable(Vector2i.ZERO), "Destroyed wall opens its reserved navigation cells")
	scanner._attack_tick(0.016)
	_expect(scanner.state == scanner.STATE_ATTACK_MOVE and scanner.move_target == invasion_goal and not scanner._path.is_empty(), "Army resumes original attack-move through the breach")
	_expect(isolated.has_line_of_sight(invasion_start, invasion_goal), "New breach connects both sides of the divider")
	scanner.stop()
	var friendly_wall = world.spawn_building_2d(&"stone_wall", team, Vector2.ZERO, true)
	scanner.position = Coords.to_pixels(invasion_start)
	scanner.attack_move_to_2d(invasion_goal)
	_expect(scanner._path.is_empty() and scanner._blocked_march_barrier_2d() == null, "Friendly wall never becomes a breach target")
	friendly_wall.apply_damage(friendly_wall.hp)
	NavSystem.grid = saved_grid
	world._building_index_revision = -1
	scanner.stop()
	# Mass battles may free one victim while several attackers still
	# retain its reference. Test the freed Object, not just the interval
	# during which a dead actor is still queued for deletion.
	var released_at := Vector2(-60, -52)
	var released_victim = world.spawn_unit_2d(&"drudge", enemy, released_at + Vector2(1, 0))
	var direct = world.spawn_unit_2d(&"thornblade", team, released_at)
	var advancing = world.spawn_unit_2d(&"thornblade", team, released_at + Vector2(0, 1))
	var stationary = world.spawn_unit_2d(&"thornblade", team, released_at + Vector2(0, -1))
	var patrolman = world.spawn_unit_2d(&"thornblade", team, released_at + Vector2(1, -1))
	var advance_goal := released_at + Vector2(8, 0)
	var patrol_goal := released_at + Vector2(0, -8)
	for soldier in [direct, advancing, stationary, patrolman]:
		soldier.set_physics_process(false)
	_expect(direct.attack_target_2d(released_victim), "Direct attacker receives shared target")
	advancing.attack_move_to_2d(advance_goal)
	stationary.hold_position_2d()
	patrolman.patrol_to_2d(patrol_goal)
	# Explicitly assign the same live target to each automatic mode;
	# preserve their flags as ordinary acquisition does.
	for soldier in [advancing, stationary, patrolman]:
		soldier.target = released_victim
		soldier.state = soldier.STATE_ATTACK
	released_victim.apply_damage(released_victim.hp * 3)
	_expect(released_victim.dead, "Victim dies before deletion")
	released_victim.free()
	_expect(not is_instance_valid(released_victim), "Victim is actually freed")
	_expect(not direct._is_live_actor(released_victim) and direct._is_native_dead(released_victim), "Validity guards accept a freed Object safely")
	for soldier in [direct, advancing, stationary, patrolman]:
		soldier._attack_tick(0.016)
		_expect(soldier.target == null, "Attacker releases deleted target")
	_expect(direct.state == direct.STATE_IDLE, "Direct attacker returns to idle")
	_expect(advancing.state == advancing.STATE_ATTACK_MOVE and advancing._attack_move_goal == advance_goal, "Attack-move resumes after victim deletion")
	_expect(stationary.state == stationary.STATE_IDLE and stationary.holding_position, "Defender retains hold after victim deletion")
	_expect(patrolman.state == patrolman.STATE_ATTACK_MOVE and patrolman.patrol_active and patrolman._attack_move_goal == patrol_goal, "Patrol resumes after victim deletion")
	# The same validity helper protects a worker's destroyed repair site.
	var repair_site = world.spawn_building_2d(&"tower", team, released_at + Vector2(8, 3), true)
	var repairer = world.spawn_unit_2d(&"grovekeeper", team, released_at + Vector2(6, 3))
	repairer.set_physics_process(false)
	repairer._repair_target = repair_site
	repairer.state = repairer.STATE_REPAIR
	repair_site.apply_damage(repair_site.hp * 3)
	repair_site.free()
	repairer._repair_tick(0.016)
	_expect(repairer.state == repairer.STATE_IDLE and repairer._repair_target == null, "Worker releases deleted repair site")
	_expect(_count_3d(world) == 0, "Gameplay spawns no 3D nodes")
	Selection.clear()
	if failures == 0:
		print("[PASS] native 2D gameplay probe")
	get_tree().quit(0 if failures == 0 else 1)

func _count_3d(root: Node) -> int:
	var n: int = 1 if root is Node3D else 0
	for child in root.get_children():
		n += _count_3d(child)
	return n

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
