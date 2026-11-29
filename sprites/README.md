# Sprites for the battle scene

The `.tres` and `.tscn` files come from `art/godot2d` on PR #1 (animation names `<clip>_<direction>`).
The `*_sheet.png` files here are **placeholders**. The real sheets are Git LFS files and could not be
fetched in the build container. `tools/make_placeholder_sprites.py` draws simple figures into the same
frame layout, so a real sheet is a drop-in replacement.

To use the real art: copy `art/godot2d/<form>/<form>_sheet.png` from PR #1 over the file here.
Placeholder PNGs in this folder are kept out of LFS (see `.gitattributes`).
