extends RefCounted
class_name Player
## Per-player state: team, kind (human/AI), faction, gold, owned buildings/units.

var team: int = 0
var kind: int = 0           # GameState.HUMAN or GameState.AI
var faction_id: StringName = &""
var gold: int = 0
var grain: int = 0
var meat: int = 0
var flour: int = 0
var bread: int = 0
var prepared_meat: int = 0
var iron_ore: int = 0
var iron: int = 0
var wood: int = 0
var stone: int = 0
var planks: int = 0
var tools: int = 0
var food_cycle_elapsed_2d: float = 0.0
var food_supplied_2d: bool = false
var food_cycle_started_2d: bool = false
var food_shortage_cycles_2d: int = 0
# Derived when a native AI controller is attached, including audit matches.
# Human-controlled players keep their unrestricted production rules.
var native_ai_economy_2d: bool = false
const AI_HOUSING_WOOD_RESERVE_2D := 12
var buildings: Array = []   # Array of Building nodes
var units: Array = []       # Array of Unit nodes
var researched_techs: Dictionary = {}  # tech_id:StringName -> true
# Fallen heroes awaiting their return at the Keep. JSON-safe entries:
# {"unit_id": String, "level": int, "xp": int, "time_left": float}
var pending_hero_respawns: Array[Dictionary] = []


# Shared food stocks are limited per resource, not by a single competing pool.
# Losing storage never destroys previously saved or produced food.
const FOOD_RESOURCES_2D := [&"grain", &"meat", &"flour", &"bread", &"prepared_meat"]
const BASE_FOOD_CAPACITY_2D := 120
const GRANARY_CAPACITY_2D := 120


const KEEP_POPULATION_2D := 40
const HOUSE_POPULATION_2D := 8
const FOOD_INTERVAL_2D := 30.0
# Global military supply. No individual transport or new logistics system.
const FOOD_PER_SOLDIERS_2D := 8
const FOOD_GRACE_CYCLES_2D := 3
const STARVATION_HP_RATIO_2D := 0.05
const EDIBLE_FOOD_2D := [&"bread", &"prepared_meat", &"grain", &"meat"]


func population_used_2d() -> int:
	var total: int = 0
	for unit in units:
		if not is_instance_valid(unit) or unit.dead or unit.has_meta("temporary_summon") or unit.has_meta("mirage_decoy"):
			continue
		total += 1
	return total


func population_reserved_2d() -> int:
	var total: int = 0
	for building in buildings:
		if is_instance_valid(building) and not building.dead and not building.under_construction and "queue" in building:
			total += building.queue.size()
	return total


func population_capacity_2d() -> int:
	return count_finished_buildings_of(&"keep") * KEEP_POPULATION_2D + count_finished_buildings_of(&"house") * HOUSE_POPULATION_2D


func has_population_space_2d(amount: int) -> bool:
	# Both native factions obey the same housing and queue rules.
	return amount >= 0 and population_used_2d() + population_reserved_2d() + amount <= population_capacity_2d()


func food_troops_2d() -> Array[Node]:
	var troops: Array[Node] = []
	for unit in units:
		if not is_instance_valid(unit) or unit.dead or not unit.has_method("is_native_rts_unit"):
			continue
		if unit.can_build() or not unit.can_attack() or unit.has_meta("temporary_summon") or unit.has_meta("mirage_decoy"):
			continue
		troops.append(unit)
	return troops


func food_demand_2d() -> int:
	return ceili(float(food_troops_2d().size()) / float(FOOD_PER_SOLDIERS_2D))


func edible_stock_2d() -> int:
	var stock: int = 0
	for key in EDIBLE_FOOD_2D:
		stock += maxi(0, int(get(String(key))))
	return stock


func tick_population_food_2d(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	if food_troops_2d().is_empty():
		food_cycle_elapsed_2d = 0.0
		food_supplied_2d = false
		food_cycle_started_2d = false
		food_shortage_cycles_2d = 0
		return
	food_cycle_elapsed_2d += delta
	while food_cycle_elapsed_2d >= FOOD_INTERVAL_2D:
		food_cycle_elapsed_2d -= FOOD_INTERVAL_2D
		var troops: Array[Node] = food_troops_2d()
		if troops.is_empty():
			food_cycle_elapsed_2d = 0.0
			food_shortage_cycles_2d = 0
			food_supplied_2d = false
			food_cycle_started_2d = false
			break
		var demand: int = ceili(float(troops.size()) / float(FOOD_PER_SOLDIERS_2D))
		var missing: int = demand
		# Cooked food and harvested grain/meat can feed an army directly;
		# flour remains an ingredient. Partial rations reduce hunger damage.
		for key in EDIBLE_FOOD_2D:
			var available: int = maxi(0, int(get(String(key))))
			var consumed: int = mini(available, missing)
			set(String(key), available - consumed)
			missing -= consumed
			if missing <= 0:
				break
		food_cycle_started_2d = true
		food_supplied_2d = missing == 0
		if food_supplied_2d:
			food_shortage_cycles_2d = 0
			continue
		food_shortage_cycles_2d = mini(food_shortage_cycles_2d + 1, FOOD_GRACE_CYCLES_2D + 1)
		if food_shortage_cycles_2d > FOOD_GRACE_CYCLES_2D:
			var shortage: float = float(missing) / float(demand)
			# Use a copy of the current roster: deaths remove actors from units.
			for unit in troops:
				if is_instance_valid(unit) and not unit.dead:
					unit.apply_starvation_damage_2d(STARVATION_HP_RATIO_2D * shortage)


func food_work_multiplier_2d() -> float:
	# Compatibility for old probes/callers. Food sustains troops; it is
	# no longer a bonus to civilian gathering or construction.
	return 1.0

func pending_build_materials_2d() -> Dictionary:
	var reserved := {"wood": 0, "stone": 0}
	for worker in units:
		if not is_instance_valid(worker) or worker.dead or not worker.has_method("pending_build_order_2d"):
			continue
		var order: Dictionary = worker.pending_build_order_2d()
		if order.is_empty():
			continue
		var costs: Dictionary = FactionDB.building(StringName(order.id)).get("materials", {})
		for key in ["wood", "stone"]:
			reserved[key] = int(reserved[key]) + int(costs.get(key, 0))
	return reserved


func ai_can_process_wood_2d(amount: int) -> bool:
	if not native_ai_economy_2d:
		return true
	var reserved: Dictionary = pending_build_materials_2d()
	return wood >= int(reserved.wood) + AI_HOUSING_WOOD_RESERVE_2D + amount


func food_capacity_2d() -> int:
	return BASE_FOOD_CAPACITY_2D + count_finished_buildings_of(&"granary") * GRANARY_CAPACITY_2D


func can_store_food_2d(resource: StringName, amount: int) -> bool:
	if resource not in FOOD_RESOURCES_2D:
		return true
	return amount >= 0 and int(get(String(resource))) + amount <= food_capacity_2d()


func note_food_storage_2d(at: Vector2) -> void:
	var nearest: Node2D
	var distance: float = INF
	for b in buildings:
		if not is_instance_valid(b) or not b is Node2D or b.dead or b.under_construction or b.building_id != &"granary":
			continue
		var d: float = at.distance_squared_to(b.world_position_2d())
		if d < distance:
			distance = d
			nearest = b
	if is_instance_valid(nearest):
		nearest.note_storage_activity_2d()


func add_building(b: Object) -> void:
	if not buildings.has(b):
		buildings.append(b)


func remove_building(b: Object) -> void:
	buildings.erase(b)


func add_unit(u: Object) -> void:
	if not units.has(u):
		units.append(u)
		var combat_unit: bool = true
		if u != null and is_instance_valid(u):
			if u.has_meta("temporary_summon") or u.has_meta("mirage_decoy"):
				combat_unit = false
			elif u.has_method("can_build") and u.can_build():
				combat_unit = false
			elif "data" in u:
				var data_value: Variant = u.get("data")
				if data_value is Dictionary:
					var unit_data: Dictionary = data_value as Dictionary
					combat_unit = not bool(unit_data.get("can_build", false))
		GameState.record_unit_spawned(team, combat_unit)


func remove_unit(u: Object) -> void:
	units.erase(u)


func has_researched_tech(tech_id: StringName) -> bool:
	return researched_techs.has(tech_id)


func add_researched_tech(tech_id: StringName) -> void:
	researched_techs[tech_id] = true


func researched_tech_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for tech_id in researched_techs.keys():
		out.append(StringName(tech_id))
	return out


func has_keep() -> bool:
	for b in buildings:
		if not is_instance_valid(b):
			continue
		if b.has_method("is_keep") and b.is_keep():
			return true
	return false


func army_strength() -> int:
	var total := 0
	for u in units:
		if is_instance_valid(u) and u.has_method("get_cost"):
			total += u.get_cost()
	return total


func count_buildings_of(building_id: StringName) -> int:
	var n := 0
	for b in buildings:
		if not is_instance_valid(b) or not b.has_method("get_building_id"):
			continue
		if FactionDB.building_satisfies_requirement(b.get_building_id(), building_id):
			n += 1
	return n


func count_finished_buildings_of(building_id: StringName) -> int:
	var n := 0
	for b in buildings:
		if not is_instance_valid(b):
			continue
		if "dead" in b and b.dead:
			continue
		if "under_construction" in b and b.under_construction:
			continue
		if b.has_method("get_building_id") and FactionDB.building_satisfies_requirement(b.get_building_id(), building_id):
			n += 1
	return n


func has_finished_building(building_id: StringName) -> bool:
	for b in buildings:
		if not is_instance_valid(b):
			continue
		if "dead" in b and b.dead:
			continue
		if "under_construction" in b and b.under_construction:
			continue
		if b.has_method("get_building_id") and FactionDB.building_satisfies_requirement(b.get_building_id(), building_id):
			return true
	return false
