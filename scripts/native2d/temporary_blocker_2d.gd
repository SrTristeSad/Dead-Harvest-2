extends StaticBody2D
## Timed physical obstacle for level-three Avalanche-Read.
const Coords := preload("res://scripts/native2d/world_coords.gd")
var radius: float = 1.0
var time_left: float = 8.0
var _owner: String = ""
var expired: bool = false

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius * Coords.PIXELS_PER_UNIT
	shape.shape = circle
	add_child(shape)
	add_to_group("temporary_path_blockers")
	_owner = "avalanche:%s" % str(get_instance_id())
	NavSystem.reserve_area_2d(_owner, Coords.to_world(global_position), Vector2.ONE * radius * 2.0)

func _physics_process(delta: float) -> void:
	if GameState.match_active:
		tick_lifetime(delta)

func tick_lifetime(delta: float) -> void:
	if expired:
		return
	time_left = maxf(0.0, time_left - delta)
	if time_left <= 0.0:
		expired = true
		collision_layer = 0
		_release()
		hide()
		queue_free()

func _release() -> void:
	if not _owner.is_empty():
		NavSystem.release_area_2d(_owner)
		_owner = ""

func _exit_tree() -> void:
	_release()

func _draw() -> void:
	var pixels: float = radius * Coords.PIXELS_PER_UNIT
	draw_circle(Vector2.ZERO, pixels, Color("#9faebb"))
	draw_arc(Vector2.ZERO, pixels, 0.0, TAU, 40, Color("#4d657b"), 3.0)
	for i in range(7):
		var a: float = TAU * float(i) / 7.0
		var p: Vector2 = Vector2(cos(a), sin(a)) * pixels * 0.55
		draw_circle(p, pixels * 0.24, Color("#d9e8ef"))
