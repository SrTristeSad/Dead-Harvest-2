"""Apply the building sprites and orthographic camera to the pinned upstream.
No simulation changes. Missing assets keep the upstream fallback.
"""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
ADAPTER_PATH = ROOT / "scripts/visual/tiny_swords_building.gd"
ADAPTER = "extends RefCounted\n## Pure presentation. Width follows the existing collision footprint.\nconst ROOT := \"res://assets/tiny_swords_local/Buildings/\"\n# Filename, visible width, bottom edge of the artwork in pixels.\nconst MODELS := {\n\t&\"keep\": [\"Castle.png\", 312, 249],\n\t&\"barracks\": [\"Barracks.png\", 184, 245],\n\t&\"archery\": [\"Archery.png\", 183, 240],\n\t&\"tower\": [\"Tower.png\", 120, 230],\n\t&\"farm\": [\"House1.png\", 112, 173],\n}\n\nstatic func make(role: StringName, team: int, footprint: Vector2) -> Sprite3D:\n\tif not MODELS.has(role) or not [1, 2].has(team):\n\t\treturn null\n\tvar entry: Array = MODELS[role]\n\tvar color_name: String = \"Blue\" if team == 1 else \"Red\"\n\tvar path: String = ROOT + color_name + \" Buildings/\" + String(entry[0])\n\tif not ResourceLoader.exists(path):\n\t\treturn null\n\tvar tex: Texture2D = load(path) as Texture2D\n\tif tex == null:\n\t\treturn null\n\tvar sprite := Sprite3D.new()\n\tsprite.name = \"TinySwordsBuilding\"\n\tsprite.texture = tex\n\tsprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED\n\tsprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST\n\tsprite.shaded = false\n\tsprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD\n\tsprite.pixel_size = maxf(footprint.x, footprint.y) * 1.12 / float(entry[1])\n\t# Align the artwork's bottom to the existing world-space footprint center.\n\tsprite.offset = Vector2(0.0, float(tex.get_height()) * 0.5 - float(entry[2]))\n\tsprite.position.y = 0.12\n\treturn sprite\n"
PATCHES = [
    ("scripts/core/building.gd", "const TinySwordsBuilding = preload", [["var _mesh: MeshInstance3D","const TinySwordsBuilding = preload(\"res://scripts/visual/tiny_swords_building.gd\")\nvar _tiny_building: Sprite3D = null\nvar _mesh: MeshInstance3D"],["\tvar fac: Dictionary = FactionDB.faction_for_team(team)\n\tvar base_color: Color =","\t_tiny_building = null\n\tif DisplayServer.get_name().to_lower() != \"headless\":\n\t\tvar sprite_role: StringName = FactionDB.base_producer_for(building_id)\n\t\t_tiny_building = TinySwordsBuilding.make(sprite_role, team, fp)\n\t\tif _tiny_building != null:\n\t\t\t_visual_root.add_child(_tiny_building)\n\t\t\t_apply_construction_look(under_construction or upgrading_producer)\n\t\t\treturn\n\n\tvar fac: Dictionary = FactionDB.faction_for_team(team)\n\tvar base_color: Color ="],["func _apply_construction_look(active: bool) -> void:\n","func _apply_construction_look(active: bool) -> void:\n\tif is_instance_valid(_tiny_building):\n\t\t_tiny_building.modulate = Color(0.66, 0.66, 0.66, 1.0) if active else Color.WHITE\n"]]),
    ("scripts/camera/rts_camera.gd", "@export var sprite_view: bool", [["var _spring: SpringArm3D","@export var sprite_view: bool = true\n\nvar _spring: SpringArm3D"],["\t_cam.fov = 55.0\n","\t_cam.fov = 55.0\n\tif sprite_view:\n\t\t_cam.projection = Camera3D.PROJECTION_ORTHOGONAL\n\t\t_cam.size = _zoom * 1.04\n"],["\tif _spring != null:\n\t\t_spring.spring_length = _zoom","\tif _spring != null:\n\t\t_spring.spring_length = _zoom\n\tif is_instance_valid(_cam) and sprite_view:\n\t\t_cam.size = _zoom * 1.04"],["func _handle_key_rotate(delta: float) -> void:\n","func _handle_key_rotate(delta: float) -> void:\n\tif sprite_view:\n\t\treturn\n"],["\t\tif _rotating:\n\t\t\t_yaw -= event.relative.x * rotate_speed","\t\tif _rotating and not sprite_view:\n\t\t\t_yaw -= event.relative.x * rotate_speed"]]),
]

def transform(text, marker, replacements):
    if marker in text:
        return text
    for old, new in replacements:
        if text.count(old) != 1:
            raise ValueError("Upstream anchor mismatch: " + repr(old[:100]))
        text = text.replace(old, new, 1)
    return text

def main():
    staged = []
    for relative, marker, replacements in PATCHES:
        path = ROOT / relative
        if not path.is_file():
            sys.exit("Importe primeiro a base original.")
        original = path.read_text(encoding="utf-8")
        staged.append((path, transform(original, marker, replacements)))
    if ADAPTER_PATH.exists() and ADAPTER_PATH.read_text(encoding="utf-8") != ADAPTER:
        sys.exit("Adaptador local modificado; nao sobrescrevendo.")
    ADAPTER_PATH.parent.mkdir(parents=True, exist_ok=True)
    ADAPTER_PATH.write_text(ADAPTER, encoding="utf-8")
    for path, text in staged:
        path.write_text(text, encoding="utf-8")
    print("Construcoes e camera ortografica aplicadas.")

if __name__ == "__main__":
    main()
