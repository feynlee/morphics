# Morphics: Design Doc (v0.70)

Status: v0.70 is a **direction change**: top-down 2D, Godot 4, single player first. It was agreed in the project chat and is waiting for Ziyue's final review in this PR. Sections 3 to 7 keep their rules except where a 3D term is replaced. Later sections may still change.
All mechanics, names, and art are original.
See also: `ENGINE_AND_STEAM.md` (Unreal and Steam plan, **superseded in part**: the engine and 3D parts no longer apply; the Steam parts still apply) and the old 3D art pipeline (`ART_PIPELINE.md`, now **removed** along with the Unreal project, the 3D Wolf, Hawk and Human rigs, and the forest test level; they stay in git history on PR #1's branch). A 2D sprite pipeline is a follow-up.

### What changed in v0.70
| Topic | Before (v0.60) | Now (v0.70) |
|---|---|---|
| Dimension and camera | 3D, third-person | 2D, top-down |
| Engine | Unreal Engine 5.8.4 | Godot 4 (free, no revenue threshold, built-in peer-to-peer) |
| Art | Low-poly 3D models, rigs, Niagara VFX | 64 px sprites and tiles, palette per area, palette-swap skins |
| Multiplayer | Co-op 2 to 4, no model set | **Single player.** Multiplayer is a later stage (section 10), after the single-player game is finished |
| Data | JSON imported into Unreal Data Tables | Engine-neutral JSON (new design rule, section 2b) |
| M1 | One arena, 3 forms, Steam login | One room or overworld area, 3 forms, morph action. **Single player**, with networking hooks built in (see 2d) |

Not changed: the monetization model, Prisms and Spectrums, the body-type tree, starters, crafting, the skill tree, and the market (sections 3 to 7 and their sub-sections).

## 1. Pitch
Morphics is a top-down 2D game for Windows (sold on Steam) where the player changes into different **forms**.
Each form has its own look, skills, and abilities.
Forms and skins are the main product the studio sells. Readable, attractive sprites are the key selling point.

## 1b. Visual style
- **Pixel style (decided by Ziyue, 2026-11-29): hard pixel art.** Crisp edges, flat colors, a dark outline, no soft gradients or anti-aliasing. Art is drawn in **indexed color slots** (for example fur, fur shade, belly, dark, eyes) so a skin can swap them.
- **Style: top-down 2D with a friendly, stylized look** (the Palworld-like direction stays, now in 2D). Creatures have a bold silhouette, a larger head, and thick limbs. These shapes read well at small sizes. **Detail comes from color and shading, not from many pixels.**
- **Scale (decided): the base unit is a 64 px tile.** Sprites and tiles use 64 px as the base. A medium form must keep a **readable silhouette inside a 64 to 96 px frame**. Small forms use the low end. Bigger forms use more tiles (footprint classes, below).
- **Footprint classes (decided by Ziyue, 2026-11-29).** Size is shown by how many 64 px tiles a form covers. Width is across the screen, length is along the facing, and tiles are counted as wide x tall on screen.

| Class | Footprint (tiles, wide x tall) | Frame | Use |
|---|---|---|---|
| `standard` | 1 x 1 | 64 to 96 px | Small and medium forms, most humanoids |
| `tall` | 1 x 2 | 64 x 128 px | Tall, upright forms (human, elf, orc) |
| `long` | 2 x 1 | 128 x 64 px | Four-legged beasts and mounts without the `small` tag (wolf, lion, bear). Beasts with the `small` tag (fox, cat, skunk) are `standard` 1x1. |
| `large` | 2 x 2 | 128 x 128 px | Large forms |
| `massive` | up to 3 x 3 | up to 192 x 192 px | Gargantuan and massive forms (a rex type) |

  The class is stored on each size node in `data/bases/*.json` as `footprint` (engine-neutral, just a class name). The engine adapter turns it into tiles, hitbox size, and frame size. Humanoid sizes are decided (Ziyue, 2026-11-29): **human, elf, and orc are `tall` (1x2); dwarf, gnome, and halfling are `standard` (1x1)**. The other class assignments in the data are proposals: shelled, four-legged dinosaur, large flier, large shark = `large`; medium canine (wolf), medium feline (lion), heavy beast, hoofed, medium shark = `long`; tyrant = `massive`; the heron (wader) and everything else = `standard` (Ziyue, 2026-11-29). Ziyue can change any of them. A bigger footprint costs more art per animation frame, so use it only where size matters.
- **Palette (decided): each area uses a palette of 64 to 128 colors.** A palette keeps an area consistent and keeps art cheap to make and to check. Form sprites use their own small set of color slots so a skin can swap them. **Skin swap rule: the starting target is 6 color slots per form** (the Wolf sample uses 6), with up to 12 slots for complex forms. A skin is one palette file that maps each slot to a new color. Overlay sprites (armor, horns) are separate and also use slots. A form must still look good in every area palette. Ziyue to confirm the numbers.
- **Skins are mostly palette swaps** (section 2c). A skin costs a small palette file in most cases. Some skins add overlay sprites (armor, horns) on the same frame grid.
- Mood and light: warm, rich color. Godot 2D lights and a per-area color grade can add mood. This is optional polish, not a requirement for M1.
- **All art is original.** We use other games only as a rough guide to quality and mood. We do not copy any creature, character, name, design, texture, or asset from them or from any other game.
- Readability first: because skins are the product, every morph needs a clear silhouette and a distinct main color (section 4b). Test it at the real size (64 to 96 px), at 1x and 2x zoom.
- Sprite facing (proposal): 4 directions (down, up, and side mirrored) for M1. Eight directions may come later for hero forms.

## 2. Decisions and assumptions
Decided by Ziyue:
- Platform: Windows PC, sold on Steam.
- Visuals: **top-down 2D** (changed in v0.70, was 3D).
- Engine: **Godot 4** (changed in v0.70, was Unreal Engine 5.8.4). Godot is free, has no revenue threshold, and has built-in peer-to-peer networking. See section 2b.
- Form data: plain JSON files. **Engine-neutral** (design rule, section 2b).
- Camera: top-down, so players always see the skins they buy. A form is a sprite set. The player sees it from above and in front, at a fixed angle.
- Mode: **single-player PvE** (co-op is a later stage, section 10). No PvP for now.
- Multiplayer: **later stage, out of scope until single player is finished** (section 10). If it is built, it uses no dedicated servers and a trusted peer host.
- **Single-player first (decided 2026-11-29).** M1 and the early milestones focus on single player. We build the "networking hooks" now (section 2d) so multiplayer can be added later without a rewrite.
- Morphs have **no time limit**. A player keeps a form until the player picks another.
- Launch content: as many forms as possible. Ziyue and Claude design the forms together.
- Monetization: forms are sold for an in-game currency. Currency bundles are sold on Steam.
- Audience: teen and older (teen+).
- Body types are a **tree**. Every form declares one body type (a node in the tree). Forms under one subcategory share a sprite rig, gait and sprite set. See section 4b.
- Art: Claude makes the 2D art and animations (sprites, tiles, palettes, animation frames, VFX briefs), with Ziyue's direction and approval.
- Budget and timeline: none set. Work is scoped by milestones, not by dates.
- Storefronts: Steam first. Epic Games Store is added as a later storefront.
- Opening: the player starts as an amorphic spirit. The spirit is for **game setup and storytelling only**, with no gameplay. The player picks a starter form during setup, so gameplay always starts in a form. Inhabiting the first form unlocks gaining more forms and morphing at will. See section 3a.
- Visual style: **stylized, friendly, Palworld-like in 2D**, with 64 px tiles and sprites and a palette of 64 to 128 colors per area. All art is original (section 1b).
- Starters are **very plain and basic archetypes**. Themed variants (such as Ember Fox) are farmable, not starters.
- Roles come from a **skill tree**. Ziyue will detail it later (section 4c, pending).
- Skins are **named after the morph** (section 4).
- Skill points are **earned only, through experience and quest rewards. They are never bought with currency.** Two experience tracks: the player (spirit) track, whose points can be spent on any owned morph, and a per-morph track, whose points must be earned in that morph (section 4d).
- **Prism pricing is deferred.** No Prism prices are set now. Ziyue will cover it later in development (see `REMINDERS.md`).
- Retention goal: a "continual playthrough" game. There is always something new to unlock or farm, so the player's investment feels worthwhile.

Assumed (to confirm):
- Genre: action game with missions or runs (short, repeatable sessions).
- Input: keyboard and mouse, plus gamepad support.
- Style: readable 2D silhouettes. Each form must be easy to tell apart at a glance, at 64 to 96 px.
- Camera zoom: fixed, pixel-perfect (whole-number scale).

## 2b. Engine and data rule
**Engine: Godot 4.** Reasons: free with no revenue threshold, built-in peer-to-peer networking (high-level multiplayer API), small builds, fast iteration, and a good fit for 2D. GDScript or C# for game code. Pin one Godot 4.x version for the whole project, and do not upgrade in the middle of a milestone. Steam features use the GodotSteam plugin (check that it supports the pinned version).

**Design rule (new): game rules and content are engine-neutral JSON.**
- Forms, skins, skills, body types, drops, loot tables, prices, the skill tree, and market lists live in plain JSON files in `data/`. They use ids and plain values only.
- JSON never holds an engine type, an engine path, or an engine-only effect id. Asset references are neutral ids (for example `sprite_set: "wolf"`, `morph_in: "fx.morph.spark"`). A thin **engine adapter** maps each id to a real asset in the engine.
- Game rules that can be data are data (stat formulas, cooldowns, effect lists, drop odds). Engine code only runs them.
- The validator (`tools/validate_data.py`) and CI stay engine-neutral and keep working.
- Why: a later move to Unity should mostly be a code rewrite, not a data rewrite. Designers and tools (including AI tools) edit JSON without opening an editor.
- Check: a new engine adapter must load all of `data/` with no change to the JSON.

**Impact on existing files (follow-up work, not part of this change).** The Unreal scaffold (`Morphics.uproject`, `Source/`, `Content/`, `tools/build_datatable.py`) and the 3D art were removed in this PR. Some JSON still has Unreal values (the `model` path, Niagara effect ids). A later task replaces them with neutral ids and adds a Godot project. The data fields `rig`, `mesh`, `skeleton` on body types keep their names for now and are read as **sprite rig, base sprite set, and frame layout**. Rename them when the data is migrated.

## 2c. Camera, morphing, and skins in 2D
- **Camera:** top-down, fixed angle, whole-number zoom. The camera follows the player in the overworld and fits the room in a small dungeon room.
- **Form = sprite set.** Each form has a sprite set: idle, walk, run, attack, skills, hit, death, and morph frames, for each facing. Forms in one subcategory share a **frame layout and animation timing**, so animations stay consistent (the 2D version of "shared skeleton"). Sizes scale or override a few animations, as in section 4b.
- **Morph action:** a **sprite-set swap with a short transition** (a flash, burst, or dissolve effect, about 0.3 to 0.6 s, visual only, no input lock). The player keeps position, facing, health, and energy (see "Player-level pools" in section 4). The cooldown (5 to 10 s, tunable) is in the morph rules in section 3. The transition must look great, because it is the key moment.
- **Skins are mostly palette swaps.** The form sprites are drawn with indexed color regions (fur, belly, eyes, accents), so a skin file is a palette plus optional overlay sprites. A palette swap needs no new animation work, which keeps skins cheap, in line with "narrow skins are the main way we grow the catalog" (section 4b).
- Rules stay: skins never change stats, skills, or hitbox. A skin's silhouette stays inside the form's hitbox size range.
- The **hitbox is a 2D shape** (circle or capsule) on the ground plane. It must match the gameplay size, not only the sprite.
- **Flyers** (open, section 9): in top-down 2D a Flyer moves over water and low obstacles on a flying layer. It is proposed as a collision layer, not a height.

## 2d. Single player first, with engine-neutral hooks
**Decided (Ziyue, 2026-11-29): the game is single player. The multiplayer plan comes much later, after the single-player game is FINISHED, and only if Ziyue raises it. Until then, do not spend work or discussion on it.** The only multiplayer work now is to keep a few **hooks** in the code, so that adding it later is not a rewrite:
- Every gameplay change (move, attack, morph, damage, loot roll) goes through one **command and event layer**. Input makes a command. The game rules run it and send events. The screen only reads events.
- Single player is a **local host with one player**. The same code path runs in multiplayer, where the host is another machine.
- Every entity has an **owner id** (the player). No code assumes "the one player". No global "the player" variable.
- Loot rolls, Spectrum drops, and saves are **per player** from the start.
- Time and randomness come from the host's game state (a seeded random source), not from local calls scattered in the code.
- A **transport interface** exists with one stub (local loopback). Steam, EOS, or a relay plug in later.
- Check: a test runs a second local "player" through the same host with no code change to the rules.

The old multiplayer plan is kept as a note in section 10 (later stage, not scheduled).

## 3a. Opening: the spirit (setup and story only)
The spirit is a **setup and storytelling state, not a gameplay state.** By the time the player is playing, they have already picked a starting form. Gameplay always starts in a form.

**Spirit state**
- The player starts as an **amorphic spirit**: a formless, glowing presence with no body, no skin, and no body type.
- It exists only in the setup and story sequence at the start of a new game. It has no combat, no skills, no threats, and no fail state.
- The spirit is not a form. It is a presentation state outside the body-type tree. It needs a simple glowing sprite and simple movement for the sequence, but no sprite rig or animation set from the tree, and no balance work.
- The player can never return to spirit state during play. (This answers the earlier question. If the story needs a spirit scene later, it is a cutscene, not a playable state.)

**Setup sequence (short)**
1. Story intro: the spirit, the world, and why it needs a body. Short, skippable on later playthroughs.
2. Game setup in the same scene: the player name, and settings such as co-op or solo, if needed.
3. **Starter pick**: the spirit meets one vessel for each starter slot. The player picks one.
4. **First inhabitation**: the spirit enters the chosen vessel. This uses the morph-in effect and it is the first time the player sees their skin. It must look great, because it shows what the game sells.
5. Gameplay begins in the chosen form.

Target length: a few minutes. It is mostly presentation, so it is cheap to build, but it needs quality visuals and writing.

**Unlock of morphing**
- Inhabiting the first form **unlocks the ability to gain more forms**. It also unlocks the morph action: change into any owned form at will (no time limit, short cooldown only, see section 3).
- The collection screen and the Hub open in steps after inhabitation, so the first mission is not overwhelming. The **market is open from the start** (see section 6b). The first gameplay teaches movement, combat, and then morphing, all as a form.
- Story idea (placeholder): the spirit "remembers" how to take forms as it learns each body. Each new form adds to the collection.

**Repeat play** (co-op is a later stage, section 10)
- Setup is per player. Each player does the setup once per save and picks their own starter. A player who joins a host's session with a finished save skips it. Setup runs on the player's own machine, not in the host's session.
- A new player joining a friend's game does the setup in their own short scene, then joins in their chosen form.
- The spirit is never shown to other players during gameplay, because it is not a playable state.

**How the first form is chosen (decided)**
- During setup, the player **picks a starter form**.
- There is **one starter per starter slot**. Each starter is a very basic form of its subcategory, so the choice shows the variety of the game on the first screen.
- The starter the player picks is **granted free** in setup. All the other starters are **free to acquire through farming and gameplay** (decided). They are marked `starter: true` in their JSON.
- Validator rule: **at most one starter per subcategory, and every Spectrum color used by an active subcategory has at least one starter**. A starter's unlock type is `free` or `earn`, never `buy`, `pass`, or `event`. It can still be skipped with Prisms like any earned form.
- **Starters look very plain and basic**: a plain archetype of the body type (a plain wolf, a plain hawk, a plain raptor, a plain human). No elemental or special theme. Themed morphs are variations that players **farm for**. Example: Ember Fox is a farmable variant of the beast, and a plain Wolf is the starter.
- Flier and Raptor starters are part of the plan now (Hawk and Raptor). Their subcategories are still `planned` until the art exists.

Starter slots:

| Slot | Subcategory (color) | Status | Starter (plain) | Farmable variants (examples in data) |
|---|---|---|---|---|
| 1 | Humanoid (Red) | active | Human | Elf, Orc, Dwarf, Gnome, Halfling (placeholders) |
| 2 | Canine (Green) | active | Wolf | Ember Fox |
| 3 | Flier (Yellow) | planned | Hawk | none yet |
| 4 | Raptor (Green) | planned | Raptor | none yet |

Notes:
- The starter names and stats are placeholders. Starters stay plain.
- A new subcategory with a starter adds a new starter slot. The picker shows one card per starter slot.
- **Unpicked starters are earned in play, for free.** The player does not need to pay for them. They are crafted like other earned morphs (section 3c). They are not unlocked instantly in the hub. So the pick is a first step, not a lock, and every player can own all starters over time.
- **Skip farming with Prisms.** Players can always buy a starter in the market with Prisms to skip the farming for it. This is the same rule as for every other morph (decided: every morph can be bought with Prisms to bypass farming).
- Data: starters use unlock type `earn` with a crafting recipe (`craft`, section 3c) and a Prisms skip price (`skip`, value `deferred` for now). The picked starter is granted by the setup rule and does not use that recipe.
- Farming goal: the unpicked starters are an early target for new players, and they give a reason to play missions in the first sessions.
- Skins for a starter are sold like any other skin. Starters are a good first target for early skin sales, because every player owns one.

Open questions for Ziyue:
- (Answered) Unpicked starters are free to acquire through farming and gameplay.
- Does the spirit get cosmetics (aura, trail) that are sold? (Default: no. The spirit is setup-only and not seen in play, so it would not sell.)

## 3. Core loop
1. Explore the overworld, and pick a mission or enter a dungeon. Choose a starting form.
2. Explore. Touching an enemy starts a **battle** on a full-screen battle map (section 3d). Collect crafting drops and loot. A dungeon ends in a boss battle (section 3c).
3. **Morph** between owned forms at any time. A morph has no time limit. A short cooldown after a morph stops swap spam (see the morph rules below).
4. Finish the mission. Get rewards: form XP, materials, gear. Spectrums drop from wild enemies, not from missions.
5. Spend rewards in the Hub: level up forms, unlock skills, equip skins, craft or buy forms.
6. Start the next mission.

Because morphs do not expire, **form choice is a build choice**. A player can stay in a favorite form, and the skin is on screen all the time. That is why the camera is close and top-down, with the sprite always visible.

The "morph" action is still the key moment. It must feel fast and good to watch.

### Morph rules (decided by Ziyue, 2026-11-29)
- **Morphing must feel seamless.** The player presses the morph key (or picks a form from a quick wheel) and the form changes at once. The transition effect (about 0.3 to 0.6 s) is visual only. **There is no input lock.** The player keeps moving and can use skills during the effect. Position, facing, health, and energy carry over.
- **Short cooldown: 5 to 10 seconds.** After a morph, the player cannot morph again until the cooldown ends. The default is 7 seconds, and it is **tunable**. It lives in `data/morph_rules.json` (`cooldown_s.default`, with `min` 5 and `max` 10), not in code. The validator rejects a cooldown outside 5 to 10 seconds and any input lock.
- The cooldown shows as a ring on the HUD and on the form icon. It does not stop the player from acting in any other way.
- No time limit on a form (section 3a). The cooldown only limits how fast the player can swap.
- Tuning note: the cooldown is a balance and feel number. Test 5, 7, and 10 seconds in the prototype (M1) and pick by play. Any change to the range needs Ziyue.
- Cooldown is per player and runs in game time, so it works the same if multiplayer is added later.

## 3d. Battle system (decided by Ziyue, 2026-11-29)
Fights do not happen in the open world. They happen on a **battle map**.

**1. Battle start**
- Starting a fight from the overworld or from a dungeon (for example by touching an enemy or a boss) opens a **battle map that fills the whole screen**. A short transition plays. When the battle ends, the player returns to the same place on the overworld or in the dungeon.
- A dungeon boss uses the same system. **Bosses can have unique maps** (decided): a hand-made map set in data, with the same grid, start sides, and rules.

**2. Battle map**
- The map is a tile grid. **Decided (Ziyue, 2026-11-29): 12 long by 6 high, that is 12 columns by 6 rows.** The long side runs left to right, because the player starts on the left and the enemy on the right. At the 64 px base tile (section 1b) the map is 768 x 384 px, shown at a whole-number zoom (at 1080p, 2x = 1536 x 768, with a free strip for the battle UI).
- **Players start on the left** (columns 0 and 1). **Enemies start on the right** (columns 10 and 11).
- **The middle holds auto-generated obstacles and interactable environment items** (columns 3 to 8). Obstacles block movement (rocks, logs, walls). Interactables can be used or triggered for an effect. **The first three (decided): explosive barrel, healing spring, pit trap.** More come later. Names and designs are original, and their effects are data.
- The generator uses a **seed per battle**. It keeps at least one open path between the two sides, so the battle can never be blocked.
- **Sides (decided):** the left side has **1 fighter, the player's active form**. **Helper units may come later**, so the data has a reserved `helper_slots` value (0 now). They are not built yet. The right side has **1 to 4 enemies**.
- Large footprints (section 1b) occupy several tiles, so a 3x3 form needs open space. The generator and the start zones must leave room for the largest enemy.
- The terrain look (grass, cave, snow) comes from the area the battle started in.
- **All grid size and placement rules are data, not code:** `data/battle_rules.json` (columns, rows, tile size, the start zones, the middle zone, obstacle and item counts, and the preset ids). The validator checks that the zones do not overlap and run left to right, that the counts are valid, and that the middle zone is not overfilled.

**3. Auto-battle with presets**
- A battle is **automatic**. The form fights by itself, following a **style preset**.
- **Each form has style presets** (data field `presets[]`, the built-in templates it offers). Starting set: `aggressive` (close in and use skills at once), `defensive` (hold position and guard), `kite` (keep distance and use ranged skills), `support` (heal and buff first). A form may offer only some of them, and a form may add its own.
- A preset is data: a list of rules (option, target, condition) and a range preference. It is not code.
- **Player-made presets (decided by Ziyue, 2026-11-29): players make their own presets with a built-in preset creator in the game.** The built-in presets are **starting templates**: the player copies one and edits it, or starts from empty.
  - **Same data format for built-in and player presets** (`data/schema/preset.schema.json`). The only difference is `source`: `built_in` (files in `data/presets/`) or `player` (stored in the player's save, with an optional `base_template`). The same validator and the same battle code run both.
  - **A preset offers every in-battle option (decided by Ziyue, 2026-11-29).** A preset is an **action loop**: an ordered list of **actions**. Each action is: an **option**, a **target** (if the option takes one), and a **condition**. **The player sets how many actions are in the loop, up to a maximum of 20 (decided by Ziyue, 2026-11-29).** The fighter runs the actions in order, then starts again from the first. **Blocked actions (decided by Ziyue, 2026-11-29):** each action has an `on_blocked` option, **skip** or **wait**, for when its condition is false or its option is on cooldown. **The default is skip**: the fighter goes to the next action in order. With **wait**, the fighter holds on that action until it can run, for at most `max_wait_s` (**10 s, decided by Ziyue, 2026-11-29**, tunable in `data/battle_rules.json`) and then skips, so a loop can never get stuck. The default is data (`default_on_blocked: skip`), and the validator rejects any other default. The preset also sets a preferred `range` (close, mid, far) for when no rule moves the fighter.
  - **Options** (`data/battle_options.json`, data-driven): basic attack, skill 1, skill 2, ultimate, move toward, move away from, go to a position, use interactable, guard, hold position, **morph** (to a chosen owned form), and **switch preset**. Options use skill **slots**, not skill ids, so one preset works on many forms.
  - **Every option that takes a target also offers a target choice.** The target list is data (`data/battle_targets.json`) and each option lists which targets it accepts. Starting targets: self, lowest-health ally, highest-health ally, nearest ally, nearest enemy, farthest enemy, lowest-health enemy, highest-health enemy, strongest enemy, and the "in range" versions (nearest, farthest, lowest-health, highest-health enemy within range), nearest interactable, nearest obstacle, and own start zone. Add a target in the data file, not in code.
  - **Conditions** (data-driven too): always, enemy in range, my health above or below a percent, target health above or below a percent, enemy count above a number, morph ready, skill ready.
  - **The validator checks the data:** every option's target list names real targets; an option that takes a target has a non-empty list, and one that takes none has an empty list; each preset rule uses a real option and condition, a target from that option's list (and no target for a no-target option), and a value only if the condition takes one.
  - **Limits stay:** no option changes stats (`changes_stats` is always false) and no option skips a cooldown or cost (`respects_cooldown` is always true, and the morph cooldown of 5 to 10 s always applies). A preset can never use a skill the form does not have. The validator rejects an option that breaks either limit.
  - Open (small): a skill has its own valid targets (a heal does not target an enemy). For now the preset offers the allowed list per slot, and the battle code skips a rule whose target does not fit the skill. A later change can put target kinds on each skill.
  - A form can limit which presets it accepts (`allowed_forms` on the preset, or the form's own `presets[]` list). A preset can never use a skill the form does not have, never ignore cooldowns or costs, and never change stats.
  - Limits are data (`data/battle_rules.json`, `player_presets`): enabled, a maximum per form (8 for now), **`max_actions_per_loop` (20)**, and whether the creator is in M1. **The validator rejects a loop of more than 20 actions**, and rejects a `max_actions_per_loop` above 20.
  - **The creator UI is not in M1** (`creator_in_m1: false`). M1 uses the built-in templates only, so the data format and the battle code are ready. The creator is a small screen on top of the same format (pick a template, change the values, name it, save), so it can come soon after M1. If it turns out cheap while building the battle screen, it can move into M1.
  - Preset editing is per player and part of the save, so it stays valid if multiplayer is added later. A shared or imported preset must pass the same validator.
- **The player's choices during a fight:** pick or switch a preset at any time, and **morph** to another owned form (a swap of the whole character, with the 5 to 10 s cooldown from the morph rules in section 3). So form choice and preset choice are the player's tactics. There is no input lock.
- **Manual override** (the player controls movement and skills directly) can come **later**. It is not in M1. The auto layer must not block it. `data/battle_rules.json` has `manual_override: later`.
- Each preset and skill must still be fair: a preset never uses more than the form's skills, and a skill's cost and cooldown apply as normal.

**4. Rewards and drops**
- Drops, Spectrums, and boss loot follow the existing rules (sections 3c and 6c). Spectrums drop from wild enemy battles. Boss components drop from boss battles.

**5. Why this design (notes)**
- Auto-battle with presets fits a collection game: the player builds a roster of forms and picks the right one and the right style for each fight. It makes forms and morphing matter, which is what sells.
- A small fixed grid makes the art, the camera, and the AI simple. It fits the 2D top-down style and the 64 px base.

**6. Notes for later and for checking**
- Time model (decided, Ziyue): battles run in **real time** with positions on the grid. Because battles are automatic, real time does not need fast input. `data/battle_rules.json` has `time_model: real_time`.
- The command and event layer (section 2d) carries every battle action, so replays, tests, and later multiplayer stay possible.
- In M1 the battle has one map style, 3 forms, 2 built-in presets each (no creator yet) (`aggressive` and `defensive`), and one enemy group of 1 to 4 enemies, and the three interactables.

## 3e. Animations and abilities by body type (DRAFT for Ziyue to review)
**Status: DRAFT. Nothing in this section is final until Ziyue approves it.** Ziyue's direction (2026-11-29): the game needs more animations, such as casting spells, healing, and other unique movements. Abilities must also be limited by body type. A humanoid can cast spells but cannot scratch or bite. A beast can bite and scratch. The lists below are first drafts, and all of them live in data files:
- `data/animations.json`: every animation, with category, frame count, loop, and scope.
- `data/body_type_abilities.json`: every ability, and for each body type what it can use and cannot use, with a reason.
- `data/morph_ability_rules.json`: what changes when the player morphs in a battle.

**1. Animation categories.** Eight categories (draft): locomotion, idle and emote, reaction, transition, combat, magic, support, and interaction.

| Category | Animations (frames per facing, x3 for total) | Total frames |
|---|---|---|
| locomotion | `walk` (6), `run` (6), `jump` (5), `dodge_roll` (5*), `fly` (6*), `glide` (4*), `swim` (6*) | 114 |
| idle_emote | `idle` (4), `idle_alt` (6), `emote_wave` (6*), `emote_sniff` (6*), `emote_preen` (6*) | 84 |
| reaction | `hit` (3), `death` (6), `victory` (6), `stun` (4) | 57 |
| transition | `morph_in` (6), `morph_out` (6) | 36 |
| combat | `attack_basic` (5), `skill_1` (6), `skill_2` (6), `ultimate` (10), `bite` (5*), `scratch` (5*), `pounce` (7*), `tail_swipe` (5*), `charge` (6*), `gore` (5*), `stomp` (6*), `kick` (5*), `peck` (4*), `talon_strike` (5*), `dive_attack` (7*), `wing_buffet` (6*), `ram` (5*), `grab` (6*), `melee_weapon` (6*), `ranged_weapon` (6*) | 348 |
| magic | `cast_spell` (8*), `summon` (8*), `elemental_burst` (7*) | 69 |
| support | `channel_heal` (8*), `cast_buff` (6*), `howl` (7*), `roar` (7*), `screech` (6*), `guard` (3*), `shell_withdraw` (6*) | 129 |
| interaction | `use_interactable` (5) | 15 |

`*` = made only for some body types. Frame counts are proposals. Cost of an animation = frames per facing x 3 unique facings (down, up, side; the other side is mirrored).

**2. Shared and body-type-specific animations.**
- **Shared (every body type gets them): 16 animations, 270 frames.** The 12 **core** animations (idle, walk, run, jump, basic attack, skill 1, skill 2, ultimate, morph in, morph out, hit, death; the validator requires them on every body type) plus idle_alt, victory, stun, and use_interactable. A shared animation is drawn once per body type, because each body looks different, but every body type has it.
- **Body-type specific:** all other combat, magic, and support animations (for example bite, cast_spell, dive_attack), and the emotes. A body type gets only the animations for the abilities it allows (see section 3 below). Each specific animation lists the body types that have it. The validator rejects an allowed ability whose animation is not made for that body type.

**3. Abilities each body type can and cannot use (draft).** An ability uses one animation. A skill can name an `ability`, and the validator rejects a skill that uses an ability its form's body type does not allow. Sizes inherit their subcategory's list. The "why" text for most denials is a generic placeholder for Ziyue to review. The two rules Ziyue gave are marked.

| Body type | Tags | Can use | Cannot use, and why |
|---|---|---|---|
| Humanoid | humanoid, hands, caster, agile | melee_weapon, ranged_weapon, cast_spell, channel_heal, cast_buff, summon, grab, kick, guard, dodge_roll | bite (Humanoids cannot bite (Ziyue, 2026-11-29)); scratch (Humanoids cannot scratch (Ziyue, 2026-11-29)); pounce (Body is not built for leaping attacks); tail_swipe (No strong tail); charge (Body is not built for ramming); gore (No horns or antlers); stomp (Body is too light to stomp); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); roar (No roar); screech (No screech); shell_withdraw (No shell); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Canine (wolf, fox) | beast, jaws, claws, agile, voice_howl | bite, scratch, pounce, howl, dodge_roll | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); tail_swipe (No strong tail); charge (Body is not built for ramming); gore (No horns or antlers); stomp (Body is too light to stomp); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); roar (No roar); screech (No screech); guard (This body type does not guard); shell_withdraw (No shell); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Feline | beast, jaws, claws, agile, voice_roar | bite, scratch, pounce, roar, dodge_roll | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); tail_swipe (No strong tail); charge (Body is not built for ramming); gore (No horns or antlers); stomp (Body is too light to stomp); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); screech (No screech); guard (This body type does not guard); shell_withdraw (No shell); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Heavy beast (bear, boar) | beast, jaws, claws, stout, thick_hide, voice_roar | bite, scratch, charge, stomp, roar, guard | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); pounce (Body is not built for leaping attacks); tail_swipe (No strong tail); gore (No horns or antlers); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); screech (No screech); shell_withdraw (No shell); dodge_roll (Body is not agile enough for a roll); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Hoofed (stag) | beast, hooves, horns, agile | charge, gore, stomp, kick, dodge_roll | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); bite (Jaw shape does not fit this body); scratch (No claws on this body); pounce (Body is not built for leaping attacks); tail_swipe (No strong tail); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); roar (No roar); screech (No screech); guard (This body type does not guard); shell_withdraw (No shell); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Shelled (tortoise) | beast, jaws, stout, shell | bite, charge, stomp, guard, shell_withdraw | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); scratch (No claws on this body); pounce (Body is not built for leaping attacks); tail_swipe (No strong tail); gore (No horns or antlers); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); roar (No roar); screech (No screech); dodge_roll (Body is not agile enough for a roll); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Four-legged dinosaur | beast, jaws, horns, tail, stout, voice_roar | bite, tail_swipe, charge, gore, stomp, roar | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); scratch (No claws on this body); pounce (Body is not built for leaping attacks); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); screech (No screech); guard (This body type does not guard); shell_withdraw (No shell); dodge_roll (Body is not agile enough for a roll); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Raptor (bipedal dinosaur) | beast, jaws, claws, tail, agile, voice_screech | bite, scratch, pounce, tail_swipe, screech, dodge_roll | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); charge (Body is not built for ramming); gore (No horns or antlers); stomp (Body is too light to stomp); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); roar (No roar); guard (This body type does not guard); shell_withdraw (No shell); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Tyrant (bipedal dinosaur) | beast, jaws, tail, stout, voice_roar | bite, tail_swipe, charge, stomp, roar | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); scratch (No claws on this body); pounce (Body is not built for leaping attacks); gore (No horns or antlers); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); screech (No screech); guard (This body type does not guard); shell_withdraw (No shell); dodge_roll (Body is not agile enough for a roll); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Shark | swimmer, jaws, tail, fins, agile | bite, tail_swipe, ram, dodge_roll, swim | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); scratch (No claws on this body); pounce (Body is not built for leaping attacks); charge (Body is not built for ramming); gore (No horns or antlers); stomp (Body is too light to stomp); kick (Legs are not built for kicks); peck (No beak); talon_strike (No talons); dive_attack, fly, glide (Cannot fly); wing_buffet (No wings); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); roar (No roar); screech (No screech); guard (This body type does not guard); shell_withdraw (No shell); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Flier (bird) | bird, beak, talons, wings, agile, voice_screech | peck, talon_strike, dive_attack, wing_buffet, screech, dodge_roll, fly, glide | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); bite (Jaw shape does not fit this body); scratch (No claws on this body); pounce (Body is not built for leaping attacks); tail_swipe (No strong tail); charge (Body is not built for ramming); gore (No horns or antlers); stomp (Body is too light to stomp); kick (Legs are not built for kicks); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); roar (No roar); guard (This body type does not guard); shell_withdraw (No shell); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |
| Wader (bird) | bird, beak, wings, voice_screech | peck, wing_buffet, screech, fly, glide | melee_weapon, ranged_weapon (No hands to hold a weapon); cast_spell, channel_heal, cast_buff, summon (Spellcasting is for humanoids (Ziyue, 2026-11-29)); grab (No hands); bite (Jaw shape does not fit this body); scratch (No claws on this body); pounce (Body is not built for leaping attacks); tail_swipe (No strong tail); charge (Body is not built for ramming); gore (No horns or antlers); stomp (Body is too light to stomp); kick (Legs are not built for kicks); talon_strike (No talons); dive_attack (Cannot fly); ram (Not a swimmer); elemental_burst (Needs the elemental tag. A form gets it individually (for example Ember Fox)); howl (No howl); roar (No roar); guard (This body type does not guard); shell_withdraw (No shell); dodge_roll (Body is not agile enough for a roll); swim (Cannot swim); healing_howl (Needs the caster tag. A beast form could get it later (to decide)) |

- **Exceptions** now work through tags (see the tag model below): a humanoid form that gets the `jaws` or `claws` tag can bite or scratch. The tag needs Ziyue's approval.

**Tag model (agreed by Ziyue, 2026-11-29; tag NAMES are open).** Abilities and bodies are separate things joined by **tags**:
- A **body type** carries tags (for example the humanoid has `humanoid`, `hands`, `caster`, `agile`; the canine has `beast`, `jaws`, `claws`, `agile`, `voice_howl`). A **form** can add tags (`extra_tags`) on top of its body type's tags.
- An **ability requires a set of tags**: `requires_all` (every tag in the list) and `requires_any` (at least one). Example: `cast_spell` requires `caster` **and** `humanoid`. `bite` requires `jaws`. `pounce` requires `claws` and `agile`. `kick` requires `hands` or `hooves`.
- A form can use an ability only if its tags satisfy the ability's requirements. The validator rejects a skill whose ability the form's tags do not allow.
- So some humanoids can bite or claw (give the form the `jaws` or `claws` tag), and a beast can carry the `caster` tag for a special spell. Example in the data: `healing_howl` (a howl that heals) requires `caster` and `voice_howl`. No body type allows it by default, so a beast form would need an approved `caster` tag.
- **Approval:** a tag that changes what a body can do (`needs_approval` in `data/tags.json`) can be added to a form only with `approved_by: "Ziyue Li"`. Claude never adds an approved tag on its own. A form theme tag such as `elemental` (Ember Fox has it) needs no approval in the draft.
- **Body-group tag `short` (decided by Ziyue, 2026-11-29):** dwarf, gnome, and halfling carry the tag `short` (as `extra_tags` on the form). It is a body-group tag, like `humanoid`, and abilities or skills can require it later. The tag name stays open like all tag names.
- The per-body-type "can use" and "cannot use" lists below are the **result** of the tags. The validator checks that the lists match the tags, so they cannot drift.
- **Tag names are open.** Ziyue will decide the names later. The list in `data/tags.json` is a placeholder. Renaming a tag is a data change.

**4. What happens to abilities when the player morphs in a battle (draft, in `data/morph_ability_rules.json`).** The 5 to 10 s morph cooldown from section 3 always applies.
- **Abilities:** the new form's abilities apply at once. Actions in the preset loop that use an ability the new form does not have are **skipped**, even if the action was set to wait (waiting would never end).
- **Cooldowns:** each form keeps its own skill cooldowns, and they **keep running** while the form is not active. So morphing back and forth does not refresh skills.
- **Current action:** an action in progress (for example a cast) is **cancelled** by the morph.
- **Preset:** if the active preset is not offered by the new form, the game switches to that form's default built-in preset. The loop **restarts** from the first action, because the actions differ.
- **Statuses and health:** statuses on the fighter stay. Health and energy are the player's own pools and do not change on morph (as in section 2c).
- Every one of these is a draft option, and the data lists the other options.

**5. Frame cost (art cost per body type, from `tools/animation_cost.py`).**

Shared animations: 16, 270 frames (x3 facings included).

| Body type | Specific animations | Specific frames | Total animations | Total frames |
|---|---|---|---|---|
| `base.walker.humanoid` | 11 | 201 | 27 | 471 |
| `base.walker.canine` | 7 | 126 | 23 | 396 |
| `base.walker.feline` | 7 | 126 | 23 | 396 |
| `base.walker.heavy` | 7 | 114 | 23 | 384 |
| `base.walker.hoofed` | 7 | 120 | 23 | 390 |
| `base.walker.shelled` | 5 | 78 | 21 | 348 |
| `base.walker.quadruped_dino` | 6 | 102 | 22 | 372 |
| `base.walker.raptor` | 6 | 99 | 22 | 369 |
| `base.walker.tyrant` | 5 | 87 | 21 | 357 |
| `base.swimmer.shark` | 5 | 78 | 21 | 348 |
| `base.flyer.flier` | 10 | 168 | 26 | 438 |
| `base.flyer.wader` | 6 | 96 | 22 | 366 |

- Total frames include the 3 unique facings. Example: one new body-type-specific ability animation of 6 frames costs 18 sprite frames. A new body type costs about **350 to 470 frames** with the draft list, plus its skill effects.
- Palette-swap skins and variants (section 4, "Base forms and variants") add **no** frames. A variant that adds signature moves adds only those animations.
- Cost control ideas: share frames between near-identical animations (for example `skill_1` and a specific attack can reuse the same frames), lower frame counts for small forms, and ship the magic and support animations for humanoids first (starting with the Human base type).

**Open questions for Ziyue (nothing here is decided)**
1. Are the eight animation categories and the first list right? What is missing (for example climb, sit, sleep, eat, mount and ride)?
2. The **elemental burst** (fire, frost, and so on, without casting) now needs the `elemental` tag on a form (Ember Fox has it). Is that the right way, or should whole body types have it?
3. Humanoids cannot bite or scratch (your rule). Should they get a basic **unarmed strike** (punch) and **kick**, with and without weapons? Is a **grab** for humanoids only?
4. Can beasts **guard** or **dodge**? The draft lets heavy beasts and shelled forms guard, and agile ones roll.
5. Birds: may they **cast** anything? The draft gives fliers screech and dive, and waders only peck, wing buffet, and screech. A bird with the `caster` tag could cast.
6. Should **swimmers** have anything beyond bite, ram, and tail swipe?
7. Morph in a fight: do you agree with the draft (cooldowns keep running per form, the current action is cancelled, the loop restarts, unusable actions are skipped)?
8. Frame counts: are 4 to 10 frames per animation (at 10 fps) the right level of smoothness for hard pixel art?
9. Which body types need animations first for M1 (the human, the wolf, and the hawk)?
10. **Tag names and the tag list** (open: you will decide the names later). Which tags need your approval before a form can have them? The draft says body-part, build, voice, and caster tags need it. A beast with the `caster` tag (the healing howl idea): do you want that as a kind of form later?

## 3c. Earning a morph: bosses, components, Morphics
Decided by Ziyue. Every earned morph is unlocked by crafting its **Morphic** and consuming it.

**Terms**
- **Morphic**: the crafted item for one morph, named "<morph name> Morphic" (for example "Ember Fox Morphic"). It is a crafting currency specific to that morph. Consuming it unlocks the morph. (An earlier draft said "essence". That term is now only a crafting component.)
- **Component**: a drop that is one input of a Morphic recipe (an ear, a tail, an essence).

**Flow**
1. The player runs a dungeon. A dungeon ends in a **boss**. Example: an Ember Fox boss.
2. The boss can drop **crafting components** for its morph (ears, tail, essence). Drops use **loot tables**: in solo play the Ember Fox boss has a **20 percent chance** to roll on its crafting material loot table (placeholder). The table then picks one item: **50% Ember Fox ear, 25% Ember Fox tail, 25% Ember Fox essence** (placeholder). So a boss kill gives either nothing or one material. **The boss never drops the Morphic itself**, because that would skip the whole farming process. It also never drops Spectrums.
3. The player collects all components of the recipe, and also pays a set amount of the morph's **own category Spectrum** (Ember Fox is a beast, so Green). **Spectrums drop only from regular enemies found in the wild** (for example regular Ember Foxes), so the player must also farm out in the world. This diversifies the farming (section 6c).
4. The player crafts the Morphic and consumes it. The morph is unlocked.

**Example recipe (placeholder numbers):** Ember Fox Morphic = 2 Ember Fox ears + 1 Ember Fox tail + 1 Ember Fox essence + 80 Green Spectrums.

**Rules**
- Components are specific to one morph (`item.<morph>.<part>`) and drop only from that morph's boss. Spectrums drop only from wild enemies (section 6c) and cannot be converted, so the player must fight that category in the wild.
- Two drop systems, kept apart: the **boss drops** (`data/boss_drops.json` sets the roll chance and names a loot table in `data/loot_tables.json`, components only) and the **wild-enemy table** (`data/drops.json`, Spectrums only).
- **Loot tables** (`data/loot_tables.json`): a list of items with a weight in percent. The weights of one table sum to 100. A roll picks one item.
- The 20 percent solo chance, the component counts, and the Spectrum amounts are **placeholders**. They need playtesting. **Multiplayer scaling is not defined yet.**
- Prisms skip all of this: buying the morph in the market with Prisms bypasses the crafting (section 6). Spectrums and components cannot be bought.
- Show drop chances and recipes in the game (Teen+ care, no hidden odds).

**Data** (`unlock.craft` on every `earn` form, and the boss table in `data/boss_drops.json`, checked by the validator)
```json
"craft": {
  "morphic": "Ember Fox Morphic",
  "source_boss": "boss.ember_fox",
  "components": [
    { "item": "item.ember_fox.ear", "count": 2 },
    { "item": "item.ember_fox.tail", "count": 1 },
    { "item": "item.ember_fox.essence", "count": 1 }
  ],
  "spectrum": { "id": "green", "amount": 80 }
}
```
**Planned (not designed):** more loot tables will be added later, for wild enemies and bosses, for other crafting and materials. Ziyue has no ideas for them yet, so they are left for when they are relevant. The validator accepts extra tables in `data/loot_tables.json`. Every table must still have weights that sum to 100, and no table may hold a Morphic or a Spectrum.

Boss entry (`data/boss_drops.json`) and its loot table (`data/loot_tables.json`):
```json
{ "boss": "boss.ember_fox", "form_id": "form.ember_fox", "roll_chance_solo": 0.2,
  "loot_table": "loot.boss.ember_fox.materials" }

{ "id": "loot.boss.ember_fox.materials", "entries": [
  { "item": "item.ember_fox.ear", "weight": 50 },
  { "item": "item.ember_fox.tail", "weight": 25 },
  { "item": "item.ember_fox.essence", "weight": 25 } ] }
```
The other earned morphs have placeholder tables, with weights set in proportion to the recipe counts.
The validator requires: a recipe on every earned morph; the name "<morph name> Morphic"; boss id `boss.<morph>`; every earned morph has a boss entry with a loot table; the table weights sum to 100; the table holds exactly the recipe components, each table belongs to one boss; a loot table never holds a Morphic or a Spectrum; at least one component, each with a count of 1 or more and an id that starts with `item.<morph>.`; and a Spectrum amount in the morph's own category Spectrum. `unlock.cost` (fragments) is removed from forms.

## 3b. Retention: always something to do
Goal: a player at any level has a next target.
- **Form mastery**: each form has levels, skill upgrades, and mastery rewards (titles, emotes, skin variants).
- **Farm targets** (every one can be skipped with currency, see section 6): dungeon bosses drop crafting components for a morph. Collect all of them, add Spectrums, and craft the morph's Morphic (section 3c).
- **Rotating content**: weekly missions and daily goals.
- **Seasons**: a new season every 8 to 12 weeks with new missions, new forms, and a new reward track.
- **New forms on a schedule**: a new form every 2 to 4 weeks.
- **Collection screen**: shows owned forms and skins, so gaps are easy to see.
- Rules: respect the player's time. No fake scarcity and no dark patterns (audience is teen+).

## 4. Form data model
A **Form** is data, not code. Forms live in plain JSON files in the repo.
The game loads them through the engine adapter (section 2b). No engine type appears in the JSON.
This lets us add forms without code changes.

| Field | Meaning |
|---|---|
| id | Stable unique key |
| name, lore | Display text |
| presets[] | Auto-battle style presets the form offers (see section 3d). Data only. |
| role | Optional and unused. **No form is assigned a role.** The player defines a role through the skill tree (section 4c). |
| base | Body type: a node in the body-type tree (see section 4b). Sets the sprite rig and shared animations. |
| extra_animations[] | Optional form-specific animations on top of the base set |
| base_stats | Speed, power, defense. **Not health or energy:** those are player-level pools. |
| skills[] | 1 basic attack, 2 active skills, 1 ultimate |
| passives[] | Always-on traits (for example: "faster on water") |
| sprite_set | Neutral id of the form's sprite set: frames for each animation and facing. (Replaces `model`, which held an Unreal asset path.) |
| hitbox | 2D collision shape on the ground plane. It must match the gameplay size, not only the sprite. |
| morph_in / morph_out | Neutral transition effect ids (resolved by the engine adapter) |
| default_skin | Skin id of the form's default look. Must be made for the form's base. |
| unlock | Unlock rule (see section 6) |
| rarity | Common, Rare, Epic, Legendary (sets cosmetic tier, NOT power tier) |

A **Skin** is cosmetic only, and it is made for **one base** (body type):

| Field | Meaning |
|---|---|
| id | Stable unique key |
| base | The body-type node the skin is made for (required) |
| fit | `node` (default, narrow): fits only forms of exactly that node. `subtree` (broad, opt-in): also fits every node below it. |
| form_id | Optional: makes the skin exclusive to one form (for example a form's default look) |
| look | Palette (the main part), optional overlay sprites, optional VFX set |
| sfx_pack | Optional sound set |
| unlock | Purchase, event, or earned |

Rules:
- **Skins never change stats, skills, or hitbox.**
- **Skins are named after the morph.** A form's default skin has the same name as the form (the Wolf form has the "Wolf" skin). A form-exclusive skin name starts with the morph's name (for example "Ember Fox" or "Ember Fox: Frostbite"). The validator checks this. A skin for a body type (not tied to one form) is named after the morph look it shows.
- A skin is made for one base and uses that base's sprite rig and frame layout, so all base animations work on it.
- **A skin works on any form in its base, and never on a form in another base.** A skin made for a humanoid would look out of proportion on a beast body. The validator rejects it.

A **Skill** has: id, type (attack, buff, move, summon), cooldown, cost, effect list, and VFX id.
Effects use a small shared set of building blocks (damage, heal, push, status, spawn).
New forms mostly recombine these blocks.

A JSON schema checks every data file in CI before import.

### Body types, base types, and variants (decided by Ziyue, 2026-11-29)
> **VARIANTS ARE PARKED (Ziyue, 2026-11-29): no variants for now. Set the base types first.** No variant forms are in the data, and `data/variant_rules.json` is marked `parked`. The rules below and their validator checks stay in place so they are ready later. Work on variants starts only when Ziyue says the base types are agreed.

**A three-level model.** Do not confuse the levels: *human* is not *humanoid*, and a human is not the base of the other humanoids.
1. **Body type** (a subcategory in the tree, for example **humanoid**). It sets the rig, the shared animations, the Spectrum color, and the body tags (section 3e). It is the group.
2. **Base type** (a body-type node under it, with **its own size**): **human, elf, orc, dwarf, gnome, halfling** are all types of humanoid. Each is its **own base**, with its own height range and footprint, and its own **base form** (the plain Human, the plain Elf, and so on). They share the humanoid rig, animations, and tags.
3. **Variants** of a base form: a human **wizard**, a human **fighter**. Variants can have their own variants: a **dual-wielding fighter** (under the fighter), a **dark wizard** (under the wizard). Ziyue's examples, not final names.

**Rule:** a **variant** is a form with `variant_of` set to its parent form (the base form, or another variant). It stays on the **same base type node**, so it **inherits the body, size, hitbox, and animations**, and it **overrides the look, stats, move set, and presets**.
- **Inherited, cannot be overridden** (`inherits` in `data/variant_rules.json`): `base` (the node: body, size, and footprint), `model` (sprite set and animations), and `hitbox`. A variant is always the same size and body as its base form, so skins and shared animations fit.
- **Can be overridden** (`may_override`): name, lore, role, rarity, `base_stats`, `skills` (the move set), `extra_animations` (signature moves added on top of the shared set), `extra_tags`, `passives`, `presets`, `default_skin` (the look), unlock, starter, limited, market override, and skill-tree start.
- A variant **must have its own look** (`must_differ: default_skin`).
- **Depth:** variants can sit under variants. `max_depth` in `data/variant_rules.json` (3 for now, a proposal, tunable) limits how many levels of variants sit under a base form. The validator rejects loops and chains that are too deep.
- **Races are not variants of each other.** Human, elf, orc, dwarf, gnome, and halfling are separate base types. A human wizard is a variant of the Human. An elf wizard is a variant of the Elf. They share the humanoid rig, but each has its own size and base form.
- **The variant list is data:** the variants are the forms with `variant_of`. The rules are in `data/variant_rules.json`, and the validator enforces them (real parent, same body-type node, no overridden inherited field, a different look, no loops, depth within the maximum).
- **Variant names and lists are open and parked.** No variants are in the data.
- **First to build:** the **Human** base type and its base form, the proof-of-concept form. The other base types follow.
- Balance: variants follow section 5. A variant is a different style, not a stronger version of its base.
- Art: the base type's body and animations are the big cost. A variant costs a new look (a palette and a few overlay sprites, section 2c) plus any signature animations for its own skills.

### The first humanoid base types (decided by Ziyue, 2026-11-29)
Six base types under the humanoid body type (`base.walker.humanoid`, Red). The old "Wanderer" name is gone. Each base type is a body-type node with its own size and its own base form.

| Base type | Node id | Base form | Footprint | Height (draft) | Notes |
|---|---|---|---|---|---|
| Human | `base.walker.humanoid.human` | `form.human` | tall 1x2 | 1.51 to 2.01 m (decided) | Plain starter, proof of concept |
| Elf | `...humanoid.elf` | `form.elf` | tall 1x2 | 1.62 to 1.98 m (placeholder) | |
| Orc | `...humanoid.orc` | `form.orc` | tall 1x2 | 1.89 to 2.31 m (placeholder) | |
| Dwarf | `...humanoid.dwarf` | `form.dwarf` | standard 1x1 | 1.17 to 1.43 m (placeholder) | tag `short` |
| Gnome | `...humanoid.gnome` | `form.gnome` | standard 1x1 | 0.90 to 1.10 m (placeholder) | tag `short` |
| Halfling | `...humanoid.halfling` | `form.halfling` | standard 1x1 | 0.99 to 1.21 m (placeholder) | tag `short` |

### Humanoid base types: stats (DRAFT for Ziyue to review)
Nothing here is final. The humanoid base types have **no roles**: the player defines a role through the skill tree (section 4c). They do keep **stat differentiation**. **Equal power:** every base form has the same **stat budget** (section 5). Points = speed + power + defense, and the budget is **20 points, plus or minus 1** (`data/stat_budget.json`, checked by the validator). **Health and energy are not counted**, because they are not morph stats (see below). The numbers are proposals.

| Base type | Speed | Power | Defense | Points | Idea |
|---|---|---|---|---|---|
| Human | 6 | 8 | 6 | 20 | Balanced all-rounder, the plain starter |
| Elf | 8 | 7 | 5 | 20 | Quick and precise |
| Orc | 5 | 10 | 5 | 20 | Heavy hitter |
| Dwarf | 4 | 7 | 9 | 20 | Tough and slow |
| Gnome | 7 | 8 | 5 | 20 | Clever and quick, hits above its size |
| Halfling | 9 | 6 | 5 | 20 | Nimble and hard to catch |

**Player-level pools.** Health and mana/energy belong to the **player**, not to a morph or a base type. They stay with the player and carry across every morph, so a morph switch never refills, empties, or rescales them. They are in `data/player_stats.json` (values and the energy name are open) and are not allowed in a form's `base_stats` (the validator rejects them). A form can still use energy: its skills have an energy cost that draws from the shared pool.

- Size and footprint do **not** add stats. A tall (1x2) form is not stronger for being tall. Size changes the hitbox and how much room the form needs on the battle map (section 3d).
- Heights above are draft and only the Human's range is decided (section 4b). A form's hitbox must fit its height range.

- **Deferred:** **ogre**, giant, werewolf, and fox-person are out of the first set for now. They can come back later as new base types. A note is in `data/bases/walker.humanoid.json`.
- The five non-human base forms are **placeholders**: they reuse the Human's stats and skills so the data is complete and valid. Their looks, stats, skills, and presets are to be designed with Ziyue. Their earn recipes, bosses, and loot tables are placeholders too. Heights other than the Human's are placeholders to confirm.
- This replaces the old size nodes `humanoid.short`, `.medium`, and `.large`. For the humanoid body type, the size level of the tree is now the **base type** level. Other body types still use small, medium, and large sizes.
- The `short` tag on dwarf, gnome, and halfling is described in section 3e.

## 4b. Body types (a tree)
A **body type** is a node in a tree with three levels: **top category > subcategory > size**. A form declares one node.
A new form is a new look plus skills on an existing subcategory, not a new animation set.
In 2D, "rig" means a shared **frame layout and animation timing**. A subcategory can be drawn frame by frame or with cut-out parts, as long as its forms share the layout.

Decided by Ziyue (applied in v0.50):
- The **top categories** are **Walker, Swimmer and Flyer**. They only group subcategories. They have no rig, gait, sprite set or color.
- A **subcategory** is a unique **sprite rig, gait set, base sprite set and Spectrum color**. Skins apply to the subcategory sprite set. A morph is a skin plus skills on a subcategory.
- A **size** (small, medium, large) is a scale of the subcategory sprite set, drawn at its own frame size. It inherits the rig, gait, sprite set and color, and may override a few animations.
- A creature that flies is a Flyer, even if it can also walk. So the Gale Heron is a Flier.
- **Movement rule (Ziyue):** if it flies, it is a Flyer, even if it can also walk. If it has legs and walks, it is a Walker. If it has fins or flippers, it is a Swimmer. So a **seal has flippers and is a Swimmer (Blue)**. **No otter for now** (Ziyue). A seal needs its own swimmer subcategory later. **For now a dragon is a Flyer (Yellow)** (Ziyue). **A werewolf is a Humanoid (Red)** (Ziyue). Other beast-people with a human body, such as a fox-person, follow the same rule and are Humanoids (confirmed). **No winged humanoids or centaurs for now** (Ziyue will say when he decides). **Raptor and Tyrant stay Green** (confirmed). It uses the Flier subcategory, large size, until a better fit is designed.
- Four-legged dinosaurs are large beasts. Raptor and Tyrant are counted as beasts for now. All of these are Green.

```
base.walker                       Walker (active)
  base.walker.humanoid            Humanoid, Red        <- Human
    .human .elf .orc               base types, each with its own size
    .dwarf .gnome .halfling
  base.walker.canine              Canine, Green        <- Wolf, Ember Fox
    .small .medium                fox, wolf
  base.walker.feline (planned)    Feline, Green
    .small .medium                lynx, lion
  base.walker.heavy (planned)     Heavy beast, Green
    .large                        bear, boar
  base.walker.hoofed              Hoofed, Green        <- Prism Stag
    .medium                       stag, deer
  base.walker.shelled             Shelled, Green       <- Stone Tortoise
    .large                        tortoise
  base.walker.quadruped_dino (planned)   Four-legged dinosaur, Green
    .large                        triceratops type
  base.walker.raptor (planned)    Raptor, Green        <- Raptor
    .medium
  base.walker.tyrant (planned)    Tyrant, Green
    .large                        rex type
base.swimmer (planned)            Swimmer
  base.swimmer.shark (planned)    Shark, Blue
    .medium .large                reef shark, great white
base.flyer (planned)              Flyer
  base.flyer.flier (planned)      Flier, Yellow        <- Hawk
    .medium .large                hawk, eagle, roc
  base.flyer.wader (planned)      Wader, Yellow        <- Gale Heron
    .medium                       heron
```

Size ranges (`height` on a size node, in meters):
- A size can set the real height it stands for, with `reference_m` averages, a `variation_pct` and the resulting `min_m` and `max_m`. Hitboxes and skins are checked against it.
- **Human (Ziyue):** males average 6 ft (1.83 m) and females average 5 ft 6 in (1.68 m). Variation of plus or minus 10 percent is allowed. So the human range is **1.51 m to 2.01 m** (standing height).
- Every size now has a range (table below). The validator checks that `min_m` and `max_m` match the references and the variation.

**Size ranges for the other sizes (approved by Ziyue as they stand, 2026-11-26; they can change later).** They were estimated from the human and use the same plus or minus 10 percent. The basis says what is measured: standing height, shoulder height, wingspan or body length.

| Size | Id | Basis | Average | Range (plus or minus 10 percent) | Note |
|---|---|---|---|---|---|
| Human | `base.walker.humanoid.human` | standing | 1.75 m | 1.51 to 2.01 m | Decided (see above). |
| Elf | `base.walker.humanoid.elf` | standing | 1.8 m | 1.62 to 1.98 m | Placeholder. |
| Orc | `base.walker.humanoid.orc` | standing | 2.1 m | 1.89 to 2.31 m | Placeholder. |
| Dwarf | `base.walker.humanoid.dwarf` | standing | 1.3 m | 1.17 to 1.43 m | Placeholder. |
| Gnome | `base.walker.humanoid.gnome` | standing | 1.0 m | 0.90 to 1.10 m | Placeholder. |
| Halfling | `base.walker.humanoid.halfling` | standing | 1.1 m | 0.99 to 1.21 m | Placeholder. |
| Small canine | `base.walker.canine.small` | shoulder | 0.38 m | 0.34 to 0.42 m | Fox (tag `small`, 1x1). Real fox shoulder height is about 0.35 to 0.40 m. |
| Medium canine | `base.walker.canine.medium` | shoulder | 0.75 m | 0.68 to 0.83 m | Wolf (long, 2x1). Real wolf shoulder height is about 0.70 to 0.80 m. |
| Small feline | `base.walker.feline.small` | shoulder | 0.6 m | 0.54 to 0.66 m | Cat, lynx (tag `small`, 1x1). |
| Medium feline | `base.walker.feline.medium` | shoulder | 1 m | 0.9 to 1.1 m | Lion, panther (long, 2x1). |
| Large heavy beast | `base.walker.heavy.large` | shoulder | 1.2 m | 1.08 to 1.32 m | Bear, boar. A large brown bear is about 1.0 to 1.3 m. |
| Medium hoofed | `base.walker.hoofed.medium` | shoulder | 1.3 m | 1.17 to 1.43 m | Stag, deer. Red deer stag is about 1.2 to 1.5 m. |
| Large shelled | `base.walker.shelled.large` | shoulder | 1.2 m | 1.08 to 1.32 m | Stone Tortoise. Shell top, about 2 m long. Bigger than a real tortoise on purpose. |
| Large four-legged dinosaur | `base.walker.quadruped_dino.large` | shoulder | 2.5 m | 2.25 to 2.75 m | Triceratops type. Real hip height is about 2.5 to 3 m. |
| Medium raptor | `base.walker.raptor.medium` | standing | 1.5 m | 1.35 to 1.65 m | Raptor. Head height, about 1.5 m. Real raptors were smaller, this is a game size. |
| Large tyrant | `base.walker.tyrant.large` | standing | 5.5 m | 4.95 to 6.05 m | Rex type. Head height, about 5.5 m. |
| Medium flier | `base.flyer.flier.medium` | wingspan | 1.1 m | 0.99 to 1.21 m | Hawk. Real red-tailed hawk is about 1.1 to 1.4 m. |
| Large flier | `base.flyer.flier.large` | wingspan | 2.3 m | 2.07 to 2.53 m | Eagle. A roc or dragon would be larger and needs its own size later. |
| Medium wader | `base.flyer.wader.medium` | standing | 1.1 m | 0.99 to 1.21 m | Heron. Great blue heron is about 1.0 to 1.3 m tall. |
| Medium shark | `base.swimmer.shark.medium` | length | 2.5 m | 2.25 to 2.75 m | Reef shark, hammerhead. |
| Large shark | `base.swimmer.shark.large` | length | 5 m | 4.5 to 5.5 m | Great white. |

On screen, a size does not draw the real height at scale. Frame size is set by the 64 px rule (section 1b): small and medium forms fit a 64 to 96 px frame, and the range above sets the **relative** size and the hitbox. Large forms use the footprint classes in section 1b.

These are in `data/bases` as `height` entries on each size. Some are game sizes, not real ones (Stone Tortoise, Raptor). Change a row by editing its size file.

Why this split: if one animation set had to suit very different animals, a wolf, a bear and a tortoise would not all walk well. A subcategory groups morphs that can share a good gait. A new species that fits an existing subcategory costs no animation work. A species with a different gait or spine needs its own subcategory.
- Test for a new species: its sprite parts map to the subcategory frame layout, and the shared animations play with only a redraw or a scale change.
- Example: a Frost Wolf is a new skin plus skills under `base.walker.canine`. A jackal fits too.

**Beast footprint (Ziyue, 2026-11-29):** beasts are `long` (2x1) by default, which covers wolf, lion, and bear. Fox, cat, and skunk carry the `small` tag and are `standard` (1x1). The wolf moved from a 1x1 to the 2x1 medium canine node. The skunk has no base yet (to place). Tag names stay open.

**Beast family tags (Ziyue, 2026-11-29):** fox and wolf get the `canine` tag. Cat and lion get the `feline` tag. These are added on top of the tags the forms already have. Fox keeps `small`. **Bear and skunk have no family tag yet** (Ziyue has none for them), so they keep only their existing tags. To decide with Ziyue. Cat and lion have no forms yet, so the `feline` tag is in `data/tags.json` and ready when they are made.

Old ids (before v0.50) and where they went: `base.humanoid.*` became `base.walker.humanoid.*`. `base.quadruped.small` and `.medium` became `base.walker.canine.small` and `.medium`, except Prism Stag (`base.walker.hoofed.medium`). `base.quadruped.large` became `base.walker.shelled.large`. `base.bird.medium` became `base.flyer.flier.medium` (Hawk) and `base.flyer.wader.medium` (Gale Heron). `base.biped_dino.*` became `base.walker.raptor.medium` and `base.walker.tyrant.large`.

Spectrum colors are set per subcategory (section 6). Several subcategories can share a color. Swimmer is Blue by decision. The first Swimmer subcategory is the **Shark** (Ziyue), `base.swimmer.shark`, with medium and large sizes. More swimmer subcategories come later.

Data rules (`data/bases/*.json`, checked by `tools/validate_data.py`, with negative tests in `tools/test_validate_data.py`):
- A node has `id`, `name` and `status` (active or planned). A subcategory and a size also have `parent` and `examples`.
- A child id is its parent's id plus one segment (`base.walker` > `base.walker.canine` > `base.walker.canine.small`). The top categories are `base.walker`, `base.swimmer` and `base.flyer`.
- A top category has none of the rig fields and no `spectrum`.
- A subcategory has `rig`, `mesh`, `gait`, `skeleton`, `required_animations` (idle, walk, run, jump, basic attack, 2 skills, ultimate, morph in, morph out, hit, death) and `spectrum`. (In 2D these are read as sprite rig, base sprite set, and frame layout. Top-down play may drop `jump` for ground forms. Decide when the data is migrated.)
- A size has none of those. It may list `animation_overrides` (for example, a small canine has its own run and jump). An override must name an animation from the subcategory's required list. Everything not listed is inherited.
- A size sits under a subcategory only. A size under a top category, or a size under a size, is an error.
- Fix a shared animation problem at the subcategory, so all sizes gain. Fix a size-specific problem as an override.
- A form may add `extra_animations` on top, for its own signature moves. Order of lookup: form extra, then size override, then subcategory.
- A node cannot be `active` under a `planned` parent.
- Every form declares `base`. The validator rejects an unknown node.
- New subcategories are added as data. A new subcategory needs a new rig, a full animation set and a sprite set, so it is a bigger task than a new form or a new size.
- Gameplay: the node sets default movement feel and hitbox size range. A form can change them within limits.

### Skins and what players see
- The **look is a skin worn over the body type**. The body type is a gameplay detail. It sets the sprite rig, animations, and movement feel.
- **Every player sees every other player's skin**, in co-op and in the shared overworld. Skins are the way teammates recognize each other.
- Skins are always shown. Players cannot turn off other players' skins or replace them with a default look. (A "reduce effects" option may lower VFX, but the sprite and colors stay.)
- Skin readability rules: a skin keeps a clear silhouette and a distinct main color. It must still read from far away, and two teammates in different skins must be easy to tell apart.
- Fairness rule: a skin's silhouette must stay inside the form's hitbox size range. A skin cannot make a player look smaller or larger than the real hitbox. (Teammates and enemies read hitboxes from the look.)
- Because skins are the main product, the **hub, the store preview, and co-op lobbies** all show the full skin, enlarged and animated.

Body-type cue (recommendation, for Ziyue to decide):
- Show a **small role icon** on the teammate nameplate (Tank, Striker, Support, Scout, Controller). Role helps co-op play. It is a small icon and does not cover the skin.
- Do NOT show the body type as an icon. The silhouette already shows it, and it is not useful information for a teammate.
- The nameplate is hidden or small by default, so the skin stays the main identity. Players can show or hide nameplates.
- Optional: an edge-of-screen arrow or an outline on a teammate when they are off screen or behind cover.

### Skins are sold per body type, and narrow by default (decided)
- Each skin is made for one body-type node. **Narrow is the default: a skin fits forms of exactly that node.** It never fits another branch of the tree.
- Why narrow: skins are the product. A narrow skin is made for exact proportions, so it looks its best. It also lets us make many separate variations and sell each one. For example, a different fox skin, lynx skin, and small-canine skin can each be sold on their own.
- Examples:
  - A narrow skin for `base.walker.canine.small` fits every small canine (fox, small dog). It does not fit a medium canine or a small feline.
  - A narrow skin for `base.walker.humanoid.dwarf` fits the Dwarf and all Dwarf variants, and no other humanoid type.
- **Broad skins are an option** (`fit: subtree`): the skin fits its node and every node below it. Use this only for shared patterns and materials (for example a fur pattern or an armor-plate set) that look right at every size. A broad skin is the exception, and Ziyue approves each one.
- A skin can also be exclusive to one form (`form_id`). Default looks work this way. This is the narrowest option.
- A player who owns a skin can wear it on any owned form it fits.
- Store UI: show the skin on every owned form it fits, and show which body type it fits.
- Each form has a `default_skin` that fits its body type, so a form always has a look.
- Ownership: a player owns skins and forms separately. Equipping checks the fit rule.
- Art cost: a narrow skin is tested on one node only, and most skins are palette swaps, which keeps each skin cheap to make and check. Many narrow variations are the main way we grow the skin catalog.

## 4c. Roles and the skill tree
**Direction decided by Ziyue. The detailed tree layout is pending Ziyue's design.**

**One shared tree, with a different start for each form**
- There is **one overall skill tree**, like the ones in Path of Exile or Final Fantasy X: a large map of connected nodes.
- **Each form starts at its own node** on the tree. Forms start in different places, so some forms **reach certain skills faster**. That gives each form a natural role: a form that starts near the guard area reaches guard skills quickly.
- **Players can move anywhere.** Every node can be reached from every start. So a form can **veer away** from its natural role and the player **defines the role they want**.
- Result: roles are not fixed labels. A role is what a player builds on the tree. The start node is a head start, not a limit.

**Base-variant nodes at the start of every tree**
- Every morph's tree begins with **base-variant nodes**: nodes made for a body type, such as small beast.
- **Only a morph of that body type can invest in them.** A small beast can invest in the small-beast nodes. A large beast or a humanoid cannot. A node made for a broader body type (such as beast) can be used by every morph under it.
- **Any points can buy these nodes**: spirit points or morph points. There is no special currency for them.
- The validator checks that each of these nodes names a real body type, that every form has base-variant nodes it can invest in, and that the rules file keeps them payable with any points.

**Respec (decided: it has a cost)**
- A player can respec a morph's tree (undo node choices and spend the points again), and **respec costs Spectrums**. (Ziyue said "likely": Spectrums is the working decision.)
- **Amount and rules are pending.** They will be set later. Not decided yet: the amount, whether the first respec is free, whether the cost scales or is per node or for the whole tree, and any cooldown.
- **Confirmed by Ziyue:** the cost is the respecced morph's own Spectrum color (the color of its body type). Respec is an in-game use of Spectrums. It is not paid in Prisms (see "Currency scope" in section 6).
- Respec returns the points that were spent on that morph's tree. It never changes the spirit balance, which is shared (section 4d).
- Prisms are never used for respec, because Prisms are a market resource and not an in-game cost (confirmed). The validator allows only Spectrums.
- Data: `data/respec.json` holds the cost with `status: pending` and no amount. The validator requires that a respec cost is declared, that it is in Spectrums, that a pending cost has a null amount, and that a cost marked `set` has a whole-number amount.
- Reminder: set the respec cost and rules before M2 (`REMINDERS.md`).

**How it works with the other systems**
- Players spend **skill points** on nodes: spirit points on any owned morph, and each morph's own morph points on that morph only (section 4d).
- **Each morph has its own build** on the shared tree, starting at that morph's node. Switching morph switches to that morph's build. The spirit points are shared, so every morph's build can use the full spirit balance.
- The `role` field on a form is a **placeholder** and may become a label derived from where the player has gone on the tree. Do not rely on it for gameplay.
- Nodes will grant skills, stat changes, and passives. Which skills attach to which nodes is pending.
- Balance: because a paid morph and an earned morph start at different nodes but can reach the same places, power stays equal (section 5). The start node must not give an unfair head start to paid forms.
- Co-op: a team can mix builds. Each player's build is visible to them. (Open: do teammates see each other's build?)

**Data** (`data/skill_tree.json`, `tree_start` on each form)
- A graph of nodes and edges. Each node has an id, a name, and a region. Base-variant nodes also name the body type that may invest in them (`restricted_to_base`). Regions suggest roles (guard, strike, support, scout, control) but do not block anyone.
- Each form names its `tree_start` node.
- **Validator rules:** every edge names real nodes; the tree is **connected**, so every node can be reached from every start (this is what lets players move anywhere); every form has a valid start node.
- **The current tree is a placeholder** (one center node and five 2-node regions in a ring). The layout is pending Ziyue's detailed design. Only the rules above are real.

**Pending: Ziyue's detailed tree design.** Open questions for when Ziyue details it:
1. Node types and sizes (small, notable, keystone), like Path of Exile? Or a grid like Final Fantasy X's Sphere Grid?
2. Respec rules: the cost is decided (Spectrums, pending amount, see above). Left to set: the amount, free first respec, scaling, and any cooldown.
3. Are there locked areas that need a gate (a level or an item)?
4. How many nodes, and how much does each cost? (There is no point cap, so tree size and costs decide how long the "always something to earn" loop lasts.)
5. Does each skill stay within a body type, or can any form learn any skill? (Body types change animations. A skill needs an animation that fits the body.)

## 4d. Experience tracks and skill points
**Decided by Ziyue:**
- Skill points cannot be purchased with currency. They are earned only through **experience** (farming XP) and **quest rewards**.
- There are **two experience tracks**: the player (spirit) track and a per-morph track.

Skill points feed the skill tree (section 4c). They are not sold in the market, not skippable and not bought with Spectrums or Prisms, and not in any bundle or paid pass track.

### The two tracks
| | Spirit track (the player) | Morph track (one per morph) |
|---|---|---|
| Who earns it | The player, the spirit that inhabits any form | Each morph, on its own |
| Experience | Player level | Morph level |
| Skill points | **Spirit points** | **Morph points** |
| Earned | In any form, in any mission | **Only while playing that morph** |
| Spent on | **Every morph the player owns**, each one using the full balance | **Only the morph that earned them** |

**What this means**
- The spirit track is the player's overall progress. **Spirit points are shared by every morph.** Each owned morph can spend the **full spirit balance** on its own upgrade track. So a player with 10 spirit points can put 10 points into the upgrade track of **every** morph they own. Spending on one morph does **not** reduce what another morph can spend.
- When the player **gains a new morph, all their spirit points can be spent on it right away**, because the spirit already earned them. The new morph is playable and buildable from the first minute.
- Spirit points are **not moved or respec'd between morphs.** They are shared, so there is nothing to move: every morph already has access to the whole balance.
- The **morph-specific experience and morph points must be earned** in that morph. A new morph starts at morph level 1 with no morph points. So every morph has its own growth to look forward to, and mastery cannot be skipped.
- Morph points never come from the spirit track, and spirit points are never turned into morph points. The two stay separate.

**Rules (enforced by the validator)**
- Every skill point source belongs to one track. A spirit-track source grants spirit points only. A morph-track source grants morph points only, and it requires that the player is playing that morph.
- Morph points are **never granted or spent through the player track.**
- Spirit points are shared by every owned morph (each can spend the full balance). Morph points can be spent only on the morph that earned them. These are fixed in `data/skill_point_rules.json`, and the validator rejects any change.
- **There is no cap** on spirit points, morph points, or skill points in general. The only limit is how fast a player can earn them. The validator rejects any cap in the rules.
- No price, skip price, or purchase can be attached to spirit points or morph points.

### Sources (`data/skill_point_sources.json`; amounts are pending the tree design)

*Spirit track (earned in any form)*
- Player level-ups (experience).
- Mission clears, and optional mission objectives.
- First defeat of a boss, and first defeat of each enemy category.
- Discoveries and exploration.
- Challenges and achievements.
- Daily and weekly goals.
- Co-op milestones.
- The first time a morph is earned in play (by farming), and the first time a piece of gear is earned in play. Only earning counts: a morph or gear that is bought (market, Prisms) gives no skill points.
- Collection milestones, counted from earned items only.
- Event quests.
- The **free** pass track. The paid track never gives skill points. (Open question: should the pass give points at all? Default: free track only.)

*Morph track (earned only while playing that morph)*
- Morph level-ups (morph experience).
- Morph challenges: goals done with that morph.
- Morph mission objectives done with that morph.

### Design notes
- Why two tracks: the spirit track makes a new morph usable right away, so players are not afraid to try morphs. The morph track keeps each morph worth playing for its own sake, which helps the "always something to farm" goal and the value of owning many morphs.
- Balance: a paid morph and an earned morph both start with zero morph points, and both can use the player's spirit points. Spending money gives no skill points, so power stays equal (section 5).
- Every source gives a fair amount, so no single source is required.
- The point totals and the tree costs are set after Ziyue defines the tree.

**Respec** is covered in section 4c: it costs Spectrums, with the amount and rules pending. Spirit points are never moved or respec'd between morphs.

## 5. Balance rules
- Every form has a strength and a clear weakness.
- Counter-play over raw power. No form is best in all cases.
- Paid forms must be **equal in power** to earned forms (see section 6).
- Rarity changes the look and the effects only.

## 6. Monetization model
**Model: Prisms (premium, sold on Steam) and Spectrums (soft, earned in play). Forms and skins are bought with in-game currency.** No pay-to-win.

Currencies (theme: light and the spectrum of light):
- **Spectrums** (soft): earned only in play. There are several, each with its own color. **Each spectrum is the currency for one type of form**, set by the form's subcategory color. Respec of a form's tree costs its own spectrum.
- **Prisms** (premium): a combination of all spectrums, so in the market they can buy any morph or skin. **Prisms are a market resource and nothing else (confirmed by Ziyue): they are not an in-game cost.** They are bought in Steam bundles. They may also drop in small amounts from play (to confirm).

Spectrum colors (placeholders, set in `data/spectrums.json`; each subcategory names its color in its JSON, and sizes inherit it):

| Spectrum | Color | Used by |
|---|---|---|
| Red | `#E5484D` | Humanoid |
| Orange | `#F76B15` | reserved for expansion, unused |
| Yellow | `#E5B800` | Flyers (Flier, Wader) |
| Green | `#30A46C` | Beast subcategories (Canine, Feline, Heavy, Hoofed, Shelled, Four-legged dinosaur, Raptor, Tyrant) |
| Blue | `#3E63DD` | Swimmers (Shark first) |
| Purple | `#8E4EC6` | reserved for expansion, unused |

Rules:
- A skin uses the spectrum of its subcategory. All forms and skins under one subcategory share a color. Several subcategories may share a color.
- The set is exactly six colors (the validator checks it). A new subcategory picks one of them. Orange and Purple are kept free for expansion.
- **Prisms are market-only (confirmed).** They are not used for respec, skill points, or any in-game cost. In the market they can buy any morph, starters included, to bypass farming (section 6).
- Spectrums are earned as **rare drops from wild enemies** of that category (bosses never drop them) (section 6c). Enemies never drop another category's spectrum.
- Crafting components do not cost currency. They drop from boss **loot tables** (section 3c), and bosses never drop Spectrums or Morphics.
- **No conversion (decided): players cannot convert one spectrum into another.** There is no exchange, trade, or swap item, in the market or anywhere else. Each spectrum is only earned by play and only spent on its own form type. Prisms are the one currency that works across types, and they are bought with money, not made from spectrums. The validator rejects any data file that defines a conversion.
- Consequence: a player must fight enemies of a category to earn that category's spectrum. This pushes players to try many form types. It also means a player with a lot of one spectrum cannot spend it on another type, so Prisms are the way to skip farming.
### Currency scope (resolved)
Confirmed by Ziyue:
- **Prisms are only used to buy things in the market** (morphs, skins, and skipping farming). They are never a cost for respec, skill points, upgrades, or any other in-game action. `data/pricing.json` records `prisms_use: market_only`. The validator rejects Prisms anywhere except a market price.
- **Spectrums are in-game currency and are what players farm for.** Uses: respec (the respecced morph's own Spectrum color) and other in-game uses (to detail). They are **not** used in the market and they **do not skip farming**.
- Spectrums are earned only by play (drops from wild enemies only) and cannot be converted.

- UI: each spectrum shows as a colored bar or gem. Prisms show as a white prism that splits into all the colors.

| Item | How to get it |
|---|---|
| Starter forms (3 to 4) | Free for all players |
| Standard forms | Craft the Morphic from boss drops and Spectrums (section 3c), OR skip the farming by buying with Prisms |
| Premium forms | Prisms |
| Skins | Prisms, event rewards, or pass tiers |
| Form XP and skill upgrades | Earned in play only (never bought) |

Skip farming (decided): **there is always an option to skip farming, and it is done with Prisms in the market.** Every morph in the game can be bought with Prisms to bypass farming. Spectrums never skip farming.
- Every `earn` unlock has a `skip` price (the validator requires it).
- **Every earned morph (form), starters included, has a Prisms skip price.** The validator requires it, and rejects any Spectrum skip or market price. While pricing is deferred, the value is the text `deferred`.
- **Prism prices are deferred (decided).** Every morph can be bought with Prisms to bypass farming, but the Prism prices are not set now. The validator rejects any Prism price while `data/pricing.json` says `prism_pricing: deferred`. When Ziyue decides, we change that flag and add the prices. Reminder: `REMINDERS.md`.
- Data example: `"skip": { "prisms": "deferred" }`. Later: `"skip": { "prisms": 300 }`.
- Spectrums are earned by play and are in-game currency only. They cannot skip farming and cannot buy market items.
- Prisms skip farming for any earned morph, starters included. The Prisms price is **to be decided later** (not set now). When set, it should be a convenience, fair against the farming effort (check by playtest).
- Skipping gives the same item as farming. It changes only how the player gets it, so it does not break the no-pay-to-win rule.
- Price care: set skip prices so that farming is a real, fair path and skipping is a convenience. Show both options on the item. Check this with playtests.

Principles:
1. Anything that changes power can be earned in play. Paid forms give variety, not advantage.
2. Skins are cosmetic, so they can be sold without balance risk.
3. Show real prices: every Prism price also shows the cost in money (bundle value). No hidden odds. **No loot boxes** (recommended for a teen+ audience and for platform and legal safety).
4. Offer a **preview** (a try-on viewer with the animated sprite) for every form and skin before purchase.
5. Seasonal pass (optional): one free track, one paid track. Both give forms or skins.
6. Teen+ care: clear spending totals, a purchase confirmation step, and a refund policy that follows Steam rules.
7. Bundle sizes should not leave odd Prism leftovers that push players to buy more.

Revenue levers (in order of priority):
1. Currency bundles (to buy forms and skins).
2. Skins and form bundles.
3. Seasonal pass.
4. Supporter or starter packs.

**Ownership and Prisms (decided, 2026-11-29): the Steam Inventory Service.** Prisms, bought morphs, and bought skins are Steam inventory items, kept on Valve's servers. The game reads and changes them only through the one ownership interface (see the sketch in section 9, item 2). Needed from M3.

Platform notes: Steam is the storefront. Steam takes a share of sales, so plan bundle prices with that fee. See `ENGINE_AND_STEAM.md` (the Steam sections still apply). In Godot, Steam features use the GodotSteam plugin. Prism balance and purchases are checked against Steam, never against a peer (section 2d). Currency sold on Steam must follow Steam's rules for virtual items. Check the current rules before the store page goes live.

## 6c. Spectrum drops (wild enemies only)
Decided by Ziyue: players **earn Spectrums as rare drops by defeating regular enemies of a morph category out in the wild** (for example regular Ember Foxes). **Bosses never drop Spectrums.** Bosses drop only crafting components (section 3c). This keeps Spectrum farming in the open world and component farming in dungeons.

**Rules**
- Enemies belong to a **subcategory** in the body-type tree (for example canine, flier). Enemy design follows the same tree.
- Defeating an enemy of a subcategory can drop **that subcategory's Spectrum color**. Humanoid enemies drop Red, beast enemies (canine, feline, heavy, hoofed, shelled, dinosaurs) drop Green, flyers drop Yellow, and swimmers (the Shark first) will drop Blue.
- **Subcategory decides the color (confirmed by Ziyue).** The match is on the color of the enemy's subcategory, and every size under it inherits it. A wild canine drops Green, including a small canine (for example a regular Ember Fox) and a medium canine. A new size needs no new drop entry. A new subcategory with an existing color needs none either. A new color needs its own drop entry.
- Drops are **rare**. The validator caps the drop chance at 10 percent per defeated enemy.
- Enemies never drop another category's Spectrum. (Spectrums cannot be converted, so battle is the way to earn each one.)
- A drop shows as a small glowing colored mote the player picks up. In co-op, each player gets their own drop, rolled by the host, so players do not compete for them.
- Drops are tied to battle, not to the form the player is wearing. A player can earn Green from canines while playing as a humanoid.
- Wild enemies are the only Spectrum source. A boss never drops a Spectrum, and the validator rejects it.

**Why this design**
- It gives a reason to fight each kind of enemy, so missions need variety in enemy categories.
- A player who wants a Green form fights beast enemies. The choice of mission or region becomes a farming choice, which supports the "always something to farm" goal.

**Data** (`data/drops.json`, checked by the validator)
- One entry per color that a subcategory uses: `source` (always `wild_enemy`), `match` (always `subcategory_color`), `spectrum`, `chance`, `amount_min`, `amount_max`. Boss drops are separate: `data/boss_drops.json` and `data/loot_tables.json` (section 3c).
- Every color that a subcategory uses needs exactly one entry, and an entry for a color no subcategory uses is an error. The amount range must be valid.
- Example: `{ "source": "wild_enemy", "match": "subcategory_color", "spectrum": "green", "chance": 0.03, "amount_min": 1, "amount_max": 3 }`.

**Tuning: needs playtesting**
- The current numbers (3 percent chance, 1 to 3 per drop) are **placeholders**, not tested. Drop rates must be set by playtest.
- Things to test: how long it takes to earn a typical skip price, how it feels to wait for a rare drop, and how long farming takes compared with the Prisms skip price (section 6).
- Possible tuning tools, to decide later: higher chance from elite or boss enemies, a "pity" counter so a long dry streak ends in a drop, and a per-mission cap. Any pity rule must be visible to the player (no hidden odds).
- Teen+ care: show drop chances in the game's info screen.

## 6b. In-game market
Decided by Ziyue: there is an **in-game market that players can use from the beginning**, where they can buy any morph they like.

**What it sells**
- **Any morph, starters included**, for **Prisms** only (bought on Steam). Buying an earned morph skips its farming.
- **Skins** (morphs are ultimately skins), for Prisms only, with the fit rule shown (which body types the skin fits).
- **Currency**: a "Get Prisms" button opens the Steam bundle purchase. All real-money purchases go through Steam.
- **Limited morphs are not sold here** (see below).

**Access**
- Open from the start of gameplay: the first mission ends, or the player walks into the Hub, and the market is there. It is not locked behind progress.
- It is not part of the setup sequence (section 3a). The spirit never sees the market.
- Players can preview any item before buying (an animated try-on, with their equipped skin and any skin on sale).

**How it fits the other rules**
- Buying an earned form in the market is the same as skipping farming (section 6). The same price rules apply: every `earn` item has a `skip` price. A `buy` item has a Prisms price.
- Prisms prices (deferred) must keep farming a real, fair path and the market a convenience. Set them by playtest.
- No pay-to-win: the market sells variety, not power. Bought forms equal earned forms in power (section 5).
- Teen+ care: show the real price, ask for confirmation, and show total Prisms spent on request.
- No loot boxes and no random offers. The market shows fixed prices.

**Starters in the market (decided)**
Every morph, starters included, can be bought with Prisms to bypass farming. So the market sells **any morph** for Prisms. This replaced the earlier rule that blocked Prisms on starters, and the validator no longer rejects it.
- The picked starter is granted free in setup. Unpicked starters are earned in play, or bought in the market.
- Note for pricing: a starter is a very basic form, so its price should be low. Players may feel that a paid basic form is a bad deal. Keep starter prices modest, and show that they can also be earned for free.

**Limited morphs (decided; deferred: Ziyue will not introduce limited morphs for now, so no limited morph is released until he says so)**
- **Pass and event exclusive morphs are limited.** They are **not available in the market unless Ziyue says so.**
- Data: a form sets `limited: true`. The validator requires it for any `pass` or `event` unlock.
- A limited morph is excluded from the market by default. The market list is built by `tools/build_market.py`, which skips limited forms.
- To sell a limited morph in the market, the form needs a `market_override` with `approved_by: "Ziyue Li"`. (The Prisms price is added later, when Prism pricing is decided.) The validator rejects an override approved by anyone else and an override on a non-limited form.
- Process rule: Claude does not add a `market_override` on its own. It is added only after Ziyue says so for that morph.
- Why: limited morphs keep their special value for the people who earned them in the pass or event. Selling them later is a business decision that stays with Ziyue.
- Design care for teen+: say clearly on the pass or event screen that the morph is limited and how long it is available. No fake urgency.
- Limited morphs are still balanced like any other morph (section 5). Limited means availability, not power.
- Limited morphs cannot be farmed or skipped. They are not `earn` unlocks, so they have no skip price.
- Sample data: Prism Stag is a placeholder pass-exclusive morph.

Other open questions for the market:
- Rotating sales or discounts? (Default: none at first. If used, they must be honest and not fake scarcity.)

Milestone note: the market is built in M3. M1 has no market.

## 7. Content pipeline
- Forms and skins are engine-neutral JSON data plus 2D art assets (sprite sheets and palettes).
- **Forms are made together**: Ziyue sets the idea, and Claude drafts the form (role, stats, skills, lore, look brief) as JSON. The validator checks it. Ziyue approves.
- **Goal: as many forms as possible at launch.** Plan a form "factory": a template, a stat budget per role, and a checklist per form (design, JSON, sprite set, animations, VFX, skin palette, test).
- **Art production (decided by Ziyue, 2026-11-29): Claude makes all of the art.** What that means:
  - *Generated by Claude with scripts and tools:* sprite frames and sprite sheets for every form, animation frames, tiles and tile sets, skin palettes and palette-swap variants, overlay sprites, simple effects (morph transition, hit, Spectrum mote), UI icons, and the automatic checks (frame size, color slot count, footprint, silhouette contrast, sheet layout).
  - *Needs a human pass (Ziyue):* approving the first version of each hero form and each body-type animation set, deciding if the look is good enough, and spot checks of animation feel in the game. Claude can look at its own images and fix problems, but taste and final approval stay with Ziyue.
  - *Honest limit:* scripted pixel art can be consistent and cheap, but it is weaker at complex organic shapes and expressive animation. The Wolf is the quality test. If it is not good enough, we change the method (more hand-tuned frames, or help from an artist for hero forms). Nothing in the data or code depends on who draws the sprites.
- **Art pipeline is the main production task.** The old 3D plan (`ART_PIPELINE.md`) was removed. A 2D sprite pipeline doc is a follow-up. Claude makes the 2D art, so the pipeline must be scriptable and repeatable (for example: generate frames, check the palette, pack sprite sheets).
- Set a per-form budget early (frame size 64 to 96 px, frames per animation, colors per skin, animation count). Art and animation are the bottleneck, not design or data. 2D sprites are cheaper than 3D models, and a palette-swap skin is far cheaper than a new mesh.
- Reuse where it is cheap and still reads as different: shared frame layouts per body type, shared animation timing, palette-swap skin variants.
- New content can ship as DLC or store items, without a full game update where possible.

## 8. Milestones
1. **M0 Design agreed** (this doc, v0.70).
2. **M1 Prototype**: one room or one overworld area, 3 forms (placeholder sprites), the morph action (a sprite swap with a short transition, 5 to 10 s cooldown, no input lock), and **one full-screen battle map with auto-battle and 2 presets** (section 3d). **Single player**, with the networking hooks from section 2d. **No store.** No Steam login and no network play in M1.
3. **M2 Vertical slice**: hub, progression, form mastery, 6 forms, 2 skins each, Steam login, the JSON loader and data migration to neutral ids.
4. **M3 Store**: Prism bundles on Steam, form and skin purchase, preview, and ownership through the Steam Inventory Service (section 6).
5. **M4 Content scale-up**: the form factory, seasonal structure, many forms.
6. **M5 Playtest and Steam page**, then tune balance and prices.
7. **Later (not scheduled)**: multiplayer (section 10), only after the single-player game is finished and only if Ziyue raises it.

## 9. Open questions for Ziyue
Decided questions were removed. v0.70 answered the questions in the first list. Items still open are in the second and third lists.

**Answered by v0.70**
- ~~Genre and camera~~: top-down 2D.
- ~~Engine~~: Godot 4, with engine-neutral JSON so a later move to Unity is mostly a code rewrite.
- ~~Single-player, co-op, or PvP~~: **single-player PvE.** Multiplayer is a later stage (section 10), after the single-player game is finished. No PvP.
- ~~Servers~~: none. Players host others on their own machine. The host is trusted.
- ~~Art style and scale~~: 64 px base, a palette of 64 to 128 colors per area, readable silhouettes in a 64 to 96 px frame, skins mostly palette swaps.
- ~~Minimum PC spec~~: no longer a concern for 2D. Set a low target at M2.
- ~~M1 scope~~: one room or area, 3 forms, morph, **single player** with networking hooks, no store.
- ~~Pixel look~~: hard pixel art with indexed color slots (section 1b).
- ~~Large forms~~: footprint classes up to 3x3 tiles (section 1b).
- ~~Flyers in top-down~~: yes, Flyers cross water and pits on a flying layer (Ziyue, 2026-11-29).
- ~~Relay choice~~: Steam first (Steam Networking), behind one transport interface.
- ~~Session size~~: not now. Single player first. The defaults (overworld 2 to 8, dungeon 2 to 4) wait until M2b.
- ~~Art by ourselves?~~: yes, see the answer below.

**Explained, waiting for a decision (and decided items)**

1. ~~Large forms~~ **Decided (Ziyue, 2026-11-29):** footprint classes `standard` 1x1, `tall` 1x2, `long` 2x1 (four-legged creatures and mounts that are not small), `large` 2x2, and `massive` up to 3x3 (section 1b). Open detail: a large animated sprite costs more art, so check the art budget when the first large form is made.
2. ~~Prism storage~~ **Decided (Ziyue, 2026-11-29): use the Steam Inventory Service** for Prisms and for morph and skin ownership. How it works: Prisms are what players pay money for. If the Prism count lived only in a save file on the player's PC, a player could edit the file and give themselves free Prisms. The Steam Inventory Service is a list of items that **Valve keeps on Steam's servers** for each player. We define items there (for example "Prism" and each bought morph or skin). The game asks Steam "how many Prisms does this player have?" and tells Steam "spend 300 Prisms". Steam checks the rules and saves the result. A player cannot edit it on their own PC. We do not run any server, and Steam is already our store, so it costs no extra hosting. Limits: it works only on Steam (Epic needs its own version later, behind our one ownership interface), and we must set it up in Steamworks. Earned things (Spectrums, progress, skill points) stay in the local save, and cheating there is accepted in a PvE game. Default: use it for Prisms and bought items. It is only needed from M3 (the store), so there is no work for it now.
   **How it would work in Morphics (sketch):** (a) In Steamworks we define items: one `Prism` item that stacks, plus one item per bought morph and skin. (b) Prism bundles are sold through Steam checkout. After payment, Steam adds the Prisms to the player's inventory on its servers. (c) When the player buys a morph in the market, the game asks Steam to **exchange** Prisms for that morph's item (an exchange recipe in the item definitions). Steam checks the player has enough Prisms, takes them, and grants the morph. A player cannot fake this on their own PC. (d) On start, and after each purchase, the game reads the inventory and shows the owned items through our one ownership interface. (e) The game needs the internet for purchases. It can cache the last known inventory for offline play. (f) Small Prism drops from play (if we allow them) can be granted by Steam item drops, so they are also checked by Steam. (g) The JSON in `data/` still defines every morph and its price. A small script keeps the Steam item definitions in step with it.
3. ~~Pixel look~~ **Decided (Ziyue, 2026-11-29): hard pixel art** (Option A). Samples are in `art/style_samples/` (rough sketches made by script). Smooth painted art (Option B) is not used.
4. **Can we make the art ourselves? Yes, with limits.**
   - Claude can generate sprites, palettes, frames, and sprite sheets with scripts (the samples above are an example), and can check them (colors, frame size, silhouette). This is repeatable and cheap, and it suits Option A. For hero forms the quality bar is a judgment call: Ziyue should review the first form (the Wolf) and decide if the look is good enough. If not, hire or license art for hero forms, and keep scripts for the many palette-swap skins.
   - Free tools for editing by hand: **LibreSprite** (free Aseprite fork) or **Aseprite** (about USD 20, the standard tool), **Pixelorama** (free, built with Godot), **Krita** (free, for painted art), **Tiled** (free tile map editor, Godot reads it), and **Godot itself** for palette-swap shaders and animation. AI image generators are not recommended for sprite sheets: they do not keep the same character and frame layout across frames, and the license rules are unclear.

**New: battle system questions (section 3d)**
1. ~~Grid reading~~ **Decided (Ziyue, 2026-11-29): 12 long by 6 high.**
2. ~~Real time or turn-based~~ **Decided: real time.**
3. ~~Fighters per side~~ **Decided:** 1 on the left (the player's form, helper slots reserved for later), 1 to 4 enemies on the right.
4. ~~First interactables~~ **Decided:** explosive barrel, healing spring, pit trap.
5. ~~Boss maps~~ **Decided:** bosses can have unique maps.

**Humanoid base types (draft, waiting for Ziyue)**
1. Are the six base types right, and is the order of work right (Human first)?
2. **Heights** for elf, orc, dwarf, gnome, and halfling (placeholders). The Human is decided at 1.51 to 2.01 m.
3. **Footprints**: human, elf, and orc tall 1x2; dwarf, gnome, and halfling standard 1x1 (decided). Is the orc big enough at 1x2, or should it be wider?
4. **Stats** in the draft table above (no roles), and the 20-point stat budget (speed, power, defense) with plus or minus 1. Also the player-level pools: health and energy values, and the energy name.
5. Do the base types need different **starting skills or rules** beyond stats (for example a dwarf that takes less damage, an elf with a ranged basic attack)? Or is it only stats and look for now?
6. Should **elf, orc, dwarf, gnome, and halfling** be farmable like the Human, or do some need special rules (for example a boss for each)?

**Other open questions**

1. **Epic Games Store**: ownership and currency use one interface, so adding Epic later is planned. Epic Online Services could also be the relay. When should Epic be added (after launch, or at launch)?
2. Design questions (body types) from before stay open: the next swimmer subcategory after Shark, whether a dragon needs its own Flyer subcategory, and winged humanoids and centaurs (on hold). The build order after the proof of concept is decided: Feline, then Shark.

Smaller points, with a default if you do not answer:
- Free-to-play or a paid base game? (Default: free-to-play, because currency bundles carry the revenue.)
- Can Prisms drop from play? (Default: yes, in small amounts.)
- Seasonal pass? (Default: add in M4.)
- Godot scripting language: GDScript or C#? (Default: GDScript for speed of iteration, C# only if a team skill needs it.)

## 10. Later stage: multiplayer (not scheduled)
**Out of scope until the single-player game is finished, unless Ziyue raises it.** This is the earlier plan, kept so the idea is not lost. Nothing here is a task now.

**Model (decided):**
- The **overworld is shared** by the players in one session.
- **Dungeons are group-instanced.** A party enters its own private copy of a dungeon. Other players do not see it.
- **No dedicated servers.** A player can **host** others on their own machine. The host runs the session and is **trusted** (host-authoritative, a "listen server"). Solo play is a session with one player.
- Players join a host by an invite (Steam friend invite or a code). Co-op is PvE only.

**Data and authority rules (proposal):**
- The host decides combat results, spawns, and loot rolls (section 3c, per player). Guests send input only.
- Spectrum drops and loot rolls are **per player** (section 6c), rolled by the host.
- **Premium items are never granted by a host.** Prism balance, bought morphs and bought skins go through the one ownership interface, checked against Steam, not against a peer. The host can only see what a guest owns, not change it.
- Each player keeps their own save (forms, progress, skill points). A guest brings their save to the host's session. See the open question on cheating below.

**Trade-offs we accept:**
- **NAT.** Most home networks block incoming connections. Peers need a **relay or rendezvous**. Options: Steam Networking (Steam Datagram Relay, through GodotSteam; fits a Steam-first launch), Epic Online Services (a relay that also fits the later Epic storefront), or a small self-run relay (costs money to run, but is not a game server). Direct connect over LAN or IP works for testing (M1).
- **Cheating is easier.** A host, or a guest who edits a local save, can cheat. Because the game is PvE, the harm is limited. We guard what is sold: Prisms and bought items are never trusted from a peer. We accept some risk for earned progress. (Open question, section 9.)
- **Host leaves ends the run.** The session and any instance end for everyone. Each player keeps progress saved up to the last checkpoint. **Host migration** (another player takes over) is a possible later feature, not in M1 or M2.
- **Host advantage** in latency. Accepted in PvE.
- **Support burden.** Without our own servers, connection problems depend on players' networks. A relay reduces this.

**Design rule:** all network transport (direct, Steam, EOS, self-run relay) sits behind one transport interface, like the ownership interface. Swapping the relay is a back-end change.
