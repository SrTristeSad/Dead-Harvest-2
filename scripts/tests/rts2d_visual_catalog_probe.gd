extends Node
const Buildings := preload("res://scripts/visual/tiny_swords_building.gd")
const Terrain := preload("res://scripts/visual/tiny_swords_terrain.gd")
var failures: int = 0


func _ready() -> void:
	for role in [&"keep", &"farm", &"mine", &"barracks", &"archery", &"stable", &"tower"]:
		for team in [1, 2]:
			var spec: Dictionary = Buildings.asset_spec(role, team)
			_expect(not spec.is_empty(), "Missing building descriptor: %s" % role)
			if not spec.is_empty():
				var rect: Rect2 = spec.rect
				_expect(rect.size.x > 0 and rect.size.y > 0, "Invalid crop: %s" % role)
	var blue: Dictionary = Buildings.asset_spec(&"stable", 1)
	var red: Dictionary = Buildings.asset_spec(&"stable", 2)
	_expect(blue.get("path") != red.get("path"), "Team stable art must differ")
	_expect(Buildings.asset_spec(&"mine", 1) == Buildings.asset_spec(&"mine", 2), "Gold vein is neutral art")
	_expect(Buildings.asset_spec(&"keep", 0).is_empty(), "Neutral building fallback")
	_expect(Buildings.role_for(&"greenheart_chapel", &"archery") == &"monastery", "Chapel special art")
	_expect(Buildings.role_for(&"bone_forge", &"barracks") == &"barracks", "Unrepresented upgrade retains base art")
	var seen: Dictionary = {}
	for climate in ["forest", "lowland", "marsh", "alpine", "oceanic"]:
		var palette: int = Terrain.palette_for(climate)
		_expect(palette in [1, 2, 3, 4, 5], "Invalid palette for %s" % climate)
		seen[palette] = true
	_expect(seen.size() == 5, "Five supported palettes must remain distinct")
	for climate in ["desert", "glacier", "ash"]:
		_expect(Terrain.palette_for(climate) == 0, "Unsupported climate must retain original art")
	if failures == 0:
		print("[PASS] RTS2D visual catalog probe")
	get_tree().quit(0 if failures == 0 else 1)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
