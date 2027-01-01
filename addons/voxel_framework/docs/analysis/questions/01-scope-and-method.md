# Scope and development method

## Q1 — Immediate scope and order

**Question:** Do we implement one complete vertical slice first (materials + animated frames +
torch + two shapes + greedy collision + voxel tags), then entities, then VFX, then fluids?

**Recommendation:** Yes, in that order; one finished and tested chantier at a time.

**Answer:** **DECIDED — Voxels only first.** Only the voxel vertical slice is approved and scoped for implementation now (materials/atlas, flipbook tiles, two shapes, greedy collision, tags/targeting, lights). Entities, VFX and fluids are scoped later; no work on them until their own spec is approved.

## Q2 — Pure-generic boundary

**Question:** Does "pure generic" mean the addon contains only mechanisms/APIs/editor tools,
never concrete content (no "torch" material, no "explosion" effect, no sound, no predefined
"water" fluid, no demo scene), with all demos in `examples/mini_minecraft/` and `mods/`?
Are generic **shader presets** (flipbook, fresnel, dissolve…) written in addon code allowed
as tools, even though they ship visual behavior?

**Recommendation:** Yes to the strict content boundary. Shader presets in addon code are
allowed as generic tools; all concrete content stays in the games/examples.

**Answer:** **DECIDED — No shader in the addon.** The addon only provides the shader registration mechanism by id; even generic presets (flipbook, fresnel, dissolve...) live game/example side. Exception clarified in Q40b (amended during voxel spec): two fixed, non-modifiable base render shaders (one for voxels, one for characters) are part of the addon renderer; the character shader comes in the character/entity chantier.

## Q3 — Existing tests and demo content

**Question:** When formats change (clean break, no backward compatibility), are we allowed to
break and rewrite current demo packs/scenes/tests so the whole suite stays green at each
step?

**Recommendation:** Yes.

**Answer:** **DECIDED — OK reco.** Demo packs, scenes and tests may be broken and rewritten as formats change (clean break, no backward compatibility), keeping the full suite green at every step.

## Q4 — Godot stack and test expectations

**Question:** Do we stay on Godot 4.8 / C++23 GDExtension + GDScript, with every new feature
usable from GDScript and tested headless (plus Studio integration tests when UI is involved)?

**Recommendation:** Yes. Visual/screenshot checks are optional extras; headless and Studio
integration tests are mandatory.

**Answer:** **DECIDED — OK reco.** Godot 4.8 / C++23 GDExtension + GDScript; every new feature is usable from GDScript and tested headless; Studio integration tests are mandatory when UI is involved; visual/screenshot checks are optional extras.
