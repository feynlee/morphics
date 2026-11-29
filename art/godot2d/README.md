# 2D Godot sprites (top-down, hard pixel art)

Rules come from `docs/DESIGN.md` section 1b on PR #2: top-down 2D, 64 px base, hard pixel art, indexed color slots, footprint classes, Godot 4.
All three forms are footprint `standard` (1 x 1 tile) and use a 96 px frame.

How they are made: `render_sprites.py` loads the 3D rig and clips (`art/human`, `art/wolf`, `art/hawk`), renders each frame from a fixed camera
that looks down at 55 degrees, reduces it to 96 px, snaps every pixel to the form's palette, and adds a 1 px outline. No anti-aliasing.
Run from the repo root: `python3 -I art/godot2d/render_sprites.py human|wolf|hawk`.

## Framing (no cut-off)
Every frame of a form uses one crop and one scale. The script measures all poses first, then fits the crop to the largest one, so no frame touches the edge
(checked: 0 of 450 frames per form). Sprites stay in place: root travel in attack and hit is cancelled, and the death fall is re-centered on the footprint.
The cost is scale: the largest pose sets it. Effective pixels per meter: Human 44, Wolf 38, Hawk 82 (also in `<form>_meta.json`).
The Hawk keeps its wings close in run, attack, hit and death so the head stays visible from above and the sprite can be larger.

## Files per form
- `<form>_sheet.png`: indexed PNG. Index 0 is transparent. One row per clip and direction, one column per frame.
- `<form>_palette.json`: the color slots, plus one sample skin. A skin is a file with the same slot names and new colors.
- `<form>_frames.tres`: Godot 4 SpriteFrames. Animation names are `<clip>_<direction>`, for example `walk_down_right`.
- `<form>.tscn`: AnimatedSprite2D with nearest filter. The node position is at the creature's feet.
- `<form>_meta.json`: frame size, pixels per meter, clips, directions.

## Directions and clips
- 8 directions for every clip: down, down_right, right, up_right, up, up_left, left, down_left. Five are rendered. The three left ones are mirrors of the right ones.
  I used 8  because walk and attack need to read in every direction. Mirroring keeps the cost to five renders.
- Clips: idle (4 frames), walk (6), run (6), attack_basic (6), hit (3), death (6). Jump, fly and glide are dropped for top-down.
- The 3D clips still hold jump, fly and glide if Ziyue wants them later (for example a Flyer layer).

## Palette slots (skin = recolor the slots)
- Wolf, 6 slots: outline, fur, fur_shade, belly, eyes, accent.
- Hawk, 6 slots: outline, feather, feather_shade, cream, gold, dark.
- Human, 10 slots: outline, skin, skin_shade, tunic, tunic_shade, cape, cape_shade, steel, dark, gold. Ten because cape, armor and clothes need separate swaps. The design doc allows up to 12.
Shading is two tones per main color (base and shade). Slot count is tunable in `PALETTES` in the script.

## Use in Godot 4
1. Copy `art/godot2d/<form>/` to `res://sprites/<form>/`. The `.tres` and `.tscn` use those paths.
2. Instance `<form>.tscn` and call `play("walk_down")`. Pick the animation from the movement direction.
3. For a skin, apply the palette with a palette-swap shader (index to color). The sheet is already indexed.

## Not done
- Not opened in Godot yet (not installed in the build container). The `.tres` follows the Godot 4 text format.
- These are auto-generated from 3D and are not hand-polished. Hawk wing poses were tightened for the top-down view (see Framing).
- No overlay sprites, skill or morph frames, and no palette-swap shader yet.

## Pixel-art style (v2)
- Sprites are native pixels: one art pixel is one frame pixel (96 px frame, standard footprint). No upscaling.
- Each pixel gets one palette slot by majority vote over the high-res render. Shading is two flat tones (slot and its shade slot). A 1 px outline uses slot 1.
- The human has 11 slots and the hawk has 7. Check the "up to 12" limit before you add more.
- The human head now has a jaw and a chin. The neck is thinner.
- Variants of the base human reuse the same sheet layout and clips. A variant is a new palette (and gear), plus its own stats in data.

## Required body parts (standing rule from Nelson)
Every sprite must show all major body parts. Check each form before you push.
- Human: head, face, jaw and chin, neck, torso, both arms, both hands, both legs, both feet. (Hair, cape and shoulder armor are extra.) In a side view the far arm hides behind the body. This is normal.
- Wolf: head, muzzle, eyes, ears, neck, body, four legs, paws, tail. (From the front the tail hides behind the body.)
- Hawk: head, eye, beak, body, wings (folded when walking), legs, talons, tail.
The renderer boosts small features (eyes, beak) and draws inner contour lines so parts that overlap stay readable.

## Human is a tall 1x2 form (design doc 1b)
- Footprint 1 x 2 tiles. Frame 64 x 128 px, as in the doc (`human_meta.json`: `footprint: tall`, `frame_px: [64, 128]`).
- Every pose, in all 8 directions, fits inside the 64 x 128 box. The renderer centers each direction on its own body and picks one scale for all clips. The check finds 0 frames that touch the frame edge.
- The lying death pose is wider than the walking scale allows, so death has its own smaller scale (`death_pixels_per_meter` in the meta).
- The side attack punch is shorter than before (arm raise 1.05 rad, was 1.5), so the sprite can be bigger in the narrow box. The FBX has the same shorter punch.
- The body is centered in the frame in every direction. `origin_px` x is the frame center.
- The camera for tall forms is 30 degrees, so the body is upright and the face shows. Wolf and hawk use 45 degrees.
- Elf and orc are tall 1x2 too and reuse this layout. Dwarf, gnome and halfling stay 1x1 (96 x 96).
- `HUMAN_W=96` renders a wider frame if you need one.
- Preview: `human_tall_preview.png` (white box = the 64 x 128 frame).

## Human head, hands and feet
- The head is 1.3 times bigger (`HEAD_SCALE` in `build_human.py`) so the face reads in a 64 x 128 frame. It has eyes, nose, ears, jaw and chin, and a mouth.
- Hands are bigger and have thumbs. Boots are longer with a toe cap. The boots use their own palette slot (`boots`, brown). The human palette now has 12 slots, which is the limit.
- The renderer keeps thin dark details (pupils, mouth) on skin from being smoothed away, and gives the nose and eyes extra weight.
- In a 12 px head the mouth is still only 1 to 2 px, so it is faint. A larger head or a 96 px frame would help.
