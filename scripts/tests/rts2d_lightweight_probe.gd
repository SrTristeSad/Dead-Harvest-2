extends Node
const Profile := preload("res://scripts/visual/visual_profile.gd")
const MapBuilder := preload("res://scripts/maps/map_world_builder.gd")
var failures: int = 0


func _ready() -> void:
	await get_tree().process_frame
	_expect(Profile.lightweight(), "Default profile is lightweight")
	_expect(not Profile.imported_models_enabled(), "Blender models are disabled")
	_expect(not Profile.shadows_enabled() and not Profile.hdr_sky_enabled(), "Expensive map lighting is disabled")
	_expect(not bool(ProjectSettings.get_setting("filesystem/import/blender/enabled", true)), "Blender import is disabled")
	GameState.reset_match()
	GameState.human_team = GameState.TEAM_KINGDOM
	GameState.register_player(GameState.TEAM_KINGDOM, GameState.HUMAN, &"dardanor", 0)
	for uid in [&"mason", &"lance_knight", &"captain_lieutenant"]:
		var unit := Unit.new()
		unit.setup(uid, GameState.TEAM_KINGDOM)
		add_child(unit)
		_expect(unit.get_node_or_null("VisualRoot") != null, "Unit fallback exists: %s" % uid)
		_expect(unit.find_child("FactionModel", true, false) == null, "No imported model: %s" % uid)
		_expect(unit.get_archetype() != &"", "Unit simulation data exists: %s" % uid)
	for bid in [&"keep", &"stable", &"mine"]:
		var building := Building.new()
		building.setup(bid, GameState.TEAM_KINGDOM, true)
		add_child(building)
		_expect(building.get_node_or_null("VisualRoot") != null, "Building fallback exists: %s" % bid)
		_expect(building.find_child("FactionModel", true, false) == null, "No imported building model: %s" % bid)
		_expect(building.hp > 0, "Building remains functional: %s" % bid)
	var root := Node3D.new()
	add_child(root)
	MapBuilder._spawn_glb_landmark(root, {"pos": [3, 0, 4]}, "res://missing.blend", "TestLandmark")
	var landmark: Node3D = root.get_node_or_null("TestLandmark") as Node3D
	_expect(landmark != null and bool(landmark.get_meta("lightweight_landmark", false)), "Missing landmark gets a visual fallback")
	if landmark != null:
		_expect(landmark.global_position.is_equal_approx(Vector3(3, 0, 4)), "Landmark position is preserved")
		_expect(landmark.get_child_count() >= 5, "Landmark has visible geometry")
	if failures == 0:
		print("[PASS] RTS2D lightweight fallback probe")
	get_tree().quit(0 if failures == 0 else 1)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
