extends Node
## AIController
##
## A scripted opponent. Each tick it tries the next step of a build order;
## once core production is up it cycles training and sends periodic waves.
## Shared strategic controller for legacy and native 2D matches.

@export var team: int = 2
@export var difficulty: float = 1.0  # multiplies gold-tickrate handicap
@export_enum("Easy", "Normal", "Hard") var difficulty_level: String = "Normal"
@export var keep_path: NodePath
@export var native_2d: bool = false
@export var native_match_seed: int = 0

var _keep: Node = null
var _think_timer: float = 0.0
var _wave_timer: float = 0.0
var _income_handicap_timer: float = 0.0
const REALM_ECONOMY_START_2D := 90.0
const REALM_MATERIAL_TARGETS_2D := {&"wood": 36, &"stone": 24}
const REALM_INDUSTRY_START_2D := 180.0
const REALM_INDUSTRY_IDS_2D := [&"sawmill", &"iron_mine", &"iron_smelter", &"forge"]
const REALM_DEVELOPMENT_IDS_2D := [&"house", &"cattle_pen", &"butcher", &"wheat_field", &"windmill", &"bakery", &"warehouse", &"granary", &"sawmill", &"iron_mine", &"iron_smelter", &"forge", &"quarry"]
const REALM_INDUSTRY_STOCK_2D := {&"sawmill": 12, &"iron_mine": 12, &"iron_smelter": 10, &"forge": 4}
const REALM_HOUSE_WOOD_RESERVE_2D := Player.AI_HOUSING_WOOD_RESERVE_2D
const REALM_LOGISTICS_START_2D := 300.0
const REALM_RESOURCE_EXPANSION_START_2D := 360.0
const REALM_OUTPOST_MIN_STOCK_2D := 40
const REALM_OUTPOST_RESOURCE_RADIUS_2D := 14.0
const RealmBuilding2D := preload("res://scripts/native2d/building_2d.gd")
var _recon_sectors: Dictionary = {}
var _recon_objectives: Dictionary = {}
var _known_outposts: Array[Vector2] = []
var _lost_outposts: Dictionary = {}
const OUTPOST_RECAPTURE_DELAY: float = 20.0
const OUTPOST_RECOVERY_MEMORY: float = 240.0
var _next_scout_time: float = 90.0
const RECON_CELL: float = 12.0
const RECON_MEMORY_SECONDS: float = 120.0
const RECON_QUERY_CELL: float = 16.0
var _decision_active: bool = false
var _decision_sources: Array[Vector3] = []
var _decision_vision_index: Dictionary = {}
var _decision_sources_ready: bool = false
var _decision_visibility: Dictionary = {}


const BASE_GOLD_HANDICAP_PER_SEC := 5.0
const DIFFICULTY_EASY := &"easy"
const DIFFICULTY_NORMAL := &"normal"
const DIFFICULTY_HARD := &"hard"

const DIFFICULTY_PROFILES: Dictionary = {
	DIFFICULTY_EASY: {
		"gold_mult": 0.65,
		"wave_size_mult": 0.80,
		"tower_headroom_mult": 1.90,
		"producer_headroom_mult": 1.55,
		"research_headroom_mult": 1.65,
	},
	DIFFICULTY_NORMAL: {
		"gold_mult": 1.00,
		"wave_size_mult": 1.00,
		"tower_headroom_mult": 1.50,
		"producer_headroom_mult": 1.25,
		"research_headroom_mult": 1.25,
	},
	DIFFICULTY_HARD: {
		"gold_mult": 1.35,
		"wave_size_mult": 1.18,
		"tower_headroom_mult": 1.20,
		"producer_headroom_mult": 1.05,
		"research_headroom_mult": 1.05,
	},
}

# Build order: pairs of (building_id, count_target). Profiles stay
# building-based so faction rosters can evolve independently in FactionCatalog.
const DEFAULT_BUILD_ORDER: Array = [
	[&"farm", 2],
	[&"barracks", 1],
	[&"tower", 1],
	[&"farm", 3],
	[&"archery", 1],
	[&"mine", 1],
	[&"tower", 2],
	[&"stable", 1],
	[&"farm", 5],
	[&"mine", 2],
	[&"barracks", 2],
	[&"tower", 3],
	[&"archery", 2],
]

const BUILD_ORDERS: Dictionary = {
	&"dardanor": DEFAULT_BUILD_ORDER,
	&"mirgath": [
		[&"farm", 1],
		[&"barracks", 1],
		[&"farm", 2],
		[&"barracks", 2],
		[&"archery", 1],
		[&"farm", 3],
		[&"stable", 1],
		[&"mine", 1],
		[&"barracks", 3],
		[&"farm", 5],
		[&"tower", 1],
		[&"archery", 2],
	],
	&"verdant": [
		[&"farm", 2],
		[&"archery", 1],
		[&"barracks", 1],
		[&"farm", 3],
		[&"stable", 1],
		[&"mine", 1],
		[&"archery", 2],
		[&"tower", 1],
		[&"farm", 5],
		[&"stable", 2],
	],
	&"ashen": [
		[&"farm", 2],
		[&"barracks", 1],
		[&"tower", 1],
		[&"archery", 1],
		[&"mine", 1],
		[&"farm", 4],
		[&"barracks", 2],
		[&"tower", 2],
		[&"stable", 1],
		[&"mine", 2],
		[&"farm", 5],
	],
	&"sahanar": [
		[&"farm", 2],
		[&"stable", 1],
		[&"farm", 3],
		[&"archery", 1],
		[&"barracks", 1],
		[&"farm", 5],
		[&"stable", 2],
		[&"mine", 1],
		[&"archery", 2],
		[&"tower", 1],
		[&"mine", 2],
	],
	&"granmar": [
		[&"farm", 2],
		[&"barracks", 1],
		[&"tower", 1],
		[&"mine", 1],
		[&"farm", 3],
		[&"barracks", 2],
		[&"archery", 1],
		[&"tower", 2],
		[&"stable", 1],
		[&"mine", 2],
		[&"farm", 4],
	],
	&"pirust": [
		[&"farm", 2],
		[&"mine", 1],
		[&"tower", 1],
		[&"archery", 1],
		[&"farm", 3],
		[&"tower", 2],
		[&"barracks", 1],
		[&"mine", 2],
		[&"stable", 1],
		[&"tower", 3],
		[&"archery", 2],
	],
	&"houndar": [
		[&"farm", 2],
		[&"barracks", 1],
		[&"stable", 1],
		[&"farm", 3],
		[&"barracks", 2],
		[&"archery", 1],
		[&"farm", 5],
		[&"stable", 2],
		[&"mine", 1],
		[&"tower", 1],
		[&"barracks", 3],
	],
}

# Wave composition over time. Picks first whose game_time threshold is <= match_time.
const DEFAULT_WAVE_TABLE: Array = [
	{"at": 120.0, "comp": [[&"melee", 4]]},
	{"at": 180.0, "comp": [[&"melee", 4], [&"ranged", 2]]},
	{"at": 240.0, "comp": [[&"melee", 5], [&"ranged", 3], [&"cavalry", 1]]},
	{"at": 300.0, "comp": [[&"melee", 6], [&"ranged", 4], [&"cavalry", 2], [&"hero", 1]]},
]

const WAVE_TABLES: Dictionary = {
	&"dardanor": DEFAULT_WAVE_TABLE,
	&"mirgath": [
		{"at": 120.0, "comp": [[&"melee", 5]]},
		{"at": 180.0, "comp": [[&"melee", 7], [&"ranged", 1]]},
		{"at": 240.0, "comp": [[&"melee", 8], [&"ranged", 2], [&"cavalry", 1]]},
		{"at": 300.0, "comp": [[&"melee", 11], [&"ranged", 2], [&"cavalry", 2], [&"hero", 1]]},
	],
	&"verdant": [
		{"at": 120.0, "comp": [[&"melee", 3], [&"ranged", 2]]},
		{"at": 180.0, "comp": [[&"melee", 3], [&"ranged", 4]]},
		{"at": 240.0, "comp": [[&"melee", 4], [&"ranged", 5], [&"cavalry", 1]]},
		{"at": 300.0, "comp": [[&"melee", 4], [&"ranged", 6], [&"cavalry", 2], [&"hero", 1]]},
	],
	&"ashen": [
		{"at": 120.0, "comp": [[&"melee", 4]]},
		{"at": 180.0, "comp": [[&"melee", 5], [&"ranged", 2]]},
		{"at": 240.0, "comp": [[&"melee", 6], [&"ranged", 3], [&"cavalry", 1]]},
		{"at": 300.0, "comp": [[&"melee", 8], [&"ranged", 4], [&"cavalry", 1], [&"hero", 1]]},
	],
	&"sahanar": [
		{"at": 120.0, "comp": [[&"ranged", 3]]},
		{"at": 180.0, "comp": [[&"ranged", 4], [&"cavalry", 1]]},
		{"at": 240.0, "comp": [[&"melee", 1], [&"ranged", 5], [&"cavalry", 3]]},
		{"at": 300.0, "comp": [[&"melee", 2], [&"ranged", 6], [&"cavalry", 4], [&"hero", 1]]},
	],
	&"granmar": [
		{"at": 120.0, "comp": [[&"melee", 3]]},
		{"at": 180.0, "comp": [[&"melee", 4], [&"ranged", 1]]},
		{"at": 240.0, "comp": [[&"melee", 5], [&"ranged", 2], [&"cavalry", 1]]},
		{"at": 300.0, "comp": [[&"melee", 6], [&"ranged", 2], [&"cavalry", 1], [&"hero", 1]]},
	],
	&"pirust": [
		{"at": 120.0, "comp": [[&"melee", 2], [&"ranged", 2]]},
		{"at": 180.0, "comp": [[&"melee", 2], [&"ranged", 3]]},
		{"at": 240.0, "comp": [[&"melee", 2], [&"ranged", 4], [&"cavalry", 1]]},
		{"at": 300.0, "comp": [[&"melee", 3], [&"ranged", 5], [&"cavalry", 2], [&"hero", 1]]},
	],
	&"houndar": [
		{"at": 120.0, "comp": [[&"melee", 5]]},
		{"at": 180.0, "comp": [[&"melee", 6], [&"ranged", 2]]},
		{"at": 240.0, "comp": [[&"melee", 7], [&"ranged", 3], [&"cavalry", 2]]},
		{"at": 300.0, "comp": [[&"melee", 8], [&"ranged", 3], [&"cavalry", 4], [&"hero", 1]]},
	],
}


# Initial tactical tuning, independent of economy and roster balance.
const NATIVE_TACTICS := {
	&"dardanor": {"retreat_hp": 0.28, "reserve": 2, "economy_weight": 1.00, "production_weight": 1.18, "keep_weight": 1.00},
	&"mirgath": {"retreat_hp": 0.14, "reserve": 1, "economy_weight": 1.00, "production_weight": 1.00, "keep_weight": 1.30},
	&"verdant": {"retreat_hp": 0.34, "reserve": 2, "economy_weight": 1.35, "production_weight": 1.00, "keep_weight": 1.00},
	&"ashen": {"retreat_hp": 0.12, "reserve": 1, "economy_weight": 1.00, "production_weight": 1.00, "keep_weight": 1.40},
	&"sahanar": {"retreat_hp": 0.35, "reserve": 1, "economy_weight": 1.65, "production_weight": 1.00, "keep_weight": 0.80},
	&"granmar": {"retreat_hp": 0.24, "reserve": 3, "economy_weight": 0.85, "production_weight": 1.15, "keep_weight": 1.25},
	&"pirust": {"retreat_hp": 0.30, "reserve": 3, "economy_weight": 0.95, "production_weight": 1.40, "keep_weight": 1.15},
	&"houndar": {"retreat_hp": 0.20, "reserve": 1, "economy_weight": 1.45, "production_weight": 1.00, "keep_weight": 0.95},
}


# Starting doctrines use the existing positional layouts, not combat buffs.
# A ranged-heavy force may deploy wider; pack-based Houndar stay compact.
const NATIVE_WAVE_FORMATIONS := {
	&"dardanor": &"line", &"mirgath": &"compact",
	&"verdant": &"line", &"ashen": &"compact",
	&"sahanar": &"line", &"granmar": &"line",
	&"pirust": &"compact", &"houndar": &"compact",
}


static func native_tactics_for(faction_id: StringName) -> Dictionary:
	return NATIVE_TACTICS.get(FactionDB.normalize_faction_id(faction_id), NATIVE_TACTICS[&"dardanor"]).duplicate()


static func native_wave_formation_for(faction_id: StringName, soldiers: int, ranged: int) -> StringName:
	if soldiers < 4:
		return &"compact"
	var faction: StringName = FactionDB.normalize_faction_id(faction_id)
	if faction == &"houndar":
		return &"compact"
	if ranged * 2 >= soldiers:
		return &"line"
	return NATIVE_WAVE_FORMATIONS.get(faction, &"compact")


func _native_wave_formation(units: Array[Node]) -> StringName:
	var player = GameState.get_player(team)
	var faction: StringName = player.faction_id if player != null else &""
	var soldiers: int = 0
	var ranged: int = 0
	for unit in units:
		if not is_instance_valid(unit) or unit.dead or unit.can_build() or not unit.can_attack():
			continue
		soldiers += 1
		if unit.get_archetype() == FactionDB.ARCH_RANGED or float(unit.data.get("attack_range", 0.0)) >= 4.0:
			ranged += 1
	return native_wave_formation_for(faction, soldiers, ranged)


static func build_order_for_faction(faction_id: StringName) -> Array:
	var normalized: StringName = FactionDB.normalize_faction_id(faction_id)
	return BUILD_ORDERS.get(normalized, DEFAULT_BUILD_ORDER)


static func wave_table_for_faction(faction_id: StringName) -> Array:
	var normalized: StringName = FactionDB.normalize_faction_id(faction_id)
	return WAVE_TABLES.get(normalized, DEFAULT_WAVE_TABLE)


static func difficulty_id_from_label(label: String) -> StringName:
	match label.strip_edges().to_lower():
		"easy":
			return DIFFICULTY_EASY
		"hard":
			return DIFFICULTY_HARD
		_:
			return DIFFICULTY_NORMAL


static func difficulty_label_from_id(difficulty_id: StringName) -> String:
	match difficulty_id:
		DIFFICULTY_EASY:
			return "Easy"
		DIFFICULTY_HARD:
			return "Hard"
		_:
			return "Normal"


static func difficulty_profile(difficulty_id: StringName) -> Dictionary:
	var profile: Dictionary = DIFFICULTY_PROFILES.get(difficulty_id, DIFFICULTY_PROFILES[DIFFICULTY_NORMAL]) as Dictionary
	return profile.duplicate(true)


static func gold_handicap_per_second_for_difficulty(difficulty_id: StringName) -> int:
	var profile: Dictionary = difficulty_profile(difficulty_id)
	return max(0, int(round(BASE_GOLD_HANDICAP_PER_SEC * float(profile.get("gold_mult", 1.0)))))


static func difficulty_adjusted_wave_composition(comp: Array, difficulty_id: StringName) -> Array:
	var profile: Dictionary = difficulty_profile(difficulty_id)
	var wave_mult: float = float(profile.get("wave_size_mult", 1.0))
	var out: Array = []
	for need in comp:
		if not (need is Array) or need.size() < 2:
			continue
		var count: int = int(need[1])
		out.append([need[0], max(1, int(round(float(count) * wave_mult)))])
	return out


# Deterministic AI randomness: seeded from the match seed + team so
# AI-vs-AI soaks and future replays reproduce. Never use global randi/randf
# in simulation paths.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var match_seed: int = 0
	if has_node("/root/MultiplayerState"):
		match_seed = int(MultiplayerState.match_seed)
	if native_2d:
		match_seed = native_match_seed
		var player = GameState.get_player(team)
		if player != null:
			player.native_ai_economy_2d = true
	_rng.seed = hash("%d:%d" % [match_seed, team])
	if keep_path != NodePath(""):
		var k := get_node_or_null(keep_path)
		if _is_ai_building(k):
			_keep = k


func _process(delta: float) -> void:
	if not native_2d:
		_tick_strategy(delta)


func _physics_process(delta: float) -> void:
	if native_2d:
		_tick_strategy(delta)


func _tick_strategy(delta: float) -> void:
	if not GameState.match_active:
		return
	_think_timer -= delta
	_wave_timer -= delta
	_income_handicap_timer -= delta

	# Steady gold trickle handicap: AI gets +5 gold/sec * difficulty so it
	# can stay competitive without perfect resource management.
	if _income_handicap_timer <= 0.0:
		GameState.add_gold(team, _gold_handicap_amount())
		_income_handicap_timer = 1.0

	if _think_timer <= 0.0:
		if native_2d:
			_begin_native_decision()
		_think()
		_end_native_decision()
		_think_timer = 1.5

	if _wave_timer <= 0.0:
		if native_2d:
			_begin_native_decision()
		_maybe_send_wave()
		_end_native_decision()
		_wave_timer = 30.0  # check every 30s; sends only when it has units


func _think() -> void:
	if _keep == null or not is_instance_valid(_keep) or _keep.dead:
		# Find any alive keep on our team if we lost the configured one
		var alive := get_tree().get_nodes_in_group("keep_team_%d" % team)
		_keep = null
		for k in alive:
			if _is_ai_building(k) and not k.dead:
				_keep = k
				break
	if _keep == null:
		return

	if native_2d:
		_refresh_native_outpost_losses()
		_manage_native_worker_evacuation()

	# 1) Make sure we have at least one builder in the pipeline.
	_train_builder_if_low()

	# 2) Food sustains the army. Secure a basic food plot before optional
	# industry, while keeping the original faction military build order.
	var built: bool = native_2d and _try_native_basic_food_2d()
	if not built:
		built = native_2d and _try_native_realm_development_2d(true)
	if not built:
		built = _try_next_build_step()

	# Keep original faction build orders and forward development. A civilian
	# project uses only the spare budget and at most one order per decision.
	if native_2d and not built:
		built = _try_native_logistics_outpost_2d()
		if not built:
			built = _try_native_realm_development_2d(false)
		if not built and not _try_native_outpost():
			_try_native_outpost_development()

	# 3) Train units from existing producers.
	_train_from_producers()

	# 4) Train hero from keep if we can afford and haven't yet.
	if not built:
		_train_hero_if_possible()

	# 5) Send any spare idle builder to repair the most damaged friendly building.
	_dispatch_repairs()

	# 6) Staff the new economy without replacing the original gold income.
	if native_2d:
		_dispatch_native_realm_workers_2d()
		_equip_native_material_workers_2d()
	_dispatch_harvesters()

	# 7) Once core production exists, unlock the faction signature producer.
	_upgrade_signature_producer()

	# 8) Spend spare gold on faction research at finished producers.
	_research_faction_techs()

	# 9) Spend spare gold upgrading the lowest-tier finished tower.
	_upgrade_towers()
	if native_2d:
		_refresh_native_recon()
		_manage_native_retreats()
		_manage_native_waves()
		_manage_native_garrisons()
		_defend_native_base()
		_dispatch_native_scout()
		_cast_native_hero_powers()
		_cast_native_faction_power()


func _upgrade_towers() -> void:
	var p = GameState.get_player(team)
	if p == null:
		return
	var best: Node = null
	var best_tier: int = 99
	for b in p.buildings:
		if not is_instance_valid(b) or b.dead or b.under_construction:
			continue
		if not (b.has_method("can_upgrade_tier") and b.can_upgrade_tier()):
			continue
		if int(b.tier) < best_tier:
			best_tier = int(b.tier)
			best = b
	if best == null:
		return
	var cost: int = int(best.next_tier_cost())
	# Only spend on tower upgrades when we have a comfortable buffer so we
	# don't starve the build order; difficulty controls that buffer.
	var headroom: int = _difficulty_headroom(cost, &"tower")
	if not _can_afford_development(headroom):
		return
	if native_2d:
		CommandBus.submit_native_2d(&"upgrade_tower", team, [], best)
	else:
		best.upgrade_tier()


func _upgrade_signature_producer() -> void:
	var p = GameState.get_player(team)
	if p == null:
		return
	if not (p.has_finished_building(&"barracks") and p.has_finished_building(&"archery") and p.has_finished_building(&"stable")):
		return
	for b in p.buildings:
		if not is_instance_valid(b) or b.dead:
			continue
		if bool(FactionDB.building(b.get_building_id()).get("producer_upgrade", false)):
			return
		if "upgrading_producer" in b and b.upgrading_producer:
			return
	var best: Node = null
	for b in p.buildings:
		if not is_instance_valid(b) or b.dead or b.under_construction:
			continue
		if b.has_method("can_upgrade_producer") and b.can_upgrade_producer():
			best = b
			break
	if best == null:
		return
	var cost: int = int(best.next_producer_upgrade_cost())
	var headroom: int = _difficulty_headroom(cost, &"producer")
	if not _can_afford_development(headroom):
		return
	if native_2d:
		CommandBus.submit_native_2d(&"upgrade_producer", team, [], best)
	else:
		best.upgrade_producer()


func _research_faction_techs() -> void:
	var p = GameState.get_player(team)
	if p == null:
		return
	for b in p.buildings:
		if not is_instance_valid(b) or b.dead or b.under_construction:
			continue
		if not b.has_method("tech_research_options"):
			continue
		if "researching_tech" in b and b.researching_tech:
			return
		var options: Array[StringName] = b.tech_research_options()
		for tech_id: StringName in options:
			if not b.can_research_tech(tech_id):
				continue
			var cost: int = FactionDB.research_cost(tech_id)
			var headroom: int = _difficulty_headroom(cost, &"research")
			if not _can_afford_development(headroom):
				continue
			if native_2d:
				CommandBus.submit_native_2d(&"research_tech", team, [], b, Vector2.ZERO, {"tech_id": String(tech_id)})
			else:
				b.start_research_tech(tech_id)
			return


func _dispatch_repairs() -> void:
	if native_2d:
		_dispatch_native_repairs_2d()
		return
	var p = GameState.get_player(team)
	if p == null:
		return
	# Collect damaged, finished buildings (skip keeps under construction).
	var damaged: Array = []
	for b in p.buildings:
		if not is_instance_valid(b) or b.dead or b.under_construction:
			continue
		if b.hp >= b.max_hp:
			continue
		damaged.append(b)
	if damaged.is_empty():
		return
	# Dispatch each idle builder to the closest damaged building. One pass —
	# next tick reassigns if a target finishes or dies.
	for u in p.units:
		if not _is_ai_unit(u):
			continue
		var unit_node: Node = u
		if not (unit_node.has_method("can_build") and unit_node.can_build()):
			continue
		if native_2d and _native_worker_evacuating(unit_node):
			continue
		if unit_node.state == Unit.STATE_BUILD or unit_node.state == Unit.STATE_REPAIR or unit_node.state == Unit.STATE_DEAD:
			continue
		var best: Node = null
		var best_d := INF
		for b in damaged:
			if not is_instance_valid(b):
				continue
			var d: float = _planar_position(b).distance_to(_planar_position(unit_node))
			if d < best_d:
				best_d = d
				best = b
		if best != null and unit_node.has_method("start_repair"):
			if native_2d:
				CommandBus.submit_native_2d(&"repair", team, [unit_node], best)
			else:
				unit_node.start_repair(best)


func _dispatch_native_repairs_2d() -> int:
	var player = GameState.get_player(team)
	if not native_2d or player == null or not GameState.match_active:
		return 0
	var workers: int = 0
	var repairing: int = 0
	var assigned_sites: Dictionary = {}
	for worker in player.units:
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build():
			continue
		if worker.has_meta("temporary_summon") or worker.has_meta("mirage_decoy"):
			continue
		workers += 1
		if worker.state == Unit.STATE_REPAIR and is_instance_valid(worker._repair_target) and not worker._repair_target.dead:
			repairing += 1
			assigned_sites[worker._repair_target.get_instance_id()] = true
	# One repairer for a small economy; at most two for a larger one.
	# Never abandon existing industry, transport or evacuation for repair.
	var limit: int = 2 if workers >= 4 else 1
	if repairing >= limit:
		return 0
	var builder: Node = _native_realm_builder_2d(player)
	if builder == null:
		return 0
	var best: Node
	var best_score: float = -INF
	for site in player.buildings:
		if not _is_ai_building(site) or site.dead or site.under_construction or site.hp >= site.max_hp or assigned_sites.has(site.get_instance_id()):
			continue
		if not _native_harvest_site_safe(site):
			continue
		var distance: float = builder.harvest_route_length_2d(site)
		if not is_finite(distance):
			continue
		var missing: float = 1.0 - float(site.hp) / float(maxi(1, site.max_hp))
		var score: float = missing * 80.0 - distance * 0.5
		if site.is_keep():
			score += 100.0
		elif site.is_defense():
			score += 20.0
		if score > best_score:
			best = site
			best_score = score
	if best == null:
		return 0
	var result: Dictionary = CommandBus.submit_native_2d(&"repair", team, [builder], best)
	return int(result.get("applied", 0))


func _dispatch_harvesters() -> void:
	var p = GameState.get_player(team)
	if p == null:
		return
	var sources: Array = []
	for b in p.buildings:
		if not is_instance_valid(b):
			continue
		if b.has_method("is_harvest_source") and b.is_harvest_source():
			if native_2d and b.has_method("has_realm_recipe_2d") and b.has_realm_recipe_2d():
				continue # New workshops are staffed by the native realm dispatcher.
			sources.append(b)
	if sources.is_empty():
		return
	for u in p.units:
		if not _is_ai_unit(u):
			continue
		var unit_node: Node = u
		if not (unit_node.has_method("can_build") and unit_node.can_build()):
			continue
		if unit_node.state != Unit.STATE_IDLE or (native_2d and _native_worker_evacuating(unit_node)):
			continue
		if native_2d and unit_node.harvest_cargo() > 0:
			if unit_node.start_cargo_delivery_2d():
				continue
			# Keep stranded cargo rather than repeatedly mixing it with gold.
			continue
		var source: Node = _best_harvest_source_for(unit_node, sources)
		if source != null and unit_node.has_method("start_harvest"):
			if native_2d:
				CommandBus.submit_native_2d(&"harvest", team, [unit_node], source)
			else:
				unit_node.start_harvest(source)


func _best_harvest_source_for(unit_node: Node, sources: Array) -> Node:
	var best: Node = null
	var best_load: int = 999
	var best_d: float = INF
	for source in sources:
		if not is_instance_valid(source):
			continue
		if not _is_ai_building(source):
			continue
		if not source.has_method("can_accept_harvester") or not source.can_accept_harvester(unit_node):
			continue
		if native_2d and not _native_harvest_site_safe(source):
			continue
		var load: int = int(source.call("active_harvester_count")) if source.has_method("active_harvester_count") else 0
		var d: float = _planar_position(source).distance_to(_planar_position(unit_node))
		if load < best_load or (load == best_load and d < best_d):
			best_load = load
			best_d = d
			best = source
	return best


func _train_builder_if_low() -> void:
	if _keep == null or _keep.under_construction:
		return
	var p = GameState.get_player(team)
	if p == null:
		return
	var builder_id: StringName = _builder_unit_id(p.faction_id)
	if builder_id == &"":
		return
	var builder_count: int = 0
	for u in p.units:
		if not _is_ai_unit(u):
			continue
		if u.has_method("can_build") and u.can_build():
			builder_count += 1
	# Count builders already queued in the keep.
	for queued_id in _keep.queue:
		if FactionDB.normalize_unit_id(queued_id) == builder_id:
			builder_count += 1
	var target_count: int = _native_worker_target(p) if native_2d else 2
	if builder_count >= target_count:
		return
	if _keep.queue.size() >= 3:
		return
	var builder_data := FactionDB.unit(builder_id)
	if builder_data.is_empty():
		return
	if not _can_afford_training(FactionDB.unit_train_cost(builder_id)):
		return
	_enqueue_training(_keep, builder_id)


func _builder_unit_id(faction_id: StringName) -> StringName:
	var keep_units: Array[StringName] = FactionDB.producer_units(faction_id, &"keep")
	for uid: StringName in keep_units:
		var udata: Dictionary = FactionDB.unit(uid)
		if not udata.is_empty() and bool(udata.get("can_build", false)):
			return uid
	return &""


func _try_next_build_step() -> bool:
	var p = GameState.get_player(team)
	if p == null:
		return false
	for step in build_order_for_faction(p.faction_id):
		var bid: StringName = step[0]
		var target: int = step[1]
		var have: int = p.count_buildings_of(bid)
		if native_2d:
			have += _native_pending_count(p, bid)
		if have >= target:
			continue
		var bdata := FactionDB.building(bid)
		if bdata.is_empty():
			continue
		if not _can_afford_training(int(bdata.cost)):
			return false  # waiting on gold; don't skip ahead
		var builder: Node = _find_idle_builder()
		if builder == null:
			return false  # no idle builder; wait for one to free up or be trained
		return _place_ai_building(bid, builder)
	return false


func _place_ai_building(bid: StringName, builder: Node) -> bool:
	if _keep == null or not _is_ai_unit(builder):
		return false
	var bdata := FactionDB.building(bid)
	if bdata.is_empty():
		return false
	if native_2d:
		var pos: Variant = _find_native_site(bid, builder)
		if pos == null:
			return false
		var at: Vector2 = pos
		# Native construction is charged by the worker on arrival, not twice.
		var result: Dictionary = CommandBus.submit_native_2d(&"build_structure", team, [builder], null, at, {"building_id": String(bid)})
		return bool(result.get("ok", false)) and int(result.get("applied", 0)) > 0
	if not GameState.spend(team, int(bdata.cost)):
		return false
	var legacy_pos: Vector3 = _find_free_spot(bdata.footprint)
	builder.start_build(bid, legacy_pos)
	return true


func _find_idle_builder() -> Node:
	var p = GameState.get_player(team)
	if p == null:
		return null
	var fallback: Node = null
	for worker in p.units:
		if not _is_ai_unit(worker) or not worker.can_build():
			continue
		if native_2d and _native_worker_evacuating(worker):
			continue
		if worker.state in [Unit.STATE_BUILD, Unit.STATE_DEAD]:
			continue
		if native_2d and _native_realm_enabled_2d(p):
			# Core expansion must not continually cancel the new industry.
			# Loaded workers deliver first; active civilian jobs stay assigned.
			if worker.harvest_cargo() > 0:
				continue
			if worker.state == Unit.STATE_HARVEST and is_instance_valid(worker._harvest_target):
				var job: Node = worker._harvest_target
				if job.has_method("resource_kind_2d") or (job.has_method("has_realm_recipe_2d") and job.has_realm_recipe_2d()):
					continue
		if not native_2d or worker.state == Unit.STATE_IDLE:
			return worker
		if worker.state == Unit.STATE_MOVE and (fallback == null or fallback.state == Unit.STATE_HARVEST):
			fallback = worker
		elif worker.state == Unit.STATE_HARVEST and fallback == null:
			fallback = worker
	return fallback


func _find_free_spot(footprint: Vector2) -> Vector3:
	var origin: Vector3 = _keep.global_position
	var fp: Vector2 = footprint
	var half := Vector2(fp.x * 0.5, fp.y * 0.5)
	# Spiral outward from the keep.
	for r in range(8, 32, 4):
		for a in range(0, 360, 25):
			var rad := deg_to_rad(float(a))
			var pos := origin + Vector3(cos(rad) * float(r), 0, sin(rad) * float(r))
			if _spot_clear(pos, half):
				return pos
	# Fallback: just offset a bit.
	return origin + Vector3(10, 0, 10)


func _spot_clear(pos: Vector3, half: Vector2) -> bool:
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b):
			continue
		var other_fp: Vector2 = b.get_footprint() if b.has_method("get_footprint") else Vector2(2, 2)
		var oh := Vector2(other_fp.x * 0.5, other_fp.y * 0.5)
		var dx: float = abs(pos.x - b.global_position.x)
		var dz: float = abs(pos.z - b.global_position.z)
		if dx < (half.x + oh.x + 1.0) and dz < (half.y + oh.y + 1.0):
			return false
	return true


func _train_from_producers() -> void:
	var p = GameState.get_player(team)
	if p == null:
		return
	var faction_id: StringName = p.faction_id
	for b in p.buildings:
		if not is_instance_valid(b) or b.dead or b.under_construction:
			continue
		if not b.is_producer():
			continue
		if b.queue.size() >= 3:
			continue
		var options: Array[StringName] = FactionDB.producer_units(faction_id, b.get_building_id())
		var unlocked: Array[StringName] = []
		for opt in options:
			if FactionDB.unit_unlocked(team, opt):
				unlocked.append(opt)
		if unlocked.is_empty():
			continue
		var pick: StringName = _pick_weighted_unit(unlocked)
		if not native_2d or _can_afford_army(FactionDB.unit_train_cost(pick)):
			_enqueue_training(b, pick)


func _pick_weighted_unit(unit_ids: Array[StringName]) -> StringName:
	if unit_ids.is_empty():
		return &""
	var total_weight: float = 0.0
	for uid: StringName in unit_ids:
		var udata: Dictionary = FactionDB.unit(uid)
		total_weight += max(0.0, float(udata.get("ai_weight", 1.0)))
	if total_weight <= 0.0:
		return unit_ids[_rng.randi() % unit_ids.size()]
	var roll: float = _rng.randf() * total_weight
	var acc: float = 0.0
	for uid: StringName in unit_ids:
		var udata: Dictionary = FactionDB.unit(uid)
		acc += max(0.0, float(udata.get("ai_weight", 1.0)))
		if roll <= acc:
			return uid
	return unit_ids[unit_ids.size() - 1]


func _train_hero_if_possible() -> void:
	if _keep == null or _keep.under_construction:
		return
	var p = GameState.get_player(team)
	if p == null:
		return
	if _keep.queue.size() > 0:
		return
	var owned_or_queued: Dictionary = {}
	for u in p.units:
		if not is_instance_valid(u) or not u.has_method("get_archetype"):
			continue
		if u.get_archetype() != FactionDB.ARCH_HERO:
			continue
		if "dead" in u and u.dead:
			continue
		if "unit_id" in u:
			owned_or_queued[FactionDB.normalize_unit_id(u.unit_id)] = true
	for queued_id in _keep.queue:
		var qdata: Dictionary = FactionDB.unit(queued_id)
		if not qdata.is_empty() and qdata.get("archetype", &"") == FactionDB.ARCH_HERO:
			owned_or_queued[FactionDB.normalize_unit_id(queued_id)] = true
	var heroes: Array[StringName] = FactionDB.producer_units(p.faction_id, &"keep")
	var pick: StringName = &""
	var pick_cost: int = -1
	for hid in heroes:
		var udata := FactionDB.unit(hid)
		if udata.is_empty():
			continue
		if udata.archetype != FactionDB.ARCH_HERO:
			continue
		if owned_or_queued.has(hid) or (native_2d and GameState.native_hero_owned_or_pending(team, hid)):
			continue
		if not FactionDB.unit_unlocked(team, hid):
			continue
		var train_cost: int = FactionDB.unit_train_cost(hid)
		if not _can_afford_army(train_cost):
			continue
		if train_cost > pick_cost:
			pick = hid
			pick_cost = train_cost
	if pick != &"":
		_enqueue_training(_keep, pick)


func _maybe_send_wave() -> void:
	var native_target: Node2D
	var target := Vector3.ZERO
	if native_2d:
		native_target = _human_native_keep()
		if native_target == null:
			return
	else:
		target = _human_keep_position()
		if target == Vector3.ZERO:
			return
	var p = GameState.get_player(team)
	if p == null or p.units.is_empty():
		return
	# Compute current wave composition from match time.
	var comp: Array = []
	var waves: Array = wave_table_for_faction(p.faction_id)
	for entry in waves:
		if GameState.match_time >= entry.at:
			comp = entry.comp
	if comp.is_empty():
		return
	comp = difficulty_adjusted_wave_composition(comp, _difficulty_id())

	# Check if our army roughly meets the wave target. Count idle units we own.
	var idle_by_arch: Dictionary = {}
	for u in p.units:
		if not _is_ai_unit(u) or u.state == Unit.STATE_DEAD:
			continue
		if native_2d and (u.state not in [Unit.STATE_IDLE, Unit.STATE_MOVE] or u.holding_position or u.patrol_active or _native_is_withdrawing(u) or _native_is_scouting(u) or _native_is_guard(u) or _native_wave_member(u)):
			continue
		var udata: Dictionary = FactionDB.unit(u.unit_id)
		if udata.is_empty():
			continue
		if bool(udata.get("can_build", false)):
			continue
		var arch: StringName = udata.archetype
		idle_by_arch[arch] = int(idle_by_arch.get(arch, 0)) + 1

	var wave_ready := true
	for need in comp:
		var arch_id: StringName = need[0]
		var count: int = need[1]
		if int(idle_by_arch.get(arch_id, 0)) < count:
			wave_ready = false
			break
	if not wave_ready:
		return

	# Native waves use one collective order so the formation planner can
	# distribute troops. Preserve the legacy controller's behavior.
	if native_2d:
		if _native_base_threat() != null:
			return
		var attackers: Array[Node] = []
		for u in p.units:
			if not _is_ai_unit(u) or u.dead or not u.can_attack() or u.can_build():
				continue
			if u.state in [Unit.STATE_IDLE, Unit.STATE_MOVE] and not u.holding_position and not u.patrol_active and not _native_is_withdrawing(u) and not _native_is_scouting(u) and not _native_is_guard(u) and not _native_wave_member(u):
				attackers.append(u)
		attackers = _native_wave_attackers(attackers, comp, int(native_tactics_for(p.faction_id).reserve))
		if not attackers.is_empty():
			var destination: Vector2 = _native_wave_destination(attackers, native_target)
			var recovery: Vector2 = _native_recovery_objective(attackers)
			if recovery.is_finite() and _native_wave_is_viable(attackers, recovery):
				destination = recovery
			else:
				recovery = Vector2.INF
				destination = _native_coordinated_wave_destination(attackers, destination, native_target)
			if not _native_wave_is_viable(attackers, destination):
				return
			var applied: int = _native_begin_wave(attackers, destination, not recovery.is_finite())
			if recovery.is_finite() and applied > 0:
				_lost_outposts[recovery]["retry"] = GameState.match_time + 60.0
		return
	for u in p.units:
		if not _is_ai_unit(u) or u.state == Unit.STATE_DEAD:
			continue
		if u.has_method("can_build") and u.can_build():
			continue
		if u.has_method("can_attack") and not u.can_attack():
			continue
		if u.has_method("attack_move_to"):
			u.attack_move_to(target)


const NativeVisionRules := preload("res://scripts/scenes/fog_controller.gd")


func _begin_native_decision() -> void:
	_end_native_decision()
	_decision_active = true


func _end_native_decision() -> void:
	_decision_active = false
	_decision_sources_ready = false
	_decision_sources = []
	_decision_vision_index.clear()
	_decision_visibility.clear()


func _native_recon_query_cell(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / RECON_QUERY_CELL), floori(at.y / RECON_QUERY_CELL))


func _native_recon_index(sources: Array[Vector3]) -> Dictionary:
	# Index every bucket touched by a source's bounding square. Exact circle
	# checks still happen at query time, including on negative coordinates.
	var index: Dictionary = {}
	for source in sources:
		var at := Vector2(source.x, source.y)
		var extent := Vector2.ONE * maxf(0.0, source.z)
		var low: Vector2i = _native_recon_query_cell(at - extent)
		var high: Vector2i = _native_recon_query_cell(at + extent)
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var cell := Vector2i(x, y)
				if not index.has(cell):
					index[cell] = []
				index[cell].append(source)
	return index


func _native_index_sees(at: Vector2, index: Dictionary) -> bool:
	for source in index.get(_native_recon_query_cell(at), []):
		if Vector2(source.x, source.y).distance_squared_to(at) <= source.z * source.z:
			return true
	return false


func _native_recon_sources() -> Array[Vector3]:
	if not _decision_active:
		return _collect_native_recon_sources()
	if not _decision_sources_ready:
		_decision_sources = _collect_native_recon_sources()
		_decision_vision_index = _native_recon_index(_decision_sources)
		_decision_sources_ready = true
	return _decision_sources


func _collect_native_recon_sources() -> Array[Vector3]:
	# Independent AI observations; do not read the human fog grid.
	var sources: Array[Vector3] = []
	var p = GameState.get_player(team)
	if p == null:
		return sources
	for unit in p.units:
		if not _is_ai_unit(unit) or unit.dead:
			continue
		var radius: float = NativeVisionRules.VISION_UNIT_DEFAULT
		if unit.can_build():
			radius = NativeVisionRules.VISION_UNIT_BUILDER
		elif unit.is_hero():
			radius = NativeVisionRules.VISION_UNIT_HERO
		radius = unit.get_effective_vision_range(radius)
		var at: Vector2 = unit.world_position_2d()
		sources.append(Vector3(at.x, at.y, radius))
	for building in p.buildings:
		if not _is_ai_building(building) or building.dead:
			continue
		var radius: float = NativeVisionRules.VISION_BUILDING_DEFAULT
		if building.is_keep():
			radius = NativeVisionRules.VISION_BUILDING_KEEP
		elif building.is_defense():
			radius = building.get_effective_range() + NativeVisionRules.VISION_BUILDING_DEFENSE_BONUS
		elif building.is_producer():
			radius = NativeVisionRules.VISION_BUILDING_PRODUCER
		elif building.is_economy():
			radius = NativeVisionRules.VISION_BUILDING_ECONOMY
		var at: Vector2 = building.world_position_2d()
		sources.append(Vector3(at.x, at.y, radius))
	return sources


func _native_recon_sees(at: Vector2, sources: Array[Vector3]) -> bool:
	if _decision_active and _decision_sources_ready and is_same(sources, _decision_sources):
		if not _decision_visibility.has(at):
			_decision_visibility[at] = _native_index_sees(at, _decision_vision_index)
		return bool(_decision_visibility[at])
	for source in sources:
		if Vector2(source.x, source.y).distance_squared_to(at) <= source.z * source.z:
			return true
	return false


const WAVE_FRONT_SEPARATION: float = 18.0
const WAVE_MIN_SECOND_FRONT: int = 3


func _native_front_claims(at: Vector2, claimed: Array[Vector2]) -> bool:
	for point in claimed:
		if at.distance_to(point) < WAVE_FRONT_SEPARATION:
			return true
	return false


func _native_choose_objective(attackers: Array[Node], fallback: Node2D, claimed: Array[Vector2] = []) -> Node2D:
	if attackers.is_empty() or not is_instance_valid(fallback):
		return fallback
	var p = GameState.get_player(team)
	var tactics: Dictionary = native_tactics_for(p.faction_id)
	var sources: Array[Vector3] = _native_recon_sources()
	var center := Vector2.ZERO
	for unit in attackers:
		center += unit.world_position_2d()
	center /= float(attackers.size())
	var enemy: int = GameState.enemy_team_of(team)
	var best: Node2D = null
	var best_score: float = -INF
	# Preserve the original known keep as fallback, even before scouting.
	# For an additional front, only independently viable and unclaimed
	# objectives qualify. Ordinary single-wave selection is unchanged.
	if not _native_front_claims(fallback.world_position_2d(), claimed) and (claimed.is_empty() or _native_wave_is_viable(attackers, fallback.world_position_2d())):
		best = fallback
		best_score = 80.0 * float(tactics.keep_weight) - center.distance_to(fallback.world_position_2d()) * 0.45
	var buildings: Array = get_tree().get_nodes_in_group("buildings_team_%d" % enemy)
	var towers: Array[Node] = []
	for tower in buildings:
		if is_instance_valid(tower) and not tower.dead and tower.is_defense() and not tower.under_construction and _native_recon_sees(tower.world_position_2d(), sources):
			towers.append(tower)
	for actor in buildings:
		if not is_instance_valid(actor) or not actor is Node2D or actor.dead or actor == fallback:
			continue
		var at: Vector2 = actor.world_position_2d()
		if not _native_recon_sees(at, sources) or _native_front_claims(at, claimed):
			continue
		var value: float = 0.0
		if actor.is_economy():
			value = 72.0 * float(tactics.economy_weight)
		elif actor.is_producer():
			value = 76.0 * float(tactics.production_weight)
		elif actor.is_defense():
			value = 48.0
		else:
			continue
		var score: float = value - center.distance_to(at) * 0.45
		score += (1.0 - float(actor.hp) / maxf(1.0, float(actor.max_hp))) * 12.0
		for tower in towers:
			if tower == actor:
				continue
			var tower_at: Vector2 = tower.world_position_2d()
			if tower_at.distance_to(at) <= tower.get_effective_range():
				score -= 12.0
		if score > best_score and (claimed.is_empty() or _native_wave_is_viable(attackers, at)):
			best = actor
			best_score = score
	return best


func _native_recon_cell(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / RECON_CELL), floori(at.y / RECON_CELL))


func _native_recon_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * RECON_CELL


func _refresh_native_recon() -> void:
	if not NavSystem.is_ready_for_queries():
		return
	var sources: Array[Vector3] = _native_recon_sources()
	var now: float = GameState.match_time
	for source in sources:
		var at := Vector2(source.x, source.y)
		var extent := Vector2.ONE * source.z
		var low: Vector2i = _native_recon_cell(at - extent)
		var high: Vector2i = _native_recon_cell(at + extent)
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var cell := Vector2i(x, y)
				var point: Vector2 = _native_recon_center(cell)
				if at.distance_squared_to(point) <= source.z * source.z and NavSystem.grid.astar.region.has_point(NavSystem.grid.world_to_cell(point)):
					_recon_sectors[cell] = now
	# Forget a building only when its position is observed empty or memory expires.
	var seen: Dictionary = {}
	var enemy: int = GameState.enemy_team_of(team)
	var buildings: Array = get_tree().get_nodes_in_group("buildings_team_%d" % enemy)
	for building in buildings:
		if not is_instance_valid(building) or building.dead or building.is_keep():
			continue
		var at: Vector2 = building.world_position_2d()
		if not _native_recon_sees(at, sources):
			continue
		var kind: String = "economy" if building.is_economy() else ("production" if building.is_producer() else ("defense" if building.is_defense() else ""))
		if kind.is_empty():
			continue
		seen[at] = true
		_recon_objectives[at] = {"kind": kind, "seen": now, "hp_ratio": clampf(float(building.hp) / maxf(1.0, float(building.max_hp)), 0.0, 1.0)}
	for point in _recon_objectives.keys():
		if now - float(_recon_objectives[point].seen) > RECON_MEMORY_SECONDS or (_native_recon_sees(point, sources) and not seen.has(point)):
			_recon_objectives.erase(point)


func _native_wave_destination(attackers: Array[Node], fallback: Node2D) -> Vector2:
	_refresh_native_recon()
	var visible: Node2D = _native_choose_objective(attackers, fallback)
	if visible != fallback:
		return visible.world_position_2d()
	var center := Vector2.ZERO
	for unit in attackers:
		center += unit.world_position_2d()
	center /= float(maxi(1, attackers.size()))
	var p = GameState.get_player(team)
	var tactics: Dictionary = native_tactics_for(p.faction_id)
	var best: Vector2 = fallback.world_position_2d()
	var score: float = 80.0 * float(tactics.keep_weight) - center.distance_to(best) * 0.45
	var sources: Array[Vector3] = _native_recon_sources()
	for point in _recon_objectives:
		if _native_recon_sees(point, sources):
			continue
		var entry: Dictionary = _recon_objectives[point]
		var age: float = GameState.match_time - float(entry.seen)
		if age < 0.0 or age > RECON_MEMORY_SECONDS:
			continue
		var value: float = 48.0
		if entry.kind == "economy":
			value = 72.0 * float(tactics.economy_weight)
		elif entry.kind == "production":
			value = 76.0 * float(tactics.production_weight)
		var candidate: float = value - center.distance_to(point) * 0.45 + (1.0 - float(entry.hp_ratio)) * 12.0 - age * 0.22
		if candidate > score:
			score = candidate
			best = point
	return best


func _native_coordinated_wave_destination(attackers: Array[Node], primary: Vector2, fallback: Node2D) -> Vector2:
	# Prefer the established front unless it has enough living strength
	# of its own. Do not count a marching reinforcement twice or split
	# a small detachment simply to pursue more objectives.
	if attackers.size() < WAVE_MIN_SECOND_FRONT:
		return primary
	var player = GameState.get_player(team)
	if player == null:
		return primary
	var claimed: Array[Vector2] = []
	var front: Array[Node] = []
	var incoming: Dictionary = {}
	for unit in attackers:
		incoming[unit] = true
	for unit in player.units:
		if not _is_ai_unit(unit) or unit.dead or incoming.has(unit) or not _native_wave_member(unit):
			continue
		var point: Vector2 = unit.get_meta("ai_wave_objective")
		if not claimed.has(point):
			claimed.append(point)
		# Only count a deployed wave on the same exact objective; units
		# still rallying, recovering territory or withdrawing are not
		# available strength for a separate offensive.
		if point == primary and not unit.has_meta("ai_wave_rally") and not _lost_outposts.has(point) and unit.world_position_2d().distance_to(primary) <= 22.0:
			front.append(unit)
	if front.size() < WAVE_MIN_SECOND_FRONT or not _native_wave_is_viable(front, primary):
		return primary
	var alternate: Node2D = _native_choose_objective(attackers, fallback, claimed)
	if not is_instance_valid(alternate):
		return primary
	return alternate.world_position_2d()


func _native_is_scouting(unit: Node) -> bool:
	return float(unit.get_meta("ai_scout_until", -1.0)) > GameState.match_time and unit.state == Unit.STATE_MOVE


func _native_scout_destination(unit: Node) -> Vector2:
	var at: Vector2 = unit.world_position_2d()
	var center: Vector2i = _native_recon_cell(at)
	var best: Vector2 = Vector2.INF
	var score: float = INF
	for y in range(-3, 4):
		for x in range(-3, 4):
			var cell: Vector2i = center + Vector2i(x, y)
			if GameState.match_time - float(_recon_sectors.get(cell, -1000.0)) < RECON_MEMORY_SECONDS:
				continue
			var point: Vector2 = _native_recon_center(cell)
			var distance: float = at.distance_to(point)
			if distance < 8.0 or distance > 42.0 or distance >= score:
				continue
			if not NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(point)):
				continue
			var path: Array[Vector2] = NavSystem.find_path_2d(at, point)
			if path.is_empty() or not path[-1].is_equal_approx(point):
				continue
			best = point
			score = distance
	return best


func _dispatch_native_scout() -> int:
	if GameState.match_time < _next_scout_time or not is_instance_valid(_keep) or _native_base_threat() != null:
		return 0
	var p = GameState.get_player(team)
	if p == null:
		return 0
	var available: Array[Node] = []
	for unit in p.units:
		if not _is_ai_unit(unit) or unit.dead or unit.can_build() or not unit.can_attack():
			continue
		if _native_is_scouting(unit):
			return 0
		if unit.state != Unit.STATE_IDLE or unit.holding_position or unit.patrol_active or _native_is_withdrawing(unit) or unit.has_meta("temporary_summon") or _native_is_guard(unit):
			continue
		available.append(unit)
	# Keep scouting optional: only borrow a surplus fighter from a ready army.
	var comp: Array = []
	for entry in wave_table_for_faction(p.faction_id):
		if GameState.match_time >= float(entry.at):
			comp = entry.comp
	if comp.is_empty():
		return 0
	comp = difficulty_adjusted_wave_composition(comp, _difficulty_id())
	var offensive: Array[Node] = _native_wave_attackers(available, comp, 1)
	for need in comp:
		var count: int = 0
		for unit in offensive:
			if unit.get_archetype() == need[0]:
				count += 1
		if count < int(need[1]):
			return 0
	for unit in available:
		if offensive.has(unit) or unit.is_hero() or float(unit.hp) < float(unit.max_hp) * 0.65:
			continue
		var destination: Vector2 = _native_scout_destination(unit)
		if not destination.is_finite():
			continue
		var result: Dictionary = CommandBus.submit_native_2d(&"move", team, [unit], null, destination)
		if int(result.get("applied", 0)) > 0:
			unit.set_meta("ai_scout_until", GameState.match_time + 30.0)
			_next_scout_time = GameState.match_time + 45.0
			return 1
	_next_scout_time = GameState.match_time + 10.0
	return 0


const OUTPOST_MIN_DISTANCE: float = 32.0
const OUTPOST_START_TIME: float = 240.0
const OUTPOST_MAX_COUNT: int = 2


func _native_forward_towers() -> Array[Node]:
	var towers: Array[Node] = []
	var p = GameState.get_player(team)
	if p == null or not is_instance_valid(_keep):
		return towers
	var home: Vector2 = _keep.world_position_2d()
	for building in p.buildings:
		if _is_ai_building(building) and not building.dead and building.is_defense() and building.world_position_2d().distance_to(home) >= OUTPOST_MIN_DISTANCE:
			towers.append(building)
	return towers


func _native_outpost_count() -> int:
	var count: int = _native_forward_towers().size()
	var p = GameState.get_player(team)
	if p == null or not is_instance_valid(_keep):
		return count
	for worker in p.units:
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build():
			continue
		var order: Dictionary = worker.pending_build_order_2d()
		if not order.is_empty() and StringName(order.id) == &"tower" and Vector2(order.position).distance_to(_keep.world_position_2d()) >= OUTPOST_MIN_DISTANCE:
			count += 1
	return count


func _refresh_native_outpost_losses() -> void:
	var active: Array[Vector2] = []
	for tower in _native_forward_towers():
		var at: Vector2 = tower.world_position_2d()
		active.append(at)
		_lost_outposts.erase(at)
	for at in _known_outposts:
		if not active.has(at) and not _lost_outposts.has(at):
			_lost_outposts[at] = {"lost": GameState.match_time, "retry": GameState.match_time + OUTPOST_RECAPTURE_DELAY}
	_known_outposts = active
	for point in _lost_outposts.keys():
		if GameState.match_time - float(_lost_outposts[point].lost) > OUTPOST_RECOVERY_MEMORY:
			_lost_outposts.erase(point)


# A cheap comparison, not a simulated battle. Health and sustained damage
# are weighted together; ranged units and finished towers gain modest value.
const NATIVE_OFFENSIVE_RATIOS := {
	&"dardanor": 1.05, &"mirgath": 0.85, &"verdant": 1.15,
	&"ashen": 0.80, &"sahanar": 1.25, &"granmar": 1.10,
	&"pirust": 1.20, &"houndar": 0.95,
}


func _native_combat_strength(actor: Node) -> float:
	if not is_instance_valid(actor) or actor.dead:
		return 0.0
	var damage: float = 0.0
	var interval: float = 1.0
	var reach: float = 0.0
	if actor.has_method("is_native_rts_unit"):
		if actor.can_build() or not actor.can_attack():
			return 0.0
		damage = float(actor.data.get("damage", 0))
		interval = actor._effective_attack_cooldown()
		reach = float(actor.data.get("attack_range", 0.0))
	elif actor.has_method("is_defense") and actor.is_defense() and not actor.under_construction:
		damage = float(actor.get_effective_damage())
		interval = float(actor.data.get("attack_cooldown", 1.0))
		reach = actor.get_effective_range()
	if damage <= 0.0:
		return 0.0
	return sqrt(maxf(0.0, float(actor.hp)) * damage / maxf(0.2, interval)) * (1.0 + clampf(reach - 2.0, 0.0, 8.0) * 0.035)


func _native_offensive_ratio() -> float:
	var p = GameState.get_player(team)
	if p == null:
		return 1.0
	return float(NATIVE_OFFENSIVE_RATIOS.get(p.faction_id, 1.0))


func _native_wave_estimate(attackers: Array[Node], objective: Vector2) -> Dictionary:
	var friendly: float = 0.0
	for actor in attackers:
		friendly += _native_combat_strength(actor)
	var hostile: float = 0.0
	var sources: Array[Vector3] = _native_recon_sources()
	var enemy: int = GameState.enemy_team_of(team)
	var enemies: Array[Node] = get_tree().get_nodes_in_group("team_%d" % enemy)
	enemies.append_array(get_tree().get_nodes_in_group("buildings_team_%d" % enemy))
	for actor in enemies:
		if not is_instance_valid(actor) or actor.dead:
			continue
		var at: Vector2 = actor.world_position_2d()
		if at.distance_to(objective) > 22.0 or not _native_recon_sees(at, sources):
			continue
		hostile += _native_combat_strength(actor)
	return {"friendly": friendly, "hostile": hostile, "required_ratio": _native_offensive_ratio()}


func _native_wave_is_viable(attackers: Array[Node], objective: Vector2) -> bool:
	var estimate: Dictionary = _native_wave_estimate(attackers, objective)
	return float(estimate.friendly) > 0.0 and float(estimate.friendly) >= float(estimate.hostile) * float(estimate.required_ratio)


const WAVE_RALLY_RADIUS: float = 12.0
const WAVE_RALLY_TIMEOUT: float = 35.0
const WAVE_RETREAT_RATIO: float = 0.60
const WAVE_OCCUPATION_SECONDS: float = 30.0
const WAVE_REINFORCEMENT_RADIUS: float = 12.0
const WAVE_REFORM_MIN_SIZE: int = 4
const WAVE_REFORM_LOSS_RATIO: float = 0.25
const WAVE_REFORM_MIN_LOSSES: int = 2
const RANGED_SCREEN_RADIUS: float = 6.0
const RANGED_SCREEN_PRESSURE: float = 0.55
const WAVE_FLANK_DISTANCE: float = 14.0
const WAVE_FLANK_MAX_UNITS: int = 24


func _native_wave_member(unit: Node) -> bool:
	if not unit.has_meta("ai_wave_objective") or _native_is_withdrawing(unit):
		return false
	if unit.has_meta("ai_wave_rally") or unit.state in [Unit.STATE_MOVE, Unit.STATE_ATTACK_MOVE, Unit.STATE_ATTACK]:
		return true
	# Arrival clears the unit's movement state, but not its assigned
	# attack-move destination. Keep the vanguard in the same offensive
	# until the remaining soldiers finish or the group retreats.
	return unit.state == Unit.STATE_IDLE and not unit.holding_position and not unit.patrol_active and unit.world_position_2d().distance_to(unit._attack_move_goal) <= 1.0


func _native_clear_wave(unit: Node) -> void:
	for key in ["ai_wave_objective", "ai_wave_rally", "ai_wave_deadline", "ai_wave_occupation_until", "ai_wave_cohort", "ai_wave_flank", "ai_wave_formation_size"]:
		if unit.has_meta(key):
			unit.remove_meta(key)


func _native_wave_center(units: Array[Node]) -> Vector2:
	var center := Vector2.ZERO
	for unit in units:
		center += unit.world_position_2d()
	return center / float(maxi(1, units.size()))


func _native_wave_rally(units: Array[Node], objective: Vector2) -> Vector2:
	var center: Vector2 = _native_wave_center(units)
	var spread: float = 0.0
	for unit in units:
		spread = maxf(spread, unit.world_position_2d().distance_to(center))
	if spread <= WAVE_RALLY_RADIUS:
		return Vector2.INF
	# Choose an accessible position behind the army center.
	var home: Vector2 = _keep.world_position_2d()
	var rear: Vector2 = (home - center).normalized()
	if rear == Vector2.ZERO:
		rear = (home - objective).normalized()
	for ideal in [center + rear * 6.0, center + rear * 12.0, home + (objective - home).normalized() * 8.0]:
		var cell: Vector2i = NavSystem.grid.world_to_cell(ideal)
		if not NavSystem.grid.is_cell_walkable(cell):
			continue
		var point: Vector2 = NavSystem.grid.cell_to_world(cell)
		var estimate: Dictionary = _native_wave_estimate(units, point)
		if float(estimate.hostile) > 0.0:
			continue
		var reachable: bool = true
		for unit in units:
			var path: Array[Vector2] = NavSystem.find_path_2d(unit.world_position_2d(), point)
			if path.is_empty() or path[-1].distance_to(point) > 1.0:
				reachable = false
				break
		if reachable:
			return point
	return Vector2.INF


func _native_next_wave_cohort() -> int:
	# Allocate relative to live assignments, so loading a match never
	# requires a separate counter and cannot collide with saved cohorts.
	var next_id: int = 1
	var player = GameState.get_player(team)
	if player != null:
		for actor in player.units:
			if _is_ai_unit(actor) and not actor.dead:
				next_id = maxi(next_id, int(actor.get_meta("ai_wave_cohort", 0)) + 1)
	return next_id


func _native_wave_local_force(units: Array[Node], objective: Vector2, center: Vector2) -> Array[Node]:
	var supported: Array[Node] = units.duplicate()
	var members: Dictionary = {}
	for unit in units:
		members[unit] = true
	var player = GameState.get_player(team)
	if player == null:
		return supported
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var candidates: Array = world.nearby_units_2d(center, WAVE_REINFORCEMENT_RADIUS) if is_instance_valid(world) else player.units
	for actor in candidates:
		if not _is_ai_unit(actor) or actor.dead or members.has(actor):
			continue
		if not _native_wave_member(actor) or actor.has_meta("ai_wave_rally") or actor.get_meta("ai_wave_objective", Vector2.INF) != objective:
			continue
		if actor.state not in [Unit.STATE_IDLE, Unit.STATE_ATTACK, Unit.STATE_ATTACK_MOVE] or not actor.can_attack():
			continue
		if actor.world_position_2d().distance_to(center) <= WAVE_REINFORCEMENT_RADIUS:
			supported.append(actor)
	return supported


func _native_flank_rally(units: Array[Node], objective: Vector2) -> Vector2:
	# A flank is an optional second approach to an established, viable
	# offensive, never a substitute for the first attack or recovery.
	if units.size() < WAVE_MIN_SECOND_FRONT or units.size() > WAVE_FLANK_MAX_UNITS or _lost_outposts.has(objective) or not NavSystem.is_ready_for_queries():
		return Vector2.INF
	var player = GameState.get_player(team)
	if player == null:
		return Vector2.INF
	var front: Array[Node] = []
	var staged: Array[Vector2] = []
	for actor in player.units:
		if not _is_ai_unit(actor) or actor.dead or units.has(actor) or not _native_wave_member(actor) or actor.get_meta("ai_wave_objective") != objective:
			continue
		if actor.has_meta("ai_wave_rally"):
			var assigned: Vector2 = actor.get_meta("ai_wave_rally")
			if not staged.has(assigned):
				staged.append(assigned)
		elif actor.can_attack() and not actor.can_build() and actor.world_position_2d().distance_to(objective) <= 22.0:
			front.append(actor)
	if front.size() < WAVE_MIN_SECOND_FRONT or not _native_wave_is_viable(front, objective):
		return Vector2.INF
	var approach: Vector2 = (_native_wave_center(front) - objective).normalized()
	if approach.is_zero_approx():
		return Vector2.INF
	var center: Vector2 = _native_wave_center(units)
	# Reinforcements already in contact should fight, not disengage.
	if center.distance_to(objective) <= 8.0:
		return Vector2.INF
	var sources: Array[Vector3] = _native_recon_sources()
	var candidates: Array[Vector2] = [objective + approach.orthogonal() * WAVE_FLANK_DISTANCE, objective - approach.orthogonal() * WAVE_FLANK_DISTANCE]
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return center.distance_squared_to(a) < center.distance_squared_to(b)
	)
	for ideal in candidates:
		var cell: Vector2i = NavSystem.grid.world_to_cell(ideal)
		if not NavSystem.grid.is_cell_walkable(cell):
			continue
		var point: Vector2 = NavSystem.grid.cell_to_world(cell)
		if not _native_recon_sees(point, sources) or _native_site_threatened_2d(point, sources, 8.0):
			continue
		var occupied: bool = false
		for assigned in staged:
			if point.distance_to(assigned) < 8.0:
				occupied = true
				break
		if occupied:
			continue
		var approach_path: Array[Vector2] = NavSystem.find_path_2d(point, objective)
		if approach_path.is_empty() or approach_path[-1].distance_to(objective) > 8.0:
			continue
		# Check the actual formation slots, not merely a route to its
		# center. Do not route the staging march through the objective.
		var slots: Array[Vector2] = CommandBus.native_formation_destinations(units, point, &"compact")
		var reachable: bool = slots.size() == units.size()
		for i in range(units.size()):
			if not reachable:
				break
			var at: Vector2 = units[i].world_position_2d()
			var slot: Vector2 = slots[i]
			if slot.distance_to(point) > 8.0 or not _native_recon_sees(slot, sources) or _native_site_threatened_2d(slot, sources, 6.0):
				reachable = false
				break
			var path: Array[Vector2] = NavSystem.find_path_2d(at, slot)
			if path.is_empty() or path[-1].distance_to(slot) > 1.0:
				reachable = false
				break
			var previous: Vector2 = at
			var travel: float = 0.0
			for waypoint in path:
				if Geometry2D.get_closest_point_to_segment(objective, previous, waypoint).distance_to(objective) < 6.0:
					reachable = false
					break
				travel += previous.distance_to(waypoint)
				previous = waypoint
			if not reachable or travel > at.distance_to(objective) + 24.0:
				reachable = false
				break
		if reachable:
			return point
	return Vector2.INF


func _native_begin_wave(units: Array[Node], objective: Vector2, allow_flank: bool = false) -> int:
	if units.is_empty() or not is_instance_valid(_keep) or not NavSystem.is_ready_for_queries():
		return 0
	var rally: Vector2 = _native_flank_rally(units, objective) if allow_flank else Vector2.INF
	var flanking: bool = rally.is_finite()
	if not flanking:
		rally = _native_wave_rally(units, objective)
	if not rally.is_finite():
		var center: Vector2 = _native_wave_center(units)
		for unit in units:
			if unit.world_position_2d().distance_to(center) > WAVE_RALLY_RADIUS:
				return 0 # No safe assembly point; wait rather than send isolated troops.
	# Assemble compactly at a safe rally point, then deploy according to
	# the surviving roster and faction when actually launching the attack.
	var formation: StringName = &"compact" if rally.is_finite() else _native_wave_formation(units)
	var result: Dictionary = CommandBus.submit_native_2d(&"move" if rally.is_finite() else &"attack_move", team, units, null, rally if rally.is_finite() else objective, {"formation": String(formation)})
	var applied: int = int(result.get("applied", 0))
	if applied > 0:
		var cohort: int = _native_next_wave_cohort()
		for unit in units:
			_native_clear_wave(unit)
			unit.set_meta("ai_wave_objective", objective)
			unit.set_meta("ai_wave_cohort", cohort)
			unit.set_meta("ai_wave_formation_size", applied)
			if rally.is_finite():
				unit.set_meta("ai_wave_rally", rally)
				unit.set_meta("ai_wave_deadline", GameState.match_time + WAVE_RALLY_TIMEOUT)
				if flanking:
					unit.set_meta("ai_wave_flank", true)
	return applied


func _native_withdraw_wave(units: Array[Node]) -> int:
	var count: int = 0
	for unit in units:
		var anchor: Vector2 = _native_retreat_anchor(unit)
		var direction: Vector2 = (unit.world_position_2d() - anchor).normalized()
		if direction == Vector2.ZERO:
			direction = Vector2.RIGHT
		var goal: Vector2 = anchor + direction * 7.0
		var path: Array[Vector2] = NavSystem.find_path_2d(unit.world_position_2d(), goal)
		if path.is_empty() or path[-1].distance_to(anchor) > 12.0:
			continue
		var result: Dictionary = CommandBus.submit_native_2d(&"move", team, [unit], null, path[-1])
		if int(result.get("applied", 0)) > 0:
			_native_clear_wave(unit)
			var travel: float = unit.world_position_2d().distance_to(path[-1]) / maxf(0.5, unit.get_effective_move_speed())
			unit.set_meta("ai_withdraw_until", GameState.match_time + clampf(travel + 8.0, 12.0, 60.0))
			count += 1
	return count


func _native_hold_recovered_site(units: Array[Node], objective: Vector2) -> bool:
	# Maintain military support for rebuilding a destroyed post, but
	# never hold a force indefinitely when construction is impossible.
	if not _lost_outposts.has(objective):
		return false
	var support: int = 0
	for unit in units:
		if not unit.dead and unit.can_attack() and not unit.can_build() and unit.world_position_2d().distance_to(objective) <= 16.0:
			support += 1
	if support < 3:
		return false
	var deadline: float = INF
	for unit in units:
		if unit.has_meta("ai_wave_occupation_until"):
			deadline = minf(deadline, float(unit.get_meta("ai_wave_occupation_until")))
	if not is_finite(deadline):
		deadline = GameState.match_time + WAVE_OCCUPATION_SECONDS
		for unit in units:
			unit.set_meta("ai_wave_occupation_until", deadline)
	# Preserve the original deadline even if idle troops briefly fight.
	return GameState.match_time < deadline


func _native_foot_ranged(actor: Node) -> bool:
	return _is_ai_unit(actor) and not actor.dead and actor.can_attack() and not actor.can_build() and not actor.is_hero() and actor.get_archetype() == FactionDB.ARCH_RANGED and float(actor.data.get("attack_range", 0.0)) >= 4.0 and not actor._can_fire_while_attack_moving()


func _native_ranged_exposed(unit: Node, sources: Array[Vector3]) -> bool:
	if not _native_foot_ranged(unit) or not _native_wave_member(unit) or unit.has_meta("ai_wave_rally") or _native_is_guard(unit) or unit._is_hard_disabled():
		return false
	var origin: Vector2 = unit.world_position_2d()
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var neighbors: Array = world.nearby_units_2d(origin, RANGED_SCREEN_RADIUS) if is_instance_valid(world) else get_tree().get_nodes_in_group("units")
	var screen: Array[Node] = []
	var threats: Array[Node] = []
	var firepower: float = _native_combat_strength(unit)
	for actor in neighbors:
		if not is_instance_valid(actor) or actor == unit or actor.dead or not actor.can_attack() or actor.can_build() or actor._is_hard_disabled():
			continue
		var at: Vector2 = actor.world_position_2d()
		if at.distance_to(origin) > RANGED_SCREEN_RADIUS:
			continue
		var reach: float = float(actor.data.get("attack_range", 0.0))
		if actor.team == team:
			if _native_is_withdrawing(actor) or actor.has_meta("ai_wave_rally"):
				continue
			if reach < 4.0 and not actor.is_hero():
				screen.append(actor)
			elif reach >= 4.0:
				firepower += _native_combat_strength(actor)
		elif actor.team == GameState.enemy_team_of(team) and reach < 4.0 and at.distance_to(origin) <= minf(3.5, reach + 1.25) and _native_recon_sees(at, sources):
			threats.append(actor)
	var pressure: float = 0.0
	for foe in threats:
		var at: Vector2 = foe.world_position_2d()
		var direction: Vector2 = (at - origin).normalized()
		var covered: bool = false
		for ally in screen:
			var ally_at: Vector2 = ally.world_position_2d()
			# A soldier behind the archer or pursuing a different distant
			# target is not an effective screen against this attacker.
			if ally.state == Unit.STATE_ATTACK and is_instance_valid(ally.target) and ally.target == foe and ally._combat_distance_to_2d(foe, ally_at) <= float(ally.data.attack_range):
				covered = true
			elif (ally_at - origin).dot(direction) > 0.25 and Geometry2D.get_closest_point_to_segment(ally_at, origin, at).distance_to(ally_at) <= 1.5:
				covered = true
			if covered:
				break
		if not covered:
			pressure += _native_combat_strength(foe)
	# Do not flee a lone weak enemy against a strong firing line.
	# This is a decision threshold, never a damage or defense modifier.
	return pressure > 0.0 and pressure >= firepower * RANGED_SCREEN_PRESSURE


func _native_withdraw_exposed_ranged(units: Array[Node]) -> int:
	var sources: Array[Vector3] = _native_recon_sources()
	var exposed: Array[Node] = []
	# Evaluate the whole local situation before changing any orders.
	for unit in units:
		if _native_ranged_exposed(unit, sources):
			exposed.append(unit)
	return _native_withdraw_wave(exposed) if not exposed.is_empty() else 0


func _native_reform_wave(units: Array[Node], objective: Vector2, center: Vector2, hostile: float) -> int:
	# Repack vacant formation slots after substantial attrition, but
	# only between engagements. Never reset a soldier's active attack.
	if units.size() < 2 or hostile > 0.0 or center.distance_to(objective) <= WAVE_RALLY_RADIUS or _lost_outposts.has(objective):
		return 0
	var previous_size: int = 0
	var marching: bool = false
	for unit in units:
		if unit.state not in [Unit.STATE_IDLE, Unit.STATE_ATTACK_MOVE] or unit._is_hard_disabled() or unit.holding_position or unit.patrol_active:
			return 0
		if unit.world_position_2d().distance_to(center) > WAVE_RALLY_RADIUS:
			return 0
		previous_size = maxi(previous_size, int(unit.get_meta("ai_wave_formation_size", 0)))
		marching = marching or unit.state == Unit.STATE_ATTACK_MOVE
	# A legacy save without formation size keeps its original orders.
	if not marching or previous_size < WAVE_REFORM_MIN_SIZE:
		return 0
	var losses: int = previous_size - units.size()
	if losses < maxi(WAVE_REFORM_MIN_LOSSES, ceili(float(previous_size) * WAVE_REFORM_LOSS_RATIO)):
		return 0
	var formation: StringName = _native_wave_formation(units)
	var slots: Array[Vector2] = CommandBus.native_formation_destinations(units, objective, formation)
	if slots.size() != units.size():
		return 0
	for i in range(units.size()):
		if not slots[i].is_finite():
			return 0
		var path: Array[Vector2] = NavSystem.find_path_2d(units[i].world_position_2d(), slots[i])
		if path.is_empty() or path[-1].distance_to(slots[i]) > 1.0:
			return 0
	var result: Dictionary = CommandBus.submit_native_2d(&"attack_move", team, units, null, objective, {"formation": String(formation)})
	var applied: int = int(result.get("applied", 0))
	if applied == units.size():
		# Count only future casualties against the refreshed formation.
		# The cohort, objective and faction doctrine stay intact.
		for unit in units:
			unit.set_meta("ai_wave_formation_size", units.size())
	return applied


func _manage_native_waves() -> int:
	if not native_2d or not is_instance_valid(_keep) or _keep.dead or not NavSystem.is_ready_for_queries():
		return 0
	var p = GameState.get_player(team)
	if p == null:
		return 0
	var groups: Dictionary = {}
	for unit in p.units:
		if not _is_ai_unit(unit) or unit.dead or not unit.has_meta("ai_wave_objective"):
			continue
		if not _native_wave_member(unit):
			_native_clear_wave(unit)
			continue
		var objective: Vector2 = unit.get_meta("ai_wave_objective")
		var rally: Vector2 = unit.get_meta("ai_wave_rally", Vector2.INF)
		# Old snapshots have no cohort and keep their original grouping.
		# New waves to the same objective retain independent orders.
		var key: Array = [objective, rally, int(unit.get_meta("ai_wave_cohort", 0))]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(unit)
	var changed: int = 0
	for key in groups:
		var units: Array[Node] = []
		units.assign(groups[key])
		var objective: Vector2 = key[0]
		var rally: Vector2 = key[1]
		var center: Vector2 = _native_wave_center(units)
		var local_force: Array[Node] = units if rally.is_finite() else _native_wave_local_force(units, objective, center)
		var local: Dictionary = _native_wave_estimate(local_force, center)
		if float(local.hostile) > 0.0 and float(local.friendly) < float(local.hostile) * WAVE_RETREAT_RATIO * float(local.required_ratio):
			changed += _native_withdraw_wave(units)
			continue
		if not rally.is_finite():
			# Only exposed foot archers fall back; surviving infantry and
			# mounted skirmishers retain their own offensive assignment.
			if float(local.hostile) > 0.0:
				var extracted: int = _native_withdraw_exposed_ranged(units)
				if extracted > 0:
					changed += extracted
					continue
			var reformed: int = _native_reform_wave(units, objective, center, float(local.hostile))
			if reformed > 0:
				changed += reformed
				continue
			var active: bool = false
			for unit in units:
				if unit.state != Unit.STATE_IDLE:
					active = true
					break
			if not active and not _native_hold_recovered_site(units, objective):
				# Release the whole completed wave together. Early arrivals
				# cannot be reassigned to a different wave or garrison.
				for unit in units:
					_native_clear_wave(unit)
				changed += units.size()
			continue
		var ready: bool = true
		var expired: bool = false
		for unit in units:
			if unit.world_position_2d().distance_to(rally) > WAVE_RALLY_RADIUS or unit.state == Unit.STATE_ATTACK:
				ready = false
			# Flanking soldiers must actually reach their assigned lateral
			# formation slots before issuing the final attack order.
			if bool(unit.get_meta("ai_wave_flank", false)) and (unit.state != Unit.STATE_IDLE or unit.world_position_2d().distance_to(unit.move_target) > 1.0):
				ready = false
			if GameState.match_time >= float(unit.get_meta("ai_wave_deadline", 0.0)):
				expired = true
		if ready and _native_wave_is_viable(units, objective):
			var formation: StringName = _native_wave_formation(units)
			var result: Dictionary = CommandBus.submit_native_2d(&"attack_move", team, units, null, objective, {"formation": String(formation)})
			if int(result.get("applied", 0)) > 0:
				for unit in units:
					unit.remove_meta("ai_wave_rally")
					unit.remove_meta("ai_wave_deadline")
					unit.set_meta("ai_wave_formation_size", int(result.get("applied", 0)))
					if unit.has_meta("ai_wave_flank"):
						unit.remove_meta("ai_wave_flank")
				changed += int(result.get("applied", 0))
		elif expired:
			for unit in units:
				_native_clear_wave(unit)
				if unit.state == Unit.STATE_MOVE:
					CommandBus.submit_native_2d(&"stop", team, [unit])
			changed += units.size()
	return changed


func _native_recovery_objective(attackers: Array[Node]) -> Vector2:
	if attackers.size() < 3 or not is_instance_valid(_keep):
		return Vector2.INF
	var center := Vector2.ZERO
	for unit in attackers:
		center += unit.world_position_2d()
	center /= float(attackers.size())
	var best: Vector2 = Vector2.INF
	var score: float = INF
	var claimed: Dictionary = {}
	var player = GameState.get_player(team)
	if player != null:
		for unit in player.units:
			if _is_ai_unit(unit) and not unit.dead and _native_wave_member(unit) and not attackers.has(unit):
				claimed[unit.get_meta("ai_wave_objective")] = true
	for point in _lost_outposts:
		if claimed.has(point):
			continue
		var entry: Dictionary = _lost_outposts[point]
		if GameState.match_time < float(entry.retry) or GameState.match_time - float(entry.lost) > OUTPOST_RECOVERY_MEMORY:
			continue
		var at: Vector2 = point
		var path: Array[Vector2] = NavSystem.find_path_2d(center, at)
		if path.is_empty() or path[-1].distance_to(at) > 3.0:
			continue
		var distance: float = center.distance_to(at)
		if distance < score:
			best = at
			score = distance
	return best


func _native_site_threatened_2d(at: Vector2, sources: Array[Vector3], mobile_radius: float) -> bool:
	# Territorial security is based on observed military threats. A
	# finished enemy tower can deny a position even with no infantry
	# nearby. Use its current upgraded range, matching tower attacks.
	var enemy: int = GameState.enemy_team_of(team)
	for foe in get_tree().get_nodes_in_group("team_%d" % enemy):
		if not is_instance_valid(foe) or foe.dead or not foe.can_attack():
			continue
		var point: Vector2 = foe.world_position_2d()
		if point.distance_to(at) < mobile_radius and _native_recon_sees(point, sources):
			return true
	for tower in get_tree().get_nodes_in_group("buildings_team_%d" % enemy):
		if not is_instance_valid(tower) or tower.dead or tower.under_construction or not tower.is_defense():
			continue
		if tower.get_effective_damage() <= 0:
			continue
		var point: Vector2 = tower.world_position_2d()
		if point.distance_to(at) < tower.get_effective_range() and _native_recon_sees(point, sources):
			return true
	return false


func _native_rebuild_site(builder: Node) -> Variant:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var p = GameState.get_player(team)
	if world == null or p == null:
		return null
	var sources: Array[Vector3] = _native_recon_sources()
	var towers: Array[Node] = _native_forward_towers()
	for point in _lost_outposts:
		var at: Vector2 = point
		if GameState.match_time - float(_lost_outposts[point].lost) < OUTPOST_RECAPTURE_DELAY or not _native_recon_sees(at, sources):
			continue
		if not world.can_place_2d(&"tower", team, at, builder):
			continue
		var separated: bool = true
		for tower in towers:
			if tower.world_position_2d().distance_to(at) < 18.0:
				separated = false
				break
		if not separated:
			continue
		var support: int = 0
		for unit in p.units:
			if _is_ai_unit(unit) and not unit.dead and not unit.can_build() and unit.can_attack() and not _native_is_withdrawing(unit) and unit.world_position_2d().distance_to(at) <= 16.0:
				support += 1
		if support < 3:
			continue
		if _native_site_threatened_2d(at, sources, 12.0):
			continue
		var path: Array[Vector2] = NavSystem.find_path_2d(builder.world_position_2d(), at)
		if not path.is_empty() and path[-1].distance_to(at) <= 0.5:
			return at
	return null


func _native_outpost_site(builder: Node) -> Variant:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var enemy_keep: Node2D = _human_native_keep()
	if world == null or not is_instance_valid(_keep) or enemy_keep == null:
		return null
	var p = GameState.get_player(team)
	var home: Vector2 = _keep.world_position_2d()
	var enemy_at: Vector2 = enemy_keep.world_position_2d()
	var forward: Vector2 = (enemy_at - home).normalized()
	var sources: Array[Vector3] = _native_recon_sources()
	var towers: Array[Node] = _native_forward_towers()
	var best: Variant = null
	var best_score: float = -INF
	var shortages: Array[StringName] = []
	var known_deposits: Array[Dictionary] = []
	var angles: Array[float] = [0.0, -25.0, 25.0, -50.0, 50.0]
	if GameState.match_time >= REALM_RESOURCE_EXPANSION_START_2D:
		known_deposits = _native_observed_deposits_2d(sources)
		shortages = _native_supply_pressure_2d(p, home, known_deposits)
		if not shortages.is_empty():
			# Consider flanks as well as the original offensive corridor.
			angles.append_array([-90.0, 90.0, -135.0, 135.0, 180.0])
	for distance in [36.0, 42.0, 48.0]:
		for angle in angles:
			var at: Vector2 = home + forward.rotated(deg_to_rad(angle)) * distance
			if at.distance_to(enemy_at) < 24.0 or not _native_recon_sees(at, sources):
				continue
			if not world.can_place_2d(&"tower", team, at, builder):
				continue
			var separated: bool = true
			for tower in towers:
				if tower.world_position_2d().distance_to(at) < 18.0:
					separated = false
					break
			if not separated:
				continue
			var support: int = 0
			for unit in p.units:
				if _is_ai_unit(unit) and not unit.dead and not unit.can_build() and unit.can_attack() and not _native_is_withdrawing(unit) and unit.world_position_2d().distance_to(at) <= 16.0:
					support += 1
			if support < 3:
				continue
			if _native_site_threatened_2d(at, sources, 12.0):
				continue
			var path: Array[Vector2] = NavSystem.find_path_2d(builder.world_position_2d(), at)
			if path.is_empty() or path[-1].distance_to(at) > 0.5:
				continue
			var score: float = distance + float(support) * 3.0 - absf(angle) * 0.15
			var supply_score: int = _native_outpost_supply_value_2d(at, home, known_deposits, shortages)
			# Flank candidates only qualify if they secure needed resources.
			if absf(angle) > 50.0 and supply_score == 0:
				continue
			score += minf(float(supply_score), 160.0) * 0.20
			if score > best_score:
				best_score = score
				best = at
	return best


func _try_native_outpost() -> bool:
	if not native_2d or GameState.match_time < OUTPOST_START_TIME or not is_instance_valid(_keep) or _keep.dead:
		return false
	if _native_outpost_count() >= OUTPOST_MAX_COUNT or _native_pending_count(GameState.get_player(team), &"tower") > 0 or _native_base_threat() != null:
		return false
	var p = GameState.get_player(team)
	var producer_ready: bool = false
	for building in p.buildings:
		if _is_ai_building(building) and not building.dead and not building.under_construction and building.is_producer():
			producer_ready = true
			break
	if not producer_ready:
		return false
	var cost: int = int(FactionDB.building(&"tower").get("cost", 0))
	if not _can_afford_development(cost + 150):
		return false
	for worker in p.units:
		if not _is_ai_unit(worker) or worker.dead or worker.state != Unit.STATE_IDLE or not worker.can_build() or not worker.can_build_structure(&"tower") or _native_worker_evacuating(worker):
			continue
		var at: Variant = _native_rebuild_site(worker)
		if at == null:
			at = _native_outpost_site(worker)
		if at == null:
			continue
		var result: Dictionary = CommandBus.submit_native_2d(&"build_structure", team, [worker], null, at, {"building_id": "tower"})
		return int(result.get("applied", 0)) > 0
	return false


const OUTPOST_DEVELOPMENT_RADIUS: float = 14.0
const OUTPOST_DEVELOPMENT_TIME: float = 300.0


func _native_outpost_is_protected(tower: Node) -> bool:
	if not is_instance_valid(tower) or tower.dead or tower.under_construction or tower.hp < tower.max_hp * 0.6:
		return false
	var at: Vector2 = tower.world_position_2d()
	var p = GameState.get_player(team)
	if p == null:
		return false
	var guards: int = 0
	for unit in p.units:
		if not _is_ai_unit(unit) or unit.dead or not _native_is_guard(unit):
			continue
		if unit.get_meta("ai_guard_site") == at and unit.world_position_2d().distance_to(at) <= 10.0 and float(unit.hp) >= float(unit.max_hp) * 0.5:
			guards += 1
	if guards < 2:
		return false
	var sources: Array[Vector3] = _native_recon_sources()
	return not _native_site_threatened_2d(at, sources, 16.0)


func _native_harvest_site_safe(source: Node) -> bool:
	return is_instance_valid(source) and _native_economic_point_safe_2d(source.world_position_2d())


func _native_economic_point_safe_2d(at: Vector2) -> bool:
	if not is_instance_valid(_keep) or _keep.dead:
		return false
	if at.distance_to(_keep.world_position_2d()) < OUTPOST_MIN_DISTANCE:
		return true
	for tower in _native_forward_towers():
		if tower.world_position_2d().distance_to(at) <= OUTPOST_DEVELOPMENT_RADIUS and _native_outpost_is_protected(tower):
			return true
	return false


func _native_observed_deposits_2d(vision: Array[Vector3]) -> Array[Dictionary]:
	var deposits: Array[Dictionary] = []
	for prop in get_tree().get_nodes_in_group("natural_resources_2d"):
		if not is_instance_valid(prop) or not prop.is_harvest_source():
			continue
		var at: Vector2 = prop.world_position_2d()
		if _native_recon_sees(at, vision):
			deposits.append({"at": at, "resource": prop.resource_kind_2d(), "remaining": int(prop.resource_remaining)})
	return deposits


func _native_supply_pressure_2d(player: Object, home: Vector2, deposits: Array[Dictionary]) -> Array[StringName]:
	var local := {&"wood": 0, &"stone": 0}
	for deposit in deposits:
		var at: Vector2 = deposit.at
		var resource: StringName = StringName(deposit.resource)
		if local.has(resource) and at.distance_to(home) < OUTPOST_MIN_DISTANCE:
			local[resource] += maxi(0, int(deposit.remaining))
	var shortages: Array[StringName] = []
	for resource in [&"wood", &"stone"]:
		var target: int = int(REALM_MATERIAL_TARGETS_2D[resource])
		if int(player.get(String(resource))) < target and int(local[resource]) < target * 2:
			shortages.append(resource)
	return shortages


func _native_outpost_supply_value_2d(site: Vector2, home: Vector2, deposits: Array[Dictionary], wanted: Array[StringName]) -> int:
	var value: int = 0
	for deposit in deposits:
		var at: Vector2 = deposit.at
		if StringName(deposit.resource) in wanted and at.distance_to(home) >= OUTPOST_MIN_DISTANCE and at.distance_to(site) <= REALM_OUTPOST_RESOURCE_RADIUS_2D:
			value += maxi(0, int(deposit.remaining))
	return value


func _refresh_native_logistics_access_2d() -> void:
	# Derived from current military protection; no saved flag can reopen
	# an abandoned warehouse. Recompute once per strategic decision.
	if not native_2d:
		return
	var player = GameState.get_player(team)
	if player == null:
		return
	for building in player.buildings:
		if _is_ai_building(building) and not building.dead and building.building_id == &"warehouse":
			building.set_meta("ai_logistics_closed", not _native_economic_point_safe_2d(building.world_position_2d()))


func _try_native_logistics_outpost_2d() -> bool:
	if not native_2d or GameState.match_time < REALM_LOGISTICS_START_2D or not is_instance_valid(_keep) or _keep.dead or not GameState.match_active:
		return false
	var player = GameState.get_player(team)
	if player == null or _native_base_threat() != null or _native_housing_needed_2d(player) or _native_realm_project_pending_2d(player):
		return false
	var reserved: Dictionary = _native_reserved_materials_2d(player)
	var costs: Dictionary = FactionDB.building(&"warehouse").get("materials", {})
	if player.wood < int(reserved.wood) + int(costs.get("wood", 0)) + REALM_HOUSE_WOOD_RESERVE_2D or player.stone < int(reserved.stone) + int(costs.get("stone", 0)) + 4:
		return false
	if not GameState.building_cost_block_reason_2d(team, &"warehouse").is_empty():
		return false
	var home: Vector2 = _keep.world_position_2d()
	var deposits: Array[Dictionary] = _native_observed_deposits_2d(_native_recon_sources())
	var materials: Array[StringName] = [&"wood", &"stone"]
	var best_tower: Node
	var best_value: int = REALM_OUTPOST_MIN_STOCK_2D - 1
	for tower in _native_forward_towers():
		if not _native_outpost_is_protected(tower):
			continue
		var site: Vector2 = tower.world_position_2d()
		if _native_outpost_building_count(site, &"warehouse") > 0:
			continue
		var value: int = _native_outpost_supply_value_2d(site, home, deposits, materials)
		if value > best_value:
			best_value = value
			best_tower = tower
	if best_tower == null:
		return false
	var builder: Node = _native_realm_builder_2d(player)
	if builder == null:
		return false
	var at: Variant = _native_outpost_development_site(best_tower, builder, &"warehouse")
	if at == null:
		return false
	var result: Dictionary = CommandBus.submit_native_2d(&"build_structure", team, [builder], null, at, {"building_id": "warehouse"})
	return int(result.get("applied", 0)) > 0


func _native_outpost_building_count(site: Vector2, id: StringName, finished_only: bool = false) -> int:
	var p = GameState.get_player(team)
	if p == null:
		return 0
	var count: int = 0
	for building in p.buildings:
		if not _is_ai_building(building) or building.dead or building.world_position_2d().distance_to(site) > OUTPOST_DEVELOPMENT_RADIUS:
			continue
		var matches: bool = building.get_building_id() == id or (id == &"barracks" and building.is_producer())
		if matches and (not finished_only or not building.under_construction):
			count += 1
	if finished_only:
		return count
	for worker in p.units:
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build():
			continue
		var order: Dictionary = worker.pending_build_order_2d()
		if not order.is_empty() and StringName(order.id) == id and Vector2(order.position).distance_to(site) <= OUTPOST_DEVELOPMENT_RADIUS:
			count += 1
	return count


func _native_outpost_development_site(tower: Node, builder: Node, id: StringName) -> Variant:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null or not is_instance_valid(_keep):
		return null
	var site: Vector2 = tower.world_position_2d()
	var rear: Vector2 = (_keep.world_position_2d() - site).normalized()
	var sources: Array[Vector3] = _native_recon_sources()
	for distance in [8.0, 11.0, 13.0]:
		for angle in [0.0, -35.0, 35.0, -70.0, 70.0]:
			var at: Vector2 = site + rear.rotated(deg_to_rad(angle)) * distance
			if at.distance_to(_keep.world_position_2d()) < OUTPOST_MIN_DISTANCE:
				continue
			if not _native_recon_sees(at, sources) or not world.can_place_2d(id, team, at, builder):
				continue
			var path: Array[Vector2] = NavSystem.find_path_2d(builder.world_position_2d(), at)
			if not path.is_empty() and path[-1].distance_to(at) <= 0.5:
				return at
	return null


func _try_native_outpost_development() -> bool:
	if not native_2d or GameState.match_time < OUTPOST_DEVELOPMENT_TIME or not is_instance_valid(_keep) or _keep.dead or _native_base_threat() != null:
		return false
	var p = GameState.get_player(team)
	if p == null:
		return false
	for tower in _native_forward_towers():
		if not _native_outpost_is_protected(tower):
			continue
		var site: Vector2 = tower.world_position_2d()
		var id: StringName = &"farm"
		if _native_outpost_building_count(site, id) > 0:
			if GameState.match_time < 360.0 or _native_outpost_building_count(site, id, true) == 0 or _native_outpost_building_count(site, &"barracks") > 0:
				continue
			id = &"barracks"
		var cost: int = int(FactionDB.building(id).get("cost", 0))
		if not _can_afford_development(cost + 150):
			continue
		var builder: Node
		var nearest: float = INF
		for worker in p.units:
			if not _is_ai_unit(worker) or worker.dead or not worker.can_build() or not worker.can_build_structure(id) or worker.state != Unit.STATE_IDLE or _native_worker_evacuating(worker):
				continue
			var distance: float = worker.world_position_2d().distance_to(site)
			if distance < nearest:
				builder = worker
				nearest = distance
		if builder == null:
			continue
		var at: Variant = _native_outpost_development_site(tower, builder, id)
		if at == null:
			continue
		var result: Dictionary = CommandBus.submit_native_2d(&"build_structure", team, [builder], null, at, {"building_id": String(id)})
		if int(result.get("applied", 0)) > 0:
			return true
	return false


func _native_worker_evacuating(worker: Node) -> bool:
	return worker.has_meta("ai_evac_until")


func _native_worker_threat(at: Vector2, threats: Array[Vector2]) -> bool:
	for point in threats:
		if at.distance_to(point) < 9.0:
			return true
	return false


func _native_worker_shelter(worker: Node, threats: Array[Vector2]) -> Vector2:
	var home: Vector2 = _keep.world_position_2d()
	var start: Vector2 = worker.world_position_2d()
	var best: Vector2 = Vector2.INF
	var score: float = INF
	for radius in [6.0, 9.0, 12.0]:
		for i in range(12):
			var candidate: Vector2 = home + Vector2.RIGHT.rotated(TAU * float(i) / 12.0) * radius
			if _native_worker_threat(candidate, threats):
				continue
			if not NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(candidate)):
				continue
			var path: Array[Vector2] = NavSystem.find_path_2d(start, candidate)
			if path.is_empty() or path[-1].distance_to(candidate) > 0.5:
				continue
			var distance: float = start.distance_to(candidate)
			if distance < score:
				best = candidate
				score = distance
	return best


func _manage_native_worker_evacuation() -> int:
	if not native_2d or not is_instance_valid(_keep) or _keep.dead or not NavSystem.is_ready_for_queries():
		return 0
	var p = GameState.get_player(team)
	if p == null:
		return 0
	_refresh_native_logistics_access_2d()
	var sources: Array[Vector3] = _native_recon_sources()
	var threats: Array[Vector2] = []
	for foe in get_tree().get_nodes_in_group("team_%d" % GameState.enemy_team_of(team)):
		if is_instance_valid(foe) and not foe.dead and foe.can_attack() and _native_recon_sees(foe.world_position_2d(), sources):
			threats.append(foe.world_position_2d())
	var count: int = 0
	for worker in p.units:
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build():
			continue
		var at: Vector2 = worker.world_position_2d()
		var danger: bool = _native_worker_threat(at, threats)
		var exposed_job: bool = false
		if worker.state == Unit.STATE_HARVEST and is_instance_valid(worker._harvest_target):
			exposed_job = not _native_harvest_site_safe(worker._harvest_target) or _native_worker_threat(worker._harvest_target.world_position_2d(), threats)
		elif worker.state == Unit.STATE_BUILD:
			var order: Dictionary = worker.pending_build_order_2d()
			if not order.is_empty():
				exposed_job = _native_worker_threat(order.position, threats)
				if StringName(order.id) == &"warehouse" and not _native_economic_point_safe_2d(Vector2(order.position)):
					exposed_job = true
			elif is_instance_valid(worker._build_spawned) and worker._build_spawned.building_id == &"warehouse":
				exposed_job = not _native_harvest_site_safe(worker._build_spawned) or _native_worker_threat(worker._build_spawned.world_position_2d(), threats)
		elif worker.state == Unit.STATE_REPAIR and is_instance_valid(worker._repair_target):
			exposed_job = _native_worker_threat(worker._repair_target.world_position_2d(), threats)
		if _native_worker_evacuating(worker):
			if not danger and GameState.match_time >= float(worker.get_meta("ai_evac_until")) and worker.state != Unit.STATE_MOVE:
				worker.remove_meta("ai_evac_until")
			elif not danger or (worker.state == Unit.STATE_MOVE and not _native_worker_threat(worker.move_target, threats)):
				continue
		if not danger and not exposed_job:
			continue
		var refuge: Vector2 = _native_worker_shelter(worker, threats)
		if not refuge.is_finite():
			continue
		var result: Dictionary = CommandBus.submit_native_2d(&"move", team, [worker], null, refuge)
		if int(result.get("applied", 0)) > 0:
			worker.set_meta("ai_evac_until", GameState.match_time + 12.0)
			count += 1
	return count


func _native_is_guard(unit: Node) -> bool:
	return unit.has_meta("ai_guard_site")


func _native_guard_sites() -> Array[Vector2]:
	var sites: Array[Vector2] = []
	for tower in _native_forward_towers():
		sites.append(tower.world_position_2d())
	var p = GameState.get_player(team)
	if p == null or not is_instance_valid(_keep):
		return sites
	var home: Vector2 = _keep.world_position_2d()
	for worker in p.units:
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build():
			continue
		var order: Dictionary = worker.pending_build_order_2d()
		if not order.is_empty() and StringName(order.id) == &"tower" and Vector2(order.position).distance_to(home) >= OUTPOST_MIN_DISTANCE:
			var point: Vector2 = order.position
			if not sites.has(point):
				sites.append(point)
	return sites


func _native_guard_goal(unit: Node, site: Vector2, used: Array[Vector2]) -> Vector2:
	var enemy_keep: Node2D = _human_native_keep()
	var forward: Vector2 = (enemy_keep.world_position_2d() - site).normalized() if enemy_keep != null else Vector2.UP
	var best: Vector2 = Vector2.INF
	var score: float = INF
	for i in range(12):
		var ideal: Vector2 = site + forward.rotated(TAU * float(i) / 12.0) * 5.5
		var cell: Vector2i = NavSystem.grid.world_to_cell(ideal)
		if not NavSystem.grid.is_cell_walkable(cell):
			continue
		var point: Vector2 = NavSystem.grid.cell_to_world(cell)
		var clear: bool = true
		for other in used:
			if point.distance_to(other) < 2.0:
				clear = false
				break
		if not clear:
			continue
		var distance: float = unit.world_position_2d().distance_to(point)
		var value: float = distance - forward.dot((point - site).normalized()) * 2.0
		if value >= score:
			continue
		var path: Array[Vector2] = NavSystem.find_path_2d(unit.world_position_2d(), point)
		if path.is_empty() or not path[-1].is_equal_approx(point):
			continue
		best = point
		score = value
	return best


func _manage_native_garrisons() -> int:
	if not native_2d or not NavSystem.is_ready_for_queries():
		return 0
	var p = GameState.get_player(team)
	if p == null:
		return 0
	var sites: Array[Vector2] = _native_guard_sites()
	var available: Array[Node] = []
	var assigned: Dictionary = {}
	var goals: Dictionary = {}
	for unit in p.units:
		if not _is_ai_unit(unit) or unit.dead or unit.can_build() or not unit.can_attack():
			continue
		if _native_is_guard(unit):
			var site: Vector2 = unit.get_meta("ai_guard_site")
			var goal: Vector2 = unit.get_meta("ai_guard_goal", site)
			if not sites.has(site) or _native_is_withdrawing(unit):
				unit.remove_meta("ai_guard_site")
				unit.remove_meta("ai_guard_goal")
				if not _native_is_withdrawing(unit):
					CommandBus.submit_native_2d(&"stop", team, [unit])
			else:
				assigned[site] = int(assigned.get(site, 0)) + 1
				if not goals.has(site):
					goals[site] = []
				goals[site].append(goal)
				if unit.state == Unit.STATE_IDLE and not unit.holding_position:
					if unit.world_position_2d().distance_to(goal) <= 1.0:
						CommandBus.submit_native_2d(&"hold_position", team, [unit])
					else:
						CommandBus.submit_native_2d(&"move", team, [unit], null, goal)
				continue
		if unit.state in [Unit.STATE_IDLE, Unit.STATE_MOVE] and not unit.holding_position and not unit.patrol_active and not _native_is_scouting(unit) and not _native_is_withdrawing(unit) and not unit.is_hero() and not unit.has_meta("temporary_summon") and not _native_wave_member(unit) and float(unit.hp) >= float(unit.max_hp) * 0.5:
			available.append(unit)
	var count: int = 0
	for site in sites:
		var used: Array[Vector2] = []
		used.assign(goals.get(site, []))
		while int(assigned.get(site, 0)) < 2:
			var best: Node
			var distance: float = 18.0
			for unit in available:
				var d: float = unit.world_position_2d().distance_to(site)
				if d < distance:
					distance = d
					best = unit
			if best == null:
				break
			available.erase(best)
			var goal: Vector2 = _native_guard_goal(best, site, used)
			if not goal.is_finite():
				continue
			var result: Dictionary = CommandBus.submit_native_2d(&"move", team, [best], null, goal)
			if int(result.get("applied", 0)) == 0:
				continue
			best.set_meta("ai_guard_site", site)
			best.set_meta("ai_guard_goal", goal)
			used.append(goal)
			assigned[site] = int(assigned.get(site, 0)) + 1
			count += 1
	return count


func _native_retreat_anchor(unit: Node) -> Vector2:
	var home: Vector2 = _keep.world_position_2d()
	var at: Vector2 = unit.world_position_2d()
	var best: Vector2 = home
	var distance: float = at.distance_to(home)
	var sources: Array[Vector3] = _native_recon_sources()
	for tower in _native_forward_towers():
		if tower.under_construction or tower.hp < tower.max_hp * 0.6:
			continue
		var point: Vector2 = tower.world_position_2d()
		if at.distance_to(point) >= distance or at.distance_to(point) > 26.0:
			continue
		if not _native_site_threatened_2d(point, sources, 10.0):
			distance = at.distance_to(point)
			best = point
	return best


func _native_is_withdrawing(unit: Node) -> bool:
	return float(unit.get_meta("ai_withdraw_until", -1.0)) > GameState.match_time


func _native_wave_attackers(available: Array[Node], comp: Array, reserve_count: int) -> Array[Node]:
	# Only keep surplus troops: never reduce a wave below its roster target.
	var result: Array[Node] = available.duplicate()
	var minimum: Dictionary = {}
	var counts: Dictionary = {}
	for requirement in comp:
		minimum[requirement[0]] = int(requirement[1])
	for unit in available:
		var arch: StringName = unit.get_archetype()
		counts[arch] = int(counts.get(arch, 0)) + 1
	var candidates: Array[Node] = available.duplicate()
	if is_instance_valid(_keep):
		var home: Vector2 = _keep.world_position_2d()
		candidates.sort_custom(func(a: Node, b: Node) -> bool:
			return a.world_position_2d().distance_squared_to(home) < b.world_position_2d().distance_squared_to(home)
		)
	var reserved: int = 0
	for unit in candidates:
		if reserved >= reserve_count:
			break
		if unit.is_hero():
			continue
		var arch: StringName = unit.get_archetype()
		if int(counts.get(arch, 0)) <= int(minimum.get(arch, 0)):
			continue
		if is_instance_valid(_keep) and unit.world_position_2d().distance_to(_keep.world_position_2d()) > 24.0:
			continue
		result.erase(unit)
		counts[arch] = int(counts[arch]) - 1
		reserved += 1
	return result


func _manage_native_retreats() -> int:
	if not native_2d or not is_instance_valid(_keep) or _keep.dead:
		return 0
	var p = GameState.get_player(team)
	if p == null:
		return 0
	var home: Vector2 = _keep.world_position_2d()
	var threshold: float = float(native_tactics_for(p.faction_id).retreat_hp)
	var count: int = 0
	for unit in p.units:
		if not _is_ai_unit(unit) or unit.dead or unit.can_build() or not unit.can_attack():
			continue
		if unit.has_meta("temporary_summon") or unit.has_meta("mirage_decoy"):
			continue
		if _native_is_withdrawing(unit):
			continue
		if unit.has_meta("ai_withdraw_until"):
			unit.remove_meta("ai_withdraw_until")
		if unit.state != Unit.STATE_ATTACK or unit.world_position_2d().distance_to(home) < 12.0:
			continue
		var ratio: float = float(unit.hp) / maxf(1.0, float(unit.max_hp))
		if ratio > threshold:
			continue
		var anchor: Vector2 = _native_retreat_anchor(unit)
		var direction: Vector2 = (unit.world_position_2d() - anchor).normalized()
		var rally: Vector2 = anchor + direction * 7.0
		var path: Array[Vector2] = NavSystem.find_path_2d(unit.world_position_2d(), rally)
		if path.is_empty() or path[-1].distance_to(anchor) > 12.0:
			continue
		var result: Dictionary = CommandBus.submit_native_2d(&"move", team, [unit], null, path[-1])
		if int(result.get("applied", 0)) > 0:
			var travel_time: float = unit.world_position_2d().distance_to(path[-1]) / maxf(0.5, unit.get_effective_move_speed())
			unit.set_meta("ai_withdraw_until", GameState.match_time + clampf(travel_time + 8.0, 12.0, 60.0))
			if _native_is_guard(unit):
				unit.remove_meta("ai_guard_site")
				unit.remove_meta("ai_guard_goal")
			count += 1
	return count


func _native_base_threat() -> Node2D:
	if not native_2d or not is_instance_valid(_keep) or _keep.dead:
		return null
	var p = GameState.get_player(team)
	if p == null:
		return null
	var enemy: int = GameState.enemy_team_of(team)
	# Snapshot the protected sites once. Previously every hostile
	# soldier re-scanned the entire friendly army to find its workers.
	var sites: Array[Vector3] = []
	for building in p.buildings:
		if _is_ai_building(building) and not building.dead:
			var at: Vector2 = building.world_position_2d()
			var footprint: Vector2 = building.get_footprint()
			sites.append(Vector3(at.x, at.y, maxf(footprint.x, footprint.y) * 0.5))
	for worker in p.units:
		if _is_ai_unit(worker) and not worker.dead and worker.can_build():
			var at: Vector2 = worker.world_position_2d()
			# Negative extent represents the original +2 worker offset.
			sites.append(Vector3(at.x, at.y, -2.0))
	var threats: Array = get_tree().get_nodes_in_group("team_%d" % enemy)
	var best: Node2D
	var best_score: float = INF
	for actor in threats:
		if not is_instance_valid(actor) or not actor is Node2D or actor.dead or not actor.can_attack():
			continue
		var at: Vector2 = actor.world_position_2d()
		var distance: float = INF
		for site in sites:
			distance = minf(distance, maxf(0.0, at.distance_to(Vector2(site.x, site.y)) - site.z))
			if distance == 0.0:
				break
		if distance <= 9.0 and distance < best_score:
			best_score = distance
			best = actor
	return best


func _defend_native_base() -> int:
	var threat: Node2D = _native_base_threat()
	if threat == null:
		return 0
	var p = GameState.get_player(team)
	var defenders: Array[Node] = []
	for u in p.units:
		if not _is_ai_unit(u) or u.dead or u.can_build() or not u.can_attack():
			continue
		if u.state not in [Unit.STATE_IDLE, Unit.STATE_MOVE] or u.holding_position or u.patrol_active or _native_is_withdrawing(u) or _native_is_guard(u) or _native_wave_member(u):
			continue
		if u.world_position_2d().distance_to(threat.world_position_2d()) <= 30.0:
			defenders.append(u)
	if defenders.is_empty():
		return 0
	var result: Dictionary = CommandBus.submit_native_2d(&"attack_target", team, defenders, threat)
	return int(result.get("applied", 0))


func _human_keep_position() -> Vector3:
	var keeps := get_tree().get_nodes_in_group("keep_team_%d" % GameState.human_team)
	for k in keeps:
		if is_instance_valid(k) and not k.dead:
			return k.global_position
	return Vector3.ZERO


func _difficulty_id() -> StringName:
	return difficulty_id_from_label(difficulty_level)


func _gold_handicap_amount() -> int:
	var profile_amount: int = gold_handicap_per_second_for_difficulty(_difficulty_id())
	return max(0, int(round(float(profile_amount) * max(0.0, difficulty))))


func _difficulty_headroom(cost: int, kind: StringName) -> int:
	return int(round(float(cost) * _difficulty_headroom_multiplier(kind)))


func _difficulty_headroom_multiplier(kind: StringName) -> float:
	var profile: Dictionary = difficulty_profile(_difficulty_id())
	var normal_profile: Dictionary = DIFFICULTY_PROFILES[DIFFICULTY_NORMAL]
	var key: String = "%s_headroom_mult" % String(kind)
	return float(profile.get(key, normal_profile.get(key, 1.25)))


# --- Native coordinate and command adapter ---
func _is_ai_unit(actor: Variant) -> bool:
	if not is_instance_valid(actor):
		return false
	if native_2d:
		return actor is Node2D and actor.has_method("is_native_rts_unit") and int(actor.team) == team
	return actor is Unit


func _is_ai_building(actor: Variant) -> bool:
	if not is_instance_valid(actor):
		return false
	if native_2d:
		return actor is Node2D and actor.has_method("get_building_id") and int(actor.team) == team
	return actor is Building


func _planar_position(actor: Node) -> Vector2:
	if native_2d:
		return actor.world_position_2d()
	var at: Vector3 = actor.global_position
	return Vector2(at.x, at.z)


func _enqueue_training(building: Node, id: StringName) -> bool:
	if native_2d:
		var result: Dictionary = CommandBus.submit_native_2d(&"train_unit", team, [], building, Vector2.ZERO, {"unit_id": String(id)})
		return bool(result.get("ok", false)) and int(result.get("applied", 0)) > 0
	return building.enqueue_unit(id)


func _native_worker_target(player: Object) -> int:
	var slots: int = 0
	for building in player.buildings:
		if is_instance_valid(building) and not building.dead and building.is_harvest_source() and not building.has_realm_recipe_2d():
			slots += building.harvest_worker_capacity()
	# Preserve the early-game roster, then recruit extra civilian workers
	# for timber, stone, food processing and construction.
	var extra: int = 4 if _native_realm_enabled_2d(player) else 0
	if extra > 0 and player.count_finished_buildings_of(&"sawmill") > 0:
		extra += 2
	return clampi(slots + 1 + extra, 2, 8 + extra)


func _native_realm_enabled_2d(player: Object) -> bool:
	return native_2d and (GameState.match_time >= REALM_ECONOMY_START_2D or player.population_used_2d() + player.population_reserved_2d() >= player.population_capacity_2d() - 6)


func _native_realm_count_2d(player: Object, id: StringName) -> int:
	return player.count_buildings_of(id) + _native_pending_count(player, id)


func _native_housing_needed_2d(player: Object) -> bool:
	var future_homes: int = _native_realm_count_2d(player, &"house") - player.count_finished_buildings_of(&"house")
	var future_capacity: int = player.population_capacity_2d() + maxi(0, future_homes) * 8
	return future_capacity - player.population_used_2d() - player.population_reserved_2d() <= 6


func _native_realm_project_pending_2d(player: Object) -> bool:
	for id in REALM_DEVELOPMENT_IDS_2D:
		if _native_pending_count(player, id) > 0 or player.count_buildings_of(id) > player.count_finished_buildings_of(id):
			return true
	return false


func _native_realm_builder_2d(player: Object) -> Node:
	var gold_workers: Array[Node] = []
	for worker in player.units:
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build() or _native_worker_evacuating(worker) or worker.holding_position or worker.has_meta("temporary_summon") or worker.has_meta("mirage_decoy"):
			continue
		if worker.harvest_cargo() > 0 or worker._is_hard_disabled() or worker._knockback_left > 0.0:
			continue
		if worker.state == Unit.STATE_IDLE:
			return worker
		if worker.state == Unit.STATE_HARVEST and is_instance_valid(worker._harvest_target):
			var source: Node = worker._harvest_target
			if _is_ai_building(source) and not source.has_realm_recipe_2d():
				gold_workers.append(worker)
	# Keep at least one gold worker. Do not steal a builder, repairer or
	# a workshop employee from an active project.
	return gold_workers[-1] if gold_workers.size() >= 2 else null


func _native_plot_site_2d(id: StringName, builder: Node, player: Object) -> Variant:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null:
		return null
	for farm in player.buildings:
		if not _is_ai_building(farm) or farm.dead or farm.under_construction or farm.building_id != &"farm" or not _native_harvest_site_safe(farm):
			continue
		var origin: Vector2 = farm.world_position_2d()
		var served: bool = false
		for plot in player.buildings:
			if _is_ai_building(plot) and not plot.dead and plot.building_id == id and plot.world_position_2d().distance_to(origin) <= 10.0:
				served = true
				break
		if served:
			continue
		for radius in [5.0, 7.0, 9.0]:
			for angle in range(0, 360, 30):
				var at: Vector2 = origin + Vector2.RIGHT.rotated(deg_to_rad(float(angle))) * radius
				if not world.can_place_2d(id, team, at, builder):
					continue
				var path: Array[Vector2] = NavSystem.find_path_2d(builder.world_position_2d(), at)
				if not path.is_empty() and path[-1].distance_to(at) <= 1.0:
					return at
	return null


func _try_native_basic_food_2d() -> bool:
	if not native_2d or not GameState.match_active or GameState.match_time < 30.0 or not is_instance_valid(_keep) or _keep.dead or _native_base_threat() != null:
		return false
	var player = GameState.get_player(team)
	if player == null or player.food_demand_2d() <= 0 or player.edible_stock_2d() >= player.food_demand_2d() * 2 or player.count_finished_buildings_of(&"farm") == 0:
		return false
	# One normal paid plot is enough to start feeding soldiers; processing
	# and warehouses are not prerequisites for military survival.
	var id: StringName = &""
	for plot in [&"wheat_field", &"cattle_pen"]:
		if _native_pending_count(player, plot) > 0 or player.count_buildings_of(plot) > player.count_finished_buildings_of(plot):
			return false
		if player.count_finished_buildings_of(plot) == 0:
			id = plot
			break
	if id == &"":
		return false
	var cost: int = int(FactionDB.building(id).get("cost", 0))
	if not GameState.can_afford(team, cost + _native_pending_cost()) or not GameState.building_cost_block_reason_2d(team, id).is_empty():
		return false
	var builder: Node = _native_realm_builder_2d(player)
	if builder == null:
		return false
	var at: Variant = _native_plot_site_2d(id, builder, player)
	if at == null:
		return false
	var result: Dictionary = CommandBus.submit_native_2d(&"build_structure", team, [builder], null, at, {"building_id": String(id)})
	return int(result.get("applied", 0)) > 0


func _native_realm_next_build_2d(player: Object) -> StringName:
	# A short meat chain first, then grain, flour and bread. Only increase
	# storage when a real stock approaches its existing capacity.
	for id in [&"cattle_pen", &"butcher", &"wheat_field", &"windmill", &"bakery"]:
		if _native_realm_count_2d(player, id) == 0:
			return id
	if _native_realm_count_2d(player, &"warehouse") == 0 and player.wood >= 36 and player.stone >= 24:
		return &"warehouse"
	if _native_realm_count_2d(player, &"granary") == 0 and maxi(player.grain, player.meat) >= player.food_capacity_2d() - 12:
		return &"granary"
	if GameState.match_time >= REALM_INDUSTRY_START_2D:
		for id in REALM_INDUSTRY_IDS_2D:
			if _native_realm_count_2d(player, id) == 0:
				return id
		# A quarry is an optional local upgrade, never a prerequisite for
		# the forge. Maps without visible deposits still develop normally.
		if _native_realm_count_2d(player, &"quarry") == 0 and _native_has_safe_quarry_deposit_2d():
			return &"quarry"
	return &""


func _native_has_safe_quarry_deposit_2d() -> bool:
	var vision: Array[Vector3] = _native_recon_sources()
	for prop in get_tree().get_nodes_in_group("natural_resources_2d"):
		if is_instance_valid(prop) and prop.is_harvest_source() and prop.resource_kind_2d() == &"stone" and _native_harvest_site_safe(prop) and _native_recon_sees(prop.world_position_2d(), vision):
			return true
	return false


func _native_reserved_materials_2d(player: Object) -> Dictionary:
	return player.pending_build_materials_2d()

func _try_native_realm_development_2d(housing_only: bool) -> bool:
	if not native_2d or not GameState.match_active or not is_instance_valid(_keep) or _keep.dead:
		return false
	var player = GameState.get_player(team)
	if player == null or not _native_realm_enabled_2d(player) or _native_base_threat() != null:
		return false
	var id: StringName = &""
	if housing_only:
		if not _native_housing_needed_2d(player) or _native_pending_count(player, &"house") > 0:
			return false
		id = &"house"
	else:
		if _native_housing_needed_2d(player) or _native_realm_project_pending_2d(player):
			return false
		if player.count_finished_buildings_of(&"farm") == 0:
			return false
		id = _native_realm_next_build_2d(player)
	if id == &"" or not GameState.building_cost_block_reason_2d(team, id).is_empty():
		return false
	var spec: Dictionary = FactionDB.building(id)
	# A material-only emergency house should not be blocked by a gold
	# reserve for the next military building.
	if not housing_only and not _can_afford_development(int(spec.get("cost", 0))):
		return false
	# Costs are paid on arrival. Keep materials committed to pending
	# civilian orders available, including a house ordered this cycle.
	var reserved: Dictionary = _native_reserved_materials_2d(player)
	var materials: Dictionary = spec.get("materials", {})
	if player.wood < int(reserved.wood) + int(materials.get("wood", 0)) or player.stone < int(reserved.stone) + int(materials.get("stone", 0)):
		return false
	var builder: Node = _native_realm_builder_2d(player)
	if builder == null:
		return false
	var site: Variant = _native_plot_site_2d(id, builder, player) if id in [&"wheat_field", &"cattle_pen"] else _find_native_site(id, builder)
	if site == null:
		return false
	var result: Dictionary = CommandBus.submit_native_2d(&"build_structure", team, [builder], null, site, {"building_id": String(id)})
	return int(result.get("applied", 0)) > 0


func _native_material_source_2d(worker: Node, resource: StringName, sources: Array[Vector3]) -> Node2D:
	var best: Node2D
	var best_distance: float = INF
	# Independent faction visibility and protected home/outpost radius.
	# Limit path checks to the closest candidates instead of all map props.
	var shortlist: Array[Dictionary] = []
	for prop in get_tree().get_nodes_in_group("natural_resources_2d"):
		if not is_instance_valid(prop) or not prop.is_harvest_source() or prop.resource_kind_2d() != resource or not prop.can_accept_harvester(worker):
			continue
		var at: Vector2 = prop.world_position_2d()
		if not _native_harvest_site_safe(prop) or not _native_recon_sees(at, sources):
			continue
		var distance: float = at.distance_squared_to(worker.world_position_2d())
		var index: int = shortlist.size()
		for i in range(shortlist.size()):
			if distance < float(shortlist[i].distance):
				index = i
				break
		if index >= 6:
			continue
		shortlist.insert(index, {"prop": prop, "distance": distance})
		if shortlist.size() > 6:
			shortlist.pop_back()
	for candidate in shortlist:
		var prop: Node2D = candidate.prop
		var length: float = worker.harvest_route_length_2d(prop)
		if length < best_distance:
			best = prop
			best_distance = length
	return best


func _native_material_target_2d(player: Object, resource: StringName, reserved: Dictionary) -> int:
	return int(REALM_MATERIAL_TARGETS_2D.get(resource, 0)) + int(reserved.get(String(resource), 0))


func _native_workshop_wanted_2d(site: Node, player: Object, reserved: Dictionary) -> bool:
	if not _is_ai_building(site) or site.dead or site.under_construction or not site.has_realm_recipe_2d():
		return false
	if not site.realm_material_ready_2d() or not site.realm_output_space_2d() or not _native_harvest_site_safe(site):
		return false
	var recipe: Dictionary = site.realm_recipe_2d()
	var id: StringName = site.building_id
	var output: StringName = StringName(recipe.output)
	var stock: int = int(player.get(String(output)))
	if id == &"sawmill":
		# Do not turn the timber promised to buildings into planks.
		if player.wood < int(reserved.wood) + REALM_HOUSE_WOOD_RESERVE_2D + int(recipe.amount):
			return false
	if id == &"quarry":
		var rock: Node2D = site.quarry_source_2d()
		if rock == null or not _native_harvest_site_safe(rock) or not _native_recon_sees(rock.world_position_2d(), _native_recon_sources()):
			return false
		return stock < _native_material_target_2d(player, &"stone", reserved)
	if REALM_INDUSTRY_STOCK_2D.has(id):
		return stock < int(REALM_INDUSTRY_STOCK_2D[id])
	# Keep a buffer of ingredients and several meals, not a permanently
	# staffed factory filling storage nobody needs.
	if output in [&"bread", &"prepared_meat"]:
		return stock < maxi(12, player.food_demand_2d() * 3)
	if output == &"flour":
		return stock < 12
	return true


func _equip_native_material_workers_2d() -> int:
	var player = GameState.get_player(team)
	if not native_2d or player == null or player.tools <= 0 or not GameState.match_active:
		return 0
	var applied: int = 0
	for worker in player.units:
		if applied >= 2 or player.tools <= 0:
			break
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build() or _native_worker_evacuating(worker) or not worker.can_equip_tool_2d():
			continue
		if worker.state != Unit.STATE_HARVEST or not is_instance_valid(worker._harvest_target):
			continue
		var source: Node = worker._harvest_target
		if not source.has_method("resource_kind_2d") or not source.is_harvest_source():
			continue
		var result: Dictionary = CommandBus.submit_native_2d(&"equip_tool", team, [worker])
		applied += int(result.get("applied", 0))
	return applied


func _dispatch_native_realm_workers_2d() -> int:
	var player = GameState.get_player(team)
	if player == null or not _native_realm_enabled_2d(player) or _native_base_threat() != null:
		return 0
	var working: Dictionary = {}
	var reserved: Dictionary = _native_reserved_materials_2d(player)
	var builders: int = 0
	for worker in player.units:
		if not _is_ai_unit(worker) or worker.dead or not worker.can_build():
			continue
		builders += 1
		if worker.state != Unit.STATE_HARVEST or not is_instance_valid(worker._harvest_target):
			continue
		var source: Node = worker._harvest_target
		if not source.has_method("resource_kind_2d"):
			if _is_ai_building(source) and source.has_realm_recipe_2d() and worker.harvest_cargo() == 0 and not _native_workshop_wanted_2d(source, player, reserved):
				CommandBus.submit_native_2d(&"stop", team, [worker])
			elif _is_ai_building(source) and source.building_id == &"quarry":
				working[&"stone"] = int(working.get(&"stone", 0)) + 1
			continue
		var resource: StringName = source.resource_kind_2d()
		# Stop after the last delivery when the stock is sufficient, not
		# in the middle of a loaded journey.
		if int(player.get(String(resource))) >= _native_material_target_2d(player, resource, reserved) and worker.harvest_cargo() == 0:
			CommandBus.submit_native_2d(&"stop", team, [worker])
			continue
		working[resource] = int(working.get(resource, 0)) + 1
	if builders < 2:
		return 0
	var builder: Node = _native_realm_builder_2d(player)
	if builder == null:
		return 0
	var vision: Array[Vector3] = _native_recon_sources()
	var needed: Array[StringName] = [&"wood", &"stone"]
	# Gather the most depleted stock first, at most one worker per resource.
	if float(player.stone) / maxf(1.0, float(_native_material_target_2d(player, &"stone", reserved))) < float(player.wood) / maxf(1.0, float(_native_material_target_2d(player, &"wood", reserved))):
		needed.reverse()
	for resource in needed:
		if int(working.get(resource, 0)) > 0 or int(player.get(String(resource))) >= _native_material_target_2d(player, resource, reserved):
			continue
		# Prefer a built and usable quarry over an additional manual stone job.
		if resource == &"stone":
			var quarry_assigned: bool = false
			for site in player.buildings:
				if not _is_ai_building(site) or site.building_id != &"quarry" or not _native_workshop_wanted_2d(site, player, reserved) or not site.can_accept_harvester(builder) or not is_finite(builder.harvest_route_length_2d(site)):
					continue
				var result: Dictionary = CommandBus.submit_native_2d(&"harvest", team, [builder], site)
				quarry_assigned = int(result.get("applied", 0)) > 0
				if quarry_assigned:
					return 1
		var prop: Node2D = _native_material_source_2d(builder, resource, vision)
		if prop != null:
			var result: Dictionary = CommandBus.submit_native_2d(&"harvest", team, [builder], prop)
			if int(result.get("applied", 0)) > 0:
				return 1
	# Staff the existing workshops only when inputs and output space are
	# available. The native recipe engine still performs every debit.
	var best: Node2D
	var best_score: float = INF
	for site in player.buildings:
		if not _native_workshop_wanted_2d(site, player, reserved) or not site.can_accept_harvester(builder):
			continue
		if site.building_id == &"quarry" and int(working.get(&"stone", 0)) > 0:
			continue
		var distance: float = builder.harvest_route_length_2d(site)
		if site.building_id in [&"butcher", &"bakery", &"windmill"]:
			distance *= 0.75
		if distance < best_score:
			best = site
			best_score = distance
	if best != null:
		var result: Dictionary = CommandBus.submit_native_2d(&"harvest", team, [builder], best)
		return int(result.get("applied", 0))
	return 0


func _native_pending_count(player: Object, id: StringName) -> int:
	var count: int = 0
	for worker in player.units:
		if _is_ai_unit(worker) and worker.has_method("pending_build_order_2d"):
			var order: Dictionary = worker.pending_build_order_2d()
			if not order.is_empty() and StringName(order.id) == id:
				count += 1
	return count


func _native_pending_cost() -> int:
	var p = GameState.get_player(team)
	if p == null:
		return 0
	var total: int = 0
	for worker in p.units:
		if _is_ai_unit(worker) and worker.has_method("pending_build_order_2d"):
			var order: Dictionary = worker.pending_build_order_2d()
			if not order.is_empty():
				total += int(FactionDB.building(StringName(order.id)).get("cost", 0))
	return total


func _can_afford_training(cost: int) -> bool:
	return GameState.can_afford(team, cost + (_native_pending_cost() if native_2d else 0))


func _native_next_build_cost() -> int:
	var p = GameState.get_player(team)
	if p == null:
		return 0
	for step in build_order_for_faction(p.faction_id):
		var id: StringName = step[0]
		if p.count_buildings_of(id) + _native_pending_count(p, id) < int(step[1]):
			return int(FactionDB.building(id).get("cost", 0))
	return 0


func _can_afford_army(cost: int) -> bool:
	if not _can_afford_training(cost):
		return false
	if not native_2d:
		return true
	var p = GameState.get_player(team)
	if p == null:
		return false
	# A minimal standing force can be trained before the next project is
	# funded; further army spending must leave the next build step affordable.
	var army_size: int = 0
	for actor in p.units:
		if _is_ai_unit(actor) and not actor.dead and not actor.can_build():
			army_size += 1
	for building in p.buildings:
		if not is_instance_valid(building) or building.dead:
			continue
		for id in building.queue:
			if not bool(FactionDB.unit(id).get("can_build", false)):
				army_size += 1
	return army_size < 3 or GameState.can_afford(team, cost + _native_pending_cost() + _native_next_build_cost())


func _find_native_site(id: StringName, builder: Node) -> Variant:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null or not is_instance_valid(_keep):
		return null
	var origin: Vector2 = _keep.world_position_2d()
	var fp: Vector2 = FactionDB.building(id).get("footprint", Vector2(2, 2))
	for r in range(8, 32, 4):
		for angle in range(0, 360, 25):
			var rad: float = deg_to_rad(float(angle))
			var at: Vector2 = origin + Vector2(cos(rad), sin(rad)) * float(r)
			if not world.can_place_2d(id, team, at, builder):
				continue
			if id == &"quarry":
				var deposit: Node2D = RealmBuilding2D.nearest_quarry_rock_2d(get_tree(), at)
				if deposit == null or not _native_harvest_site_safe(deposit) or not _native_recon_sees(deposit.world_position_2d(), _native_recon_sources()):
					continue
			var expanded := Rect2(at - fp * 0.5, fp).grow(1.0)
			var clear: bool = true
			for other in get_tree().get_nodes_in_group("buildings"):
				if not is_instance_valid(other) or not other is Node2D or other.dead:
					continue
				var other_fp: Vector2 = other.get_footprint()
				if expanded.intersects(Rect2(other.world_position_2d() - other_fp * 0.5, other_fp)):
					clear = false
					break
			if not clear:
				continue
			var path: Array[Vector2] = NavSystem.find_path_2d(builder.world_position_2d(), at)
			if not path.is_empty() and path[-1].distance_to(at) <= 1.0:
				return at
	return null


func _human_native_keep() -> Node2D:
	# Resolve the actual enemy for either controller, including AI-vs-AI tests.
	for keep in get_tree().get_nodes_in_group("keep_team_%d" % GameState.enemy_team_of(team)):
		if is_instance_valid(keep) and keep is Node2D and not keep.dead:
			return keep
	return null


func _can_afford_development(cost: int) -> bool:
	return GameState.can_afford(team, cost + (_native_pending_cost() + _native_next_build_cost() if native_2d else 0))


# Global powers use the original point economy and cooldowns. Start with
# repeatable effects that have observable tactical value; reserve ultimates.
func _cast_native_faction_power() -> int:
	if not native_2d or not GameState.match_active:
		return 0
	var player = GameState.get_player(team)
	if player == null or GameState.faction_power_points_for_team(team) < 3:
		return 0
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null:
		return 0
	var sources: Array[Vector3] = _native_recon_sources()
	var allies: Array[Node] = []
	var enemies: Array[Node] = []
	for unit in player.units:
		if _is_ai_unit(unit) and not unit.dead:
			allies.append(unit)
	for unit in get_tree().get_nodes_in_group("team_%d" % GameState.enemy_team_of(team)):
		if is_instance_valid(unit) and not unit.dead and _native_recon_sees(unit.world_position_2d(), sources):
			enemies.append(unit)
	var best_id: StringName = &""
	var best_at: Vector2 = Vector2.ZERO
	var best_score: float = 0.0
	for id in FactionDB.faction_power_ids(player.faction_id):
		if not GameState.can_use_faction_power(team, id):
			continue
		var power: Dictionary = FactionDB.faction_power(id)
		if bool(power.get("once", false)):
			continue
		var kind: String = String(power.kind)
		var radius: float = float(power.radius)
		var cost: float = maxf(1.0, float(power.cost))
		var candidates: Array[Node] = []
		if kind == "heal_units":
			for ally in allies:
				if ally.hp < ally.max_hp:
					candidates.append(ally)
		elif kind in ["damage_aoe", "damage_root", "enemy_status", "enemy_dual_status", "hero_damage", "hero_damage_heal", "reveal_enemy_status"]:
			candidates = enemies
		elif kind in ["ally_status", "ally_dual_status"]:
			for ally in allies:
				if ally.state in [Unit.STATE_ATTACK, Unit.STATE_ATTACK_MOVE] and not ally.can_build():
					candidates.append(ally)
		else:
			continue
		# Bound candidate evaluation even with very large armies.
		var stride: int = maxi(1, ceili(float(candidates.size()) / 24.0))
		for i in range(0, candidates.size(), stride):
			var at: Vector2 = candidates[i].world_position_2d()
			if not world.contains_world_point_2d(at):
				continue
			var score: float = 0.0
			if kind == "heal_units":
				var missing: int = 0
				for ally in allies:
					if ally.world_position_2d().distance_to(at) <= radius:
						missing += mini(maxi(0, ally.max_hp - ally.hp), int(power.magnitude))
				if missing >= 100:
					score = float(missing) / cost
			elif kind in ["ally_status", "ally_dual_status"]:
				var fighting: int = 0
				for ally in allies:
					if ally.state == Unit.STATE_ATTACK and ally.world_position_2d().distance_to(at) <= radius:
						fighting += 1
				if fighting >= 3:
					score = float(fighting) * 30.0 / cost
			else:
				var hits: int = 0
				var hero_found: bool = false
				for foe in enemies:
					if foe.world_position_2d().distance_to(at) <= radius:
						hits += 1
						hero_found = hero_found or foe.is_hero()
				if kind in ["hero_damage", "hero_damage_heal"]:
					if hero_found:
						score = float(power.magnitude) / cost
				elif hits >= 3:
					score = float(hits) * maxf(35.0, float(power.magnitude)) / cost
			if score > best_score:
				best_score = score
				best_id = id
				best_at = at
	if best_id == &"":
		return 0
	var result: Dictionary = CommandBus.submit_native_2d(&"faction_power", team, [], null, best_at, {"power_id": String(best_id)})
	return int(result.get("applied", 0))


func _native_hero_military_target(actor: Node) -> bool:
	if not is_instance_valid(actor) or actor.dead:
		return false
	if actor.has_method("is_native_rts_unit"):
		return actor.can_attack() and not actor.can_build()
	return actor.has_method("is_defense") and actor.is_defense() and not actor.under_construction and actor.get_effective_damage() > 0


func _native_hero_power_affects_target(hero: Node, spec: Dictionary, actor: Node) -> bool:
	if not _native_hero_military_target(actor):
		return false
	var kind: String = String(spec.kind)
	if actor.has_method("is_native_rts_unit"):
		# Existing splash immunity applies to area damage, but not
		# Hammerfall's direct damage.
		if kind == "damage" and hero._ignores_splash_damage(actor):
			return false
		return true
	# Buildings receive damage, not unit-only crowd control. The long
	# Patent Strike line implementation also hits units exclusively.
	if kind in ["damage", "damage_root", "hammerfall", "life_drain"]:
		return true
	return kind == "strike_line" and float(spec.get("line_width", 0.0)) <= 0.0


func _native_hero_power_position(hero: Node, spec: Dictionary, allies: Array[Node], enemies: Array[Node]) -> Vector2:
	# Use the existing effects and casting distances. Tactical decisions
	# must not change the damage, cooldowns or hero progression rules.
	var origin: Vector2 = hero.world_position_2d()
	var kind: String = String(spec.kind)
	var radius: float = hero._power_radius(spec)
	var magnitude: int = hero._power_magnitude(spec)
	var armed_nearby: int = 0
	for actor in enemies:
		if not _native_hero_military_target(actor):
			continue
		var threat_radius: float = 12.0
		if actor.has_method("is_defense"):
			threat_radius = actor.get_effective_range()
		if actor.world_position_2d().distance_to(origin) <= threat_radius:
			armed_nearby += 1
	var allied_combatants: int = 0
	var healing: int = 0
	var heal_amount: int = magnitude
	if kind == "heal_buff_damage":
		if hero.level >= 3:
			heal_amount = int(spec.get("level3_heal", maxi(magnitude, 100)))
		elif hero.level >= 2:
			heal_amount = int(spec.get("level2_heal", maxi(magnitude, 80)))
	for ally in allies:
		if ally.dead or ally.world_position_2d().distance_to(origin) > radius:
			continue
		healing += mini(maxi(0, ally.max_hp - ally.hp), heal_amount)
		if not ally.can_build() and ally.can_attack():
			allied_combatants += 1
	match kind:
		"heal":
			return origin if healing >= 60 else Vector2.INF
		"heal_buff_damage":
			return origin if healing >= 60 or (armed_nearby > 0 and allied_combatants >= 2) else Vector2.INF
		"repair_burst":
			var target: Node2D = hero._nearest_mechanical_or_building(origin, radius, true, true)
			return origin if target != null and target.max_hp - target.hp >= 60 else Vector2.INF
		"buff_damage", "buff_damage_speed", "overdrive", "move_speed_aura", "first_pack":
			var required: int = 3 if bool(spec.get("once", false)) else 1
			return origin if armed_nearby >= required and allied_combatants >= 2 else Vector2.INF
		"summon_units":
			# Save limited reinforcements for a real engagement, not a
			# passing worker or an isolated scout.
			return origin if armed_nearby >= 3 else Vector2.INF
	if kind not in ["damage", "strike_line", "root", "fear", "hammerfall", "damage_root", "life_drain", "mark_damage_taken", "feral_leap", "ash_voice", "civic_light"]:
		return Vector2.INF
	var distance_limit: float = 12.0 if kind in ["ash_voice", "civic_light"] else maxf(8.0, minf(radius, 18.0))
	var candidates: Array[Node] = []
	for actor in enemies:
		if _native_hero_power_affects_target(hero, spec, actor) and actor.world_position_2d().distance_to(origin) <= distance_limit:
			candidates.append(actor)
	var area: bool = kind in ["damage", "root", "fear", "hammerfall", "damage_root", "ash_voice", "civic_light"]
	var line_width: float = float(spec.get("line_width", 0.0)) if kind == "strike_line" else 0.0
	var best: Vector2 = Vector2.INF
	var best_score: float = -INF
	# Bound the number of trial centers for large engagements.
	var stride: int = maxi(1, ceili(float(candidates.size()) / 24.0))
	for i in range(0, candidates.size(), stride):
		var candidate: Node = candidates[i]
		var point: Vector2 = candidate.world_position_2d()
		var score: float = 0.0
		if area or line_width > 0.0:
			var direction: Vector2 = (point - origin).normalized()
			for actor in enemies:
				if not _native_hero_power_affects_target(hero, spec, actor):
					continue
				var offset: Vector2 = actor.world_position_2d() - origin
				var along: float = offset.dot(direction)
				var hit: bool = actor.world_position_2d().distance_to(point) <= radius
				if line_width > 0.0:
					hit = along >= 0.0 and along <= radius and (offset - direction * along).length() <= line_width
				if hit:
					score += 2.0 if actor.has_method("is_hero") and actor.is_hero() else 1.0
		else:
			score = 2.0 if candidate.has_method("is_hero") and candidate.is_hero() else 1.0
		# Prefer a closer center when the military effect is equivalent.
		score -= origin.distance_to(point) * 0.01
		if score > best_score:
			best_score = score
			best = point
	return best


func _cast_native_hero_powers() -> void:
	if not native_2d or not GameState.match_active:
		return
	var player = GameState.get_player(team)
	if player == null:
		return
	var sources: Array[Vector3] = _native_recon_sources()
	var allies: Array[Node] = []
	var enemies: Array[Node] = []
	for ally in player.units:
		if _is_ai_unit(ally) and not ally.dead:
			allies.append(ally)
	var enemy_team: int = GameState.enemy_team_of(team)
	for group in ["team_%d" % enemy_team, "buildings_team_%d" % enemy_team]:
		for actor in get_tree().get_nodes_in_group(group):
			if actor is Node2D and _native_hero_military_target(actor) and _native_recon_sees(actor.world_position_2d(), sources):
				enemies.append(actor)
	for hero in allies:
		if hero.dead or not hero.is_hero():
			continue
		# Retain the original one successful cast per hero per think.
		for id in FactionDB.powers_for_hero(hero.unit_id):
			if not hero.can_use_power(id):
				continue
			var spec: Dictionary = FactionDB.power(id)
			var point: Vector2 = _native_hero_power_position(hero, spec, allies, enemies)
			if not point.is_finite():
				continue
			var result: Dictionary = CommandBus.submit_native_2d(&"hero_power", team, [], hero, point, {"power_id": String(id)})
			if int(result.get("applied", 0)) > 0:
				break
