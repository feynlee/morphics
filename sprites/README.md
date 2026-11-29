# Sprites for the battle scene

The `.tres` and `.tscn` files come from `art/godot2d` on PR #1 (animation names `<clip>_<direction>`).
The frames files read `res://sprites/<form>/<form>_sheet.png`.

- The **real** sheets are Git LFS files on PR #1 (`art/godot2d/<form>/<form>_sheet.png`).
  Copy them to `sprites/<form>/<form>_sheet.png`. PNGs in `sprites/` are kept out of LFS (see `.gitattributes`).
- `sprites/_placeholder/<form>_sheet.png` are stand-in sheets drawn by `tools/make_placeholder_sprites.py`
  in the same frame layout. They are **fallbacks only**. If a real sheet is missing, copy the stand-in
  to `sprites/<form>/<form>_sheet.png`.

Per form: human 64 x 64 (1x1, 30 degree camera; remade from the old 64 x 128 sheet `human_sheet_tall.png` by `tools/make_human_1x1.py`), wolf and hawk 96 x 96 (45 degree camera). Note (2026-11-29): every unit is 1x1 on the grid. The sprite size is art scale only and does not change tiles.
Each form has a `sprite_scale` in `data/prototype/m1_battle.json`.
