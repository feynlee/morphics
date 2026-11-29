# Morphics

## Play the battle scene (M1 slice)
A top-down 2D battle on a 12 x 6 map. You play the human. You can morph into a wolf or a hawk.
One enemy (wolf, aggressive preset) fights you.

1. Install Godot 4.3 or newer (standard build, not .NET).
2. Open the Godot project manager and import `project.godot` from this folder.
3. Press F5. The main scene is `scenes/battle.tscn`.

| Key | Action |
|---|---|
| W A S D or arrows | Move |
| J or Space | Basic attack (hits the nearest enemy in range) |
| K, L, I | Skill 1, skill 2, ultimate of the current form |
| Q / F | Morph to the next / previous form (7 s cooldown, ring on the HUD) |
| E | Use the nearest item (barrel, spring) |
| 1 / 2 | Switch preset: aggressive / defensive |
| T | Auto mode: you follow the chosen preset |
| R | New battle with a new seed |

You can also set the seed: `godot --path . -- --seed=1234`.

How it works:
- All rules are data. The scene reads `data/battle_rules.json` (grid, start zones, item counts),
  `data/morph_rules.json` (morph cooldown), `data/presets/*.json`, `data/battle_options.json`,
  `data/battle_targets.json`, and the form and skill files. The scripts in `scripts/` only read them.
- `data/prototype/m1_battle.json` holds **placeholder** numbers that the design does not set yet
  (Health, Spirit, speed, ranges, item effects). Change the numbers there, not in code.
- A seed is made for each battle. The generator puts obstacles and items in columns 3 to 8
  and keeps a walkable path between the two start zones.
- Health and Spirit belong to the player. A morph does not change them. Skill cooldowns keep
  running per form while the form is off.

Not done yet in this slice: no skins, no multiplayer, one enemy only, no sound.
The sprites in `sprites/` are **placeholders** drawn by `tools/make_placeholder_sprites.py`
(see `sprites/README.md`). The scripts were checked for syntax only. See the PR for what was run.

A top-down 2D Windows game (Godot 4, sold on Steam) where players become different forms and skins.
Each form has its own look, skills, and abilities.

- Design: `docs/DESIGN.md`
- Style samples: `art/style_samples/`

## Game data
Forms, skills, and skins are plain engine-neutral JSON in `data/`.

```
pip install jsonschema
python tools/validate_data.py
python tools/build_market.py
```

Large binary assets use Git LFS (`git lfs install` first).
