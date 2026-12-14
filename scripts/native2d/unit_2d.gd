extends CharacterBody2D
## Native port of the upstream Unit's movement/selection contract.
## Basic combat, construction, repair and harvesting ported from Unit.
## Faction signatures, tech/status hooks, hero powers and respawn remain pending.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const UnitArt := preload("res://scripts/visual/tiny_swords_unit.gd")
const MountedArt := preload("res://scripts/visual/original_mounted_pixel_art.gd")
const STATE_IDLE := 0
const STATE_MOVE := 1
const STATE_DEAD := 4
const STATE_ATTACK_MOVE := 2
const STATE_ATTACK := 3
const STATE_BUILD := 5
const STATE_REPAIR := 6
const STATE_HARVEST := 7
const AUTO_ACQUIRE_RANGE_MULT := 1.5
const BUILD_ARRIVE_RADIUS := 3.0
const REPAIR_RANGE := 4.0
const REPAIR_RATE := 30.0  # HP per second restored to a damaged building
const CENSURER_BUILD_SPEED_MULT := 1.15
const HARVEST_RANGE := 1.5            # m past the source building's edge
const HARVEST_DROPOFF_RANGE := 1.5    # m past the keep's edge
const HARVEST_CARGO_CAPACITY := 20
const WAYPOINT_EPSILON := 0.12
const BODY_RADIUS := 0.4

var unit_id: StringName
var team: int
var data: Dictionary = {}
var hp: int = 0
var max_hp: int = 0
var state: int = STATE_IDLE
var dead: bool:
	get:
		return state == STATE_DEAD
var selected: bool = false
var move_target: Vector2 = Vector2.ZERO
var squad_id: StringName = &""
var _path: Array[Vector2] = []
var _waypoint: int = 0
var _nav_revision: int = -1
var _sprite: AnimatedSprite2D
var _stuck_time: float = 0.0
signal died(unit: Node)
var target: Node2D
var attack_cooldown_left: float = 0.0
var _attack_move_goal: Vector2 = Vector2.ZERO
var _resume_attack_move: bool = false
var _build_pending_id: StringName = &""
var _build_target_pos: Vector2 = Vector2.ZERO
var _build_spawned: Node2D
var _repair_target: Node2D
var _repair_accum: float = 0.0
var _harvest_target: Node2D
var _harvest_dropoff: Node2D
var _harvest_returning: bool = false
var _harvest_cargo: int = 0
var _harvest_accum: float = 0.0
var _attack_anim_left: float = 0.0
var _applied_techs: Dictionary = {}
var _charge_first_hit_used: bool = false
var _dodge_first_attack_used: bool = false
const NativeTech := preload("res://scripts/native2d/research_support.gd")


func setup(id: StringName, owner_team: int) -> void:
	unit_id = FactionDB.normalize_unit_id(id)
	team = owner_team
	data = FactionDB.unit(unit_id).duplicate(true)
	max_hp = int(data.get("hp", 1))
	hp = max_hp


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 2
	# Static obstacles are physical; allied RVO avoidance is the next port.
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = BODY_RADIUS * Coords.PIXELS_PER_UNIT
	shape.shape = circle
	add_child(shape)
	add_to_group("units")
	add_to_group("team_%d" % team)
	var player = GameState.get_player(team)
	if player != null:
		player.add_unit(self)
	CommandBus.register_node(self, &"unit")
	_apply_researched_techs()
	_make_sprite()


func _exit_tree() -> void:
	_clear_harvest_assignment()
	var player = GameState.get_player(team)
	if player != null:
		player.remove_unit(self)


func is_native_rts_unit() -> bool:
	return true


func world_position_2d() -> Vector2:
	return Coords.to_world(global_position)


func get_unit_id() -> StringName:
	return unit_id


func get_archetype() -> StringName:
	return StringName(data.get("archetype", ""))


func get_cost() -> int:
	return int(data.get("cost", 0))


func can_build() -> bool:
	return bool(data.get("can_build", false))


func get_effective_move_speed() -> float:
	# Base speed is the actual catalog value; passive/status modifiers are
	# still in the legacy Unit and will be ported with their original rules.
	return float(data.get("move_speed", 0.0))


func _cancel_orders() -> void:
	_charge_first_hit_used = false
	_clear_harvest_assignment()
	_build_pending_id = &""
	_build_spawned = null
	_repair_target = null
	_repair_accum = 0.0
	target = null
	_resume_attack_move = false
	_path.clear()
	_waypoint = 0
	velocity = Vector2.ZERO


func move_to_2d(world_pos: Vector2) -> void:
	if dead:
		return
	_cancel_orders()
	state = STATE_MOVE
	_plan_custom_path(world_pos)


func attack_move_to_2d(world_pos: Vector2) -> void:
	if dead:
		return
	_cancel_orders()
	state = STATE_ATTACK_MOVE
	_attack_move_goal = world_pos
	_resume_attack_move = true
	_plan_custom_path(world_pos)


func stop() -> void:
	if dead:
		return
	_cancel_orders()
	state = STATE_IDLE
	_play_animation(&"idle")


func _plan_custom_path(destination: Vector2) -> void:
	move_target = destination
	_path = NavSystem.find_path_2d(world_position_2d(), destination)
	_waypoint = 0
	_nav_revision = NavSystem.get_revision()
	_stuck_time = 0.0


func _travel_to(destination: Vector2, delta: float) -> bool:
	if _nav_revision != NavSystem.get_revision() or move_target.distance_to(destination) > 0.5 or _path.is_empty():
		_plan_custom_path(destination)
	var at: Vector2 = world_position_2d()
	while _waypoint < _path.size() and at.distance_to(_path[_waypoint]) <= WAYPOINT_EPSILON:
		_waypoint += 1
	if _waypoint >= _path.size():
		velocity = Vector2.ZERO
		return true
	var offset: Vector2 = Coords.to_pixels(_path[_waypoint] - at)
	var speed: float = get_effective_move_speed() * Coords.PIXELS_PER_UNIT
	velocity = offset.normalized() * minf(speed, offset.length() / maxf(delta, 0.001))
	var previous: Vector2 = global_position
	move_and_slide()
	if previous.distance_to(global_position) < 0.01:
		_stuck_time += delta
		if _stuck_time > 0.8:
			_plan_custom_path(destination)
	else:
		_stuck_time = 0.0
	_face_2d(at + velocity)
	_play_animation(&"walk")
	return false


func _face_2d(at: Vector2) -> void:
	if _sprite != null and absf(at.x - world_position_2d().x) > 0.01:
		_sprite.flip_h = at.x < world_position_2d().x


func _physics_process(delta: float) -> void:
	if dead or not GameState.match_active:
		return
	attack_cooldown_left = maxf(0.0, attack_cooldown_left - delta)
	_attack_anim_left = maxf(0.0, _attack_anim_left - delta)
	match state:
		STATE_IDLE:
			velocity = Vector2.ZERO
			if _attack_anim_left <= 0.0:
				_play_animation(&"idle")
			_try_auto_acquire_enemy()
		STATE_MOVE:
			if _travel_to(move_target, delta):
				stop()
		STATE_ATTACK_MOVE:
			if not _try_auto_acquire_enemy() and _travel_to(_attack_move_goal, delta):
				stop()
		STATE_ATTACK: _attack_tick(delta)
		STATE_BUILD: _build_tick(delta)
		STATE_REPAIR: _repair_tick(delta)
		STATE_HARVEST: _harvest_tick(delta)
	queue_redraw()


func can_attack() -> bool:
	return int(data.get("damage", 0)) > 0


func get_faction_id() -> StringName:
	return FactionDB.normalize_faction_id(data.get("faction", &""))


func is_hero() -> bool:
	return get_archetype() == FactionDB.ARCH_HERO


func _is_live_actor(actor: Node) -> bool:
	return is_instance_valid(actor) and actor is Node2D and actor.has_method("world_position_2d") and not bool(actor.get("dead"))


func _building_edge_radius(node: Node) -> float:
	if is_instance_valid(node) and node.has_method("get_footprint"):
		var fp: Vector2 = node.get_footprint()
		return maxf(fp.x, fp.y) * 0.5
	return 0.0


func attack_target_2d(victim: Node) -> bool:
	if dead or not _is_live_actor(victim) or int(victim.get("team")) == team:
		return false
	if not can_attack():
		move_to_2d(victim.world_position_2d())
		return true
	_cancel_orders()
	target = victim
	state = STATE_ATTACK
	_plan_custom_path(target.world_position_2d())
	return true


func _try_auto_acquire_enemy() -> bool:
	if not can_attack():
		return false
	var enemy_team: int = GameState.enemy_team_of(team)
	var nearest: Node2D
	var best: float = float(data.get("attack_range", 0.0)) * AUTO_ACQUIRE_RANGE_MULT
	for group in ["team_%d" % enemy_team, "buildings_team_%d" % enemy_team]:
		for actor in get_tree().get_nodes_in_group(group):
			if not _is_live_actor(actor):
				continue
			var distance: float = maxf(0.0, world_position_2d().distance_to(actor.world_position_2d()) - _building_edge_radius(actor))
			if distance < best:
				best = distance
				nearest = actor
	if nearest == null:
		return false
	target = nearest
	state = STATE_ATTACK
	_plan_custom_path(target.world_position_2d())
	return true


func _attack_tick(delta: float) -> void:
	if not _is_live_actor(target):
		target = null
		if _resume_attack_move:
			state = STATE_ATTACK_MOVE
			_plan_custom_path(_attack_move_goal)
		else:
			stop()
		return
	var at: Vector2 = target.world_position_2d()
	var reach: float = float(data.attack_range) + _building_edge_radius(target)
	if world_position_2d().distance_to(at) > reach:
		if _travel_to(at, delta):
			_plan_custom_path(at)
		return
	velocity = Vector2.ZERO
	_face_2d(at)
	if attack_cooldown_left <= 0.0:
		_perform_attack()
		attack_cooldown_left = float(data.get("attack_cooldown", 1.0))
	elif _attack_anim_left <= 0.0:
		_play_animation(&"idle")


func _perform_attack() -> void:
	if not _is_live_actor(target):
		return
	# Same basic counter table and Pirust exception as the original.
	# The original roster-specific damage hooks are not yet ported.
	var arch: StringName = target.get_archetype()
	var faction: StringName = target.get_faction_id()
	var damage: int = FactionDB.damage_after_bonus(get_archetype(), arch, int(data.damage), get_faction_id(), faction)
	# Reduce only the counter bonus, not the base damage.
	if target.has_method("_counter_bonus_reduction_multiplier") and damage > int(data.damage):
		var reduction: float = target._counter_bonus_reduction_multiplier()
		damage = int(data.damage) + roundi(float(damage - int(data.damage)) * reduction)
	damage = roundi(float(damage) * _tech_attack_damage_multiplier())
	_play_animation(&"attack")
	_attack_anim_left = 0.6
	target.apply_damage(damage, self)


func apply_damage(amount: int, source: Object = null) -> void:
	if dead or amount <= 0:
		return
	if _try_tech_dodge_first_attack(source):
		return
	hp = maxi(0, hp - amount)
	queue_redraw()
	if hp <= 0:
		_die(source)


func heal(amount: int) -> void:
	if not dead and amount > 0:
		hp = mini(max_hp, hp + amount)
		queue_redraw()


func _die(source: Object) -> void:
	_cancel_orders()
	state = STATE_DEAD
	collision_layer = 0
	collision_mask = 0
	died.emit(self)
	var killer: int = int(source.get("team")) if is_instance_valid(source) and "team" in source else GameState.TEAM_NEUTRAL
	var hero_killer: bool = is_instance_valid(source) and source.has_method("is_hero") and source.is_hero()
	GameState.record_unit_death(team, killer, is_hero(), hero_killer, not can_build(), unit_id, Coords.to_legacy(world_position_2d()))
	var player = GameState.get_player(team)
	if player != null:
		player.remove_unit(self)
	Selection.prune_invalid()
	queue_free()


func can_build_structure(id: StringName) -> bool:
	# Regrown tree and instant-deploy variants have additional original rules.
	return not dead and can_build() and id != &"verdant_tree" and FactionDB.placeable_building_ids().has(id)


func pending_build_order_2d() -> Dictionary:
	if state == STATE_BUILD and _build_pending_id != &"" and not is_instance_valid(_build_spawned):
		return {"id": _build_pending_id, "position": _build_target_pos}
	return {}


func start_build_2d(id: StringName, world_pos: Vector2) -> bool:
	if not can_build_structure(id):
		return false
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null or not world.can_place_2d(id, team, world_pos, self):
		return false
	_cancel_orders()
	_build_pending_id = id
	_build_target_pos = world_pos
	state = STATE_BUILD
	_plan_custom_path(world_pos)
	return true


func _build_tick(delta: float) -> void:
	if _build_pending_id == &"":
		stop()
		return
	if _build_spawned != null:
		velocity = Vector2.ZERO
		if not is_instance_valid(_build_spawned) or _build_spawned.dead or not _build_spawned.under_construction:
			stop()
		else:
			_play_animation(&"attack")
		return
	if world_position_2d().distance_to(_build_target_pos) <= BUILD_ARRIVE_RADIUS:
		_spawn_pending_building()
		return
	if _travel_to(_build_target_pos, delta):
		stop()


func _spawn_pending_building() -> void:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var id: StringName = _build_pending_id
	var spec: Dictionary = FactionDB.building(id)
	if world == null or spec.is_empty() or not world.can_place_2d(id, team, _build_target_pos, self):
		GameState.notify_placement_denied(team, id, "site blocked")
		stop()
		return
	var cost: int = int(spec.get("cost", 0))
	# Original rule: spend at arrival, not when the order is dispatched.
	if cost > 0 and not GameState.spend(team, cost):
		GameState.notify_placement_denied(team, id, "not enough gold")
		stop()
		return
	_build_spawned = world.spawn_building_2d(id, team, _build_target_pos, false)
	if _build_spawned == null:
		GameState.add_gold(team, cost)
		stop()
		return
	_build_spawned.apply_builder_build_speed(_builder_build_speed_multiplier())
	velocity = Vector2.ZERO


func start_repair(b: Node) -> void:
	if dead or not can_build() or not _is_live_actor(b) or int(b.get("team")) != team or not b.has_method("get_footprint"):
		return
	_cancel_orders()
	_repair_target = b
	state = STATE_REPAIR
	_plan_custom_path(b.world_position_2d())


func _repair_tick(delta: float) -> void:
	if not _is_live_actor(_repair_target) or _repair_target.under_construction or _repair_target.hp >= _repair_target.max_hp:
		stop()
		return
	var at: Vector2 = _repair_target.world_position_2d()
	if world_position_2d().distance_to(at) > maxf(REPAIR_RANGE, _building_edge_radius(_repair_target) + BODY_RADIUS):
		if _travel_to(at, delta):
			_plan_custom_path(at)
		return
	velocity = Vector2.ZERO
	_face_2d(at)
	_play_animation(&"attack")
	_repair_accum += REPAIR_RATE * delta
	var whole: int = floori(_repair_accum)
	if whole > 0:
		_repair_accum -= float(whole)
		_repair_target.heal(whole)


func start_harvest(source: Node) -> bool:
	if dead or not can_build() or not _is_live_actor(source) or not source.has_method("is_harvest_source") or not source.is_harvest_source():
		return false
	if int(source.get("team")) != team or not source.can_accept_harvester(self):
		return false
	var dropoff: Node2D = _nearest_harvest_dropoff()
	if dropoff == null:
		return false
	_cancel_orders()
	if not source.assign_harvester(self):
		return false
	_harvest_target = source
	_harvest_dropoff = dropoff
	_harvest_returning = _harvest_cargo >= HARVEST_CARGO_CAPACITY
	state = STATE_HARVEST
	_plan_custom_path(dropoff.world_position_2d() if _harvest_returning else source.world_position_2d())
	return true


func _nearest_harvest_dropoff() -> Node2D:
	var player = GameState.get_player(team)
	var best: Node2D
	var distance: float = INF
	if player == null:
		return null
	for building in player.buildings:
		if not _is_live_actor(building) or not building.is_keep() or building.under_construction:
			continue
		var d: float = world_position_2d().distance_to(building.world_position_2d())
		if d < distance:
			distance = d
			best = building
	return best


func _harvest_tick(delta: float) -> void:
	if not _is_live_actor(_harvest_target) or not _harvest_target.is_harvest_source():
		stop()
		return
	if not _is_live_actor(_harvest_dropoff) or _harvest_dropoff.under_construction:
		_harvest_dropoff = _nearest_harvest_dropoff()
		if _harvest_dropoff == null:
			stop()
			return
	if _harvest_returning or _harvest_cargo >= HARVEST_CARGO_CAPACITY:
		_harvest_returning = true
		var at: Vector2 = _harvest_dropoff.world_position_2d()
		if world_position_2d().distance_to(at) > HARVEST_DROPOFF_RANGE + _building_edge_radius(_harvest_dropoff):
			if _travel_to(at, delta):
				_plan_custom_path(at)
			return
		velocity = Vector2.ZERO
		_face_2d(at)
		if _harvest_cargo > 0:
			GameState.add_gold(team, _harvest_cargo)
		_harvest_cargo = 0
		_harvest_returning = false
		_plan_custom_path(_harvest_target.world_position_2d())
		return
	var at: Vector2 = _harvest_target.world_position_2d()
	if world_position_2d().distance_to(at) > HARVEST_RANGE + _building_edge_radius(_harvest_target):
		if _travel_to(at, delta):
			_plan_custom_path(at)
		return
	velocity = Vector2.ZERO
	_face_2d(at)
	_play_animation(&"attack")
	var source_rate: float = _harvest_target.harvest_gold_per_second()
	if source_rate <= 0.0:
		return
	_harvest_accum += source_rate * delta
	var whole: int = floori(_harvest_accum)
	if whole <= 0:
		return
	_harvest_accum -= float(whole)
	var gathered: int = mini(maxi(0, HARVEST_CARGO_CAPACITY - _harvest_cargo), whole)
	_harvest_cargo += gathered
	if whole > gathered:
		_harvest_accum += float(whole - gathered)
	if _harvest_cargo >= HARVEST_CARGO_CAPACITY:
		_harvest_returning = true
		_plan_custom_path(_harvest_dropoff.world_position_2d())


func harvest_cargo() -> int:
	return _harvest_cargo


func _clear_harvest_assignment() -> void:
	if _harvest_target != null and is_instance_valid(_harvest_target) and _harvest_target.has_method("unassign_harvester"):
		_harvest_target.unassign_harvester(self)
	_harvest_target = null
	_harvest_dropoff = null
	_harvest_returning = false
	_harvest_accum = 0.0

func _builder_build_speed_multiplier() -> float:
	if unit_id == &"censurer" and get_faction_id() == &"ashen":
		return CENSURER_BUILD_SPEED_MULT
	return 1.0

func _make_sprite() -> void:
	var role: String = UnitArt.role_for(unit_id, get_archetype(), bool(data.get("mounted_visual", false)))
	var hero: bool = get_archetype() == &"hero"
	var frames: SpriteFrames
	var pixel_scale: float = 0.022 * Coords.PIXELS_PER_UNIT
	var feet_offset: float = -40.0
	if role in ["mounted", "mounted_archer"]:
		frames = MountedArt.frames_for(unit_id, team, role == "mounted_archer", hero)
		pixel_scale = MountedArt.PIXEL_SIZE * Coords.PIXELS_PER_UNIT
		feet_offset = -float(MountedArt.FEET) + float(MountedArt.HEIGHT) * 0.5
	else:
		frames = UnitArt.frames_for(role, team)
	if frames == null:
		return
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "UnitSprite"
	_sprite.set_meta("role", role)
	_sprite.sprite_frames = frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * pixel_scale * (1.12 if hero else 1.0)
	_sprite.offset.y = feet_offset
	add_child(_sprite)
	_sprite.play(&"idle")


func _play_animation(animation: StringName) -> void:
	if _sprite == null:
		return
	var chosen: StringName = animation
	if state == STATE_HARVEST and String(_sprite.get_meta("role", "")) == "pawn":
		if _harvest_returning and _harvest_cargo > 0 and animation in [&"idle", &"walk"]:
			chosen = StringName(String(animation) + "_gold")
		elif not _harvest_returning:
			chosen = StringName(String(animation) + "_pickaxe")
	if not _sprite.sprite_frames.has_animation(chosen):
		chosen = animation
	if _sprite.sprite_frames.has_animation(chosen) and (_sprite.animation != chosen or not _sprite.is_playing()):
		_sprite.play(chosen)


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _draw() -> void:
	var radius: float = BODY_RADIUS * Coords.PIXELS_PER_UNIT
	var tint: Color = Color("#4e9de3") if team == GameState.human_team else Color("#da6258")
	draw_circle(Vector2.ZERO, radius + 2.0, Color(0.10, 0.10, 0.10, 0.24))
	if _sprite == null:
		draw_circle(Vector2(0, -radius), radius, tint)
		draw_circle(Vector2(0, -radius), radius, Color("#26272e"), false, 2.0)
		draw_line(Vector2(0, -radius * 2.0), Vector2(0, -radius * 0.4), Color("#e6ddcb"), 3.0)
	if selected:
		draw_arc(Vector2.ZERO, radius + 4.0, 0, TAU, 32, Color("#aaff8e"), 2.0)
	if selected or hp < max_hp:
		var bar := Rect2(-20, -radius * 3.0 - 5.0, 40, 5)
		draw_rect(bar, Color("#34292b"))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(hp) / maxf(1.0, float(max_hp)), bar.size.y)), Color("#7bc96c"))

func apply_researched_tech(tech_id: StringName) -> void:
	if _applied_techs.has(tech_id) or not NativeTech.supported(tech_id):
		return
	var tech_data: Dictionary = FactionDB.tech(tech_id)
	if tech_data.is_empty() or not _tech_applies_to_unit(tech_data):
		return
	_applied_techs[tech_id] = true
	_apply_tech_effects(tech_data)


func _apply_researched_techs() -> void:
	var p = GameState.get_player(team)
	if p == null or not p.has_method("researched_tech_ids"):
		return
	for tech_id: StringName in p.researched_tech_ids():
		apply_researched_tech(tech_id)


func _tech_applies_to_unit(tech_data: Dictionary) -> bool:
	if FactionDB.normalize_faction_id(tech_data.get("faction", &"")) != get_faction_id():
		return false
	var targets: Array = tech_data.get("targets", []) as Array
	return targets.has(unit_id)


func _apply_tech_effects(tech_data: Dictionary) -> void:
	var effects: Dictionary = tech_data.get("effects", {}) as Dictionary
	if effects.is_empty():
		return
	# setup already duplicates the catalog dictionary per native unit.
	if effects.has("hp_mult"):
		var mult: float = float(effects.get("hp_mult", 1.0))
		_apply_hp_multiplier(mult)
	if effects.has("damage_mult"):
		_multiply_unit_data_number("damage", float(effects.get("damage_mult", 1.0)), true)
	if effects.has("attack_range_mult"):
		_multiply_unit_data_number("attack_range", float(effects.get("attack_range_mult", 1.0)), false)
	if effects.has("attack_cooldown_mult"):
		_multiply_unit_data_number("attack_cooldown", float(effects.get("attack_cooldown_mult", 1.0)), false)
	if effects.has("move_speed_mult"):
		_multiply_unit_data_number("move_speed", float(effects.get("move_speed_mult", 1.0)), false)
	queue_redraw()


func _apply_hp_multiplier(mult: float) -> void:
	if mult <= 0.0:
		return
	var old_runtime_max: int = max_hp
	var old_runtime_hp: int = hp
	data["hp"] = max(1, int(round(float(data.get("hp", 1)) * mult)))
	if old_runtime_max <= 1:
		return
	max_hp = max(1, int(round(float(old_runtime_max) * mult)))
	var ratio: float = float(old_runtime_hp) / float(old_runtime_max)
	hp = clampi(int(round(float(max_hp) * ratio)), 1, max_hp)


func _multiply_unit_data_number(key: String, mult: float, integer_value: bool) -> void:
	if mult <= 0.0:
		return
	var current: float = float(data.get(key, 0.0))
	var updated: float = current * mult
	if integer_value:
		data[key] = int(round(updated))
	else:
		data[key] = updated


func _tech_attack_damage_multiplier() -> float:
	var mult: float = 1.0
	if not _charge_first_hit_used:
		var charge_mult: float = _tech_effect_mult(&"charge_first_hit_mult")
		if charge_mult != 1.0:
			mult *= charge_mult
			_charge_first_hit_used = true
	for tech_id in _applied_techs.keys():
		var tech_data: Dictionary = FactionDB.tech(StringName(tech_id))
		var effects: Dictionary = tech_data.get("effects", {}) as Dictionary
		if not effects.has("nearby_same_unit_damage_mult"):
			continue
		var radius: float = float(effects.get("nearby_same_unit_radius", 0.0))
		var min_count: int = int(effects.get("nearby_same_unit_min", 0))
		if min_count > 0 and _nearby_same_unit_count(radius) >= min_count:
			mult *= float(effects.get("nearby_same_unit_damage_mult", 1.0))
	return mult


func _try_tech_dodge_first_attack(source: Object = null) -> bool:
	# Object, not Node: faction powers pass a RefCounted
	# FactionPowerDamageSource — a Node-typed param hard-errors the call
	# and aborts apply_damage entirely.
	if _dodge_first_attack_used:
		return false
	var chance: float = _tech_effect_add(&"dodge_first_attack_chance")
	if chance <= 0.0:
		return false
	_dodge_first_attack_used = true
	return _deterministic_chance_roll(&"dodge_first_attack", chance, source)


func _tech_effect_mult(key: StringName) -> float:
	var mult: float = 1.0
	for tech_id in _applied_techs.keys():
		var tech_data: Dictionary = FactionDB.tech(StringName(tech_id))
		var effects: Dictionary = tech_data.get("effects", {}) as Dictionary
		if effects.has(String(key)):
			mult *= float(effects.get(String(key), 1.0))
	return mult


func _tech_effect_add(key: StringName) -> float:
	var total: float = 0.0
	for tech_id in _applied_techs.keys():
		var tech_data: Dictionary = FactionDB.tech(StringName(tech_id))
		var effects: Dictionary = tech_data.get("effects", {}) as Dictionary
		if effects.has(String(key)):
			total += float(effects.get(String(key), 0.0))
	return total


func _counter_bonus_reduction_multiplier() -> float:
	return clampf(_tech_effect_mult(&"counter_bonus_reduction_mult"), 0.0, 1.0)


func _deterministic_chance_roll(salt: StringName, chance: float, source: Object = null) -> bool:
	var clamped_chance: float = clampf(chance, 0.0, 1.0)
	if clamped_chance <= 0.0:
		return false
	if clamped_chance >= 1.0:
		return true
	var seed: int = 0
	if is_inside_tree():
		var mp_state: Node = get_tree().root.get_node_or_null("MultiplayerState")
		if mp_state != null and "match_seed" in mp_state:
			seed = int(mp_state.get("match_seed"))
		var world: Node = get_tree().get_first_node_in_group("native_rts_world")
		if world != null:
			seed = int(world.map_data.get("seed", seed))
	var basis: String = "%s|%d|%s|%s" % [
		String(salt),
		seed,
		_deterministic_node_signature(self),
		_deterministic_node_signature(source),
	]
	var roll_bucket: int = int(basis.hash()) & 0xFFFFFF
	var roll: float = float(roll_bucket) / float(0x1000000)
	return roll <= clamped_chance


func _nearby_same_unit_count(radius: float) -> int:
	if radius <= 0.0:
		return 0
	var count: int = 0
	for actor in get_tree().get_nodes_in_group("team_%d" % team):
		if actor is Node2D and actor.has_method("is_native_rts_unit") and not actor.dead and actor.unit_id == unit_id:
			if world_position_2d().distance_to(actor.world_position_2d()) <= radius:
				count += 1
	return count


func _deterministic_node_signature(node: Object) -> String:
	if not is_instance_valid(node):
		return "none"
	var id: String = String(node.get("unit_id")) if "unit_id" in node else (String(node.get("building_id")) if "building_id" in node else "")
	var owner: int = int(node.get("team")) if "team" in node else 0
	var pos_key: String = "na"
	if node is Node2D and node.has_method("world_position_2d"):
		var pos: Vector2 = node.world_position_2d()
		pos_key = "%d,0,%d" % [roundi(pos.x * 1000.0), roundi(pos.y * 1000.0)]
	return "%d:%s:%s" % [owner, id, pos_key]
