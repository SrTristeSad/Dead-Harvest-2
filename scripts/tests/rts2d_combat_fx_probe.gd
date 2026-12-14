extends Node
const CombatFx := preload("res://scripts/visual/tiny_swords_combat_fx.gd")

func _ready() -> void:
	await get_tree().process_frame
	if CombatFx.enabled():
		push_error("Headless probe unexpectedly enabled visual particles")
		get_tree().quit(1)
		return
	var count: int = get_child_count()
	var spawned: bool = CombatFx.spawn(self, Vector3.ZERO, &"hit", 0.02)
	CombatFx.building_collapse(self, Vector3.ZERO, Vector2(4, 4), null)
	var corpse := Node3D.new()
	add_child(corpse)
	CombatFx.corpse_visual(corpse, null)
	if spawned or get_child_count() != count + 1 or corpse.get_child_count() != 0:
		push_error("Headless combat FX must not create cosmetics")
		get_tree().quit(1)
		return
	print("[PASS] RTS2D headless combat FX isolation")
	get_tree().quit(0)
