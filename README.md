# Return Policy

An original third-person anime action RPG in Godot 4.7. A summoned hero, a bored goddess, and a Demon King who never went home.

## Current build (vertical slice foundation)

- Original rigged hero **Kai** with a full locomotion/combat clip set.
- **Magic-fighter combat**: Kai starts overpowered with Arcane Bolts, a charged Ruin Blast, Phase Step, a reflecting Ward, Arcane Marks that rupture, all four attack Miracles (Thunderclap, Stonefall, Black Sun, Meteor) and a Fury-fuelled Ascension.
- **Terrain3D** full 1024 m Saint's Rest map with a procedural mountain ridge, instanced trees and grass.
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

Checks compilation, Terrain3D heights, full-map Recast paths, Kai clips/sockets/triangle budget, Jolt grounding, crater deformation, VFX budget and native add-on availability. `test_combat` covers the magic kit: bolts, Marks and Rupture, Mana, Ruin Blast, each starting Miracle, reflected shots and Ascension.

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
- `ART_DIRECTION.md` — anime cel-shaded visual target
- `ASSET_PIPELINE.md` — reproducible Blender-to-GLB workflow
- `AGENTS.md` — engineering conventions
- `CREDITS.md` — engine, add-on and third-party asset credits

## Status

Playable vertical-slice foundation. The full six-region campaign, twelve Miracles and authored Effekseer Miracle effects are future work.
