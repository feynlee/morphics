# Morphics

## Play the battle scene (M1 slice)
A top-down 2D battle on a 12 x 6 map. You are the human. You can morph into a wolf or a hawk.
One enemy (wolf, aggressive preset) fights you. A window opens first: Start, or Modify (the preset builder).

The fight is turn based. Fighters act in initiative order, one turn each, in rounds. The fight plays
by itself. It never waits for you. On its turn a unit moves toward the target of its next action only
until the target is in range, then acts. Tiles per turn = floor(speed / 5). You can change the preset
or morph during the fight. The change starts at your next turn.

1. Install Godot 4.3 or newer (standard build, not .NET).
2. Open the Godot project manager and import `project.godot` from this folder.
3. Press F5. The main scene is `scenes/battle.tscn`.

| Key | Action |
|---|---|
| Enter / M (window) | Start / Modify |
| Q / F | Morph to the next / previous form (instant, once per round) |
| 1 - 4 | Queue a preset: aggressive, defensive, kite, support |
| M (in the fight) | Open the preset builder. The fight goes on. |
| G | Grid debug overlay |
| R | New battle with a new seed |

You can also set the seed: `godot --path . -- --seed=1234`.

How it works:
- All rules are data. The scene reads `data/battle_rules.json` (grid, start zones, item counts),
  `data/morph_rules.json` (morph cooldown), `data/presets/*.json`, `data/battle_options.json`,
  `data/battle_targets.json`, and the form and skill files. The scripts in `scripts/` only read them.
- `data/prototype/m1_battle.json` holds **placeholder** numbers that the design does not set yet
  (Health, Spirit, speed, ranges, item effects). Change the numbers there, not in code.
- A seed is made for each battle. The generator puts up to 4 obstacles and the items in columns 3 to 8
  and keeps a walkable path between the two start zones.
- Health and Spirit belong to the player. A morph does not change them. Skill cooldowns keep
  running per form while the form is off.

Not done yet in this slice: no skins, no multiplayer, one enemy only, no sound.
The old sprites were moved to `art/_archive/` (see its README). The human uses the new modular base in
`art/human_base/` (see its README). Other forms are drawn as plain colored boxes until art is added. The scripts were checked by headless tests only. See the PR for what was run.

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
