extends Node
const Coords := preload("res://scripts/native2d/world_coords.gd")
const Support := preload("res://scripts/native2d/hero_power_support.gd")
const Tech := preload("res://scripts/native2d/research_support.gd")
var failures: int = 0

func _ready() -> void:
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	var team: int = GameState.human_team
	var enemy: int = GameState.enemy_team_of(team)
	var vrenn = world.spawn_unit_2d(&"vrenn_jarl", team, Vector2(0, 0))
	var victim = world.spawn_unit_2d(&"footguard", enemy, Vector2(2, 0))
	# Durable fixture survives the 80-damage hit, so knockback can be tested.
	victim.hp = 500
	victim.max_hp = 500
	var before: int = victim.hp
	vrenn.gain_xp(300)
	_expect(_cast(vrenn, &"rune_guard", Vector2.ZERO) == 1, "Hammerfall casts")
	_expect(victim.hp < before and victim.has_status_effect(&"stun"), "Hammerfall damage and level-three stun")
	_expect(victim._knockback_left > 0.0, "Knockback persists across ticks")
	victim._tick_knockback_2d(0.1)
	_expect(victim.world_position_2d().x > 2.0, "Knockback moves target in native coordinates")
	_expect(_cast(vrenn, &"icebreaker", Vector2.ZERO) == 1 and victim.has_status_effect(&"move_speed_mult"), "Ice aura")

	var ilta = world.spawn_unit_2d(&"ilta_foundress", team, Vector2(20, 0))
	var machine = world.spawn_unit_2d(&"steam_walker", team, Vector2(21, 0))
	machine.hp = 10
	_expect(_cast(ilta, &"field_repair", Vector2(21, 0)) == 1 and machine.hp == machine.max_hp, "Mechanical repair")
	var korrin = world.spawn_unit_2d(&"master_korrin", team, Vector2(22, 0))
	korrin.gain_xp(300)
	_expect(_cast(korrin, &"korrin_calibrate", Vector2(21, 0)) == 1, "Calibrate")
	_expect(machine.has_status_effect(&"ignore_splash") and is_equal_approx(machine._attack_pierce_ratio(), 0.5), "Calibrate shielding and pierce")
	var vela = world.spawn_unit_2d(&"vela_threnn", enemy, Vector2(21, 2))
	before = machine.hp
	machine.apply_piercing_damage(100, 0.5, vela)
	_expect(machine.hp == before - 75, "Half of fifty percent mitigation pierced")
	var judge = world.spawn_unit_2d(&"the_brass_judge", team, Vector2(-20, 0))
	var line_target = world.spawn_unit_2d(&"footguard", enemy, Vector2(-14, 0))
	var off_line = world.spawn_unit_2d(&"footguard", enemy, Vector2(-14, 5))
	line_target.hp = 1000
	line_target.max_hp = 1000
	before = off_line.hp
	_expect(_cast(judge, &"brass_patent_strike", Vector2(-10, 0)) == 1, "Patent Strike")
	_expect(line_target.hp == 750 and line_target.has_status_effect(&"ability_disable") and off_line.hp == before, "Line width and damage")
	var stone = world.spawn_unit_2d(&"stone_speaker", team, Vector2(0, 20))
	stone.gain_xp(300)
	var avalanche_at := Vector2(0, 22)
	_expect(_cast(stone, &"stone_avalanche", avalanche_at) == 1, "Level-three avalanche")
	var obstacles: Array = get_tree().get_nodes_in_group("temporary_path_blockers")
	_expect(obstacles.size() == 1, "Timed blocker created")
	if not obstacles.is_empty():
		var obstacle = obstacles[0]
		var cell: Vector2i = NavSystem.grid.world_to_cell(avalanche_at)
		_expect(not NavSystem.grid.is_cell_walkable(cell), "Blocker reserves grid")
		obstacle.tick_lifetime(8.0)
		_expect(obstacle.expired and NavSystem.grid.is_cell_walkable(cell), "Blocker releases grid on expiry")
	_expect(_cast(stone, &"stone_avalanche", avalanche_at) == 0, "Level-three once per match")

	var vona = world.spawn_unit_2d(&"vona_packmother", team, Vector2(20, 20))
	var prey = world.spawn_unit_2d(&"footguard", enemy, Vector2(25, 20))
	before = prey.hp
	_expect(_cast(vona, &"clawstorm", prey.world_position_2d()) == 1, "Feral leap")
	_expect(prey.hp < before and vona.world_position_2d().distance_to(prey.world_position_2d()) < 3.0, "Leap damages and lands near target")

	# Isolate walking-oak test from the full forest.
	for tree in get_tree().get_nodes_in_group("trees"):
		tree.remove_from_group("trees")
	var tree := Node2D.new()
	tree.position = Coords.to_pixels(Vector2(-25, 20))
	world.actors.add_child(tree)
	tree.add_to_group("trees")
	var marshal = world.spawn_unit_2d(&"green_marshal", team, Vector2(-25, 15))
	_expect(_cast(marshal, &"greenheart_call", Vector2(-25, 20)) == 1, "Walking Oaks cast")
	var oaks: Array = GameState.get_player(team).units.filter(func(actor): return actor.unit_id == &"walking_oak")
	_expect(oaks.size() == 1, "One oak per tree")
	if not oaks.is_empty():
		_expect(oaks[0].collision_layer == 4 and is_equal_approx(oaks[0].body_radius_2d(), 1.35), "Mobile physical oak obstacle")
		oaks[0]._tick_temporary_lifetime(30.0)
		_expect(oaks[0].dead, "Oak expires")
	var pale = world.spawn_unit_2d(&"pale_charger", team, Vector2(25, -20))
	_expect(is_equal_approx(pale.pale_charger_pass_through_distance(), 3.0), "Original pale avoidance range")
	pale.apply_researched_tech(&"pale_bridle")
	_expect(is_equal_approx(pale.pale_charger_pass_through_distance(), 4.5), "Pale Bridle expands neighbor range")
	_expect(Tech.supported(&"pale_bridle") and not Tech.supported(&"stone_speak_vow"), "Only implemented research unlocked")
	_expect(_count_3d(world) == 0, "No 3D nodes")
	if failures == 0:
		print("[PASS] native 2D advanced hero powers probe")
	get_tree().quit(0 if failures == 0 else 1)

func _cast(hero: Node, id: StringName, at: Vector2) -> int:
	return int(CommandBus.submit_native_2d(&"hero_power", hero.team, [], hero, at, {"power_id": String(id)}).get("applied", 0))

func _count_3d(root: Node) -> int:
	var count: int = 1 if root is Node3D else 0
	for child in root.get_children():
		count += _count_3d(child)
	return count

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
