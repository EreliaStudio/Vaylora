# Animations and audio

## Q28 — Mandatory articulation names

**Question:** No node/slot fallback anymore: every model node used by animations/anchors
declares an articulation; animation tracks target articulation names only; strict validation
(model missing articulation = error, animation with missing articulation on a model = error).
Should the addon impose a naming convention (`root`, `head`, `hand_r`…) or only document a
suggested vocabulary?

**Recommendation:** Articulations mandatory and strict; vocabulary documented and free, not
enforced.

**Answer:** **DECIDED — OK reco.** Articulations are mandatory (every model node used by animations/anchors declares an articulation); animation tracks target articulation names only; strict validation errors for models without articulations and animations referencing missing articulations. Naming vocabulary is documented and free, not enforced.

## Q29 — Animation format break

**Question:** Confirm we break the current animation format to remove node/slot tracks and
add events; no runtime migration; rewrite demo animations.

**Recommendation:** Yes.

**Answer:** **DECIDED — OK reco.** Clean break of the animation format (articulation tracks + events), no runtime migration; demo animations are rewritten.

## Q30 — Sound cues in animations

**Question:** Generic animation events `{time, type: "sound", cue: "hurt", sound?: id}`; the
runtime emits a generic signal; cue→sound resolution via bindings (instance > entity > model
> cue's fallback sound). Who actually plays the sound: framework optional binder, or game
only via signal?

**Recommendation:** Signal + optional framework binder; the game decides/owns playback.

**Answer:** **DECIDED — OK reco.** Runtime emits a signal for sound events; an optional framework-provided binder can play the resolved sound; the game decides and owns playback.

## Q31 — Sound binding storage

**Question:** Store sound bindings on the entity visual definition and/or the model?

**Recommendation:** Both; entity overrides model.

**Answer:** **DECIDED — Model only.** Sound cue → sound bindings live on the model only; the entity visual definition does not carry or override bindings (changes the earlier recommendation).

## Q32 — Generic animation events beyond sound

**Question:** Make the animation event format extensible (`type` open; e.g. `effect`,
`hitbox` later) from the start without implementing those types now? Only `sound` and the
generic signal are implemented initially.

**Recommendation:** Yes.

**Answer:** **DECIDED — Open `type`, at least sound + effect.** Animation events must support sound and visual-effect triggering. Keep the event `type` open so other types can be added later, forwarding unknown types to the game via a generic signal, as long as this stays low-complexity. Only `sound` is implemented natively at first.

## Q33 — Audio V1 scope

**Question:** Audio V1: data-only `sound` definitions (OGG/WAV in pack), named buses,
variants/pitch/volume/polyphony/3D fields, pooled playback kit, server→client sound events
for discrete sounds. Ambience/music zones and material sounds later? Should ambience zones
already be in V1?

**Recommendation:** Base catalogue + kit + sound events in V1; zones/material sounds next.

**Answer:** **DECIDED — Ambience zones in V1.** Audio V1 includes data-only sound definitions (OGG/WAV in packs), named buses, variants/pitch/volume/polyphony/3D fields, pooled playback kit, server→client events for discrete sounds, and ambience/music zones. Material sounds come later.

## Q34 — Default audio content

**Question:** No default sounds in the addon (only schema, kit, buses, Studio preview); all
concrete sounds live in game packs/examples.

**Recommendation:** Yes.

**Answer:** **DECIDED — OK reco.** No default sounds in the addon: only schema, kit, buses and Studio preview. All concrete sounds live in game packs/examples.
