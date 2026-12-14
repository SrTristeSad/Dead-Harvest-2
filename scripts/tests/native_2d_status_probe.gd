extends Node
const Coords := preload("res://scripts/native2d/world_coords.gd")
const Tech := preload("res://scripts/native2d/research_support.gd")
var failures: int = 0

func _ready() -> void:
	MapSession.select_factions(&"houndar", &"mirgath")
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	world.enable_fog = false
	add_child(world)
	var team: int = GameState.human_team
	var enemy: int = GameState.enemy_team_of(team)
	# A dedicated clear region avoids the initial squads and their AI.
	var claw = world.spawn_unit_2d(&"tooth_and_claw", team, Vector2(-8, -10))
	var victim = world.spawn_unit_2d(&"drudge", enemy, Vector2(-7, -10))
	claw.apply_researched_tech(&"tooth_bound")
	claw._apply_roster_on_hit(victim, 10, false, victim.world_position_2d())
	_expect(victim.has_status_effect(&"bleed"), "Houndar on-hit bleed")
	var hp_before: int = victim.hp
	victim._tick_status_effects(1.0)
	_expect(victim.hp == hp_before - 6, "Researched bleed uses original DPS with fractional accumulation")
	victim._tick_status_effects(2.0)
	_expect(victim.hp == hp_before - 18 and not victim.has_status_effect(&"bleed"), "Bleed expires and ticks for three seconds")
	victim.add_status_effect(&"freeze", 1.0, 0.2, claw)
	var pos: Vector2 = victim.global_position
	victim.move_to_2d(Vector2(-1, -10))
	victim._physics_process(0.1)
	_expect(victim.global_position == pos and victim.has_status_effect(&"freeze"), "Freeze suspends movement")
	victim._tick_status_effects(0.2)
	_expect(not victim.has_status_effect(&"freeze"), "Freeze expires")
	victim.add_status_effect(&"move_speed_mult", 0.5, 1.0, claw)
	_expect(is_equal_approx(victim.get_effective_move_speed(), float(victim.data.move_speed) * 0.5), "Slow affects native speed")
	var ally = world.spawn_unit_2d(&"ridgeback", team, Vector2(-8, -9))
	var before_mult: float = ally._pack_damage_multiplier()
	ally.apply_researched_tech(&"wolf_bound")
	_expect(ally._pack_damage_multiplier() > before_mult, "Pack research increases ally bonus")
	var caster = world.spawn_unit_2d(&"pyre_lobber", enemy, Vector2(12, -10))
	caster.apply_researched_tech(&"pyre_bottle")
	var primary = world.spawn_unit_2d(&"pup_handler", team, Vector2(12, -9))
	var secondary = world.spawn_unit_2d(&"pup_handler", team, Vector2(16.5, -9))
	var outside = world.spawn_unit_2d(&"pup_handler", team, Vector2(18, -9))
	var secondary_hp: int = secondary.hp
	var outside_hp: int = outside.hp
	caster._apply_roster_on_hit(primary, 10, false, primary.world_position_2d())
	_expect(secondary.hp == secondary_hp - 10 and secondary.has_status_effect(&"burn"), "Researched splash hits expanded radius")
	_expect(outside.hp == outside_hp and not outside.has_status_effect(&"burn"), "Outside splash untouched")
	_expect(primary.has_status_effect(&"burn"), "Primary target burns")
	var bone = world.spawn_unit_2d(&"bone_reaver", enemy, Vector2(20, 12))
	bone.apply_researched_tech(&"three_bound_vow")
	var p = GameState.get_player(enemy)
	var count: int = p.units.size()
	bone.apply_damage(bone.hp, claw)
	_expect(p.units.size() == count + 2, "Death creates three husks and removes original")
	var split_count: int = 0
	for actor in p.units:
		if actor.unit_id == &"husk_bearer" and actor.has_meta("husk_rebirthed"):
			split_count += 1
	_expect(split_count == 3, "Split husks cannot rebirth again")
	var skull = world.spawn_unit_2d(&"skullpaint", enemy, Vector2(20, -20))
	skull.apply_researched_tech(&"twin_skull_paint")
	skull.apply_damage(ceili(float(skull.max_hp) * 0.5), claw)
	_expect(is_equal_approx(skull.skullpaint_frenzy_duration(), 10.0), "Frenzy research uses original duration")
	_expect(is_equal_approx(skull._effective_attack_cooldown(), float(skull.data.attack_cooldown) / 1.5), "Frenzy increases attack speed")
	var falcon = world.spawn_unit_2d(&"falcon_rider", enemy, Vector2(25, -20))
	falcon.apply_researched_tech(&"falcons_eye_vow")
	falcon.attack_move_to_2d(Vector2(28, -20))
	_expect(falcon._can_fire_while_attack_moving() and is_equal_approx(falcon._moving_accuracy_damage_multiplier(), 1.25), "Mounted shooting research")
	_expect(Tech.supported(&"wolf_speak") and Tech.supported(&"alpha_vow") and Tech.supported(&"pale_bridle") and not Tech.supported(&"stone_speak_vow"), "Only implemented effects unlocked")
	_expect(_count_3d(world) == 0, "Special effects spawn no 3D nodes")
	if failures == 0:
		print("[PASS] native 2D combat status and roster probe")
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
