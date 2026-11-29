# Base human

The base human is the starting point for every later look. It has two parts.

- **Body (fixed):** head with jaw and chin, neck, torso, arms, hands, legs, feet, face, 22-bone rig (`rig.walker.humanoid`) and 7 animations. Do not change these for a new look.
- **Outfit (swappable):** the `OUTFIT` block at the top of `build_human.py`. `pieces` turns each piece on or off (`spiky_hair`, `shoulder_armor`, `cape`, `scarf`, `headband`, `bracers`). `colors` sets the color of each part (skin, hair, tunic, trousers, boots, belt, steel, cape).

The current outfit is the default. To try a look, set `OUTFIT_OFF=cape,scarf` (a list of pieces) before you run the script, or edit `OUTFIT`.

Build: `python3 art/human/build_human.py --fbx` (add `--render` for previews).
Sprites: `python3 -I art/godot2d/render_sprites.py human`. Keep the human palette in `render_sprites.py` in step with the outfit colors.
Sprite frame: 64 x 128 px, tall 1 x 2 tiles. See `art/godot2d/README.md`.

No named variants exist yet. Variants are parked.

Head scale: `HEAD_SCALE=1.3` (default). Hands have thumbs. Boots are brown with a toe cap.
