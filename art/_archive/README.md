# Archived art (set aside, not used by the game)

Moved here on 2026-11-29 at Ziyue's request, so a new sprite can start fresh. Nothing was deleted.
The folder has a `.gdignore` file, so Godot does not import or load anything in it.

- `sprites/human`, `sprites/wolf`, `sprites/hawk`: sheets, frames (`.tres`), scenes (`.tscn`), palette and meta files.
  The human has two sheets: the 1x1 remake (64 x 64 frames) and `human_sheet_tall.png` (the old 64 x 128 source).
- `sprites/_placeholder`: stand-in sheets drawn by `tools/make_placeholder_sprites.py`.
- `sprites/README.md`: the notes that went with them.
- `tools/make_placeholder_sprites.py` and `tools/make_human_1x1.py`: the scripts that built them. Their paths are
  relative to this folder now (`art/_archive/sprites/...`).

To bring a form back: move its folder to `sprites/` in the project root, and set its `scene` in
`data/prototype/m1_battle.json` (`forms`) to `res://sprites/<form>/<form>.tscn`.

The battle scene now draws a plain colored box for every unit (blue for the player, red for the enemy).
