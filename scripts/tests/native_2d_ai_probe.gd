extends Node
const AI := preload("res://scripts/ai/ai_controller.gd")
const Coords := preload("res://scripts/native2d/world_coords.gd")
var failures: int = 0

func _ready() -> void:
	var packed: PackedScene = load("res://scenes/game_2d.tscn")
	var world = packed.instantiate()
	world.enable_fog = false
	add_child(world)
	var ai = world.ai_controller
	_expect(ai != null and ai.native_2d, "Native scene attaches original AI")
	if ai == null:
		get_tree().quit(1)
		return
	ai.set_process(false)
	ai.set_physics_process(false)
	var team: int = GameState.ai_team
	var p = GameState.get_player(team)
	_expect(p != null and p.kind == GameState.AI and p.faction_id == &"mirgath", "Original enemy faction")
	_expect(ai._difficulty_id() == MapSession.selected_ai_difficulty, "Difficulty wired")
	_expect(AI.gold_handicap_per_second_for_difficulty(&"easy") == 3 and AI.gold_handicap_per_second_for_difficulty(&"normal") == 5 and AI.gold_handicap_per_second_for_difficulty(&"hard") == 7, "Original gold profiles")
	var keep: Node = ai._keep
	var worker: Node
	var farm: Node
	for actor in p.units:
		if actor.can_build():
			worker = actor
			break
	for building in p.buildings:
		if building.is_harvest_source():
			farm = building
			break
	_expect(keep != null and worker != null and farm != null, "AI initial actors")
	if keep == null or worker == null or farm == null:
		get_tree().quit(1)
		return
	var gold: int = p.gold
	ai._train_builder_if_low()
	_expect(keep.queue.size() == 1 and p.gold == gold - FactionDB.unit_train_cost(&"drudge"), "AI buys builder")
	gold = p.gold
	_expect(ai._try_next_build_step(), "AI advances Mirgath order")
	var order: Dictionary = worker.pending_build_order_2d()
	_expect(StringName(order.get("id", "")) == &"barracks" and p.gold == gold, "Barracks order defers cost")
	if order.is_empty():
		get_tree().quit(1)
		return
	var at: Vector2 = order.position
	_expect(ai._native_pending_count(p, &"barracks") == 1, "Pending order counted")
	_expect(not world.can_place_2d(&"barracks", team, at), "Pending site reserved")
	worker.global_position = Coords.to_pixels(at + Vector2(0, 2.9))
	worker._build_tick(0.01)
	_expect(p.gold == gold - int(FactionDB.building(&"barracks").cost), "Construction paid once")
	var barracks: Node
	for building in p.buildings:
		if building.building_id == &"barracks":
			barracks = building
			break
	_expect(barracks != null, "AI spawned native barracks")
	if barracks == null:
		get_tree().quit(1)
		return
	barracks._construction_tick(float(barracks.data.build_time))
	worker._build_tick(0.01)
	ai._dispatch_harvesters()
	_expect(worker.state == Unit.STATE_HARVEST and farm.active_harvester_count() == 1, "Worker assigned to economy")
	gold = p.gold
	worker.global_position = farm.global_position + Coords.to_pixels(Vector2(0, 2.6))
	worker._harvest_tick(20.0 / farm.harvest_gold_per_second())
	worker.global_position = keep.global_position + Coords.to_pixels(Vector2(0, 4))
	worker._harvest_tick(0.1)
	_expect(p.gold == gold + 20, "Real worker deposits gold")
	worker.stop()
	# Extra fixture funding only; troops are paid through the actual queue.
	GameState.add_gold(team, 500)
	for i in range(5):
		var before: int = p.gold
		ai._train_from_producers()
		_expect(not barracks.queue.is_empty() and p.gold < before, "AI purchases troop")
		if not barracks.queue.is_empty():
			barracks._producer_tick(barracks.current_train_left)
	var fighters: Array = p.units.filter(func(actor): return actor.can_attack() and actor.get_archetype() == &"melee")
	_expect(fighters.size() == 5, "Five trained Mirgath melee units")
	var remaining_gold: int = p.gold
	p.gold = FactionDB.unit_train_cost(&"pit_reaver")
	_expect(not ai._can_afford_army(FactionDB.unit_train_cost(&"pit_reaver")), "Army spending preserves the next construction budget")
	p.gold = remaining_gold
	# Nearby hostile fighters take priority over launching an offensive.
	var intruder = world.spawn_unit_2d(&"thornblade", GameState.human_team, keep.world_position_2d() + Vector2(0, 7))
	_expect(ai._native_base_threat() == intruder, "AI detects combat threat near home")
	GameState.match_time = 120.0
	ai._maybe_send_wave()
	for fighter in fighters:
		_expect(fighter.state != Unit.STATE_ATTACK_MOVE, "Base threat delays offensive wave")
	var defenders: int = ai._defend_native_base()
	_expect(defenders > 0, "Local combat units respond to threat")
	for fighter in fighters:
		if fighter.state == Unit.STATE_ATTACK:
			_expect(fighter.target == intruder, "Defender targets local attacker")
		fighter.stop()
	_expect(worker.state != Unit.STATE_ATTACK, "Defense does not conscript workers")
	intruder.apply_damage(intruder.hp * 3)
	_expect(ai._native_base_threat() == null, "Dead threat no longer blocks offensive")
	GameState.match_time = 119.0
	ai._maybe_send_wave()
	for fighter in fighters:
		_expect(fighter.state != Unit.STATE_ATTACK_MOVE, "No early wave")
	GameState.match_time = 120.0
	ai._maybe_send_wave()
	for fighter in fighters:
		_expect(fighter.state == Unit.STATE_ATTACK_MOVE, "First wave issues combat orders")
	_expect(worker.state != Unit.STATE_ATTACK_MOVE, "Worker excluded from wave")
	var wave: Dictionary = CommandBus.last_command()
	_expect(String(wave.get("kind", "")) == "attack_move" and wave.get("actor_refs", []).size() == fighters.size(), "Wave uses one collective formation command")
	_expect(wave.get("data", {}).get("formation") == "compact", "Mirgath melee offensive uses compact doctrine")
	var doctrines: Dictionary = {&"dardanor": &"line", &"mirgath": &"compact", &"verdant": &"line", &"ashen": &"compact", &"sahanar": &"line", &"granmar": &"line", &"pirust": &"compact", &"houndar": &"compact"}
	for faction in doctrines:
		_expect(AI.native_wave_formation_for(faction, 12, 2) == doctrines[faction], "Faction uses its baseline offensive formation: " + String(faction))
		_expect(AI.native_wave_formation_for(faction, 3, 2) == &"compact", "Small detachments stay compact")
	_expect(AI.native_wave_formation_for(&"mirgath", 8, 4) == &"line", "Ranged-heavy army adapts to a wider front")
	_expect(AI.native_wave_formation_for(&"pirust", 8, 5) == &"line", "Ranged-heavy mechanical army adapts its deployment")
	_expect(AI.native_wave_formation_for(&"houndar", 8, 6) == &"compact", "Pack faction preserves close formation")
	var composition: Array[Node] = []
	for i in range(4):
		composition.append(world.spawn_unit_2d(&"bone_slinger", team, Vector2(-60 + i * 2, -60)))
	_expect(ai._native_wave_formation(composition) == &"line", "Actual ranged roster selects wider formation")
	composition[0].hp = 1
	composition[0].apply_damage(1)
	_expect(ai._native_wave_formation(composition) == &"compact", "Formation adapts to surviving detachment size")
	for actor in composition:
		if not actor.dead:
			actor.apply_damage(actor.hp * 3)
	var goals: Dictionary = {}
	for fighter in fighters:
		goals[fighter.move_target] = true
	_expect(goals.size() == fighters.size(), "Wave receives distinct formation destinations")
	var human_keep: Node2D = ai._human_native_keep()
	if not fighters.is_empty() and human_keep != null:
		var attacker = fighters[0]
		attacker.global_position = human_keep.global_position + Coords.to_pixels(Vector2(0, 4))
		attacker._physics_process(0.01)
		_expect(attacker.state == Unit.STATE_ATTACK, "Attack move acquires keep perimeter")
		var before_hp: int = human_keep.hp
		attacker._attack_tick(0.01)
		_expect(human_keep.hp < before_hp, "AI damages keep")
	# Reserve surplus soldiers without reducing the required offensive roster.
	var home: Vector2 = keep.world_position_2d()
	var reserve = world.spawn_unit_2d(&"pit_reaver", team, home + Vector2(0, 6))
	var available: Array[Node] = []
	for i in range(fighters.size()):
		var fighter = fighters[i]
		fighter.position = Coords.to_pixels(home + Vector2(-26, float(i)))
		available.append(fighter)
	available.append(reserve)
	var outgoing: Array[Node] = ai._native_wave_attackers(available, [[&"melee", 5]], 1)
	_expect(outgoing.size() == 5 and not outgoing.has(reserve), "Reserve stays near base without reducing required roster")
	_expect(float(AI.native_tactics_for(&"sahanar").retreat_hp) > float(AI.native_tactics_for(&"mirgath").retreat_hp), "Faction retreat profiles differ")
	var wounded = fighters[0]
	wounded.position = Coords.to_pixels(home + Vector2(-24, 0))
	wounded.hp = 1
	wounded.state = Unit.STATE_ATTACK
	var hp_before: int = wounded.hp
	_expect(ai._manage_native_retreats() == 1, "Wounded combatant retreats")
	_expect(wounded.state == Unit.STATE_MOVE and ai._native_is_withdrawing(wounded), "Retreat issues movement and sets exclusion timer")
	_expect(wounded.move_target.distance_to(home) <= 12.0 and wounded.hp == hp_before, "Retreat heads home without artificial healing")
	_expect(ai._manage_native_retreats() == 0, "Retreat is not reissued every think tick")
	# Alternate objectives require independent AI reconnaissance.
	var remote_at := Vector2(-48, -55)
	var economic = world.spawn_building_2d(&"farm", GameState.human_team, remote_at, true)
	var scouting: Array[Node] = [reserve]
	_expect(not ai._native_recon_sees(remote_at, ai._native_recon_sources()), "Remote economy is outside AI vision")
	_expect(ai._native_choose_objective(scouting, human_keep) == human_keep, "Unobserved economy cannot redirect a wave")
	reserve.position = Coords.to_pixels(remote_at + Vector2(5, 0))
	_expect(ai._native_recon_sees(remote_at, ai._native_recon_sources()), "Nearby soldier scouts economy independently of human fog")
	_expect(ai._native_choose_objective(scouting, human_keep) == economic, "Observed exposed economy becomes an alternate objective")
	# A second wave may open a separate, observed and viable front
	# without stealing soldiers from the first wave.
	var second_at := remote_at + Vector2(27, 0)
	var second_farm = world.spawn_building_2d(&"farm", GameState.human_team, second_at, true)
	var first_front: Array[Node] = []
	var second_front: Array[Node] = []
	for i in range(3):
		first_front.append(world.spawn_unit_2d(&"pit_reaver", team, remote_at + Vector2(5, float(i) * 2.0)))
		second_front.append(world.spawn_unit_2d(&"pit_reaver", team, second_at + Vector2(5, float(i) * 2.0)))
	_expect(ai._native_begin_wave(first_front, remote_at) == 3, "Existing front launches as a separate offensive")
	_expect(ai._native_coordinated_wave_destination(second_front, remote_at, human_keep) == second_at, "Viable reinforcement chooses a separate observed objective when first front is strong")
	_expect(ai._native_coordinated_wave_destination(scouting, remote_at, human_keep) == remote_at, "Small reinforcement stays with established front")
	for actor in first_front:
		actor.set_meta("ai_wave_rally", remote_at + Vector2(5, 0))
		actor.set_meta("ai_wave_deadline", GameState.match_time + 20.0)
	_expect(ai._native_coordinated_wave_destination(second_front, remote_at, human_keep) == remote_at, "Still assembling first front does not justify splitting forces")
	for actor in first_front:
		actor.remove_meta("ai_wave_rally")
		actor.remove_meta("ai_wave_deadline")
	var defenders_second: Array[Node] = []
	for i in range(16):
		defenders_second.append(world.spawn_unit_2d(&"thornblade", GameState.human_team, second_at + Vector2(float(i % 4) - 2.0, 4.0 + floorf(float(i) / 4.0))))
	var claimed_sites: Array[Vector2] = [remote_at, human_keep.world_position_2d()]
	_expect(ai._native_choose_objective(second_front, human_keep, claimed_sites) == null, "Overmatched second front and claimed targets are rejected")
	for actor in defenders_second:
		actor.apply_damage(actor.hp * 3)
	second_farm.apply_damage(second_farm.hp * 3)
	for actor in first_front + second_front:
		actor.apply_damage(actor.hp * 3)
	ai._refresh_native_recon()
	_expect(ai._recon_objectives.has(remote_at), "Observed objective stored in memory")
	_expect(ai._recon_sectors.has(ai._native_recon_cell(remote_at)), "Observed terrain sector recorded")
	reserve.position = Coords.to_pixels(home + Vector2(0, 6))
	ai._refresh_native_recon()
	_expect(ai._recon_objectives.has(remote_at), "Objective remembered outside current vision")
	economic.apply_damage(economic.hp * 2)
	ai._refresh_native_recon()
	_expect(ai._recon_objectives.has(remote_at), "Unseen destruction does not leak into memory")
	reserve.position = Coords.to_pixels(remote_at + Vector2(5, 0))
	ai._refresh_native_recon()
	_expect(not ai._recon_objectives.has(remote_at), "Revisiting empty site removes stale objective")
	_expect(ai._native_choose_objective(scouting, human_keep) == human_keep, "Destroyed objective is excluded")
	# Scout only when the minimum offensive roster can still be assembled.
	for fighter in fighters:
		fighter.stop()
		fighter.hp = fighter.max_hp
		if fighter.has_meta("ai_withdraw_until"):
			fighter.remove_meta("ai_withdraw_until")
	reserve.position = Coords.to_pixels(home + Vector2(0, 6))
	reserve.stop()
	ai._next_scout_time = 0.0
	_expect(ai._dispatch_native_scout() == 1, "Surplus soldier receives scouting mission")
	_expect(ai._native_is_scouting(reserve), "Scout excluded from offensive orders while traveling")
	_expect(ai._dispatch_native_scout() == 0, "No repeated scout dispatch during cooldown")
	var save = preload("res://scripts/native2d/native_match_save.gd")
	var snapshot: Dictionary = save.capture(world)
	_expect(save.validate(snapshot).ok, "Recon memory validates in match snapshot")
	var sector_count: int = ai._recon_sectors.size()
	ai._recon_sectors.clear()
	save.restore_ai(ai, snapshot)
	_expect(ai._recon_sectors.size() == sector_count and ai._next_scout_time > GameState.match_time, "Recon sectors and scout cooldown restored")
	_expect(float(AI.native_tactics_for(&"sahanar").economy_weight) > float(AI.native_tactics_for(&"pirust").economy_weight), "Economic target priorities differ by faction")
	# Forward construction must have local military support and a reserved budget.
	GameState.match_time = 240.0
	worker.stop()
	var direction: Vector2 = (human_keep.world_position_2d() - home).normalized()
	for i in range(fighters.size()):
		fighters[i].stop()
		fighters[i].position = Coords.to_pixels(home + direction * 42.0 + direction.orthogonal() * (float(i) - 2.0) * 2.0)
	var funds: int = p.gold
	p.gold = 0
	_expect(not ai._try_native_outpost(), "Expansion does not bypass construction budget")
	p.gold = 10000
	var site: Variant = ai._native_outpost_site(worker)
	_expect(site is Vector2, "Supported territory provides forward tower site")
	if site is Vector2:
		var expansion_gold: int = p.gold
		_expect(ai._try_native_outpost(), "AI orders supported forward tower")
		var pending: Dictionary = worker.pending_build_order_2d()
		_expect(not pending.is_empty() and pending.get("id") == &"tower" and p.gold == expansion_gold, "Outpost uses normal deferred construction payment")
		_expect(ai._native_outpost_count() == 1 and not ai._try_native_outpost(), "Pending outpost counted and duplicate order prevented")
		if not pending.is_empty():
			var forward_at: Vector2 = pending.position
			_expect(ai._manage_native_garrisons() == 2, "Pending outpost receives two protective guards")
			var guards: Array = p.units.filter(func(unit): return ai._native_is_guard(unit))
			_expect(guards.size() == 2, "Exactly two guards assigned")
			if guards.size() == 2:
				_expect(guards[0].get_meta("ai_guard_goal") != guards[1].get_meta("ai_guard_goal"), "Guard positions are distinct")
				for guard in guards:
					guard.position = Coords.to_pixels(guard.get_meta("ai_guard_goal"))
					guard.stop()
				ai._manage_native_garrisons()
				for guard in guards:
					_expect(guard.holding_position, "Guard holds its defensive position")
				var guarded_snapshot: Dictionary = save.capture(world)
				_expect(save.validate(guarded_snapshot).ok, "Guard assignments validate in snapshot")

			worker.position = Coords.to_pixels(forward_at + Vector2(0, 1))
			worker._build_tick(0.016)
			var towers: Array[Node] = ai._native_forward_towers()
			_expect(towers.size() == 1 and p.gold == expansion_gold - int(FactionDB.building(&"tower").cost), "Forward tower is paid and built through simulation")
			if not towers.is_empty():
				var tower = towers[0]
				tower._construction_tick(float(tower.data.build_time))
				var soldier = fighters[0]
				soldier.position = Coords.to_pixels(forward_at + direction * 6.0)
				_expect(ai._native_retreat_anchor(soldier).is_equal_approx(forward_at), "Finished forward tower provides nearer retreat anchor")
				# Expand only after the tower and guards are operational.
				worker.stop()
				GameState.match_time = 300.0
				_expect(ai._native_outpost_is_protected(tower), "Operational guards secure expansion")
				p.gold = 0
				_expect(not ai._try_native_outpost_development(), "Forward economy respects reserved budget")
				p.gold = 10000
				var development_gold: int = p.gold
				_expect(ai._try_native_outpost_development(), "Protected outpost orders a farm")
				var farm_order: Dictionary = worker.pending_build_order_2d()
				_expect(farm_order.get("id", &"") == &"farm" and p.gold == development_gold, "Farm is charged only at arrival")
				var forward_farm: Node
				if not farm_order.is_empty():
					var farm_at: Vector2 = farm_order.position
					_expect(ai._native_outpost_building_count(forward_at, &"farm") == 1, "Pending farm counts against expansion limit")
					_expect(not ai._try_native_outpost_development(), "No duplicate farm order")
					worker.position = Coords.to_pixels(farm_at)
					worker._build_tick(0.016)
					for building in p.buildings:
						if not building.dead and building.get_building_id() == &"farm" and building.world_position_2d().is_equal_approx(farm_at):
							forward_farm = building
							break
					_expect(forward_farm != null and p.gold == development_gold - int(FactionDB.building(&"farm").cost), "Forward farm built and paid normally")
					if forward_farm != null:
						forward_farm._construction_tick(float(forward_farm.data.build_time))
						worker.stop()
						_expect(ai._native_harvest_site_safe(forward_farm), "Protected farm accepts AI harvest assignment")
						_expect(ai._best_harvest_source_for(worker, [forward_farm]) == forward_farm, "Forward farm participates in normal worker allocation")
						GameState.match_time = 360.0
						_expect(ai._try_native_outpost_development(), "Established farm unlocks forward barracks order")
						var barracks_order: Dictionary = worker.pending_build_order_2d()
						_expect(barracks_order.get("id", &"") == &"barracks", "Military expansion uses existing producer")
						worker.stop()
				# A defended resource cluster can support a real warehouse.
				var logistics_warehouse: Node2D
				# Keep synthetic deposits outside the original tower footprint
				# AND the navigation-grid clearance. Rebuilding must still
				# work with the resource and warehouse present.
				var logistics_at: Vector2 = forward_at + direction * 6.5
				world._spawn_prop({"id": "tree", "pos": [logistics_at.x,0,logistics_at.y], "scale": 1.0})
				var logistics_tree = world.actors.get_child(world.actors.get_child_count() - 1)
				logistics_tree.resource_remaining = 60
				var logistics_vision: Array[Vector3] = ai._native_recon_sources()
				var logistics_deposits: Array[Dictionary] = ai._native_observed_deposits_2d(logistics_vision)
				var logistics_resources: Array[StringName] = [&"wood", &"stone"]
				_expect(ai._native_outpost_supply_value_2d(forward_at,home,logistics_deposits,logistics_resources) >= 60, "Defended outpost recognizes observed remote reserves")
				var logistics_wood_before: int = p.wood
				var logistics_stone_before: int = p.stone
				var logistics_gold_before: int = p.gold
				p.wood = 40
				p.stone = 24
				worker.stop()
				_expect(ai._try_native_logistics_outpost_2d(), "Protected resource cluster orders warehouse")
				var logistics_builder: Node
				for candidate in p.units:
					var logistics_order: Dictionary = candidate.pending_build_order_2d()
					if StringName(logistics_order.get("id", "")) == &"warehouse":
						logistics_builder = candidate
						break
				if is_instance_valid(logistics_builder):
					_expect(not ai._try_native_logistics_outpost_2d(), "Pending warehouse prevents duplicate order")
					var logistics_order_at: Vector2 = logistics_builder.pending_build_order_2d().position
					logistics_builder.position = Coords.to_pixels(logistics_order_at)
					logistics_builder._build_tick(0.016)
					for building in p.buildings:
						if not building.dead and building.building_id == &"warehouse" and building.world_position_2d().is_equal_approx(logistics_order_at):
							logistics_warehouse = building
							break
					_expect(logistics_warehouse != null and p.wood == 20 and p.stone == 14 and p.gold == logistics_gold_before, "Warehouse consumes materials on arrival")
					if is_instance_valid(logistics_warehouse):
						logistics_warehouse._construction_tick(float(logistics_warehouse.data.build_time))
						ai._refresh_native_logistics_access_2d()
						_expect(worker._valid_harvest_dropoff_2d(logistics_warehouse, &"wood"), "Protected warehouse accepts material delivery")
					logistics_builder.stop()
				p.wood = logistics_wood_before
				p.stone = logistics_stone_before
				if is_instance_valid(forward_farm):
					_expect(worker.start_harvest(forward_farm), "Worker begins protected forward harvest")
					worker._harvest_cargo = 7
				ai._refresh_native_outpost_losses()
				_expect(ai._known_outposts.has(forward_at), "Existing outpost recorded for recovery")
				tower.apply_damage(tower.hp * 2)
				ai._refresh_native_outpost_losses()
				ai._refresh_native_logistics_access_2d()
				if is_instance_valid(logistics_warehouse):
					_expect(not worker._valid_harvest_dropoff_2d(logistics_warehouse, &"wood"), "Lost protection closes remote warehouse without destroying stock")
					_expect(worker._valid_harvest_dropoff_2d(keep, &"wood"), "Keep remains valid delivery point")
				_expect(ai._lost_outposts.has(forward_at), "Destroyed tower becomes recovery objective")
				_expect(not ai._native_recovery_objective(available).is_finite(), "Recovery waits for initial cooldown")

				if is_instance_valid(forward_farm):
					_expect(not ai._native_harvest_site_safe(forward_farm), "Lost tower blocks new harvest assignments")
					var evacuation_gold: int = p.gold
					_expect(ai._manage_native_worker_evacuation() >= 1, "Lost protection triggers worker evacuation")
					_expect(ai._native_worker_evacuating(worker) and worker.state == Unit.STATE_MOVE, "Worker receives refuge movement order")
					_expect(worker.move_target.distance_to(home) <= 12.1, "Refuge is near home")
					_expect(worker.harvest_cargo() == 7 and p.gold == evacuation_gold, "Evacuation preserves carried gold without depositing it")
					_expect(forward_farm.active_harvester_count() == 0, "Evacuation releases farm assignment")
					_expect(ai._manage_native_worker_evacuation() == 0, "Evacuation does not spam repeated orders")
					_expect(ai._find_idle_builder() != worker, "Evacuating worker is excluded from building")
					var evacuation_save: Dictionary = save.capture(world)
					_expect(save.validate(evacuation_save).ok, "Evacuation status validates in save")
					worker.position = Coords.to_pixels(worker.move_target)
					worker.stop()
					GameState.match_time += 13.0
					ai._manage_native_worker_evacuation()
					_expect(not ai._native_worker_evacuating(worker), "Safe worker returns to economy after cooldown")

				_expect(ai._native_retreat_anchor(soldier).is_equal_approx(home), "Destroyed tower is not a retreat anchor")
				ai._manage_native_garrisons()
				for guard in guards:
					_expect(not ai._native_is_guard(guard) and not guard.holding_position, "Destroyed post releases guards")
				GameState.match_time = float(ai._lost_outposts[forward_at].retry) + 1.0
				var reclaimers: Array[Node] = []
				for i in range(fighters.size()):
					var fighter = fighters[i]
					fighter.stop()
					fighter.position = Coords.to_pixels(forward_at + Vector2(5, float(i) - 2.0))
					reclaimers.append(fighter)
				_expect(ai._native_recovery_objective(reclaimers).is_equal_approx(forward_at), "Ready formation can retake lost site")
				var recovery_snapshot: Dictionary = save.capture(world)
				_expect(save.validate(recovery_snapshot).ok, "Lost outpost record validates")
				ai._lost_outposts.clear()
				save.restore_ai(ai, recovery_snapshot)
				_expect(ai._lost_outposts.has(forward_at), "Lost site restored from save")
				worker.stop()
				var occupation = world.spawn_unit_2d(&"thornblade", GameState.human_team, forward_at + Vector2(1, 0))
				_expect(ai._native_rebuild_site(worker) == null, "Enemy occupation blocks reconstruction")
				occupation.apply_damage(occupation.hp * 3)
				_expect(ai._native_rebuild_site(worker) == forward_at, "Cleared supported site is eligible for reconstruction")
				# A nearby hostile tower can deny the site without any enemy
				# soldiers present. Reconnaissance and completion still matter.
				var hostile_post = world.spawn_building_2d(&"tower", GameState.human_team, forward_at + Vector2(8, 0), false)
				var post_vision: Array[Vector3] = ai._native_recon_sources()
				_expect(ai._native_recon_sees(hostile_post.world_position_2d(), post_vision), "Recovery force observes nearby hostile tower")
				_expect(not ai._native_site_threatened_2d(forward_at, post_vision, 12.0), "Unfinished tower does not deny territory")
				hostile_post._construction_tick(float(hostile_post.data.build_time))
				_expect(ai._native_site_threatened_2d(forward_at, post_vision, 12.0), "Completed tower denies observed territory in weapon range")
				var no_vision: Array[Vector3] = []
				_expect(not ai._native_site_threatened_2d(forward_at, no_vision, 12.0), "Unobserved tower does not reveal itself to strategic AI")
				_expect(ai._native_rebuild_site(worker) == null, "Hostile tower fire prevents reconstruction")
				hostile_post.apply_damage(hostile_post.hp * 3)
				_expect(not ai._native_site_threatened_2d(forward_at, post_vision, 12.0), "Destroyed tower releases territorial threat")
				_expect(ai._native_rebuild_site(worker) == forward_at, "Army can secure rebuilding site after destroying tower")
				_expect(ai._try_native_outpost(), "AI orders rebuilding of lost tower")
				var rebuilt_order: Dictionary = worker.pending_build_order_2d()
				_expect(rebuilt_order.get("position", Vector2.INF) == forward_at, "Rebuild prioritizes original site")
				if not rebuilt_order.is_empty():
					worker.position = Coords.to_pixels(forward_at)
					worker._build_tick(0.016)
					ai._refresh_native_outpost_losses()
					_expect(not ai._lost_outposts.has(forward_at), "Reconstructed tower clears recovery record")

	p.gold = funds
	# The estimator counts observed defenders, not hidden enemies or civilians.
	var evaluation_at := Vector2(-48, -55)
	var small_force: Array[Node] = [reserve]
	reserve.stop()
	reserve.position = Coords.to_pixels(home + Vector2(0, 6))
	var observed_enemies: Array[Node] = []
	for i in range(6):
		var foe = world.spawn_unit_2d(&"thornblade", GameState.human_team, evaluation_at + Vector2(float(i) - 2.5, 0))
		observed_enemies.append(foe)
	var hostile_tower = world.spawn_building_2d(&"tower", GameState.human_team, evaluation_at + Vector2(0, -5), true)
	var unseen: Dictionary = ai._native_wave_estimate(small_force, evaluation_at)
	_expect(is_zero_approx(float(unseen.hostile)), "Unknown defenders do not contribute to threat estimate")
	reserve.position = Coords.to_pixels(evaluation_at + Vector2(0, 3))
	var seen: Dictionary = ai._native_wave_estimate(small_force, evaluation_at)
	_expect(float(seen.hostile) > float(seen.friendly), "Scouted defenders outweigh solitary attacker")
	_expect(not ai._native_wave_is_viable(small_force, evaluation_at), "Overmatched force is not committed")
	var full_strength: float = ai._native_combat_strength(reserve)
	var saved_hp: int = reserve.hp
	reserve.hp = maxi(1, floori(float(reserve.hp) / 4.0))
	_expect(ai._native_combat_strength(reserve) < full_strength, "Wounds reduce estimated strength")
	reserve.hp = saved_hp
	_expect(ai._native_combat_strength(hostile_tower) > 0.0, "Completed tower contributes defensive strength")
	for foe in observed_enemies:
		foe.apply_damage(foe.hp * 3)
	var tower_only: Dictionary = ai._native_wave_estimate(small_force, evaluation_at)
	_expect(is_equal_approx(float(tower_only.hostile), ai._native_combat_strength(hostile_tower)), "Observed tower is included in actual offensive estimate")
	hostile_tower.apply_damage(hostile_tower.hp * 3)
	_expect(ai._native_wave_is_viable(small_force, evaluation_at), "Force can advance after known defenders are removed")
	_expect(ai._native_combat_strength(worker) == 0.0, "Worker is excluded from combat strength")
	# Widely separated soldiers must assemble before committing to battle.
	var assembly_force: Array[Node] = [reserve, fighters[0]]
	var forward: Vector2 = (human_keep.world_position_2d() - home).normalized()
	for i in range(assembly_force.size()):
		var unit: Node = assembly_force[i]
		unit.stop()
		ai._native_clear_wave(unit)
		unit.position = Coords.to_pixels(home + forward * (8.0 + float(i) * 32.0))
	var destination: Vector2 = human_keep.world_position_2d()
	var rally: Vector2 = ai._native_wave_rally(assembly_force, destination)
	_expect(rally.is_finite(), "Scattered soldiers have a safe assembly point")
	if rally.is_finite():
		_expect(ai._native_begin_wave(assembly_force, destination) == 2, "Scattered wave receives assembly orders")
		_expect(CommandBus.last_command().get("data", {}).get("formation") == "compact", "Safe assembly uses compact layout")
		for unit in assembly_force:
			_expect(unit.state == Unit.STATE_MOVE and unit.has_meta("ai_wave_rally"), "Army assembles before attacking")
		var wave_snapshot: Dictionary = save.capture(world)
		_expect(save.validate(wave_snapshot).ok, "Assembly assignments validate in save")
		for unit in assembly_force:
			unit.position = Coords.to_pixels(unit.move_target)
			unit.stop()
		_expect(ai._manage_native_waves() >= 2, "Assembled group launches offensive")
		_expect(CommandBus.last_command().get("data", {}).get("formation") == String(ai._native_wave_formation(assembly_force)), "Assembled wave deploys with surviving roster formation")
		for unit in assembly_force:
			_expect(unit.state == Unit.STATE_ATTACK_MOVE and not unit.has_meta("ai_wave_rally"), "Assembled soldiers advance together")
		var battle_at: Vector2 = ai._native_wave_center(assembly_force)
		var overwhelming: Array[Node] = []
		for i in range(16):
			var foe = world.spawn_unit_2d(&"thornblade", GameState.human_team, battle_at + Vector2(float(i % 4) - 2.0, floorf(float(i) / 4.0) + 3.0))
			overwhelming.append(foe)
		_expect(ai._manage_native_waves() >= 2, "Overmatched offensive withdraws collectively")
		for unit in assembly_force:
			_expect(ai._native_is_withdrawing(unit) and not unit.has_meta("ai_wave_objective"), "Retreat clears offensive assignment")
		for foe in overwhelming:
			foe.apply_damage(foe.hp * 3)
	# A completed movement order must not detach the vanguard while
	# the rest of its offensive is still marching.
	var cohesion_at := evaluation_at + Vector2(0, 7)
	var vanguard = world.spawn_unit_2d(&"pit_reaver", team, cohesion_at + Vector2(-4, 0))
	var trailing = world.spawn_unit_2d(&"pit_reaver", team, cohesion_at + Vector2(-6, 0))
	var cohesion_force: Array[Node] = [vanguard, trailing]
	_expect(ai._native_begin_wave(cohesion_force, cohesion_at) == 2, "Cohesion fixture launches a real offensive")
	vanguard.position = Coords.to_pixels(vanguard._attack_move_goal)
	vanguard.stop()
	_expect(ai._native_wave_member(vanguard), "Early arrival remains assigned to offensive")
	ai._manage_native_waves()
	_expect(vanguard.has_meta("ai_wave_objective") and trailing.state == Unit.STATE_ATTACK_MOVE, "Early arrival waits for the remaining march")
	var cohesion_save: Dictionary = save.capture(world)
	_expect(save.validate(cohesion_save).ok, "Early arrival assignment remains save-compatible")
	var reinforcement_at: Vector2 = cohesion_at + Vector2(28, 0)
	var relief_a = world.spawn_unit_2d(&"pit_reaver", team, reinforcement_at)
	var relief_b = world.spawn_unit_2d(&"pit_reaver", team, reinforcement_at + Vector2(0, 2))
	var relief_force: Array[Node] = [relief_a, relief_b]
	_expect(ai._native_begin_wave(relief_force, cohesion_at) == 2, "A later reinforcement receives its own offensive order")
	_expect(vanguard.get_meta("ai_wave_cohort") == trailing.get_meta("ai_wave_cohort") and relief_a.get_meta("ai_wave_cohort") == relief_b.get_meta("ai_wave_cohort") and vanguard.get_meta("ai_wave_cohort") != relief_a.get_meta("ai_wave_cohort"), "Same objective does not merge independent waves")
	world.invalidate_unit_spatial_index()
	var local: Array[Node] = ai._native_wave_local_force(cohesion_force, cohesion_at, cohesion_at)
	_expect(not local.has(relief_a) and not local.has(relief_b), "Distant reinforcement cannot inflate local military strength")
	relief_a.position = Coords.to_pixels(cohesion_at + Vector2(2, 0))
	relief_b.position = Coords.to_pixels(cohesion_at + Vector2(3, 0))
	world.invalidate_unit_spatial_index()
	local = ai._native_wave_local_force(cohesion_force, cohesion_at, cohesion_at)
	_expect(local.has(relief_a) and local.has(relief_b) and local.count(vanguard) == 1, "Nearby deployed reinforcements contribute once")
	var reinforcement_save: Dictionary = save.capture(world)
	_expect(save.validate(reinforcement_save).ok, "Independent offensive cohorts validate in save")
	var legacy_cohorts: Dictionary = reinforcement_save.duplicate(true)
	var invalid_cohorts: Dictionary = reinforcement_save.duplicate(true)
	for row in legacy_cohorts.units:
		row.meta.erase("ai_wave_cohort")
		row.meta.erase("ai_wave_formation_size")
	for row in invalid_cohorts.units:
		if row.meta.has("ai_wave_cohort"):
			row.meta["ai_wave_cohort"] = 0
			break
	_expect(save.validate(legacy_cohorts).ok, "Older snapshots without cohort remain compatible")
	_expect(not save.validate(invalid_cohorts).ok, "Invalid offensive cohort is rejected")
	relief_a.position = Coords.to_pixels(reinforcement_at)
	relief_b.position = Coords.to_pixels(reinforcement_at + Vector2(0, 2))
	world.invalidate_unit_spatial_index()
	trailing.position = Coords.to_pixels(trailing._attack_move_goal)
	trailing.stop()
	ai._manage_native_waves()
	_expect(not vanguard.has_meta("ai_wave_objective") and not trailing.has_meta("ai_wave_objective"), "Completed offensive releases its own members together")
	_expect(relief_a.has_meta("ai_wave_objective") and relief_b.has_meta("ai_wave_objective") and relief_a.state == Unit.STATE_ATTACK_MOVE, "Independent reinforcements preserve their orders")
	for actor in cohesion_force + relief_force:
		actor.apply_damage(actor.hp * 3)
	# A second cohort may approach the same objective from a lateral
	# staging position, but cannot launch before reaching its own slots.
	var flank_at := Vector2(18, -45)
	var flank_farm = world.spawn_building_2d(&"farm", GameState.human_team, flank_at, true)
	var frontal_force: Array[Node] = []
	var flanking_force: Array[Node] = []
	for i in range(3):
		frontal_force.append(world.spawn_unit_2d(&"pit_reaver", team, flank_at + Vector2(float(i) - 1.0, 7)))
		flanking_force.append(world.spawn_unit_2d(&"pit_reaver", team, flank_at + Vector2(16, 5 + float(i) * 2.0)))
	_expect(not ai._native_flank_rally(flanking_force, flank_at).is_finite(), "First wave cannot flank its own objective")
	_expect(ai._native_begin_wave(frontal_force, flank_at) == 3, "First front launches normally")
	var flank: Vector2 = ai._native_flank_rally(flanking_force, flank_at)
	_expect(flank.is_finite() and absf(flank.x - flank_at.x) >= 12.0 and absf(flank.y - flank_at.y) <= 2.0, "Second wave finds an observed accessible lateral approach")
	if flank.is_finite():
		_expect(ai._native_begin_wave(flanking_force, flank_at, true) == 3, "Flank uses a real formation movement command")
		for actor in flanking_force:
			_expect(actor.state == Unit.STATE_MOVE and actor.get_meta("ai_wave_flank", false) and actor.get_meta("ai_wave_objective") == flank_at, "Lateral march preserves final objective")
		var flank_save: Dictionary = save.capture(world)
		_expect(save.validate(flank_save).ok, "Pending flank validates in save")
		ai._manage_native_waves()
		_expect(flanking_force[0].has_meta("ai_wave_flank") and flanking_force[0].state == Unit.STATE_MOVE, "Flank does not launch early while moving")
		for actor in flanking_force:
			actor.position = Coords.to_pixels(actor.move_target)
			actor.stop()
		world.invalidate_unit_spatial_index()
		ai._manage_native_waves()
		for actor in flanking_force:
			_expect(actor.state == Unit.STATE_ATTACK_MOVE and not actor.has_meta("ai_wave_flank") and actor.get_meta("ai_wave_objective") == flank_at, "Arrived flank launches toward shared objective")
		for actor in frontal_force:
			_expect(actor.has_meta("ai_wave_objective") and actor.state == Unit.STATE_ATTACK_MOVE, "Frontal cohort keeps its independent order")
	for actor in frontal_force + flanking_force:
		actor.apply_damage(actor.hp * 3)
	flank_farm.apply_damage(flank_farm.hp * 3)
	# Reorganize survivors only after significant casualties and outside
	# combat. Reuse the actual formation planner and command bus.
	var reform_at := Vector2(15, -48)
	var reform_goal := Vector2(15, -20)
	var reform_force: Array[Node] = []
	for i in range(6):
		var unit_id: StringName = &"pit_reaver" if i < 4 else &"bone_slinger"
		reform_force.append(world.spawn_unit_2d(unit_id, team, reform_at + Vector2(float(i) * 2.0 - 5.0, 0)))
	_expect(ai._native_begin_wave(reform_force, reform_goal) == 6, "Mixed wave launches before casualties")
	_expect(ai._native_wave_formation(reform_force) == &"compact", "Original mixed formation favors melee")
	var reform_cohort: int = int(reform_force[0].get_meta("ai_wave_cohort", 0))
	_expect(ai._native_reform_wave(reform_force, reform_goal, reform_at, 0.0) == 0, "Intact formation does not reorder")
	reform_force[0].apply_damage(reform_force[0].hp * 3)
	var one_loss: Array[Node] = [reform_force[1], reform_force[2], reform_force[3], reform_force[4], reform_force[5]]
	_expect(ai._native_reform_wave(one_loss, reform_goal, ai._native_wave_center(one_loss), 0.0) == 0, "Single casualty does not reset orders")
	reform_force[1].apply_damage(reform_force[1].hp * 3)
	var survivors: Array[Node] = [reform_force[2], reform_force[3], reform_force[4], reform_force[5]]
	_expect(ai._native_wave_formation(survivors) == &"line", "Surviving ranged proportion changes formation doctrine")
	var survivor_center: Vector2 = ai._native_wave_center(survivors)
	_expect(ai._native_reform_wave(survivors, reform_goal, survivor_center, 1.0) == 0, "Observed nearby opposition prevents reformation")
	survivors[0].state = Unit.STATE_ATTACK
	_expect(ai._native_reform_wave(survivors, reform_goal, survivor_center, 0.0) == 0, "Active attacker prevents formation reset")
	survivors[0].state = Unit.STATE_ATTACK_MOVE
	var expected_slots: Array[Vector2] = CommandBus.native_formation_destinations(survivors, reform_goal, &"line")
	_expect(ai._native_reform_wave(survivors, reform_goal, survivor_center, 0.0) == 4, "Safe survivors receive collective reformation order")
	for i in range(survivors.size()):
		var actor: Node = survivors[i]
		_expect(actor._attack_move_goal == expected_slots[i] and int(actor.get_meta("ai_wave_cohort", 0)) == reform_cohort and actor.get_meta("ai_wave_objective") == reform_goal, "Reformed slots preserve objective and cohort")
		_expect(int(actor.get_meta("ai_wave_formation_size", 0)) == 4, "Formation baseline tracks surviving soldiers")
	_expect(ai._native_reform_wave(survivors, reform_goal, survivor_center, 0.0) == 0, "No repeated reformation without additional casualties")
	var reform_save: Dictionary = save.capture(world)
	_expect(save.validate(reform_save).ok, "Reformed military group remains save-compatible")
	for row in reform_save.units:
		if row.meta.has("ai_wave_formation_size"):
			row.meta["ai_wave_formation_size"] = -1
			break
	_expect(not save.validate(reform_save).ok, "Invalid saved formation size is rejected")
	for actor in survivors:
		actor.apply_damage(actor.hp * 3)
	# A collapsed infantry screen exposes nearby foot archers, without
	# penalizing mounted skirmishers or ordering a general retreat.
	var screen_at := Vector2(25, -12)
	var screen_goal := Vector2(25, 12)
	var screened_archer = world.spawn_unit_2d(&"bone_slinger", team, screen_at)
	var screen_soldier = world.spawn_unit_2d(&"pit_reaver", team, screen_at + Vector2(1, 0))
	var mobile_archer = world.spawn_unit_2d(&"horse_archer", team, screen_at + Vector2(-1, 0))
	var screen_wave: Array[Node] = [screened_archer, screen_soldier, mobile_archer]
	_expect(ai._native_begin_wave(screen_wave, screen_goal) == 3, "Mixed offensive deploys with an infantry screen")
	var screen_foe = world.spawn_unit_2d(&"thornblade", GameState.human_team, screen_at + Vector2(2, 0))
	var screen_foe_b = world.spawn_unit_2d(&"thornblade", GameState.human_team, screen_at + Vector2(2, 0.5))
	var screen_foe_c = world.spawn_unit_2d(&"thornblade", GameState.human_team, screen_at + Vector2(2, -0.5))
	var screen_foe_d = world.spawn_unit_2d(&"thornblade", GameState.human_team, screen_at + Vector2(2, 1))
	world.invalidate_unit_spatial_index()
	var screen_vision: Array[Vector3] = ai._native_recon_sources()
	_expect(ai._native_foot_ranged(screened_archer) and not ai._native_foot_ranged(mobile_archer), "Mounted fire and stationary archers retain distinct tactics")
	_expect(not ai._native_ranged_exposed(screened_archer, screen_vision), "Living infantry between archer and threats provides protection")
	screen_soldier.apply_damage(screen_soldier.hp * 3)
	world.invalidate_unit_spatial_index()
	_expect(ai._native_ranged_exposed(screened_archer, screen_vision), "Close melee pressure exposes archer after screen is lost")
	var no_screen_vision: Array[Vector3] = []
	_expect(not ai._native_ranged_exposed(screened_archer, no_screen_vision), "Unobserved foes cannot trigger tactical retreat")
	var exposed_wave: Array[Node] = [screened_archer, mobile_archer]
	var archer_hp: int = screened_archer.hp
	_expect(ai._native_withdraw_exposed_ranged(exposed_wave) == 1, "Only exposed foot archer receives withdrawal")
	_expect(ai._native_is_withdrawing(screened_archer) and not screened_archer.has_meta("ai_wave_objective") and screened_archer.state == Unit.STATE_MOVE and screened_archer.hp == archer_hp, "Archer uses ordinary retreat movement without healing")
	_expect(mobile_archer.has_meta("ai_wave_objective") and mobile_archer.state == Unit.STATE_ATTACK_MOVE, "Mounted skirmisher keeps offensive order")
	_expect(ai._native_withdraw_exposed_ranged(exposed_wave) == 0, "Retreat does not repeat for extracted archer")
	for actor in [screened_archer, mobile_archer, screen_foe, screen_foe_b, screen_foe_c, screen_foe_d]:
		actor.apply_damage(actor.hp * 3)
	# Recovery waves retain military support after arriving, but only
	# for a bounded period or until the tower is rebuilt.
	var occupation_at := evaluation_at + Vector2(0, 10)
	var occupation_force: Array[Node] = []
	for i in range(3):
		var occupier = world.spawn_unit_2d(&"pit_reaver", team, occupation_at + Vector2(-5, float(i) * 2.0))
		occupation_force.append(occupier)
	ai._lost_outposts[occupation_at] = {"lost": GameState.match_time - 25.0, "retry": GameState.match_time - 1.0}
	_expect(ai._native_begin_wave(occupation_force, occupation_at) == 3, "Recovery wave launches")
	for unit in occupation_force:
		unit.position = Coords.to_pixels(unit._attack_move_goal)
		unit.stop()
	ai._manage_native_waves()
	for unit in occupation_force:
		_expect(ai._native_wave_member(unit) and unit.has_meta("ai_wave_occupation_until"), "Recovered territory retains arriving military support")
	var occupation_snapshot: Dictionary = save.capture(world)
	_expect(save.validate(occupation_snapshot).ok, "Occupation deadline validates in snapshot")
	var initial_deadline: float = float(occupation_force[0].get_meta("ai_wave_occupation_until", -1.0))
	ai._manage_native_waves()
	_expect(float(occupation_force[0].get_meta("ai_wave_occupation_until", -2.0)) == initial_deadline, "Occupation deadline cannot be extended indefinitely")
	var competing: Array[Node] = [fighters[1], fighters[2], fighters[3]]
	_expect(ai._native_recovery_objective(competing) != occupation_at, "Occupied territory does not attract duplicate recovery wave")
	ai._lost_outposts.erase(occupation_at)
	ai._manage_native_waves()
	for unit in occupation_force:
		_expect(not unit.has_meta("ai_wave_objective") and not unit.has_meta("ai_wave_occupation_until"), "Rebuilt post releases occupation force")
	ai._lost_outposts[occupation_at] = {"lost": GameState.match_time - 25.0, "retry": GameState.match_time - 1.0}
	for unit in occupation_force:
		unit.set_meta("ai_wave_objective", occupation_at)
		unit.set_meta("ai_wave_occupation_until", GameState.match_time - 1.0)
	ai._manage_native_waves()
	for unit in occupation_force:
		_expect(not unit.has_meta("ai_wave_objective"), "Expired occupation releases force if rebuilding is impossible")
		unit.apply_damage(unit.hp * 3)
	ai._lost_outposts.erase(occupation_at)
	# Stress the sight index with a larger synthetic army and check exact
	# equivalence to the original exhaustive circle query.
	var vision_sources: Array[Vector3] = []
	for i in range(240):
		vision_sources.append(Vector3(float(i % 20) * 6.5 - 65.0, floorf(float(i) / 20.0) * 9.0 - 55.0, 3.0 + float(i % 9)))
	var vision_index: Dictionary = ai._native_recon_index(vision_sources)
	var mismatch: int = 0
	var candidate_checks: int = 0
	var queries: int = 0
	for y in range(-80, 81, 3):
		for x in range(-80, 81, 3):
			var point := Vector2(x, y)
			var expected: bool = ai._native_recon_sees(point, vision_sources)
			if ai._native_index_sees(point, vision_index) != expected:
				mismatch += 1
			candidate_checks += vision_index.get(ai._native_recon_query_cell(point), []).size()
			queries += 1
	_expect(mismatch == 0, "Spatial reconnaissance index preserves exact circle visibility")
	_expect(candidate_checks < queries * vision_sources.size() / 4.0, "Spatial index reduces candidate checks by at least 75 percent")
	print("[AI RECON] sources=%d queries=%d candidates=%d exhaustive_upper_bound=%d" % [vision_sources.size(), queries, candidate_checks, queries * vision_sources.size()])
	ai._begin_native_decision()
	var cached_sources: Array[Vector3] = ai._native_recon_sources()
	_expect(is_same(cached_sources, ai._native_recon_sources()), "One source snapshot per strategic decision")
	var observed_point: Vector2 = reserve.world_position_2d()
	_expect(ai._native_recon_sees(observed_point, cached_sources), "Cached vision includes observer")
	_expect(ai._decision_visibility.has(observed_point), "Repeated exact queries memoized")
	ai._end_native_decision()
	_expect(ai._decision_visibility.is_empty() and ai._decision_vision_index.is_empty(), "Decision cache released between strategic cycles")
	_expect(not is_same(cached_sources, ai._native_recon_sources()), "Later queries collect new observations")
	# The realm economy uses AI sight, finite material cargo and ordinary
	# production rules. Test fixtures do not alter difficulty handicaps.
	var realm_worker = world.spawn_unit_2d(&"drudge", team, keep.world_position_2d() + Vector2(5,0))
	var realm_tree_at: Vector2 = realm_worker.world_position_2d() + Vector2(1,0)
	world._spawn_prop({"id": "tree", "pos": [realm_tree_at.x,0,realm_tree_at.y], "scale": 1.0})
	var realm_tree = world.actors.get_child(world.actors.get_child_count() - 1)
	realm_tree.resource_remaining = 5
	var realm_vision: Array[Vector3] = ai._native_recon_sources()
	var realm_source: Node2D = ai._native_material_source_2d(realm_worker, &"wood", realm_vision)
	_expect(realm_source != null and realm_source.resource_kind_2d() == &"wood", "AI finds finite material using its own vision")
	var realm_empty_vision: Array[Vector3] = []
	_expect(ai._native_material_source_2d(realm_worker, &"wood", realm_empty_vision) == null, "No material collection through unobserved fog")
	if realm_source != null:
		var realm_wood_before: int = p.wood
		var realm_gold_before: int = p.gold
		realm_worker.global_position = realm_source.global_position
		var realm_order: Dictionary = CommandBus.submit_native_2d(&"harvest", team, [realm_worker], realm_source)
		_expect(int(realm_order.get("applied",0)) == 1, "AI natural source accepts real harvest command")
		realm_worker._harvest_tick(10.0)
		var realm_cargo: int = realm_worker.harvest_cargo()
		_expect(realm_cargo > 0 and p.wood == realm_wood_before, "Wood remains carried until delivery")
		realm_worker.stop()
		realm_worker.global_position = keep.global_position + Coords.to_pixels(Vector2(3,0))
		_expect(realm_worker.start_cargo_delivery_2d(), "AI can resume pending cargo delivery")
		realm_worker._harvest_tick(0.1)
		_expect(p.wood == realm_wood_before + realm_cargo and p.gold == realm_gold_before, "AI deposits actual wood without free gold")
	var realm_pop_before: int = p.population_capacity_2d()
	var realm_home = world.spawn_building_2d(&"house", team, keep.world_position_2d()+Vector2(0,8), true)
	_expect(p.population_capacity_2d() == realm_pop_before + 8, "AI homes increase capacity")
	_expect(not p.has_population_space_2d(p.population_capacity_2d()+1), "AI respects population reservations")
	realm_home.apply_damage(realm_home.hp)
	_expect(p.population_capacity_2d() == realm_pop_before, "AI loses slots when house destroyed")
	_expect(ai._native_realm_next_build_2d(p) == &"cattle_pen", "AI begins with meat production chain")
	var realm_demand: int = p.food_demand_2d()
	p.bread = realm_demand
	p.prepared_meat = 0
	p.grain = 0
	p.meat = 0
	p.food_cycle_elapsed_2d = 0.0
	p.food_shortage_cycles_2d = 0
	p.tick_population_food_2d(30.0)
	_expect(realm_demand > 0 and p.bread == 0 and p.food_supplied_2d and is_equal_approx(p.food_work_multiplier_2d(), 1.0), "AI consumes troop rations under the same rules")
	p.tick_population_food_2d(30.0)
	_expect(not p.food_supplied_2d and p.food_shortage_cycles_2d == 1, "AI has the same starvation grace")
	# Industrial development follows the civilian food chain, pays real
	# ingredients and never equips a soldier or consumes a second tool.
	realm_worker.stop()
	var industry_origin: Vector2 = keep.world_position_2d()
	for food_id in [&"cattle_pen", &"butcher", &"wheat_field", &"windmill", &"bakery", &"warehouse", &"granary"]:
		world.spawn_building_2d(food_id, team, industry_origin + Vector2(8, 0).rotated(float(p.buildings.size()) * 0.7), true)
	GameState.match_time = maxf(GameState.match_time, 240.0)
	p.wood = 40
	p.stone = 24
	_expect(ai._native_realm_next_build_2d(p) == &"sawmill", "AI industrial plan starts with sawmill after food")
	var industry_mill = world.spawn_building_2d(&"sawmill", team, industry_origin + Vector2(8,5), true)
	_expect(ai._native_realm_next_build_2d(p) == &"iron_mine", "AI plans iron mine")
	var industry_mine = world.spawn_building_2d(&"iron_mine", team, industry_origin + Vector2(12,5), true)
	_expect(ai._native_realm_next_build_2d(p) == &"iron_smelter", "AI plans smelting after mining")
	var industry_smelter = world.spawn_building_2d(&"iron_smelter", team, industry_origin + Vector2(16,5), true)
	_expect(ai._native_realm_next_build_2d(p) == &"forge", "AI plans forge after smelting")
	var industry_forge = world.spawn_building_2d(&"forge", team, industry_origin + Vector2(20,5), true)
	p.planks = 0
	p.iron_ore = 0
	p.iron = 0
	p.tools = 0
	var industry_reserved: Dictionary = {"wood": 20, "stone": 0}
	p.wood = 35
	_expect(not ai._native_workshop_wanted_2d(industry_mill,p,industry_reserved), "Sawmill preserves pending timber and housing reserve")
	p.wood = 40
	_expect(ai._native_workshop_wanted_2d(industry_mill,p,industry_reserved), "Surplus timber can be processed")
	_expect(not ai._native_workshop_wanted_2d(industry_forge,p,industry_reserved), "Unfunded forge is not staffed")
	var industry_gold: int = p.gold
	_expect(realm_worker.start_harvest(industry_mill), "Worker accepts sawmill job")
	realm_worker.global_position = industry_mill.global_position + Coords.to_pixels(Vector2(1,0))
	industry_mill.tick_realm_production_2d(10.0)
	_expect(p.planks == 3 and p.wood == 36, "AI sawmill consumes actual timber")
	realm_worker.stop()
	_expect(realm_worker.start_harvest(industry_mine), "Worker accepts mine job")
	realm_worker.global_position = industry_mine.global_position + Coords.to_pixels(Vector2(1,0))
	industry_mine.tick_realm_production_2d(16.0)
	_expect(p.iron_ore == 3, "AI extracts ore in existing mine")
	realm_worker.stop()
	_expect(realm_worker.start_harvest(industry_smelter), "Worker accepts smelting job")
	realm_worker.global_position = industry_smelter.global_position + Coords.to_pixels(Vector2(1,0))
	industry_smelter.tick_realm_production_2d(15.0)
	_expect(p.iron_ore == 0 and p.iron == 2, "AI smelter consumes ore")
	realm_worker.stop()
	_expect(realm_worker.start_harvest(industry_forge), "Worker accepts forge job")
	realm_worker.global_position = industry_forge.global_position + Coords.to_pixels(Vector2(1,0))
	industry_forge.tick_realm_production_2d(14.0)
	_expect(p.iron == 0 and p.planks == 2 and p.tools == 2 and p.gold == industry_gold, "AI forge consumes iron and planks without free stock")
	_expect(ai._equip_native_material_workers_2d() == 0 and p.tools == 2, "Tools are reserved for natural collectors")
	realm_worker.stop()
	var industry_tree_at: Vector2 = industry_origin + Vector2(5,-4)
	world._spawn_prop({"id": "tree", "pos": [industry_tree_at.x,0,industry_tree_at.y], "scale": 1.0})
	var industry_tree = world.actors.get_child(world.actors.get_child_count() - 1)
	realm_worker.global_position = industry_tree.global_position
	_expect(realm_worker.start_harvest(industry_tree), "Worker returns to natural collection")
	_expect(ai._equip_native_material_workers_2d() == 1 and p.tools == 1 and realm_worker.tool_equipped_2d, "AI equips real tool on natural collector")
	_expect(ai._equip_native_material_workers_2d() == 0 and p.tools == 1, "Equipped worker does not spend another tool")
	p.planks = 12
	_expect(not ai._native_workshop_wanted_2d(industry_mill,p,industry_reserved), "Sawmill stops at stock target")
	# The actual sawmill debit, not merely the strategic dispatcher,
	# must respect a reserve even when a large delta crosses several batches.
	realm_worker.stop()
	p.planks = 0
	var batch_reserved: Dictionary = p.pending_build_materials_2d()
	var batch_floor: int = int(batch_reserved.wood) + Player.AI_HOUSING_WOOD_RESERVE_2D
	p.wood = batch_floor + 4
	_expect(p.native_ai_economy_2d and realm_worker.start_harvest(industry_mill), "Native AI reserve policy applies to assigned sawmill")
	realm_worker.global_position = industry_mill.global_position + Coords.to_pixels(Vector2(1,0))
	industry_mill.agriculture_progress = 0.0
	industry_mill.tick_realm_production_2d(100.0)
	_expect(p.wood == batch_floor and p.planks == 3 and not industry_mill.agriculture_active, "Multiple production cycles cannot spend reserved construction timber")
	# Repair prioritizes the keep, uses a spare worker and keeps industry
	# and loaded collectors assigned. No more than one order for a site.
	for actor in p.units:
		if is_instance_valid(actor) and not actor.dead and actor.can_build() and actor != realm_worker:
			actor.hold_position_2d()
	var repair_spare = world.spawn_unit_2d(&"drudge", team, home + Vector2(3,0))
	var repair_carrier = world.spawn_unit_2d(&"drudge", team, home + Vector2(4,0))
	repair_carrier._harvest_cargo = 5
	repair_carrier._harvest_resource = &"wood"
	keep.hp = keep.max_hp - 100
	_expect(ai._dispatch_native_repairs_2d() == 1 and repair_spare.state == Unit.STATE_REPAIR and repair_spare._repair_target == keep, "Spare worker repairs damaged keep")
	_expect(realm_worker.state == Unit.STATE_HARVEST and realm_worker._harvest_target == industry_mill and repair_carrier.harvest_cargo() == 5 and repair_carrier.state == Unit.STATE_IDLE, "Repair dispatch preserves industry and cargo")
	_expect(ai._dispatch_native_repairs_2d() == 0, "Repair assignment is not repeated")
	keep.heal(100)
	repair_spare.stop()
	repair_carrier.stop()
	# Scarcity assessment and territory scoring use observed finite reserves,
	# not stock grants or hypothetical deposits hidden by fog.
	var pressure_deposits: Array[Dictionary] = [
		{"at": home + Vector2(1,0), "resource": &"wood", "remaining": 8},
		{"at": home + Vector2(2,0), "resource": &"stone", "remaining": 100},
		{"at": home + Vector2(40,0), "resource": &"wood", "remaining": 90},
	]
	p.wood = 2
	p.stone = 2
	var pressure: Array[StringName] = ai._native_supply_pressure_2d(p,home,pressure_deposits)
	_expect(pressure == [&"wood"], "Local scarcity distinguishes wood from available stone")
	_expect(ai._native_outpost_supply_value_2d(home+Vector2(40,0),home,pressure_deposits,pressure) == 90, "Resource-rich remote site gains expansion priority")
	_expect(ai._native_outpost_supply_value_2d(home+Vector2(-40,0),home,pressure_deposits,pressure) == 0, "Empty territory does not gain resource priority")
	# Hero casting uses actual ability geometry and military targets.
	var hero_at := Vector2(58, -55)
	var warlord = world.spawn_unit_2d(&"kazran", team, hero_at)
	var lone_worker = world.spawn_unit_2d(&"mason", GameState.human_team, hero_at + Vector2(1, 0))
	var isolated_foe = world.spawn_unit_2d(&"footguard", GameState.human_team, hero_at + Vector2(-5, 0))
	var enemy_cluster: Array[Node] = []
	for i in range(3):
		enemy_cluster.append(world.spawn_unit_2d(&"footguard", GameState.human_team, hero_at + Vector2(6, float(i) - 1.0)))
	var hero_allies: Array[Node] = [warlord]
	var hero_foes: Array[Node] = [lone_worker]
	var fire: Dictionary = FactionDB.power(&"hellfire")
	var bloodlust: Dictionary = FactionDB.power(&"bloodlust")
	_expect(not ai._native_hero_power_position(warlord, fire, hero_allies, hero_foes).is_finite(), "Hero saves offensive power against lone civilian")
	hero_foes.append(isolated_foe)
	hero_foes.append_array(enemy_cluster)
	var fire_point: Vector2 = ai._native_hero_power_position(warlord, fire, hero_allies, hero_foes)
	_expect(fire_point.is_finite() and fire_point.distance_to(enemy_cluster[1].world_position_2d()) <= 1.1, "Area spell prioritizes clustered soldiers over isolated enemy")
	_expect(not ai._native_hero_power_position(warlord, bloodlust, hero_allies, hero_foes).is_finite(), "Lone hero saves troop buff")
	var hero_escort = world.spawn_unit_2d(&"pit_reaver", team, hero_at + Vector2(0, 2))
	hero_allies.append(hero_escort)
	_expect(ai._native_hero_power_position(warlord, bloodlust, hero_allies, hero_foes) == hero_at, "Hero buffs nearby army in combat")
	var captain = world.spawn_unit_2d(&"captain_lieutenant", team, hero_at + Vector2(0, -3))
	var heal_spec: Dictionary = FactionDB.power(&"heal_aura")
	var heal_allies: Array[Node] = [captain]
	_expect(not ai._native_hero_power_position(captain, heal_spec, heal_allies, hero_foes).is_finite(), "Healthy hero saves healing ability")
	captain.hp = captain.max_hp - 80
	_expect(ai._native_hero_power_position(captain, heal_spec, heal_allies, hero_foes) == captain.world_position_2d(), "Actual missing health justifies healing")
	# Exercise the real command and existing cooldown/damage implementation.
	var cast_hp: int = isolated_foe.hp
	_expect(int(CommandBus.submit_native_2d(&"hero_power", team, [], warlord, fire_point, {"power_id": "hellfire"}).get("applied", 0)) == 1, "Tactical spell target works through command bus")
	for actor in enemy_cluster:
		_expect(actor.dead, "Cluster receives original Hellfire damage")
	_expect(isolated_foe.hp == cast_hp and not warlord.can_use_power(&"hellfire"), "Distant opponent unaffected and normal cooldown enforced")
	# Heroes assist a siege against active enemy towers using only
	# abilities whose actual implementation can damage buildings.
	var siege_hero_at := Vector2(48, 48)
	var siege_hero = world.spawn_unit_2d(&"kazran", team, siege_hero_at)
	var siege_tower = world.spawn_building_2d(&"tower", GameState.human_team, siege_hero_at + Vector2(6, 0), false)
	var siege_allies: Array[Node] = [siege_hero]
	var siege_enemies: Array[Node] = [siege_tower]
	_expect(not ai._native_hero_power_position(siege_hero, fire, siege_allies, siege_enemies).is_finite(), "Unfinished tower does not waste offensive power")
	siege_tower._construction_tick(float(siege_tower.data.build_time))
	_expect(ai._native_hero_power_position(siege_hero, fire, siege_allies, siege_enemies) == siege_tower.world_position_2d(), "Active tower is a valid siege spell target")
	for power_id in [&"grove_mend", &"pen_whistle", &"tyra_frost_mark", &"brass_patent_strike", &"unspeaker_ash_voice"]:
		_expect(not ai._native_hero_power_position(siege_hero, FactionDB.power(power_id), siege_allies, siege_enemies).is_finite(), "Unit-only power is not wasted against tower: " + String(power_id))
	_expect(ai._native_hero_power_position(siege_hero, FactionDB.power(&"smite"), siege_allies, siege_enemies).is_finite(), "Single-target strike can damage tower")
	var siege_hp: int = siege_tower.hp
	_expect(int(CommandBus.submit_native_2d(&"hero_power", team, [], siege_hero, siege_tower.world_position_2d(), {"power_id": "hellfire"}).get("applied", 0)) == 1, "Siege spell uses normal command bus")
	_expect(siege_tower.hp == siege_hp - siege_hero._power_magnitude(fire), "Hero deals original spell damage to tower")
	siege_tower.apply_damage(siege_tower.hp)
	_expect(not ai._native_hero_power_position(siege_hero, fire, siege_allies, siege_enemies).is_finite(), "Destroyed tower no longer attracts hero spell")
	_expect(_count_3d(world) == 0, "No 3D nodes created")
	if failures == 0:
		print("[PASS] native 2D strategic AI probe")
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
