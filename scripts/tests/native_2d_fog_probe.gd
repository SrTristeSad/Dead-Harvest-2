extends Node
const Coords := preload("res://scripts/native2d/world_coords.gd")
const Support := preload("res://scripts/native2d/hero_power_support.gd")
const Tech := preload("res://scripts/native2d/research_support.gd")
var failures: int = 0

func _ready() -> void:
	MapSession.select_factions(&"verdant", &"mirgath")
	var world = load("res://scenes/game_2d.tscn").instantiate()
	world.enable_ai = false
	add_child(world)
	var fog = world.fog
	var team: int = GameState.human_team
	var enemy: int = GameState.enemy_team_of(team)
	var keep: Node2D = get_tree().get_first_node_in_group("keep_team_%d" % enemy)
	var own_keep: Node2D = get_tree().get_first_node_in_group("keep_team_%d" % team)
	var at: Vector2 = keep.world_position_2d()
	_expect(fog != null and fog.point_visible(own_keep.world_position_2d()), "Own keep has vision")
	_expect(not fog.point_visible(at) and not fog.point_explored(at) and not keep.visible, "Enemy base initially unknown")
	_expect(world._pick_actor(keep.global_position) == null, "Hidden building cannot be clicked")
	_expect(not world.combat_fx_visible_2d(keep, own_keep), "Hidden attacker does not generate visual traces")
	_expect(not world.combat_fx_visible_2d(own_keep, keep), "Hidden victim does not generate visual traces")
	_expect(not world.can_target_2d(team, keep) and world.can_target_2d(enemy, own_keep), "Human fog; original AI bypass")
	var sila = world.spawn_unit_2d(&"sila_heartwarden", team, own_keep.world_position_2d() + Vector2(7, 0))
	_expect(not sila.attack_target_2d(keep), "Hidden target order rejected")
	_expect(_cast(sila, &"root_smite", at) == 1, "Birdsong reveal through command bus")
	_expect(fog.point_visible(at) and fog.point_explored(at) and keep.visible, "Reveal exposes base and explores terrain")
	_expect(sila.attack_target_2d(keep), "Revealed target accepted")
	_expect(world.combat_fx_visible_2d(sila, keep), "Visible combat can generate visual traces")
	sila.stop()
	fog.tick_reveals(11.0)
	_expect(keep.visible, "Reveal lasts twelve seconds")
	fog.tick_reveals(1.0)
	_expect(not keep.visible and not fog.point_visible(at) and fog.point_explored(at), "Expired reveal preserves explored terrain, hides live buildings")
	var aman = world.spawn_unit_2d(&"aman_vizier", team, own_keep.world_position_2d() + Vector2(0, 7))
	var victim = world.spawn_unit_2d(&"drudge", enemy, at + Vector2(8, 0))
	_expect(_cast(aman, &"caravan_rush", at) == 1, "Sandstorm reveals area")
	_expect(victim.visible and victim.has_status_effect(&"move_speed_mult"), "Sandstorm reveals and slows enemy")
	_expect(is_equal_approx(victim.get_effective_move_speed(), float(victim.data.move_speed) * 0.7), "Original 30 percent slow")
	victim._tick_status_effects(8.0)
	fog.tick_reveals(8.0)
	_expect(not victim.visible and not victim.has_status_effect(&"move_speed_mult"), "Sandstorm duration ends")
	var orin = world.spawn_unit_2d(&"lance_orin", team, Vector2(-20, -20))
	_expect(is_equal_approx(fog.unit_vision(orin), 30.0), "Original hero passive vision")
	var falcon = world.spawn_unit_2d(&"falcon_rider", team, Vector2(-30, -20))
	_expect(is_equal_approx(fog.unit_vision(falcon), 30.0), "Falcon bonus vision")

	# Isolate the tree-cluster fixture from the random forest.
	for tree in get_tree().get_nodes_in_group("trees"):
		tree.remove_from_group("trees")
	var hunt_at := Vector2(-20, -16)
	var hunter = world.spawn_unit_2d(&"thornwoven_hunter", enemy, hunt_at)
	for offset in [Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0)]:
		var tree := Node2D.new()
		tree.position = Coords.to_pixels(hunt_at + offset)
		world.actors.add_child(tree)
		tree.add_to_group("trees")
	fog.update_visibility()
	_expect(hunter.visible and not hunter.is_camouflaged_from_team(team), "Trees outside original six-unit cluster range")
	hunter.apply_researched_tech(&"greenheart_vow")
	fog.update_visibility()
	_expect(hunter.is_camouflaged_from_team(team) and not hunter.visible, "Greenheart extends camouflage radius")
	_expect(not world.combat_fx_visible_2d(hunter, orin), "Camouflaged attacker cannot reveal itself through effects")
	hunter.move_to_2d(hunt_at + Vector2(1, 0))
	fog.update_visibility()
	_expect(hunter.visible and not hunter.is_camouflaged_from_team(team), "Moving breaks camouflage")
	_expect(Tech.supported(&"greenheart_vow") and Support.supported(&"orin_far_sight") and Support.supported(&"sela_skybell"), "Research and reveal powers supported")
	# Compare the indexed circles against exhaustive visibility at a
	# dense set of points, including bucket and map boundaries.
	_check_source_index(fog)
	var reveal_at := Vector2(40, 40)
	_expect(fog.add_reveal(team, reveal_at, 7.25, 1.0), "Temporary circle enters source index")
	_check_source_index(fog)
	_expect(fog.point_visible(reveal_at + Vector2(7.25, 0)), "Exact inclusive source circle edge remains visible")
	fog.tick_reveals(1.0)
	_check_source_index(fog)
	_expect(fog.point_explored(reveal_at), "Expired source preserves exploration")
	_expect(_count_3d(world) == 0, "Fog creates no 3D nodes")
	if failures == 0:
		print("[PASS] native 2D fog and reconnaissance probe")
	get_tree().quit(0 if failures == 0 else 1)

func _check_source_index(fog: Node) -> void:
	var total: int = fog._sources_pos.size()
	var exact: bool = true
	var reduced: bool = false
	for y in range(-72, 73, 3):
		for x in range(-72, 73, 3):
			var at := Vector2(x, y) + Vector2(0.25, -0.25)
			var expected: bool = false
			if fog.world_bounds.has_point(at):
				for i in range(total):
					var radius: float = fog._sources_range[i]
					if fog._sources_pos[i].distance_squared_to(at) <= radius * radius:
						expected = true
						break
			if fog.point_visible(at) != expected:
				exact = false
			if not expected and fog.last_source_candidates < total:
				reduced = true
	_expect(exact, "Source buckets exactly match exhaustive circle visibility")
	_expect(reduced, "Hidden points do not scan every source")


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
