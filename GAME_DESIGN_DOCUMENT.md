# RETURN POLICY: Game Design Document

> Status: **v1, adopted for development** (2026-12-13).
> Scope: the full game concept, plus a vertical slice marked ★ throughout.
> Technical direction is summarised in §10; the reference implementation is `../slime-chronicles/godot/`.
> Every name in this document is a proposal and is cheap to change until art and voice work start.

---

## 1. Vision

**A third-person action RPG about a man who was summoned one second too early, and the very large fights he has to win to get back to one unfinished sentence.**

He confessed. The world went white. He never heard the answer. Now a bored goddess is offering him a refund policy with terms and conditions, and the only way to process the claim is to kill the Demon King.

### The promise to the player

| The player wants | The game gives them |
|---|---|
| To laugh | A hero who is loudly, specifically annoyed, and a goddess who is unbothered by it |
| To feel powerful | Miracles: huge, readable, screen-filling spells with real physics and real consequences |
| To explore | A flat, beautiful continent where the horizon always shows you where to go next |
| To get stronger | Shrines that hand you a new way to break a fight, not a +5% stat |
| To finish something | A story about the difference between wanting an answer and wanting to be wanted |

### Tone contract

Two tones run in parallel and never contaminate each other:

- **Writing is comedic.** The hero complains. The goddess is a passive-aggressive middle manager. The Demon King talks like a regional director. Death is not edgy; it is inconvenient and he says so.
- **Fights are sincere.** Bosses are terrifying, arenas are destroyed, music swells, the camera shakes. Nobody in a boss fight makes a joke. The comedy comes from the fact that this ridiculous man is *genuinely* one of the strongest things in the world.

The rule for writers: **jokes happen before and after fights, never during them.**

### Design pillars

1. **Every spell is an event.** A Miracle should be worth the button press on its own: a shape, a sound, a camera move and a consequence. No ability exists only as a number.
2. **Flat world, tall landmarks.** You can always see the next thing. Navigation is by silhouette, colour and glow — never by minimap arrows alone.
3. **Anger is the resource.** The protagonist's pettiness is a mechanic. Getting hit, interrupted and condescended to charges the thing that kills gods.
4. **Shrines are the game's spine.** Discovery, fast travel, story, and the entire ability economy all run through them.
5. **No busywork.** No inventory Tetris, no crafting trees, no fetch quests. If a system does not make a fight better or a place more interesting, it is cut.
6. **Desktop first.** Everything is designed to run at 60 fps in a native desktop build at 1280×720.

### Anti-goals

- No open-world checklist. Regions are hand-shaped, not generated.
- No skill tree with percentage nodes. Power comes from new verbs.
- No crafting, no durability, no encumbrance, no loot rarity colours.
- No stealth system, no base building, no party management.
- No mobile port. No multiplayer.
- No cutscene longer than 90 seconds without a fight in it.

---

## 2. Story

### 2.1 Premise

**Kai** (default name, renameable) is an ordinary twenty-something. He has spent months preparing to confess to his crush. He finally does it — and the summoning takes him mid-sentence, before she can answer.

He lands in **Vael**, a flat, absurdly beautiful fantasy continent, in front of **Astraea**, a goddess who is processing summonings the way a tired clerk processes returns. She explains, badly, that a Demon King threatens the world and that defeating him is the condition for his return.

Kai points out that he did not volunteer, did not die, and has a prior engagement.

Astraea points out that the contract is already stamped.

He gets a cheap sword, a traveller’s coat and boots, and a claim ticket.

### 2.2 The cold open (playable, ~90 seconds)

1. A small, warm, modern street at dusk. No HUD, no music, just ambience.
2. Walk to the meeting spot. One button prompt: **Say it.**
3. He says it. The screen holds on her face for a single frame.
4. White. The title card lands: **RETURN POLICY.**
5. He wakes on marble, mid-complaint, and the game begins.

The answer is never heard in the cold open. The player is given exactly the same unfinished sentence the hero is.

### 2.3 Cast

| Character | Role | Voice |
|---|---|---|
| **Kai** | The summoned hero. Petty, funny, competent, and much lonelier than he lets on. | Dry, fast, complains in complete sentences. Talks to himself during exploration. |
| **Astraea** | Goddess of Summoning and Customer Retention. Inherited the job. Not evil; exhausted. Signs forms `A. Astraea`. | Sweet corporate cadence with knives underneath. Never raises her voice. |
| **Malgareth** (born **Gary Whitlock**) | The Demon King. Hero #12, summoned in 1987, did everything right, never went home. | Warm, tired, fluent in corporate jargon. Genuinely likes Kai. |
| **Pell** | A shrine keeper and the first person in Vael who is nice to Kai without wanting anything. | Cheerful, blunt, deeply unimpressed by gods. |
| **The Twelve** | The gods of the shrines. Each one was stiffed by Astraea in a different way. | One strong comic voice each; they are the game's supporting cast. |
| **The Crush** | Appears in memory, in the cold open, and in the endings. Never a party member. | Quiet. The player fills in the rest. |

### 2.4 Act structure

| Act | Where | What happens | What it costs |
|---|---|---|---|
| **I. The Claim** | Vestibule, Saint's Rest | Kai learns the world, wins his first shrine, kills his first regional god, and starts to enjoy this. | He admits, privately, that being needed feels good. |
| **II. The Paper Trail** | Drowned Coast, Cinder Reach | Shrines reveal the pattern: every miracle belonged to a god Astraea abandoned. Kai starts collecting evidence instead of just power. | He realises the "Demon King" is not the threat the goddess described. |
| **III. The Previous Hero** | The Quiet Library | The archive names all forty-six summonings. Every single one is still in Vael. | He learns he is not special, and that the deal has never been honoured. |
| **IV. The Tower** | Malgareth Tower | Gary explains the scam, offers him a job, and then, when refused, fights him with everything he has. | Kai has to choose between the answer and the people who now know him. |
| **V. The Refund** | The Vestibule | Astraea tries to process the claim. Kai either accepts, refuses, or breaks the system. | The ending. |

### 2.5 The twist

**No hero has ever gone home.** The Demon King is Hero #12. He was summoned, he saved the world, and when he asked for his return he was told there was "one more thing." There was always one more thing. He built an army and a tower because those are the only things the divine system respects — leverage.

He is not wrong. That is the problem.

### 2.6 Endings

| Ending | Trigger | Outcome |
|---|---|---|
| **The Answer** | Accept the claim at the end | Kai goes home. He arrives the instant after he left. She answers. The camera cuts before the player hears it — and Kai's face tells them everything they need to know. |
| **The Long Stay** | Refuse the claim | Kai stays in Vael, takes the tower, and becomes the next "Demon King": the person who stands between the goddess and the next summoned kid. Bittersweet, warm, and a little funny. |
| **The Return Policy** ★true | Complete all twelve shrines, recover the forty-six names, and refuse both the claim and the throne | Kai binds Astraea to her own contract. Every summoned hero gets processed. The backlog is hers now. The world keeps its magic. He goes home on his own terms, or stays — the player chooses at the very end, with full knowledge of what both mean. |

The true ending is the only one where the phrase "return policy" is said out loud by Kai, and it lands.

---

## 3. The world of Vael

### 3.1 The flat rule

Vael is a **flat continent**: a single continuous landmass of gentle hills, plains, marsh, coast and volcanic shelf. There is no climbing, no wall-running, no gliding, no vertical gating. The highest point in the world is a shrine tower you walk up a staircase to reach.

This is a design constraint with three benefits:

1. **Navigation is honest.** You can always see the next landmark. The horizon is the map.
2. **Traversal is fast.** Sprint speed is high, enemies are avoidable, and the world is sized for a 20-minute walk end to end.
3. **Fights stay readable.** No camera fights with cliffs. Boss arenas are shaped, not carved.

Traversal verbs: **walk, sprint, jump, dodge-roll, fast travel between attuned shrines.** That is the full list.

### 3.2 Regions

| Region | Landscape | Colour identity | Problem | Boss |
|---|---|---|---|---|
| **The Vestibule** | White marble plateau above cloud, one summoning hall, one broken shrine | Bone white, gold, pale blue | Tutorial. Astraea's waiting room. | **The Complaint Golem** — built from unanswered letters. |
| **Saint's Rest** ★ | Rolling pasture, hedgerows, small villages, a ruined abbey | Green, ochre, warm sunset | A bramble god has eaten the roads. Villages are cut off. | **Thornwarden** — a stag of thorns whose arena regrows. |
| **The Drowned Coast** | Tidal cathedral, flooded streets, sea cliffs, kelp forests | Teal, coral, storm grey | The tide never goes out. Something is holding the water. | **The Drowned Choir** — the flooded choir, arena rises in stages. |
| **Cinder Reach** | Volcanic wedding venue, ash fields, obsidian terraces | Black, ember orange, ash white | A wedding that has been burning for two hundred years. | **The Ashen Bride** — the floor collapses into the caldera. |
| **The Quiet Library** | Desert archive, sandstone shelves the size of buildings, ink rivers | Sand, indigo, paper cream | The archive is rewriting itself to hide the truth. | **The Cartographer** — redraws the arena while you fight. |
| **Malgareth Tower** | A twelve-storey office block with a parking lot, in a fantasy world | Concrete grey, fluorescent white, corporate blue | The final boss is a middle manager with an army. | **Malgareth** — three floors, three phases. |

### 3.3 Shrines

Shrines are the most important object in the world. They are visible from a long distance as a thin vertical light, colour-coded by region. A shrine does five things:

1. **Marks the map.** Discovery is by seeing the light, not by opening a menu.
2. **Fast travel.** Attuned shrines form the network.
3. **Grants a Miracle.** Each shrine belongs to one of the Twelve, and each god gives exactly one huge spell.
4. **Tells a story.** Every god was abandoned by Astraea. Their shrine is their complaint.
5. **Stamps the claim ticket.** The UI quest log is literally a receipt; each shrine prints a stamp.

Shrine trials are **short, physical and legible**: 3–5 minutes, one idea, no menus. Trial archetypes:

| Trial type | Example |
|---|---|
| **Combat wave** | Survive three escalating waves in a shrinking ring |
| **Chase** | Catch a fleeing god-shard before it reaches the exit |
| **Escort** | Keep a fragile flame lit while enemies try to extinguish it |
| **Puzzle-lite** | Use the shrine's own light to open three doors in the right order |
| **Duel** | A one-on-one fight against the god's memory of itself |

### 3.4 The Twelve and their Miracles

| # | God | Miracle | What it does |
|---|---|---|---|
| 1 | **Thunder** | **Thunderclap** | A pillar of lightning at the cursor/target. Huge single-target burst. |
| 2 | **Stone** | **Stonefall** | Summons a wall of rock. Blocks projectiles, crushes, can be broken for cover. |
| 3 | **Void** | **Black Sun** | A singularity that pulls enemies in and detonates. |
| 4 | **Frost** | **Frost Bloom** | A freezing field that slows, then shatters. |
| 5 | **Sky** | **Meteor** | A delayed, enormous impact with a visible shadow. The classic. |
| 6 | **Wind** | **Gale** | A tornado that launches enemies and clears the arena. |
| 7 | **Tide** | **Tide** | A wave that sweeps the field, extinguishing fire and knocking down. |
| 8 | **Root** | **Verdant** | Roots erupt, entangle, and drain health back to Kai. |
| 9 | **Light** | **Beacon** | A channelled holy laser. Pierces, melts, and leaves a scar. |
| 10 | **Mirror** | **Mirror** | A reflective field. Projectiles and beams bounce back. |
| 11 | **Time** | **Hourglass** | A bubble where time slows for everyone but Kai. |
| 12 | **Soul** | **Lantern** | A spirit companion that fights alongside him for 20 seconds. |

Miracles are not elemental rock-paper-scissors. They are **tools for solving boss problems**: Stonefall answers projectiles, Mirror answers beams, Hourglass answers speed, Tide answers fire, Lantern answers being alone.

---

## 4. Core loops

### 4.1 Moment to moment (seconds)

Sprint, jump, dodge, light combo, heavy, parry, cast, heal. Every fight is a conversation between the boss's telegraphs and the player's verbs.

### 4.2 Fight loop (30 seconds–4 minutes)

1. Read the arena and the boss's tell.
2. Survive the pattern; build Fury by parrying and by taking hits.
3. Spend Fury on a Miracle that solves the current problem.
4. Punish the opening the Miracle creates.
5. Repeat until the phase breaks.

### 4.3 Region loop (30–60 minutes)

1. Arrive. See the regional problem with your own eyes.
2. Follow the shrine light. Clear a trial. Gain a Miracle.
3. Use the new Miracle to open a route or win a fight that was previously impossible.
4. Meet the region's people, learn what the god did to them.
5. Kill the regional boss. Get a weapon and a piece of the truth.
6. Move on.

### 4.4 Long loop (8–12 hours)

**Explore → shrine → miracle → boss → truth → next region.** Twelve shrines, six bosses, forty-six names to recover, three endings.

There is no grinding loop. Enemy respawns exist only to keep travel dangerous, not to farm.

---

## 5. Combat

### 5.1 Core verbs

Kai is a magic fighter who arrives already overpowered: the goddess handed him the whole catalogue by mistake. Every verb casts something.

| Verb | Input (KBM / pad) | Notes |
|---|---|---|
| Sprint | Shift hold / B hold | No stamina bar |
| Jump | Space / A | Combat hop, not platforming |
| Phase Step | Ctrl or Shift-tap / B | Short blink-dash with i-frames. Cuts enemies it passes through and leaves a rift that detonates behind him. Cancels attacks |
| Strike + Arcane Bolt | LMB / X | 3-hit combo; every swing also fires a homing bolt, the third fires three |
| Ruin Blast | RMB hold / Y hold | Charge up to 0.9 s, release a piercing orb that explodes (45–150 damage). Falls back to a sword heavy when out of Mana |
| Ward | Q hold / LB | Cuts damage by 85% while Mana pays, reflects shots for a little Mana |
| Perfect Ward | Q tap on impact / LB tap | Nova around Kai, big Fury gain, reflects shots at 2.5x damage, opens boss posture |
| Lock-on | MMB / R3 | Toggle, with soft target switching; spells aim at the target |
| Miracle 1–4 | 1–4 / D-pad | Costs Mana, each on its own cooldown |
| Ascension | E / L3 | Needs full Fury |
| Heal | R / RB | Three charges, refill at shrines |
| Interact | F / X | Talk, attune, pick up |

**Starting kit** (owned and equipped from the first second): Thunderclap (strike with chain lightning to three more enemies), Stonefall (wall that launches what it lands on), Black Sun (pulls a pack together for 1.4 s, then detonates), Meteor (telegraphed rock, 240 damage, large crater).

**Arcane Marks.** Every spell marks what it hits. Five marks Rupture the target: 60 bonus damage plus half of that splashed onto neighbours. Spreading cheap bolts across a pack sets up chain detonations.

### 5.2 Mana, Fury and Ascension

**Mana** is the casting resource. It regenerates quickly (30 per second out of 100), so the pace stays high and the limit is cooldowns and positioning, not waiting.

**Fury** has no passive regeneration. It fills from landing hits, taking damage (he is *insulted*), parries, Ruptures and reflected shots.

**Ascension** spends a full Fury bar: a huge shockwave (the old Outburst), then ten seconds of free Mana, cooldowns that tick four times as fast, piercing triple bolts and +50% damage. Fury drains as the timer.

The design intent: Kai is busted from the start, and the game is about how loudly he wins. Enemies keep up through numbers, armour (knights take half damage from light hits), stagger-free bosses with more health, and faster boss phases. Shrines no longer hand out new spells; clearing one empowers a Miracle he already has (+50% damage).

This is still the mechanical expression of the character: **he gets stronger the more the world annoys him.**

### 5.3 Grudges

When an enemy type kills Kai, or interrupts him three times, the game offers a **Grudge**. Pinning it gives a permanent **+15% damage** against that type and changes Kai's barks against them (increasingly petty, increasingly specific).

- Maximum three active grudges.
- Grudges can be swapped at shrines.
- Pinning a grudge on a boss is allowed and is the game's funniest progression moment.

Grudges are the only "stat" progression in the game, and they are entirely optional.

### 5.4 Boss design philosophy

Every boss must have all six of these:

1. **A silhouette you can draw from memory.**
2. **Three phases**, each changing the arena, not just the health bar.
3. **One screen-filling signature moment** that the player will describe to a friend.
4. **A readable tell** for every lethal attack — colour, sound, posture, or all three.
5. **A Miracle-shaped problem**, so the shrine economy always matters.
6. **A voice.** Bosses talk. They explain themselves. They are wrong, and sad, and funny.

Boss fights are the only places where the game is allowed to be loud: full particle load, full camera shake, full music.

### 5.5 Enemies

Three archetypes, borrowed and simplified from the reference project, plus one elite:

| Archetype | Behaviour |
|---|---|
| **Grunt** | Pack melee, circles, attacks on a token system so they never all swing at once |
| **Ranged** | Keeps distance, telegraphs a projectile, flees when rushed |
| **Brute** | Slow, high posture, unblockable slam, opens a punish window |
| **Elite** | One per region, a named mini-boss with a single Miracle-like attack |

Enemy variety comes from **combinations**, not from a large roster. The Drowned Coast pairs ranged with brutes on narrow flooded walkways; the Library pairs grunts with terrain that moves.

---

## 6. Presentation

### 6.1 Camera

Third-person orbit with lock-on, borrowed directly from the reference project and re-tuned for spectacle:

- Default distance 5.5 m, fights pull to 6.5 m.
- Lock-on with soft switching; boss lock-on frames the whole boss.
- **Hit-stop** on heavy hits and Miracle casts (60–120 ms).
- **Shake** is a budget, not a constant: small on hits, large on boss phase breaks, zero during dialogue.
- **Slow-motion** only for the final blow of a boss (0.3× for 0.6 s) and the true-ending moment.

### 6.2 VFX language

| Layer | Rule |
|---|---|
| **Ambient** | Muted painterly colour, restrained glow except shrine light |
| **Combat** | Saturated, additive, screen-filling — but always **readable in one frame** |
| **Miracle colours** | Each god owns one hue; no Miracle shares a hue with another |
| **Telegraph** | Enemies glow **red-orange**; allies and shrines glow **gold**; nothing else glows |

The readability test: a screenshot of any fight must show, at a glance, (a) where the player is, (b) what is about to hit them, and (c) what they just cast.

### 6.3 UI: the claim ticket

The HUD is minimal and diegetic:

- Top-left: health, then Fury as a heavy ink bar.
- Bottom-centre: four Miracle slots as stamped seals.
- Compass: a thin strip with shrine light, not a minimap.
- Quest log: a **paper claim ticket** with stamps, perforations and a barcode. Opening it makes a receipt-printer sound.
- Fast travel: a stamp thunks onto the ticket, and the screen wipes like a dot-matrix print.

No floating damage numbers by default. Damage is communicated by hit-stop, sound and enemy reaction. (A toggle exists for players who want numbers.)

### 6.4 Controls

| Action | Keyboard / mouse | Xbox | PlayStation |
|---|---|---|---|
| Move / look | WASD / mouse | L-stick / R-stick | L-stick / R-stick |
| Sprint | Shift hold | B hold | ○ hold |
| Jump | Space | A | ✕ |
| Phase Step | Ctrl | B | ○ |
| Strike / Ruin Blast | LMB / RMB (hold) | X / Y | □ / △ |
| Ward / perfect Ward | Q | LB | L1 |
| Ascension | E | L3 | L3 |
| Miracle 1–4 | 1–4 | D-pad | D-pad |
| Heal | R | RB | R1 |
| Lock-on | MMB | R3 | R3 |
| Interact | F | X | □ |
| Claim ticket | Tab | View | Create |
| Pause | Esc | Menu | Options |

---

## 7. Progression

### 7.1 Claim Tier

Kai's level is his **Claim Tier**, shown on the ticket. XP comes from bosses, shrines and first-time region clears — never from farming. Each tier raises health and Fury capacity and unlocks nothing else. Power comes from verbs.

### 7.2 Equipment

Three slots only:

| Slot | Source | Example |
|---|---|---|
| **Weapon** | Boss drops, shrine gifts | Summoned Sword → Thornblade → Tidebreaker → **The Letter Opener** (final) |
| **Trinket A** | Shrines, side discoveries | *Bus Pass*: +sprint speed. *Old Receipt*: +Fury on parry. |
| **Trinket B** | Boss drops | *Gary's Business Card*: Miracles cost 10% less. |

No durability, no rarity, no inventory screen beyond a single grid of owned items. Trinkets are jokes with mechanics attached.

### 7.3 Miracles

Four equipped at once, twelve owned in the full game. Loadout is changed at any shrine (not in the field), which gives shrines one more reason to matter and prevents mid-fight swapping.

### 7.4 What is deliberately absent

- No skill tree.
- No crafting.
- No stat allocation.
- No weapon upgrades with materials.
- No collectible checklist.

The progression fantasy is: **"I have a new way to solve a fight,"** not "my number is bigger."

---

## 8. Art direction

### 8.1 The style in one line

**Refined anime open-world: cel-shaded characters in painterly, saturated landscapes, lit like a warm afternoon and interrupted by spells that look like fireworks.**

### 8.2 The two palettes

| World | Palette | Use |
|---|---|---|
| **Earth memory** | Muted warm grey, sodium orange, dusty blue | The cold open, flashbacks, the goddess's waiting room |
| **Vael** | Hyper-saturated greens, ochres, teals, embers | The entire game |

The hero's design is the third palette: cream tunic, deep-teal travel coat, bronze fittings, slate trousers and brown boots. He is dressed for Vael, but his mannerisms are not.

### 8.3 Character design

| Character | Silhouette |
|---|---|
| **Kai** | Fantasy traveller: blue-black swept hair, cream tunic, open teal coat, leather straps and a slightly too-long cheap summoned sword. Slouches. |
| **Astraea** | Loungewear and a lanyard, floating, holding a clipboard. Enormous hair. |
| **Malgareth** | A tall, tired man in a well-tailored suit with a crown that does not fit. |
| **The Twelve** | Each is a single exaggerated shape — a bell, a tower, a hand, a hole. |
| **Pell** | Practical, sunburnt, carrying too much. The only person dressed for the weather. |

### 8.4 Environment rules

- **One landmark per region, visible from the region border.**
- **Roads are worn into the terrain**, never drawn on top.
- **Shrine light is the only vertical line in the sky.** If you can see a line, it is a destination.
- **Everything is walkable.** If it looks like a hill, it is a hill you can walk up.
- **No invisible walls.** Boundaries are coast, cliff faces you cannot climb, or boss arenas.

### 8.5 Asset budget (desktop)

| Asset | Triangle target | Notes |
|---|---|---|
| Kai | ≤ 25k tris (built at ~17.5k), solid material palette + face morphs | Built-in sword rigid to the right hand |
| Standard enemy | ≤ 4k tris | 3 archetypes, palette-swapped per region |
| Boss | ≤ 25k tris | One per region, no LOD needed |
| Shrine | ≤ 6k tris | Reused kit, region-specific dressing |
| Prop kit | ≤ 500 tris each | MultiMesh instanced |
| VFX | 1–3 quads + GPUParticles | Shader-driven, no heavy simulation |

### 8.6 Audio

| Layer | Direction |
|---|---|
| **Music** | Synth-orchestral field, battle and boss beds; battle starts when enemies engage |
| **SFX** | Crisp, slightly cartoonish; spell sounds are the loudest thing in the mix |
| **Goddess** | Text blips with a clipped, pleasant cadence; she never shouts |
| **Kai** | Full VO for story beats; short barks in combat |
| **Silence** | Used deliberately before every boss and after every ending |

---

## 9. Technical direction

### 9.1 Engine and target

| Item | Choice |
|---|---|
| Engine | **Godot 4.7.x** |
| Renderer | Forward+ (desktop) |
| Physics | Jolt |
| Primary target | Native desktop, 60 fps at 1280×720, keyboard + mouse |
| Secondary | Native desktop at 1080p with gamepad |
| Hosting | Native macOS/Windows/Linux export; web is not the primary target |

### 9.2 What to borrow from `slime-chronicles/godot/`

A **fresh project**, with proven systems copied in rather than the whole tree forked.

| Borrow | Path | Change |
|---|---|---|
| Player kinematics | `scripts/player/player.gd` | Strip elemental skills; keep movement, coyote time, jump buffer, dodge |
| Camera | `scripts/player/camera_rig.gd` | Retune distances, add Miracle camera moves |
| Interaction | `scripts/player/interactor.gd` | Unchanged |
| Inputs | `scripts/core/inputs.gd` | New action map (§6.4) |
| Events bus | `scripts/core/events.gd` | New signals |
| Enemy AI | `scripts/enemy/enemy.gd` | Split into archetypes; keep telegraphs, attack tokens, boss phases |
| Creature model | `scripts/core/creature_model.gd` | Keep GLB loading and toon shading |
| Grass | `scripts/world/grass.gd` | Keep the shader, retune |
| Audio | `scripts/core/audio.gd` | Keep synth SFX and music playback, re-key names |
| Dialogue UI | `scripts/ui/dialogue_ui.gd` | Keep speaker colours and choices |
| Tests | `tools/*.tscn` pattern | Keep headless scene tests |

**Do not borrow:** the kingdom simulation, citizens, jobs, construction, agriculture, knowledge, and the entire `scripts/sim/` tree. This game has no simulation layer beyond combat and quests.

### 9.3 New systems to build

| System | Responsibility |
|---|---|
| `MiracleRunner` | Data-driven spell execution: cost, cooldown, target rule, VFX, damage, camera |
| `FuryMeter` | Gain/spend rules, Outburst scaling, UI binding |
| `GrudgeBook` | Enemy-type grudges, damage modifiers, bark selection |
| `ShrineService` | Attunement, fast travel, loadout changes, save flags |
| `ClaimTicket` | Quest log, stamps, act progression, ending eligibility |
| `BossDirector` | Phase state machine, arena mutation, music layers, camera beats |
| `VfxDirector` | Pooled GPUParticles and shader quads, budget enforcement |
| `WorldNav` | Recast bake via Godot NavigationServer3D from Terrain3D faces + collider proxies |
| `GroundDestruction` | Runtime Terrain3D craters, collision refresh, grass refresh and physical rubble for wide AoE |
| `Terrain3D` region recipe | Height/color/control import, collision and surface-height queries for Saint's Rest |

### 9.4 Data-driven content

All content lives in JSON, validated at build time:

```
defs-src/miracles.mjs    → data/defs/miracles.json
defs-src/shrines.mjs     → data/defs/shrines.json
defs-src/enemies.mjs     → data/defs/enemies.json
defs-src/bosses.mjs      → data/defs/bosses.json
defs-src/regions.mjs     → data/defs/regions.json
defs-src/dialogue.mjs    → data/defs/dialogue.json
```

The build script fails on broken references (a shrine granting a missing Miracle, an enemy spawning in an unknown region). Same pattern as `slime-chronicles/story-src/build.mjs`.

### 9.5 Save format

Typed JSON envelope plus a migration version, written atomically:

```json
{
  "version": 3,
  "tier": 4,
  "shrines": ["saint_rest_01", "saint_rest_02"],
  "miracles": ["thunderclap", "stonefall"],
  "loadout": ["thunderclap", "stonefall", null, null],
  "grudges": ["bramble"],
  "flags": { "act": 1, "met_pell": true },
  "region": "saints_rest",
  "position": [12.5, 0.0, -43.2]
}
```

### 9.6 Performance budget (desktop)

| Item | Budget |
|---|---|
| Frame | 16.6 ms at 1280×720 on integrated graphics |
| Draw calls | < 350 |
| Active particles | < 6,000, pooled |
| Shadow-casting lights | 1 directional, 2048 shadow map |
| Real-time lights | ≤ 8 visible |
| Post-processing | Forward+ selective glow; no indiscriminate bloom |
| Loading | Region streaming in under 1.5 s |

Combat VFX is the biggest risk. Mitigation: **pooled particles, fixed counts per Miracle, shader quads at screen scale, and a hard VFX budget enforced by `VfxDirector`.** A Miracle that cannot fit the budget is redesigned, not shipped.

### 9.7 Testing

Headless scene tests, same pattern as the reference:

| Test | Asserts |
|---|---|
| `test_compile` | Every script compiles |
| `test_movement` | Jump, dodge, coyote time, slope handling |
| `test_combat_basics` | Combo, parry, guard, lock-on |
| `test_fury` | Gain sources, spend rules, Outburst scaling |
| `test_miracles` | Every Miracle def executes headless and returns a valid effect |
| `test_shrine` | Attune → fast travel → loadout change → save roundtrip |
| `test_boss_phases` | BossDirector advances phases at the right health thresholds |
| `test_save_roundtrip` | Save → load → identical state |
| `test_perf_vfx` | Particle count never exceeds budget in a scripted boss fight |

---

## 10. ★ Vertical slice: definition of done

The slice is **Saint's Rest**, and it must be good enough to put on the internet.

| Requirement | Detail |
|---|---|
| **Region** | Saint's Rest, ~600 × 600 m of rolling pasture, hedgerows, two villages and the ruined abbey |
| **Shrines** | Two: **Thunderclap** (combat trial) and **Stonefall** (escort trial) |
| **Miracles** | Thunderclap, Stonefall. Fury and Outburst fully working. |
| **Enemies** | Grunt ×2 variants, Ranged ×1, Brute ×1, Elite ×1 (the Briar Knight) |
| **Boss** | Thornwarden, three phases, arena regrows, one screen-filling signature moment |
| **Story** | Cold open, summoning scene, Pell, one village subplot, the shrine gods' complaints, boss intro and outro |
| **Systems** | Save/load, fast travel, claim ticket UI, grudge demo, settings (volume, sensitivity, damage numbers) |
| **Length** | 25–40 minutes for a first playthrough |
| **Performance** | 60 fps at 1280×720 on the reference desktop; 30 fps floor in the boss fight |
| **Build** | One-command native export, playable from a local build |
| **Input** | KBM and gamepad both fully playable |

Out of scope for the slice: Drowned Coast, Cinder Reach, Library, tower, the other ten shrines, endings beyond a "to be continued" card.

---

## 11. Milestones

| Milestone | Deliverable | Exit criteria |
|---|---|---|
| **M0 — Foundations** | New Godot project, borrowed scripts compiling, native export, CI, test runner | Empty test arena runs at 60 fps in a native build |
| **M1 — Kai** | Player controller, camera, basic combat, target dummy | Movement and combat feel good on KBM and pad |
| **M2 — Fury and Miracles** | Fury meter, Outburst, two Miracles, VFX budget | A full fight can be won entirely with Miracles |
| **M3 — Shrines** | Shrine object, attune, fast travel, loadout, save | A shrine trial is completable and persists after reload |
| **M4 — Saint's Rest** | Region blockout, terrain, props, villages, shrine siting | 20 minutes of exploration is already fun |
| **M5 — Enemies** | Grunt/ranged/brute/elite, spawn groups, grudges | Region travel is dangerous but fair |
| **M6 — Thornwarden** | BossDirector, three phases, arena mutation, boss music | The boss is the best thing in the build |
| **M7 — Story** | Cold open, dialogue, claim ticket, Pell, boss intro/outro | A stranger can play start to finish without guidance |
| **M8 — Slice polish** | Performance pass, settings, native release build | Playable native build, 60 fps target, no blockers |

After the slice ships, the full game is built region by region on the same spine. No new systems should be needed; only content.

---

## 12. Risks and open questions

| Risk | Mitigation |
|---|---|
| **VFX budget on desktop** | Budget enforced in code, Miracles designed to it, fallback shader quads |
| **Comedy ages badly** | Jokes are character-based, not reference-based; no memes, no dates |
| **Names and tone drift** | This document is canonical; rename before art, not after |
| **A flat world feels small** | Region landmarks, shrine light, high sprint speed, dense points of interest |
| **Boss scope creep** | Six bosses, each with a one-page spec before any code |
| **The twist is too dark for the tone** | The Demon King is warm and funny; the sadness is in the situation, not the performance |

Open questions to settle before M4:

1. Final title: **RETURN POLICY**, **SEND ME BACK**, or **HERO #47**?
2. Hero default name: **Kai**, or player-typed with no default?
3. Does the cold open's crush ever appear in Vael, or stay a memory?
4. Is the true ending a fourth act, or a post-final-boss sequence?
5. Voice acting: full VO, or text with barks only? (Affects web build size.)

---

## 13. Glossary

**Astraea** the goddess of summoning and customer retention · **Claim Tier** the player's level, printed on the claim ticket · **Claim ticket** the diegetic quest log · **Fury** the only resource; gained by being hit, parried or interrupted · **Grudge** an optional permanent bonus against an enemy type, earned by dying to it · **Kai** the summoned hero · **Malgareth / Gary** the Demon King, Hero #12 · **Miracle** a shrine-granted signature spell · **Outburst** the universal Fury dump · **Pell** shrine keeper and first friend · **Return Policy** the contract that started all of this · **Shrine** discovery, fast travel, story and Miracle source · **Vael** the world · **The Twelve** the gods of the shrines, each abandoned by Astraea.
