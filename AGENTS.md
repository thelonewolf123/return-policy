# Return Policy — agent notes

## Project shape
- Godot project: `godot/` (Godot 4.7.2, Forward+, desktop-first).
- Main scene: `godot/scenes/main.tscn`; most of the world is assembled by `godot/scripts/world/saints_rest.gd`.
- Gameplay: `godot/scripts/player/`, `godot/scripts/enemy/`, `godot/scripts/boss/`, `godot/scripts/combat/`.
- Do not copy systems from `../slime-chronicles/` wholesale. The Blender helper pattern and validation ideas were adapted; its simulation/citizen/building content is intentionally absent.

## Native add-ons and engine systems
- Terrain3D 1.1.0, Effekseer for Godot4 1.80.5.1 and Voxel Tools 1.7 are pinned in `godot/addons/` via `godot/tools/bootstrap_addons.sh`.
- Terrain3D is the live desktop terrain for the full 1024 m Saint's Rest map, including its procedural enclosing mountain ridge. `SaintsRest.height_at()` is the gameplay seam and delegates to `terrain.data.get_surface_height()` after import.
- `GroundDestruction` deforms Terrain3D heightmaps under wide Miracles and the boss stomp, updates collision for that region, refreshes the grass height texture, and spawns physical rubble.
- Jolt is Godot's built-in physics engine (`3d/physics_engine="Jolt Physics"`); do not vendor a second Jolt runtime.
- Navigation uses Godot's built-in Recast/Detour stack. `WorldNav` bakes Terrain3D faces plus static-collider proxies; enemies query it through `NavigationAgent3D`.
- Voxel Tools is authoring-only in this project for now: bake any voxel caves/rocks to ordinary GLBs/colliders instead of running a second live voxel terrain beside Terrain3D.
- Music has three procedural beds: `field`, `battle` (triggered by nearby enemies entering combat) and `boss`.
- Effekseer playback is centralized in `VfxDirector`. Compiled effects, when authored, live under `godot/assets/effects/*.efkefc`; procedural fallbacks remain the default for headless/simple effects.

## Hero model
- Kai source is reproducible: `godot/asset-src/characters/kai.py` + `godot/asset-src/lib/blender_helpers.py`.
- Rebuild with Blender from `godot/`: `blender -b -P asset-src/characters/kai.py -- assets/models/characters/kai.glb asset-src/characters/kai-preview.png`.
- Exported model: `godot/assets/models/characters/kai.glb` (~17.5k tris). Required clips are listed in the generator docstring and checked by `tools/test_foundations.gd`.
- Kai's sword is built into the GLB and rigidly bound to `hand_R`; player sockets are exposed through `AnimatedModel.socket()`.

## Commands
```bash
bash godot/tools/bootstrap_addons.sh
godot --headless --path godot --import
godot --headless --path godot res://tools/compile.tscn
bash godot/tools/run_tests.sh
godot --path godot --resolution 1280x720 res://tools/shot_game.tscn -- res://../playtest/game.png 6 -- --play
godot --path godot --resolution 1920x720 res://tools/shot_kai.tscn -- res://../playtest/kai.png Idle 0.2
```

## Rules
- Keep the desktop target honest: verify in a real Forward+ run/export, not only headless.
- New 3D assets must be generated from committed source under `godot/asset-src/`; do not hand-edit exported GLBs.
- Respect `ART_DIRECTION.md` and `ASSET_PIPELINE.md`. Original designs only.
- Keep VFX inside the `VfxDirector` budget; add Effekseer effects as compiled resources rather than ad-hoc particle nodes in gameplay scripts.
