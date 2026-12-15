extends RefCounted
## Native-only selective palette shader. The original shared PNG remains intact.
## Uniforms are shared by faction and team; actor modulation stays independent.
const Catalog := preload("res://scripts/data/faction_catalog.gd")
const PALETTES := {
	&"dardanor": Color("#4477c4"),
	&"mirgath": Color("#b14935"),
	&"verdant": Color("#799c42"),
	&"ashen": Color("#9769b5"),
	&"sahanar": Color("#d3a34a"),
	&"granmar": Color("#dce4ea"),
	&"pirust": Color("#b68d54"),
	&"houndar": Color("#9b6741"),
}
static var _shader: Shader
static var _materials: Dictionary = {}


static func faction_color(id: StringName) -> Color:
	return PALETTES.get(id, Color("#7794aa"))


static func material_for(id: StringName, team: int, blue_source: bool = false) -> ShaderMaterial:
	var key: String = "%s/%d/%s" % [id, team, blue_source]
	if _materials.has(key):
		return _materials[key] as ShaderMaterial
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform vec4 faction_tint : source_color = vec4(0.3, 0.5, 0.8, 1.0);
uniform bool red_source = false;
varying vec4 actor_tint;
void vertex() {
	actor_tint = COLOR;
}
void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float hi = max(max(texel.r, texel.g), texel.b);
	float lo = min(min(texel.r, texel.g), texel.b);
	float chroma = hi - lo;
	// Target cyan/blue or crimson, not cream armor, gold or brown leather.
	float blue_mask = smoothstep(0.055, 0.14, min(texel.g, texel.b) - texel.r);
	float red_mask = smoothstep(0.06, 0.15, texel.r - max(texel.g, texel.b));
	red_mask *= 1.0 - smoothstep(0.02, 0.12, texel.g - texel.b);
	float mask = (red_source ? red_mask : blue_mask) * smoothstep(0.045, 0.12, chroma);
	float value = clamp(hi * 1.13, 0.0, 1.0);
	vec3 target = faction_tint.rgb / max(0.1, max(max(faction_tint.r, faction_tint.g), faction_tint.b));
	vec3 recolored = mix(target * value, vec3(value), smoothstep(0.67, 1.0, hi) * 0.22);
	COLOR = vec4(mix(texel.rgb, recolored, mask), texel.a) * actor_tint;
}
"""
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("faction_tint", faction_color(id))
	material.set_shader_parameter("red_source", team != 1 and not blue_source)
	_materials[key] = material
	return material


static func banner_profile(id: StringName) -> Dictionary:
	var faction: Dictionary = Catalog.faction(id)
	return {
		"field": Color.from_string(String(faction.get("field", "#667780")), Color("#667780")),
		"charge": Color.from_string(String(faction.get("charge", "#d9c6a3")), Color("#d9c6a3")),
		"glyph": String(faction.get("glyph", "")),
	}
