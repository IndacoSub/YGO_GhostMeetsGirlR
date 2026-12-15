#!/usr/bin/env python3
"""Import the v1 classic campaign into editable Godot scenario data."""
import argparse
import json
from pathlib import Path
import shlex

PROJECT = Path(__file__).resolve().parents[1]
CLASSIC = PROJECT.parent / "data"
RANKS = {
    "OboroGurumatheWheeledMayakashi": 0,
    "TsuchigumothePoisonousMayakashi": 1,
    "TengutheWingedMayakashi": 2,
    "YokotheGracefulMayakashi": 3,
    "GashadokurotheSkeletalMayakashi": 4,
    "YukiOnnatheIceMayakashi": 5,
    "YukiOnnatheAbsoluteZeroMayakashi": 5,
}
MUSIC = ("shiranui", "shiranui", "mayakashi", "shiranui", "festival",
         "mayakashi", "shiranui", "alliance", "alliance", "alliance")
LOCATIONS = ("Santuario Shiranui", "Cerchio di Samsara", "Il sigillo infranto",
             "Mizunose", "Il fiume delle lanterne", "Il memoriale dei Mayakashi",
             "Le rovine del santuario", "Il varco di ghiaccio", "La soglia",
             "Il mondo della notte eterna")


def fields(names, values):
    return dict(zip(names.split(), values, strict=True))


def parse(path: Path, number: int) -> dict:
    chapter = {
        "id": f"chapter{number:02}", "number": number, "location": LOCATIONS[number - 1],
        "music": MUSIC[number - 1], "terrain": {}, "rows": [], "weapons": {},
        "abilities": {}, "units": [], "dialogues": [], "lessons": [],
        "reinforcements": {}, "protect": [], "resonance": False, "phase_hp": 0,
    }
    unit_by_id = {}
    dialogue = None
    pending_scene = None
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        try:
            tokens = shlex.split(line, comments=True)
            if not tokens:
                continue
            key, *args = tokens
            match key:
                case "eldoria" | "end":
                    pass
                case "title":
                    chapter[key] = args[0].partition(" - ")[2]
                case "era" | "light" | "objective":
                    chapter[key] = args[0]
                case "resonance" | "phase_hp":
                    chapter[key] = int(args[0])
                case "rules":
                    hero, boss, seed, turn_limit = args
                    chapter.update(hero=hero, boss=boss, seed=int(seed), turn_limit=int(turn_limit))
                case "mission":
                    mission, *params = args
                    x, y, radius, count = map(int, params)
                    chapter.update(objective=mission, goal=[x, y], goal_radius=radius, goal_count=count)
                case "row":
                    chapter["rows"].append(args[0])
                case "terrain":
                    symbol, name, *stats = args
                    chapter[key][symbol] = {"name": name, **fields("cost defense evasion blocks_sight", map(int, stats))}
                case "weapon":
                    ident, name, *stats, kind = args
                    chapter["weapons"][ident] = {"name": name, "kind": kind, **fields("power hit crit min_range max_range", map(int, stats))}
                case "ability":
                    ident, name, effect, *stats = args
                    if effect == "heal" and name == "Purificazione":
                        name = "Cura spirituale"
                    chapter["abilities"][ident] = {"name": name, "effect": effect, **fields("power range mana radius duration", map(int, stats))}
                case "unit":
                    ident, name, role, side, x, y, *stats, weapon, ability, profile = args
                    unit = {
                        "id": ident, "name": name, "role": role, "side": side, "pos": [int(x), int(y)],
                        "weapon": weapon, "ability": ability, "profile": profile, "rank": -1,
                        **fields("max_hp strength defense speed move max_mana potions", map(int, stats)),
                    }
                    unit_by_id[ident] = unit
                    chapter["units"].append(unit)
                case "art":
                    ident, legacy_art = args
                    unit_by_id[ident]["rank"] = RANKS.get(legacy_art, -1)
                case "tradition" | "form_name":
                    unit_by_id[args[0]][key] = args[1]
                case "form":
                    ident, legacy_art, ability = args
                    unit_by_id[ident].update(form_ability=ability, form_rank=RANKS.get(legacy_art, -1))
                case "protect":
                    chapter[key].append(args[0])
                case "reinforcement":
                    chapter["reinforcements"][args[0]] = int(args[1])
                case "lesson":
                    side, action, actor, target, x, y, hint = args
                    chapter["lessons"].append(dict(side=side, action=action, actor=actor, target=target,
                                                   pos=[int(x), int(y)], hint=hint.replace("Purificazione", "Cura spirituale")))
                case "dialogue":
                    ident, event, subject, threshold, flag, value = args
                    dialogue = dict(id=ident, event=event, subject=subject, threshold=int(threshold),
                                    flag=flag, value=int(value), lines=[], choices=[])
                    chapter["dialogues"].append(dialogue)
                case "say":
                    speaker, text = args
                    line_data = dict(speaker=speaker, text=text)
                    if pending_scene:
                        line_data["scene"] = pending_scene
                        pending_scene = None
                    dialogue["lines"].append(line_data)
                case "scene":
                    pending_scene = args[2]
                case "choice":
                    label, flag, value = args
                    dialogue["choices"].append(dict(label=label, flag=flag, value=int(value)))
                case "enddialogue":
                    dialogue = None
                case _:
                    raise ValueError(f"unknown directive {key!r}")
        except (ValueError, KeyError, TypeError) as error:
            raise ValueError(f"{path}:{line_number}: {error}") from error
    # Copy the old scenarios once. Gameplay additions belong to remake data.
    return chapter


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="empty destination for the classic import")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for number, name in enumerate((CLASSIC / "campaign.txt").read_text().split(), 1):
        chapter = parse(CLASSIC / name, number)
        destination = args.output / f"{chapter['id']}.json"
        with destination.open("x", encoding="utf-8") as file:
            file.write(json.dumps(chapter, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
