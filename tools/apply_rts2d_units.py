"""Apply the first Tiny Swords presentation patch to the pinned upstream checkout.

Usage: py -3 tools/apply_rts2d_units.py
All anchors are verified before writes; repeat runs are harmless.
"""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
UNIT = ROOT / "scripts/core/unit.gd"
TARGET = ROOT / "scripts/visual/tiny_swords_unit.gd"
ADAPTER = "extends AnimatedSprite3D\n## Presentation only. No simulation, targeting or movement decisions.\nconst ROOT := \"res://assets/tiny_swords_local/Units/\"\nconst ROLES := {\n\t\"pawn\": [\"Pawn/Pawn_Idle.png\", \"Pawn/Pawn_Run.png\", \"Pawn/Pawn_Interact Hammer.png\"],\n\t\"warrior\": [\"Warrior/Warrior_Idle.png\", \"Warrior/Warrior_Run.png\", \"Warrior/Warrior_Attack1.png\"],\n\t\"archer\": [\"Archer/Archer_Idle.png\", \"Archer/Archer_Run.png\", \"Archer/Archer_Shoot.png\"],\n}\nconst ANIMS := [\"idle\", \"walk\", \"attack\"]\nstatic var _cache: Dictionary = {}\n\nstatic func make(role: String, team: int) -> AnimatedSprite3D:\n\tif not ROLES.has(role) or not [1, 2].has(team):\n\t\treturn null\n\tvar color_name: String = \"Blue\" if team == 1 else \"Red\"\n\tvar key: String = color_name + \"/\" + role\n\tvar frames: SpriteFrames = _cache.get(key) as SpriteFrames\n\tif frames == null:\n\t\tframes = SpriteFrames.new()\n\t\tframes.remove_animation(&\"default\")\n\t\tvar paths: Array = ROLES[role]\n\t\tfor i in range(ANIMS.size()):\n\t\t\tvar path: String = ROOT + color_name + \" Units/\" + String(paths[i])\n\t\t\tif not ResourceLoader.exists(path):\n\t\t\t\treturn null\n\t\t\tvar sheet: Texture2D = load(path) as Texture2D\n\t\t\tif sheet == null or sheet.get_height() != 192 or sheet.get_width() % 192 != 0:\n\t\t\t\treturn null\n\t\t\tvar anim: StringName = StringName(ANIMS[i])\n\t\t\tframes.add_animation(anim)\n\t\t\tframes.set_animation_speed(anim, 10.0)\n\t\t\tframes.set_animation_loop(anim, anim != &\"attack\")\n\t\t\tfor x in range(0, sheet.get_width(), 192):\n\t\t\t\tvar atlas := AtlasTexture.new()\n\t\t\t\tatlas.atlas = sheet\n\t\t\t\tatlas.region = Rect2(x, 0, 192, 192)\n\t\t\t\tatlas.filter_clip = true\n\t\t\t\tframes.add_frame(anim, atlas)\n\t\t_cache[key] = frames\n\tvar sprite := AnimatedSprite3D.new()\n\tsprite.name = \"TinySwordsVisual\"\n\tsprite.sprite_frames = frames\n\tsprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED\n\tsprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST\n\tsprite.shaded = false\n\tsprite.pixel_size = 0.022\n\tsprite.position.y = 0.9\n\tsprite.play(&\"idle\")\n\treturn sprite\n"
MARKER = "var _tiny_sprite: AnimatedSprite3D"

PATCHES = [
    ("var _anim_player: AnimationPlayer = null",
     'const TinySwordsUnit = preload("res://scripts/visual/tiny_swords_unit.gd")\n'
     'var _tiny_sprite: AnimatedSprite3D = null\n'
     'var _anim_player: AnimationPlayer = null'),
    ('\tadd_child(_visual_root)\n\n\tvar mounted: bool =',
     '\tadd_child(_visual_root)\n\n'
     '\t# Keep unrepresented heroes, cavalry and neutral units on upstream visuals.\n'
     '\tif not _headless():\n'
     '\t\tvar role: String = ""\n'
     '\t\tmatch data.archetype:\n'
     '\t\t\tFactionDB.ARCH_BUILDER: role = "pawn"\n'
     '\t\t\tFactionDB.ARCH_MELEE: role = "warrior"\n'
     '\t\t\tFactionDB.ARCH_RANGED: role = "archer"\n'
     '\t\tif not bool(data.get("mounted_visual", false)):\n'
     '\t\t\t_tiny_sprite = TinySwordsUnit.make(role, team)\n'
     '\t\tif _tiny_sprite != null:\n'
     '\t\t\t_visual_root.add_child(_tiny_sprite)\n'
     '\t\t\treturn\n\n\tvar mounted: bool ='),
    ('func _play_model_anim(logical: String, lock_seconds: float = 0.0) -> void:\n',
     'func _play_model_anim(logical: String, lock_seconds: float = 0.0) -> void:\n'
     '\tif _tiny_sprite != null:\n'
     '\t\tvar anim: StringName = StringName(logical)\n'
     '\t\tif _tiny_sprite.sprite_frames.has_animation(anim):\n'
     '\t\t\tif _tiny_sprite.animation != anim or not _tiny_sprite.is_playing():\n'
     '\t\t\t\t_tiny_sprite.play(anim)\n'
     '\t\t\tif lock_seconds > 0.0:\n'
     '\t\t\t\t_anim_locked_until = GameState.match_time + lock_seconds\n'
     '\t\treturn\n'),
    ('func _tick_model_anim() -> void:\n',
     'func _tick_model_anim() -> void:\n'
     '\tif _tiny_sprite != null:\n'
     '\t\tvar camera: Camera3D = get_viewport().get_camera_3d()\n'
     '\t\tif camera != null:\n'
     '\t\t\tvar facing: Vector3 = global_transform.basis.z\n'
     '\t\t\tvar side: float = facing.dot(camera.global_transform.basis.x)\n'
     '\t\t\tif absf(side) > 0.05:\n'
     '\t\t\t\t_tiny_sprite.flip_h = side < 0.0\n'
     '\t\tif GameState.match_time >= _anim_locked_until:\n'
     '\t\t\tif _is_actively_working():\n'
     '\t\t\t\t_play_model_anim("attack")\n'
     '\t\t\telif _tiny_sprite.animation != &"attack" or not _tiny_sprite.is_playing():\n'
     '\t\t\t\t_play_model_anim("walk" if velocity.length() > 0.4 else "idle")\n'
     '\t\treturn\n'),
    ('\tif _anim_player != null:\n\t\t_visual_root.position.y = 0.0',
     '\tif _anim_player != null or _tiny_sprite != null:\n\t\t_visual_root.position.y = 0.0'),
]

def transform(text):
    if MARKER in text:
        return text
    for old, new in PATCHES:
        count = text.count(old)
        if count != 1:
            raise ValueError(f"Expected one upstream anchor, got {count}: {old[:80]}")
        text = text.replace(old, new, 1)
    return text

def main():
    if not UNIT.is_file():
        sys.exit("Importe primeiro o Banners of the Eight com IMPORTAR_BASE.bat.")
    original = UNIT.read_text(encoding="utf-8")
    modified = transform(original)
    if TARGET.exists() and TARGET.read_text(encoding="utf-8") != ADAPTER:
        sys.exit("Adaptador existente foi modificado; nao sobrescrevendo.")
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(ADAPTER, encoding="utf-8", newline="\n")
    if modified != original:
        UNIT.write_text(modified, encoding="utf-8", newline="\n")
    print("Adaptador 2D aplicado. Importe os sprites e teste no Godot 4.6+.")

if __name__ == "__main__":
    main()
