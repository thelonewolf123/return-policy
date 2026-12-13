# Return Policy — art direction

## Style in one line
Refined anime open-world: cel-shaded characters, painterly saturated landscapes, warm sunlit air, and loud readable Miracle effects over a calm exploration world.

This is an original style target inspired by the broadly appealing modern anime action-RPG look. Do not copy existing characters, costumes, UI, icons, models or animations.

## Rendering and light
- Desktop Forward+ renderer (Vulkan/Metal/Direct3D 12 depending on platform).
- One warm directional sun with shadows, procedural sky, height/depth fog and restrained glow.
- ACES tonemapping in Saint's Rest; glow is a readability aid for shrines/telegraphs/Miracles, not a bloom wash.
- Distant mountains and clouds are atmosphere/card geometry; gameplay landmarks must remain silhouettes (bell tower, abbey, shrine light).

## Colour roles
- Vael exploration: saturated grass greens, ochre roads, teal water, warm timber/stone villages.
- Threat: red-orange telegraphs and boss accents.
- Shrine/Miracle: one saturated hue per god; gold reserved for allies/shrines.
- Kai: cream tunic, deep teal travel coat, bronze fittings, slate trousers, brown leather/boots, blue-black hair. He is a fantasy adventurer, not a modern-clothes gag.

## Characters
- Anime proportions with readable faces at third-person distance: larger eyes, graphic hair masses, simplified nose/mouth, strong costume silhouettes.
- Cel materials: Godot toon diffuse/specular, soft rim and a thin inverted-hull ink outline. Eyes/pupils/mouths do not receive outlines.
- Kai budget: about 15–25k triangles, solid material palette, Blink/Annoyed morphs, built-in sword socketed to `hand_R`.
- Enemies/bosses keep exaggerated telegraph poses; silhouettes must read at 20–30 m.

## Environment and terrain
- Terrain3D owns the full 1024 m live desktop map, including the procedural mountain ridge at its border. Roads, riverbanks, arena dirt and village clearings are painted into its color map from the Saint's Rest recipe.
- Wide Miracles and boss stomps permanently crater the Terrain3D surface and throw physical rubble.
- Vegetation is instanced/scattered from the existing CC0-style nature kit while original generated replacements are introduced through the asset pipeline.
- Water uses a lightweight animated shader; foam/edge treatment should stay stylized, not simulated.
- Voxel-authored caves/rocks must be baked to normal meshes/colliders before gameplay use.

## Effects
- Exploration effects are quiet. Combat effects are saturated, high-contrast and readable in one frame.
- `VfxDirector` owns pooling and budgets. Effekseer-authored Miracles replace procedural pillars/bursts when compiled effects are present.
- Every lethal enemy attack needs a color + shape + timing tell.

## UI direction
- Diegetic claim-ticket quest log, stamped Miracle seals and minimal HUD.
- No floating damage numbers by default.
