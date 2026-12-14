extends Node
const Tech := preload("res://scripts/native2d/research_support.gd")
var failures: int = 0

func _ready() -> void:
	# Forest Crossing defaults to Verdant; this probe tests Dardanor techs.
	MapSession.select_factions(&"dardanor", &"mirgath")
	var packed: PackedScene = load("res://scenes/game_2d.tscn")
	var world = packed.instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	var team: int = GameState.human_team
	var player = GameState.get_player(team)
	GameState.add_gold(team, 5000)
	var tower = world.spawn_building_2d(&"tower", team, Vector2(0, -20), true)
	var barracks = world.spawn_building_2d(&"barracks", team, Vector2(8, -20), true)
	var duplicate = world.spawn_building_2d(&"barracks", team, Vector2(14, -20), true)
	var unit = world.spawn_unit_2d(&"footguard", team, Vector2(8, -26))
	var start_gold: int = player.gold
	tower.hp = 300
	_expect(_order(&"upgrade_tower", tower) == 1, "Tower tier II accepted")
	_expect(tower.tier == 2 and tower.max_hp == 900 and tower.hp == 450 and tower.get_effective_damage() == 45, "Original tier II stats and HP ratio")
	_expect(_order(&"upgrade_tower", tower) == 1, "Tower tier III accepted")
	_expect(tower.tier == 3 and tower.max_hp == 1200 and tower.hp == 600 and tower.get_effective_damage() == 75, "Original tier III stats")
	_expect(_order(&"upgrade_tower", tower) == 0 and player.gold == start_gold - 600, "Tier limit and exact cost")
	var old_damage: int = int(unit.data.damage)
	var old_hp: int = unit.max_hp
	unit.hp = roundi(old_hp * 0.5)
	start_gold = player.gold
	_expect(_order(&"research_tech", barracks, {"tech_id": "tempered_steel"}) == 1, "Research starts")
	_expect(_order(&"research_tech", duplicate, {"tech_id": "tempered_steel"}) == 0, "Duplicate concurrent research denied")
	_expect(_order(&"upgrade_producer", barracks) == 0, "Research and evolution mutually exclusive")
	_expect(player.gold == start_gold - 300 and int(unit.data.damage) == old_damage, "Cost paid once; no early benefit")
	barracks._tech_research_tick(25.0)
	_expect(player.has_researched_tech(&"tempered_steel") and int(unit.data.damage) == roundi(old_damage * 1.25), "Research applies to existing unit")
	_expect(_order(&"research_tech", barracks, {"tech_id": "tempered_steel"}) == 0, "Completed research denied")
	_expect(_order(&"research_tech", barracks, {"tech_id": "marshals_standard"}) == 1, "XP research is now available")
	barracks._tech_research_tick(20.0)
	_expect(player.has_researched_tech(&"marshals_standard") and is_equal_approx(unit._xp_gain_multiplier(), 1.5), "XP multiplier inherited")
	_expect(_order(&"research_tech", barracks, {"tech_id": "plated_surcoat"}) == 1, "HP research starts")
	barracks._tech_research_tick(25.0)
	_expect(unit.max_hp == roundi(old_hp * 1.25) and absf(float(unit.hp) / unit.max_hp - 0.5) < 0.03, "HP ratio maintained")
	var future = world.spawn_unit_2d(&"footguard", team, Vector2(10, -26))
	_expect(future.max_hp == unit.max_hp and int(future.data.damage) == int(unit.data.damage), "New units inherit researched effects")
	unit.apply_researched_tech(&"tempered_steel")
	_expect(int(unit.data.damage) == int(future.data.damage), "No repeated stat multiplication")
	start_gold = player.gold
	_expect(_order(&"upgrade_producer", barracks) == 1, "Signature evolution starts")
	_expect(barracks.building_id == &"barracks" and player.gold == start_gold - 400, "Evolution timed and paid once")
	_expect(not barracks.enqueue_unit(&"footguard"), "Training paused while upgrading")
	barracks._producer_upgrade_tick(15.0)
	_expect(barracks.building_id == &"sanctified_barracks" and barracks.max_hp == 750, "Signature producer identity and HP")
	_expect(FactionDB.producer_units(player.faction_id, barracks.building_id).has(&"sunward_templar"), "Signature unit unlocked in producer catalog")
	var total: int = 0
	var supported: int = 0
	for faction_id in FactionDB.factions:
		for spec in FactionDB.techs_for_faction(faction_id):
			total += 1
			if Tech.supported(spec.id):
				supported += 1
	_expect(total == 42 and supported == 41, "Research support gate covers actual catalog")
	_expect(_count_3d(world) == 0, "No 3D nodes")
	if failures == 0:
		print("[PASS] native 2D upgrades and research probe")
	get_tree().quit(0 if failures == 0 else 1)

func _order(kind: StringName, target: Node, data: Dictionary = {}) -> int:
	return int(CommandBus.submit_native_2d(kind, GameState.human_team, [], target, Vector2.ZERO, data).get("applied", 0))

func _count_3d(root: Node) -> int:
	var count: int = 1 if root is Node3D else 0
	for child in root.get_children():
		count += _count_3d(child)
	return count

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
