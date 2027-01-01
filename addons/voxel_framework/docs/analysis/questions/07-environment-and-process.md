# Environment, packaging and process

## Q47 — Confirmed out-of-scope for now

**Question:** World descriptors (`world`), environment profiles (sky/fog/day-night),
layered packs/manifest/HTTP download, server mods, gameplay layer (stats/interactions/UI) are
kept as analyses only and nothing is coded without explicit approval. Confirm these are
outside the "pure generic" implementation to do now.

**Recommendation:** Yes, leave them as documentation only for now.

**Answer:** **DECIDED — Pack sync at connection is in scope; the rest stays docs-only.** When a player connects, the server supplies the pack data the player needs if they do not already have it (server→client pack synchronization). World descriptors (`world`), environment profiles (sky/fog/day-night), server mods and the gameplay layer (stats/interactions/UI) remain documentation only until explicitly approved.

## Q48 — Documentation layout

**Question:** Keep the analyses in `addons/voxel_framework/docs/analysis/` and update them at
each decision; put detailed implementation specs in the repository `docs/`? The addon must
never reference example content.

**Recommendation:** Yes.

**Answer:** **DECIDED — OK reco.** Analyses stay in `addons/voxel_framework/docs/analysis/` and are updated at each decision; detailed implementation specs go in the repository `docs/`; the addon never references example content.

## Q49 — Development workflow and validation

**Question:** For each chantier: short validated spec → addon implementation → minimal demo
in `examples/mini_minecraft` when useful → headless + Studio tests → docs/changelog/version
→ commit. No speculative unused code. Should each chantier be validated by you before moving
to the next?

**Recommendation:** Yes; one approved chantier at a time.

**Answer:** **DECIDED — OK reco.** Per chantier: short validated spec → addon implementation → minimal demo in `examples/mini_minecraft` when useful → headless + Studio tests → docs/changelog/version → commit. No speculative unused code; one approved chantier at a time, validated by the user before moving on.
