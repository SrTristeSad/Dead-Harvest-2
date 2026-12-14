extends Node
const Catalog := preload("res://scripts/data/map_catalog.gd")
const Save := preload("res://scripts/native2d/native_match_save.gd")
var failures: int = 0

func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	MapSession.clear()
	MapSession.native_skirmish = true
	var setup = load("res://scenes/skirmish_setup.tscn").instantiate()
	add_child(setup)
	_expect(setup._engine_button.text == "2D nativo" and setup._engine_button.disabled, "Native setup locked")
	_expect(setup._mp_mode_button.disabled, "LAN disabled for native")
	setup._toggle_match_engine()
	_expect(MapSession.native_skirmish and setup._mp_mode_button.disabled and MapSession.tactical_scene_path() == "res://scenes/game_2d.tscn", "Legacy engine cannot be selected from alpha setup")
	var old_preset := ConfigFile.new()
	old_preset.set_value("skirmish", "native_2d", false)
	old_preset.set_value("skirmish", "match_mode", "lan_host")
	var preset_path: String = "user://alpha_legacy_preset_probe.cfg"
	_expect(old_preset.save(preset_path) == OK, "Legacy preset fixture saved")
	_expect(setup._load_preset_from_path(preset_path).ok, "Legacy preset imports compatible preferences")
	_expect(MapSession.native_skirmish and setup._engine_button.disabled and setup._mp_mode_button.disabled, "Legacy preset cannot reactivate 3D or LAN")
	DirAccess.remove_absolute(preset_path)
	_expect(MapSession.tactical_scene_path() == "res://scenes/game_2d.tscn", "Native loading destination")
	var maps: Array = Catalog.skirmish_ui_maps()
	_expect(maps.size() == 8, "Eight original skirmish maps")
	var last_snapshot: Dictionary = {}
	for i in range(maps.size()):
		var entry: Dictionary = maps[i]
		setup._select_map(i)
		setup._player_faction_id = &"pirust"
		setup._foe_faction_id = &"granmar"
		setup._ai_difficulty = &"hard"
		setup._seed = 8765 + i
		_expect(setup._prepare_native_match().ok, "Selected map prepared")
		var world = load("res://scenes/game_2d.tscn").instantiate()
		add_child(world)
		var player = GameState.get_player(GameState.human_team)
		var foe = GameState.get_player(GameState.ai_team)
		_expect(String(world.map_data.id) == String(entry.id), "Correct map loaded: " + String(entry.id))
		_expect(int(world.map_data.seed) == 8765 + i, "Selected seed used")
		_expect(player.faction_id == &"pirust" and foe.faction_id == &"granmar", "Faction selections respected")
		_expect(player.has_keep() and foe.has_keep() and not player.units.is_empty() and not foe.units.is_empty(), "Both bases and troops spawn")
		_expect(world.ai_controller._difficulty_id() == &"hard", "Difficulty propagated")
		_expect(world.fog != null and GameState.match_active and _count_3d(world) == 0, "Playable native scene")
		if i == maps.size() - 1:
			GameState.match_time = 37.5
			last_snapshot = Save.capture(world)
			GameState.end_match(GameState.human_team)
			_expect(world._results_button.visible and MapSession.last_match_winner_team == GameState.human_team and is_equal_approx(MapSession.last_match_time, 37.5), "Results payload")
		remove_child(world)
		world.free()
	_expect(setup._prepare_native_resume(last_snapshot).ok, "Menu prepares native resume")
	_expect(MapSession.tactical_scene_path() == "res://scenes/game_2d.tscn", "Resume routes to native scene")
	var restored = load("res://scenes/game_2d.tscn").instantiate()
	add_child(restored)
	_expect(MapSession.pending_native_2d_snapshot.is_empty() and is_equal_approx(GameState.match_time, 37.5), "Menu resume snapshot consumed")
	_expect(String(restored.map_data.id) == String(maps[-1].id), "Resume correct selected map")
	_expect(_count_3d(restored) == 0, "Resume native")
	# Results must reflect actual recorded data, not static honor mockups.
	MapSession.last_match_human_team = GameState.human_team
	MapSession.last_match_winner_team = GameState.human_team
	MapSession.last_match_time = 37.5
	MapSession.last_match_stats = {GameState.human_team: {"keeps_razed": 1, "units_killed": 12, "resources_gathered": 500, "hero_kills": 0}}
	var results = load("res://scenes/results_screen.tscn").instantiate()
	add_child(results)
	_expect(results._is_victory, "Results resolve actual winner")
	_expect(results._match_metadata_text().contains(str(MapSession.selected_native_seed)), "Results display actual native seed")
	_expect(results._match_metadata_text().contains("HARD"), "Results display selected difficulty")
	var earned: Array = results._earned_distinctions(results._stats_for_team(GameState.human_team))
	_expect(earned.size() == 2 and earned[0][0] == "Siegebreaker" and earned[1][0] == "Vanguard", "Only recorded achievements shown")
	_expect(results._earned_distinctions({}).is_empty(), "Empty statistics do not grant honors")
	results.free()

	if failures == 0:
		print("[PASS] native 2D menu, eight maps, results and resume probe")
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
