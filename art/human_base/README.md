# Human base (modular, 64 x 64)

Made from `reference/human_base_reference.png` by `tools/make_human_base.py`. Check it with
`python3 tools/check_human_base.py`.

- **Frame:** 64 x 64 per view. The figure is 59 px tall (rows 3 to 61). Hard pixel edges, no blending.
- **Views:** `front`, `side` (faces right), `back`. All three have the same height and the same feet row.
- **Palette:** one shared palette of 32 visible colors plus index 0 (transparent), in `palette.json`.
  The base body uses slots 1 to 12 (outline, skin ramp, eyes). Slots 13 to 32 are reserved:
  hair (4), clothing (4), armor (4), leather and wood (3), gold (3), accent red (2).
  A skin is a file with the same slot names and new colors.
- **Outline:** 1 px dark (slot 1) on the outer edge of the figure.
- **Layers** (`layers/<layer>/<view>.png`, bottom to top): `body`, `hair`, `clothing`, `armor`, `weapons`,
  `accessories`. Every layer is a 64 x 64 indexed PNG on the same grid. Only `body` has pixels now. The other
  layers are empty templates. The body never changes when equipment is added. Equipment layers must not use
  the body slots.
- **Game:** `human_base_sheet.png` is the composite of the layers (down, right, up, left). `human_base.tres`
  and `human_base.tscn` give idle in 8 directions (the diagonals use the side views). To add equipment, draw it
  on its layer, then run `python3 tools/make_human_base.py` to rebuild the sheet.

Not made yet: walk, attack, hit and death animations; hair, clothes, armor, weapons and accessories.
