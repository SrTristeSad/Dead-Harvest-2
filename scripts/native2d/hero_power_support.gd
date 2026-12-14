extends RefCounted
## A power is exposed only when its complete active effect is ported.
const KINDS := ["heal", "damage", "buff_damage", "root", "life_drain", "overdrive", "move_speed_aura", "self_speed", "fear", "buff_damage_speed", "heal_buff_damage", "civic_light", "ash_voice", "global_fire_move", "mark_damage_taken", "rally_train", "brass_verdict", "first_pack", "summon_units", "reanimate", "mirage", "reveal", "sandstorm", "strike_line", "hammerfall", "ice_aura", "repair_burst", "calibrate", "feral_leap", "damage_root", "greenheart_call"]

static func supported(id: StringName) -> bool:
	var spec: Dictionary = FactionDB.power(id)
	if spec.is_empty():
		return false
	return id == &"smite" or KINDS.has(String(spec.get("kind", "")))
