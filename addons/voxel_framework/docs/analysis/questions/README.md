# Open questions — scope decisions to fill before implementing

This folder contains the complete questionnaire needed to decide **what generic
functionality to develop, in which order, and what must stay out of the framework**. The
companion documents in [`../`](../README.md) explain the technical analyses; these files are
the **decision record**, filled from the guided interview.

## Rules

- Every question has an id (`Q1`…`Q49`) plus follow-ups (`Q9b`, `Q11b`, `Q19b`, `Q40b`,
  `Q41b`), a context, a **Recommendation** and an **Answer** line.
- Write the decision inline after `**Answer:**`. Examples: `OK reco`, `Option B`, or a
  detailed sentence. If a question has several sub-parts, answer each sub-part.
- An **unanswered** question means **not approved for implementation**: do not code that
  feature until a decision is recorded here (or the implementation spec explicitly quotes an
  approval). All questions are now answered; only the approved scope may be implemented.
- When a decision changes the analyses, update the affected analysis document(s) and record
  the change in the commit/changelog.
- No backward-compatibility work is required unless a decision explicitly asks for it.
- Nothing concrete (example content, effects, monsters, projectiles, sounds, fluids, demo
  data) goes into `addons/voxel_framework/`; demos live in `examples/mini_minecraft/`,
  `starter_pack/` or `mods/`.

## Question files

| File | Questions | Topic |
| --- | --- | --- |
| [01-scope-and-method.md](01-scope-and-method.md) | Q1–Q4 | Immediate scope, pure-generic boundary, tests, Godot stack |
| [02-voxels-materials-colliders.md](02-voxels-materials-colliders.md) | Q5–Q20 | Two shapes, import workflow, materials, animated frames, torch/cross planes, realistic lights, greedy collision, voxel tags/targeting |
| [03-entities-world-objects.md](03-entities-world-objects.md) | Q21–Q27 | Entity visual catalogue vs prototypes, components/extensions, runtime, replication, persistence, prefab/world objects |
| [04-animations-audio.md](04-animations-audio.md) | Q28–Q34 | Mandatory articulation rigs, animation events/sound cues, bindings, audio kit/catalogue |
| [05-visual-effects.md](05-visual-effects.md) | Q35–Q42 | Research spikes, native Godot runtime, layer scope, editor scope, shader presets, network trigger, projectile moments |
| [06-fluids.md](06-fluids.md) | Q43–Q46 | Fluid priority, per-cell data model, simulation ownership/rules, physics hooks |
| [07-environment-and-process.md](07-environment-and-process.md) | Q47–Q49 | Confirmed out-of-scope areas, docs layout, per-chantier validation workflow |

## Answer status

Update this table as answers are recorded (or just fill the `Answer:` lines in the files).

| Range | Status |
| --- | --- |
| Q1–Q4 | answered |
| Q5–Q20 (+Q9b, Q11b, Q19b) | answered |
| Q21–Q27 | answered |
| Q28–Q34 | answered |
| Q35–Q42 (+Q40b, Q41b) | answered |
| Q43–Q46 | answered |
| Q47–Q49 | answered |

All 49 questions plus follow-ups are answered. Decisions are summarised in
[`../README.md`](../README.md) and applied to the analysis documents. Only the voxel
chantier (Q1) was specified in `docs/VOXEL_VERTICAL_SLICE.md` (Q49), validated and implemented
in 0.25.0. Q40b was amended during spec drafting: two fixed base render shaders (voxels +
characters); the character shader comes later. Further chantiers require their own validated
spec.
