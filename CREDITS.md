# Credits

## Engine and native systems
- Godot Engine 4.7.2 — MIT. Built-in Jolt Physics integration and Recast-backed `NavigationServer3D`/`NavigationMesh` baking are used instead of vendoring duplicate runtimes.
- Jolt Physics (upstream library integrated in Godot) — MIT, https://github.com/jrouwe/JoltPhysics
- Recast Navigation (upstream navmesh generation integrated in Godot) — zlib, https://github.com/recastnavigation/recastnavigation

## Godot add-ons (pinned in `godot/addons/`)
- Terrain3D 1.1.0 by TokisanGames — MIT, https://github.com/TokisanGames/Terrain3D
- EffekseerForGodot4 1.80.5.1 by the Effekseer Project — MIT, https://github.com/effekseer/EffekseerForGodot4
- Voxel Tools GDExtension 1.7 by Zylann — MIT, https://github.com/Zylann/godot_voxel (authoring/bake-out tooling for this project)

## Existing placeholder 3D assets
- Stylized nature, village, character and prop models already present under `godot/assets/models/` originate from the Quaternius/Poly Pizza CC0/CC-BY sets recorded by the reference project where applicable. See `godot/assets/models/nature/LICENSE-quaternius.txt` and the upstream asset pages before replacing/redistributing any individual file.

## Original project assets
- Kai (`godot/asset-src/characters/kai.py` → `godot/assets/models/characters/kai.glb`) is an original procedural Blender model authored for Return Policy.
- Lean-to shelter (`godot/asset-src/buildings/lean_to.py` → `godot/assets/models/buildings/lean_to.glb`, source `godot/asset-src/blend/buildings/lean_to.blend`) is an original procedural Blender model authored for Return Policy. It replaces the earlier placeholder lean-to.
- Terrain PBR textures (`godot/asset-src/textures/terrain_textures.py` → `godot/assets/textures/terrain/`) are original procedural assets generated for Return Policy.
- Terrain color/height recipe, world layout, code, shaders (except explicitly credited third-party add-ons), dialogue and UI are original to this project.

## Reference workflow
- The Blender generator/validation workflow was adapted from the sibling `slime-chronicles` project’s asset pipeline patterns. No slime/citizen/building models or simulation content were copied into Kai.
