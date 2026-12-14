extends RefCounted
## Presentation settings only. No match/save/network state is modified.
const LIGHTWEIGHT_SETTING := "rts2d/visuals/lightweight"


static func lightweight() -> bool:
	return bool(ProjectSettings.get_setting(LIGHTWEIGHT_SETTING, true))


static func imported_models_enabled() -> bool:
	return not lightweight() and bool(ProjectSettings.get_setting("filesystem/import/blender/enabled", true))


static func shadows_enabled() -> bool:
	return not lightweight()


static func hdr_sky_enabled() -> bool:
	return not lightweight()
