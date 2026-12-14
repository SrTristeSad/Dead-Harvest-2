extends CharacterBody2D
## Native port of the upstream Unit's movement/selection contract.
## Combat, gathering, hero powers and construction are intentionally not stubbed.
## Those state handlers will be migrated from Unit, not replaced with new rules.
const Coords := preload("res://scripts/native2d/world_coords.gd")
const UnitArt := preload("res://scripts/visual/tiny_swords_unit.gd")
const MountedArt := preload("res://scripts/visual/original_mounted_pixel_art.gd")
const STATE_IDLE := 0
const STATE_MOVE := 1
const STATE_DEAD := 4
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
	_make_sprite()


func _exit_tree() -> void:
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


func move_to_2d(world_pos: Vector2) -> void:
	if state == STATE_DEAD:
		return
	move_target = world_pos
	_stuck_time = 0.0
	_plan_custom_path()


func stop() -> void:
	_path.clear()
	_waypoint = 0
	velocity = Vector2.ZERO
	state = STATE_IDLE
	_play_animation(&"idle")


func _plan_custom_path() -> void:
	_path = NavSystem.find_path_2d(world_position_2d(), move_target)
	_waypoint = 0
	_nav_revision = NavSystem.get_revision()
	# Never fall back to walking straight through a blocked area.
	if _path.is_empty():
		stop()
		return
	state = STATE_MOVE


func _physics_process(delta: float) -> void:
	if state != STATE_MOVE:
		return
	if _nav_revision != NavSystem.get_revision():
		_plan_custom_path()
		if state != STATE_MOVE:
			return
	var at: Vector2 = world_position_2d()
	while _waypoint < _path.size() and at.distance_to(_path[_waypoint]) <= WAYPOINT_EPSILON:
		_waypoint += 1
	if _waypoint >= _path.size():
		stop()
		return
	var offset: Vector2 = Coords.to_pixels(_path[_waypoint] - at)
	var speed: float = get_effective_move_speed() * Coords.PIXELS_PER_UNIT
	velocity = offset.normalized() * minf(speed, offset.length() / maxf(delta, 0.001))
	var previous: Vector2 = global_position
	move_and_slide()
	if previous.distance_to(global_position) < 0.01:
		_stuck_time += delta
		if _stuck_time > 0.8:
			_stuck_time = 0.0
			_plan_custom_path()
	else:
		_stuck_time = 0.0
	if _sprite != null and absf(velocity.x) > 0.1:
		_sprite.flip_h = velocity.x < 0.0
	_play_animation(&"walk")
	queue_redraw()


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
	_sprite.sprite_frames = frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * pixel_scale * (1.12 if hero else 1.0)
	_sprite.offset.y = feet_offset
	add_child(_sprite)
	_sprite.play(&"idle")


func _play_animation(animation: StringName) -> void:
	if _sprite != null and _sprite.animation != animation:
		_sprite.play(animation)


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
