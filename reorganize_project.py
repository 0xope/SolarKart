#!/usr/bin/env python3
"""
Solar Kart - project cleanup + reorganisation (one-time).

What it does
  1. DELETES dead files (old Neon track, old main menu, test scenes/scripts, the two
     huge unused track models + textures, unused prop renders).
  2. MOVES design mockups and old kart models OUT of the Godot project
     (to <repo>/design/mockups and <repo>/archive/old-karts) - still in git.
  3. MOVES scripts into feature folders, kart/race scenes into their own folders,
     renames Assets/enviroment -> Assets/Environment, Assets/kart -> Assets/Karts.
  4. REWRITES every res:// path in scripts, scenes, resources and .import files.
  5. Deletes the .godot cache (Godot rebuilds it on the next start).
  6. CHECKS that no res:// path points at a missing file.

How to run (from the repo root, the folder that contains "solar-kart"):
  1. Close Godot.  Commit everything first (so you can undo with: git reset --hard).
  2. python reorganize_project.py            -> dry run: shows the plan, changes nothing
  3. python reorganize_project.py --apply    -> does it
  4. Open the project in Godot (first start re-imports, takes a minute), press F5.

Track scenes (Game/Scenes/*Track.tscn) are NOT moved on purpose: saved records
use their paths as keys. They move later together with a save migration.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

# ------------------------------------------------------------------ plan
DELETE_FILES = [
    # old Neon track (replaced by Downtown); thumb_neon.png stays, TrackScreen.tscn still lists it
    "Game/Scenes/NeonTrack.tscn",
    # old main menu (replaced by MenuFlow)
    "Game/Scenes/MainMenu.tscn",
    "Game/Scripts/MainMenu.gd",
    # test / one-off tools
    "Game/Scenes/TestMatch.tscn",
    "Game/Scenes/TestTrack.tscn",
    "Game/Scripts/_ComprehensiveTest.gd",
    "Game/Scripts/_FindSlices.gd",
]
DELETE_DIRS = [
    "Game/Scenes/Props/Neon",
    "Game/Assets/enviroment/Neon",
    "Game/Assets/enviroment/Tracks/NeonHarbor",
    "Game/Assets/enviroment/Props/Isometric",     # unused prop renders
    "Game/Assets/enviroment/Props/Top",
]
# (folder, regex on file name) -> unused track1/track2 models + their textures
DELETE_PATTERNS = [
    ("Game/Assets/enviroment/Tracks", r"^track[12](\.|_)"),
]
# project file -> destination folder OUTSIDE the project (relative to repo root)
MOVE_OUT = [
    ("Game/Assets/GUI/Screens/Garage.png", "design/mockups"),
    ("Game/Assets/GUI/Screens/HUD.png", "design/mockups"),
    ("Game/Assets/GUI/Screens/HowToPlay.png", "design/mockups"),
    ("Game/Assets/GUI/Screens/Menu.png", "design/mockups"),
    ("Game/Assets/GUI/Screens/RaceMode.png", "design/mockups"),
    ("Game/Assets/GUI/Screens/Shop.png", "design/mockups"),
    ("Game/Assets/GUI/Screens/Solar Kart Tropical Leaderboard.png", "design/mockups"),
    ("Game/Assets/GUI/Screens/Wallet.png", "design/mockups"),
    ("Game/Assets/GUI/Components/GUIBG.png", "design/mockups"),
    ("Game/Assets/GUI/Components/HUD/ProfileBadge.png", "design/mockups"),
    ("Game/Assets/kart/cartoonish_go-kart.glb", "archive/old-karts"),
    ("Game/Assets/kart/cartoonish_go-kart_0.png", "archive/old-karts"),
    ("Game/Assets/kart/cartoonish_go-kart_1.png", "archive/old-karts"),
    ("Game/Assets/kart/cartoonish_go-kart_2.png", "archive/old-karts"),
    ("Game/Assets/kart/cartoonish_go-kart_3.png", "archive/old-karts"),
    ("Game/Assets/kart/go_kart.glb", "archive/old-karts"),
    ("Game/Assets/kart/kart.glb", "archive/old-karts"),
    ("Game/Assets/kart/kart_0.png", "archive/old-karts"),
    ("Game/Assets/kart/kart_1.png", "archive/old-karts"),
]

# scripts -> feature folders
_S = "Game/Scripts/"
FILE_MOVES = {}
for name in ["GameSession", "SafeSave", "Haptics"]:
    FILE_MOVES[f"{_S}{name}.gd"] = f"{_S}Core/{name}.gd"
for name in ["GameSettings", "PlayerData", "WebBridge"]:
    FILE_MOVES[f"{_S}Menus/{name}.gd"] = f"{_S}Core/{name}.gd"
FILE_MOVES[f"{_S}ArcadeAudio.gd"] = f"{_S}Audio/ArcadeAudio.gd"
for name in ["PlayerKart", "BotKart", "NitroController", "NitroEffect", "ThirdPersonCamera"]:
    FILE_MOVES[f"{_S}{name}.gd"] = f"{_S}Kart/{name}.gd"
FILE_MOVES[f"{_S}Menus/KartStyler.gd"] = f"{_S}Kart/KartStyler.gd"
for name in ["RaceManager", "RaceHUD", "RaceHUDExtras", "RaceFinishScreen", "PauseMenu", "TouchControls",
             "Checkpoint", "Collectible", "HazardZone", "Obstacle"]:
    FILE_MOVES[f"{_S}{name}.gd"] = f"{_S}Race/{name}.gd"
for name in ["TrackPath", "TrackRaceData", "RoadSurface", "TropicalWorld"]:
    FILE_MOVES[f"{_S}{name}.gd"] = f"{_S}Track/{name}.gd"
for name in ["FreeRaceData", "FreeRaceDirector", "BotDirector"]:
    FILE_MOVES[f"{_S}{name}.gd"] = f"{_S}FreeRace/{name}.gd"
# scenes (track scenes stay where they are, see the note at the top)
for name in ["PlayerKart", "BotKart", "ThirdPersonCamera"]:
    FILE_MOVES[f"Game/Scenes/{name}.tscn"] = f"Game/Scenes/Kart/{name}.tscn"
FILE_MOVES["Game/Scenes/RaceHUD.tscn"] = "Game/Scenes/Race/RaceHUD.tscn"
FILE_MOVES["Game/Scenes/UI/PauseMenu.tscn"] = "Game/Scenes/Race/PauseMenu.tscn"
FILE_MOVES["Game/Scenes/UI/TouchControls.tscn"] = "Game/Scenes/Race/TouchControls.tscn"
FILE_MOVES["Game/Assets/GUI/Components/Logo.png"] = "Game/UI/Logo.png"

DIR_MOVES = {
    "Game/Assets/enviroment": "Game/Assets/Environment",
    "Game/Assets/kart": "Game/Assets/Karts",
    "Game/Assets/GUI/HUD": "Game/UI/HUD",
}
# folders removed at the end when they ended up empty
CLEAN_IF_EMPTY = ["Game/Scenes/UI", "Game/Assets/GUI/Screens", "Game/Assets/GUI/Components/HUD",
                  "Game/Assets/GUI/Components", "Game/Assets/GUI", "Game/Assets/audio",
                  "Game/Assets/fonts", "Game/Scenes/GUI/Screens", "Game/Scenes/GUI"]

TEXT_EXT = {".gd", ".tscn", ".tres", ".import", ".godot", ".cfg", ".md", ".gdshader", ".json", ".txt"}
SKIP_DIRS = {".git", ".godot", ".devin", ".idea", ".vscode"}
SIDECARS = (".import", ".uid")


# ------------------------------------------------------------------ helpers
def find_roots(here: Path):
    proj = here / "solar-kart"
    if (proj / "project.godot").exists():
        return here, proj
    if (here / "project.godot").exists():
        return here.parent, here
    sys.exit("Can't find project.godot. Run this from the folder that contains 'solar-kart'.")


def with_sidecars(p: Path):
    yield p
    for s in SIDECARS:
        q = Path(str(p) + s)
        if q.exists():
            yield q


def mapping_pairs():
    """Old path -> new path (relative, forward slashes), longest first."""
    pairs = dict(FILE_MOVES)
    for old, new in DIR_MOVES.items():
        pairs[old.rstrip("/") + "/"] = new.rstrip("/") + "/"
    return sorted(pairs.items(), key=lambda kv: -len(kv[0]))


def rewrite_text(text: str, pairs) -> str:
    for old, new in pairs:
        if old in text:
            text = text.replace(old, new)
    return text


def iter_text_files(proj: Path):
    for dirpath, dirnames, filenames in os.walk(proj):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for fn in filenames:
            if Path(fn).suffix.lower() in TEXT_EXT:
                yield Path(dirpath) / fn


def rel(p: Path, base: Path) -> str:
    return p.relative_to(base).as_posix()


# ------------------------------------------------------------------ steps
class Runner:
    def __init__(self, repo: Path, proj: Path, apply: bool):
        self.repo, self.proj, self.apply = repo, proj, apply
        self.log = []

    def say(self, msg):
        print(msg)

    def delete_path(self, p: Path):
        self.say(f"  delete   {rel(p, self.proj)}")
        if self.apply:
            if p.is_dir():
                shutil.rmtree(p)
            else:
                p.unlink()

    def move_file(self, src: Path, dst: Path, label="move"):
        self.say(f"  {label:8s} {rel(src, self.proj) if src.is_relative_to(self.proj) else src}  ->  "
                 f"{rel(dst, self.proj) if dst.is_relative_to(self.proj) else rel(dst, self.repo)}")
        if self.apply:
            dst.parent.mkdir(parents=True, exist_ok=True)
            if dst.exists():
                sys.exit(f"STOP: {dst} already exists.")
            shutil.move(str(src), str(dst))

    # 1
    def step_delete(self):
        self.say("\n[1] Delete dead files")
        n = 0
        for r in DELETE_FILES:
            p = self.proj / r
            for q in with_sidecars(p):
                if q.exists():
                    self.delete_path(q); n += 1
        for r in DELETE_DIRS:
            p = self.proj / r
            if p.is_dir():
                self.delete_path(p); n += 1
            for s in SIDECARS:
                q = Path(str(p) + s)
                if q.exists():
                    self.delete_path(q)
        for folder, pat in DELETE_PATTERNS:
            d = self.proj / folder
            if d.is_dir():
                rx = re.compile(pat)
                for f in sorted(d.iterdir()):
                    if f.is_file() and rx.search(f.name):
                        self.delete_path(f); n += 1
        self.say(f"  ({n} items)")

    # 2
    def step_move_out(self):
        self.say("\n[2] Move mockups + old karts out of the Godot project")
        for r, dest in MOVE_OUT:
            p = self.proj / r
            if not p.exists():
                continue
            self.move_file(p, self.repo / dest / p.name, "move-out")
            for s in SIDECARS:
                q = Path(str(p) + s)
                if q.exists():
                    self.delete_path(q)       # import data stays behind (not needed outside the project)

    # 3
    def step_moves(self):
        self.say("\n[3] Reorganise folders")
        for old, new in FILE_MOVES.items():
            p = self.proj / old
            if not p.exists():
                print(f"  (skip, not found) {old}")
                continue
            for q in with_sidecars(p):
                suffix = q.name[len(p.name):]
                self.move_file(q, self.proj / (new + suffix))
        for old, new in DIR_MOVES.items():
            p = self.proj / old
            if p.is_dir():
                self.move_file(p, self.proj / new, "move-dir")
            else:
                print(f"  (skip, not found) {old}/")

    # 4
    def step_rewrite(self):
        self.say("\n[4] Rewrite paths inside scripts / scenes / resources")
        pairs = mapping_pairs()
        changed = 0
        for f in iter_text_files(self.proj):
            try:
                text = f.read_text(encoding="utf-8")
            except (UnicodeDecodeError, OSError):
                continue
            new = rewrite_text(text, pairs)
            if new != text:
                changed += 1
                if self.apply:
                    f.write_text(new, encoding="utf-8", newline="")
        self.say(f"  {changed} files {'rewritten' if self.apply else 'would be rewritten'}")

    # 5
    def step_cleanup(self):
        self.say("\n[5] Tidy up")
        for r in CLEAN_IF_EMPTY:
            p = self.proj / r
            if p.is_dir() and not any(p.iterdir()):
                self.say(f"  rmdir    {r}")
                if self.apply:
                    p.rmdir()
            elif p.is_dir():
                # only sidecar-free leftovers count as empty
                left = [x for x in p.iterdir()]
                self.say(f"  (kept, not empty) {r}: {[x.name for x in left][:4]}")
        cache = self.proj / ".godot"
        if cache.is_dir():
            self.say("  delete   .godot/  (cache; Godot rebuilds it)")
            if self.apply:
                shutil.rmtree(cache, ignore_errors=True)
        for r, readme in [("design/mockups", "Design mockups (reference only, not used by the game)."),
                          ("archive/old-karts", "Old kart models kept for later (not used by the game).")]:
            d = self.repo / r
            if self.apply and d.is_dir():
                (d / "README.txt").write_text(readme + "\n", encoding="utf-8")

    # 6
    def step_verify(self):
        self.say("\n[6] Check every res:// path")
        rx = re.compile(r'res://[^\s"\'\)\],;<>|]+')
        bad = []
        total = 0
        for f in iter_text_files(self.proj):
            if f.suffix == ".md":
                continue
            try:
                text = f.read_text(encoding="utf-8")
            except (UnicodeDecodeError, OSError):
                continue
            for m in rx.findall(text):
                ref = m.rstrip(".:")
                if any(c in ref for c in "%{*$") or ref.startswith("res://.godot") or ref == "res://":
                    continue
                total += 1
                if not (self.proj / ref[len("res://"):]).exists():
                    bad.append((rel(f, self.proj), ref))
        if bad:
            self.say(f"  {len(bad)} paths point at missing files:")
            seen = set()
            for f, ref in bad:
                if (f, ref) in seen:
                    continue
                seen.add((f, ref))
                self.say(f"    {f}: {ref}")
        else:
            self.say(f"  all {total} paths OK")
        return bad


def git_dirty(repo: Path) -> bool:
    try:
        out = subprocess.run(["git", "status", "--porcelain"], cwd=repo, capture_output=True, text=True, check=True)
        return bool(out.stdout.strip())
    except (OSError, subprocess.CalledProcessError):
        return False


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--apply", action="store_true", help="really do it (default is a dry run)")
    ap.add_argument("--force", action="store_true", help="run even if git has uncommitted changes")
    ap.add_argument("--root", default=None, help="repo folder (default: where this script is)")
    args = ap.parse_args()

    here = Path(args.root).resolve() if args.root else Path(__file__).resolve().parent
    repo, proj = find_roots(here)
    print(f"Repo:    {repo}\nProject: {proj}\nMode:    {'APPLY' if args.apply else 'DRY RUN (nothing is changed)'}")
    if args.apply and not args.force and git_dirty(repo):
        sys.exit("\nSTOP: git has uncommitted changes. Commit them first (so you can undo), "
                 "or run again with --force.")
    r = Runner(repo, proj, args.apply)
    r.step_delete()
    r.step_move_out()
    r.step_moves()
    r.step_rewrite()
    r.step_cleanup()
    bad = r.step_verify() if args.apply else []
    if args.apply:
        print("\nDone. Open the project in Godot (first start re-imports), then press F5." if not bad else
              "\nDone, but some paths above are missing - send them to Claude.")
    else:
        print("\nDry run only. Run again with --apply to do it.")


if __name__ == "__main__":
    main()
