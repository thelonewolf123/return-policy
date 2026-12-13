# Return Policy

An original third-person action RPG in Godot 4.7, rendered in a grounded, physically based style. A summoned hero, a bored goddess, and a Demon King who never went home.

## Current build (vertical slice foundation)

- Original rigged hero **Kai** with a full locomotion/combat clip set.
- **Magic-fighter combat**: Kai starts overpowered with Arcane Bolts, a charged Ruin Blast, Phase Step, a reflecting Ward, Arcane Marks that rupture, all four attack Miracles (Thunderclap, Stonefall, Black Sun, Meteor) and a Fury-fuelled Ascension.
- **Terrain3D** full 1024 m Saint's Rest map: procedural mountain ridge, four settlements (Bellwick, Ashby Cross, Ferrow's Landing, Gullmere), river with two bridges, pond and fishing lake, hedged farmland, forest zones, a quarry, watchtower ruins and the north road through the Thornwall pass (opens after the boss).
- Realistic rendering: physical sky and sun, 4-split soft sun shadows, AgX tonemapping, SSAO/SSIL, volumetric fog, PBR terrain textures (generated grass/dirt/rock/sand albedo+normal sets with height blending) and depth-tinted water.
- Buildings stand on levelled footprint pads with stone foundations; fences follow the slope; every building, fence and prop is tagged for destruction.
- **Jolt** physics and **Recast/Detour** navigation through Godot's built-in integrations.
- Stone-golem boss, enemy AI pathing, shrines, village, abbey and arena.
- Pooled physics particle VFX, with Effekseer runtime support for authored effects.
- Destructible Terrain3D ground: wide Miracles and the boss stomp carve craters and throw physical rubble.
- Procedural field, battle and boss music; all SFX synthesized at runtime.

## Requirements

- Godot **4.7.2**
- macOS, Windows or Linux desktop (Forward+)
- Blender 5.x only if rebuilding generated assets

## Setup

```bash
bash godot/tools/bootstrap_addons.sh
godot --headless --path godot --import
```

`bootstrap_addons.sh` installs pinned official releases of Terrain3D 1.1.0, EffekseerForGodot4 1.80.5.1 and Voxel Tools 1.7. Their binaries are not committed.

## Run

```bash
godot --path godot -- --play
```

Or open `godot/project.godot` in the editor and press F5.

## Controls

| Action | Input |
|---|---|
| Move / look | WASD / mouse |
| Sprint | Shift hold |
| Jump | Space |
| Strike + Arcane Bolt (3-hit combo) | LMB |
| Ruin Blast (hold to charge, release) | RMB |
| Phase Step (dash through enemies) | Shift tap / Ctrl |
| Ward / perfect Ward (reflects shots) | Q |
| Heal | R |
| Miracles | 1–4 |
| Ascension (at full Fury) | E |
| Lock-on | MMB / L |
| Interact | F |
| Claim ticket | Tab |

## Build Kai from source

```bash
cd godot
blender -b -P asset-src/characters/kai.py -- assets/models/characters/kai.glb asset-src/characters/kai-preview.png
godot --headless --path . --import
```

## Tests

```bash
bash godot/tools/run_tests.sh
```

Checks compilation, Terrain3D heights, world layout (`test_world`: every destructible building/fence/prop grounded, unique deterministic prop ids, `map_features()` contract, `tree_groups`), full-map Recast paths, Kai clips/sockets/triangle budget, Jolt grounding, crater deformation, VFX budget and native add-on availability. `test_combat` covers the magic kit: bolts, Marks and Rupture, Mana, Ruin Blast, each starting Miracle, reflected shots and Ascension.

## World contracts (`SaintsRest`)

- `map_features() -> Dictionary`: `bounds` (Rect2, playable XZ), `roads` / `rivers` (Array of PackedVector2Array, world XZ), `water` (Array of `{center: Vector2, radius: float}`), `buildings` (Array of `{pos: Vector2, size: Vector2, yaw: float}`), `settlements` (Array of `{name, pos: Vector2}`), `pois` (Array of `{id, name, kind, pos: Vector3}`; ids `shrine_first_bell`, `shrine_foundation`, `pell`, `arena`, `abbey`, `north_road`, `quarry`, `watchtower`, `spawn`).
- Destructibles: every building/fence/prop root is in group `destructible_prop` with metas `prop_id` (stable, deterministic), `prop_hp`, `prop_kind` (`building` | `fence` | `prop`) and `footprint` (Vector2, local X/Z size; the root's local XZ plane is the base). Colliders are descendant StaticBody3D nodes.
- `tree_groups`: one entry per tree scatter call, `{path, mmis (MultiMeshInstance3D per mesh part), xforms (Array[Transform3D], instance order), bodies (per-instance CollisionShape3D, same order)}`.
- `height_at()`, `refresh_terrain_visuals()`, `terrain`, `TERRAIN_SPACING` are unchanged for the crater system.
- Screenshots of several views in one boot: `godot --path godot res://tools/shot_world.tscn -- res://../playtest/w "cx,cy,cz:tx,ty,tz:name" ... -- --play`.

## Combat at a glance

- **Mana** (blue bar) pays for bolts, Ruin Blast and Miracles, and refills fast on its own.
- **Fury** (red bar) fills from hitting, getting hit, parries and Ruptures. At full Fury press **E** to **Ascend** for 10 s: a huge opening shockwave, free Mana, quartered cooldowns, piercing triple bolts and +50% damage.
- Every spell adds **Arcane Marks**. Five marks **Rupture** the target for bonus damage that splashes onto the pack.
- A **perfect Ward** (Q just before a hit) releases a nova and sends enemy shots back, much stronger. Holding Ward with Mana also reflects.
- Shrines you clear now **empower** a Miracle you already own (+50% damage).
- Enemies have more health than before, knights shrug off half of light damage, and the Thornwarden has 4200 HP with faster attacks, so the power still has something to push against.

## Export

A macOS preset is included. Install the matching Godot export templates first, then:

```bash
mkdir -p build/macos
godot --headless --path godot --export-release macOS ../build/macos/ReturnPolicy.zip
```

## Documentation

- `GAME_DESIGN_DOCUMENT.md` — design and vertical-slice scope
- `ART_DIRECTION.md` — grounded, physically based visual target
- `ASSET_PIPELINE.md` — reproducible Blender-to-GLB workflow
- `AGENTS.md` — engineering conventions
- `CREDITS.md` — engine, add-on and third-party asset credits

## Status

Playable vertical-slice foundation. The full six-region campaign, twelve Miracles and authored Effekseer Miracle effects are future work.
