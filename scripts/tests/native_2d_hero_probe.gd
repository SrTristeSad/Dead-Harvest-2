extends Node
const Support := preload("res://scripts/native2d/hero_power_support.gd")
var failures: int = 0

func _ready() -> void:
	MapSession.select_factions(&"dardanor", &"mirgath")
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	var team: int = GameState.human_team
	var enemy: int = GameState.enemy_team_of(team)
	var p = GameState.get_player(team)
	var hero = world.spawn_unit_2d(&"captain_lieutenant", team, Vector2(0, 0))
	var fighter = world.spawn_unit_2d(&"footguard", team, Vector2(1, 0))
	var victim = world.spawn_unit_2d(&"drudge", enemy, Vector2(2, 0))
	var base_hp: int = hero.max_hp
	var base_damage: int = int(hero.data.damage)
	hero.gain_xp(99)
	_expect(hero.level == 1, "No early level")
	hero.gain_xp(1)
	_expect(hero.level == 2 and hero.max_hp == roundi(base_hp * 1.2) and int(hero.data.damage) == roundi(base_damage * 1.25), "Original level 2 growth")
	hero.gain_xp(200)
	_expect(hero.level == 3 and hero.xp == 300, "Cumulative XP and cap")
	_expect(hero.max_hp == roundi(roundi(base_hp * 1.2) * 1.2), "Compounded HP")
	var original_damage: int = int(hero.data.damage)
	var original_hp: int = hero.max_hp
	fighter.hp = maxi(1, fighter.max_hp - 90)
	var before: int = fighter.hp
	_expect(_cast(hero, &"heal_aura", Vector2.ZERO) == 1, "Heal through command bus")
	_expect(fighter.hp == mini(fighter.max_hp, before + 80), "Healing amount")
	_expect(_cast(hero, &"heal_aura", Vector2.ZERO) == 0, "Cooldown blocks repeat")
	hero._tick_power_cooldowns(30.0)
	_expect(hero.can_use_power(&"heal_aura"), "Cooldown expires")
	_expect(_cast(hero, &"hellfire", Vector2.ZERO) == 0, "Foreign power denied")
	_expect(_cast(hero, &"smite", Vector2(2, 0)) == 1 and victim.dead, "Smite kills target")
	var distant = world.spawn_unit_2d(&"captain_lieutenant", team, Vector2(-30, -30))
	var assist_target = world.spawn_unit_2d(&"drudge", enemy, Vector2(-29, -30))
	var assist = world.spawn_unit_2d(&"footguard", team, Vector2(-28, -30))
	assist.apply_researched_tech(&"marshals_standard")
	assist.target = assist_target
	assist_target.hp = 1
	assist._perform_attack()
	var credit: int = int(maxi(1, roundi(float(maxi(10, int(assist_target.get_cost() * 0.2))) * 1.5)) * 0.5)
	_expect(distant.xp == credit, "Research and nearby hero assist XP")
	# Remove the test-only second captain without triggering a second respawn.
	distant.set_meta("temporary_summon", true)
	distant.apply_damage(distant.hp)
	hero.apply_damage(hero.hp)
	_expect(p.pending_hero_respawns.size() == 1 and is_equal_approx(float(p.pending_hero_respawns[0].time_left), 180.0), "Level 3 respawn queue")
	_expect(GameState.native_hero_owned_or_pending(team, &"captain_lieutenant"), "Cannot recruit duplicate pending hero")
	GameState._tick_hero_respawns(179.0)
	_expect(p.pending_hero_respawns.size() == 1, "No early return")
	GameState._tick_hero_respawns(1.0)
	var returned: Node2D
	for actor in p.units:
		if actor.unit_id == &"captain_lieutenant" and not actor.dead:
			returned = actor
			break
	_expect(returned != null and p.pending_hero_respawns.is_empty(), "Hero returns at keep")
	if returned != null:
		_expect(returned.level == 3 and returned.xp == 300 and returned.max_hp == original_hp and int(returned.data.damage) == original_damage, "Respawn preserves progression")
	var total: int = 0
	var count: int = 0
	for id in FactionDB.powers:
		total += 1
		if Support.supported(id):
			count += 1
	_expect(total > count and count >= 20 and not Support.supported(&"greenheart_call"), "Unsupported powers gated")
	_expect(_count_3d(world) == 0, "Heroes and powers are native 2D")
	if failures == 0:
		print("[PASS] native 2D hero progression and powers probe")
	get_tree().quit(0 if failures == 0 else 1)

func _cast(hero: Node, id: StringName, at: Vector2) -> int:
	return int(CommandBus.submit_native_2d(&"hero_power", GameState.human_team, [], hero, at, {"power_id": String(id)}).get("applied", 0))

func _count_3d(root: Node) -> int:
	var count: int = 1 if root is Node3D else 0
	for child in root.get_children():
		count += _count_3d(child)
	return count

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
