extends Camera2D
## Native RTS camera; original WASD/arrows and mouse wheel actions retained.
const Coords := preload("res://scripts/native2d/world_coords.gd")
var bounds: Rect2
var _dragging: bool = false

func _ready() -> void:
	zoom = Vector2.ONE * 1.35
	position_smoothing_enabled = false
	enabled = true
	make_current()

func _process(delta: float) -> void:
	var direction := Input.get_vector("camera_pan_left", "camera_pan_right", "camera_pan_up", "camera_pan_down")
	if direction.length_squared() > 0.0:
		position += direction * Coords.PIXELS_PER_UNIT * 24.0 * SettingsState.camera_speed * delta
	_clamp_position()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom = Vector2.ONE * clampf(zoom.x * 1.12, 0.45, 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom = Vector2.ONE * clampf(zoom.x / 1.12, 0.45, 3.0)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		position -= event.relative / zoom
		_clamp_position()

func _clamp_position() -> void:
	if not bounds.has_area():
		return
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.y = clampf(position.y, bounds.position.y, bounds.end.y)
