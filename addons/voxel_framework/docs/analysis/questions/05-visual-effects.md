# Visual effects and particles

## Q35 — Research spikes before format/runtime

**Question:** Do short research spikes first (Godot native capabilities, schema↔runtime
prototype of 5 example effects, Studio preview UX, network/anchors, performance/budgets)
before freezing the format and implementing the runtime?

**Recommendation:** Yes: native spike → schema → 5-effect prototype → preview → V1.

**Answer:** **DECIDED — OK reco.** Short research spikes first: native Godot capabilities, schema↔runtime prototype on concrete effects, Studio preview UX, anchors/network, performance/budgets; then freeze the format and build V1.

## Q36 — Runtime technology

**Question:** Wrappers around native Godot nodes (`GPUParticles3D`, `CPUParticles3D`,
`MeshInstance3D`, lights, shaders, audio nodes) rather than a custom C++ particle engine?

**Recommendation:** Yes, native Godot nodes wrapped by the data runtime.

**Answer:** **DECIDED — OK reco.** Wrap native Godot nodes (`GPUParticles3D`, `CPUParticles3D`, `MeshInstance3D`, lights, shaders, audio nodes); no custom C++ particle engine.

## Q37 — V1 layer types

**Question:** Which layer types are mandatory for V1?
- particles, surface (quad/ring/hemisphere/capsule/arc), mesh/model, billboard, light,
  sound, trail (basic);
- or reduced to particles + surface + mesh + light first?

**Recommendation:** Clarify whether the full proposed list is acceptable for V1 or a smaller
subset is preferred.

**Answer:** **DECIDED — Layer types derived from four concrete reference cases.** Do not freeze the V1 layer list yet; prototype and derive it from these cases:
1. Cone of energy particles emitted around a spell caster (energy emanating from the character).
2. Protective dome around a zone with a hexagonal scale pattern.
3. Fireball leaving a mage and moving (straight line or curved).
4. Pickaxe hit on a rock: a small white strip for the pickaxe motion and sparks appearing on the rock.

## Q38 — Composition and curves timing

**Question:** Curves/params in V1; child-effect rules (`on_start`, `at_end`,
`every_seconds`, `every_meters`, `on_event`) in V2? Or children required in V1?

**Recommendation:** Curves/params in V1; child rules in V2.

**Answer:** **DECIDED — Autonomous effects, minimal play API, no child rules.** The runtime only needs "play this effect at this location" (and stop). Trails are implemented by replaying the same effect at successive positions. No declarative child-effect rules (`on_start`, `at_end`, `every_seconds`, `every_meters`, `on_event`) and no composition logic in the addon; the game chains effects itself. Curves/parameters remain VFX properties for the editor (simple fields).

## Q39 — Effect editor depth

**Question:** V1 editor: layer list + inspector + timeline play/scrub + 3D preview; simple
curve editing (not a full graph editor); flipbook sheet as rows/cols/fps parameters + preview,
no image/sheet authoring tool yet?

**Recommendation:** Yes; advanced curve editor and sheet tooling later.

**Answer:** **DECIDED — OK reco + purely visual.** V1 editor: layer list + inspector + 3D preview Play/Stop + scrubbable timeline; curves edited through simple fields (no full graph editor); flipbook sheet configured by rows/cols/fps fields + preview (no image/sheet authoring tool). Effects are purely visual: no collision, no hitbox, no gameplay damage in the effect system.

## Q40 — Shader presets scope

**Question:** Generic shader presets in the addon (fresnel, flipbook, UV scroll, dissolve,
dome/hex, soft fade…) + registration of custom game shaders by id; no shader code in packs.
Should all presets ship in the addon, or only the mechanism + 3–4 base presets (extras
game-side)?

**Recommendation:** Mechanism + 3–4 base presets; additional presets can be added later or
registered by games.

**Answer:** **DECIDED — Confirm Q2.** No shader presets in the addon; only the shader registration mechanism by id. Effect shaders (hex dome, fresnel, dissolve...) live game/example side; data packs store shader ids only, never shader code. See Q40b for the fixed base render shader.

## Q40b — Base voxel/character render shader

**Question:** The voxel renderer needs a shader to implement flipbook UV substitution (Q11).
With Q2 forbidding shader presets in the addon, can the addon still ship its base voxel render
shader, or must even that be registered by the game?

**Answer:** DECIDED (amended while drafting the voxel spec) — Two fixed base render shaders in the addon: one for voxels (atlas/flipbook UV substitution, emission, alpha, standard parameters) and one for characters (part textures, standard parameters, emission). Both are non-modifiable and games never provide or replace them; shaders registered by games (id-based) are only for custom effects. The voxel chantier ships and uses only the voxel base shader; the character shader is implemented when characters/entities are migrated. Effects may later be homogenized onto the flipbook approach.

## Q41 — Effect network triggering

**Question:** Provide a generic `voxel_effect` payload in the addon (play/stop/params/seed/
follow entity+anchor) and a server broadcast helper; clients play locally. Reliable by default
for gameplay play/stop, optional unreliable for purely cosmetic bursts?

**Recommendation:** Yes to both.

**Answer:** **DECIDED — Fire-and-forget broadcast, no server state.** The server asks all players to play an effect; each client plays it locally and the server retains no state (no replay for late joiners, no server-tracked stop). The generic payload/helper broadcasts the request.

## Q41b — Reliability of effect events

**Question:** The fire-and-forget "play this effect" message (no server state) is unreliable or
reliable?

**Answer:** DECIDED — Unreliable by default; the caller may opt into reliable delivery.

## Q42 — Projectile four moments

**Question:** Confirm zero projectile/moment logic in the addon: the framework only provides
the reusable effect editor + trigger/anchor/sound APIs. Projectiles and the choice of
windup/action/trail/impact stay 100% example/game layer.

**Recommendation:** Yes, confirmed.

**Answer:** **DECIDED — OK reco.** Zero projectile/moment logic in the addon: only the reusable effect editor + "play this effect here" / anchor / sound APIs. Projectiles and the choice of effects at the four moments (windup, action, projectile, impact) stay 100% example/game layer.
