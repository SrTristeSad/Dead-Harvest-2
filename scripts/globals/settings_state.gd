extends Node
## SettingsState (autoload)
##
## Owns player preferences for menus, audio, display, and camera feel.
## UI screens keep draft values locally, then commit through this singleton.

signal settings_changed(snapshot: Dictionary)

const SETTINGS_PATH := "user://settings.cfg"
const MIN_CAMERA_SPEED := 0.5
const MAX_CAMERA_SPEED := 2.0

const DEFAULTS := {
	"master_volume": 0.84,
	"music_volume": 0.70,
	"sfx_volume": 0.92,
	"fullscreen": false,
	"edge_scroll": true,
	"camera_speed": 1.0,
}

var master_volume: float = 0.84
var music_volume: float = 0.70
var sfx_volume: float = 0.92
var fullscreen: bool = false
var edge_scroll: bool = true
var camera_speed: float = 1.0


# Keep the authored 1920-wide canvas independent of physical window size.
const MIN_CANVAS_WIDTH := 1920.0
const PREFERRED_WINDOW := Vector2i(1152, 648)
const MIN_WINDOW := Vector2i(960, 540)


static func fit_window_size(usable_size: Vector2i, preferred: Vector2i) -> Vector2i:
	var available: Vector2i = Vector2i(maxi(1, usable_size.x - 32), maxi(1, usable_size.y - 48))
	var ratio: float = minf(1.0, minf(float(available.x) / float(maxi(1, preferred.x)), float(available.y) / float(maxi(1, preferred.y))))
	return Vector2i(maxi(1, floori(float(preferred.x) * ratio)), maxi(1, floori(float(preferred.y) * ratio)))


func _ready() -> void:
	var err: int = load_settings(false)
	if err != OK:
		reset_defaults(false)
	apply_all(true)
	_fit_window_to_monitor()
	_apply_adaptive_ui_scale()
	var win: Window = get_window()
	if win != null and not win.size_changed.is_connected(_apply_adaptive_ui_scale):
		win.size_changed.connect(_apply_adaptive_ui_scale)


func _apply_adaptive_ui_scale() -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var win: Window = get_window()
	if win == null:
		return
	var screen_scale: float = DisplayServer.screen_get_scale()
	var max_factor: float = maxf(1.0, float(win.size.x) / MIN_CANVAS_WIDTH)
	win.content_scale_factor = clampf(screen_scale, 1.0, max_factor)



func to_dict() -> Dictionary:
	return {
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"fullscreen": fullscreen,
		"edge_scroll": edge_scroll,
		"camera_speed": camera_speed,
	}


func apply_dict(data: Dictionary, apply_runtime: bool = true) -> void:
	if data.has("master_volume"):
		master_volume = _clamp_unit_float(data.master_volume)
	if data.has("music_volume"):
		music_volume = _clamp_unit_float(data.music_volume)
	if data.has("sfx_volume"):
		sfx_volume = _clamp_unit_float(data.sfx_volume)
	if data.has("fullscreen"):
		fullscreen = bool(data.fullscreen)
	if data.has("edge_scroll"):
		edge_scroll = bool(data.edge_scroll)
	if data.has("camera_speed"):
		camera_speed = clampf(float(data.camera_speed), MIN_CAMERA_SPEED, MAX_CAMERA_SPEED)
	if apply_runtime:
		apply_all(true)
	_emit_changed()


func reset_defaults(apply_runtime: bool = true) -> void:
	apply_dict(DEFAULTS.duplicate(true), apply_runtime)


func save_settings() -> int:
	return save_to_path(SETTINGS_PATH)


func load_settings(apply_runtime: bool = true) -> int:
	var err: int = load_from_path(SETTINGS_PATH, apply_runtime)
	if err == ERR_FILE_NOT_FOUND:
		reset_defaults(apply_runtime)
		return OK
	return err


func save_to_path(path: String) -> int:
	var cfg := ConfigFile.new()
	var snapshot := to_dict()
	for key in snapshot.keys():
		cfg.set_value("settings", String(key), snapshot[key])
	return cfg.save(path)


func load_from_path(path: String, apply_runtime: bool = true) -> int:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(path)
	if err != OK:
		return err
	var data := {}
	for key in DEFAULTS.keys():
		data[key] = cfg.get_value("settings", String(key), DEFAULTS[key])
	apply_dict(data, apply_runtime)
	return OK


func set_master_volume(value: float, apply_runtime: bool = true) -> void:
	master_volume = _clamp_unit_float(value)
	if apply_runtime:
		apply_audio()
	_emit_changed()


func set_music_volume(value: float, apply_runtime: bool = true) -> void:
	music_volume = _clamp_unit_float(value)
	if apply_runtime:
		apply_audio()
	_emit_changed()


func set_sfx_volume(value: float, apply_runtime: bool = true) -> void:
	sfx_volume = _clamp_unit_float(value)
	if apply_runtime:
		apply_audio()
	_emit_changed()


func set_fullscreen(value: bool, apply_runtime: bool = true) -> void:
	fullscreen = value
	if apply_runtime:
		apply_display()
	_emit_changed()


func set_edge_scroll(value: bool) -> void:
	edge_scroll = value
	_emit_changed()


func set_camera_speed(value: float) -> void:
	camera_speed = clampf(value, MIN_CAMERA_SPEED, MAX_CAMERA_SPEED)
	_emit_changed()


func apply_all(include_display: bool = true) -> void:
	apply_audio()
	if include_display:
		apply_display()


func apply_audio() -> void:
	_apply_bus_volume("Master", master_volume)
	_apply_bus_volume("Music", music_volume)
	_apply_bus_volume("SFX", sfx_volume)


func apply_display() -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var mode: int = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	if not fullscreen:
		_fit_window_to_monitor.call_deferred()


func _fit_window_to_monitor() -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var win: Window = get_window()
	if win == null or win.mode != Window.MODE_WINDOWED:
		return
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(win.current_screen)
	if not usable.has_area():
		return
	win.min_size = fit_window_size(usable.size, MIN_WINDOW)
	var desired: Vector2i = win.size if win.size.x > 0 and win.size.y > 0 else PREFERRED_WINDOW
	var fitted: Vector2i = fit_window_size(usable.size, desired)
	if win.size != fitted:
		win.size = fitted
	var rect := Rect2i(win.position, win.size)
	if not usable.encloses(rect):
		win.position = usable.position + Vector2i((usable.size - fitted) * 0.5)


func volume_to_db(value: float) -> float:
	var clamped := _clamp_unit_float(value)
	if clamped <= 0.0:
		return -80.0
	return linear_to_db(clamped)


func _apply_bus_volume(bus_name: String, value: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	AudioServer.set_bus_volume_db(bus_idx, volume_to_db(value))


func _clamp_unit_float(value: Variant) -> float:
	return clampf(float(value), 0.0, 1.0)


func _emit_changed() -> void:
	settings_changed.emit(to_dict())
