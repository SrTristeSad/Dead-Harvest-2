extends Node
const Save := preload("res://scripts/native2d/native_match_save.gd")
const Coords := preload("res://scripts/native2d/world_coords.gd")
var failures: int = 0

func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	MapSession.select_factions(&"pirust", &"mirgath")
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	add_child(world)
	var team: int = GameState.human_team
	var foe: int = GameState.ai_team
	var player = GameState.get_player(team)
	var keep: Node2D = get_tree().get_first_node_in_group("keep_team_%d" % team)
	var tower = world.spawn_building_2d(&"tower", team, Vector2(8, -20), true)
	var base_tower: int = tower.max_hp
	var machine = world.spawn_unit_2d(&"steam_walker", team, Vector2(8, -24))
	var base_machine: int = machine.max_hp
	var korrin = world.spawn_unit_2d(&"master_korrin", team, Vector2(10, -24))
	_expect(machine.max_hp == roundi(base_machine * 1.1), "Foundry's Echo at level one")
	korrin.gain_xp(300)
	_expect(machine.max_hp == roundi(base_machine * 1.2), "Foundry's Echo scales at level three")
	var judge = world.spawn_unit_2d(&"the_brass_judge", team, Vector2(12, -24))
	_expect(tower.max_hp == roundi(base_tower * 1.5), "Council Seal boosts building HP")
	var fresh = world.spawn_building_2d(&"tower", team, Vector2(16, -20), true)
	_expect(fresh.max_hp == tower.max_hp, "New towers inherit Council Seal")
	judge.apply_damage(judge.hp * 2)
	_expect(tower.max_hp == base_tower, "Council Seal removed on death")
	var worker: Node2D
	var farm: Node2D
	for actor in player.units:
		if actor.can_build():
			worker = actor
			break
	for building in player.buildings:
		if building.is_harvest_source():
			farm = building
			break
	if worker == null or farm == null:
		_expect(false, "Starting economy actors")
		get_tree().quit(1)
		return
	worker.start_harvest(farm)
	worker._harvest_cargo = 13
	worker._harvest_returning = true
	worker._harvest_accum = 0.25
	Selection.select_units([worker])
	Selection.assign_group(2)
	var attacker = world.spawn_unit_2d(&"pit_reaver", foe, Vector2(12, -26))
	machine.target = attacker
	machine.state = Unit.STATE_ATTACK
	machine.attack_cooldown_left = 0.7
	machine.hp -= 11
	machine.add_status_effect(&"bleed", 4.0, 3.0, attacker)
	var before_hp: int = machine.hp
	var barracks = world.spawn_building_2d(&"barracks", team, Vector2(-12, 20), false)
	barracks.build_time_left *= 0.5
	var left: float = barracks.build_time_left
	var temporary = world.spawn_temporary_unit_2d(&"husk_bearer", foe, Vector2(-8, 20), 17.0)
	_expect(temporary != null, "Temporary fixture")
	world.schedule_husk_rebirth_2d(foe, Vector2(-10, 20), 3.0, 0.5)
	GameState.add_faction_power_points(team, 9)
	GameState.faction_power_cooldowns[team]["pirust_forge_glow_lamp"] = 8.0
	GameState.mark_native_hero_power_once(team, &"master_korrin", &"korrin_calibrate")
	world.fog.add_reveal(team, Vector2(30, 25), 6.0, 12.0)
	var camera_pos := Vector2(120, 80)
	world.camera.position = camera_pos
	world.camera.zoom = Vector2(0.8, 0.8)
	GameState.match_time = 153.25
	var gold: int = player.gold
	korrin.hold_position_2d()
	var patrol_unit = world.spawn_unit_2d(&"brassguard", team, Vector2(-25, 15))
	patrol_unit.patrol_to_2d(Vector2(-25, 20))
	patrol_unit._patrol_next_leg()
	var march_fast = world.spawn_unit_2d(&"brassguard", team, Vector2(-25, 10))
	var march_slow = world.spawn_unit_2d(&"brassguard", team, Vector2(-25, 5))
	march_fast.move_to_2d(Vector2(-20, 10))
	march_slow.move_to_2d(Vector2(-20, 5))
	march_fast.data["move_speed"] = 5.0
	march_slow.data["move_speed"] = 3.0
	patrol_unit.data["move_speed"] = 1.0
	var march_members: Array[Node] = [patrol_unit, march_fast, march_slow]
	CommandBus._coordinate_native_march(march_members)
	# Simulate a saved patrol engagement with an existing attack target.
	var patrol_enemy = world.spawn_unit_2d(&"pit_reaver", foe, Vector2(-24, 15))
	patrol_unit.target = patrol_enemy
	patrol_unit.state = Unit.STATE_ATTACK
	patrol_unit._march_engagement_origin = Vector2(-25, 15)
	var siege_unit = world.spawn_unit_2d(&"hammerwright", team, Vector2(-45, 15))
	var siege_wall = world.spawn_building_2d(&"stone_wall", foe, Vector2(-45, 10), true)
	siege_unit.attack_move_to_2d(Vector2(-45, 5))
	siege_unit.target = siege_wall
	siege_unit.state = Unit.STATE_ATTACK
	siege_unit._march_engagement_origin = Vector2(-45, 15)
	siege_unit._breach_engagement = true
	player.wood = 17
	player.stone = 12
	player.planks = 6
	player.tools = 3
	_expect(worker.equip_tool_2d(), "Worker equips tool before save")
	player.flour = 13
	player.bread = 11
	player.prepared_meat = 7
	player.iron_ore = 9
	player.iron = 5
	var mill = world.spawn_building_2d(&"windmill", team, Vector2(-20, 20), true)
	mill.agriculture_progress = 7.0
	var gate = world.spawn_building_2d(&"realm_gate", team, Vector2(-30, 20), true)
	gate.toggle_gate_2d()
	gate.tick_gate_2d(1.0)
	var bakery = world.spawn_building_2d(&"bakery", team, Vector2(-20, 27), true)
	bakery.agriculture_progress = 4.0
	var granary = world.spawn_building_2d(&"granary", team, Vector2(-35, 25), true)
	var warehouse = world.spawn_building_2d(&"warehouse", team, Vector2(-35, 32), true)
	var courier = world.spawn_unit_2d(worker.unit_id, team, Vector2(-32, 32))
	courier._harvest_resource = &"wood"
	courier._harvest_cargo = 7
	courier._harvest_returning = true
	courier._harvest_dropoff = warehouse
	courier.state = Unit.STATE_HARVEST
	var home = world.spawn_building_2d(&"house", team, Vector2(-40, 25), true)
	var saved_capacity: int = player.population_capacity_2d()
	player.food_cycle_elapsed_2d = 14.5
	player.food_supplied_2d = false
	player.food_cycle_started_2d = true
	player.food_shortage_cycles_2d = 2
	var snapshot: Dictionary = Save.capture(world)
	_expect(Save.validate(snapshot).ok, "Snapshot validates")
	var legacy: Dictionary = snapshot.duplicate(true)
	for row in legacy.units:
		for key in Save.TACTICAL_FIELDS:
			row.fields.erase(key)
		row.erase("march_group")
	_expect(Save.validate(legacy).ok, "Older native saves remain valid")
	var bad_march: Dictionary = snapshot.duplicate(true)
	bad_march.units[0]["march_group"] = -1
	_expect(not Save.validate(bad_march).ok, "Reject invalid march group number")
	var path: String = Save.DIR + "/ci_probe.save"
	_expect(Save.save_to_path(snapshot, path).ok, "Disk write")
	var read: Dictionary = Save.read_from_path(path)
	_expect(read.ok, "Disk round trip")
	if not read.ok:
		get_tree().quit(1)
		return
	var invalid: Dictionary = snapshot.duplicate(true)
	invalid.version = 999
	_expect(not Save.validate(invalid).ok, "Reject incompatible schema")
	# Destroy old world before restoring; references must point to new actors.
	remove_child(world)
	world.free()
	MapSession.pending_native_2d_snapshot = read.snapshot
	var restored = load("res://scenes/game_2d.tscn").instantiate()
	add_child(restored)
	var restored_player = GameState.get_player(team)
	_expect(is_equal_approx(GameState.match_time, 153.25) and restored_player.gold == gold, "Clock and gold")
	_expect(restored_player.wood == 17 and restored_player.stone == 12 and restored_player.planks == 6, "Wood, stone and planks survive reload")
	_expect(restored_player.tools == 2, "Tool stock survives reload")
	_expect(restored_player.population_capacity_2d() == saved_capacity, "Housing capacity restored")
	_expect(is_equal_approx(restored_player.food_cycle_elapsed_2d,14.5) and not restored_player.food_supplied_2d and restored_player.food_cycle_started_2d and restored_player.food_shortage_cycles_2d == 2, "Food cycle and shortage restored without duplicate consumption")
	var equipped_restored: bool = false
	for actor in restored_player.units:
		if actor.harvest_cargo() == 13 and actor.tool_equipped_2d:
			equipped_restored = true
	_expect(equipped_restored, "Equipped worker tool survives reload")
	_expect(restored_player.flour == 13 and restored_player.iron_ore == 9 and restored_player.iron == 5, "Industrial resource stocks survive reload")
	_expect(restored_player.bread == 11 and restored_player.prepared_meat == 7, "Prepared food stock survives reload")
	_expect(restored_player.food_capacity_2d() == 240, "Granary capacity reconstructed from saved buildings")
	var loaded_delivery: bool = false
	for actor in restored_player.units:
		if actor.harvest_cargo() == 7 and actor.harvest_resource_2d() == &"wood":
			loaded_delivery = actor._harvest_returning and is_instance_valid(actor._harvest_dropoff) and actor._harvest_dropoff.building_id == &"warehouse"
	_expect(loaded_delivery, "Warehouse delivery survives save/load without a source")
	var restored_bakery: bool = false
	for building in restored_player.buildings:
		if building.building_id == &"bakery":
			restored_bakery = is_equal_approx(building.agriculture_progress, 4.0)
	_expect(restored_bakery, "Baking batch progress survives reload")
	var restored_mill: bool = false
	for building in restored_player.buildings:
		if building.building_id == &"windmill":
			restored_mill = is_equal_approx(building.agriculture_progress, 7.0)
	_expect(restored_mill, "Industrial batch progress survives reload")
	var restored_gate: bool = false
	for building in restored_player.buildings:
		if building.building_id == &"realm_gate":
			restored_gate = building.gate_passable_2d() and building.collision_layer == 0
	_expect(restored_gate, "Open gate remains passable after reload")
	var loaded_worker: Node2D
	var loaded_machine: Node2D
	var loaded_korrin: Node2D
	var loaded_barracks: Node2D
	for actor in restored_player.units:
		if actor.can_build() and actor.harvest_cargo() == 13:
			loaded_worker = actor
		elif actor.unit_id == &"steam_walker":
			loaded_machine = actor
		elif actor.unit_id == &"master_korrin":
			loaded_korrin = actor
	for building in restored_player.buildings:
		if building.building_id == &"barracks":
			loaded_barracks = building
	_expect(loaded_worker != null and loaded_machine != null and loaded_korrin != null and loaded_barracks != null, "Actors reconstructed")
	if loaded_worker != null:
		_expect(loaded_worker.state == Unit.STATE_HARVEST and loaded_worker._harvest_returning and is_instance_valid(loaded_worker._harvest_target) and loaded_worker._harvest_target.active_harvester_count() > 0, "Cargo and gathering links restored")
		_expect(Selection.groups.get(2, []).has(loaded_worker), "Control group remapped")
	if loaded_machine != null:
		_expect(loaded_machine.hp == before_hp and loaded_machine.max_hp == roundi(base_machine * 1.2) and is_equal_approx(loaded_machine.attack_cooldown_left, 0.7), "Exact HP, aura and cooldown")
		_expect(is_instance_valid(loaded_machine.target) and loaded_machine.target.unit_id == &"pit_reaver", "Attack target relinked")
		_expect(loaded_machine.has_status_effect(&"bleed") and is_instance_valid(loaded_machine._status_effects[0].source), "Status effect and source restored")
	if loaded_korrin != null:
		_expect(loaded_korrin.level == 3 and loaded_korrin.xp == 300, "Hero progress")
		_expect(loaded_korrin.holding_position, "Stationary defense survives reload")
	var loaded_patrol: bool = false
	var loaded_patrol_member: Node2D
	var loaded_march_fast: Node2D
	var loaded_march_slow: Node2D
	for actor in restored_player.units:
		if actor.unit_id == &"brassguard" and actor.world_position_2d() == Vector2(-25, 10):
			loaded_march_fast = actor
		elif actor.unit_id == &"brassguard" and actor.world_position_2d() == Vector2(-25, 5):
			loaded_march_slow = actor
		if actor.unit_id == &"brassguard" and actor.patrol_active:
			loaded_patrol_member = actor
			loaded_patrol = actor.patrol_returning and actor.patrol_origin == Vector2(-25, 15) and actor.patrol_destination == Vector2(-25, 20)
			_expect(actor._march_engagement_origin == Vector2(-25, 15) and is_instance_valid(actor.target), "March engagement origin and target survive reload")
	var loaded_breach: bool = false
	for actor in restored_player.units:
		if actor.unit_id == &"hammerwright" and actor._breach_engagement:
			loaded_breach = actor._resume_attack_move and actor._attack_move_goal == Vector2(-45, 5) and actor._breach_checked_revision == -1 and is_instance_valid(actor.target) and actor.target.building_id == &"stone_wall"
	_expect(loaded_breach, "Saved siege resumes route checking against restored defenses")
	_expect(loaded_patrol, "Patrol route and direction survive reload")
	_expect(loaded_patrol_member != null and loaded_march_fast != null and loaded_march_slow != null, "March members restored")
	if loaded_patrol_member != null and loaded_march_fast != null and loaded_march_slow != null:
		var token: Variant = loaded_march_fast._march_group.get("token")
		_expect(token != null and loaded_march_slow._march_group.get("token") == token and loaded_patrol_member._march_group.get("token") == token, "Shared march order survives reload including combatants")
		_expect(is_equal_approx(loaded_march_fast.march_move_speed_2d(), loaded_march_slow.get_effective_move_speed()), "Restored active soldiers share pace without waiting for combatant")
		loaded_patrol_member._finish_engagement_2d()
		_expect(is_equal_approx(loaded_march_fast.march_move_speed_2d(), loaded_patrol_member.get_effective_move_speed()), "Returning combatant rejoins restored march")
		loaded_patrol_member.stop()
		_expect(is_equal_approx(loaded_march_fast.march_move_speed_2d(), loaded_march_slow.get_effective_move_speed()), "Individual stop releases restored shared pace")
	if loaded_barracks != null:
		_expect(loaded_barracks.under_construction and is_equal_approx(loaded_barracks.build_time_left, left), "Construction progress")
	_expect(restored_player.pending_hero_respawns.size() == 1, "Pending hero respawn")
	_expect(GameState.faction_power_points_for_team(team) == 9 and is_equal_approx(GameState.faction_power_cooldown(team, &"pirust_forge_glow_lamp"), 8.0), "Faction points and cooldown")
	_expect(GameState.native_hero_power_once_used(team, &"master_korrin", &"korrin_calibrate"), "Once-per-match preserved")
	_expect(restored.fog.point_explored(Vector2(30, 25)) and restored.fog.point_visible(Vector2(30, 25)), "Explored cells and reveal restored")
	_expect(restored._pending_husk_rebirths.size() == 1 and is_equal_approx(float(restored._pending_husk_rebirths[0].left), 3.0), "Pending husk timer")
	_expect(restored.camera.position == camera_pos and restored.camera.zoom == Vector2(0.8, 0.8), "Camera restored")
	var squad_count: int = 0
	for actor in restored_player.units:
		if actor.squad_id != &"":
			var squad: Node = preload("res://scripts/core/squad.gd").for_unit(actor)
			_expect(is_instance_valid(squad) and squad.alive_members().has(actor), "Restored squad has new live membership")
			squad_count += 1
	_expect(squad_count > 0, "Squad fixture restored")
	_expect(_count_3d(restored) == 0, "Restored match has no 3D actors")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if failures == 0:
		print("[PASS] native 2D save/load and aura probe")
	get_tree().quit(0 if failures == 0 else 1)


func _count_3d(root: Node) -> int:
	var count: int = 1 if root is Node3D else 0
	for child in root.get_children():
		count += _count_3d(child)
	return count


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
