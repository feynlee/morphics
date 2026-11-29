# Morphics

A top-down 2D Windows game (Godot 4, sold on Steam) where players become different forms and skins.
Each form has its own look, skills, and abilities.

- Design: `docs/DESIGN.md`
- Engine and Steam plan: `docs/ENGINE_AND_STEAM.md` (the Steam parts still apply)
- Old M1 plan: `docs/M1_PLAN.md` (superseded by `docs/DESIGN.md` section 8)
- Style samples: `art/style_samples/`

## Game data
Forms, skills, and skins are plain engine-neutral JSON in `data/`.

```
pip install jsonschema
python tools/validate_data.py
python tools/build_market.py
```

Large binary assets use Git LFS (`git lfs install` first).
