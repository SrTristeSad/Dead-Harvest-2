extends RefCounted
## Shared player registration and faction remapping extracted verbatim from MapWorldBuilder.

static func register_players(map: Dictionary) -> void:
	GameState.reset_match()
	var multiplayer_active: bool = MultiplayerState.has_multiplayer_match()
	if multiplayer_active:
		MultiplayerState.apply_match_to_game_state()
	var human_team: int = 0
	var ai_team: int = 0
	for p in map.get("players", []):
		var team: int = int(p.get("team", 0))
		var kind_name: StringName = StringName(String(p.get("kind", "human")))
		var kind: int = GameState.HUMAN if kind_name == &"human" else GameState.AI
		var faction: StringName = FactionDB.normalize_faction_id(StringName(String(p.get("faction", "dardanor"))))
		if multiplayer_active:
			kind = MultiplayerState.player_kind_for_team(team)
			var multiplayer_faction: StringName = MultiplayerState.faction_for_team(team)
			if multiplayer_faction != &"":
				faction = FactionDB.normalize_faction_id(multiplayer_faction)
		else:
			# If setup screens picked factions, override map defaults with the
			# canonical human/AI selections.
			if kind == GameState.HUMAN and MapSession.selected_faction_gameplay != &"":
				faction = FactionDB.normalize_faction_id(MapSession.selected_faction_gameplay)
			elif kind == GameState.AI and MapSession.selected_ai_faction_gameplay != &"":
				faction = FactionDB.normalize_faction_id(MapSession.selected_ai_faction_gameplay)
		var gold: int = int(p.get("starting_gold", 500))
		GameState.register_player(team, kind, faction, gold)
		if multiplayer_active:
			if team == MultiplayerState.local_team:
				human_team = team
			elif team == MultiplayerState.remote_team:
				ai_team = team
		elif kind_name == &"human":
			human_team = team
		else:
			ai_team = team
	if human_team > 0:
		GameState.human_team = human_team
	if ai_team > 0:
		GameState.ai_team = ai_team


static func resolve_unit_id_for_team(unit_id: StringName, team: int) -> StringName:
	var normalized: StringName = FactionDB.normalize_unit_id(unit_id)
	var unit_data: Dictionary = FactionDB.unit(normalized)
	if unit_data.is_empty():
		return normalized
	var p = GameState.get_player(team)
	if p == null:
		return normalized
	var player_faction: StringName = FactionDB.normalize_faction_id(p.faction_id)
	if unit_data.get("faction", &"") == player_faction:
		return normalized
	var replacement: StringName = _unit_for_archetype(player_faction, unit_data.get("archetype", &""))
	return replacement if replacement != &"" else normalized


static func _unit_for_archetype(faction_id: StringName, archetype: StringName) -> StringName:
	for building_id: StringName in [&"keep", &"barracks", &"archery", &"stable"]:
		for candidate: StringName in FactionDB.producer_units(faction_id, building_id):
			var data: Dictionary = FactionDB.unit(candidate)
			if data.get("archetype", &"") == archetype:
				return candidate
	return &""

