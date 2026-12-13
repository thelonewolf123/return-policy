# Return Policy — art direction

## Style in one line
Grounded fantasy realism: physically based materials and light, believable terrain and settlements, natural colour, with loud readable Miracle effects over a calm exploration world.

The world moved away from anime cel-shading. Characters keep readable silhouettes, but nothing in the environment uses toon diffuse, ink outlines or saturated "painted" colour.

## Rendering and light
- Desktop Forward+ renderer (Vulkan/Metal/Direct3D 12 depending on platform).
- Sun: one `DirectionalLight3D`, ~5500 K warm white, angular size 0.53 deg (soft PCSS shadows), 4 blended PSSM splits to 220 m.
- Sky: `PhysicalSkyMaterial` (Rayleigh/Mie, turbidity 8) drives ambient and reflections. The Compatibility renderer, which has no sun data in sky shaders, falls back to a matched `ProceduralSkyMaterial`.
- AgX tonemapping (exposure ~1.05), subtle glow above HDR 1.4 only, SSAO + SSIL, exponential depth fog with aerial perspective, low-density volumetric fog (Forward+).
- Gameplay landmarks must still read as silhouettes (bell towers, watchtower ruin, abbey, shrine light).

## Colour roles
- Vael exploration: natural, slightly desaturated greens; packed-earth roads; grey sandstone; murky green-brown water that darkens with depth; weathered timber on stone foundations.
- Threat: red-orange telegraphs and boss accents.
- Shrine/Miracle: one saturated hue per god; gold reserved for allies/shrines.
- Kai: cream tunic, deep teal travel coat, bronze fittings, slate trousers, brown leather/boots, blue-black hair. He is a fantasy adventurer, not a modern-clothes gag.

## Characters
- Readable faces and strong silhouettes at third-person distance; PBR materials (no toon diffuse or ink outlines on villagers/props). The hero's look is owned by the character pipeline.
- Enemies/bosses keep exaggerated telegraph poses; silhouettes must read at 20–30 m.

## Environment and terrain
- Terrain3D owns the full 1024 m map. Four generated PBR texture sets (`grass`, `dirt`, `rock`, `sand`; albedo+height, normal+roughness) are blended per vertex through the control map: rock on slopes and peaks, sand at shores, dark silt under water, packed dirt on roads, settlement cores and plowed rows. The colour map only tints (crops, wet ground, variation).
- Settlements sit on levelled footprint pads with stone foundation plinths; no building may hover. Fences follow the slope; rocks are bedded and aligned to the ground normal; trees are sunk slightly with a small natural lean.
- Layout: villages and hamlets in flat-cored clearings, hedged fields, forest zones of varying density (pines toward the ridge), a quarry pit, watchtower ruins on a hill, the Thornwall ridge and its pass.
- Water: depth-tinted, alpha by depth from the baked height grid, low roughness with procedural ripple normals; no cartoon foam.
- Wide Miracles and boss stomps permanently crater the Terrain3D surface and throw physical rubble.
- Voxel-authored caves/rocks must be baked to normal meshes/colliders before gameplay use.

## Effects
- Exploration effects are quiet. Combat effects are saturated, high-contrast and readable in one frame.
- `VfxDirector` owns pooling and budgets. Effekseer-authored Miracles replace procedural pillars/bursts when compiled effects are present.
- Every lethal enemy attack needs a color + shape + timing tell.

## UI direction
- Diegetic claim-ticket quest log, stamped Miracle seals and minimal HUD.
- No floating damage numbers by default.
