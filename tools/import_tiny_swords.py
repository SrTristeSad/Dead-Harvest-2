"""Import the user's licensed Tiny Swords Free Pack locally (Python 3)."""
import argparse
import pathlib
import shutil
import subprocess
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DEST = ROOT / "assets" / "tiny_swords_local"
PREFIX = "Tiny Swords (Free Pack)/"
GROUPS = {"Units", "Buildings", "Terrain", "UI Elements", "Particle FX"}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=pathlib.Path)
    args = parser.parse_args()
    with zipfile.ZipFile(args.zip) as archive:
        entries = []
        for item in archive.infolist():
            if item.is_dir() or not item.filename.startswith(PREFIX):
                continue
            rel = pathlib.PurePosixPath(item.filename[len(PREFIX):])
            if not rel.parts or rel.parts[0] not in GROUPS or any(p.startswith(".") or ":" in p or "\\" in p for p in rel.parts):
                continue
            if rel.suffix.lower() not in {".png", ".aseprite"}:
                continue
            entries.append((item, rel))
        names = {str(rel) for _, rel in entries}
        required = {"Units/Blue Units/Warrior/Warrior_Idle.png", "Units/Blue Units/Pawn/Pawn_Run.png", "Buildings/Blue Buildings/Castle.png", "Terrain/Tileset/Tilemap_color1.png"}
        if not required <= names:
            raise SystemExit("ZIP incompatível: arquivos de referência ausentes.")
        if (ROOT / ".git").exists():
            exclude = ROOT / ".git" / "info" / "exclude"
            exclude.parent.mkdir(parents=True, exist_ok=True)
            rule = "/assets/tiny_swords_local/"
            previous = exclude.read_text(encoding="utf-8") if exclude.exists() else ""
            if rule not in previous.splitlines():
                with exclude.open("a", encoding="utf-8") as stream:
                    stream.write("\n" + rule + "\n")
            subprocess.run(["git", "check-ignore", "-q", str(DEST / "test.png")], cwd=ROOT, check=True)
            tracked = subprocess.check_output(["git", "ls-files", "--", "assets/tiny_swords_local"], cwd=ROOT, text=True)
            if tracked.strip():
                raise SystemExit("Há assets rastreados pelo Git. Interrompido.")
        for item, rel in entries:
            target = DEST.joinpath(*rel.parts)
            target.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(item) as source, target.open("wb") as output:
                shutil.copyfileobj(source, output)
    print(f"{len(entries)} arquivos importados localmente em {DEST}.")
    print("Não publique a pasta de assets no GitHub.")

if __name__ == "__main__":
    main()
