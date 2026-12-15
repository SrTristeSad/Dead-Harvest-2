extends Node
## Long-running, read-only economy observations. No injected gold, resources,
## units, or forced victories. Run two mirrored matches for each faction pair.
const AI := preload("res://scripts/ai/ai_controller.gd")
const STOCKS := ["gold", "wood", "stone", "grain", "meat", "flour", "bread", "prepared_meat", "planks", "iron_ore", "iron", "tools"]
const SIM_SECONDS := 420.0
const SAMPLE_SECONDS := 30.0
const TIME_SCALE := 4.0
const MAX_TICKS := 16000
const DEFAULT_SEED := 7421
const FACTIONS := [&"dardanor", &"mirgath", &"pirust", &"granmar", &"verdant", &"ashen", &"sahanar", &"houndar"]
var failures: int = 0


func _ready() -> void:
	call_deferred("_run")


func _arg(prefix: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix + "="):
			return argument.substr(prefix.length() + 1)
	return fallback


func _run() -> void:
	var faction_a := StringName(_arg("--audit-a", "dardanor"))
	var faction_b := StringName(_arg("--audit-b", "mirgath"))
	var seed: int = int(_arg("--audit-seed", str(DEFAULT_SEED)))
	var destination: String = _arg("--audit-output", "user://economy-audit.json")
	if faction_a not in FACTIONS or faction_b not in FACTIONS or faction_a == faction_b:
		push_error("Invalid audit faction pair")
		get_tree().quit(1)
		return
	var original_scale: float = Engine.time_scale
	var matches: Array[Dictionary] = []
	matches.append(await _run_match(faction_a, faction_b, seed))
	matches.append(await _run_match(faction_b, faction_a, seed))
	Engine.time_scale = original_scale
	var report := {"schema": 1, "seed": seed, "time_horizon_seconds": SIM_SECONDS, "sampling_seconds": SAMPLE_SECONDS, "matches": matches, "failures": failures}
	var output := FileAccess.open(destination, FileAccess.WRITE)
	if output == null:
		_expect(false, "Could not write audit report: " + destination)
	else:
		output.store_string(JSON.stringify(report, "\t"))
		output.close()
	print("[ECONOMY AUDIT] pair=%s/%s matches=%d failures=%d report=%s" % [faction_a, faction_b, matches.size(), failures, destination])
	get_tree().quit(0 if failures == 0 else 1)


func _run_match(faction_a: StringName, faction_b: StringName, seed: int) -> Dictionary:
	MapSession.clear()
	MapSession.select_factions(faction_a, faction_b)
	MapSession.select_ai_difficulty(&"normal")
	MapSession.selected_native_seed = seed
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	var teams: Array[int] = [GameState.human_team, GameState.ai_team]
	var report: Dictionary = {"factions": [String(faction_a), String(faction_b)], "seed": seed, "map_id": String(world.map_data.get("id", "")), "samples": []}
	var controllers: Dictionary = {}
	for team in teams:
		var player = GameState.get_player(team)
		var keep: Node = get_tree().get_first_node_in_group("keep_team_%d" % team)
		if player == null or not is_instance_valid(keep):
			_expect(false, "Missing starting player or keep")
			remove_child(world)
			world.free()
			return report
		var controller = AI.new()
		controller.team = team
		controller.native_2d = true
		controller.native_match_seed = seed
		controller.keep_path = keep.get_path()
		controller.difficulty_level = "Normal"
		world.add_child(controller)
		controllers[team] = controller
		_expect(is_instance_valid(controller._human_native_keep()) and controller._human_native_keep().team != team, "Each controller resolves its opponent")
	_expect(GameState.get_player(teams[0]).faction_id == faction_a and GameState.get_player(teams[1]).faction_id == faction_b, "Correct factions loaded")
	Engine.time_scale = TIME_SCALE
	var started: float = GameState.match_time
	var wall_started: int = Time.get_ticks_msec()
	var next_sample: float = SAMPLE_SECONDS
	var ticks: int = 0
	_record_sample(report, teams, controllers, 0.0)
	while GameState.match_active and GameState.match_time - started < SIM_SECONDS and ticks < MAX_TICKS:
		await get_tree().physics_frame
		ticks += 1
		var elapsed: float = GameState.match_time - started
		if elapsed >= next_sample:
			_record_sample(report, teams, controllers, elapsed)
			next_sample += SAMPLE_SECONDS
	var elapsed: float = GameState.match_time - started
	Engine.time_scale = 1.0
	_record_sample(report, teams, controllers, elapsed)
	_expect(not GameState.match_active or elapsed >= SIM_SECONDS, "Match reaches horizon or natural victory")
	report["elapsed_seconds"] = elapsed
	report["physics_ticks"] = ticks
	report["wall_ms"] = Time.get_ticks_msec() - wall_started
	report["outcome"] = "time_limit" if GameState.match_active else "natural_end"
	report["winner_team"] = 0 if GameState.match_active else MapSession.last_match_winner_team
	report["summary"] = _summarize(report.samples, teams)
	print("[ECONOMY MATCH] " + JSON.stringify({"factions": report.factions, "elapsed_seconds": elapsed, "outcome": report.outcome, "winner_team": report.winner_team, "summary": report.summary}))
	remove_child(world)
	world.free()
	await get_tree().process_frame
	return report


func _record_sample(report: Dictionary, teams: Array[int], controllers: Dictionary, elapsed: float) -> void:
	var sample := {"seconds": snappedf(elapsed, 0.01), "teams": {}}
	for team in teams:
		var player = GameState.get_player(team)
		if player == null:
			_expect(false, "Player disappeared during audit")
			continue
		var stock: Dictionary = {}
		for resource in STOCKS:
			var amount: int = int(player.get(resource))
			stock[resource] = amount
			_expect(amount >= 0, "Negative stock: %s/%s" % [player.faction_id, resource])
		var buildings: Dictionary = {}
		var projects: Dictionary = {}
		var jobs: Dictionary = {"idle": 0, "gold": 0, "wood": 0, "stone": 0, "delivery": 0, "construction": 0, "repair": 0, "other": 0}
		var workshops: Dictionary = {}
		var workers: int = 0
		var equipped: int = 0
		var carried: int = 0
		for unit in player.units:
			if not is_instance_valid(unit) or unit.dead:
				continue
			_expect(unit.world_position_2d().is_finite(), "Nonfinite unit coordinates")
			if not unit.can_build() or unit.has_meta("temporary_summon") or unit.has_meta("mirage_decoy"):
				continue
			workers += 1
			carried += unit.harvest_cargo()
			if unit.tool_equipped_2d:
				equipped += 1
			var job: String = "other"
			if unit.state == Unit.STATE_IDLE:
				job = "idle"
			elif unit.state == Unit.STATE_BUILD:
				job = "construction"
			elif unit.state == Unit.STATE_REPAIR:
				job = "repair"
			elif unit.state == Unit.STATE_HARVEST:
				if unit._harvest_returning:
					job = "delivery"
				elif is_instance_valid(unit._harvest_target):
					var target: Node = unit._harvest_target
					if target.has_method("resource_kind_2d"):
						job = String(target.resource_kind_2d())
					elif target.has_realm_recipe_2d():
						job = "workshop_" + String(target.building_id)
					else:
						job = "gold"
			jobs[job] = int(jobs.get(job, 0)) + 1
		for building in player.buildings:
			if not is_instance_valid(building) or building.dead:
				continue
			var id: String = String(building.building_id)
			var counts: Dictionary = projects if building.under_construction else buildings
			counts[id] = int(counts.get(id, 0)) + 1
			if not building.under_construction and building.has_realm_recipe_2d():
				var state := "active" if building.agriculture_active else ("no_worker" if not building.realm_worker_present_2d() else ("missing_input" if not building.realm_material_ready_2d() else ("storage_full" if not building.realm_output_space_2d() else "waiting")))
				var key: String = id + ":" + state
				workshops[key] = int(workshops.get(key, 0)) + 1
		var controller: Node = controllers[team]
		var observed: Array[Dictionary] = controller._native_observed_deposits_2d(controller._native_recon_sources())
		var reserves := {"wood": 0, "stone": 0}
		for deposit in observed:
			var key: String = String(deposit.resource)
			if reserves.has(key) and controller._native_economic_point_safe_2d(Vector2(deposit.at)):
				reserves[key] = int(reserves[key]) + int(deposit.remaining)
		var used: int = player.population_used_2d()
		var queued: int = player.population_reserved_2d()
		var capacity: int = player.population_capacity_2d()
		sample.teams[String.num_int64(team)] = {"faction": String(player.faction_id), "stock": stock, "buildings": buildings, "projects": projects, "workers": workers, "jobs": jobs, "workshops": workshops, "equipped": equipped, "cargo": carried, "population": used, "reserved": queued, "capacity": capacity, "food_supplied": player.food_supplied_2d, "food_cycle_started": player.food_cycle_started_2d, "food_demand": player.food_demand_2d(), "safe_observed_reserves": reserves, "stats": GameState.match_stats_for_team(team)}
	var previous: Dictionary = {} if report.samples.is_empty() else report.samples[-1]
	if previous.is_empty() or float(sample.seconds) > float(previous.seconds):
		report.samples.append(sample)


func _summarize(samples: Array, teams: Array[int]) -> Dictionary:
	var summaries: Dictionary = {}
	for team in teams:
		var key: String = String.num_int64(team)
		var result := {"samples": 0, "food_supplied_samples": 0, "food_cycle_samples": 0, "housing_pressure_samples": 0, "peak_workers": 0, "peak_population": 0, "peak_equipped": 0, "first_observed_buildings": {}, "peak_stocks": {}, "last": {}}
		for sample in samples:
			if not sample.teams.has(key):
				continue
			var row: Dictionary = sample.teams[key]
			result["samples"] = int(result.samples) + 1
			if row.food_cycle_started:
				result["food_cycle_samples"] = int(result.food_cycle_samples) + 1
				if row.food_supplied:
					result["food_supplied_samples"] = int(result.food_supplied_samples) + 1
			if int(row.population) + int(row.reserved) >= int(row.capacity):
				result["housing_pressure_samples"] = int(result.housing_pressure_samples) + 1
			result["peak_workers"] = maxi(int(result.peak_workers), int(row.workers))
			result["peak_population"] = maxi(int(result.peak_population), int(row.population))
			result["peak_equipped"] = maxi(int(result.peak_equipped), int(row.equipped))
			for id in row.buildings:
				if not result.first_observed_buildings.has(id):
					result.first_observed_buildings[id] = sample.seconds
			for resource in row.stock:
				result.peak_stocks[resource] = maxi(int(result.peak_stocks.get(resource, 0)), int(row.stock[resource]))
			result["last"] = row
		summaries[key] = result
	return summaries


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
