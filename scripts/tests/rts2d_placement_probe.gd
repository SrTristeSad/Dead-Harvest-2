extends Node
const Controller := preload("res://scripts/input/command_controller.gd")
const Ghost := preload("res://scripts/input/placement_ghost.gd")

func _ready() -> void:
	await get_tree().process_frame
	var failures: int = 0
	var cases: Array = [
		[{"ok": false, "applied": 1}, false],
		[{"ok": true, "applied": 0}, false],
		[{"ok": true, "applied": 1}, true],
		[{"ok": true, "queued": true}, true],
		[{"ok": true, "queued": false, "duplicate": true}, false],
		[{}, false],
	]
	for entry in cases:
		if Controller._order_accepted(entry[0]) != entry[1]:
			push_error("Wrong accepted-order result: %s" % str(entry[0]))
			failures += 1
	var ghost := Ghost.new()
	add_child(ghost)
	ghost.set("_data", {"footprint": Vector2(4, 6), "kind": FactionDB.KIND_PRODUCER})
	ghost.set("_building_id", &"barracks")
	ghost.call("_build_ghost_mesh")
	var footprint: MeshInstance3D = ghost.find_child("PlacementFootprint", true, false) as MeshInstance3D
	if footprint == null or footprint.mesh == null:
		push_error("Missing placement footprint")
		failures += 1
	else:
		var size: Vector3 = footprint.mesh.get_aabb().size
		if not is_equal_approx(size.x, 4.0) or not is_equal_approx(size.z, 6.0):
			push_error("Placement footprint must match collision dimensions")
			failures += 1
		ghost.call("_update_preview_color", false)
		var material: StandardMaterial3D = footprint.material_override as StandardMaterial3D
		if material == null or material.albedo_color.r <= material.albedo_color.g:
			push_error("Invalid footprint must be red")
			failures += 1
		ghost.call("_update_preview_color", true)
		if material != null and material.albedo_color.g <= material.albedo_color.r:
			push_error("Valid footprint must be green")
			failures += 1
	ghost.queue_free()
	if failures == 0:
		print("[PASS] RTS2D placement and command feedback probe")
	get_tree().quit(0 if failures == 0 else 1)
