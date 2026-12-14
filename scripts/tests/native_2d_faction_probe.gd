extends Node
const Coords := preload("res://scripts/native2d/world_coords.gd")
var failures: int = 0

func _ready() -> void:
	MapSession.select_factions(&"verdant", &"mirgath")
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	add_child(world)
	var team: int = GameState.human_team
	var enemy: int = GameState.enemy_team_of(team)
	var player = GameState.get_player(team)
	GameState._tick_faction_power_tracks(30.0)
	_expect(GameState.faction_power_points_for_team(team) == 1, "Original passive point per 30 seconds")
	GameState.add_faction_power_points(team, 2)
	var at: Vector2 = Vector2(4, 19)
	var found: Variant = world._find_summon_position_2d(at)
	if found != null:
		at = found
	_expect(_cast(team, &"verdant_heartroot_sapling", at) == 1, "Tree power through command bus")
	_expect(GameState.faction_power_points_for_team(team) == 0, "Exact point cost")
	_expect(GameState._team_regrown_tree_count(team) == 1, "Regrown tree counts toward faction income")
	_expect(not NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(at)), "Tree reserves native grid")
	_expect(_cast(team, &"verdant_heartroot_sapling", at) == 0, "Cooldown and points checked")
	GameState._tick_faction_power_tracks(30.0)
	_expect(GameState.faction_power_points_for_team(team) == 2, "Tree grants extra point at tick")
	GameState.add_faction_power_points(team, 20)
	var points: int = GameState.faction_power_points_for_team(team)
	_expect(_cast(team, &"mirgath_fire_pot", at) == 0 and GameState.faction_power_points_for_team(team) == points, "Foreign faction denied")
	var keep: Node2D = get_tree().get_first_node_in_group("keep_team_%d" % enemy)
	_expect(_cast(team, &"verdant_birdsong", keep.world_position_2d()) == 1 and keep.visible, "Global reveal affects native fog")
	var worker = world.spawn_unit_2d(&"wayfarer", team, Vector2(20, 15))
	var gold: int = player.gold
	worker._tick_caravan_routes(2.0)
	_expect(player.gold == gold + 4, "Sahanar idle caravan income")
	var vrenn = world.spawn_unit_2d(&"vrenn_jarl", team, Vector2(25, 16))
	vrenn.hp -= 20
	vrenn._tick_cold_endurance(3.0)
	_expect(vrenn.hp > vrenn.max_hp - 20, "Granmar resting regeneration")
	var foot = world.spawn_unit_2d(&"footguard", team, Vector2(23, 25))
	var before: int = foot.hp
	foot.apply_damage(20)
	_expect(foot.hp == before - 18, "Dardanor banner discipline")
	var p = GameState.get_player(enemy)
	GameState.add_faction_power_points(enemy, 20)
	var count: int = p.units.size()
	_expect(_cast(enemy, &"mirgath_reaver_reinforce", keep.world_position_2d()) == 1, "Global reinforcement")
	_expect(p.units.size() == count + 5, "Permanent reinforcement batch")
	var victim = world.spawn_unit_2d(&"drudge", team, Vector2(-15, 20))
	_expect(_cast(enemy, &"mirgath_fire_pot", victim.world_position_2d()) == 1 and victim.has_status_effect(&"burn"), "Global burn")
	var before_hp: int = victim.hp
	victim._tick_status_effects(1.0)
	_expect(victim.hp == before_hp - 20, "Burn damage")
	var ai_script = load("res://scripts/ai/ai_controller.gd")
	var ai = ai_script.new()
	ai.team = enemy
	ai.native_2d = true
	world.add_child(ai)
	var hero = world.spawn_unit_2d(&"captain_lieutenant", enemy, Vector2(20, -22))
	var ally = world.spawn_unit_2d(&"footguard", enemy, Vector2(21, -22))
	hero.hp -= 100
	ally.hp = 1
	ai._cast_native_hero_powers()
	_expect(ally.hp > 1 and hero.get_power_cooldown(&"heal_aura") > 0.0, "AI uses healing when allies injured")
	# Audit the catalog and the native support contracts across all factions.
	var hero_support = preload("res://scripts/native2d/hero_power_support.gd")
	var research_support = preload("res://scripts/native2d/research_support.gd")
	var global_count: int = 0
	for faction in [&"dardanor", &"mirgath", &"verdant", &"ashen", &"sahanar", &"granmar", &"pirust", &"houndar"]:
		var powers: Array[StringName] = FactionDB.faction_power_ids(faction)
		_expect(powers.size() == 5, "Five global powers for " + String(faction))
		global_count += powers.size()
		for id in powers:
			_expect(FactionDB.faction_power(id).faction == faction, "Global power ownership matches faction")
		for tech in FactionDB.techs_for_faction(faction):
			var tech_id: StringName = StringName(tech.id)
			_expect(research_support.supported(tech_id) == (tech_id != &"stone_speak_vow"), "Native research availability matches migration contract: " + String(tech_id))
	_expect(global_count == 40, "All forty global powers retained")
	for id in FactionDB.powers:
		_expect(hero_support.supported(StringName(id)), "Hero power has native support: " + String(id))
	# A separate Verdant controller can use healing through the original bus.
	var verdant_ai = ai_script.new()
	verdant_ai.team = team
	verdant_ai.native_2d = true
	world.add_child(verdant_ai)
	var wounded_a = world.spawn_unit_2d(&"thornblade", team, Vector2(-50, -50))
	var wounded_b = world.spawn_unit_2d(&"thornblade", team, Vector2(-49, -50))
	wounded_a.hp = 1
	wounded_b.hp = 1
	GameState.add_faction_power_points(team, 20)
	var old_points: int = GameState.faction_power_points_for_team(team)
	_expect(verdant_ai._cast_native_faction_power() == 1, "AI casts a useful repeatable faction power")
	_expect(wounded_a.hp > 1 and wounded_b.hp > 1, "AI global heal reaches wounded allies")
	_expect(GameState.faction_power_points_for_team(team) == old_points - 8, "AI global heal pays exact original cost")
	_expect(GameState.faction_power_cooldown(team, &"verdant_sap_surge") > 0.0, "AI global heal respects cooldown")
	_expect(not bool(GameState._ensure_faction_power_once_used(team).get("verdant_greenheart_call", false)), "AI reserves one-use ultimate")
	_expect(_count_3d(world) == 0, "Global powers and AI create no 3D nodes")
	if failures == 0:
		print("[PASS] native 2D faction powers and passives probe")
	get_tree().quit(0 if failures == 0 else 1)

func _cast(team: int, id: StringName, at: Vector2) -> int:
	return int(CommandBus.submit_native_2d(&"faction_power", team, [], null, at, {"power_id": String(id)}).get("applied", 0))

func _count_3d(root: Node) -> int:
	var count: int = 1 if root is Node3D else 0
	for child in root.get_children():
		count += _count_3d(child)
	return count

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
