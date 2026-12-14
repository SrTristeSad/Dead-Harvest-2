extends Node
const Support := preload("res://scripts/native2d/hero_power_support.gd")
const Coords := preload("res://scripts/native2d/world_coords.gd")
var failures: int = 0

func _ready() -> void:
	MapSession.select_factions(&"ashen", &"dardanor")
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	var team: int = GameState.human_team
	var enemy: int = GameState.enemy_team_of(team)
	var player = GameState.get_player(team)
	var caster = world.spawn_unit_2d(&"zeb_caretaker", team, Vector2(0, 20))
	# Four corpses inside range and one outside, from normal unit deaths.
	for i in range(4):
		var victim = world.spawn_unit_2d(&"footguard", enemy, Vector2(i * 2, 22))
		victim.apply_damage(victim.hp)
	var distant = world.spawn_unit_2d(&"footguard", enemy, Vector2(20, 22))
	distant.apply_damage(distant.hp)
	_expect(get_tree().get_nodes_in_group("corpses").size() == 5, "Real deaths record corpses")
	var before: int = player.units.size()
	_expect(_cast(caster, &"ash_burst", Vector2(0, 22)) == 1, "Reanimate through command bus")
	_expect(player.units.size() == before + 3, "At most three corpses raised")
	_expect(get_tree().get_nodes_in_group("corpses").size() == 2, "Consumed corpses immediately removed")
	var raised: Array = player.units.filter(func(actor): return actor.has_meta("reanimated_husk"))
	_expect(raised.size() == 3, "Raised units identified")
	for husk in raised:
		_expect(husk.has_meta("temporary_summon") and husk.has_meta("husk_rebirthed") and is_equal_approx(husk.temporary_time_left, 30.0), "Temporary 30s husk cannot rebirth")
	if raised.size() >= 2:
		var killed = raised[0]
		killed.apply_damage(killed.hp)
		_expect(get_tree().get_nodes_in_group("corpses").size() == 2, "Killed temporary unit leaves no corpse")
		var expired = raised[1]
		_expect(not expired._tick_temporary_lifetime(29.0) and not expired.dead, "No early expiry")
		_expect(expired._tick_temporary_lifetime(1.0) and expired.dead and not player.units.has(expired), "Expiry removes temporary unit")
		_expect(get_tree().get_nodes_in_group("corpses").size() == 2, "Expired unit leaves no corpse")
	var remaining: Array = get_tree().get_nodes_in_group("corpses")
	for corpse in remaining:
		corpse.tick_lifetime(45.0)
		_expect(not corpse.available(), "45 second corpse expires")
	_expect(get_tree().get_nodes_in_group("corpses").is_empty(), "Expired corpses not reusable")
	caster._tick_power_cooldowns(90.0)
	_expect(_cast(caster, &"ash_burst", Vector2(0, 22)) == 0 and caster.get_power_cooldown(&"ash_burst") == 0.0, "No corpse means no wasted cast")

	# Other hero powers use their original rosters and durations.
	var bevan = world.spawn_unit_2d(&"commander_bevan", enemy, Vector2(-20, 18))
	var ep = GameState.get_player(enemy)
	before = ep.units.size()
	_expect(_cast(bevan, &"bevan_march_templars", Vector2(-20, 18)) == 1, "March of the Templars")
	var templars: Array = ep.units.filter(func(actor): return actor.unit_id == &"sunward_templar" and actor.has_meta("temporary_summon"))
	_expect(templars.size() == 6 and ep.units.size() == before + 6, "Six temporary templars")
	for unit in templars:
		_expect(is_equal_approx(unit.temporary_time_left, 60.0), "Original 60s duration")
		_expect(NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(unit.world_position_2d())), "Summon avoids blocked cells")
	_expect(_cast(bevan, &"bevan_march_templars", Vector2(-20, 18)) == 0, "Once per match")
	bevan.apply_damage(bevan.hp)
	var replacement = world.spawn_unit_2d(&"commander_bevan", enemy, Vector2(-20, 18))
	_expect(_cast(replacement, &"bevan_march_templars", Vector2(-20, 18)) == 0, "Once-per-match survives hero death")
	var aman = world.spawn_unit_2d(&"aman_vizier", team, Vector2(20, 18))
	_expect(_cast(aman, &"sunstrike", Vector2(20, 18)) == 1, "Mirage cast")
	var decoys: Array = player.units.filter(func(actor): return actor.has_meta("mirage_decoy"))
	_expect(decoys.size() == 1, "One decoy")
	if not decoys.is_empty():
		var decoy = decoys[0]
		_expect(decoy.hp == 100 and not decoy.can_attack() and not decoy.can_build() and is_equal_approx(decoy.temporary_time_left, 10.0), "Original noncombat decoy")
		var corpse_count: int = get_tree().get_nodes_in_group("corpses").size()
		decoy.apply_damage(decoy.hp)
		_expect(get_tree().get_nodes_in_group("corpses").size() == corpse_count, "Decoy does not leave corpse")
	var count: int = 0
	for id in FactionDB.powers:
		if Support.supported(id):
			count += 1
	_expect(count == 38, "38/47 powers available")
	_expect(not Support.supported(&"greenheart_call") and Support.supported(&"root_smite"), "Unported tree avoidance gated; reveal supported")
	_expect(_count_3d(world) == 0, "No Node3D created")
	if failures == 0:
		print("[PASS] native 2D summons and corpses probe")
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
