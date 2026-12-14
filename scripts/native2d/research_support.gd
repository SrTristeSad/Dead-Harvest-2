extends RefCounted
## Only expose a research when every catalog effect has an implementation.
const SUPPORTED := [
	"hp_mult", "damage_mult", "attack_range_mult", "attack_cooldown_mult",
	"move_speed_mult", "charge_first_hit_mult", "dodge_first_attack_chance",
	"nearby_same_unit_damage_mult", "nearby_same_unit_min", "nearby_same_unit_radius",
	"counter_bonus_reduction_mult",
	"frenzy_duration_mult", "splash_radius_mult", "extra_death_spawn_count",
	"moving_accuracy_mult", "freeze_duration_mult", "bleed_dps_mult",
	"pack_bonus_per_ally_mult", "pack_bonus_radius_add", "pack_bonus_max_bonus_add",
	"xp_gain_mult", "camouflage_radius_add", "pass_through_distance_mult",
]

static func supported(tech_id: StringName) -> bool:
	var spec: Dictionary = FactionDB.tech(tech_id)
	if spec.is_empty():
		return false
	var effects: Dictionary = spec.get("effects", {})
	if effects.is_empty():
		return false
	for key in effects:
		if not SUPPORTED.has(String(key)):
			return false
	return true
