extends StaticBody2D
## The original building catalog determines footprint, HP, cost and identity.
## Original construction, training, harvest capacity and base tower attack rules.
## Producer upgrades, research and faction-specific bonuses remain pending.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const Art := preload("res://scripts/visual/tiny_swords_building.gd")
var building_id: StringName
var team: int
var data: Dictionary = {}
var hp: int
var max_hp: int
var dead: bool = false
var under_construction: bool = false
var selected: bool = false
var _sprite: Sprite2D
var _owner: String
const SquadScript := preload("res://scripts/core/squad.gd")
signal died(building: Node)
signal build_progress(ratio: float)
signal build_complete
signal queue_changed
var build_time_left: float = 0.0
var queue: Array[StringName] = []
var queue_squad_tags: Array[StringName] = []
var current_train_left: float = 0.0
var has_rally: bool = false
var rally_point: Vector2 = Vector2.ZERO
var tier: int = 1
var upgrading_producer: bool = false
var researching_tech: bool = false
var _assigned_harvesters: Array = []
var _tower_cd_left: float = 0.0


func setup(id: StringName, owner_team: int, instant: bool = true) -> void:
	building_id = id
	team = owner_team
	data = FactionDB.building(id).duplicate(true)
	max_hp = int(data.get("hp", 1))
	under_construction = not instant and float(data.get("build_time", 0.0)) > 0.0
	build_time_left = float(data.get("build_time", 0.0)) if under_construction else 0.0
	@warning_ignore("integer_division")
	hp = maxi(1, max_hp / 10) if under_construction else max_hp


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Coords.to_pixels(get_footprint())
	shape.shape = rectangle
	add_child(shape)
	_owner = "native-building:%s" % str(get_instance_id())
	NavSystem.reserve_area_2d(_owner, world_position_2d(), get_footprint())
	add_to_group("buildings")
	add_to_group("buildings_team_%d" % team)
	if is_keep():
		add_to_group("keeps")
		add_to_group("keep_team_%d" % team)
	var player = GameState.get_player(team)
	if player != null:
		player.add_building(self)
	CommandBus.register_node(self, &"building")
	_make_sprite()
	if _sprite != null and under_construction:
		_sprite.modulate = Color(0.6, 0.6, 0.6, 0.75)


func _exit_tree() -> void:
	if not _owner.is_empty():
		NavSystem.release_area_2d(_owner)
	var player = GameState.get_player(team)
	if player != null:
		player.remove_building(self)


func world_position_2d() -> Vector2:
	return Coords.to_world(global_position)


func get_building_id() -> StringName:
	return building_id


func get_footprint() -> Vector2:
	return data.get("footprint", Vector2(2, 2))


func is_keep() -> bool:
	return data.get("kind", &"") == FactionDB.KIND_KEEP


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _make_sprite() -> void:
	var role: StringName = Art.role_for(building_id, FactionDB.base_producer_for(building_id))
	var spec: Dictionary = Art.asset_spec(role, team)
	if spec.is_empty():
		return
	var tex: Texture2D = Art.load_art(String(spec.path))
	if tex == null:
		return
	var region: Rect2 = spec.rect
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = region
	atlas.filter_clip = true
	_sprite = Sprite2D.new()
	_sprite.name = "BuildingSprite"
	_sprite.texture = atlas
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * (maxf(get_footprint().x, get_footprint().y) * Coords.PIXELS_PER_UNIT * 1.12 / region.size.x)
	_sprite.offset.y = -region.size.y * 0.5
	_sprite.position.y = get_footprint().y * Coords.PIXELS_PER_UNIT * 0.28
	add_child(_sprite)


func _draw() -> void:
	var size: Vector2 = Coords.to_pixels(get_footprint())
	var rect := Rect2(-size * 0.5, size)
	draw_rect(rect, Color(0.10, 0.10, 0.10, 0.25))
	if _sprite == null:
		var tint: Color = Color("#6587be") if team == GameState.human_team else Color("#af6157")
		draw_rect(rect.grow(-2.0), tint)
		draw_rect(rect.grow(-2.0), Color("#29292b"), false, 3.0)
		draw_rect(Rect2(-size.x * 0.14, -size.y * 0.10, size.x * 0.28, size.y * 0.60), Color("#343335"))
	if selected:
		draw_rect(rect.grow(4.0), Color("#aaff8e"), false, 2.0)
	if selected or under_construction or hp < max_hp:
		var bar := Rect2(-size.x * 0.4, -size.y * 0.5 - 10, size.x * 0.8, 6)
		var ratio: float = 1.0 - build_time_left / maxf(0.001, float(data.get("build_time", 1.0))) if under_construction else float(hp) / maxf(1.0, float(max_hp))
		draw_rect(bar, Color("#34292b"))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(ratio, 0, 1), bar.size.y)), Color("#e4c16a") if under_construction else Color("#7bc96c"))


func _physics_process(delta: float) -> void:
	if dead or not GameState.match_active:
		return
	if under_construction:
		_construction_tick(delta)
	elif data.kind == FactionDB.KIND_PRODUCER or data.kind == FactionDB.KIND_KEEP:
		_producer_tick(delta)
	elif data.kind == FactionDB.KIND_DEFENSE:
		_tower_tick(delta)


func _construction_tick(delta: float) -> void:
	build_time_left = maxf(0.0, build_time_left - delta)
	var ratio: float = 1.0 - build_time_left / maxf(0.001, float(data.build_time))
	hp = int(round(lerp(float(max_hp) / 10.0, float(max_hp), ratio)))
	build_progress.emit(ratio)
	if build_time_left <= 0.0:
		under_construction = false
		hp = max_hp
		if _sprite != null:
			_sprite.modulate = Color.WHITE
		build_complete.emit()
		GameState.notify_building_completed(team, building_id)
	queue_redraw()


func _effective_train_speed_mult() -> float:
	return 1.0 # Temporary: original hero/tech train-speed buffs not ported.


func _spawn_unit(uid: StringName, squad_tag: StringName = &"") -> void:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null:
		return
	var spawn_offset := Vector2(0, maxf(data.footprint.x, data.footprint.y) * 0.7 + 1.0)
	var unit: Node2D = world.spawn_unit_2d(uid, team, world_position_2d() + spawn_offset, squad_tag)
	if unit == null:
		return
	unit.move_to_2d(rally_point if has_rally else world_position_2d() + spawn_offset * 1.5)
	GameState.notify_unit_trained(team, uid)


func set_rally_2d(at: Vector2) -> void:
	rally_point = at
	has_rally = true


func _tower_tick(delta: float) -> void:
	_tower_cd_left = maxf(0.0, _tower_cd_left - delta)
	if _tower_cd_left > 0.0:
		return
	var best: float = float(data.attack_range)
	var nearest: Node2D
	for unit in get_tree().get_nodes_in_group("team_%d" % GameState.enemy_team_of(team)):
		if not is_instance_valid(unit) or not unit is Node2D or unit.dead:
			continue
		var d: float = world_position_2d().distance_to(unit.world_position_2d())
		if d < best:
			best = d
			nearest = unit
	if nearest != null:
		nearest.apply_damage(int(data.damage), self)
		_tower_cd_left = float(data.attack_cooldown)


func apply_damage(amount: int, source: Node = null) -> void:
	if dead or amount <= 0:
		return
	var killer: int = _combat_source_team(source)
	GameState.notify_base_under_attack(team, killer, building_id)
	hp = maxi(0, hp - amount)
	queue_redraw()
	if hp == 0:
		dead = true
		collision_layer = 0
		NavSystem.release_area_2d(_owner)
		for worker in _assigned_harvesters.duplicate():
			if is_instance_valid(worker):
				worker.stop()
		_assigned_harvesters.clear()
		died.emit(self)
		var player = GameState.get_player(team)
		if player != null:
			player.remove_building(self)
		GameState.record_building_destroyed(team, killer, is_keep())
		if is_keep():
			GameState.end_match(GameState.enemy_team_of(team))
		Selection.prune_invalid()
		queue_free()


func apply_builder_build_speed(multiplier: float) -> void:
	if not under_construction or multiplier <= 0.0:
		return
	var total_time: float = max(0.001, float(data.get("build_time", build_time_left)))
	var remaining_ratio: float = clampf(build_time_left / total_time, 0.0, 1.0)
	data = data.duplicate(true)
	data["build_time"] = max(0.001, total_time / multiplier)
	build_time_left = float(data.get("build_time", total_time)) * remaining_ratio

func get_faction_id() -> StringName:
	var p = GameState.get_player(team)
	if p == null:
		return &""
	return FactionDB.normalize_faction_id(p.faction_id)

func get_archetype() -> StringName:
	return &"building"

func is_economy() -> bool:
	return not data.is_empty() and data.kind == FactionDB.KIND_ECONOMY

func is_producer() -> bool:
	return not data.is_empty() and data.kind == FactionDB.KIND_PRODUCER

func is_harvest_source() -> bool:
	return is_economy() and not under_construction and not dead and harvest_gold_per_second() > 0.0

func harvest_gold_per_second() -> float:
	return float(data.get("gold_per_sec", 0.0))

func harvest_worker_capacity() -> int:
	return max(0, int(data.get("harvest_capacity", 0)))

func can_accept_harvester(worker: Node) -> bool:
	if worker == null or not is_instance_valid(worker):
		return false
	if not is_harvest_source():
		return false
	if "team" in worker and int(worker.get("team")) != team:
		return false
	_prune_harvesters()
	if _assigned_harvesters.has(worker):
		return true
	return _assigned_harvesters.size() < harvest_worker_capacity()

func assign_harvester(worker: Node) -> bool:
	if not can_accept_harvester(worker):
		return false
	if not _assigned_harvesters.has(worker):
		_assigned_harvesters.append(worker)
	return true

func active_harvester_count() -> int:
	_prune_harvesters()
	return _assigned_harvesters.size()


func unassign_harvester(worker: Node) -> void:
	_assigned_harvesters.erase(worker)

func _prune_harvesters() -> void:
	for i in range(_assigned_harvesters.size() - 1, -1, -1):
		var worker = _assigned_harvesters[i]
		if not is_instance_valid(worker):
			_assigned_harvesters.remove_at(i)
			continue
		if "state" in worker and bool(worker.get("dead")):
			_assigned_harvesters.remove_at(i)

func enqueue_unit(uid: StringName) -> bool:
	uid = FactionDB.normalize_unit_id(uid)
	if dead or under_construction or upgrading_producer or researching_tech:
		return false
	if data.kind != FactionDB.KIND_PRODUCER and data.kind != FactionDB.KIND_KEEP:
		return false
	var udata := FactionDB.unit(uid)
	if udata.is_empty():
		return false
	var p = GameState.get_player(team)
	if p == null:
		return false
	var options: Array[StringName] = FactionDB.producer_units(p.faction_id, building_id)
	if not options.has(uid):
		return false
	if not FactionDB.unit_unlocked(team, uid):
		return false
	var batch_count: int = FactionDB.unit_train_batch_count(uid)
	var train_cost: int = FactionDB.unit_train_cost(uid)
	# Cap queue size
	if queue.size() + batch_count > 8:
		return false
	if not GameState.spend(team, train_cost):
		return false
	var was_empty: bool = queue.is_empty()
	var squad_tag: StringName = SquadScript.next_training_tag(team) if batch_count > 1 else &""
	for _i in range(batch_count):
		queue.append(uid)
		queue_squad_tags.append(squad_tag)
	if was_empty:
		current_train_left = udata.train_time
	queue_changed.emit()
	return true

func _producer_tick(delta: float) -> void:
	if queue.is_empty():
		return
	current_train_left = max(0.0, current_train_left - delta * _effective_train_speed_mult())
	if current_train_left <= 0.0:
		var uid: StringName = queue.pop_front()
		var squad_tag: StringName = queue_squad_tags.pop_front() if not queue_squad_tags.is_empty() else &""
		_spawn_unit(uid, squad_tag)
		queue_changed.emit()
		if not queue.is_empty():
			var next_data := FactionDB.unit(queue[0])
			current_train_left = next_data.train_time if not next_data.is_empty() else 1.0

func heal(amount: int) -> void:
	if dead or under_construction or amount <= 0:
		return
	hp = min(max_hp, hp + amount)

func _combat_source_team(source: Object) -> int:
	if source != null and is_instance_valid(source) and "team" in source:
		return int(source.get("team"))
	return GameState.TEAM_NEUTRAL

