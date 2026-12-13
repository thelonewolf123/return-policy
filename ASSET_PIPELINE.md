# Return Policy — asset pipeline

## Principles
1. The generator script is the source of truth. Never hand-edit an exported `.glb`.
2. Generators use the target-owned helper library in `godot/asset-src/lib/blender_helpers.py`.
3. Every shipped generated asset must be reproducible from this repository and validated in Godot.
4. Original designs only. Third-party placeholder assets keep their licenses in `CREDITS.md`.

## Layout
```
godot/asset-src/
  .gdignore                  Godot does not import sources/previews from here
  lib/blender_helpers.py     materials, primitives, rig binding, actions, GLB export
  characters/kai.py          original hero generator
  blend/characters/kai.blend saved Blender source written by the generator
  characters/kai-preview.png Blender rest-pose preview
  buildings/lean_to.py       original lean-to shelter generator
  blend/buildings/lean_to.blend saved Blender source for the lean-to
  textures/terrain_textures.py  procedural PBR terrain texture generator (numpy)
godot/assets/models/<category>/<id>.glb
godot/assets/textures/terrain/<set>_albedo_height.png, <set>_normal_rough.png
```

## Terrain textures
`asset-src/textures/terrain_textures.py` writes four seamless 512 px sets (`grass`, `dirt`, `rock`, `sand`) from fixed seeds. Run from `godot/` with any Python that has numpy (Blender's bundled interpreter works):

```bash
/opt/bpyenv/bin/python -I asset-src/textures/terrain_textures.py assets/textures/terrain
godot --headless --path . --import
```

- `*_albedo_height.png`: RGB sRGB albedo, A = height (Terrain3D height blending).
- `*_normal_rough.png`: RGB OpenGL (Y+) normal, A = roughness.
- Import settings (committed `.import` files): lossless, mipmaps on, no 3D re-compression, so all sets share one format as Terrain3D requires.
- `SaintsRest._setup_terrain_textures()` registers them as texture ids 0–3; `MeshKit.textured()` reuses them triplanar for foundations, ruins and quarry stone.

## Generator contract
Run from `godot/`:

```bash
blender -b -P asset-src/<category>/<id>.py -- <out.glb> [preview.png]
```

- Exits non-zero on error and prints `EXPORTED <path> tris=<n>`.
- Saves a `.blend` under `asset-src/blend/<category>/`.
- Blender front is `-Y`, feet/base at `Z=0`, units are metres.
- Godot clips use short names: `Idle`, `Walk`, `Run`, `Attack_Light_*`, `Heavy`, `DodgeRoll`, `Guard`, `Parry`, `Cast`, `Heal`, `HitReact`, `Death`.
- Materials are named by part/role (`Skin`, `Hair`, `Coat`, `Cream`, `Leather`, `Boot`, `SwordSteel`) so Godot tint/toon rules can classify them.

## Kai validation
```bash
blender -b -P asset-src/characters/kai.py -- assets/models/characters/kai.glb asset-src/characters/kai-preview.png
godot --headless --path godot --import
godot --headless --path godot res://tools/test_foundations.tscn
godot --path godot --resolution 1920x720 res://tools/shot_kai.tscn -- res://../playtest/kai.png Idle 0.2
```

`test_foundations.gd` checks Kai triangle budget (≤25k), required clips, `hand_R`/`hand_L`/`hips` sockets, Terrain3D heights, Recast navigation, Jolt grounding and VFX budget.

## Adding an asset
1. Write a short silhouette/palette brief in the generator docstring.
2. Generate the GLB + preview and inspect front/side/three-quarter views.
3. Import in Godot and capture an in-engine shot.
4. Add budget/clip/material expectations to a headless test when the asset is gameplay-critical.
5. Reference it from defs/gameplay code; never scatter raw paths without a validation check for hero/enemy models.

## Native add-ons
`godot/tools/bootstrap_addons.sh` installs pinned official releases:
- Terrain3D 1.1.0 (MIT)
- EffekseerForGodot4 1.80.5.1 (MIT)
- Voxel Tools GDExtension 1.7 (MIT)

Jolt Physics and Recast/Detour are not separate downloads: Godot 4.7.2 ships Jolt as its physics engine and builds navigation meshes with Recast. Voxel-authored geometry should be baked to regular GLBs for gameplay.

## Lean-to
```
/opt/bpyenv/bin/python asset-src/buildings/lean_to.py -- assets/models/buildings/lean_to.glb
```
Run from `godot/`. About 6.7k triangles: stone sill, plank floor, posts and braces, a single shingled pitch, back wall, side boards and a firewood stack.
