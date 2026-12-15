extends RefCounted
## Native single-player snapshot. Separate from MatchSave's 3D/LAN schema.
## Object references are replaced by snapshot-local ids; get_var never allows
## object deserialization. The fields below are an explicit state contract.
const VERSION := 1
const SLOT_COUNT := 3
const DIR := "user://saves/native2d"
const MAX_BYTES := 33554432
const Coords := preload("res://scripts/native2d/world_coords.gd")
const UnitBody := preload("res://scripts/native2d/unit_2d.gd")
const BuildingBody := preload("res://scripts/native2d/building_2d.gd")
const PropBody := preload("res://scripts/native2d/prop_2d.gd")
const CorpseBody := preload("res://scripts/native2d/corpse_2d.gd")
const SquadScript := preload("res://scripts/core/squad.gd")
const UNIT_FIELDS := [
	"data", "hp", "max_hp", "state", "move_target", "squad_id", "attack_cooldown_left",
	"_attack_move_goal", "_resume_attack_move", "_build_pending_id", "_build_target_pos",
	"_repair_accum", "_harvest_returning", "_harvest_cargo", "_harvest_accum",
	"_attack_anim_left", "_applied_techs", "_charge_first_hit_used", "_dodge_first_attack_used",
	"_buffs", "_skullpaint_frenzy_active", "_skullpaint_frenzy_time_left",
	"level", "xp", "_power_cooldowns", "temporary_time_left",
	"_knockback_velocity", "_knockback_left", "_captain_heal_accum", "_caravan_gold_accum",
	"_cold_endurance_idle_time", "_cold_endurance_heal_accum",
	"_censurer_chant_damage_accum", "_censurer_chant_regen_idle_time", "_censurer_chant_regen_accum",
]
const TACTICAL_FIELDS := ["holding_position", "patrol_active", "patrol_origin", "patrol_destination", "patrol_returning", "_march_engagement_origin", "_breach_engagement"]
const UNIT_LINKS := ["target", "_build_spawned", "_repair_target", "_harvest_target", "_harvest_dropoff"]
const UNIT_META := ["temporary_summon", "temporary_lifetime", "mirage_decoy", "husk_rebirthed", "reanimated_husk", "walking_oak_path_blocker", "ai_withdraw_until", "ai_scout_until", "ai_guard_site", "ai_guard_goal", "ai_evac_until", "ai_wave_objective", "ai_wave_rally", "ai_wave_deadline", "ai_wave_occupation_until", "ai_wave_cohort", "ai_wave_flank", "ai_wave_formation_size"]
const BUILDING_FIELDS := [
	"data", "hp", "max_hp", "under_construction", "build_time_left", "current_train_left",
	"has_rally", "rally_point", "tier", "upgrading_producer", "researching_tech",
	"producer_upgrade_left", "_producer_upgrade_target", "tech_research_left", "_tech_research_target",
	"_tower_cd_left", "_train_speed_buffs",
]
const GAME_FIELDS := [
	"match_stats", "faction_power_points", "faction_power_cooldowns", "faction_power_passive_accum",
	"faction_power_resource_accum", "faction_power_once_used", "faction_power_death_log",
	"_native_hero_once", "_base_under_attack_last_time",
]

class SavedDamageSource:
	extends RefCounted
	var team: int
	var hero: bool
	func _init(owner: int, was_hero: bool) -> void:
		team = owner
		hero = was_hero
	func is_hero() -> bool:
		return hero


static func slot_path(slot: int) -> String:
	return DIR + "/slot_%d.save" % slot


static func slot_exists(slot: int) -> bool:
	return slot >= 1 and slot <= SLOT_COUNT and FileAccess.file_exists(slot_path(slot))


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}


static func save_slot(world: Node, slot: int) -> Dictionary:
	if slot < 1 or slot > SLOT_COUNT:
		return _failure("Slot inválido")
	if not GameState.match_active or not GameState.native_2d_match or MultiplayerState.has_multiplayer_match():
		return _failure("Apenas partidas 2D locais em andamento")
	return save_to_path(capture(world), slot_path(slot))


static func read_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > SLOT_COUNT:
		return _failure("Slot inválido")
	return read_from_path(slot_path(slot))


static func save_to_path(snapshot: Dictionary, path: String) -> Dictionary:
	var checked: Dictionary = validate(snapshot)
	if not checked.ok:
		return checked
	var parent: String = ProjectSettings.globalize_path(path.get_base_dir())
	var mkdir_result: Error = DirAccess.make_dir_recursive_absolute(parent)
	if mkdir_result != OK and not DirAccess.dir_exists_absolute(parent):
		return _failure("Não foi possível criar o diretório")
	# Write a complete temporary file before replacing the previous slot.
	var temp: String = path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return _failure("Não foi possível gravar o arquivo")
	file.store_var(snapshot, false)
	file.flush()
	var result: Error = file.get_error()
	file.close()
	if result != OK:
		return _failure("Erro de gravação")
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path)) != OK:
		return _failure("Não foi possível substituir o slot")
	return {"ok": true, "path": path}


static func read_from_path(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failure("Slot vazio ou indisponível")
	if file.get_length() < 4 or file.get_length() > MAX_BYTES:
		file.close()
		return _failure("Tamanho de arquivo inválido")
	var parsed: Variant = file.get_var(false)
	file.close()
	if not parsed is Dictionary:
		return _failure("Arquivo 2D inválido")
	var checked: Dictionary = validate(parsed)
	if not checked.ok:
		return checked
	return {"ok": true, "snapshot": parsed}


static func _copy(value: Variant) -> Variant:
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value


static func _fields(node: Object, names: Array) -> Dictionary:
	var out: Dictionary = {}
	for name in names:
		out[name] = _copy(node.get(name))
	return out


static func _apply_fields(node: Object, values: Dictionary, names: Array) -> void:
	for name in names:
		node.set(name, _copy(values[name]))


static func _ref(actor: Variant, refs: Dictionary) -> int:
	if not is_instance_valid(actor):
		return 0
	return int(refs.get(actor.get_instance_id(), 0))


static func _ref_array(values: Array, refs: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for actor in values:
		var id: int = _ref(actor, refs)
		if id != 0:
			out.append(id)
	return out


static func capture(world: Node) -> Dictionary:
	var buildings: Array = []
	var units: Array = []
	var props: Array = []
	var corpses: Array = []
	var blockers: Array = []
	var refs: Dictionary = {}
	var march_ids: Dictionary = {}
	var serial: int = 0
	for actor in world.actors.get_children():
		if actor is Node2D and not actor.is_queued_for_deletion() and (("dead" in actor and not actor.dead) or (actor.has_method("is_natural_resource_2d") and actor.is_natural_resource_2d())):
			serial += 1
			refs[actor.get_instance_id()] = serial
	for actor in world.actors.get_children():
		if not actor is Node2D or actor.is_queued_for_deletion():
			continue
		var id: int = _ref(actor, refs)
		if id > 0 and actor.has_method("is_native_rts_unit"):
			var links: Dictionary = {}
			for key in UNIT_LINKS:
				links[key] = _ref(actor.get(key), refs)
			var meta: Dictionary = {}
			for key in UNIT_META:
				if actor.has_meta(key):
					meta[key] = actor.get_meta(key)
			var effects: Array = []
			for effect in actor._status_effects:
				var row: Dictionary = effect.duplicate()
				var source: Variant = row.get("source", null)
				row.erase("source")
				row["source_ref"] = _ref(source, refs)
				row["source_team"] = int(source.get("team")) if is_instance_valid(source) and "team" in source else 0
				row["source_hero"] = bool(source.is_hero()) if is_instance_valid(source) and source.has_method("is_hero") else false
				effects.append(row)
			# Runtime tokens and WeakRefs never enter the serialized snapshot.
			# A snapshot-local number identifies members of the same order.
			var march_id: int = 0
			if not actor._march_group.is_empty() and _march_state(actor.state, actor._resume_attack_move):
				var token: RefCounted = actor._march_group.token
				var token_id: int = token.get_instance_id()
				if not march_ids.has(token_id):
					march_ids[token_id] = march_ids.size() + 1
				march_id = int(march_ids[token_id])
			units.append({"ref": id, "id": actor.unit_id, "team": actor.team, "at": actor.world_position_2d(), "fields": _fields(actor, UNIT_FIELDS + TACTICAL_FIELDS), "cargo_resource": actor.harvest_resource_2d(), "tool_equipped": actor.tool_equipped_2d, "links": links, "meta": meta, "effects": effects, "march_group": march_id})
		elif id > 0 and actor.has_method("get_building_id"):
			buildings.append({"ref": id, "id": actor.building_id, "team": actor.team, "at": actor.world_position_2d(), "fields": _fields(actor, BUILDING_FIELDS), "agriculture_progress": actor.agriculture_progress, "gate_progress": actor.gate_progress, "gate_target_open": actor.gate_target_open, "queue": actor.queue.duplicate(), "tags": actor.queue_squad_tags.duplicate()})
		elif "prop_id" in actor:
			props.append({"ref": id, "remaining": actor.resource_remaining, "id": actor.prop_id, "at": Coords.to_world(actor.global_position), "scale": actor.size_multiplier, "regrown": actor.is_in_group("regrown_trees"), "team": int(actor.get_meta("team", 0))})
		elif actor.has_method("available") and actor.is_in_group("corpses") and actor.available():
			corpses.append({"at": actor.world_position_2d(), "time": actor.time_left, "team": actor.get_meta("team", 0), "unit_id": actor.get_meta("unit_id", &""), "faction": actor.get_meta("faction", &"")})
		elif actor.is_in_group("temporary_path_blockers") and not actor.expired:
			blockers.append({"at": Coords.to_world(actor.global_position), "radius": actor.radius, "time": actor.time_left})
	var players: Array = []
	for key in GameState.players:
		var player = GameState.get_player(int(key))
		players.append({"team": player.team, "kind": player.kind, "faction": player.faction_id, "gold": player.gold, "grain": player.grain, "meat": player.meat, "flour": player.flour, "bread": player.bread, "prepared_meat": player.prepared_meat, "iron_ore": player.iron_ore, "iron": player.iron, "wood": player.wood, "stone": player.stone, "planks": player.planks, "tools": player.tools, "food_elapsed": player.food_cycle_elapsed_2d, "food_supplied": player.food_supplied_2d, "food_started": player.food_cycle_started_2d, "food_shortage_cycles": player.food_shortage_cycles_2d, "techs": player.researched_techs.duplicate(true), "respawns": player.pending_hero_respawns.duplicate(true)})
	var groups: Dictionary = {}
	for key in Selection.groups:
		groups[key] = _ref_array(Selection.groups[key], refs)
	var ai: Dictionary = {}
	if is_instance_valid(world.ai_controller):
		var controller: Node = world.ai_controller
		ai = {"think": controller._think_timer, "wave": controller._wave_timer, "income": controller._income_handicap_timer, "rng": controller._rng.state, "recon_sectors": controller._recon_sectors.duplicate(true), "recon_objectives": controller._recon_objectives.duplicate(true), "next_scout": controller._next_scout_time, "known_outposts": controller._known_outposts.duplicate(), "lost_outposts": controller._lost_outposts.duplicate(true)}
	var fog: Dictionary = {}
	if is_instance_valid(world.fog):
		fog = {"explored": world.fog._explored.duplicate(), "reveals": world.fog._reveals.duplicate(true), "dimensions": world.fog.dimensions}
	return {
		"format": "dead_harvest_native_2d", "version": VERSION,
		"map": world.map_data.duplicate(true), "time": GameState.match_time,
		"human_team": GameState.human_team, "ai_team": GameState.ai_team,
		"difficulty": MapSession.selected_ai_difficulty, "enable_ai": world.enable_ai, "enable_fog": world.enable_fog,
		"players": players, "game": _fields(GameState, GAME_FIELDS),
		"buildings": buildings, "units": units, "props": props, "corpses": corpses, "blockers": blockers,
		"pending_husks": world._pending_husk_rebirths.duplicate(true),
		"groups": groups, "selection": _ref_array(Selection.units, refs), "selected_building": _ref(Selection.building, refs),
		"squad_serial": SquadScript.training_serial(), "world_squad_counter": world._squad_counter,
		"camera_at": world.camera.position, "camera_zoom": world.camera.zoom, "fog": fog, "ai": ai,
	}


static func _has_fields(values: Variant, names: Array) -> bool:
	if not values is Dictionary:
		return false
	for name in names:
		if not values.has(name):
			return false
	return true


static func _march_state(state: int, resumes_attack_move: bool) -> bool:
	return state in [UnitBody.STATE_MOVE, UnitBody.STATE_ATTACK_MOVE] or (state == UnitBody.STATE_ATTACK and resumes_attack_move)


static func validate(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("format", "") != "dead_harvest_native_2d" or int(snapshot.get("version", -1)) != VERSION:
		return _failure("Versão de salvamento incompatível")
	for key in ["players", "buildings", "units", "props", "corpses", "blockers", "pending_husks", "selection"]:
		if not snapshot.get(key) is Array:
			return _failure("Seção ausente: " + key)
	for key in ["map", "game", "groups", "fog", "ai"]:
		if not snapshot.get(key) is Dictionary:
			return _failure("Seção inválida: " + key)
	if not _has_fields(snapshot.game, GAME_FIELDS):
		return _failure("Estado global incompleto")
	for key in GAME_FIELDS:
		if not snapshot.game[key] is Dictionary:
			return _failure("Estado global inválido")
	var size: Variant = snapshot.map.get("size")
	if not size is Array or size.size() != 2:
		return _failure("Dimensão de mapa inválida")
	var extent := Vector2(float(size[0]), float(size[1]))
	if not extent.is_finite() or extent.x <= 0 or extent.y <= 0 or extent.x > 1024 or extent.y > 1024:
		return _failure("Dimensão de mapa fora do limite")
	var bounds := Rect2(-extent * 0.5, extent)
	var ai_data: Dictionary = snapshot.ai
	var sectors: Variant = ai_data.get("recon_sectors", {})
	var objectives: Variant = ai_data.get("recon_objectives", {})
	var known: Variant = ai_data.get("known_outposts", [])
	var lost: Variant = ai_data.get("lost_outposts", {})
	if not known is Array or not lost is Dictionary or known.size() > 20000 or lost.size() > 20000:
		return _failure("Registro de postos avançados inválido")
	for point in known:
		if not point is Vector2 or not point.is_finite() or not bounds.grow(5).has_point(point):
			return _failure("Posição de posto avançado inválida")
	for point in lost:
		if not point is Vector2 or not point.is_finite() or not bounds.grow(5).has_point(point):
			return _failure("Posição de reconquista inválida")
		var entry: Variant = lost[point]
		if not entry is Dictionary or not _has_fields(entry, ["lost", "retry"]):
			return _failure("Registro de reconquista inválido")
		for key in ["lost", "retry"]:
			if not (entry[key] is int or entry[key] is float) or not is_finite(float(entry[key])):
				return _failure("Tempo de reconquista inválido")

	if not sectors is Dictionary or not objectives is Dictionary or sectors.size() > 20000 or objectives.size() > 20000:
		return _failure("Memória de reconhecimento inválida")
	for cell in sectors:
		if not cell is Vector2i or not bounds.grow(12).has_point((Vector2(cell) + Vector2(0.5, 0.5)) * 12.0):
			return _failure("Setor de reconhecimento inválido")
		if not (sectors[cell] is float or sectors[cell] is int) or not is_finite(float(sectors[cell])):
			return _failure("Tempo de reconhecimento inválido")
	for point in objectives:
		if not point is Vector2 or not point.is_finite() or not bounds.grow(5).has_point(point):
			return _failure("Objetivo de reconhecimento inválido")
		var entry: Variant = objectives[point]
		if not entry is Dictionary or not _has_fields(entry, ["kind", "seen", "hp_ratio"]) or entry.kind not in ["economy", "production", "defense"]:
			return _failure("Registro de reconhecimento inválido")
		if not (entry.seen is float or entry.seen is int) or not (entry.hp_ratio is float or entry.hp_ratio is int):
			return _failure("Atributos de reconhecimento inválidos")
		if not is_finite(float(entry.seen)) or not is_finite(float(entry.hp_ratio)) or float(entry.hp_ratio) < 0.0 or float(entry.hp_ratio) > 1.0:
			return _failure("Atributos de reconhecimento inválidos")

	if snapshot.units.size() + snapshot.buildings.size() > 20000:
		return _failure("Quantidade de entidades inválida")
	var teams: Dictionary = {}
	for row in snapshot.players:
		if not row is Dictionary or not row.get("techs") is Dictionary or not row.get("respawns") is Array:
			return _failure("Jogador inválido")
		var team: int = int(row.get("team", 0))
		if team <= 0 or teams.has(team) or not FactionDB.factions.has(StringName(row.get("faction", ""))) or int(row.get("gold", -1)) < 0:
			return _failure("Facção ou recursos inválidos")
		for key in ["grain", "meat", "flour", "bread", "prepared_meat", "iron_ore", "iron", "wood", "stone", "planks", "tools"]:
			if int(row.get(key, 0)) < 0:
				return _failure("Estoque de recurso inválido")
		var food_elapsed: float = float(row.get("food_elapsed", 0.0))
		if not is_finite(food_elapsed) or food_elapsed < 0.0 or food_elapsed >= 30.0 or not row.get("food_supplied", false) is bool or not row.get("food_started", false) is bool:
			return _failure("Ciclo alimentar inválido")
		var shortage_cycles: Variant = row.get("food_shortage_cycles", 0)
		if not shortage_cycles is int or int(shortage_cycles) < 0 or int(shortage_cycles) > Player.FOOD_GRACE_CYCLES_2D + 1:
			return _failure("Estado de fome inválido")
		teams[team] = true
	if not teams.has(int(snapshot.get("human_team", 0))) or not teams.has(int(snapshot.get("ai_team", 0))):
		return _failure("Equipes ausentes")
	var ids: Dictionary = {}
	var march_teams: Dictionary = {}
	for kind in ["buildings", "units"]:
		for row in snapshot[kind]:
			if not row is Dictionary or not row.get("at") is Vector2 or not row.at.is_finite() or not bounds.grow(5).has_point(row.at):
				return _failure("Posição de entidade inválida")
			if not teams.has(int(row.get("team", 0))) or int(row.get("ref", 0)) <= 0 or ids.has(int(row.ref)):
				return _failure("Referência de entidade inválida")
			ids[int(row.ref)] = true
			var fields: Variant = row.get("fields")
			if not _has_fields(fields, UNIT_FIELDS if kind == "units" else BUILDING_FIELDS):
				return _failure("Atributos incompletos")
			if not fields.get("data") is Dictionary or int(fields.get("hp", 0)) <= 0 or int(fields.get("max_hp", 0)) < int(fields.hp):
				return _failure("Atributos de vida inválidos")
			var uid: StringName = StringName(row.get("id", ""))
			if kind == "units":
				if FactionDB.unit(uid).is_empty() or not row.get("links") is Dictionary or not row.get("meta") is Dictionary or not row.get("effects") is Array:
					return _failure("Unidade inválida")
				var march_id: Variant = row.get("march_group", 0)
				if not march_id is int or march_id < 0 or march_id > snapshot.units.size():
					return _failure("Grupo de marcha inválido")
				if march_id > 0:
					if not _march_state(int(fields.state), bool(fields._resume_attack_move)):
						return _failure("Estado de marcha inválido")
					if march_teams.has(march_id) and int(march_teams[march_id]) != int(row.team):
						return _failure("Grupo de marcha com equipes diferentes")
					march_teams[march_id] = int(row.team)
				if not row.get("tool_equipped", false) is bool:
					return _failure("Ferramenta equipada inválida")
				if StringName(row.get("cargo_resource", &"gold")) not in [&"gold", &"wood", &"stone"]:
					return _failure("Tipo de carga inválido")
				if row.meta.has("ai_evac_until") and (not (row.meta.ai_evac_until is float or row.meta.ai_evac_until is int) or not is_finite(float(row.meta.ai_evac_until))):
					return _failure("Tempo de evacuação inválido")
				for key in ["ai_wave_objective", "ai_wave_rally"]:
					if row.meta.has(key) and (not row.meta[key] is Vector2 or not row.meta[key].is_finite() or not bounds.grow(5).has_point(row.meta[key])):
						return _failure("Posição de ofensiva inválida")
				if row.meta.has("ai_wave_cohort") and (not row.meta.has("ai_wave_objective") or not row.meta.ai_wave_cohort is int or int(row.meta.ai_wave_cohort) <= 0 or int(row.meta.ai_wave_cohort) > 2147483647):
					return _failure("Grupo de ofensiva inválido")
				if row.meta.has("ai_wave_rally") != row.meta.has("ai_wave_deadline") or (row.meta.has("ai_wave_rally") and not row.meta.has("ai_wave_objective")):
					return _failure("Reagrupamento incompleto")
				if row.meta.has("ai_wave_formation_size") and (not row.meta.has("ai_wave_cohort") or not row.meta.ai_wave_formation_size is int or int(row.meta.ai_wave_formation_size) < 1 or int(row.meta.ai_wave_formation_size) > 20000):
					return _failure("Tamanho de formação inválido")
				if row.meta.has("ai_wave_flank") and (not row.meta.ai_wave_flank is bool or not row.meta.ai_wave_flank or not row.meta.has("ai_wave_rally") or not row.meta.has("ai_wave_cohort")):
					return _failure("Manobra de flanco inválida")
				if row.meta.has("ai_wave_deadline") and (not (row.meta.ai_wave_deadline is float or row.meta.ai_wave_deadline is int) or not is_finite(float(row.meta.ai_wave_deadline))):
					return _failure("Prazo de reagrupamento inválido")
				if row.meta.has("ai_wave_occupation_until") and (not row.meta.has("ai_wave_objective") or row.meta.has("ai_wave_rally") or not (row.meta.ai_wave_occupation_until is float or row.meta.ai_wave_occupation_until is int) or not is_finite(float(row.meta.ai_wave_occupation_until))):
					return _failure("Prazo de ocupação inválido")
				for key in ["ai_guard_site", "ai_guard_goal"]:
					if row.meta.has(key) and (not row.meta[key] is Vector2 or not row.meta[key].is_finite() or not bounds.grow(5).has_point(row.meta[key])):
						return _failure("Posição de guarnição inválida")
				if row.meta.has("ai_guard_site") != row.meta.has("ai_guard_goal"):
					return _failure("Guarnição incompleta")
				for key in TACTICAL_FIELDS:
					if not fields.has(key):
						continue
					if key in ["patrol_origin", "patrol_destination"]:
						if not fields[key] is Vector2 or not fields[key].is_finite():
							return _failure("Posição de patrulha inválida")
					elif key == "_march_engagement_origin":
						if fields[key] != null and (not fields[key] is Vector2 or not fields[key].is_finite()):
							return _failure("Origem de combate inválida")
					elif not fields[key] is bool:
						return _failure("Ordem tática inválida")
				if int(fields.state) < 0 or int(fields.state) > 7 or int(fields.state) == UnitBody.STATE_DEAD:
					return _failure("Estado de unidade inválido")
			else:
				if FactionDB.building(uid).is_empty() or not row.get("queue") is Array or not row.get("tags") is Array or row.queue.size() != row.tags.size():
					return _failure("Construção ou fila inválida")
				if uid == &"realm_gate":
					var progress: float = float(row.get("gate_progress", 0.0))
					if not is_finite(progress) or progress < 0.0 or progress > 1.0 or not row.get("gate_target_open", false) is bool:
						return _failure("Estado de portão inválido")
				if int(fields.tier) < 1 or int(fields.tier) > 3:
					return _failure("Nível de torre inválido")
				for train_id in row.queue:
					if FactionDB.unit(StringName(train_id)).is_empty():
						return _failure("Fila de treinamento inválida")
	for kind in ["props", "corpses", "blockers", "pending_husks"]:
		for row in snapshot[kind]:
			if not row is Dictionary or not row.get("at") is Vector2 or not row.at.is_finite() or not bounds.grow(5).has_point(row.at):
				return _failure("Objeto temporário inválido")
			if kind == "props":
				var prop_ref: int = int(row.get("ref", 0))
				if prop_ref < 0 or (prop_ref > 0 and ids.has(prop_ref)) or int(row.get("remaining", 0)) < 0:
					return _failure("Recurso natural inválido")
				if prop_ref > 0:
					ids[prop_ref] = true
	if not snapshot.get("camera_at") is Vector2 or not snapshot.get("camera_zoom") is Vector2:
		return _failure("Câmera inválida")
	return {"ok": true}


static func restore_players(snapshot: Dictionary) -> void:
	GameState.reset_match()
	GameState.human_team = int(snapshot.human_team)
	GameState.ai_team = int(snapshot.ai_team)
	MapSession.select_ai_difficulty(StringName(snapshot.get("difficulty", "normal")))
	for row in snapshot.players:
		var team: int = int(row.team)
		var faction: StringName = StringName(row.faction)
		GameState.register_player(team, int(row.kind), faction, int(row.gold))
		var player = GameState.get_player(team)
		player.grain = maxi(0,int(row.get("grain",0)))
		player.meat = maxi(0,int(row.get("meat",0)))
		player.flour = maxi(0, int(row.get("flour", 0)))
		player.bread = maxi(0, int(row.get("bread", 0)))
		player.prepared_meat = maxi(0, int(row.get("prepared_meat", 0)))
		player.iron_ore = maxi(0, int(row.get("iron_ore", 0)))
		player.iron = maxi(0, int(row.get("iron", 0)))
		player.wood = maxi(0, int(row.get("wood", 0)))
		player.stone = maxi(0, int(row.get("stone", 0)))
		player.planks = maxi(0, int(row.get("planks", 0)))
		player.tools = maxi(0, int(row.get("tools", 0)))
		player.food_cycle_elapsed_2d = float(row.get("food_elapsed", 0.0))
		player.food_supplied_2d = bool(row.get("food_supplied", false))
		player.food_cycle_started_2d = bool(row.get("food_started", false))
		player.food_shortage_cycles_2d = int(row.get("food_shortage_cycles", 0))
		player.researched_techs = row.techs.duplicate(true)
		player.pending_hero_respawns.assign(row.respawns)
		if team == GameState.human_team:
			MapSession.set_human_faction(faction)
		elif team == GameState.ai_team:
			MapSession.set_ai_faction(faction)
	GameState.native_2d_match = true


static func restore_actors(world: Node, snapshot: Dictionary) -> void:
	var refs: Dictionary = {}
	SquadScript.preserve_training_serial(int(snapshot.get("squad_serial", 0)))
	world._squad_counter = int(snapshot.get("world_squad_counter", 0))
	# Static shapes are in place before units start resolving orders.
	for row in snapshot.props:
		var prop = PropBody.new()
		prop.setup(StringName(row.id), float(row.scale))
		prop.resource_remaining = clampi(int(row.get("remaining", prop.resource_remaining)), 0, prop.resource_remaining)
		prop.position = Coords.to_pixels(row.at)
		if bool(row.regrown):
			prop.set_meta("team", int(row.team))
			prop.add_to_group("regrown_trees")
		if prop.prop_id == &"water_pool":
			prop.z_index = -2
		world.actors.add_child(prop)
		if int(row.get("ref", 0)) > 0:
			refs[int(row.ref)] = prop
	for row in snapshot.buildings:
		var actor = BuildingBody.new()
		actor.setup(StringName(row.id), int(row.team), not bool(row.fields.under_construction))
		actor.position = Coords.to_pixels(row.at)
		_apply_fields(actor, row.fields, BUILDING_FIELDS)
		var cycle: float = float(actor.realm_recipe_2d().get("seconds", 24.0 if actor.building_id == &"wheat_field" else 30.0))
		actor.agriculture_progress = clampf(float(row.get("agriculture_progress", 0.0)), 0.0, cycle - 0.001)
		actor.gate_progress = clampf(float(row.get("gate_progress", 0.0)), 0.0, 1.0)
		actor.gate_target_open = bool(row.get("gate_target_open", false))
		actor.queue.assign(row.queue)
		actor.queue_squad_tags.assign(row.tags)
		world.actors.add_child(actor)
		refs[int(row.ref)] = actor
	for row in snapshot.units:
		var actor = UnitBody.new()
		actor.setup(StringName(row.id), int(row.team))
		actor.position = Coords.to_pixels(row.at)
		for key in UNIT_META:
			if row.meta.has(key):
				actor.set_meta(key, row.meta[key])
		_apply_fields(actor, row.fields, UNIT_FIELDS)
		for field in TACTICAL_FIELDS:
			if row.fields.has(field):
				actor.set(field, _copy(row.fields[field]))
		world.actors.add_child(actor)
		refs[int(row.ref)] = actor
		if actor.squad_id != &"":
			SquadScript.assign(actor)
	# Hero auras can alter HP while objects register. Restore exact saved
	# runtime fields after every actor is present, then reconnect the links.
	for row in snapshot.buildings:
		var actor: Node = refs[int(row.ref)]
		_apply_fields(actor, row.fields, BUILDING_FIELDS)
		if actor.upgrading_producer or actor.researching_tech:
			actor._refresh_work_look()
		actor.refresh_wall_damage_2d()
		actor.queue_redraw()
	for row in snapshot.units:
		var actor: Node = refs[int(row.ref)]
		_apply_fields(actor, row.fields, UNIT_FIELDS)
		for field in TACTICAL_FIELDS:
			if row.fields.has(field):
				actor.set(field, _copy(row.fields[field]))
		actor._harvest_resource = StringName(row.get("cargo_resource", &"gold"))
		actor.tool_equipped_2d = bool(row.get("tool_equipped", false))
		for key in UNIT_LINKS:
			actor.set(key, refs.get(int(row.links.get(key, 0)), null))
		if actor.state == UnitBody.STATE_HARVEST:
			if is_instance_valid(actor._harvest_target) and actor._harvest_target.has_method("assign_harvester"):
				if not actor._harvest_target.assign_harvester(actor):
					actor.stop()
			elif actor._harvest_cargo > 0:
				actor._harvest_returning = true
			else:
				actor.stop()
		actor._status_effects.clear()
		for saved in row.effects:
			if not saved is Dictionary:
				continue
			var effect: Dictionary = saved.duplicate(true)
			var source: Variant = refs.get(int(effect.get("source_ref", 0)), null)
			if source == null and int(effect.get("source_team", 0)) > 0:
				source = SavedDamageSource.new(int(effect.source_team), bool(effect.get("source_hero", false)))
			effect.erase("source_ref")
			effect.erase("source_team")
			effect.erase("source_hero")
			effect["source"] = source
			actor._status_effects.append(effect)
		actor._path.clear()
		actor._nav_revision = -1
		actor.queue_redraw()
	# Restore the shared order only after all units and their state exist.
	# Units fighting during attack-move keep membership until they resume.
	var marches: Dictionary = {}
	for row in snapshot.units:
		var march_id: int = int(row.get("march_group", 0))
		if march_id == 0:
			continue
		var actor: Node = refs[int(row.ref)]
		if not _march_state(actor.state, actor._resume_attack_move):
			continue
		if not marches.has(march_id):
			var members: Array[WeakRef] = []
			marches[march_id] = {"token": RefCounted.new(), "members": members, "tick": -1, "pace": INF}
		marches[march_id].members.append(weakref(actor))
	for group in marches.values():
		if group.members.size() < 2:
			continue
		for member in group.members:
			var actor: Node = member.get_ref()
			actor.set_march_group_2d(group)
	for row in snapshot.corpses:
		var corpse = CorpseBody.new()
		corpse.position = Coords.to_pixels(row.at)
		corpse.time_left = float(row.time)
		for key in ["team", "unit_id", "faction"]:
			corpse.set_meta(key, row[key])
		world.actors.add_child(corpse)
	for row in snapshot.blockers:
		world.spawn_temporary_blocker_2d(row.at, float(row.radius), float(row.time))
	world._pending_husk_rebirths.assign(snapshot.pending_husks)
	_apply_fields(GameState, snapshot.game, GAME_FIELDS)
	GameState.match_time = float(snapshot.get("time", 0.0))
	for key in snapshot.groups:
		var group: Array = []
		for id in snapshot.groups[key]:
			if refs.has(int(id)):
				group.append(refs[int(id)])
		Selection.groups[int(key)] = group
	if refs.has(int(snapshot.get("selected_building", 0))):
		Selection.select_building(refs[int(snapshot.selected_building)])
	else:
		var selected: Array = []
		for id in snapshot.selection:
			if refs.has(int(id)):
				selected.append(refs[int(id)])
		Selection.select_units(selected)


static func restore_fog(fog: Node, snapshot: Dictionary) -> void:
	var saved: Dictionary = snapshot.fog
	if saved.get("dimensions") == fog.dimensions and saved.get("explored") is PackedByteArray and saved.explored.size() == fog._explored.size():
		fog._explored = saved.explored.duplicate()
		if saved.get("reveals") is Array:
			fog._reveals.assign(saved.reveals)


static func restore_ai(controller: Node, snapshot: Dictionary) -> void:
	if snapshot.ai.is_empty():
		return
	controller._think_timer = float(snapshot.ai.get("think", 0.0))
	controller._wave_timer = float(snapshot.ai.get("wave", 0.0))
	controller._income_handicap_timer = float(snapshot.ai.get("income", 0.0))
	controller._rng.state = int(snapshot.ai.get("rng", controller._rng.state))
	controller._recon_sectors = snapshot.ai.get("recon_sectors", {}).duplicate(true)
	controller._recon_objectives = snapshot.ai.get("recon_objectives", {}).duplicate(true)
	controller._next_scout_time = float(snapshot.ai.get("next_scout", 90.0))
	controller._known_outposts.assign(snapshot.ai.get("known_outposts", []))
	controller._lost_outposts = snapshot.ai.get("lost_outposts", {}).duplicate(true)
