# 2D Godot sprites (side view)

Made from the 3D rigs and clips in `art/human`, `art/wolf` and `art/hawk`. Same shapes, colors and clips as the 3D version.
Render: `python3 -I art/godot2d/render_sprites.py human|wolf|hawk` from the repo root. It needs the 3D `.blend` files in `art/*/out/`.

Each form folder holds:
- `<form>_sheet.png`: one row per clip, one column per frame. Transparent, dark outline. The creature faces right.
- `<form>_frames.tres`: Godot 4 SpriteFrames, one animation per clip.
- `<form>.tscn`: an AnimatedSprite2D with the offset set, so the node position is at the creature's feet.
- `<form>_meta.json`: frame size, pixels per meter, clip frame counts and fps.

## Use in Godot 4
1. Copy `art/godot2d/<form>/` to `res://sprites/<form>/` in the Godot project. The `.tres` and `.tscn` use those paths.
2. Instance `<form>.tscn`. Call `play("walk")`. For facing left, set `flip_h = true`.
3. Set the import filter to Linear (or Nearest for a pixel look).

Clips: idle, walk, run, jump, attack_basic, hit, death. The Hawk also has fly and glide. Loops: idle, walk, run, fly, glide.
Scale: Human 160 px per meter, Wolf 160, Hawk 192 (see meta files). Use `pixels_per_meter` to match sizes.

Not tested in the Godot editor yet (Godot is not installed in the build container). The `.tres` format follows Godot 4 text resources.
Gaps: side view only (no top-down or 3/4 directions), no skill or morph clips.
