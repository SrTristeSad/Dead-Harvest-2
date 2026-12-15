extends CharacterBody2D
## Native port of the upstream Unit's movement/selection contract.
## Basic combat, construction, repair and harvesting ported from Unit.
## Native roster effects, hero progression, and supported active powers.
## Remaining hero passives and unsupported powers are migrated separately.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const UnitArt := preload("res://scripts/visual/tiny_swords_unit.gd")
const OriginalTroops := preload("res://scripts/visual/original_troops_art.gd")
const RealmWorkerArt := preload("res://scripts/visual/realm_art_2d.gd")
const FactionArt := preload("res://scripts/data/faction_catalog.gd")
const FactionPalette := preload("res://scripts/visual/faction_palette_2d.gd")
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
# Automatic engagements during a march are local; explicit attack orders
# remain unrestricted. Distances use the same world units as attack range.
const MARCH_CHASE_MIN := 6.0
const CAVALRY_INTERCEPT_RADIUS := 6.0
const CAVALRY_SCREEN_WIDTH := 1.5
const MARCH_CHASE_RANGE_MULT := 2.0
const MARCH_REJOIN_SCAN_DELAY := 0.75
const SUPPORT_ESCORT_MAX_RADIUS := 12.0
const SUPPORT_POWER_KINDS := ["heal", "heal_buff_damage", "repair_burst", "buff_damage", "buff_damage_speed", "overdrive", "move_speed_aura", "calibrate"]
const BUILD_ARRIVE_RADIUS := 3.0
const REPAIR_RANGE := 4.0
const REPAIR_RATE := 30.0  # HP per second restored to a damaged building
const CENSURER_BUILD_SPEED_MULT := 1.15
const HARVEST_RANGE := 1.5            # m past the source building's edge
const HARVEST_DROPOFF_RANGE := 1.5    # m past the keep's edge
const HARVEST_CARGO_CAPACITY := 20
const WAYPOINT_EPSILON := 0.12
const BODY_RADIUS := 0.4
const OAK_RADIUS := 1.35
const AVOIDANCE_RANGE := 3.0
const KNOCKBACK_SPEED := 5.0
var _knockback_velocity: Vector2 = Vector2.ZERO
var _knockback_left: float = 0.0
const CENSURER_CHANT_HP_PER_SEC := 1.0
const CENSURER_CHANT_REGEN_DELAY := 2.0
const CENSURER_CHANT_REGEN_HP_PER_SEC := 1.0
const BANNER_DISCIPLINE_RADIUS := 8.0
const BANNER_DISCIPLINE_DAMAGE_MULT := 0.9
const FOREST_WALK_SPEED_MULT := 1.15
const REAPING_TITHE_RADIUS := 12.0
const REAPING_TITHE_HEAL_RATIO := 0.05
const CARAVAN_IDLE_GOLD_PER_SEC := 2.0
const CARAVAN_MOVING_GOLD_PER_SEC := 0.5
const COLD_ENDURANCE_DELAY := 2.0
const COLD_ENDURANCE_HP_PER_SEC := 1.0
const CAPTAIN_HEAL_BASE_RADIUS := 8.0
const CAPTAIN_HEAL_BASE_RATE := 1.0
var _captain_heal_accum: float = 0.0
var _caravan_gold_accum: float = 0.0
var _cold_endurance_idle_time: float = 0.0
var _cold_endurance_heal_accum: float = 0.0
var _censurer_chant_damage_accum: float = 0.0
var _censurer_chant_regen_idle_time: float = 0.0
var _censurer_chant_regen_accum: float = 0.0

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
var _in_fog: bool = false
var move_target: Vector2 = Vector2.ZERO
var squad_id: StringName = &""
var _path: Array[Vector2] = []
var _waypoint: int = 0
var _nav_revision: int = -1
var _sprite: AnimatedSprite2D
var _worker_pose_sprite: AnimatedSprite2D
var _worker_pose_role: StringName = &""
var _visual_world: Node
var _dust_distance: float = 0.0
var _animation_suspended: bool = false
var _requested_animation: StringName = &"idle"
const AUTHORED_RUN_SPEED_2D: float = 6.0

var _stuck_time: float = 0.0
var _empty_path_retry_left: float = 0.0
var _acquire_left: float = 0.0
var _last_draw_state: Array = []
const ACQUIRE_INTERVAL: float = 0.10
signal died(unit: Node)
var target: Node2D
var attack_cooldown_left: float = 0.0
var _attack_move_goal: Vector2 = Vector2.ZERO
var _resume_attack_move: bool = false
var _march_engagement_origin: Variant = null
var _breach_engagement: bool = false
var _breach_checked_revision: int = -1
# Shared order-local pace state; weak references do not retain dead units.
var _march_group: Dictionary = {}
var holding_position: bool = false
var patrol_active: bool = false
var patrol_origin: Vector2 = Vector2.ZERO
var patrol_destination: Vector2 = Vector2.ZERO
var patrol_returning: bool = false
var _build_pending_id: StringName = &""
var _build_target_pos: Vector2 = Vector2.ZERO
var _build_spawned: Node2D
var _repair_target: Node2D
var _repair_accum: float = 0.0
var _harvest_target: Node2D
var _harvest_dropoff: Node2D
var _harvest_returning: bool = false
var _harvest_cargo: int = 0
var _harvest_resource: StringName = &"gold"
var _harvest_accum: float = 0.0
var tool_equipped_2d: bool = false
const NATURAL_TOOL_MULT_2D := 1.25
var _attack_anim_left: float = 0.0
var _facing_2d: Vector2 = Vector2.RIGHT
var _approach_refresh_left: float = 0.0
const APPROACH_RETRY_MIN: float = 0.12
var _approach_target_at: Vector2 = Vector2.INF
var _approach_goal: Vector2 = Vector2.INF

var _applied_techs: Dictionary = {}
var _charge_first_hit_used: bool = false
var _dodge_first_attack_used: bool = false
const NativeTech := preload("res://scripts/native2d/research_support.gd")
const PACK_BONUS_RADIUS := 4.0
const PACK_BONUS_PER_ALLY := 0.10
const PACK_BONUS_MAX_STACKS := 5
const SUNWARD_TEMPLAR_ASHEN_MULT := 1.5
const SKULLPAINT_FRENZY_ATTACK_SPEED_MULT := 1.5
const BONE_REAVER_SPLIT_COUNT := 2
const BRASSGUARD_SPLASH_RADIUS := 3.0
const BRASSGUARD_SPLASH_FALLOFF := 0.5
const ALPHA_PACK_BONUS_RADIUS := 8.0
const ALPHA_PACK_BONUS_MAX_STACKS := 8
const ALPHA_PACK_BONUS_MAX_MULT := 0.75
const THORNBLADE_BLEED_DPS := 4.0
const HOUNDAR_BLEED_DPS := 5.0
const BLEED_DURATION := 3.0
const SKULLPAINT_FRENZY_BASE_DURATION := 8.0
const PIT_REAVER_CLEAVE_RADIUS := 1.0
const PIT_REAVER_CLEAVE_EXTRA_TARGETS := 1
const AXE_CASTER_SPLASH_RADIUS := 2.5
const PYRE_LOBBER_AOE_RADIUS := 4.0
const PYRE_LOBBER_BURN_DPS := 10.0
const PYRE_LOBBER_BURN_DURATION := 3.0
const STEAM_WALKER_KILL_SPLASH_RADIUS := 1.0
const STEAM_WALKER_KILL_SPLASH_FALLOFF := 0.5
const WOLFBACK_FREEZE_DURATION := 0.2
const HUSK_REBIRTH_DELAY := 4.0
const HUSK_REBIRTH_HP_RATIO := 0.5
var _status_effects: Array = []
var _buffs: Array = []
var _skullpaint_frenzy_active: bool = false
var _skullpaint_frenzy_time_left: float = 0.0
const NativePowers := preload("res://scripts/native2d/hero_power_support.gd")
const THRONG_WAGES_KILL_GOLD := 5
const ZEB_LIFE_DRAIN_BASE_RATIO := 0.5
const OVERDRIVE_ATTACK_SPEED_MULT := 1.5
const HOWL_MOVE_SPEED_MULT := 1.25
var level: int = 1
var xp: int = 0
var _power_cooldowns: Dictionary = {}
var temporary_time_left: float = -1.0
signal hero_leveled(unit: Node, new_level: int)
signal hero_xp_changed(unit: Node)
signal hero_power_used(unit: Node, power_id: StringName)


func setup(id: StringName, owner_team: int) -> void:
	unit_id = FactionDB.normalize_unit_id(id)
	team = owner_team
	data = FactionDB.unit(unit_id).duplicate(true)
	max_hp = int(data.get("hp", 1))
	hp = max_hp


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 4 if unit_id == &"walking_oak" else 2
	# Oaks are moving physical blockers; other troops use local steering.
	collision_mask = 1 | 4
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = body_radius_2d() * Coords.PIXELS_PER_UNIT
	shape.shape = circle
	add_child(shape)
	add_to_group("units")
	add_to_group("team_%d" % team)
	var player = GameState.get_player(team)
	if player != null:
		player.add_unit(self)
	CommandBus.register_node(self, &"unit")
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	_visual_world = world
	if world != null:
		world.invalidate_unit_spatial_index()
	if not has_meta("mirage_decoy"):
		_apply_researched_techs()
	if _is_mechanical_2d():
		refresh_effective_max_hp()
	_refresh_related_passives()
	_make_sprite()
	if has_meta("mirage_decoy") and is_instance_valid(_sprite):
		_sprite.modulate = Color(0.85, 0.90, 1.0, 0.6)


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
	var speed: float = float(data.get("move_speed", 0.0)) * _hero_passive_move_speed_mult()
	if get_faction_id() == &"verdant" and _has_forest_walk_tree_cluster():
		speed *= FOREST_WALK_SPEED_MULT
	for effect in _status_effects:
		var kind: StringName = effect.get("kind", &"")
		if kind == &"root":
			return 0.0
		if kind == &"move_speed_mult":
			speed *= float(effect.get("value", 1.0))
	return speed



func set_march_group_2d(group: Dictionary) -> void:
	_march_group = group


func march_move_speed_2d() -> float:
	var own_speed: float = get_effective_move_speed()
	if _march_group.is_empty() or state not in [STATE_MOVE, STATE_ATTACK_MOVE] or own_speed <= 0.0:
		return own_speed
	# Compute once per physics frame, not once per member. Combat, frozen
	# and rooted peers do not immobilize an entire army.
	var tick: int = Engine.get_physics_frames()
	if int(_march_group.get("tick", -1)) != tick:
		var pace: float = INF
		for member in _march_group.members:
			var peer: Node = member.get_ref()
			if not is_instance_valid(peer) or peer.dead:
				continue
			if peer._march_group.get("token") != _march_group.token:
				continue
			if peer.state not in [STATE_MOVE, STATE_ATTACK_MOVE] or peer._is_hard_disabled():
				continue
			# A support hero temporarily protecting an engaged rank is
			# not actively marching. Do not throttle the other soldiers.
			if peer.state == STATE_ATTACK_MOVE and peer._support_escort_engaged_2d():
				continue
			var speed: float = peer.get_effective_move_speed()
			if speed > 0.0:
				pace = minf(pace, speed)
		_march_group["pace"] = pace
		_march_group["tick"] = tick
	return minf(own_speed, float(_march_group.get("pace", INF)))


func _cancel_orders() -> void:
	_set_worker_pose_2d(&"")
	if not _march_group.is_empty():
		_march_group["tick"] = -1
		_march_group = {}
	holding_position = false
	patrol_active = false
	patrol_returning = false
	_charge_first_hit_used = false
	_acquire_left = 0.0
	_approach_refresh_left = 0.0
	_approach_target_at = Vector2.INF
	_approach_goal = Vector2.INF
	_clear_harvest_assignment()
	_build_pending_id = &""
	_build_spawned = null
	_repair_target = null
	_repair_accum = 0.0
	target = null
	_resume_attack_move = false
	_march_engagement_origin = null
	_breach_engagement = false
	_breach_checked_revision = -1
	_path.clear()
	_waypoint = 0
	_empty_path_retry_left = 0.0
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


func hold_position_2d() -> void:
	if dead:
		return
	stop()
	holding_position = true
	queue_redraw()


func patrol_to_2d(destination: Vector2) -> void:
	if dead:
		return
	var origin: Vector2 = world_position_2d()
	if origin.distance_to(destination) < 0.5:
		hold_position_2d()
		return
	attack_move_to_2d(destination)
	patrol_active = true
	patrol_origin = origin
	patrol_destination = destination
	patrol_returning = false


func _patrol_next_leg() -> void:
	patrol_returning = not patrol_returning
	_attack_move_goal = patrol_origin if patrol_returning else patrol_destination
	_plan_custom_path(_attack_move_goal)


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
	_empty_path_retry_left = 0.25 if _path.is_empty() else 0.0


func _movement_animation_2d(actual_speed: float) -> StringName:
	# Presentation follows measured displacement, not nominal speed.
	# A cavalryman sharing an infantry march pace therefore walks.
	if actual_speed <= 0.05:
		return &"idle"
	if actual_speed >= AUTHORED_RUN_SPEED_2D and is_instance_valid(_sprite) and _sprite.get_meta("original_art", false) and _sprite.sprite_frames.has_animation(&"run"):
		return &"run"
	return &"walk"


func _travel_to(destination: Vector2, delta: float) -> bool:
	_empty_path_retry_left = maxf(0.0, _empty_path_retry_left - delta)
	if _nav_revision != NavSystem.get_revision() or move_target.distance_to(destination) > 0.5 or (_path.is_empty() and _empty_path_retry_left <= 0.0):
		_plan_custom_path(destination)
	if _path.is_empty():
		velocity = Vector2.ZERO
		if _attack_anim_left <= 0.0:
			_play_animation(&"idle")
		# An unreachable goal is not an arrival. Retry when topology changes
		# or the cooldown expires; callers must not complete work remotely.
		return false
	var at: Vector2 = world_position_2d()
	while _waypoint < _path.size() and at.distance_to(_path[_waypoint]) <= WAYPOINT_EPSILON:
		_waypoint += 1
	if _waypoint >= _path.size():
		velocity = Vector2.ZERO
		return true
	var offset: Vector2 = Coords.to_pixels(_path[_waypoint] - at)
	var speed: float = march_move_speed_2d() * Coords.PIXELS_PER_UNIT
	velocity = offset.normalized() * minf(speed, offset.length() / maxf(delta, 0.001))
	if speed > 0.0 and offset.length() > Coords.PIXELS_PER_UNIT * 0.5:
		velocity = _steer_around_units(velocity, speed, delta)
	var previous: Vector2 = global_position
	move_and_slide()
	if previous.distance_to(global_position) < 0.01:
		_stuck_time += delta
		if _stuck_time > 0.8:
			_plan_custom_path(destination)
	else:
		_stuck_time = 0.0
		_dust_distance += previous.distance_to(global_position)
		if _dust_distance >= 45.0:
			_dust_distance = fposmod(_dust_distance, 45.0)
			if not _in_fog and is_instance_valid(_visual_world):
				_visual_world.emit_actor_ambient_2d(self, &"dust", 2)
	_face_2d(world_position_2d() + Coords.to_world(global_position - previous))
	if not (state == STATE_ATTACK_MOVE and _attack_anim_left > 0.0):
		var actual_speed: float = previous.distance_to(global_position) / (Coords.PIXELS_PER_UNIT * maxf(delta, 0.001))
		_play_animation(_movement_animation_2d(actual_speed))
	return false


func _face_2d(at: Vector2) -> void:
	var direction: Vector2 = at - world_position_2d()
	if direction.length_squared() <= 0.0001:
		return
	_facing_2d = direction.normalized()
	if is_instance_valid(_sprite) and absf(direction.x) > 0.01:
		_sprite.flip_h = direction.x < 0.0
	if is_instance_valid(_worker_pose_sprite) and absf(direction.x) > 0.01:
		_worker_pose_sprite.flip_h = direction.x < 0.0


static func directional_attack_2d(direction: Vector2) -> StringName:
	# Tiny Swords supplies right, up/down and diagonal right animations.
	# Horizontal flipping handles the corresponding left-facing variants.
	if direction.length_squared() <= 0.0001:
		return &"attack"
	var angle: float = rad_to_deg(atan2(direction.y, absf(direction.x)))
	if angle <= -67.5:
		return &"attack_up"
	if angle <= -22.5:
		return &"attack_up_right"
	if angle >= 67.5:
		return &"attack_down"
	if angle >= 22.5:
		return &"attack_down_right"
	return &"attack"


func _physics_process(delta: float) -> void:
	if dead or not GameState.match_active:
		return
	if _tick_temporary_lifetime(delta):
		return
	_update_animation_visibility()
	attack_cooldown_left = maxf(0.0, attack_cooldown_left - delta)
	_attack_anim_left = maxf(0.0, _attack_anim_left - delta)
	_tick_status_effects(delta)
	if dead:
		return
	_tick_skullpaint_frenzy(delta)
	_tick_buffs(delta)
	_tick_power_cooldowns(delta)
	_tick_caravan_routes(delta)
	_tick_censurer_chant(delta)
	_tick_cold_endurance(delta)
	if unit_id == &"captain_lieutenant":
		_tick_captain_heal_aura(delta)
	if unit_id == &"vrenn_jarl":
		_tick_vrenn_ice_aura()
	if _tick_knockback_2d(delta):
		_set_worker_pose_2d(&"")
		_refresh_visual_if_changed()
		return
	if _is_hard_disabled():
		velocity = Vector2.ZERO
		_play_animation(&"idle")
		_refresh_visual_if_changed()
		return
	match state:
		STATE_IDLE:
			velocity = Vector2.ZERO
			if _attack_anim_left <= 0.0:
				_play_animation(&"idle")
			_scan_for_enemy(delta)
		STATE_MOVE:
			if _travel_to(move_target, delta):
				stop()
		STATE_ATTACK_MOVE:
			_attack_move_tick(delta)
		STATE_ATTACK: _attack_tick(delta)
		STATE_BUILD: _build_tick(delta)
		STATE_REPAIR: _repair_tick(delta)
		STATE_HARVEST: _harvest_tick(delta)
	_refresh_visual_if_changed()


func can_attack() -> bool:
	return int(data.get("damage", 0)) > 0


func get_faction_id() -> StringName:
	return FactionDB.normalize_faction_id(data.get("faction", &""))


func is_hero() -> bool:
	return get_archetype() == FactionDB.ARCH_HERO


func support_radius_2d() -> float:
	if not is_hero():
		return 0.0
	var radius: float = 0.0
	for power_id in FactionDB.powers_for_hero(unit_id):
		var spec: Dictionary = FactionDB.power(power_id)
		if int(spec.get("level_required", 1)) <= level and SUPPORT_POWER_KINDS.has(String(spec.get("kind", ""))):
			radius = maxf(radius, _power_radius(spec))
	return radius


func _support_escort_engaged_2d() -> bool:
	# Only group attack-move orders use the support policy. Individual
	# attacks, patrols and ordinary movement retain their original rules.
	if _march_group.is_empty() or not _resume_attack_move or patrol_active or not is_hero():
		return false
	var radius: float = minf(support_radius_2d(), SUPPORT_ESCORT_MAX_RADIUS)
	if radius <= 0.0:
		return false
	var origin: Vector2 = world_position_2d()
	for member in _march_group.members:
		var peer: Node = member.get_ref()
		if not is_instance_valid(peer) or peer == self or peer.dead or peer.state != STATE_ATTACK:
			continue
		if peer._march_group.get("token") != _march_group.token or peer._is_hard_disabled():
			continue
		var reach: float = float(peer.data.get("attack_range", 0.0))
		if reach >= 4.0 or not peer.can_attack() or peer.support_radius_2d() > 0.0:
			continue
		var at: Vector2 = peer.world_position_2d()
		if at.distance_to(origin) > radius or not peer._is_live_actor(peer.target):
			continue
		# A soldier merely chasing an unreachable target is not cover.
		if peer._combat_distance_to_2d(peer.target, at) > reach:
			continue
		# Cover is directional: the hero should be behind or roughly
		# alongside the fighting soldier relative to the actual enemy.
		# Otherwise an escort behind the hero could halt the vanguard
		# in an exposed position instead of allowing it to advance.
		var fighting_direction: Vector2 = (peer.target.world_position_2d() - at).normalized()
		if fighting_direction.is_zero_approx():
			continue
		if (origin - at).dot(fighting_direction) > 0.5:
			continue
		return true
	return false


func _attack_move_tick(delta: float) -> void:
	if _scan_for_enemy(delta):
		return
	if _support_escort_engaged_2d():
		velocity = Vector2.ZERO
		if _attack_anim_left <= 0.0:
			_play_animation(&"idle")
		return
	if _travel_to(_attack_move_goal, delta):
		if patrol_active:
			_patrol_next_leg()
		else:
			stop()


func _is_live_actor(actor: Variant) -> bool:
	# A queued-for-deletion target can already be a freed Object on the
	# next physics tick. A typed Node parameter rejects that reference
	# before this validity guard even runs. Validate the Variant first.
	return is_instance_valid(actor) and actor is Node2D and actor.has_method("world_position_2d") and not bool(actor.get("dead"))


func _building_edge_radius(node: Node) -> float:
	if is_instance_valid(node) and node.has_method("get_footprint"):
		var fp: Vector2 = node.get_footprint()
		return maxf(fp.x, fp.y) * 0.5
	return 0.0


func _combat_distance_to_2d(victim: Node, at: Vector2) -> float:
	if victim.has_method("combat_distance_2d"):
		return victim.combat_distance_2d(at)
	return at.distance_to(victim.world_position_2d())


func attack_target_2d(victim: Node) -> bool:
	if dead or not _is_live_actor(victim) or int(victim.get("team")) == team or not _can_see_target(victim):
		return false
	if not can_attack():
		move_to_2d(victim.world_position_2d())
		return true
	_cancel_orders()
	target = victim
	state = STATE_ATTACK
	# The attack tick chooses the actual reachable approach slot; routing to
	# the target center first would calculate a route that is never used.
	return true


func _scan_for_enemy(delta: float) -> bool:
	# Orders still acquire immediately; idle units and moving volleys no
	# longer query identical neighborhoods every physics frame.
	if not can_attack():
		return false
	if state == STATE_ATTACK_MOVE and _can_fire_while_attack_moving() and attack_cooldown_left > 0.0:
		return false
	_acquire_left -= delta
	if _acquire_left > 0.0:
		return false
	_acquire_left = ACQUIRE_INTERVAL + float(get_instance_id() % 5) * 0.01
	return _try_auto_acquire_enemy()


func _wave_siege_supported_2d(defense: Node, origin: Vector2) -> bool:
	# A ranged detachment supports the particular defense its nearby
	# infantry is already attacking, rather than wasting volleys on a
	# second tower. No shared bonus or changes to actual weapon damage.
	var objective: Variant = get_meta("ai_wave_objective", null)
	for peer in _nearby_units_2d(12.0):
		if peer == self or not _is_live_actor(peer) or peer.team != team or peer.state != STATE_ATTACK:
			continue
		if not peer.has_meta("ai_wave_objective") or peer.get_meta("ai_wave_objective") != objective or peer.has_meta("ai_wave_rally"):
			continue
		if peer._is_hard_disabled() or not peer.can_attack() or float(peer.data.get("attack_range", 0.0)) >= 4.0:
			continue
		if not is_instance_valid(peer.target) or peer.target != defense:
			continue
		var at: Vector2 = peer.world_position_2d()
		if at.distance_to(origin) <= 12.0 and peer._combat_distance_to_2d(defense, at) <= float(peer.data.attack_range):
			return true
	return false


func _wave_cavalry_intercept_2d(origin: Vector2, attack_range: float) -> Node2D:
	# A short opportunistic charge, bounded by the existing march leash.
	# Only exposed ranged troops with an actual faction matchup bonus
	# qualify; this is not a new attack type or a damage multiplier.
	if not NavSystem.is_ready_for_queries():
		return null
	var enemy: int = GameState.enemy_team_of(team)
	var neighbors: Array = _nearby_units_2d(CAVALRY_INTERCEPT_RADIUS + 4.0)
	var screens: Array[Node] = []
	var targets: Array[Node] = []
	for actor in neighbors:
		if not _is_live_actor(actor) or actor.team != enemy or not actor.can_attack() or actor.can_build() or not _can_see_target(actor):
			continue
		var reach: float = float(actor.data.get("attack_range", 0.0))
		if reach < 4.0 and not actor._is_hard_disabled():
			screens.append(actor)
		elif actor.get_archetype() == FactionDB.ARCH_RANGED and not actor.is_hero() and not actor._can_fire_while_attack_moving() and _matchup_damage_2d(actor) > int(data.damage):
			targets.append(actor)
	var defenses: Array = []
	if not targets.is_empty():
		defenses = get_tree().get_nodes_in_group("buildings_team_%d" % enemy)
	var best: Node2D
	var best_distance: float = CAVALRY_INTERCEPT_RADIUS + 0.0001
	for actor in targets:
		var at: Vector2 = actor.world_position_2d()
		var distance: float = origin.distance_to(at)
		if distance <= attack_range or distance > CAVALRY_INTERCEPT_RADIUS or distance >= best_distance:
			continue
		# A blocked straight approach is not an exposed charge lane.
		if not NavSystem.grid.has_line_of_sight(origin, at):
			continue
		var covered: bool = false
		var direction: Vector2 = (at - origin).normalized()
		for screen in screens:
			var point: Vector2 = screen.world_position_2d()
			var along: float = (point - origin).dot(direction)
			if (along > 0.0 and along < distance and Geometry2D.get_closest_point_to_segment(point, origin, at).distance_to(point) <= CAVALRY_SCREEN_WIDTH) or point.distance_to(at) <= float(screen.data.get("attack_range", 0.0)) + 0.5:
				covered = true
				break
		if covered:
			continue
		for defense in defenses:
			if not _is_live_actor(defense) or not defense.is_defense() or defense.under_construction or defense.get_effective_damage() <= 0 or not _can_see_target(defense):
				continue
			if at.distance_to(defense.world_position_2d()) < defense.get_effective_range():
				covered = true
				break
		if not covered:
			best = actor
			best_distance = distance
	return best


func _try_auto_acquire_enemy() -> bool:
	if not can_attack():
		return false
	var enemy_team: int = GameState.enemy_team_of(team)
	var nearest: Node2D
	var moving_fire: bool = state == STATE_ATTACK_MOVE and _can_fire_while_attack_moving()
	var attack_range: float = float(data.get("attack_range", 0.0))
	var protected_support: bool = _support_escort_engaged_2d()
	# Only deployed AI waves use siege target priorities. Direct player
	# orders, idle guards, patrols and assembly marches are unchanged.
	var siege_wave: bool = state == STATE_ATTACK_MOVE and _resume_attack_move and not patrol_active and not holding_position and has_meta("ai_wave_objective") and not has_meta("ai_wave_rally")
	var acquire_range: float = attack_range * (1.0 if moving_fire or holding_position or protected_support else AUTO_ACQUIRE_RANGE_MULT)
	var best_distance: float = INF
	var best_priority: int = -1
	var origin: Vector2 = world_position_2d()
	var candidates: Array = _nearby_units_2d(acquire_range)
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world != null:
		candidates.append_array(world.nearby_buildings_2d(origin, acquire_range, enemy_team))
	else:
		candidates.append_array(get_tree().get_nodes_in_group("buildings_team_%d" % enemy_team))
	for actor in candidates:
		if not is_instance_valid(actor) or not _is_live_actor(actor) or actor.team != enemy_team:
			continue
		var distance: float = _combat_distance_to_2d(actor, origin)
		if distance > acquire_range:
			continue
		# Fight an armed unit already within reach before attacking a
		# nearby worker or structure. Never chase a farther threat instead
		# of engaging a target in reach. Explicit orders bypass this scan.
		var priority: int = 0
		if distance <= attack_range:
			priority = 1
			if actor.has_method("is_native_rts_unit") and actor.can_attack():
				priority = 2
				# Exploit existing faction and archetype advantages only
				# against reachable combatants, never by chasing farther.
				if _matchup_damage_2d(actor) > int(data.damage):
					priority = 3
				if siege_wave:
					priority += 2
			elif siege_wave and actor.has_method("is_defense") and actor.is_defense() and not actor.under_construction and actor.get_effective_damage() > 0:
				priority = 2
				if attack_range >= 4.0 and _wave_siege_supported_2d(actor, origin):
					priority = 3
		if priority < best_priority or (priority == best_priority and distance >= best_distance):
			continue
		if not _can_see_target(actor):
			continue
		best_priority = priority
		best_distance = distance
		nearest = actor
	# Do not abandon any attack already in weapon reach. Only deployed
	# melee cavalry may widen the acquisition scan for exposed archers.
	if siege_wave and not moving_fire and not protected_support and attack_range < 4.0 and get_archetype() == FactionDB.ARCH_CAVALRY and best_priority <= 0:
		var interception: Node2D = _wave_cavalry_intercept_2d(origin, attack_range)
		if is_instance_valid(interception):
			nearest = interception
	# Identify a breach engagement even when the blocking wall was
	# selected by the ordinary in-range acquisition scan.
	var barrier: Node2D
	if not protected_support and (nearest == null or nearest.has_method("blocks_siege_cell_2d")):
		barrier = _blocked_march_barrier_2d()
	if nearest == null:
		nearest = barrier
	if nearest == null:
		return false
	_breach_engagement = barrier != null and nearest == barrier
	_breach_checked_revision = NavSystem.get_revision() if _breach_engagement else -1
	if _breach_engagement:
		# Mounted archers must stop and approach a blocking defense.
		moving_fire = false
	# Cached approach slots belong to the previous target, not the order.
	if target != nearest:
		_approach_goal = Vector2.INF
		_approach_target_at = Vector2.INF
		_approach_refresh_left = 0.0
	target = nearest
	if moving_fire:
		if attack_cooldown_left <= 0.0:
			_perform_attack()
			attack_cooldown_left = _effective_attack_cooldown()
		# A moving volley does not reserve a stationary attack slot.
		target = null
		return false
	if _resume_attack_move:
		_march_engagement_origin = world_position_2d()
		if not _march_group.is_empty():
			_march_group["tick"] = -1
	state = STATE_ATTACK
	# Defer approach planning to the attack tick, even on auto-acquisition.
	return true


func _blocked_march_barrier_2d() -> Node2D:
	# Breaching is a fallback for an unreachable attack-move destination,
	# not an automatic siege during normal movement or patrol.
	if state != STATE_ATTACK_MOVE or not can_attack() or patrol_active or not _path.is_empty():
		return null
	if not NavSystem.is_ready_for_queries() or _nav_revision != NavSystem.get_revision():
		return null
	if not _attack_move_goal.is_finite():
		return null
	var origin: Vector2 = world_position_2d()
	var limit: float = maxf(MARCH_CHASE_MIN, float(data.attack_range) * MARCH_CHASE_RANGE_MULT)
	var end: Vector2 = origin.move_toward(_attack_move_goal, limit + 2.0)
	var blocked: Variant = NavSystem.grid.first_blocked_cell(origin, end)
	if blocked == null or blocked == NavSystem.grid.world_to_cell(origin):
		return null
	var enemy_team: int = GameState.enemy_team_of(team)
	var world: Node = _visual_world if is_instance_valid(_visual_world) else get_tree().get_first_node_in_group("native_rts_world")
	var candidates: Array = world.nearby_buildings_2d(origin, limit, enemy_team) if world != null else get_tree().get_nodes_in_group("buildings_team_%d" % enemy_team)
	var best: Node2D
	var best_distance: float = INF
	for actor in candidates:
		if not _is_live_actor(actor) or actor.team != enemy_team or not actor.has_method("blocks_siege_cell_2d"):
			continue
		if not actor.blocks_siege_cell_2d(blocked) or not _can_see_target(actor):
			continue
		var distance: float = _combat_distance_to_2d(actor, origin)
		if distance <= limit and distance < best_distance:
			best = actor
			best_distance = distance
	return best


func _finish_engagement_2d(rejoin_delay: float = 0.0) -> void:
	target = null
	_approach_goal = Vector2.INF
	_approach_target_at = Vector2.INF
	_approach_refresh_left = 0.0
	_march_engagement_origin = null
	_breach_engagement = false
	_breach_checked_revision = -1
	velocity = Vector2.ZERO
	if holding_position:
		state = STATE_IDLE
	elif _resume_attack_move:
		state = STATE_ATTACK_MOVE
		if not _march_group.is_empty():
			_march_group["tick"] = -1
		_acquire_left = maxf(_acquire_left, rejoin_delay)
		_plan_custom_path(_attack_move_goal)
	else:
		stop()


func _try_resume_breach_2d() -> bool:
	# Other troops may destroy a different section, or a gate may open.
	# Only automatic breach orders reconsider their destination. Do not
	# run a second A* search on every combat tick.
	if not _breach_engagement or not _resume_attack_move or not NavSystem.is_ready_for_queries():
		return false
	var revision: int = NavSystem.get_revision()
	if _breach_checked_revision == revision:
		return false
	_breach_checked_revision = revision
	var route: Array[Vector2] = NavSystem.find_path_2d(world_position_2d(), _attack_move_goal)
	if route.is_empty():
		return false
	_finish_engagement_2d(MARCH_REJOIN_SCAN_DELAY)
	return true


func _attack_tick(delta: float) -> void:
	if not _is_live_actor(target) or not _can_see_target(target):
		_finish_engagement_2d()
		return
	if _try_resume_breach_2d():
		return
	var at: Vector2 = target.world_position_2d()
	var attack_range: float = float(data.attack_range)
	# The radius remains a conservative neighborhood bound for approach
	# planning; actual hits use the exact footprint distance.
	var reach: float = attack_range + _building_edge_radius(target)
	# Old snapshots have no engagement origin. Initialize it at the
	# restored position rather than invalidating the existing order.
	if _resume_attack_move and _march_engagement_origin == null:
		_march_engagement_origin = world_position_2d()
	if _combat_distance_to_2d(target, world_position_2d()) > attack_range:
		if holding_position:
			_finish_engagement_2d()
			return
		if _support_escort_engaged_2d():
			_finish_engagement_2d(MARCH_REJOIN_SCAN_DELAY)
			return
		if _resume_attack_move:
			var origin: Vector2 = _march_engagement_origin
			var leash: float = maxf(MARCH_CHASE_MIN, float(data.attack_range) * MARCH_CHASE_RANGE_MULT)
			if _combat_distance_to_2d(target, origin) > leash:
				_finish_engagement_2d(MARCH_REJOIN_SCAN_DELAY)
				return
		_approach_refresh_left -= delta
		if not _approach_goal.is_finite() or _approach_refresh_left <= 0.0 or _approach_target_at.distance_to(at) > 0.75:
			_approach_goal = attack_approach_goal_2d(target, reach)
			_approach_target_at = at
			_approach_refresh_left = 0.45 + float(get_instance_id() % 7) * 0.015
		if _travel_to(_approach_goal, delta):
			# A route can terminate just outside reach (blocked destination).
			# Retry the approach at a bounded interval instead of issuing two
			# identical searches on every physics frame.
			_approach_refresh_left = minf(_approach_refresh_left, APPROACH_RETRY_MIN)
		return
	velocity = Vector2.ZERO
	_face_2d(at)
	if attack_cooldown_left <= 0.0:
		_perform_attack()
		attack_cooldown_left = _effective_attack_cooldown()
	elif _attack_anim_left <= 0.0:
		_play_animation(&"idle")


func attack_approach_goal_2d(victim: Node2D, reach: float) -> Vector2:
	# Preserve the existing range rule; positions are movement goals only.
	var at: Vector2 = victim.world_position_2d()
	var origin: Vector2 = world_position_2d()
	if reach <= 0.4 or not NavSystem.is_ready_for_queries():
		return at
	var direction: Vector2 = (origin - at).normalized()
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	var radius: float = maxf(0.2, reach - 0.18)
	var world: Node = _visual_world if is_instance_valid(_visual_world) else get_tree().get_first_node_in_group("native_rts_world")
	var others: Array = world.nearby_units_2d(at, reach + 6.0) if world != null else get_tree().get_nodes_in_group("units")
	# Resolve eligible allies and their occupied positions once, not once
	# for every candidate. A Vector3 holds position and required clearance.
	var occupied_slots: Array[Vector3] = []
	var own_radius: float = body_radius_2d()
	for ally in others:
		if ally == self or not _is_live_actor(ally) or ally.team != team or ally.target != victim:
			continue
		var separation: float = own_radius + ally.body_radius_2d() + 0.2
		var occupied: Vector2 = ally.world_position_2d()
		if ally._approach_goal.is_finite() and ally._approach_target_at.distance_to(at) <= 0.75 and _combat_distance_to_2d(victim, occupied) > float(ally.data.get("attack_range", 0.0)):
			occupied = ally._approach_goal
		occupied_slots.append(Vector3(occupied.x, occupied.y, separation))
	var best: Vector2 = at
	var best_score: float = INF
	var candidates: Array[Vector2] = []
	if victim.has_method("combat_approach_candidates_2d"):
		candidates = victim.combat_approach_candidates_2d(origin, float(data.attack_range))
	else:
		for i in range(16):
			candidates.append(at + direction.rotated(TAU * float(i) / 16.0) * radius)
	for candidate in candidates:
		if not NavSystem.grid.is_cell_walkable(NavSystem.grid.world_to_cell(candidate)):
			continue
		var score: float = origin.distance_to(candidate)
		if _approach_goal.is_finite() and _approach_goal.distance_to(candidate) < 0.4:
			score -= 0.35
		for slot in occupied_slots:
			var distance_squared: float = candidate.distance_squared_to(Vector2(slot.x, slot.y))
			if distance_squared < slot.z * slot.z:
				score += (slot.z - sqrt(distance_squared)) * 12.0
		if score < best_score:
			best_score = score
			best = candidate
	return best


func _matchup_damage_2d(victim: Node) -> int:
	# Share the actual matchup calculation with target acquisition so
	# selection respects faction exceptions, immunity and research.
	var arch: StringName = victim.get_archetype()
	var faction: StringName = victim.get_faction_id()
	var base: int = int(data.damage)
	var damage: int = FactionDB.damage_after_bonus(get_archetype(), arch, base, get_faction_id(), faction)
	if damage > base:
		var reduction: float = 1.0
		if victim.has_method("has_status_effect") and victim.has_status_effect(&"counter_immunity"):
			reduction = 0.0
		elif victim.has_method("_counter_bonus_reduction_multiplier"):
			reduction = victim._counter_bonus_reduction_multiplier()
		damage = base + roundi(float(damage - base) * reduction)
	var signature_mult: float = _signature_damage_multiplier(victim, faction)
	if signature_mult > 1.0 and victim.has_method("_counter_bonus_reduction_multiplier"):
		signature_mult = 1.0 + (signature_mult - 1.0) * victim._counter_bonus_reduction_multiplier()
	return roundi(float(damage) * signature_mult)


func _perform_attack() -> void:
	if not _is_live_actor(target) or not _can_see_target(target):
		return
	var damage: int = _matchup_damage_2d(target)
	damage = roundi(float(damage) * _moving_accuracy_damage_multiplier())
	damage = roundi(float(damage) * _pack_damage_multiplier())
	damage = roundi(float(damage) * _tech_attack_damage_multiplier())
	var mult: float = 1.0
	for buff in _buffs:
		if buff.kind == "damage_mult":
			mult *= float(buff.value)
	for effect in _status_effects:
		if effect.get("kind", &"") == &"damage_mult":
			mult *= maxf(0.01, float(effect.get("value", 1.0)))
	damage = roundi(float(damage) * mult)
	var victim: Node2D = target
	var at: Vector2 = victim.world_position_2d()
	var hp_before: int = victim.hp
	_face_2d(at)
	_play_animation(&"attack")
	_attack_anim_left = 0.6
	var visual_world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if visual_world != null:
		var ranged: bool = float(data.get("attack_range", 0.0)) >= 4.0
		var effect_color: Color = _visual_unit_color().lightened(0.25) if ranged else Color("#f7e5bd")
		visual_world.spawn_combat_fx_2d(self, victim, ranged, effect_color)
	_apply_direct_damage(victim, damage, maxf(_attack_pierce_ratio(), _vela_pierce_ratio()))
	if unit_id == &"jarl_thane" and _is_live_actor(victim) and victim.has_method("knockback_2d"):
		victim.knockback_2d(victim.world_position_2d() - world_position_2d())
	var killed: bool = not _is_live_actor(victim)
	_apply_life_drain_on_hit(maxi(0, hp_before - int(victim.hp)))
	_apply_roster_on_hit(victim, damage, killed, at)
	if unit_id == &"brassguard":
		_apply_area_damage(at, BRASSGUARD_SPLASH_RADIUS * _tech_effect_mult(&"splash_radius_mult"),
			maxi(1, roundi(float(damage) * BRASSGUARD_SPLASH_FALLOFF)), victim)
	if killed and victim.has_method("is_native_rts_unit"):
		_award_kill_xp(victim)


func apply_starvation_damage_2d(ratio: float) -> void:
	if dead or can_build() or not can_attack() or has_meta("temporary_summon") or has_meta("mirage_decoy") or ratio <= 0.0 or not is_finite(ratio):
		return
	# Hunger is not an attack: shields, armor and dodge do not feed troops.
	# Normal death handling still releases the unit and population slot.
	_apply_status_damage(maxi(1, ceili(float(max_hp) * ratio)))


func apply_damage(amount: int, source: Object = null) -> void:
	apply_piercing_damage(amount, 0.0, source)


func apply_piercing_damage(amount: int, pierce_ratio: float, source: Object = null) -> void:
	if dead or amount <= 0:
		return
	if _try_tech_dodge_first_attack(source):
		return
	var mult: float = BANNER_DISCIPLINE_DAMAGE_MULT if _has_banner_discipline() else 1.0
	for effect in _status_effects:
		if effect.get("kind", &"") == &"damage_taken_mult":
			mult *= maxf(0.01, float(effect.get("value", 1.0)))
		elif effect.get("kind", &"") == &"hero_damage_taken_mult" and is_instance_valid(source) and source.has_method("is_hero") and source.is_hero():
			mult *= maxf(0.01, float(effect.get("value", 1.0)))
	var final_amount: int = maxi(1, roundi(float(amount) * mult))
	if final_amount < amount:
		final_amount += roundi(float(amount - final_amount) * clampf(pierce_ratio, 0.0, 1.0))
	var previous_hp: int = hp
	_apply_status_damage(final_amount, source)
	# Reactions never create invulnerability, stop orders or block damage.
	# Play the shield pose only for actual mitigation and never for hunger.
	if not dead and hp < previous_hp and is_instance_valid(source) and "team" in source and int(source.team) != team and _attack_anim_left <= 0.0:
		if final_amount < amount and _play_authored_action_2d(&"block"):
			return
		_play_authored_action_2d(&"hurt")



func heal(amount: int) -> void:
	if not dead and amount > 0:
		var old_hp: int = hp
		hp = mini(max_hp, hp + amount)
		var feedback_world: Node = get_tree().get_first_node_in_group("native_rts_world")
		if is_instance_valid(feedback_world):
			feedback_world.spawn_combat_value_2d(self, hp - old_hp, true)
		queue_redraw()


func _die(source: Object) -> void:
	_cancel_orders()
	state = STATE_DEAD
	_refresh_related_passives()
	collision_layer = 0
	collision_mask = 0
	var temporary: bool = has_meta("temporary_summon") or has_meta("mirage_decoy")
	if not temporary:
		_apply_reaping_tithe_2d(world_position_2d())
		_spawn_signature_death_units()
		_schedule_husk_rebirth()
		var world: Node = get_tree().get_first_node_in_group("native_rts_world")
		if world != null:
			world.record_corpse_2d(self, _sprite)
	died.emit(self)
	var killer: int = int(source.get("team")) if is_instance_valid(source) and "team" in source else GameState.TEAM_NEUTRAL
	var hero_killer: bool = is_instance_valid(source) and source.has_method("is_hero") and source.is_hero()
	GameState.record_unit_death(team, killer, is_hero(), hero_killer, not temporary and not can_build(), unit_id, Coords.to_legacy(world_position_2d()))
	if is_hero() and not has_meta("temporary_summon") and not has_meta("mirage_decoy"):
		GameState.queue_hero_respawn(team, unit_id, level, xp)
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
	# Spend atomically at arrival, not when the order is dispatched.
	if not GameState.pay_building_cost_2d(team, id):
		GameState.notify_placement_denied(team, id, GameState.building_cost_block_reason_2d(team, id))
		stop()
		return
	_build_spawned = world.spawn_building_2d(id, team, _build_target_pos, false)
	if _build_spawned == null:
		GameState.refund_building_cost_2d(team, id)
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


func _harvest_source_valid_2d(source: Variant) -> bool:
	return is_instance_valid(source) and source is Node2D and source.has_method("is_harvest_source") and source.is_harvest_source()


func _harvest_source_kind_2d(source: Node) -> StringName:
	return source.resource_kind_2d() if source.has_method("resource_kind_2d") else &"gold"


func start_harvest(source: Node) -> bool:
	if dead or not can_build() or not _harvest_source_valid_2d(source):
		return false
	var natural: bool = source.has_method("is_natural_resource_2d") and source.is_natural_resource_2d()
	if natural:
		var world: Node = get_tree().get_first_node_in_group("native_rts_world")
		if team == GameState.human_team and is_instance_valid(world) and is_instance_valid(world.fog) and not world.fog.point_visible(source.world_position_2d()):
			return false
	elif not _is_live_actor(source) or int(source.get("team")) != team:
		return false
	if not source.can_accept_harvester(self):
		return false
	var next_kind: StringName = _harvest_source_kind_2d(source)
	var delivery_kind: StringName = _harvest_resource if _harvest_cargo > 0 else next_kind
	var dropoff: Node2D = _nearest_harvest_dropoff(delivery_kind)
	if dropoff == null:
		return false
	_cancel_orders()
	if not source.assign_harvester(self):
		return false
	_harvest_target = source
	_harvest_dropoff = dropoff
	_harvest_returning = _harvest_cargo >= HARVEST_CARGO_CAPACITY or (_harvest_cargo > 0 and (_harvest_resource != next_kind or (source.has_method("has_realm_recipe_2d") and source.has_realm_recipe_2d())))
	state = STATE_HARVEST
	_plan_custom_path(dropoff.world_position_2d() if _harvest_returning else source.world_position_2d())
	return true


func _valid_harvest_dropoff_2d(site: Variant, resource: StringName) -> bool:
	return is_instance_valid(site) and site is Node2D and not site.dead and site.team == team and not bool(site.get_meta("ai_logistics_closed", false)) and site.has_method("accepts_harvest_delivery_2d") and site.accepts_harvest_delivery_2d(resource)


func can_auto_harvest_2d() -> bool:
	return not dead and can_build() and state == STATE_IDLE and not holding_position and not has_meta("temporary_summon") and not has_meta("mirage_decoy") and not _is_hard_disabled() and _knockback_left <= 0.0


func harvest_route_length_2d(site: Node2D, delivery: bool = false) -> float:
	if not is_instance_valid(site):
		return INF
	var edge: float = site.harvest_edge_radius_2d() if site.has_method("harvest_edge_radius_2d") else _building_edge_radius(site)
	var reach: float = (HARVEST_DROPOFF_RANGE if delivery else HARVEST_RANGE) + edge
	var at: Vector2 = world_position_2d()
	var goal: Vector2 = site.world_position_2d()
	var direct: float = at.distance_to(goal)
	if direct <= reach:
		return direct
	var route: Array[Vector2] = NavSystem.find_path_2d(at, goal)
	if route.is_empty() or route[-1].distance_to(goal) > reach:
		return INF
	var length: float = at.distance_to(route[0])
	for i in range(1, route.size()):
		length += route[i - 1].distance_to(route[i])
	return length


func start_cargo_delivery_2d() -> bool:
	if not can_auto_harvest_2d() or _harvest_cargo <= 0:
		return false
	var site: Node2D = _nearest_harvest_dropoff(_harvest_resource, true)
	if site == null:
		return false
	_cancel_orders()
	_harvest_dropoff = site
	_harvest_returning = true
	state = STATE_HARVEST
	_plan_custom_path(site.world_position_2d())
	return true


func _nearest_harvest_dropoff(resource: StringName = &"gold", reachable_only: bool = false) -> Node2D:
	var player = GameState.get_player(team)
	var candidates: Array[Node2D] = []
	if player == null:
		return null
	for building in player.buildings:
		if _valid_harvest_dropoff_2d(building, resource):
			candidates.append(building)
	if candidates.is_empty():
		return null
	if candidates.size() == 1 and not reachable_only:
		return candidates[0]
	# Compare reachable path lengths at assignment and departure, not every frame.
	var best: Node2D
	var fallback: Node2D
	var best_distance: float = INF
	var fallback_distance: float = INF
	var at: Vector2 = world_position_2d()
	for building in candidates:
		var d: float = at.distance_to(building.world_position_2d())
		if d < fallback_distance:
			fallback = building
			fallback_distance = d
		var length: float = harvest_route_length_2d(building, true)
		if length < best_distance:
			best_distance = length
			best = building
	return best if best != null or reachable_only else fallback


func _harvest_tick(delta: float) -> void:
	if not _harvest_source_valid_2d(_harvest_target):
		if _harvest_cargo <= 0:
			stop()
			return
		_harvest_returning = true
	var delivery_kind: StringName = _harvest_resource if _harvest_cargo > 0 else (_harvest_source_kind_2d(_harvest_target) if _harvest_source_valid_2d(_harvest_target) else &"gold")
	if not _valid_harvest_dropoff_2d(_harvest_dropoff, delivery_kind):
		_harvest_dropoff = _nearest_harvest_dropoff(delivery_kind)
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
			var owner = GameState.get_player(team)
			match _harvest_resource:
				&"wood":
					if owner != null:
						owner.wood += _harvest_cargo
				&"stone":
					if owner != null:
						owner.stone += _harvest_cargo
				_: GameState.add_gold(team, _harvest_cargo)
			_harvest_dropoff.note_storage_activity_2d()
		_harvest_cargo = 0
		_harvest_returning = false
		if not _harvest_source_valid_2d(_harvest_target):
			stop()
			return
		_plan_custom_path(_harvest_target.world_position_2d())
		return
	var at: Vector2 = _harvest_target.world_position_2d()
	var edge: float = _harvest_target.harvest_edge_radius_2d() if _harvest_target.has_method("harvest_edge_radius_2d") else _building_edge_radius(_harvest_target)
	if world_position_2d().distance_to(at) > HARVEST_RANGE + edge:
		if _travel_to(at, delta):
			_plan_custom_path(at)
		return
	velocity = Vector2.ZERO
	_face_2d(at)
	if _harvest_target.has_method("has_realm_recipe_2d") and _harvest_target.has_realm_recipe_2d():
		_play_animation(&"attack" if _harvest_target.agriculture_active else &"idle")
		return
	_play_animation(&"attack")
	var natural: bool = _harvest_target.has_method("take_resource_2d")
	var source_rate: float = _harvest_target.harvest_rate_2d() * natural_tool_multiplier_2d() if natural else _harvest_target.harvest_gold_per_second()
	if source_rate <= 0.0:
		return
	_harvest_accum += source_rate * delta
	var whole: int = floori(_harvest_accum)
	if whole <= 0:
		return
	_harvest_accum -= float(whole)
	var gathered: int = mini(maxi(0, HARVEST_CARGO_CAPACITY - _harvest_cargo), whole)
	if _harvest_cargo == 0:
		_harvest_resource = _harvest_source_kind_2d(_harvest_target)
	if natural:
		gathered = _harvest_target.take_resource_2d(self, gathered)
	_harvest_cargo += gathered
	if whole > gathered and _harvest_source_valid_2d(_harvest_target):
		_harvest_accum += float(whole - gathered)
	if _harvest_cargo >= HARVEST_CARGO_CAPACITY or not _harvest_source_valid_2d(_harvest_target):
		_harvest_returning = true
		_harvest_dropoff = _nearest_harvest_dropoff(_harvest_resource)
		if _harvest_dropoff != null:
			_plan_custom_path(_harvest_dropoff.world_position_2d())
		else:
			stop()


func can_equip_tool_2d() -> bool:
	var player = GameState.get_player(team)
	return GameState.match_active and not dead and can_build() and not tool_equipped_2d and not has_meta("temporary_summon") and not has_meta("mirage_decoy") and player != null and player.tools > 0


func equip_tool_2d() -> bool:
	if not can_equip_tool_2d():
		return false
	var player = GameState.get_player(team)
	player.tools -= 1
	tool_equipped_2d = true
	return true


func natural_tool_multiplier_2d() -> float:
	return NATURAL_TOOL_MULT_2D if tool_equipped_2d else 1.0


func working_at_realm_site_2d(site: Node2D) -> bool:
	return not dead and state == STATE_HARVEST and _harvest_target == site and not _harvest_returning and _harvest_cargo == 0 and not _is_hard_disabled() and _knockback_left <= 0.0 and world_position_2d().distance_to(site.world_position_2d()) <= HARVEST_RANGE + _building_edge_radius(site)


func harvest_resource_2d() -> StringName:
	return _harvest_resource


func harvest_cargo() -> int:
	return _harvest_cargo


func _clear_harvest_assignment() -> void:
	if _harvest_target != null and is_instance_valid(_harvest_target) and _harvest_target.has_method("unassign_harvester"):
		_harvest_target.unassign_harvester(self)
	_harvest_target = null
	_harvest_dropoff = null
	_harvest_returning = false
	_harvest_accum = 0.0

func food_work_multiplier_2d() -> float:
	var owner = GameState.get_player(team)
	return owner.food_work_multiplier_2d() if owner != null else 1.0


func _builder_build_speed_multiplier() -> float:
	var base: float = CENSURER_BUILD_SPEED_MULT if unit_id == &"censurer" and get_faction_id() == &"ashen" else 1.0
	return base

func _make_sprite() -> void:
	if unit_id == &"walking_oak":
		return # Distinct original procedural oak; final art remains pending.
	var role: String = UnitArt.role_for(unit_id, get_archetype(), bool(data.get("mounted_visual", false)))
	var hero: bool = get_archetype() == &"hero"
	var frames: SpriteFrames = OriginalTroops.frames_for(unit_id, get_archetype(), role)
	var authored: bool = frames != null
	var pixel_scale: float = 0.022 * Coords.PIXELS_PER_UNIT
	var feet_offset: float = -40.0
	if not authored and role in ["mounted", "mounted_archer"]:
		frames = MountedArt.frames_for(unit_id, team, role == "mounted_archer", hero)
		pixel_scale = MountedArt.PIXEL_SIZE * Coords.PIXELS_PER_UNIT
		feet_offset = -float(MountedArt.FEET) + float(MountedArt.HEIGHT) * 0.5
	if frames == null:
		return
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "UnitSprite"
	_sprite.set_meta("role", role)
	_sprite.sprite_frames = frames
	if authored:
		_sprite.material = FactionPalette.material_for(get_faction_id(), team, true)
		_sprite.set_meta("original_art", true)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = UnitArt.silhouette_scale_2d(get_archetype(), int(data.get("hp", 0)), role) * pixel_scale * (1.12 if hero else 1.0)
	_sprite.offset.y = feet_offset
	add_child(_sprite)
	_sprite.play(&"idle")


func _update_animation_visibility() -> void:
	if not is_instance_valid(_sprite):
		return
	var on_screen: bool = not _in_fog and (not is_instance_valid(_visual_world) or _visual_world.animation_on_screen_2d(global_position))
	_set_animation_suspended(not on_screen)


func _set_animation_suspended(value: bool) -> void:
	if not is_instance_valid(_sprite) or _animation_suspended == value:
		return
	_animation_suspended = value
	if value:
		_sprite.pause()
		if is_instance_valid(_worker_pose_sprite):
			_worker_pose_sprite.pause()
	elif is_instance_valid(_worker_pose_sprite) and _worker_pose_sprite.visible:
		_worker_pose_sprite.play(&"work")
	elif _sprite.sprite_frames.has_animation(_requested_animation):
		_sprite.play(_requested_animation)


func worker_activity_2d() -> StringName:
	if not can_build() or dead or has_meta("mirage_decoy") or has_meta("temporary_summon"):
		return &""
	if state == STATE_BUILD:
		if is_instance_valid(_build_spawned) and not _build_spawned.dead and _build_spawned.under_construction:
			return &"pedreiro" if _build_pending_id in [&"stone_wall", &"stone_wall_vertical", &"realm_gate"] else &"construtor"
		return &""
	if state == STATE_REPAIR and _is_live_actor(_repair_target):
		return &"pedreiro"
	if state == STATE_HARVEST:
		if _harvest_returning and _harvest_cargo > 0:
			return &"carregador"
		if _harvest_source_valid_2d(_harvest_target):
			if _harvest_target.has_method("resource_kind_2d"):
				return RealmWorkerArt.worker_role_for_2d(&"", _harvest_target.resource_kind_2d())
			return RealmWorkerArt.worker_role_for_2d(_harvest_target.building_id)
	if state == STATE_IDLE and _harvest_cargo > 0:
		return &"carregador"
	return &""


func _set_worker_pose_2d(role: StringName) -> bool:
	if not is_instance_valid(_sprite):
		return false
	if role == &"":
		_worker_pose_role = &""
		if is_instance_valid(_worker_pose_sprite):
			_worker_pose_sprite.hide()
			_worker_pose_sprite.pause()
		_sprite.show()
		return false
	if _worker_pose_role == role and is_instance_valid(_worker_pose_sprite) and _worker_pose_sprite.visible:
		return true
	var frames: SpriteFrames = RealmWorkerArt.worker_frames_2d(role)
	if frames == null:
		_set_worker_pose_2d(&"")
		return false
	if not is_instance_valid(_worker_pose_sprite):
		_worker_pose_sprite = AnimatedSprite2D.new()
		_worker_pose_sprite.name = "WorkerActivitySprite"
		_worker_pose_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_worker_pose_sprite.material = FactionPalette.material_for(get_faction_id(), team, true)
		_worker_pose_sprite.offset = Vector2(0, 96.0 - RealmWorkerArt.WORKER_ANCHOR_2D.y)
		_worker_pose_sprite.scale = _sprite.scale
		add_child(_worker_pose_sprite)
	_worker_pose_sprite.sprite_frames = frames
	_worker_pose_sprite.flip_h = _sprite.flip_h
	_worker_pose_role = role
	_sprite.hide()
	_sprite.pause()
	_worker_pose_sprite.show()
	if not _animation_suspended:
		_worker_pose_sprite.play(&"work")
	else:
		_worker_pose_sprite.animation = &"work"
		_worker_pose_sprite.frame = 0
		_worker_pose_sprite.pause()
	return true


func _play_authored_action_2d(animation: StringName) -> bool:
	# Non-looping optional poses may play while stationary. Movement,
	# hard disable and knockback still take precedence over cosmetic art.
	if dead or state not in [STATE_IDLE, STATE_ATTACK] or not velocity.is_zero_approx() or _is_hard_disabled() or _knockback_left > 0.0:
		return false
	if not is_instance_valid(_sprite) or not _sprite.get_meta("original_art", false):
		return false
	var frames: SpriteFrames = _sprite.sprite_frames
	if frames == null or not frames.has_animation(animation) or frames.get_frame_count(animation) == 0 or frames.get_animation_loop(animation):
		return false
	_set_worker_pose_2d(&"")
	var duration: float = 0.0
	for index in range(frames.get_frame_count(animation)):
		duration += frames.get_frame_duration(animation, index) / maxf(0.01, frames.get_animation_speed(animation))
	_attack_anim_left = duration
	_requested_animation = animation
	_sprite.animation = animation
	_sprite.set_frame_and_progress(0, 0.0)
	if not _animation_suspended:
		_sprite.play(animation)
	else:
		_sprite.pause()
	return true


func _play_animation(animation: StringName) -> void:
	if _sprite == null:
		return
	# Keep the original animated walk/run. A pose sheet must never be
	# played as a locomotion cycle or replace a combat attack.
	var role: StringName = worker_activity_2d() if animation == &"attack" or (animation == &"idle" and state == STATE_IDLE and _harvest_cargo > 0) else &""
	if animation == &"idle" and (_is_hard_disabled() or _knockback_left > 0.0):
		role = &""
	if _set_worker_pose_2d(role):
		return
	var chosen: StringName = animation
	if animation == &"attack":
		var directional: StringName = directional_attack_2d(_facing_2d)
		if _sprite.sprite_frames.has_animation(directional):
			chosen = directional
	if state == STATE_HARVEST and String(_sprite.get_meta("role", "")) == "pawn":
		if _harvest_returning and _harvest_resource == &"gold" and _harvest_cargo > 0 and animation in [&"idle", &"walk"]:
			chosen = StringName(String(animation) + "_gold")
		elif not _harvest_returning:
			chosen = StringName(String(animation) + "_pickaxe")
	if not _sprite.sprite_frames.has_animation(chosen):
		chosen = animation
	if not _sprite.sprite_frames.has_animation(chosen):
		return
	_requested_animation = chosen
	if not _animation_suspended and (_sprite.animation != chosen or not _sprite.is_playing()):
		_sprite.play(chosen)


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _visual_unit_color() -> Color:
	var raw: Variant = data.get("color", "#ada18b")
	if raw is Color:
		return raw
	if raw is String or raw is StringName:
		return Color.from_string(str(raw), Color("#ada18b"))
	return Color("#ada18b")


func visual_faction_colors_2d() -> Array[Color]:
	var faction: Dictionary = FactionArt.faction(get_faction_id())
	return [Color.from_string(str(faction.get("field", "#667780")), Color("#667780")), Color.from_string(str(faction.get("charge", "#d9c6a3")), Color("#d9c6a3"))]


func _draw_fallback_unit(radius: float, colors: Array[Color]) -> void:
	var uniform: Color = _visual_unit_color().lerp(colors[0], 0.38)
	var trim: Color = colors[1]
	var outline := Color("#26272e")
	var skin := Color("#d2b397")
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * radius)
	# Feet, tunic, arms and head use a compact silhouette, rather than
	# displaying every infantry role as an identical circle.
	draw_rect(Rect2(-0.56,-0.46,0.40,0.47),outline)
	draw_rect(Rect2(0.16,-0.46,0.40,0.47),outline)
	draw_colored_polygon(PackedVector2Array([Vector2(-0.60,-1.40),Vector2(0.60,-1.40),Vector2(0.78,-0.42),Vector2(-0.78,-0.42)]),outline)
	draw_colored_polygon(PackedVector2Array([Vector2(-0.48,-1.34),Vector2(0.48,-1.34),Vector2(0.62,-0.53),Vector2(-0.62,-0.53)]),uniform)
	draw_rect(Rect2(-0.49,-0.78,0.98,0.16),trim)
	draw_circle(Vector2(0,-1.65),0.42,outline)
	draw_circle(Vector2(0,-1.65),0.34,skin)
	if can_build():
		draw_rect(Rect2(-0.38,-1.98,0.76,0.23),uniform)
		draw_line(Vector2(0.65,-0.60),Vector2(0.91,-1.72),Color("#805b39"),0.13)
		draw_rect(Rect2(0.60,-1.79,0.58,0.21),trim)
	elif float(data.get("attack_range",0.0)) >= 4.0:
		draw_colored_polygon(PackedVector2Array([Vector2(-0.48,-1.55),Vector2(0,-2.18),Vector2(0.48,-1.55)]),uniform)
		draw_arc(Vector2(0.63,-1.08),0.62,-PI*0.5,PI*0.5,12,Color("#ead6a4"),0.13)
		draw_line(Vector2(0.63,-1.70),Vector2(0.63,-0.46),trim,0.06)
	else:
		draw_rect(Rect2(-0.41,-1.97,0.82,0.25),trim)
		draw_circle(Vector2(-0.63,-0.99),0.43,outline)
		draw_circle(Vector2(-0.63,-0.99),0.34,colors[0])
		draw_line(Vector2(0.58,-0.71),Vector2(0.93,-1.77),Color("#e6ddcb"),0.16)
	if is_hero():
		draw_rect(Rect2(-0.42,-2.05,0.84,0.17),Color("#ffdb75"))
	draw_set_transform(Vector2.ZERO)


func _visual_status_color() -> Color:
	if _status_effects.is_empty():
		return Color.TRANSPARENT
	return Color("#7fd6f2") if _is_hard_disabled() else (Color("#ee9d54") if has_status_effect(&"burn") else Color("#da6771") if has_status_effect(&"bleed") else Color("#9ed483"))


func _refresh_visual_if_changed() -> bool:
	# CanvasItem transforms and AnimatedSprite2D frames update separately;
	# static local drawing commands need rebuilding only when data changes.
	var current: Array = [hp, max_hp, selected, holding_position, level, _visual_status_color(), _harvest_cargo, _harvest_resource, tool_equipped_2d]
	if current == _last_draw_state:
		return false
	_last_draw_state = current
	queue_redraw()
	return true


func _draw() -> void:
	var radius: float = body_radius_2d() * Coords.PIXELS_PER_UNIT
	var tint: Color = Color("#4e9de3") if team == GameState.human_team else Color("#da6258")
	draw_set_transform(Vector2(2, 3), 0.0, Vector2(1.15, 0.48))
	draw_circle(Vector2.ZERO, radius + 3.0, Color(0.10, 0.10, 0.10, 0.25))
	draw_set_transform(Vector2.ZERO)
	draw_arc(Vector2.ZERO, radius + 2.0, 0.15, PI - 0.15, 18, tint, 2.0)
	if unit_id == &"walking_oak":
		draw_circle(Vector2(0, -radius * 0.85), radius * 0.85, Color("#477647"))
		draw_rect(Rect2(-radius * 0.22, -radius * 1.3, radius * 0.44, radius * 1.3), Color("#805b39"))
		draw_circle(Vector2(-radius * 0.32, -radius * 1.15), radius * 0.6, Color("#668e44"))
	elif _sprite == null:
		_draw_fallback_unit(radius, visual_faction_colors_2d())
	# Small material marker stays visible during the original walk cycle.
	if can_build() and _harvest_cargo > 0 and _harvest_resource in [&"wood", &"stone"]:
		var at := Vector2(radius + 7.0, -radius * 0.5)
		var fill: Color = Color("#9c6c3d") if _harvest_resource == &"wood" else Color("#a6aaa9")
		draw_rect(Rect2(at - Vector2(7, 6), Vector2(14, 12)), Color("#322e29"))
		for i in range(2):
			draw_rect(Rect2(at + Vector2(-5, -4 + i * 5), Vector2(10, 4)), fill)
	# A separate ground ring always communicates allegiance, even when
	# the faction palette is the same for both players.
	if holding_position:
		draw_line(Vector2(-radius * 0.65, radius * 0.7), Vector2(radius * 0.65, radius * 0.7), Color("#e3bf72"), 3.0)
	if selected:
		draw_arc(Vector2.ZERO, radius + 4.0, 0, TAU, 32, Color("#aaff8e"), 2.0)
	if is_hero():
		draw_string(ThemeDB.fallback_font, Vector2(-12, -radius * 4.0 - 6), "Lv%d" % level, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#ffdb75"))
	if not _status_effects.is_empty():
		var status_color: Color = _visual_status_color()
		draw_circle(Vector2(0, -radius * 3.0 - 12), 4.0, status_color)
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
	if _is_mechanical_2d():
		refresh_effective_max_hp()
		return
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
	var at: Vector2 = world_position_2d()
	for actor in _nearby_units_2d(radius):
		if is_instance_valid(actor) and actor is Node2D and actor.has_method("is_native_rts_unit") and not actor.dead and actor.team == team and actor.unit_id == unit_id:
			if at.distance_to(actor.world_position_2d()) <= radius:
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

func _tick_status_effects(delta: float) -> void:
	if _status_effects.is_empty():
		return
	var still_active: Array = []
	for effect in _status_effects:
		var kind: StringName = effect.get("kind", &"")
		var time_left: float = float(effect.get("time_left", 0.0))
		var tick_delta: float = min(delta, max(0.0, time_left))
		if kind == &"bleed" or kind == &"burn":
			var accum: float = float(effect.get("accum", 0.0)) + float(effect.get("value", 0.0)) * tick_delta
			var whole: int = int(floor(accum))
			if whole > 0:
				accum -= float(whole)
				# The attacker may have died since applying the DoT — a freed
				# instance fails ANY typed assignment (even a typed local), so
				# this guard must stay untyped until validity is proven.
				var dot_source: Variant = effect.get("source", null)
				if not is_instance_valid(dot_source):
					dot_source = null
					effect["source"] = null
				_apply_status_damage(whole, dot_source)
			effect["accum"] = accum
			if state == STATE_DEAD:
				# Lethal DoT: commit the survivors processed so far so no
				# stale entries outlive the death frame.
				_status_effects = still_active
				return
		elif kind == &"regen":
			var accum: float = float(effect.get("accum", 0.0)) + float(effect.get("value", 0.0)) * tick_delta
			var whole: int = int(floor(accum))
			if whole > 0:
				accum -= float(whole)
				heal(whole)
			effect["accum"] = accum
		time_left -= delta
		effect["time_left"] = time_left
		if time_left > 0.0001:
			still_active.append(effect)
	_status_effects = still_active


func _tick_buffs(delta: float) -> void:
	if _buffs.is_empty():
		return
	var still_active: Array = []
	for buff in _buffs:
		buff.time_left -= delta
		if buff.time_left > 0.0:
			still_active.append(buff)
	_buffs = still_active


func add_buff(kind: String, value: float, duration: float) -> void:
	_buffs.append({"kind": kind, "value": value, "time_left": duration})


func add_status_effect(kind: StringName, value: float, duration: float, source: Object = null) -> void:
	if state == STATE_DEAD or duration <= 0.0:
		return
	# Jarl-specific immunity is deferred until its duration semantics are ported.
	for effect in _status_effects:
		if effect.get("kind", &"") != kind:
			continue
		if effect.get("source", null) != source:
			continue
		if kind == &"move_speed_mult":
			var current_mult: float = float(effect.get("value", 1.0))
			if current_mult < 1.0 or value < 1.0:
				effect["value"] = min(current_mult, value)
			else:
				effect["value"] = max(current_mult, value)
		else:
			effect["value"] = max(float(effect.get("value", 0.0)), value)
		effect["time_left"] = max(float(effect.get("time_left", 0.0)), duration)
		return
	_status_effects.append({
		"kind": kind,
		"value": value,
		"time_left": duration,
		"source": source,
		"accum": 0.0,
	})


func has_status_effect(kind: StringName) -> bool:
	for effect in _status_effects:
		if effect.get("kind", &"") == kind and float(effect.get("time_left", 0.0)) > 0.0:
			return true
	return false


func _is_hard_disabled() -> bool:
	return has_status_effect(&"freeze") or has_status_effect(&"stun")


func _has_skullpaint_frenzy() -> bool:
	if unit_id != &"skullpaint":
		return false
	if hp > 0 and hp <= int(floor(float(max_hp) * 0.5)):
		_activate_skullpaint_frenzy()
	return _skullpaint_frenzy_active


func _activate_skullpaint_frenzy() -> void:
	if unit_id != &"skullpaint":
		return
	_skullpaint_frenzy_active = true
	_skullpaint_frenzy_time_left = max(_skullpaint_frenzy_time_left, skullpaint_frenzy_duration())


func _tick_skullpaint_frenzy(delta: float) -> void:
	if unit_id != &"skullpaint" or not _skullpaint_frenzy_active:
		return
	if hp > 0 and hp <= int(floor(float(max_hp) * 0.5)):
		_skullpaint_frenzy_time_left = max(_skullpaint_frenzy_time_left, skullpaint_frenzy_duration())
		return
	_skullpaint_frenzy_time_left = max(0.0, _skullpaint_frenzy_time_left - delta)
	if _skullpaint_frenzy_time_left <= 0.0:
		_skullpaint_frenzy_active = false


func skullpaint_frenzy_duration() -> float:
	if unit_id != &"skullpaint":
		return 0.0
	return SKULLPAINT_FRENZY_BASE_DURATION * _tech_effect_mult(&"frenzy_duration_mult")


func _effective_attack_cooldown() -> float:
	var cooldown: float = float(data.get("attack_cooldown", 1.0))
	var attack_speed_mult: float = 1.0
	if _has_skullpaint_frenzy():
		attack_speed_mult *= SKULLPAINT_FRENZY_ATTACK_SPEED_MULT
	for buff in _buffs:
		if buff.kind == "attack_speed_mult":
			attack_speed_mult *= float(buff.value)
	for effect in _status_effects:
		if effect.get("kind", &"") == &"attack_speed_mult":
			attack_speed_mult *= max(0.01, float(effect.get("value", 1.0)))
	return cooldown / max(0.01, attack_speed_mult)


func _can_fire_while_attack_moving() -> bool:
	return unit_id == &"horse_archer" or unit_id == &"falcon_rider" or has_status_effect(&"fire_while_moving")


func _moving_accuracy_damage_multiplier() -> float:
	if state != STATE_ATTACK_MOVE or not _can_fire_while_attack_moving():
		return 1.0
	return _tech_effect_mult(&"moving_accuracy_mult")


func _pack_damage_multiplier() -> float:
	if get_faction_id() != &"houndar":
		return 1.0
	var radius: float = ALPHA_PACK_BONUS_RADIUS if unit_id == &"alpha_pack_rider" else PACK_BONUS_RADIUS
	radius += _tech_effect_add(&"pack_bonus_radius_add")
	var max_stacks: int = ALPHA_PACK_BONUS_MAX_STACKS if unit_id == &"alpha_pack_rider" else PACK_BONUS_MAX_STACKS
	var per_ally: float = PACK_BONUS_PER_ALLY * _tech_effect_mult(&"pack_bonus_per_ally_mult")
	var max_bonus: float = ALPHA_PACK_BONUS_MAX_MULT if unit_id == &"alpha_pack_rider" else float(max_stacks) * per_ally
	max_bonus += _tech_effect_add(&"pack_bonus_max_bonus_add")
	if has_status_effect(&"max_pack_bonus"):
		return 1.0 + max_bonus
	var stacks: int = 0
	var at: Vector2 = world_position_2d()
	for n in _nearby_units_2d(radius):
		if n == self or not is_instance_valid(n) or not n is Node2D or not n.has_method("is_native_rts_unit"):
			continue
		var u: Node2D = n
		if u.dead or u.team != team or u.get_faction_id() != &"houndar":
			continue
		if u.world_position_2d().distance_to(at) <= radius:
			stacks += 1
			if stacks >= max_stacks:
				break
	return 1.0 + min(float(stacks) * per_ally, max_bonus)


func _pack_max_damage_multiplier() -> float:
	if get_faction_id() != &"houndar":
		return 1.0
	var max_stacks: int = ALPHA_PACK_BONUS_MAX_STACKS if unit_id == &"alpha_pack_rider" else PACK_BONUS_MAX_STACKS
	var per_ally: float = PACK_BONUS_PER_ALLY * _tech_effect_mult(&"pack_bonus_per_ally_mult")
	var max_bonus: float = ALPHA_PACK_BONUS_MAX_MULT if unit_id == &"alpha_pack_rider" else float(max_stacks) * per_ally
	max_bonus += _tech_effect_add(&"pack_bonus_max_bonus_add")
	return 1.0 + max_bonus


func is_at_max_pack_bonus() -> bool:
	if get_faction_id() != &"houndar":
		return false
	var current_mult: float = _pack_damage_multiplier()
	var max_mult: float = _pack_max_damage_multiplier()
	return current_mult >= max_mult or is_equal_approx(current_mult, max_mult)


func _ignores_splash_damage(n: Node) -> bool:
	return n != null and is_instance_valid(n) and n.has_method("has_status_effect") and n.has_status_effect(&"ignore_splash")


func _apply_status_to_target(hit_target: Node, kind: StringName, value: float, duration: float) -> void:
	if hit_target == null or not is_instance_valid(hit_target):
		return
	if _is_native_dead(hit_target):
		return
	if hit_target.has_method("add_status_effect"):
		hit_target.add_status_effect(kind, value, duration, self)


func _apply_roster_on_hit(hit_target: Node, dealt_damage: int, target_killed: bool, hit_pos: Vector2) -> void:
	match unit_id:
		&"thornblade":
			_apply_status_to_target(hit_target, &"bleed", THORNBLADE_BLEED_DPS * _tech_effect_mult(&"bleed_dps_mult"), BLEED_DURATION)
		&"tooth_and_claw":
			_apply_status_to_target(hit_target, &"bleed", HOUNDAR_BLEED_DPS * _tech_effect_mult(&"bleed_dps_mult"), BLEED_DURATION)
		&"pit_reaver":
			_apply_limited_area_damage(hit_pos, PIT_REAVER_CLEAVE_RADIUS, dealt_damage, hit_target, PIT_REAVER_CLEAVE_EXTRA_TARGETS)
		&"axe_caster":
			_apply_area_damage(hit_pos, AXE_CASTER_SPLASH_RADIUS * _tech_effect_mult(&"splash_radius_mult"), dealt_damage, hit_target)
		&"pyre_lobber":
			var hit_nodes: Array = _apply_area_damage(hit_pos, PYRE_LOBBER_AOE_RADIUS * _tech_effect_mult(&"splash_radius_mult"), dealt_damage, hit_target)
			_apply_status_to_target(hit_target, &"burn", PYRE_LOBBER_BURN_DPS, PYRE_LOBBER_BURN_DURATION)
			for n in hit_nodes:
				_apply_status_to_target(n, &"burn", PYRE_LOBBER_BURN_DPS, PYRE_LOBBER_BURN_DURATION)
		&"steam_walker":
			if target_killed:
				var splash_damage: int = max(1, int(round(float(dealt_damage) * STEAM_WALKER_KILL_SPLASH_FALLOFF)))
				_apply_area_damage(hit_pos, STEAM_WALKER_KILL_SPLASH_RADIUS * _tech_effect_mult(&"splash_radius_mult"), splash_damage, hit_target)
		&"wolfback":
			_apply_status_to_target(hit_target, &"freeze", 1.0, WOLFBACK_FREEZE_DURATION * _tech_effect_mult(&"freeze_duration_mult"))


func _area_buildings_2d(owner: int, center: Vector2, radius: float) -> Array:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var indexed: bool = is_instance_valid(world) and radius >= 0.0 and radius <= 48.0
	var candidates: Array = world.nearby_buildings_2d(center, radius, owner) if indexed else get_tree().get_nodes_in_group("buildings_team_%d" % owner)
	var found: Array = []
	for actor in candidates:
		# Splash uses center distance, not the footprint edge used by
		# ordinary weapon reach. Keep the original splash geometry.
		if _is_live_actor(actor) and actor.world_position_2d().distance_to(center) <= radius:
			found.append(actor)
	if indexed and found.size() > 1:
		found.sort_custom(func(a: Node, b: Node) -> bool:
			return world.building_index.order_of(a) < world.building_index.order_of(b)
		)
	return found


func _apply_area_damage(center: Vector2, radius: float, amount: int, primary_target: Node = null) -> Array:
	var hit_nodes: Array = []
	var enemy_team: int = GameState.enemy_team_of(team)
	if enemy_team == GameState.TEAM_NEUTRAL:
		return hit_nodes
	for n in _units_in_radius(enemy_team, center, radius):
		if n == primary_target or not is_instance_valid(n) or not (n is Node2D):
			continue
		if _is_native_dead(n):
			continue
		var unit_node: Node2D = n
		if unit_node.world_position_2d().distance_to(center) <= radius and n.has_method("apply_damage") and not _ignores_splash_damage(n):
			n.apply_damage(amount, self)
			hit_nodes.append(n)
	for b in _area_buildings_2d(enemy_team, center, radius):
		if b == primary_target or not is_instance_valid(b) or not (b is Node2D):
			continue
		if _is_native_dead(b):
			continue
		var building_node: Node2D = b
		if building_node.world_position_2d().distance_to(center) <= radius and b.has_method("apply_damage"):
			b.apply_damage(amount, self)
			hit_nodes.append(b)
	return hit_nodes


func _apply_limited_area_damage(center: Vector2, radius: float, amount: int, primary_target: Node, limit: int) -> Array:
	var hit_nodes: Array = []
	if limit <= 0:
		return hit_nodes
	var enemy_team: int = GameState.enemy_team_of(team)
	if enemy_team == GameState.TEAM_NEUTRAL:
		return hit_nodes
	var candidates: Array = []
	for n in _units_in_radius(enemy_team, center, radius):
		if n == primary_target or not is_instance_valid(n) or not (n is Node2D):
			continue
		if _is_native_dead(n):
			continue
		var unit_node: Node2D = n
		var dist: float = unit_node.world_position_2d().distance_to(center)
		if dist <= radius and n.has_method("apply_damage") and not _ignores_splash_damage(n):
			candidates.append({"node": n, "dist": dist})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("dist", 0.0)) < float(b.get("dist", 0.0))
	)
	for entry in candidates:
		if hit_nodes.size() >= limit:
			break
		var node: Node = entry.get("node", null) as Node
		if is_instance_valid(node) and node.has_method("apply_damage"):
			node.apply_damage(amount, self)
			hit_nodes.append(node)
	return hit_nodes


func _signature_damage_multiplier(hit_target: Node, target_faction: StringName) -> float:
	if unit_id != &"sunward_templar":
		return 1.0
	if FactionDB.normalize_faction_id(target_faction) == &"ashen":
		return SUNWARD_TEMPLAR_ASHEN_MULT
	if hit_target is Node2D and hit_target.has_method("is_native_rts_unit"):
		var target_unit: Node2D = hit_target
		var tags: Array = target_unit.data.get("tags", []) as Array
		if tags.has(&"undead"):
			return SUNWARD_TEMPLAR_ASHEN_MULT
	return 1.0


func _is_native_dead(actor: Variant) -> bool:
	return not _is_live_actor(actor)


func _apply_status_damage(amount: int, source: Object = null) -> void:
	if dead or amount <= 0:
		return
	var old_hp: int = hp
	hp = maxi(0, hp - amount)
	var feedback_world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if is_instance_valid(feedback_world):
		feedback_world.spawn_combat_value_2d(self, old_hp - hp, false)
	if unit_id == &"skullpaint" and hp > 0 and hp <= int(floor(float(max_hp) * 0.5)):
		_activate_skullpaint_frenzy()
	queue_redraw()
	if hp <= 0:
		_die(source)


func _spawn_signature_death_units() -> void:
	if unit_id != &"bone_reaver" or not GameState.match_active:
		return
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null:
		return
	var count: int = BONE_REAVER_SPLIT_COUNT + roundi(_tech_effect_add(&"extra_death_spawn_count"))
	for i in range(count):
		var angle: float = TAU * float(i) / float(maxi(1, count))
		var at: Vector2 = world_position_2d() + Vector2(cos(angle), sin(angle)) * 1.2
		var husk: Node2D = world.spawn_unit_2d(&"husk_bearer", team, at)
		if is_instance_valid(husk):
			husk.set_meta("husk_rebirthed", true)


func _schedule_husk_rebirth() -> void:
	if unit_id != &"husk_bearer" or has_meta("husk_rebirthed"):
		return
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world != null:
		world.schedule_husk_rebirth_2d(team, world_position_2d(), HUSK_REBIRTH_DELAY, HUSK_REBIRTH_HP_RATIO)

func gain_xp(amount: int) -> void:
	if not is_hero() or amount <= 0:
		return
	if level >= FactionDB.HERO_MAX_LEVEL:
		return
	xp += amount
	hero_xp_changed.emit(self)
	# Level up while threshold is met (handles double-thresholds).
	while level < FactionDB.HERO_MAX_LEVEL:
		var needed: int = FactionDB.hero_xp_to_next(level)
		if needed < 0 or xp < needed:
			break
		_level_up()


func _level_up() -> void:
	level += 1
	# +damage is applied at attack time via data.damage*level scalar; persist by
	# updating data.damage directly so existing dmg pipeline picks it up.
	# data is a per-instance snapshot via FactionDB.unit() returning a dict ref.
	# To avoid mutating the shared dict, rebuild a local copy on first level-up.
	if not data.has("__local_copy"):
		data = data.duplicate(true)
		data["__local_copy"] = true
	data.damage = int(round(float(data.damage) * (1.0 + FactionDB.HERO_DAMAGE_PER_LEVEL)))
	# +HP: bump max_hp and heal the delta.
	var new_max := int(round(float(max_hp) * (1.0 + FactionDB.HERO_HP_PER_LEVEL)))
	var delta := new_max - max_hp
	max_hp = new_max
	hp = min(max_hp, hp + delta)
	_refresh_related_passives()
	queue_redraw()
	hero_leveled.emit(self, level)
	GameState.notify_hero_leveled(team, unit_id, level)
	hero_xp_changed.emit(self)


func get_level() -> int:
	return level


func get_xp() -> int:
	return xp


func get_xp_to_next() -> int:
	return FactionDB.hero_xp_to_next(level)


func _xp_gain_multiplier() -> float:
	return max(0.0, _tech_effect_mult(&"xp_gain_mult"))


func _tick_power_cooldowns(delta: float) -> void:
	if _power_cooldowns.is_empty():
		return
	var keys := _power_cooldowns.keys()
	for k in keys:
		var v: float = float(_power_cooldowns[k])
		v = max(0.0, v - delta)
		if v <= 0.0:
			_power_cooldowns.erase(k)
		else:
			_power_cooldowns[k] = v


func get_power_cooldown(power_id: StringName) -> float:
	return float(_power_cooldowns.get(power_id, 0.0))


func _power_cooldown(pdata: Dictionary) -> float:
	if level >= 3 and pdata.has("level3_cooldown"):
		return float(pdata.get("level3_cooldown", pdata.get("cooldown", 0.0)))
	if level >= 2 and pdata.has("level2_cooldown"):
		return float(pdata.get("level2_cooldown", pdata.get("cooldown", 0.0)))
	return float(pdata.get("cooldown", 0.0))


func _power_magnitude(pdata: Dictionary) -> int:
	if level >= 3 and pdata.has("level3_magnitude"):
		return int(pdata.get("level3_magnitude", pdata.get("magnitude", 0)))
	if level >= 2 and pdata.has("level2_magnitude"):
		return int(pdata.get("level2_magnitude", pdata.get("magnitude", 0)))
	return int(pdata.get("magnitude", 0))


func _power_radius(pdata: Dictionary) -> float:
	if level >= 3 and pdata.has("level3_radius"):
		return float(pdata.get("level3_radius", pdata.get("radius", 0.0)))
	if level >= 2 and pdata.has("level2_radius"):
		return float(pdata.get("level2_radius", pdata.get("radius", 0.0)))
	return float(pdata.get("radius", 0.0))


func _apply_life_drain_on_hit(damage_dealt: int) -> void:
	if unit_id != &"zeb_caretaker" or damage_dealt <= 0:
		return
	var ratio: float = ZEB_LIFE_DRAIN_BASE_RATIO
	if level >= 3:
		ratio = 1.0
	elif level >= 2:
		ratio = 0.75
	heal(max(1, int(round(float(damage_dealt) * ratio))))


func _is_positive_status(kind: StringName, value: float) -> bool:
	if kind == &"fire_while_moving" or kind == &"max_pack_bonus" or kind == &"counter_immunity" or kind == &"reaping_surge":
		return true
	if kind == &"ignore_splash" or kind == &"attack_pierce_ratio":
		return true
	if kind == &"regen":
		return true
	if kind == &"damage_mult":
		return value > 1.0
	if kind == &"move_speed_mult" or kind == &"attack_speed_mult":
		return value > 1.0
	if kind == &"damage_taken_mult":
		return value < 1.0
	if kind == &"hero_damage_taken_mult":
		return value < 1.0
	return false


func dispel_positive_effects() -> void:
	_buffs.clear()
	for i in range(_status_effects.size() - 1, -1, -1):
		var effect: Dictionary = _status_effects[i] as Dictionary
		var kind: StringName = effect.get("kind", &"")
		var value: float = float(effect.get("value", 0.0))
		if _is_positive_status(kind, value):
			_status_effects.remove_at(i)


func _apply_buff_damage_speed(at: Vector2, radius: float, pdata: Dictionary, duration: float) -> void:
	var damage_mult: float = float(pdata.get("damage_mult", 1.20))
	var speed_mult: float = float(pdata.get("speed_mult", 1.20))
	if level >= 3:
		damage_mult = float(pdata.get("level3_damage_mult", damage_mult))
		speed_mult = float(pdata.get("level3_speed_mult", speed_mult))
	elif level >= 2:
		damage_mult = float(pdata.get("level2_damage_mult", damage_mult))
		speed_mult = float(pdata.get("level2_speed_mult", speed_mult))
	_apply_buff_aura(at, radius, "damage_mult", damage_mult, duration)
	_apply_ally_status_at(at, radius, &"move_speed_mult", speed_mult, duration)


func _apply_heal_buff_damage(at: Vector2, radius: float, amount: int, pdata: Dictionary) -> void:
	var heal_amount: int = amount
	var damage_mult: float = float(pdata.get("damage_mult", 1.10))
	if level >= 3:
		heal_amount = int(pdata.get("level3_heal", max(amount, 100)))
		damage_mult = float(pdata.get("level3_damage_mult", max(damage_mult, 1.20)))
	elif level >= 2:
		heal_amount = int(pdata.get("level2_heal", max(amount, 80)))
		damage_mult = float(pdata.get("level2_damage_mult", max(damage_mult, 1.15)))
	_apply_heal_aura(at, radius, heal_amount)
	_apply_buff_aura(at, radius, "damage_mult", damage_mult, 8.0)


func _apply_life_drain_power(at: Vector2, radius: float, amount: int) -> void:
	var victim: Node = _nearest_enemy_at(at, radius)
	if victim == null:
		return
	var dealt: int = _apply_direct_damage(victim, amount)
	if dealt <= 0:
		return
	var ratio: float = ZEB_LIFE_DRAIN_BASE_RATIO
	if level >= 3:
		ratio = 1.0
	elif level >= 2:
		ratio = 0.75
	heal(max(1, int(round(float(dealt) * ratio))))


func _apply_mark_damage_taken(at: Vector2, radius: float, value: float, duration: float) -> void:
	var victim: Node = _nearest_enemy_at(at, radius)
	if victim == null or not victim.has_method("add_status_effect"):
		return
	victim.add_status_effect(&"damage_taken_mult", value, duration, self)
	if level >= 3:
		victim.add_status_effect(&"move_speed_mult", 0.70, duration, self)


func _apply_brass_verdict(at: Vector2, radius: float, duration: float) -> void:
	_apply_ally_status_at(at, radius, &"counter_immunity", 1.0, duration)


func _apply_first_pack(at: Vector2, radius: float, duration: float) -> void:
	_apply_ally_status_at(at, radius, &"max_pack_bonus", 1.0, duration)


func _apply_ash_voice(at: Vector2, radius: float, duration: float, dispel: bool) -> void:
	_apply_enemy_status_at(at, radius, &"move_speed_mult", 0.80, duration)
	_apply_enemy_status_at(at, radius, &"attack_speed_mult", 0.70, duration)
	if dispel:
		_dispel_enemy_buffs_at(at, radius)


func _apply_rally_train(pdata: Dictionary) -> void:
	var duration: float = float(pdata.get("magnitude", 20))
	var mult: float = float(pdata.get("train_speed_mult", 1.25))
	if level >= 3:
		duration = float(pdata.get("level3_duration", duration))
		mult = float(pdata.get("level3_train_speed_mult", mult))
	for b in get_tree().get_nodes_in_group("buildings_team_%d" % team):
		if not is_instance_valid(b):
			continue
		if "dead" in b and b.dead:
			continue
		if b.has_method("add_train_speed_buff"):
			b.add_train_speed_buff(mult, duration)


func _award_kill_xp(victim: Node2D) -> void:
	var xp_value: int = maxi(10, int(victim.get_cost() * 0.2))
	xp_value = maxi(1, roundi(float(xp_value) * _xp_gain_multiplier()))
	if get_faction_id() == &"mirgath":
		GameState.add_gold(team, THRONG_WAGES_KILL_GOLD)
	if is_hero():
		gain_xp(xp_value)
		return
	var best: Node2D
	var radius: float = 30.0
	for actor in _units_in_radius(team, victim.world_position_2d(), radius):
		if not _is_live_actor(actor) or not actor.has_method("is_hero") or not actor.is_hero():
			continue
		var dist: float = actor.world_position_2d().distance_to(victim.world_position_2d())
		if dist < radius:
			radius = dist
			best = actor
	if best != null:
		best.gain_xp(int(xp_value * 0.5))


func can_use_power(power_id: StringName) -> bool:
	if not is_hero() or dead or not GameState.match_active or _is_hard_disabled() or has_status_effect(&"ability_disable"):
		return false
	if not NativePowers.supported(power_id):
		return false
	var spec: Dictionary = FactionDB.power(power_id)
	if level < int(spec.get("level_required", 1)) or not FactionDB.powers_for_hero(unit_id).has(power_id):
		return false
	if GameState.native_hero_power_once_used(team, unit_id, power_id):
		return false
	return get_power_cooldown(power_id) <= 0.0


func use_power_2d(power_id: StringName, at: Vector2) -> bool:
	if not can_use_power(power_id):
		return false
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world == null or not world.contains_world_point_2d(at):
		return false
	var spec: Dictionary = FactionDB.power(power_id)
	var radius: float = _power_radius(spec)
	var magnitude: int = _power_magnitude(spec)
	match String(spec.kind):
		"heal": _apply_heal_aura(at, radius, magnitude)
		"damage":
			_apply_damage_aoe(at, radius, magnitude, spec)
		"buff_damage": _apply_buff_aura(at, radius, "damage_mult", 1.5, 8.0)
		"strike_line": _apply_strike_line_2d(at, radius, magnitude, spec)
		"hammerfall": _apply_hammerfall_2d(at, radius, magnitude)
		"ice_aura": _tick_vrenn_ice_aura()
		"repair_burst":
			if not _apply_repair_burst_2d(at, radius):
				return false
		"calibrate":
			if not _apply_calibrate_2d(at, radius, float(magnitude), spec):
				return false
		"feral_leap":
			if not _apply_feral_leap_2d(at, radius):
				return false
		"damage_root":
			_apply_damage_aoe(at, radius, magnitude)
			_apply_enemy_status_at(at, radius, &"root", 1.0, 4.0)
			if level >= 3:
				world.spawn_temporary_blocker_2d(at, maxf(1.0, radius * 0.45), float(spec.get("level3_blocker_duration", 8.0)))
		"greenheart_call":
			if world.summon_walking_oaks_2d(team, world_position_2d(), float(magnitude)) <= 0:
				return false
		"root", "fear": _apply_enemy_status_at(at, radius, &"root", 1.0, float(magnitude))
		"life_drain": _apply_life_drain_power(at, radius, magnitude)
		"overdrive": _apply_buff_aura(at, radius, "attack_speed_mult", OVERDRIVE_ATTACK_SPEED_MULT, float(magnitude))
		"move_speed_aura":
			_apply_ally_status_at(at, radius, &"move_speed_mult", float(spec.get("move_speed_mult", HOWL_MOVE_SPEED_MULT)), float(magnitude))
			if power_id == &"green_wyldwood" and level >= 3:
				_apply_heal_aura(at, radius, int(spec.get("level3_heal", 100)))
		"self_speed": add_status_effect(&"move_speed_mult", 2.0, float(magnitude), self)
		"buff_damage_speed": _apply_buff_damage_speed(at, radius, spec, float(magnitude))
		"heal_buff_damage": _apply_heal_buff_damage(at, radius, magnitude, spec)
		"civic_light": _apply_civic_light(at, radius, magnitude)
		"ash_voice": _apply_ash_voice(at, radius, float(magnitude), bool(spec.get("level2_dispel", false)) and level >= 2)
		"global_fire_move":
			_apply_ally_status_at(at, radius, &"fire_while_moving", 1.0, float(magnitude))
			if level >= 3:
				_apply_ally_status_at(at, radius, &"move_speed_mult", float(spec.get("level3_move_speed_mult", 1.30)), float(magnitude))
		"mark_damage_taken": _apply_mark_damage_taken(at, radius, 1.2, float(magnitude))
		"rally_train": _apply_rally_train(spec)
		"brass_verdict": _apply_brass_verdict(at, radius, float(magnitude))
		"first_pack": _apply_first_pack(at, radius, float(magnitude))
		"summon_units":
			if world.summon_power_units_2d(team, at, radius, spec) <= 0:
				return false
		"reanimate":
			# A successful raise consumes a corpse exactly once.
			if world.reanimate_corpses_2d(team, at, radius, magnitude, 30.0) <= 0:
				return false
		"reveal":
			if not world.reveal_area_2d(team, at, radius, float(magnitude)):
				return false
		"sandstorm":
			if not world.reveal_area_2d(team, at, radius, float(magnitude)):
				return false
			var slow_mult: float = 0.60 if level >= 3 else (0.65 if level >= 2 else 0.70)
			_apply_enemy_status_at(at, radius, &"move_speed_mult", slow_mult, maxf(8.0, float(magnitude)))
		"mirage":
			if world.spawn_temporary_unit_2d(&"curved_blade", team, at, 10.0, maxi(100, magnitude)) == null:
				return false
		_: return false
	_power_cooldowns[power_id] = _power_cooldown(spec)
	if String(spec.kind) in ["heal", "heal_buff_damage"]:
		_play_authored_action_2d(&"heal")
	if bool(spec.get("once", false)) or (level >= 3 and bool(spec.get("level3_once", false))):
		GameState.mark_native_hero_power_once(team, unit_id, power_id)
	world.spawn_power_fx_2d(at, radius, spec.get("color", Color.WHITE), String(spec.kind))
	hero_power_used.emit(self, power_id)
	return true


func _units_in_radius(owner: int, at: Vector2, radius: float) -> Array:
	var found: Array = []
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	# Global effects already need to visit the army. Avoid iterating
	# enormous empty spatial ranges for powers with a 999-unit radius.
	var indexed: bool = is_instance_valid(world) and radius <= 48.0
	var candidates: Array = world.nearby_units_2d(at, radius) if indexed else get_tree().get_nodes_in_group("team_%d" % owner)
	for actor in candidates:
		if _is_live_actor(actor) and actor.has_method("is_native_rts_unit") and actor.team == owner and actor.world_position_2d().distance_to(at) <= radius:
			found.append(actor)
	if indexed and found.size() > 1:
		# Preserve original effect order, including chained damage/death
		# effects and replay behavior, not the spatial bucket order.
		found.sort_custom(func(a: Node, b: Node) -> bool:
			return world.unit_index.order_of(a) < world.unit_index.order_of(b)
		)
	return found


func _nearest_enemy_at(at: Vector2, radius: float) -> Node:
	var enemy: int = GameState.enemy_team_of(team)
	if enemy == GameState.TEAM_NEUTRAL:
		return null
	var best: Node
	var distance: float = radius + 0.0001
	# Retain the original epsilon, strict comparison and unit-first
	# tie order even when candidates come from spatial buckets.
	for candidates in [_units_in_radius(enemy, at, distance), _area_buildings_2d(enemy, at, distance)]:
		for actor in candidates:
			if not _is_live_actor(actor) or not _can_see_target(actor):
				continue
			var d: float = actor.world_position_2d().distance_to(at)
			if d < distance:
				distance = d
				best = actor
	return best


func _apply_direct_damage(victim: Node, amount: int, pierce_ratio: float = 0.0) -> int:
	if not _is_live_actor(victim) or amount <= 0:
		return 0
	var before: int = int(victim.hp)
	if pierce_ratio > 0.0 and victim.has_method("apply_piercing_damage"):
		victim.apply_piercing_damage(amount, pierce_ratio, self)
	else:
		victim.apply_damage(amount, self)
	return maxi(0, before - int(victim.hp))



func _apply_heal_aura(at: Vector2, radius: float, amount: int) -> void:
	for actor in _units_in_radius(team, at, radius):
		actor.heal(amount)


func _apply_damage_aoe(at: Vector2, radius: float, amount: int, spec: Dictionary = {}) -> void:
	var hit: Array = _apply_area_damage(at, radius, amount)
	var status: StringName = StringName(spec.get("level3_mechanical_status", ""))
	var duration: float = float(spec.get("level3_mechanical_status_duration", 0.0))
	if level >= 3 and status != &"" and duration > 0.0:
		for actor in hit:
			if _is_live_actor(actor) and actor.has_method("is_native_rts_unit") and actor.unit_id in [&"steam_walker", &"brassguard"]:
				actor.add_status_effect(status, float(spec.get("level3_mechanical_status_value", 1.0)), duration, self)


func _apply_buff_aura(at: Vector2, radius: float, kind: String, value: float, duration: float) -> void:
	for actor in _units_in_radius(team, at, radius):
		actor.add_buff(kind, value, duration)


func _apply_enemy_status_at(at: Vector2, radius: float, kind: StringName, value: float, duration: float) -> void:
	var enemy: int = GameState.enemy_team_of(team)
	if enemy != GameState.TEAM_NEUTRAL:
		for actor in _units_in_radius(enemy, at, radius):
			actor.add_status_effect(kind, value, duration, self)


func _apply_ally_status_at(at: Vector2, radius: float, kind: StringName, value: float, duration: float) -> void:
	for actor in _units_in_radius(team, at, radius):
		actor.add_status_effect(kind, value, duration, self)


func _dispel_enemy_buffs_at(at: Vector2, radius: float) -> void:
	var enemy: int = GameState.enemy_team_of(team)
	if enemy != GameState.TEAM_NEUTRAL:
		for actor in _units_in_radius(enemy, at, radius):
			actor.dispel_positive_effects()


func _apply_civic_light(at: Vector2, radius: float, amount: int) -> void:
	var enemy: int = GameState.enemy_team_of(team)
	if enemy != GameState.TEAM_NEUTRAL:
		for actor in _units_in_radius(enemy, at, radius):
			actor.dispel_positive_effects()
			if actor.get_faction_id() == &"ashen":
				_apply_direct_damage(actor, maxi(1, amount))
	if level >= 3:
		_apply_heal_aura(at, radius, 80)


func _tick_temporary_lifetime(delta: float) -> bool:
	if dead:
		return true
	if temporary_time_left < 0.0:
		return false
	temporary_time_left = maxf(0.0, temporary_time_left - delta)
	if temporary_time_left > 0.0:
		return false
	expire_temporary_2d()
	return true


func expire_temporary_2d() -> void:
	if dead or not has_meta("temporary_summon"):
		return
	# Expiry is not a kill: no corpse, death triggers, statistics or XP.
	_cancel_orders()
	state = STATE_DEAD
	_refresh_related_passives()
	collision_layer = 0
	collision_mask = 0
	hide()
	var player = GameState.get_player(team)
	if player != null:
		player.remove_unit(self)
	Selection.prune_invalid()
	queue_free()

const FOREST_WALK_TREE_RADIUS := 6.0
const FOREST_WALK_TREE_COUNT := 3
const FOREST_WALK_VISION_BONUS := 1.0
const THORNWOVEN_CAMOUFLAGE_UNIT := &"thornwoven_hunter"
const FALCON_RIDER_VISION_BONUS := 12.0

func get_effective_vision_range(base_range: float) -> float:
	var hero_vision: float = _hero_passive_vision_range()
	if hero_vision > 0.0:
		base_range = max(base_range, hero_vision)
	if unit_id == &"falcon_rider":
		base_range += FALCON_RIDER_VISION_BONUS
	if get_faction_id() == &"verdant" and _has_forest_walk_tree_cluster():
		return base_range + FOREST_WALK_VISION_BONUS
	return base_range


func _hero_passive_vision_range() -> float:
	match unit_id:
		&"lance_orin":
			return 30.0
		&"pen_brightleaf":
			return 40.0 if level >= 2 else 30.0
		&"mira_lampbearer":
			return 30.0 if level >= 2 else 25.0
		&"sela_courier":
			return 35.0
		&"pip_apprentice":
			return 30.0 if level >= 2 else 25.0
		&"roon_pup":
			return 25.0
	return 0.0


func is_camouflaged_from_team(viewer_team: int) -> bool:
	if unit_id != THORNWOVEN_CAMOUFLAGE_UNIT:
		return false
	if viewer_team == team:
		return false
	if state != STATE_IDLE:
		return false
	var radius: float = FOREST_WALK_TREE_RADIUS + _tech_effect_add(&"camouflage_radius_add")
	return _has_tree_cluster(radius)


func _has_forest_walk_tree_cluster() -> bool:
	return _has_tree_cluster(FOREST_WALK_TREE_RADIUS)


func _has_tree_cluster(radius: float) -> bool:
	var count: int = 0
	for tree in get_tree().get_nodes_in_group("trees"):
		if is_instance_valid(tree) and tree is Node2D and Coords.to_world(tree.global_position).distance_to(world_position_2d()) <= radius:
			count += 1
			if count >= FOREST_WALK_TREE_COUNT:
				return true
	return false


func set_fog_visible(value: bool) -> void:
	_in_fog = not value
	visible = value and not dead


func _can_see_target(actor: Node) -> bool:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	return world == null or world.can_target_2d(team, actor)

func _attack_pierce_ratio() -> float:
	var ratio: float = 0.0
	for effect in _status_effects:
		if effect.get("kind", &"") == &"attack_pierce_ratio":
			ratio = max(ratio, float(effect.get("value", 0.0)))
	return clampf(ratio, 0.0, 1.0)

func _vela_pierce_ratio() -> float:
	if unit_id != &"vela_threnn":
		return 0.0
	if level >= 3:
		return 1.0
	if level >= 2:
		return 0.75
	return 0.50


func body_radius_2d() -> float:
	return OAK_RADIUS if unit_id == &"walking_oak" else BODY_RADIUS


func pale_charger_pass_through_distance() -> float:
	return AVOIDANCE_RANGE * _tech_effect_mult(&"pass_through_distance_mult") if unit_id == &"pale_charger" and get_faction_id() == &"ashen" else 0.0


func _steer_around_units(desired: Vector2, speed: float, delta: float) -> Vector2:
	# Bounded local steering, not a global path grid for moving units.
	# Pale Chargers ignore allied ordinary troops, as in the upstream masks.
	var pass_range: float = pale_charger_pass_through_distance()
	var reach: float = maxf(AVOIDANCE_RANGE, pass_range)
	var correction: Vector2 = Vector2.ZERO
	var at: Vector2 = world_position_2d()
	var heading: Vector2 = desired.normalized()
	for other in _nearby_units_2d(reach + body_radius_2d() + OAK_RADIUS + 0.2):
		if other == self or not is_instance_valid(other) or not _is_live_actor(other):
			continue
		if pass_range > 0.0 and other.team == team and other.unit_id != &"walking_oak":
			continue
		var offset: Vector2 = other.world_position_2d() - at
		var d: float = offset.length()
		var clearance: float = body_radius_2d() + other.body_radius_2d() + 0.2
		if d >= reach + clearance:
			continue
		var direction: Vector2 = offset / d if d > 0.001 else (Vector2.RIGHT if get_instance_id() < other.get_instance_id() else Vector2.LEFT)
		var ahead: float = direction.dot(heading)
		if d < clearance:
			correction -= direction * speed * (1.0 - d / clearance)
		elif ahead > 0.25:
			var cross_value: float = heading.cross(direction)
			var side: float = 1.0 if cross_value >= 0.0 else -1.0
			var weight: float = clampf((reach + clearance - d) / reach, 0.0, 1.0)
			correction += heading.orthogonal() * side * speed * weight * ahead * 0.7
	var steered: Vector2 = (desired + correction.limit_length(speed * 0.85)).limit_length(speed)
	var next: Vector2 = at + Coords.to_world(steered * delta)
	if NavSystem.has_line_of_sight_2d(at, next):
		return steered
	return desired


func knockback_2d(direction: Vector2) -> void:
	if dead:
		return
	if direction.length_squared() < 0.0001:
		direction = Vector2.DOWN
	_knockback_velocity = direction.normalized() * KNOCKBACK_SPEED * Coords.PIXELS_PER_UNIT
	_knockback_left = 0.24


func _tick_knockback_2d(delta: float) -> bool:
	if _knockback_left <= 0.0:
		return false
	var step: float = minf(delta, _knockback_left)
	var motion: Vector2 = _knockback_velocity * step
	move_and_collide(motion)
	_knockback_left -= step
	if _knockback_left <= 0.0001:
		_knockback_left = 0.0
		_knockback_velocity = Vector2.ZERO
		_path.clear()
	velocity = Vector2.ZERO
	return true


func _tick_vrenn_ice_aura() -> void:
	var radius: float = 6.0 if level < 3 else 8.0
	var slow: float = 0.85 if level < 3 else 0.75
	_apply_enemy_status_at(world_position_2d(), radius, &"move_speed_mult", slow, 0.35)


func _apply_hammerfall_2d(at: Vector2, radius: float, amount: int) -> void:
	var enemy: int = GameState.enemy_team_of(team)
	# Original Hammerfall applies direct damage, not the splash-immunity rule.
	for candidates in [_units_in_radius(enemy, at, radius), _area_buildings_2d(enemy, at, radius)]:
		for victim in candidates:
			if not _is_live_actor(victim) or victim.world_position_2d().distance_to(at) > radius:
				continue
			_apply_direct_damage(victim, amount)
			if not _is_live_actor(victim) or not victim.has_method("knockback_2d"):
				continue
			victim.knockback_2d(victim.world_position_2d() - at)
			if level >= 3:
				victim.add_status_effect(&"stun", 1.0, 1.0, self)


func _apply_strike_line_2d(at: Vector2, radius: float, amount: int, spec: Dictionary) -> void:
	var width: float = float(spec.get("line_width", 0.0))
	if width <= 0.0:
		var victim: Node = _nearest_enemy_at(at, maxf(0.5, radius))
		if victim != null:
			_apply_strike_hit_2d(victim, amount, spec)
		return
	var origin: Vector2 = world_position_2d()
	var direction: Vector2 = (at - origin).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.DOWN
	# The enclosing circle includes the far corners of the original
	# rectangular strike. The exact longitudinal and lateral tests below
	# remain authoritative, so this broadphase cannot shorten the strike.
	var bound: float = Vector2(radius, width).length() + 0.001
	for actor in _units_in_radius(GameState.enemy_team_of(team), origin, bound):
		if not _is_live_actor(actor):
			continue
		var offset: Vector2 = actor.world_position_2d() - origin
		var along: float = offset.dot(direction)
		if along >= 0.0 and along <= radius and (offset - direction * along).length() <= width:
			_apply_strike_hit_2d(actor, amount, spec)


func _apply_strike_hit_2d(victim: Node, amount: int, spec: Dictionary) -> void:
	var at: Vector2 = victim.world_position_2d()
	_apply_direct_damage(victim, amount, _vela_pierce_ratio() if bool(spec.get("pierce", false)) else 0.0)
	if _is_live_actor(victim) and victim.has_method("add_status_effect"):
		var kind: StringName = StringName(spec.get("status", ""))
		var duration: float = float(spec.get("status_duration", 0.0))
		if kind != &"" and duration > 0.0:
			victim.add_status_effect(kind, float(spec.get("status_value", 1.0)), duration, self)
		if level >= 3 and bool(spec.get("pierce", false)):
			victim.add_status_effect(&"bleed", float(spec.get("level3_bleed_dps", 40.0)), float(spec.get("level3_bleed_duration", 4.0)), self)
	if level >= 3 and not bool(spec.get("no_level3_splash", false)):
		_apply_area_damage(at, 3.0, 100, victim)


func _nearest_mechanical_or_building(at: Vector2, radius: float, damaged_only: bool, include_buildings: bool) -> Node2D:
	var best: Node2D
	var distance: float = radius + 0.0001
	var groups: Array[String] = ["team_%d" % team]
	if include_buildings:
		groups.append("buildings_team_%d" % team)
	for group in groups:
		for actor in get_tree().get_nodes_in_group(group):
			if not _is_live_actor(actor):
				continue
			if actor.has_method("is_native_rts_unit") and actor.unit_id not in [&"steam_walker", &"brassguard"]:
				continue
			if damaged_only and actor.hp >= actor.max_hp:
				continue
			var d: float = actor.world_position_2d().distance_to(at)
			if d < distance:
				distance = d
				best = actor
	return best


func _apply_repair_burst_2d(at: Vector2, radius: float) -> bool:
	var repaired: Node2D = _nearest_mechanical_or_building(at, radius, true, true)
	if repaired == null:
		return false
	repaired.heal(repaired.max_hp - repaired.hp)
	if level >= 2:
		for actor in _units_in_radius(team, repaired.world_position_2d(), 8.0):
			if actor.unit_id in [&"steam_walker", &"brassguard"]:
				actor.heal(maxi(1, roundi(float(actor.max_hp) * 0.25)))
	return true


func _apply_calibrate_2d(at: Vector2, radius: float, duration: float, spec: Dictionary) -> bool:
	var machine: Node2D = _nearest_mechanical_or_building(at, radius, false, false)
	if machine == null:
		return false
	machine.add_status_effect(&"ignore_splash", 1.0, duration, self)
	machine.add_status_effect(&"hero_damage_taken_mult", float(spec.get("hero_damage_taken_mult", 0.5)), duration, self)
	if level >= 3:
		machine.add_status_effect(&"attack_pierce_ratio", float(spec.get("level3_attack_pierce_ratio", 0.5)), duration, self)
	return true


func _apply_feral_leap_2d(at: Vector2, radius: float) -> bool:
	var victim: Node = _nearest_enemy_at(at, radius)
	if victim == null:
		return false
	var victim_pos: Vector2 = victim.world_position_2d()
	var dir: Vector2 = (world_position_2d() - victim_pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	var reach: float = maxf(0.5, float(data.get("attack_range", 1.5))) + _building_edge_radius(victim)
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var landing: Variant = world._find_summon_position_2d(victim_pos + dir * reach)
	if landing == null or Vector2(landing).distance_to(victim_pos) > reach + 0.5:
		return false
	_cancel_orders()
	global_position = Coords.to_pixels(landing)
	world.invalidate_unit_spatial_index()
	_face_2d(victim_pos)
	var damage: int = FactionDB.damage_after_bonus(get_archetype(), victim.get_archetype(), int(data.damage), get_faction_id(), victim.get_faction_id())
	if victim.has_method("has_status_effect") and victim.has_status_effect(&"counter_immunity"):
		damage = int(data.damage)
	_apply_direct_damage(victim, maxi(1, roundi(float(damage) * 1.5)))
	if _is_live_actor(victim):
		target = victim
		state = STATE_ATTACK
		_plan_custom_path(victim_pos)
	else:
		state = STATE_IDLE
	return true

func _hero_passive_move_speed_mult() -> float:
	match unit_id:
		&"drogan_quickfoot":
			if level >= 3:
				return 1.25
			if level >= 2:
				return 1.20
			return 1.15
		&"sela_courier":
			return 1.35 if level >= 2 else 1.30
		&"tyra_runner":
			return 1.30 if level >= 2 else 1.25
	return 1.0


func _tick_caravan_routes(delta: float) -> void:
	if get_faction_id() != &"sahanar" or not can_build():
		_caravan_gold_accum = 0.0
		return
	var rate: float = 0.0
	if state == STATE_IDLE:
		rate = CARAVAN_IDLE_GOLD_PER_SEC
	elif state == STATE_MOVE or state == STATE_ATTACK_MOVE:
		rate = CARAVAN_MOVING_GOLD_PER_SEC
	else:
		_caravan_gold_accum = 0.0
		return
	_caravan_gold_accum += rate * delta
	var whole: int = int(floor(_caravan_gold_accum))
	if whole > 0:
		_caravan_gold_accum -= float(whole)
		GameState.add_gold(team, whole)


func _tick_censurer_chant(delta: float) -> void:
	if unit_id != &"censurer" or get_faction_id() != &"ashen":
		_censurer_chant_damage_accum = 0.0
		_censurer_chant_regen_idle_time = 0.0
		_censurer_chant_regen_accum = 0.0
		return
	if _is_censurer_chanting():
		_censurer_chant_regen_idle_time = 0.0
		_censurer_chant_regen_accum = 0.0
		_censurer_chant_damage_accum += CENSURER_CHANT_HP_PER_SEC * delta
		var whole_damage: int = int(floor(_censurer_chant_damage_accum))
		if whole_damage > 0:
			_censurer_chant_damage_accum -= float(whole_damage)
			hp = max(1, hp - whole_damage)
		return
	_censurer_chant_damage_accum = 0.0
	if not _can_regen_censurer_chant_hp():
		_censurer_chant_regen_idle_time = 0.0
		_censurer_chant_regen_accum = 0.0
		return
	var previous_regen_time: float = max(0.0, _censurer_chant_regen_idle_time - CENSURER_CHANT_REGEN_DELAY)
	_censurer_chant_regen_idle_time += delta
	var current_regen_time: float = max(0.0, _censurer_chant_regen_idle_time - CENSURER_CHANT_REGEN_DELAY)
	_censurer_chant_regen_accum += CENSURER_CHANT_REGEN_HP_PER_SEC * max(0.0, current_regen_time - previous_regen_time)
	var whole_heal: int = int(floor(_censurer_chant_regen_accum))
	if whole_heal > 0:
		_censurer_chant_regen_accum -= float(whole_heal)
		heal(whole_heal)


func _is_censurer_chanting() -> bool:
	if _build_spawned == null or not is_instance_valid(_build_spawned):
		return false
	if not ("under_construction" in _build_spawned):
		return false
	return bool(_build_spawned.under_construction)


func _can_regen_censurer_chant_hp() -> bool:
	if hp >= max_hp or state == STATE_DEAD:
		return false
	if state == STATE_BUILD or state == STATE_ATTACK:
		return false
	if target != null and is_instance_valid(target):
		return false
	return not _is_hard_disabled()


func _tick_cold_endurance(delta: float) -> void:
	if get_faction_id() != &"granmar":
		_cold_endurance_idle_time = 0.0
		_cold_endurance_heal_accum = 0.0
		return
	if state != STATE_IDLE or attack_cooldown_left > 0.0 or hp >= max_hp:
		_cold_endurance_idle_time = 0.0
		_cold_endurance_heal_accum = 0.0
		return
	_cold_endurance_idle_time += delta
	if _cold_endurance_idle_time < COLD_ENDURANCE_DELAY:
		return
	_cold_endurance_heal_accum += COLD_ENDURANCE_HP_PER_SEC * delta
	var whole: int = int(floor(_cold_endurance_heal_accum))
	if whole > 0:
		_cold_endurance_heal_accum -= float(whole)
		heal(whole)


func _tick_captain_heal_aura(delta: float) -> void:
	var heal_rate: float = CAPTAIN_HEAL_BASE_RATE
	var radius: float = CAPTAIN_HEAL_BASE_RADIUS
	if level >= 3:
		heal_rate = 2.0
		radius = 12.0
	elif level >= 2:
		heal_rate = 1.5
		radius = 10.0
	_captain_heal_accum += heal_rate * delta
	var whole: int = int(floor(_captain_heal_accum))
	if whole <= 0:
		return
	_captain_heal_accum -= float(whole)
	for actor in _units_in_radius(team, world_position_2d(), radius):
		actor.heal(whole)


func _has_banner_discipline() -> bool:
	if get_faction_id() != &"dardanor":
		return false
	for actor in _units_in_radius(team, world_position_2d(), BANNER_DISCIPLINE_RADIUS):
		if actor.unit_id == &"footguard" or (actor.get_faction_id() == &"dardanor" and actor.is_hero()):
			return true
	return false


func _apply_reaping_tithe_2d(at: Vector2) -> void:
	# Original rule heals all nearby Ashen, regardless of the dead unit's team.
	# The largest possible radius bounds the broadphase, while each
	# recipient still uses its own reaping-surge radius.
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	var candidates: Array = world.nearby_units_2d(at, 18.0) if is_instance_valid(world) else get_tree().get_nodes_in_group("units")
	if is_instance_valid(world) and candidates.size() > 1:
		candidates.sort_custom(func(a: Node, b: Node) -> bool:
			return world.unit_index.order_of(a) < world.unit_index.order_of(b)
		)
	for actor in candidates:
		if not _is_live_actor(actor) or actor.get_faction_id() != &"ashen":
			continue
		var radius: float = 18.0 if actor.has_status_effect(&"reaping_surge") else REAPING_TITHE_RADIUS
		if actor.world_position_2d().distance_to(at) <= radius:
			actor.heal(maxi(1, roundi(float(actor.max_hp) * REAPING_TITHE_HEAL_RATIO)))

func _team_master_korrin_level() -> int:
	var p = GameState.get_player(team)
	if p == null:
		return 0
	var best_level: int = 0
	for u in p.units:
		if not is_instance_valid(u):
			continue
		if not ("unit_id" in u) or u.get("unit_id") != &"master_korrin":
			continue
		if "state" in u and int(u.get("state")) == STATE_DEAD:
			continue
		best_level = max(best_level, int(u.get("level")) if "level" in u else 1)
	return best_level

func _foundrys_echo_multiplier_for_level(korrin_level: int) -> float:
	if korrin_level >= 3:
		return 1.20
	if korrin_level >= 2:
		return 1.15
	if korrin_level >= 1:
		return 1.10
	return 1.0


func _is_mechanical_2d() -> bool:
	return unit_id in [&"steam_walker", &"brassguard"]


func refresh_effective_max_hp() -> void:
	if dead or not _is_mechanical_2d():
		return
	var previous: int = max_hp
	max_hp = maxi(1, roundi(float(data.get("hp", max_hp)) * _foundrys_echo_multiplier_for_level(_team_master_korrin_level())))
	if previous > 0 and previous != max_hp:
		hp = clampi(roundi(float(hp) * float(max_hp) / previous), 1, max_hp)
	queue_redraw()


func _refresh_related_passives() -> void:
	var p = GameState.get_player(team)
	if p == null:
		return
	if unit_id == &"master_korrin":
		for actor in p.units:
			if is_instance_valid(actor) and actor is Node2D and not actor.dead and actor.has_method("_is_mechanical_2d") and actor._is_mechanical_2d():
				actor.refresh_effective_max_hp()
	elif unit_id == &"the_brass_judge":
		for actor in p.buildings:
			if is_instance_valid(actor) and actor is Node2D and not actor.dead:
				actor.refresh_effective_max_hp()


func _nearby_units_2d(radius: float) -> Array:
	var world: Node = get_tree().get_first_node_in_group("native_rts_world")
	if world != null:
		return world.nearby_units_2d(world_position_2d(), radius)
	return get_tree().get_nodes_in_group("units")
