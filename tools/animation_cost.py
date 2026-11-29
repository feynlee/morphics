#!/usr/bin/env python3
"""Print the sprite-frame cost of the animation set for each body type (subcategory).

Cost = frames per facing x number of unique facings (data/animations.json).
Reads data/animations.json and data/body_type_abilities.json. Prints a Markdown table.
Frame counts are proposals, so the numbers are estimates.
"""
import json
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"


def main():
    an = json.loads((DATA / "animations.json").read_text())
    ab = json.loads((DATA / "body_type_abilities.json").read_text())
    facings = len(an["facings"]["unique"])
    shared = [a for a in an["animations"] if a["scope"] == "shared"]
    shared_frames = sum(a["frames"] for a in shared) * facings
    ability_anim = {a["id"]: a["animation"] for a in ab["abilities"]}
    print(f"Shared animations: {len(shared)}, {shared_frames} frames (x{facings} facings included).")
    print()
    print("| Body type | Specific animations | Specific frames | Total animations | Total frames |")
    print("|---|---|---|---|---|")
    for entry in ab["body_types"]:
        spec = [a for a in an["animations"] if a["scope"] == "specific" and entry["base"] in a.get("body_types", [])]
        spec_frames = sum(a["frames"] for a in spec) * facings
        print(f"| `{entry['base']}` | {len(spec)} | {spec_frames} | {len(shared) + len(spec)} | {shared_frames + spec_frames} |")


if __name__ == "__main__":
    main()
