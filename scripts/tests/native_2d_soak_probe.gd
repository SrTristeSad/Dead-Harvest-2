extends Node
## Accelerated physics integration smoke test, not a balance tournament.
const AI := preload("res://scripts/ai/ai_controller.gd")
const Save := preload("res://scripts/native2d/native_match_save.gd")
const SIM_SECONDS: float = 90.0
const TIME_SCALE: float = 4.0
var failures: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var original_scale: float = Engine.time_scale
	for pairing in [[&"dardanor", &"mirgath"], [&"pirust", &"granmar"], [&"verdant", &"ashen"], [&"sahanar", &"houndar"]]:
		await _run_match(pairing[0], pairing[1])
	Engine.time_scale = original_scale
	if failures == 0:
		print("[PASS] native 2D accelerated AI-vs-AI economy and match outcome probe")
	get_tree().quit(0 if failures == 0 else 1)


func _run_match(faction_a: StringName, faction_b: StringName) -> void:
	MapSession.clear()
	MapSession.select_factions(faction_a, faction_b)
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	var teams: Array[int] = [GameState.human_team, GameState.ai_team]
	var controllers: Array[Node] = []
	var initial: Dictionary = {}
	for team in teams:
		var player = GameState.get_player(team)
		var keep: Node = get_tree().get_first_node_in_group("keep_team_%d" % team)
		_expect(player != null and is_instance_valid(keep), "Both teams have a starting keep")
		if player == null or not is_instance_valid(keep):
			remove_child(world)
			world.free()
			return
		var controller = AI.new()
		controller.team = team
		controller.native_2d = true
		controller.native_match_seed = 7421
		controller.keep_path = keep.get_path()
		controller.difficulty_level = "Normal"
		world.add_child(controller)
		controllers.append(controller)
		var target: Node = controller._human_native_keep()
		_expect(is_instance_valid(target) and target.team != team, "Controller resolves opposing keep")
		initial[team] = {"units": player.units.size(), "buildings": player.buildings.size(), "gold": player.gold}
	_expect(GameState.get_player(teams[0]).faction_id == faction_a and GameState.get_player(teams[1]).faction_id == faction_b, "Requested factions loaded")
	Engine.time_scale = TIME_SCALE
	var started: float = GameState.match_time
	var wall_start: int = Time.get_ticks_msec()
	var ticks: int = 0
	while GameState.match_active and GameState.match_time - started < SIM_SECONDS and ticks < 2400:
		await get_tree().physics_frame
		ticks += 1
	var elapsed: float = GameState.match_time - started
	Engine.time_scale = 1.0
	_expect(not GameState.match_active or elapsed >= SIM_SECONDS, "Accelerated simulation reached its time horizon or natural victory")
	for team in teams:
		var player = GameState.get_player(team)
		_expect(player.gold >= 0, "Economy never goes negative")
		var workers: int = 0
		var producers: int = 0
		var queues: int = 0
		var completed: int = 0
		for unit in player.units:
			if is_instance_valid(unit) and not unit.dead:
				_expect(unit.world_position_2d().is_finite(), "Alive unit has finite coordinates")
				if unit.can_build():
					workers += 1
		for building in player.buildings:
			if is_instance_valid(building) and not building.dead:
				queues += building.queue.size()
				if not building.under_construction:
					completed += 1
					if building.is_producer():
						producers += 1
		var stats: Dictionary = GameState.match_stats_for_team(team)
		print("[SOAK] faction=%s sim_seconds=%.1f ticks=%d wall_ms=%d gold=%d initial_gold=%d units=%d initial_units=%d buildings=%d initial_buildings=%d completed=%d workers=%d producers=%d queued=%d stats=%s" % [player.faction_id, elapsed, ticks, Time.get_ticks_msec() - wall_start, player.gold, initial[team].gold, player.units.size(), initial[team].units, player.buildings.size(), initial[team].buildings, completed, workers, producers, queues, str(stats)])
		if GameState.match_active:
			_expect(workers > 0, "Surviving economy retains workers")
			_expect(player.units.size() > initial[team].units or player.buildings.size() > initial[team].buildings or queues > 0, "AI economy shows production or construction progress")
	if GameState.match_active:
		# The two controllers are test-only; the actual save contract is
		# single-player, so capture the enemy controller as the normal AI.
		world.ai_controller = controllers[1]
		var snapshot: Dictionary = Save.capture(world)
		_expect(Save.validate(snapshot).ok, "Active long-running world yields valid single-player snapshot")
		# Exercise real destruction rather than calling end_match directly.
		var winner: int = teams[0] if faction_a in [&"dardanor", &"verdant"] else teams[1]
		var loser: int = GameState.enemy_team_of(winner)
		var losing_keep: Node = get_tree().get_first_node_in_group("keep_team_%d" % loser)
		var victor = GameState.get_player(winner)
		var source: Node
		for unit in victor.units:
			if is_instance_valid(unit) and not unit.dead:
				source = unit
				break
		_expect(is_instance_valid(losing_keep) and is_instance_valid(source), "Outcome fixture retains keep and attacking unit")
		if is_instance_valid(losing_keep) and is_instance_valid(source):
			var old_razed: int = int(GameState.match_stats_for_team(winner).get("keeps_razed", 0))
			losing_keep.apply_damage(losing_keep.hp * 2, source)
			_expect(not GameState.match_active, "Keep destruction ends active match")
			_expect(MapSession.last_match_winner_team == winner and world._results_button.visible, "Correct victory or defeat reaches results UI")
			_expect(int(GameState.match_stats_for_team(winner).get("keeps_razed", 0)) == old_razed + 1, "Destroyed keep recorded exactly once")
			var ended_at: float = GameState.match_time
			await get_tree().physics_frame
			await get_tree().physics_frame
			_expect(is_equal_approx(GameState.match_time, ended_at), "Ended match no longer advances clock")
	remove_child(world)
	world.free()
	await get_tree().process_frame


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
