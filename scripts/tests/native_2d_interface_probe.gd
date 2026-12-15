extends Node
const Coords := preload("res://scripts/native2d/world_coords.gd")
const UnitBody := preload("res://scripts/native2d/unit_2d.gd")
const RealmArt := preload("res://scripts/visual/realm_art_2d.gd")
const WallLayout := preload("res://scripts/native2d/wall_layout_2d.gd")
var failures: int = 0

func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	MapSession.clear()
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	add_child(world)
	var fitted: Vector2i = SettingsState.fit_window_size(Vector2i(1366,728),Vector2i(1152,648))
	_expect(fitted == Vector2i(1152,648), "Default window fits a 1366-wide desktop")
	var small: Vector2i = SettingsState.fit_window_size(Vector2i(1024,600),Vector2i(1152,648))
	_expect(small.x <= 992 and small.y <= 552, "Window fits a small desktop without exceeding work area")
	_expect(RealmArt.frame_region(&"cattle_pen", 79) == Rect2(1728, 1344, 192, 192), "Cattle pen atlas addresses last of 80 frames")
	_expect(RealmArt.frame_region(&"windmill", 11) == Rect2(576, 384, 192, 192), "Windmill atlas addresses last of 12 frames")
	_expect(RealmArt.frame_region(&"iron_smelter", 99) == Rect2(576, 192, 192, 192), "Industrial atlas clamps out-of-range frames")
	_expect(RealmArt.building_spec(&"mine").is_empty(), "Gold mine is not replaced by iron mine artwork")
	if ResourceLoader.exists(RealmArt.ROOT + "construcoes/fazenda.png"):
		var authored_farm: Sprite2D = RealmArt.make_building(&"farm", Vector2(96, 96))
		_expect(authored_farm != null, "Supplied farm atlas loads with installed art")
		if authored_farm != null:
			_expect(authored_farm.offset == -RealmArt.ANCHOR and not authored_farm.centered, "Farm uses original base anchor")
			authored_farm.free()
	var team: int = GameState.human_team
	var enemy: int = GameState.ai_team
	var player = GameState.get_player(team)
	var mini: Control = world.minimap
	mini.size = Vector2(300, 220)
	var here := Vector2(-32, 24)
	var projected: Vector2 = mini.world_to_minimap(here)
	_expect(mini.minimap_to_world(projected).distance_to(here) < 0.001, "Minimap coordinate round trip")
	var map_rect: Rect2 = mini.map_rect()
	_expect(is_equal_approx(map_rect.size.x / map_rect.size.y, 1.0), "Letterboxing preserves map aspect ratio")
	mini.pan_to(projected)
	_expect(world.camera.global_position.distance_to(Coords.to_pixels(here)) < 0.1, "Minimap camera recenter")
	var keep: Node2D = get_tree().get_first_node_in_group("keep_team_%d" % enemy)
	var own_keep: Node2D = get_tree().get_first_node_in_group("keep_team_%d" % team)
	mini.refresh_marks()
	_expect(mini.visible_actor_ids().has(own_keep.get_instance_id()) and not mini.visible_actor_ids().has(keep.get_instance_id()), "No enemy minimap intel through fog")
	world.fog.add_reveal(team, keep.world_position_2d(), 8.0, 2.0)
	mini.refresh_marks()
	_expect(mini.visible_actor_ids().has(keep.get_instance_id()), "Reveal shows enemy keep")
	world.fog.tick_reveals(2.0)
	mini.refresh_marks()
	_expect(not mini.visible_actor_ids().has(keep.get_instance_id()), "Explored terrain does not reveal live enemy keep")
	world.select_idle_worker_2d()
	_expect(Selection.units.size() == 1 and Selection.units[0].can_build() and Selection.units[0].state == UnitBody.STATE_IDLE, "Idle-worker shortcut selects worker")
	var worker = Selection.units[0]
	_expect(not world.tutorial.active and not world.tutorial._body.visible, "Tutorial is optional and collapsed")
	world.tutorial.start_guide()
	_expect(world.tutorial.completed.has(&"select") and world.tutorial.next_lesson() == &"move", "Actual worker selection advances tutorial")
	_expect(world.camera.global_position.distance_to(worker.global_position) < 0.1, "Idle worker shortcut focuses camera")
	world.issue_minimap_order_2d(Vector2(-30, 25))
	_expect(worker.state == UnitBody.STATE_MOVE, "Minimap sends movement command")
	_expect(world.tutorial.completed.has(&"move") and world.tutorial.next_lesson() == &"harvest", "Accepted movement advances tutorial")
	world._start_attack_move()
	world.issue_minimap_order_2d(Vector2(-28, 24))
	_expect(worker.state == UnitBody.STATE_ATTACK_MOVE and not world._attack_move_mode, "Minimap attack-move uses original CommandBus")
	_expect(world.tutorial.completed.has(&"attack"), "Out-of-order real offensive command is remembered")
	world.tutorial.observe_command({"team": enemy, "kind": &"harvest"}, {"ok": true, "applied": 1})
	world.tutorial.observe_command({"team": team, "kind": &"harvest"}, {"ok": false, "applied": 0})
	_expect(not world.tutorial.completed.has(&"harvest"), "Enemy and rejected commands do not advance tutorial")
	world.tutorial.observe_command({"team": team, "kind": &"harvest"}, {"ok": true, "applied": 1})
	_expect(world.tutorial.next_lesson() == &"build", "Accepted harvest order advances tutorial")
	world.tutorial.observe_building(enemy, &"farm")
	world.tutorial.observe_training(enemy, &"drudge")
	_expect(not world.tutorial.completed.has(&"build") and not world.tutorial.completed.has(&"train"), "Enemy completion cannot advance tutorial")
	world.tutorial.observe_building(team, &"farm")
	world.tutorial.observe_training(team, &"drudge")
	_expect(world.tutorial.next_lesson() == &"" and world.tutorial.completed.size() == 6, "All tutorial goals complete")
	world.tutorial._toggle_guide()
	_expect(not world.tutorial._body.visible, "Tutorial can be collapsed during play")
	world._start_plain_move()
	world.issue_minimap_order_2d(Vector2(-30, 25))
	_expect(worker.state == UnitBody.STATE_MOVE and not world._attack_move_mode, "Explicit Move button sends ordinary movement")
	var sites: Array[Vector2] = []
	for y in range(-8, 9, 4):
		for x in range(-8, 9, 4):
			var point: Vector2 = own_keep.world_position_2d() + Vector2(x, y)
			if world.placement_block_reason_2d(&"house", team, point).is_empty():
				var clear: bool = true
				for actor in get_tree().get_nodes_in_group("units"):
					if actor.world_position_2d().distance_to(point) < 4.0:
						clear = false
				if clear and (sites.is_empty() or sites[0].distance_to(point) >= 5.0):
					sites.append(point)
	_expect(sites.size() >= 2, "Found two clear construction sites")
	if sites.size() >= 2:
		var movable = world.spawn_building_2d(&"house", team, sites[0], true)
		var house_hp: int = movable.hp
		var gold_before: int = player.gold
		Selection.select_building(movable)
		world._refresh_commands()
		_expect(world._action_available(&"relocate", &"") and world._action_available(&"demolish", &""), "Owned building exposes management actions")
		_expect(not CommandBus.submit_native_2d(&"relocate_structure", enemy, [], movable, sites[1]).ok, "Foreign relocation rejected")
		_expect(not CommandBus.submit_native_2d(&"demolish_structure", enemy, [], movable).ok, "Foreign demolition rejected")
		_expect(not CommandBus.submit_native_2d(&"relocate_structure", team, [], movable, own_keep.world_position_2d()).ok, "Occupied relocation rejected")
		world._start_relocation_2d()
		_expect(world._finish_relocation_2d(sites[1]), "Move construction uses actual command")
		_expect(movable.world_position_2d().is_equal_approx(sites[1]) and movable.hp == house_hp and player.gold == gold_before, "Relocation retains health and stock")
		_expect(not NavSystem.grid.is_reserved_by(movable._owner, NavSystem.grid.world_to_cell(sites[0])) and NavSystem.grid.is_reserved_by(movable._owner, NavSystem.grid.world_to_cell(sites[1])), "Relocation replaces navigation reservation")
		world._demolish_target = movable
		world._confirm_demolition_2d()
		_expect(movable.dead and not NavSystem.grid.is_reserved_by(movable._owner, NavSystem.grid.world_to_cell(sites[1])), "Demolition releases navigation and removes structure")
		_expect(player.gold == gold_before and not player.buildings.has(movable), "Demolition has no resource exploit")
	_expect(not CommandBus.submit_native_2d(&"demolish_structure", team, [], own_keep).ok and not CommandBus.submit_native_2d(&"relocate_structure", team, [], own_keep, own_keep.world_position_2d() + Vector2(10,0)).ok, "Keep protected from both commands")
	Selection.select_building(own_keep)
	world.issue_minimap_order_2d(Vector2(-30, 30))
	_expect(own_keep.has_rally and own_keep.rally_point.is_equal_approx(Vector2(-30, 30)), "Minimap rally")
	var ids: Array[StringName] = FactionDB.producer_units(player.faction_id, own_keep.building_id)
	if not ids.is_empty():
		var id: StringName = ids[0]
		var old_gold: int = player.gold
		player.gold = 0
		_expect(not own_keep.can_enqueue_unit(id) and not world._action_available(&"train", id), "Cannot afford training")
		_expect(own_keep.training_block_reason(id).contains("Ouro insuficiente"), "Recruitment explains insufficient gold")
		world._refresh_commands()
		var recruit: Button
		for child in world._command_panel.get_children():
			if child.get_meta("action_kind", &"") == &"train" and child.get_meta("action_id", &"") == id:
				recruit = child
				break
		_expect(is_instance_valid(recruit), "Recruitment card created")
		_expect(world._active_command_category == &"train", "Selecting a producer opens recruitment by default")
		if is_instance_valid(recruit):
			_expect(recruit.visible, "Recruitment card visible in its category")

		if is_instance_valid(recruit):
			_expect(recruit.disabled and recruit.icon != null, "Unavailable recruitment still has role or portrait icon")
			_expect(recruit.tooltip_text.contains("Ouro insuficiente") and recruit.tooltip_text.contains("Vida:"), "Recruitment tooltip shows real requirements and attributes")
			_expect(recruit.text.contains("%d ouro" % FactionDB.unit_train_cost(id)), "Recruitment card shows actual price")

		player.gold = 10000
		_expect(own_keep.can_enqueue_unit(id) and world._action_available(&"train", id), "Training affordability refresh")
		world._refresh_action_availability()
		if is_instance_valid(recruit):
			_expect(not recruit.disabled and recruit.tooltip_text.contains("Disponível para recrutar"), "Recruitment card updates as funds change")
		_expect(own_keep.training_block_reason(id).is_empty(), "Ready producer has no denial reason")

		var money: int = player.gold
		_expect(own_keep.can_enqueue_unit(id) and player.gold == money, "Availability check never spends gold")
		_expect(own_keep.enqueue_unit(id), "Training queued")
		world._refresh_match_hud()
		_expect(world._queue_details.text.contains("Treinando:") and world._queue_details.text.contains("Fila"), "Queue progress shown")
		player.gold = old_gold
	var pair_id: StringName = FactionDB.HOUNDAR_PAIR_TRAIN_UNIT
	var batch: int = FactionDB.unit_train_batch_count(pair_id)
	_expect(batch > 1 and world._recruit_caption(pair_id).contains("×%d" % batch), "Batch recruitment displays unit quantity")
	_expect(world._recruit_caption(pair_id).contains("%d ouro" % FactionDB.unit_train_cost(pair_id)), "Batch recruitment uses canonical batch price")
	_expect(world._recruit_icon(pair_id, team) != null, "Recruitment icon works for other faction roles")
	world._focus_home_keep()
	_expect(world.camera.global_position.distance_to(own_keep.global_position) < 0.1, "Home focuses keep")

	# Mixed formations preserve single-unit commands and avoid reserved cells.
	var melee = world.spawn_unit_2d(&"thornblade", team, Vector2(-42, -40))
	var ranged = world.spawn_unit_2d(&"briar_caster", team, Vector2(-42, -38))
	var builder = world.spawn_unit_2d(&"grovekeeper", team, Vector2(-42, -36))
	var troop: Array[Node] = [builder, ranged, melee]
	var destination := Vector2(-30, -38)
	var slots: Array[Vector2] = CommandBus.native_formation_destinations(troop, destination)
	_expect(slots.size() == troop.size(), "Formation has a destination per unit")
	_expect(slots[2].x > slots[1].x and slots[1].x > slots[0].x, "Melee, ranged and workers occupy separate ranks")
	_expect(slots[0] != slots[1] and slots[0] != slots[2] and slots[1] != slots[2], "Formation destinations are distinct")
	NavSystem.reserve_area_2d("formation-test", destination, Vector2(4, 4))
	var blocked_slots: Array[Vector2] = CommandBus.native_formation_destinations(troop, destination)
	for point in blocked_slots:
		_expect(NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(point)), "Formation finds a walkable destination")
	_expect(blocked_slots[0] != blocked_slots[1] and blocked_slots[0] != blocked_slots[2] and blocked_slots[1] != blocked_slots[2], "Obstacle does not merge formation slots")
	NavSystem.release_area_2d("formation-test")
	NavSystem.reserve_area_2d("formation-full-block-test", destination, Vector2(40, 40))
	var unavailable: Array[Vector2] = CommandBus.native_formation_destinations(troop, destination)
	for point in unavailable:
		_expect(not point.is_finite(), "Fully blocked formation has no invalid finite destination")
	var denied: Dictionary = CommandBus.submit_native_2d(&"move", team, troop, null, destination)
	_expect(not bool(denied.get("ok", false)), "Fully blocked formation rejects group move")
	NavSystem.release_area_2d("formation-full-block-test")
	# Explicit speeds make the pace test independent of roster balance.
	for unit in troop:
		unit.data = unit.data.duplicate(true)
	builder.data["move_speed"] = 1.0
	ranged.data["move_speed"] = 3.0
	melee.data["move_speed"] = 5.0
	var order: Dictionary = CommandBus.submit_native_2d(&"attack_move", team, troop, null, destination)
	_expect(int(order.get("applied", 0)) == 3, "Group attack-move dispatches through CommandBus")
	var slow_speed: float = minf(builder.get_effective_move_speed(), minf(ranged.get_effective_move_speed(), melee.get_effective_move_speed()))
	for unit in troop:
		_expect(unit.state == UnitBody.STATE_ATTACK_MOVE, "Group unit retains attack-move behavior")
		_expect(is_equal_approx(unit.march_move_speed_2d(), slow_speed), "Moving group shares the slowest active pace")
	builder.stop()
	var remaining_speed: float = minf(ranged.get_effective_move_speed(), melee.get_effective_move_speed())
	_expect(is_equal_approx(melee.march_move_speed_2d(), remaining_speed), "Stopped member no longer limits the march")
	melee.move_to_2d(destination)
	_expect(is_equal_approx(melee.march_move_speed_2d(), melee.get_effective_move_speed()), "Individual order releases shared march pace")
	for unit in troop:
		unit.stop()
		unit.queue_free()

	# Two ranks of the same role keep their front/back and lateral order,
	# even when the selection array is shuffled.
	var rear_left = world.spawn_unit_2d(&"thornblade", team, Vector2(-48, -45))
	var rear_right = world.spawn_unit_2d(&"thornblade", team, Vector2(-48, -41))
	var front_left = world.spawn_unit_2d(&"thornblade", team, Vector2(-44, -45))
	var front_right = world.spawn_unit_2d(&"thornblade", team, Vector2(-44, -41))
	var ranks: Array[Node] = [rear_right, front_left, rear_left, front_right]
	var ranked_slots: Array[Vector2] = CommandBus.native_formation_destinations(ranks, Vector2(-30, -43))
	_expect(ranked_slots[1].x > ranked_slots[2].x and ranked_slots[3].x > ranked_slots[0].x, "Front and rear soldiers retain their respective ranks")
	_expect(ranked_slots[1].y < ranked_slots[3].y and ranked_slots[2].y < ranked_slots[0].y, "Each rank retains lateral order")
	# Alternative layouts share the same walkable slot allocator.
	var line_slots: Array[Vector2] = CommandBus.native_formation_destinations(ranks, Vector2(-30, -43), &"line")
	var column_slots: Array[Vector2] = CommandBus.native_formation_destinations(ranks, Vector2(-30, -43), &"column")
	for i in range(ranks.size()):
		_expect(line_slots[i].is_finite() and column_slots[i].is_finite(), "Alternative formations have valid destinations")
		_expect(line_slots[i].x == line_slots[0].x, "Line spreads soldiers across one rank")
		_expect(column_slots[i].y == column_slots[0].y, "Column stacks soldiers along the march direction")
		for j in range(i):
			_expect(line_slots[i] != line_slots[j] and column_slots[i] != column_slots[j], "Alternative formations have unique slots")
	_expect(CommandBus.native_formation_destinations(ranks, Vector2(-30, -43), &"invalid") == ranked_slots, "Unknown formation falls back to compact")
	Selection.select_units(ranks)
	world._refresh_commands()
	var formation_button: Button
	for button in world._command_panel.get_children():
		if button.get_meta("action_id", &"") == &"formation":
			formation_button = button
			break
	_expect(is_instance_valid(formation_button), "Formation selector available for multiple troops")
	if is_instance_valid(formation_button):
		formation_button.pressed.emit()
		_expect(world._formation_mode_2d == &"line" and formation_button.text.contains("Linha"), "Selector cycles to line")
		world.issue_ground_order_2d(Vector2(-30, -43), true)
		for i in range(ranks.size()):
			_expect(ranks[i].move_target == line_slots[i] and ranks[i].state == UnitBody.STATE_ATTACK_MOVE, "Attack-move uses selected line formation")
		formation_button.pressed.emit()
		_expect(world._formation_mode_2d == &"column", "Selector cycles to column")
		world.issue_patrol_order_2d(Vector2(-30, -43))
		for i in range(ranks.size()):
			_expect(ranks[i].patrol_active and ranks[i].patrol_destination == column_slots[i], "Patrol uses selected column formation")
		formation_button.pressed.emit()
		_expect(world._formation_mode_2d == &"compact", "Selector returns to compact")
	Selection.clear()
	for unit in ranks:
		unit.stop()
		unit.queue_free()

	# Stress the broadphase with separated groups, without a graphics benchmark.
	var army: Array[Node] = []
	for i in range(120):
		var at := Vector2(-55.0 + float(i % 12) * 2.0, -55.0 + float(i / 12) * 2.0)
		army.append(world.spawn_unit_2d(&"thornblade", team, at))
	# Test large selections in an isolated navigation grid, with a central
	# obstacle. Compare every pair against the old exact spacing rule.
	var live_grid = NavSystem.grid
	var formation_grid = preload("res://scripts/native2d/nav_grid_2d.gd").new()
	formation_grid.build_grid(80, 80)
	formation_grid.reserve_area("army-obstacle", Vector2.ZERO, Vector2(5, 7))
	NavSystem.grid = formation_grid
	var base_spacing: float = 1.5
	for actor in army:
		base_spacing = maxf(base_spacing, actor.body_radius_2d() * 2.0 + 0.5)
	for mode in [&"compact", &"line", &"column"]:
		var planned: Array[Vector2] = CommandBus.native_formation_destinations(army, Vector2.ZERO, mode)
		var spacing: float = base_spacing if mode == &"compact" else ceilf(base_spacing)
		var valid: bool = planned.size() == army.size()
		var separated: bool = true
		for i in range(planned.size()):
			if not planned[i].is_finite() or not formation_grid.is_cell_walkable(formation_grid.world_to_cell(planned[i])):
				valid = false
				continue
			for j in range(i):
				if planned[j].is_finite() and planned[i].distance_squared_to(planned[j]) < spacing * spacing * 0.81:
					separated = false
		_expect(valid, "120 soldiers receive walkable slots: " + String(mode))
		_expect(separated, "120 soldiers preserve exact minimum spacing: " + String(mode))
		_expect(planned == CommandBus.native_formation_destinations(army, Vector2.ZERO, mode), "Large formation remains deterministic: " + String(mode))
	# Support heroes occupy a protected middle rank in every layout.
	# Use the isolated grid to compare role ordering without terrain bias.
	var formation_captain = world.spawn_unit_2d(&"captain_lieutenant", team, Vector2(30, -24))
	var formation_warlord = world.spawn_unit_2d(&"kazran", team, Vector2(30, -22))
	var formation_jarl = world.spawn_unit_2d(&"vrenn_jarl", team, Vector2(30, -20))
	var formation_infantry = world.spawn_unit_2d(&"thornblade", team, Vector2(30, -18))
	var formation_archer = world.spawn_unit_2d(&"briar_caster", team, Vector2(30, -16))
	var formation_worker = world.spawn_unit_2d(&"grovekeeper", team, Vector2(30, -14))
	var hero_formation: Array[Node] = [formation_worker, formation_captain, formation_archer, formation_jarl, formation_warlord, formation_infantry]
	var hero_destination := Vector2(52, -19)
	_expect(CommandBus._native_formation_role(formation_jarl) == CommandBus._native_formation_role(formation_infantry), "Assault hero retains front-line role")
	_expect(CommandBus._native_formation_role(formation_captain) == CommandBus._native_formation_role(formation_warlord), "Healing and buff heroes share support role")
	for mode in [&"compact", &"line", &"column"]:
		var hero_slots: Array[Vector2] = CommandBus.native_formation_destinations(hero_formation, hero_destination, mode)
		_expect(hero_slots.size() == hero_formation.size(), "Hero formation contains every member")
		_expect(minf(hero_slots[3].x, hero_slots[5].x) > maxf(hero_slots[1].x, hero_slots[4].x), "Support heroes behind melee and assault hero: " + String(mode))
		_expect(minf(hero_slots[1].x, hero_slots[4].x) > hero_slots[2].x and hero_slots[2].x > hero_slots[0].x, "Support heroes ahead of ranged and workers: " + String(mode))
		for point in hero_slots:
			_expect(point.is_finite() and formation_grid.is_cell_walkable(formation_grid.world_to_cell(point)), "Hero formation uses walkable slots")
	var hero_slots_expected: Array[Vector2] = CommandBus.native_formation_destinations(hero_formation, hero_destination, &"line")
	var hero_order: Dictionary = CommandBus.submit_native_2d(&"attack_move", team, hero_formation, null, hero_destination, {"formation": "line"})
	_expect(int(hero_order.get("applied", 0)) == hero_formation.size(), "Mixed hero formation uses actual attack-move order")
	for i in range(hero_formation.size()):
		_expect(hero_formation[i]._attack_move_goal == hero_slots_expected[i], "Hero group receives calculated destination")
	_expect(formation_captain._march_group.get("token") == formation_infantry._march_group.get("token") and not formation_captain._march_group.is_empty(), "Support hero marches at shared army pace")
	for actor in hero_formation:
		actor.stop()
		actor.queue_free()
	NavSystem.grid = live_grid
	var query := Vector2(-52, -52)
	var radius: float = 4.0
	var nearby: Array = world.nearby_units_2d(query, radius)
	var naive: Array = []
	for actor in get_tree().get_nodes_in_group("units"):
		if is_instance_valid(actor) and not actor.dead and actor.world_position_2d().distance_to(query) <= radius:
			naive.append(actor)
	_expect(nearby.size() == naive.size(), "Spatial index returns exact neighborhood")
	for actor in naive:
		_expect(nearby.has(actor), "No missing nearby unit")
	_expect(world.unit_index.last_candidates < world.unit_index.indexed_count, "Broadphase avoids scanning entire army on this fixture")
	var added = world.spawn_unit_2d(&"thornblade", team, query)
	_expect(world.nearby_units_2d(query, radius).has(added), "Spawn invalidates cache")
	added.apply_damage(added.hp * 3)
	_expect(not world.nearby_units_2d(query, radius).has(added), "Dead actor excluded immediately")
	# Buildings are indexed separately, including their footprint edges.
	var structure_at := Vector2(55, 50)
	var tower = world.spawn_building_2d(&"tower", enemy, structure_at, true)
	var edge: float = maxf(tower.get_footprint().x, tower.get_footprint().y) * 0.5
	var edge_query: Vector2 = structure_at + Vector2(edge + 1.0, 0)
	var building_neighbors: Array = world.nearby_buildings_2d(edge_query, 1.1, enemy)
	_expect(building_neighbors.has(tower), "Building broadphase preserves attack distance measured from footprint")
	_expect(not world.nearby_buildings_2d(edge_query, 0.5, enemy).has(tower), "Building broadphase rejects out-of-range edge")
	var corner_query: Vector2 = structure_at + tower.get_footprint() * 0.5 + Vector2(0.5, 0.5)
	_expect(world.nearby_buildings_2d(corner_query, 0.8, enemy).has(tower), "Building broadphase includes reachable rectangular corners")
	_expect(not world.nearby_buildings_2d(corner_query, 0.6, enemy).has(tower), "Corner distance preserves exact weapon range")
	_expect(not world.nearby_buildings_2d(edge_query, 1.1, team).has(tower), "Building broadphase filters owner")
	var building_candidates: int = world.building_index.last_candidates
	tower.apply_damage(tower.hp * 3)
	_expect(not world.nearby_buildings_2d(edge_query, 1.1, enemy).has(tower), "Destroyed structure excluded immediately")
	var replacement = world.spawn_building_2d(&"tower", enemy, structure_at, true)
	_expect(world.nearby_buildings_2d(edge_query, 1.1, enemy).has(replacement), "New structure invalidates building index")
	# Tower art is driven by an actual shot, not an idle looping atlas.
	var tower_test_target = world.spawn_unit_2d(&"footguard", team, structure_at + Vector2(2, 0))
	world.invalidate_unit_spatial_index()
	_expect(is_zero_approx(replacement._tower_fire_art_left), "Idle tower has no firing animation")
	var actual_target: Node2D = replacement._tower_target_2d(world)
	_expect(is_instance_valid(actual_target), "Tower sees a target for firing art probe")
	if is_instance_valid(actual_target):
		var target_hp: int = actual_target.hp
		replacement._tower_tick(0.0)
		_expect(actual_target.hp < target_hp and replacement._tower_fire_art_left > 0.0, "Actual tower damage starts one authored firing cycle")
		var was_in_fog: bool = replacement._in_fog
		replacement._in_fog = false
		replacement._process(0.3)
		if is_instance_valid(replacement._sprite):
			_expect(replacement._sprite.texture.region == RealmArt.frame_region(&"tower", 2), "Installed tower atlas advances to authored attack frame")
		replacement._in_fog = true
		replacement._process(replacement._tower_art_duration_2d())
		_expect(is_zero_approx(replacement._tower_fire_art_left), "Hidden tower firing presentation expires")
		replacement._in_fog = false
		replacement._process(0.0)
		if is_instance_valid(replacement._sprite):
			_expect(replacement._sprite.texture.region == RealmArt.frame_region(&"tower", 0), "Revealed idle tower returns to first frame")
		replacement._in_fog = was_in_fog
	if is_instance_valid(tower_test_target) and not tower_test_target.dead:
		tower_test_target.apply_damage(tower_test_target.hp * 3)
	print("[BUILDING BROADPHASE] local candidates=", building_candidates)
	# Visual profiles must preserve original faction identities independently
	# of the optional Tiny Swords pack and team ownership colors.
	var catalog = preload("res://scripts/data/faction_catalog.gd")
	var building_roles: Array[StringName] = []
	for id in [&"keep", &"tower", &"farm", &"mine", &"barracks", &"archery", &"stable"]:
		var structure = own_keep if id == &"keep" else world.spawn_building_2d(id, team, Vector2(25 + building_roles.size() * 4, -65), true)
		var profile: Dictionary = structure.visual_profile_2d()
		_expect(profile.field == Color(catalog.faction(player.faction_id).field), "Building uses original faction field color")
		_expect(profile.charge == Color(catalog.faction(player.faction_id).charge), "Building uses original faction charge color")
		_expect(not building_roles.has(profile.role), "Building roles have distinct presentation identifiers")
		building_roles.append(profile.role)
		if not structure.is_keep():
			structure.apply_damage(structure.hp * 3)
	var factions: Dictionary = {}
	for faction in catalog.ORDER:
		var spec: Dictionary = catalog.faction(faction)
		_expect(not factions.has(spec.field), "Faction field colors distinguish all eight factions")
		factions[spec.field] = true
	var herald = world.spawn_unit_2d(&"thornblade", team, Vector2(25, -55))
	var colors: Array[Color] = herald.visual_faction_colors_2d()
	var herald_profile: Dictionary = catalog.faction(herald.get_faction_id())
	_expect(colors[0] == Color(herald_profile.field) and colors[1] == Color(herald_profile.charge), "Fallback infantry uses catalog palette")
	# Construction preview uses exactly the same placement rules as orders.
	Selection.select_units([worker])
	var saved_gold: int = player.gold
	player.gold = 10000
	var site := Vector2.INF
	var home: Vector2 = own_keep.world_position_2d()
	for y in range(-16, 17, 2):
		for x in range(-16, 17, 2):
			var candidate: Vector2 = home + Vector2(x, y)
			if world.can_place_2d(&"farm", team, candidate, worker):
				site = candidate
				break
		if site.is_finite():
			break
	_expect(site.is_finite(), "Find legal site for construction preview")
	if site.is_finite():
		_expect(world.build_preview_reason_2d(&"farm", site).is_empty(), "Valid placement preview agrees with authoritative validator")
		var obstruction = world.spawn_building_2d(&"farm", team, site, true)
		_expect(not world.can_place_2d(&"farm", team, site, worker) and not world.build_preview_reason_2d(&"farm", site).is_empty(), "Preview rejects occupied site")
		obstruction.apply_damage(obstruction.hp * 3)
		_expect(world.can_place_2d(&"farm", team, site, worker) and world.build_preview_reason_2d(&"farm", site).is_empty(), "Destruction immediately frees preview site")
		player.gold = 0
		_expect(world.build_preview_reason_2d(&"farm", site).contains("Ouro"), "Preview explains insufficient gold")
		player.gold = 10000
	_expect(world.placement_block_reason_2d(&"farm", team, Vector2(9999, 9999), worker).contains("limites"), "Placement explains map boundary")
	_expect(world.placement_block_reason_2d(&"farm", team, Vector2.INF, worker).contains("inválida"), "Nonfinite positions rejected")
	world._refresh_commands()
	var build_button: Button
	for child in world._command_panel.get_children():
		if child.get_meta("action_kind", &"") == &"build" and child.get_meta("action_id", &"") == &"farm":
			build_button = child
			break
	_expect(is_instance_valid(build_button), "Construction action exists")
	if is_instance_valid(build_button):
		_expect(build_button.icon != null and build_button.tooltip_text.contains("Área:"), "Construction action shows icon and actual footprint")
	player.gold = saved_gold
	# Mixed selection shows one card per selected type, with live totals.
	var roster_a = world.spawn_unit_2d(&"thornblade", team, Vector2(45, 40))
	var roster_b = world.spawn_unit_2d(&"thornblade", team, Vector2(46, 40))
	var roster_archer = world.spawn_unit_2d(&"briar_caster", team, Vector2(47, 40))
	var roster_enemy = world.spawn_unit_2d(&"drudge", enemy, Vector2(48, 40))
	Selection.select_units([roster_a, roster_b, roster_archer, roster_enemy])
	var grouped: Dictionary = world.selection_roster_2d()
	_expect(grouped.size() == 2 and grouped[&"thornblade"].count == 2, "Roster groups selected allies by exact unit type and excludes enemies")
	_expect(world._selection_strip.get_child_count() == 2 and world._selection_scroll.visible, "Selection shows one card per type")
	var infantry_card: Button = world._selection_buttons[&"thornblade"]
	roster_a.hp = 1
	roster_a.add_status_effect(&"burn", 1.0, 3.0)
	world._refresh_selection_strip()
	grouped = world.selection_roster_2d()
	_expect(grouped[&"thornblade"].hp == roster_a.hp + roster_b.hp and grouped[&"thornblade"].affected == 1, "Roster tracks live health and effects")
	_expect(world._selection_buttons[&"thornblade"] == infantry_card and infantry_card.text.contains("Efeitos 1"), "Roster updates without replacing existing card")
	world._filter_selected_type(&"thornblade")
	_expect(Selection.units.size() == 2 and Selection.units.has(roster_a) and Selection.units.has(roster_b), "Type filter selects only matching previously selected friendly units")
	roster_b.apply_damage(roster_b.hp * 3)
	world._refresh_selection_strip()
	_expect(world.selection_roster_2d()[&"thornblade"].count == 1, "Dead units removed from roster")
	Selection.select_building(own_keep)
	_expect(not world._selection_scroll.visible and world._selection_strip.get_child_count() == 0, "Building selection hides troop roster")
	# Notices reflect only friendly events, coalesce repeated production,
	# retain urgent alerts under load and expire after their display time.
	world._match_notices.clear()
	GameState.notify_unit_trained(enemy, &"drudge")
	_expect(world._match_notices.is_empty(), "Enemy training never appears in friendly event feed")
	GameState.notify_unit_trained(team, &"thornblade")
	GameState.notify_unit_trained(team, &"thornblade")
	_expect(world._match_notices.size() == 1 and world._notice_label.text.contains("×2"), "Repeated friendly events coalesce")
	world._notice_base_attack(team, enemy, &"keep")
	for i in range(8):
		world._push_match_notice("fixture:%d" % i, "Fixture %d" % i)
	_expect(world._match_notices.size() == world.NOTICE_LIMIT, "Event feed is bounded")
	_expect(world._notice_label.text.contains("sob ataque"), "Routine notices preserve urgent warning")
	world._tick_match_notices(6.0)
	_expect(world._match_notices.is_empty() and world._notice_label.text.is_empty(), "Event feed expires")
	_expect(world.combat_value_visible_2d(own_keep) and not world.combat_value_visible_2d(keep), "Floating combat numbers follow fog visibility")
	world.spawn_combat_value_2d(own_keep, 20, false)
	_expect(world._floating_values.is_empty(), "Headless avoids allocating cosmetic combat labels")
	# Native sound router accepts local orders only and prioritizes warnings.
	AudioDirector._native_cue_times.clear()
	AudioDirector._native_cue_until = 0
	AudioDirector._native_cue_priority = 0.0
	var last_audio: Dictionary = AudioDirector.last_event()
	world._native_command_sound({"team": enemy, "kind": "move"}, {"applied": 1})
	_expect(AudioDirector.last_event() == last_audio, "Enemy commands do not emit local audio")
	world._native_command_sound({"team": team, "kind": "move"}, {"applied": 1})
	_expect(AudioDirector.last_event().kind == &"order_move", "Friendly movement emits acknowledgement")
	_expect(AudioDirector.play_native_event(&"order_move", player.faction_id).is_empty(), "Repeated cue is rate-limited")
	world._notice_base_attack(team, enemy, &"keep")
	_expect(AudioDirector.last_event().kind == &"base_attack", "Base attack overrides routine order sound")
	_expect(AudioDirector.play_native_event(&"combat_hit", player.faction_id).is_empty(), "Hit cannot interrupt urgent warning")
	AudioDirector._native_cue_until = 0
	AudioDirector._native_cue_times.clear()
	world._native_command_sound({"team": team, "kind": "hero_power"}, {"applied": 1})
	_expect(AudioDirector.last_event().kind == &"hero_power", "Successful power emits distinct cue")
	# Cosmetic particles use one drawing node and a hard allocation bound.
	var ambient = preload("res://scripts/native2d/ambient_fx_2d.gd").new()
	ambient.setup("desert", 7421)
	_expect(ambient.surface_color() == Color("#d8b87c"), "Climate uses desert dust palette")
	for i in range(20):
		ambient.emit_at(Vector2.ZERO, &"dust", 24)
	_expect(ambient.particles.size() == ambient.LIMIT, "Particle allocation is bounded")
	_expect(ambient.emit_at(Vector2.INF, &"dust", 2) == 0, "Invalid particle positions ignored")
	ambient.tick_particles(3.0)
	_expect(ambient.particles.is_empty(), "All expired particles released")
	ambient.setup("glacier", 7421)
	_expect(ambient.surface_color() == Color("#d3e6ec"), "Glacier uses snow palette")
	ambient.emit_at(Vector2.ZERO, &"rubble", 18)
	_expect(ambient.particles.size() == 18 and ambient.get_child_count() == 0, "Rubble draws without per-particle nodes")
	ambient.free()
	_expect(not is_instance_valid(world._ambient_fx), "Headless skips ambient presentation layer")
	# Static decoration and climate style must never affect simulation.
	var landscape_script = preload("res://scripts/native2d/landscape_style_2d.gd")
	var landscape = landscape_script.new()
	var other_landscape = landscape_script.new()
	var before_revision: int = NavSystem.get_revision()
	landscape.setup("desert", Vector2(4480, 4480), 7421)
	other_landscape.setup("desert", Vector2(4480, 4480), 7421)
	_expect(landscape.details.size() > 0 and landscape.details.size() <= landscape_script.MAX_DETAILS, "Static decoration has bounded density")
	_expect(landscape.details == other_landscape.details, "Same seed produces identical ground detail")
	_expect(landscape.profile.ground != landscape_script.profile_for("glacier").ground, "Desert and glacier have distinct lighting")
	_expect(landscape.get_child_count() == 0 and NavSystem.get_revision() == before_revision, "Surface decoration creates no collision or navigation updates")
	_expect(own_keep.shadow_tint == world.landscape_profile.shadow and own_keep.shadow_direction == world.landscape_profile.direction, "Buildings inherit climate-specific shadow")
	_expect(world.terrain.self_modulate == world.landscape_profile.ground, "Terrain uses map lighting")
	landscape.free()
	other_landscape.free()
	# Authored surface enhancements remain cosmetic and deterministic.
	var surface_script = preload("res://scripts/native2d/prop_2d.gd")
	var outline: PackedVector2Array = surface_script.surface_outline_2d(32.0, 1)
	_expect(outline.size() == 40 and outline == surface_script.surface_outline_2d(32.0, 1), "Liquid outline reproducible")
	_expect(outline != surface_script.surface_outline_2d(32.0, 2), "Liquid silhouettes have variants")
	for point in outline:
		_expect(point.is_finite() and point.length() < 80.0, "Liquid outline finite and bounded")
	_expect(world.ground_feature_kind_2d("salt_river_bend", 0) == &"river" and world.ground_feature_kind_2d("ulpian_capital", 4) == &"coast", "River and coast use authored patches")
	_expect(world.ground_feature_kind_2d("spine_pass", 0) == &"rocky_trail" and world.ground_feature_kind_2d("idrisar_caravan", 0) == &"sand_trail", "Trails use authored patches")
	_expect(world.ground_feature_kind_2d("forest_crossing", 0) == &"", "No arbitrary roads added to unmarked terrain")
	var feature_layer := Node2D.new()
	var nav_before: int = NavSystem.get_revision()
	world._add_ground_feature_2d(feature_layer, Vector2.ZERO, 0.2, Vector2(100, 400), &"river")
	_expect(feature_layer.get_child_count() == 1 and NavSystem.get_revision() == nav_before, "Ground feature is cosmetic")
	feature_layer.free()
	# Facing and directional animation selection are presentation-only.
	_expect(UnitBody.directional_attack_2d(Vector2.RIGHT) == &"attack" and UnitBody.directional_attack_2d(Vector2.LEFT) == &"attack", "Horizontal attack uses shared frames")
	_expect(UnitBody.directional_attack_2d(Vector2.UP) == &"attack_up" and UnitBody.directional_attack_2d(Vector2.DOWN) == &"attack_down", "Vertical lancer attacks use directional frames")
	_expect(UnitBody.directional_attack_2d(Vector2(-1,-1)) == &"attack_up_right" and UnitBody.directional_attack_2d(Vector2(1,1)) == &"attack_down_right", "Diagonal attacks use directional frames")
	var rider = world.spawn_unit_2d(&"tusker_rider", team, Vector2(42, 44))
	_expect(is_instance_valid(rider._sprite), "Original mounted frames available independently of optional pack")
	if is_instance_valid(rider._sprite):
		rider._face_2d(rider.world_position_2d() + Vector2.LEFT)
		_expect(rider._sprite.flip_h, "Facing left flips mounted sprite")
		rider._face_2d(rider.world_position_2d() + Vector2.RIGHT)
		_expect(not rider._sprite.flip_h, "Facing right restores mounted sprite")
		_expect(rider._movement_animation_2d(0.0) == &"idle" and rider._movement_animation_2d(3.5) == &"walk", "Stopped and slow cavalry select correct animation")
		var has_run: bool = rider._sprite.get_meta("original_art", false) and rider._sprite.sprite_frames.has_animation(&"run")
		_expect(rider._movement_animation_2d(8.0) == (&"run" if has_run else &"walk"), "Fast cavalry uses authored run when available")
		if has_run:
			rider._play_animation(rider._movement_animation_2d(8.0))
			_expect(rider._requested_animation == &"run", "Movement selector reaches real run animation")
			rider._play_animation(rider._movement_animation_2d(4.0))
			_expect(rider._requested_animation == &"walk", "Reduced march speed restores walk")
		rider._sprite.play(&"walk")
		rider._sprite.frame = 2
		var visible_frame: Texture2D = rider._sprite.sprite_frames.get_frame_texture(&"walk", 2)
		var fallen = preload("res://scripts/native2d/corpse_2d.gd").new()
		fallen.setup(rider, rider._sprite)
		_expect(fallen.get_child_count() == 1 and fallen.get_child(0).texture == visible_frame, "Corpse preserves last animation frame")
		_expect(fallen.available(), "Cosmetic fall does not delay corpse availability")
		fallen.free()
	# Exercise the authored-death path without requiring binary assets
	# in a source-only test checkout, then check the real sheet if present.
	var death_frames := SpriteFrames.new()
	death_frames.add_animation(&"death")
	death_frames.set_animation_loop(&"death", false)
	death_frames.set_animation_speed(&"death", 10.0)
	for index in range(3):
		var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(float(index) * 0.4, 0.5, 0.5))
		death_frames.add_frame(&"death", ImageTexture.create_from_image(image))
	var death_source := AnimatedSprite2D.new()
	death_source.sprite_frames = death_frames
	death_source.set_meta("original_art", true)
	death_source.flip_h = true
	death_source.offset = Vector2(0, -40)
	var authored_corpse = preload("res://scripts/native2d/corpse_2d.gd").new()
	authored_corpse.setup(rider, death_source)
	_expect(authored_corpse.available() and is_instance_valid(authored_corpse._authored_death), "Authored death is a cosmetic corpse, immediately available")
	if is_instance_valid(authored_corpse._authored_death):
		var pose: AnimatedSprite2D = authored_corpse._authored_death
		_expect(pose.sprite_frames == death_frames and pose.animation == &"death" and pose.flip_h and pose.offset == death_source.offset, "Death uses supplied frames and preserves visual alignment")
		if DisplayServer.get_name().to_lower() == "headless":
			_expect(pose.frame == 2, "Headless corpse keeps final authored frame")
	_expect(authored_corpse.consume() and not authored_corpse.available(), "Authored death never delays corpse consumption")
	death_source.free()
	authored_corpse.free()
	var axe = world.spawn_unit_2d(&"pit_reaver", team, Vector2(42, 47))
	if ResourceLoader.exists("res://assets/banners_tropas/axe_warrior/sprite_frames.tres"):
		_expect(is_instance_valid(axe._sprite) and axe._sprite.get_meta("original_art", false), "Axe warrior uses the supplied troop atlas")
		if is_instance_valid(axe._sprite):
			var axe_corpse = preload("res://scripts/native2d/corpse_2d.gd").new()
			axe_corpse.setup(axe, axe._sprite)
			_expect(is_instance_valid(axe_corpse._authored_death) and axe_corpse._authored_death.sprite_frames.get_frame_count(&"death") == 8, "Actual eight-frame axe death is used")
			axe_corpse.free()
	axe.apply_damage(axe.hp * 3)
	if ResourceLoader.exists("res://assets/banners_tropas/monk/sprite_frames.tres"):
		var monk = world.spawn_unit_2d(&"master_oran", team, Vector2(37, 45))
		var opponent = world.spawn_unit_2d(&"footguard", enemy, Vector2(40, 45))
		_expect(is_instance_valid(monk._sprite) and monk._sprite.get_meta("original_art", false), "Monk uses the authored animation set")
		var before_hurt: int = monk.hp
		monk.apply_damage(20, opponent)
		_expect(monk.hp < before_hurt and monk._requested_animation == &"hurt" and monk.state == UnitBody.STATE_IDLE, "Actual incoming damage triggers hurt without changing orders")
		monk._attack_anim_left = 0.0
		var before_heal: int = monk.hp
		_expect(monk.use_power_2d(&"oran_sap_surge", monk.world_position_2d()), "Existing monk healing power succeeds")
		_expect(monk.hp > before_heal and monk._requested_animation == &"heal" and monk.get_power_cooldown(&"oran_sap_surge") > 0.0, "Successful real heal plays authored healing sequence")
		monk.move_to_2d(Vector2(37, 39))
		_expect(not monk._play_authored_action_2d(&"hurt") and monk.state == UnitBody.STATE_MOVE, "Moving monk is not stopped by a cosmetic pose")
		monk.apply_damage(monk.hp * 3)
		opponent.apply_damage(opponent.hp * 3)
	if ResourceLoader.exists("res://assets/banners_tropas/elite_templar/sprite_frames.tres"):
		var templar = world.spawn_unit_2d(&"sunward_templar", team, Vector2(35, 45))
		var shield_test = world.spawn_unit_2d(&"footguard", team, Vector2(36, 45))
		var shield_enemy = world.spawn_unit_2d(&"footguard", enemy, Vector2(34, 45))
		world.invalidate_unit_spatial_index()
		var before_block: int = templar.hp
		templar.apply_damage(40, shield_enemy)
		# The test match may use another faction: verify the pose without
		# inventing a new mitigation rule or modifying faction identity.
		if before_block - templar.hp < 40:
			_expect(templar._requested_animation == &"block", "Actual mitigated attack selects the shield block pose")
		else:
			_expect(templar._requested_animation != &"block", "Unmitigated hit does not falsely signal a block")
		_expect(templar._play_authored_action_2d(&"block") and templar.state == UnitBody.STATE_IDLE, "Supplied shield sequence is usable without altering simulation")
		for actor in [templar, shield_test, shield_enemy]:
			actor.apply_damage(actor.hp * 3)
	# Context tabs must hide unrelated actions without deleting them.
	Selection.select_units([worker])
	world._refresh_commands()
	_expect(world._active_command_category == &"build", "Worker selection opens construction")
	var action_count: int = world._command_panel.get_child_count()
	_expect(world._command_tabs.get_child_count() >= 2, "Construction and orders have separate tabs")
	world._select_command_category(&"orders")
	for action in world._command_panel.get_children():
		_expect(action.visible == (action.get_meta("command_category") == &"orders"), "Only active command category visible")
	_expect(world._command_panel.get_child_count() == action_count, "Category filter preserves commands")
	world._refresh_commands()
	_expect(world._active_command_category == &"orders", "Refreshing same selection preserves tab")
	_expect(world._minimap_panel.offset_bottom < world._selection_panel.offset_top, "Minimap never overlaps contextual command panel")
	_expect(not world._save_controls.visible, "Save tools collapsed by default")
	Selection.select_building(own_keep)
	world._refresh_commands()
	_expect(world._active_command_category == &"train", "Changing selection restores appropriate category")
	_expect(not world.auto_collect_enabled_2d and world.assign_idle_harvesters_2d() == 0, "Civilian collection is opt-in")
	worker.hold_position_2d()
	world.spawn_unit_2d(&"grovekeeper", team, own_keep.world_position_2d() + Vector2(4,4))
	world.auto_collect_enabled_2d = true
	var assigned: int = world.assign_idle_harvesters_2d(8)
	_expect(assigned > 0, "Civilian automation assigns available economy jobs")
	_expect(worker.holding_position and worker.state == UnitBody.STATE_IDLE, "Civilian automation respects hold position")
	world.auto_collect_enabled_2d = false
	_expect(world.assign_idle_harvesters_2d() == 0, "Disabling automation stops new job assignments")
	var farm = world.spawn_building_2d(&"farm", team, Vector2(-15,35), true)
	var field = world.spawn_building_2d(&"wheat_field", team, Vector2(-10,35), true)
	var pen = world.spawn_building_2d(&"cattle_pen", team, Vector2(-15,40), true)
	var old_grain: int = player.grain
	var old_meat: int = player.meat
	world.tick_agriculture_2d(30.0)
	_expect(player.grain == old_grain and player.meat == old_meat, "Unstaffed farm does not produce food")
	var farmer = world.spawn_unit_2d(&"grovekeeper", team, Vector2(-14,35))
	_expect(farmer.start_harvest(farm), "Agricultural farm can be staffed")
	world.tick_agriculture_2d(30.0)
	_expect(player.grain == old_grain+6 and player.meat == old_meat+4, "Staffed farm produces grain and meat from nearby plots")
	_expect(is_equal_approx(field.agriculture_progress,6.0) and is_zero_approx(pen.agriculture_progress), "Food cycles retain remaining time")
	farmer.stop()
	world.tick_agriculture_2d(30.0)
	_expect(player.grain == old_grain+6 and player.meat == old_meat+4, "Food production pauses when farm loses worker")
	# Independent production requires a real worker at the building.
	var mill = world.spawn_building_2d(&"windmill", team, Vector2(-10,28), true)
	var ore_mine = world.spawn_building_2d(&"iron_mine", team, Vector2(-20,28), true)
	var smelter = world.spawn_building_2d(&"iron_smelter", team, Vector2(-20,21), true)
	player.grain = 3
	player.flour = 0
	player.iron_ore = 0
	player.iron = 0
	_expect(farmer.start_harvest(mill), "Mill accepts worker assignment")
	mill.tick_realm_production_2d(12.0)
	_expect(player.flour == 0 and mill.agriculture_progress == 0.0, "Mill does not work remotely")
	farmer.global_position = Coords.to_pixels(mill.world_position_2d() + Vector2(1,0))
	mill.tick_realm_production_2d(30.0)
	_expect(player.grain == 0 and player.flour == 2 and mill.agriculture_progress == 0.0, "Mill consumes grain once and does not bank input-starved time")
	farmer.stop()
	_expect(farmer.start_harvest(ore_mine), "Iron mine accepts workers")
	farmer.global_position = Coords.to_pixels(ore_mine.world_position_2d() + Vector2(1,0))
	ore_mine.tick_realm_production_2d(16.0)
	_expect(player.iron_ore == 3 and player.iron == 0, "Mine extracts ore, not finished iron")
	farmer.stop()
	_expect(farmer.start_harvest(smelter), "Smelter accepts workers")
	farmer.global_position = Coords.to_pixels(smelter.world_position_2d() + Vector2(1,0))
	smelter.tick_realm_production_2d(7.0)
	farmer.stop()
	smelter.tick_realm_production_2d(20.0)
	_expect(is_equal_approx(smelter.agriculture_progress, 7.0) and player.iron == 0, "Unstaffed smelter pauses unfinished batch")
	_expect(farmer.start_harvest(smelter), "Staffing resumes smelting")
	smelter.tick_realm_production_2d(8.0)
	_expect(player.iron_ore == 0 and player.iron == 2, "Smelter completes ore-to-iron conversion")
	# Native natural resources keep finite stocks and deposit only at the keep.
	farmer.stop()
	var lumber = world.spawn_unit_2d(&"grovekeeper", team, own_keep.world_position_2d() + Vector2(6,0))
	var tree_at: Vector2 = lumber.world_position_2d()
	world._spawn_prop({"id": "tree", "pos": [tree_at.x,0,tree_at.y], "scale": 1.0})
	var tree = world.actors.get_child(world.actors.get_child_count() - 1)
	tree.resource_remaining = 5
	world.fog.add_reveal(team, tree_at, 10.0, 10.0)
	player.wood = 0
	var old_gold_stock: int = player.gold
	_expect(lumber.start_harvest(tree), "Worker accepts natural tree")
	lumber._harvest_tick(2.0)
	_expect(lumber.harvest_cargo() == 5 and lumber.harvest_resource_2d() == &"wood" and player.wood == 0, "Wood is carried before deposit")
	_expect(tree.is_queued_for_deletion() and tree.resource_remaining == 0 and tree.collision_layer == 0, "Depleted tree releases its obstacle")
	lumber.global_position = own_keep.global_position + Coords.to_pixels(Vector2(3,0))
	lumber._harvest_tick(0.1)
	_expect(player.wood == 5 and player.gold == old_gold_stock and lumber.harvest_cargo() == 0, "Last partial wood load reaches stock without creating gold")
	var rock_at: Vector2 = own_keep.world_position_2d() + Vector2(0,6)
	world._spawn_prop({"id": "rock", "pos": [rock_at.x,0,rock_at.y], "scale": 1.0})
	var rock = world.actors.get_child(world.actors.get_child_count() - 1)
	rock.resource_remaining = 3
	world.fog.add_reveal(team, rock_at, 10.0, 10.0)
	lumber.global_position = Coords.to_pixels(rock_at)
	_expect(lumber.start_harvest(rock), "Worker accepts natural rock")
	lumber._harvest_tick(1.0)
	lumber.global_position = own_keep.global_position + Coords.to_pixels(Vector2(0,3))
	lumber._harvest_tick(0.1)
	_expect(player.stone == 3 and player.wood == 5, "Stone deposits separately")
	var sawmill = world.spawn_building_2d(&"sawmill", team, Vector2(-12,20), true)
	_expect(lumber.start_harvest(sawmill), "Sawmill accepts worker")
	lumber.global_position = Coords.to_pixels(sawmill.world_position_2d() + Vector2(1,0))
	sawmill.tick_realm_production_2d(10.0)
	_expect(player.wood == 1 and player.planks == 3, "Sawmill consumes wood and produces planks")
	# Physical barriers use independent material stocks, not gold.
	player.wood = 8
	player.stone = 16
	var gold_before_gate: int = player.gold
	_expect(GameState.pay_building_cost_2d(team, &"realm_gate"), "Gate costs wood and stone")
	_expect(player.wood == 0 and player.stone == 0 and player.gold == gold_before_gate, "No gold charged for gate")
	_expect(not GameState.pay_building_cost_2d(team, &"realm_gate"), "Insufficient material is rejected atomically")
	GameState.refund_building_cost_2d(team, &"realm_gate")
	_expect(player.wood == 8 and player.stone == 16, "Refund restores exact materials")
	var gate_at := Vector2(-2, 24)
	var gate = world.spawn_building_2d(&"realm_gate", team, gate_at, true)
	_expect(not gate.gate_passable_2d() and gate.collision_layer == 1 and not NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(gate_at)), "Closed gate blocks physics and navigation")
	_expect(CommandBus.submit_native_2d(&"toggle_gate", team, [], gate).ok, "Owner can open gate")
	gate.tick_gate_2d(0.5)
	_expect(not gate.gate_passable_2d(), "Opening gate remains blocked")
	gate.tick_gate_2d(0.5)
	_expect(gate.gate_passable_2d() and gate.collision_layer == 0, "Fully open gate releases collision")
	lumber.global_position = gate.global_position
	_expect(not gate.toggle_gate_2d(), "Closing cannot trap a unit")
	lumber.global_position = gate.global_position + Coords.to_pixels(Vector2(0,5))
	_expect(gate.toggle_gate_2d() and not gate.gate_passable_2d() and gate.collision_layer == 1, "Closing re-reserves the obstacle")
	gate.tick_gate_2d(1.0)
	_expect(is_zero_approx(gate.gate_progress), "Closing animation reaches closed state")
	_expect(not CommandBus.submit_native_2d(&"toggle_gate", enemy, [], gate).ok, "Enemy cannot operate gate")
	var wall_at := Vector2(-6,24)
	var wall = world.spawn_building_2d(&"stone_wall", team, wall_at, true)
	_expect(wall.collision_layer == 1 and not NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(wall_at)), "Wall reserves physical obstacle")
	wall.apply_damage(wall.hp)
	_expect(wall.dead and wall.collision_layer == 0, "Destroyed wall releases collision")
	# Food processing preserves separate raw and prepared stocks.
	player.flour = 4
	player.meat = 2
	player.bread = 0
	player.prepared_meat = 0
	var bakery = world.spawn_building_2d(&"bakery", team, Vector2(8,28), true)
	var butcher = world.spawn_building_2d(&"butcher", team, Vector2(14,28), true)
	lumber.stop()
	_expect(lumber.start_harvest(bakery), "Bakery accepts assigned worker")
	lumber.global_position = bakery.global_position + Coords.to_pixels(Vector2(1,0))
	bakery.tick_realm_production_2d(5.0)
	_expect(player.flour == 4 and player.bread == 0, "Incomplete baking batch does not consume flour")
	lumber.stop()
	bakery.tick_realm_production_2d(20.0)
	_expect(is_equal_approx(bakery.agriculture_progress, 5.0), "Unstaffed bakery pauses")
	_expect(lumber.start_harvest(bakery), "Baking resumes")
	bakery.tick_realm_production_2d(30.0)
	_expect(player.flour == 0 and player.bread == 6 and is_zero_approx(bakery.agriculture_progress), "Bakery exhausts flour without generating free bread")
	lumber.stop()
	_expect(lumber.start_harvest(butcher), "Butcher accepts assigned worker")
	lumber.global_position = butcher.global_position + Coords.to_pixels(Vector2(1,0))
	butcher.tick_realm_production_2d(24.0)
	_expect(player.meat == 0 and player.prepared_meat == 2 and player.bread == 6, "Butcher consumes raw meat only")
	_expect(RealmArt.frame_region(&"bakery", 11) == Rect2(576,384,192,192) and RealmArt.frame_region(&"butcher", 11) == Rect2(576,384,192,192), "Expansion food atlases have twelve frames")
	for food_id in [&"bakery", &"butcher"]:
		var art_spec: Dictionary = RealmArt.building_spec(food_id)
		if ResourceLoader.exists(String(art_spec.root) + String(art_spec.file)):
			_expect(RealmArt.building_texture(food_id) != null, "Installed food production texture loads")
	# Warehouse only accepts raw building materials; gold still goes to the keep.
	lumber.stop()
	var warehouse_at: Vector2 = Vector2(24, 30)
	var warehouse = world.spawn_building_2d(&"warehouse", team, warehouse_at, true)
	var granary = world.spawn_building_2d(&"granary", team, Vector2(30, 30), true)
	_expect(warehouse.accepts_harvest_delivery_2d(&"wood") and warehouse.accepts_harvest_delivery_2d(&"stone") and not warehouse.accepts_harvest_delivery_2d(&"gold"), "Warehouse accepts only supported materials")
	_expect(not granary.is_harvest_source() and not warehouse.is_harvest_source(), "Storage never creates free resources")
	lumber.global_position = warehouse.global_position + Coords.to_pixels(Vector2(2,0))
	_expect(lumber._nearest_harvest_dropoff(&"wood") == warehouse and lumber._nearest_harvest_dropoff(&"gold") == own_keep, "Material delivery selects nearby warehouse but gold uses keep")
	var wood_before: int = player.wood
	lumber._harvest_cargo = 7
	lumber._harvest_resource = &"wood"
	lumber._harvest_returning = true
	lumber._harvest_dropoff = warehouse
	lumber.state = UnitBody.STATE_HARVEST
	lumber._harvest_tick(0.1)
	_expect(player.wood == wood_before + 7 and lumber.harvest_cargo() == 0, "Warehouse credits real cargo")
	lumber._harvest_cargo = 5
	lumber._harvest_resource = &"stone"
	lumber._harvest_returning = true
	lumber._harvest_dropoff = warehouse
	lumber.state = UnitBody.STATE_HARVEST
	warehouse.apply_damage(warehouse.hp)
	lumber.global_position = own_keep.global_position + Coords.to_pixels(Vector2(3,0))
	var stone_before: int = player.stone
	lumber._harvest_tick(0.1)
	_expect(player.stone == stone_before + 5 and lumber.harvest_cargo() == 0, "Destroyed warehouse reroutes cargo to keep")
	# Granaries extend the global capacity for each food stock.
	_expect(player.food_capacity_2d() == 240, "Granary adds 120 capacity per food")
	player.bread = 238
	player.flour = 2
	_expect(lumber.start_harvest(bakery), "Baker accepts worker for storage test")
	lumber.global_position = bakery.global_position + Coords.to_pixels(Vector2(1,0))
	bakery.tick_realm_production_2d(10.0)
	_expect(player.bread == 238 and player.flour == 2 and not bakery.agriculture_active, "Full output storage pauses batch without wasting input")
	player.bread = 237
	bakery.tick_realm_production_2d(10.0)
	_expect(player.bread == 240 and player.flour == 0, "Batch fills storage exactly")
	granary.apply_damage(granary.hp)
	_expect(player.food_capacity_2d() == 120 and player.bread == 240 and not player.can_store_food_2d(&"bread",1), "Loss of capacity preserves existing stock")
	# Quarry uses the exact same finite rock stock as manual harvest.
	lumber.stop()
	var quarry_at := Vector2(-40, 35)
	var quarry = world.spawn_building_2d(&"quarry", team, quarry_at, true)
	var quarry_rock_at: Vector2 = quarry_at + Vector2(4,0)
	world._spawn_prop({"id": "rock", "pos": [quarry_rock_at.x,0,quarry_rock_at.y], "scale": 1.0})
	var quarry_rock = world.actors.get_child(world.actors.get_child_count() - 1)
	quarry_rock.resource_remaining = 8
	# Use the closest rock even if the map also contains other deposits.
	var chosen: Node2D = quarry.quarry_source_2d()
	_expect(chosen != null, "Quarry finds nearby rock")
	if chosen != null:
		chosen.resource_remaining = 8
		stone_before = player.stone
		_expect(lumber.start_harvest(quarry), "Quarry accepts worker")
		lumber.global_position = quarry.global_position + Coords.to_pixels(Vector2(1,0))
		quarry.tick_realm_production_2d(12.0)
		_expect(player.stone == stone_before + 6 and chosen.resource_remaining == 2, "Quarry draws six from finite rock stock")
		quarry.tick_realm_production_2d(12.0)
		_expect(player.stone == stone_before + 8 and chosen.is_queued_for_deletion(), "Quarry extracts only remaining stone")
		lumber.stop()
		quarry.tick_realm_production_2d(12.0)
		_expect(player.stone == stone_before + 8, "Unstaffed quarry cannot extract")
	var forge = world.spawn_building_2d(&"forge", team, Vector2(36,24), true)
	player.iron = 2
	player.planks = 0
	player.tools = 0
	_expect(lumber.start_harvest(forge), "Forge accepts worker")
	lumber.global_position = forge.global_position + Coords.to_pixels(Vector2(1,0))
	forge.tick_realm_production_2d(14.0)
	_expect(player.iron == 2 and player.tools == 0, "Forge requires both materials")
	player.planks = 1
	forge.tick_realm_production_2d(14.0)
	_expect(player.iron == 0 and player.planks == 0 and player.tools == 2, "Forge consumes iron and planks")
	_expect(CommandBus.submit_native_2d(&"equip_tool", team, [lumber]).ok, "Worker can equip forged tool")
	_expect(player.tools == 1 and is_equal_approx(lumber.natural_tool_multiplier_2d(),1.25), "Tool improves natural collection")
	_expect(not lumber.equip_tool_2d() and player.tools == 1, "Cannot spend another tool on equipped worker")
	_expect(RealmArt.frame_region(&"quarry",11) == Rect2(576,384,192,192) and RealmArt.frame_region(&"forge",11) == Rect2(576,384,192,192), "Quarry and forge atlas dimensions")
	# Population reservations cover all queues; completed homes add capacity.
	var base_cap: int = player.population_capacity_2d()
	var housing_probe = world.spawn_building_2d(&"house", team, Vector2(36,34), false)
	_expect(player.population_capacity_2d() == base_cap, "Unfinished housing_probe does not grant capacity")
	housing_probe._construction_tick(10.0)
	_expect(player.population_capacity_2d() == base_cap + 8 and not housing_probe.is_harvest_source(), "Finished housing_probe grants eight slots")
	var used: int = player.population_used_2d()
	var reserved: int = player.population_reserved_2d()
	var room: int = maxi(0, player.population_capacity_2d() - used - reserved)
	_expect(not player.has_population_space_2d(room + 1), "Recruiting cannot exceed population including queue reservations")
	if used + reserved <= player.population_capacity_2d():
		_expect(player.has_population_space_2d(room), "Exact remaining population slots available")
	housing_probe.apply_damage(housing_probe.hp)
	_expect(player.population_capacity_2d() == base_cap and player.population_used_2d() == used, "Destroyed housing_probe reduces cap without killing residents")
	# Military food is global, independent of distance from the castle.
	var ration_soldier = world.spawn_unit_2d(&"thornblade", team, Vector2(52,-48))
	var ration_probe := Player.new()
	ration_probe.units = [ration_soldier, lumber]
	ration_probe.grain = 1
	_expect(ration_probe.food_demand_2d() == 1, "Workers do not increase troop rations")
	ration_probe.tick_population_food_2d(29.0)
	_expect(ration_probe.grain == 1, "Food is consumed only on completed interval")
	ration_probe.tick_population_food_2d(1.0)
	_expect(ration_probe.grain == 0 and ration_probe.food_supplied_2d, "Raw harvested grain feeds distant soldiers")
	var ration_hp: int = ration_soldier.hp
	var ration_worker_hp: int = lumber.hp
	ration_probe.flour = 10
	ration_probe.tick_population_food_2d(90.0)
	_expect(ration_soldier.hp == ration_hp and ration_probe.food_shortage_cycles_2d == 3, "Three missed rations allow time to recover")
	ration_probe.tick_population_food_2d(30.0)
	_expect(ration_soldier.hp == ration_hp - ceili(float(ration_soldier.max_hp) * 0.05), "Sustained hunger damages soldier health")
	_expect(lumber.hp == ration_worker_hp and ration_probe.flour == 10 and is_equal_approx(lumber.food_work_multiplier_2d(), 1.0), "Workers and flour unaffected; no civilian food bonus")
	var ration_hurt_hp: int = ration_soldier.hp
	ration_probe.meat = 1
	ration_probe.tick_population_food_2d(30.0)
	_expect(ration_probe.food_supplied_2d and ration_probe.food_shortage_cycles_2d == 0 and ration_soldier.hp == ration_hurt_hp, "Food stops starvation without free healing")
	ration_soldier.hp = 1
	ration_probe.tick_population_food_2d(120.0)
	_expect(ration_soldier.dead and lumber.hp == ration_worker_hp, "Starvation can kill soldiers but not workers")
	_expect(RealmArt.HOUSE_FILES.size() == 6 and RealmArt.house_variant_2d(Vector2(-2,3)) == RealmArt.house_variant_2d(Vector2(-2,3)), "Six deterministic housing_probe variants")
	for variant_index in range(RealmArt.HOUSE_FILES.size()):
		if ResourceLoader.exists(RealmArt.EXPANSION + RealmArt.HOUSE_FILES[variant_index]):
			_expect(RealmArt.building_texture(&"house", variant_index) != null, "Installed housing_probe texture loads")
	# Worker role art is optional; the simulation and original walk remain intact.
	_expect(RealmArt.WORKER_ROLES_2D.size() == 7, "Seven specialized worker pose sets")
	_expect(RealmArt.worker_role_for_2d(&"", &"wood") == &"lenhador" and RealmArt.worker_role_for_2d(&"", &"stone") == &"minerador", "Natural materials select their own workers")
	_expect(RealmArt.worker_role_for_2d(&"forge") == &"ferreiro" and RealmArt.worker_role_for_2d(&"farm") == &"agricultor", "Workshop roles remain distinct")
	_expect(RealmArt.worker_frame_region_2d(&"lenhador",7) == Rect2(576,192,192,192) and RealmArt.worker_frame_region_2d(&"construtor",1) == Rect2(192,0,192,192), "Pose atlas cells use authored dimensions")
	lumber.stop()
	_expect(lumber.start_harvest(forge), "Worker can resume forge job")
	lumber.global_position = forge.global_position + Coords.to_pixels(Vector2(1,0))
	_expect(lumber.worker_activity_2d() == &"ferreiro", "Assigned forge worker identifies role")
	lumber._play_animation(&"attack")
	var authored_frames: SpriteFrames = RealmArt.worker_frames_2d(&"ferreiro")
	if authored_frames != null and is_instance_valid(lumber._sprite):
		_expect(is_instance_valid(lumber._worker_pose_sprite) and lumber._worker_pose_sprite.visible and not lumber._sprite.visible, "Work pose replaces original only when working")
		lumber._play_animation(&"walk")
		_expect(not lumber._worker_pose_sprite.visible and lumber._sprite.visible, "Walking always restores locomotion sprite")
	lumber.stop()
	_expect(lumber.worker_activity_2d() == &"", "Stopping clears assigned activity")
	for role in RealmArt.WORKER_ROLES_2D:
		if ResourceLoader.exists(RealmArt.EXPANSION + "trabalhadores/%s.png" % role):
			var pose_frames: SpriteFrames = RealmArt.worker_frames_2d(role)
			_expect(pose_frames != null and pose_frames.get_frame_count(&"work") == (2 if role == &"construtor" else 4), "Installed work poses load without locomotion fabrication")
	# Economic automation is opt-in, mode-limited and respects manual orders.
	for actor in player.units:
		if is_instance_valid(actor) and not actor.dead and actor.can_build():
			actor.hold_position_2d()
	var auto_worker = world.spawn_unit_2d(&"grovekeeper", team, own_keep.world_position_2d() + Vector2(7,6))
	var auto_tree_at: Vector2 = auto_worker.world_position_2d() + Vector2(1,0)
	world._spawn_prop({"id": "tree", "pos": [auto_tree_at.x,0,auto_tree_at.y], "scale": 1.0})
	var auto_tree = world.actors.get_child(world.actors.get_child_count() - 1)
	auto_tree.resource_remaining = 5
	world.fog.add_reveal(team, auto_tree_at, 10.0, 10.0)
	world.auto_collect_mode_2d = world.AUTO_MATERIALS_2D
	_expect(world.assign_idle_harvesters_2d() == 0 and auto_worker.state == UnitBody.STATE_IDLE, "Disabled automation does not collect natural resources")
	world.auto_collect_enabled_2d = true
	var natural_jobs: Array[Node2D] = world._auto_economy_sources_2d(player)
	_expect(natural_jobs.has(auto_tree) and not natural_jobs.has(forge), "Material mode only exposes visible natural resources")
	var gold_before_auto: int = player.gold
	_expect(world.assign_idle_harvesters_2d(1) == 1 and auto_worker.state == UnitBody.STATE_HARVEST, "Material mode sends idle worker to natural source")
	_expect(is_instance_valid(auto_worker._harvest_target) and auto_worker._harvest_target.has_method("resource_kind_2d"), "Automatic material job cannot select workshop")
	var manual_target: Vector2 = auto_worker.world_position_2d() + Vector2(0,4)
	auto_worker.move_to_2d(manual_target)
	_expect(world.assign_idle_harvesters_2d(8) == 0 and auto_worker.state == UnitBody.STATE_MOVE and auto_worker.move_target == manual_target, "Automation preserves explicit movement")
	_expect(player.gold == gold_before_auto, "Automation does not spend gold")
	auto_worker.stop()
	auto_worker._harvest_cargo = 4
	auto_worker._harvest_resource = &"wood"
	auto_worker.global_position = own_keep.global_position + Coords.to_pixels(Vector2(3,0))
	world.auto_collect_mode_2d = world.AUTO_WORKSHOPS_2D
	var workshop_jobs: Array[Node2D] = world._auto_economy_sources_2d(player)
	_expect(not workshop_jobs.has(auto_tree), "Workshop mode excludes natural resources")
	_expect(world.assign_idle_harvesters_2d(1) == 1 and auto_worker._harvest_returning and auto_worker._harvest_target == null, "Idle cargo delivered before reserving a new job")
	var auto_wood_before: int = player.wood
	auto_worker._harvest_tick(0.1)
	_expect(player.wood == auto_wood_before + 4 and auto_worker.harvest_cargo() == 0, "Automatic delivery credits original material exactly once")
	auto_worker.hold_position_2d()
	_expect(world.assign_idle_harvesters_2d(8) == 0 and auto_worker.holding_position, "Hold remains an explicit opt-out")
	world.auto_collect_enabled_2d = false
	world.auto_collect_mode_2d = world.AUTO_BALANCED_2D
	# Visual junctions use actual adjacent stone footprints and never add colliders.
	var layout_h := Rect2(-1.5,-0.5,3.0,1.0)
	var layout_n := Rect2(-0.5,-3.5,1.0,3.0)
	var layout_s := Rect2(-0.5,0.5,1.0,3.0)
	var mask_n: int = WallLayout.connection_mask(layout_h, layout_n)
	var mask_s: int = WallLayout.connection_mask(layout_h, layout_s)
	_expect(mask_n == 7 and mask_s == 11, "Adjacent stone footprints provide three connected arms")
	_expect(WallLayout.junction_piece(mask_n | mask_s).piece == "cruzamento", "Four arms select intersection")
	_expect(WallLayout.connection_mask(layout_h, Rect2(-0.5,0.8,1,3)) == 0, "Wall gap is never filled by automatic visual junction")
	_expect(WallLayout.junction_piece(WallLayout.WEST | WallLayout.SOUTH).piece == "canto_02", "Perpendicular pair uses corner art")
	var layout_at := Vector2(40, 42)
	var layout_wall = world.spawn_building_2d(&"stone_wall", team, layout_at, true)
	var layout_branch = world.spawn_building_2d(&"stone_wall_vertical", team, layout_at+Vector2(0,2), true)
	world.refresh_wall_layout_2d()
	_expect(layout_wall.wall_junctions_2d.size() == 1 and layout_wall.collision_layer == 1, "Adjacent allied walls connect without changing collision")
	var layout_enemy = world.spawn_building_2d(&"stone_wall_vertical", enemy, layout_at+Vector2(0,-2), true)
	world.refresh_wall_layout_2d()
	_expect(layout_wall.wall_junctions_2d.size() == 1 and layout_wall.wall_junctions_2d[0].piece != "cruzamento", "Enemy wall cannot join allied junction")
	layout_wall.apply_damage(200)
	_expect(layout_wall.wall_damage_stage_2d == 1 and layout_wall.wall_body_piece_2d == "danificada_01", "Damage changes visual stage")
	layout_wall.apply_damage(200)
	_expect(layout_wall.wall_damage_stage_2d == 2 and layout_wall.wall_body_piece_2d == "danificada_02" and layout_wall.collision_layer == 1, "Heavy damage does not create a passage")
	layout_wall.heal(400)
	_expect(layout_wall.wall_damage_stage_2d == 0, "Repair restores intact appearance")
	layout_branch.apply_damage(layout_branch.hp)
	world.refresh_wall_layout_2d()
	_expect(layout_wall.wall_junctions_2d.is_empty(), "Destruction removes obsolete junction")
	for piece in RealmArt.WALL_REGIONS_2D:
		if ResourceLoader.exists(RealmArt.EXPANSION + "muralhas/%s.png" % piece):
			_expect(RealmArt.wall_piece_texture_2d(piece) != null, "Installed wall piece loads")
	# Grouped economy HUD reads live stocks without altering the simulation.
	player.wood = 19
	player.stone = 7
	player.tools = 3
	player.bread = player.food_capacity_2d()
	world._refresh_match_hud()
	_expect(world._resource_values_2d.size() == 12, "All twelve material and food stocks have dedicated HUD cells")
	_expect(world._resource_values_2d["wood"].text == "Madeira  19" and world._resource_values_2d["tools"].text == "Ferram.  3", "Economic cells show live stock")
	_expect(world._resource_values_2d["bread"].get_theme_color("font_color") == Color("#e7b56f"), "Full food storage highlighted")
	_expect(world._status.text.contains("Pop.") and world._status.text.contains("Estoque máx."), "Population and food capacity remain visible")
	Selection.select_units([worker])
	world._refresh_commands()
	var menu_ids: Dictionary = {}
	var menu_categories: Dictionary = {}
	for action in world._command_panel.get_children():
		if action.get_meta("action_kind", &"") != &"build":
			continue
		var build_id: StringName = action.get_meta("action_id")
		menu_ids[build_id] = action
		var build_tab: StringName = action.get_meta("command_category")
		menu_categories[build_tab] = true
		_expect(build_tab == world.construction_category_2d(build_id), "Each construction placed in its own category")
	_expect(menu_categories.size() == 5, "Five construction groups available")
	for build_id in FactionDB.placeable_building_ids():
		if worker.can_build_structure(build_id):
			_expect(menu_ids.has(build_id), "No construction lost during menu regrouping")
	world._select_command_category(&"build_defense")
	for action in world._command_panel.get_children():
		_expect(action.visible == (action.get_meta("command_category") == &"build_defense"), "Defense category only shows defense commands")
	world._refresh_commands()
	_expect(world._active_command_category == &"build_defense", "Selected construction tab survives refresh")
	player.wood = 0
	world._refresh_action_availability()
	for action in world._command_panel.get_children():
		if action.get_meta("action_id", &"") == &"palisade":
			_expect(action.disabled and action.tooltip_text.contains("Madeira insuficiente"), "Disabled building explains missing materials")
	_expect(_count_3d(world) == 0, "UI and spatial index add no 3D nodes")
	if failures == 0:
		print("[PASS] native 2D minimap, HUD and spatial index probe")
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
