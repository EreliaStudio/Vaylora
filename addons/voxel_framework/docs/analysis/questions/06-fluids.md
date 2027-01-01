# Fluids

## Q43 — Fluid priority and first slice

**Question:** Are fluids developed after the voxel vertical slice and entities/VFX, or do we
want static water early? First stage = water voxel with no collision shape + animated
material, no simulation?

**Recommendation:** After voxels/entities/VFX; first stage static water voxel (no collision),
then simulation.

**Answer:** **DECIDED — OK reco.** Fluids come after voxels/entities/VFX; first stage = static water voxel without collision shape + animated tiles, then simulation.

## Q44 — Fluid data model

**Question:** Optional per-cell fluid metadata (level/falling byte; fluid voxel id → fluid
profile) vs a separate fluid volume layer? One fluid (water) used in V1 or multiple fluid
types from the start? Waterlogging now or never in first phases?

**Recommendation:** Per-cell metadata, generic profiles but only water exercised initially;
no waterlogging initially.

**Answer:** **DECIDED — Water and lava from the start, profile-driven.** Two fluids are required early: water and lava, with distinct viscosity / flow speed (lava flows slower), both driven by generic data-only fluid profiles (nothing hardcoded in the addon). Per-cell optional fluid metadata (level/falling byte + fluid voxel id → profile) is kept per recommendation; no waterlogging initially (recommendation kept, not contested — confirm if wanted).

## Q45 — Simulation ownership and rules

**Question:** Should the generic tick/queue/budget/flow simulation live in the framework or
first in the game layer for validation then extracted? V1 behaviour: source/flow 0–7, falling,
drain, optional infinite sources, chunk-border propagation; no slope preference at first?
Should slope preference be included if feasible without complexity?

**Recommendation:** Generic service in the framework (data + simulation), gameplay hooks in
games; include slope preference if feasible without overcomplicating V1.

**Answer:** **DECIDED — OK reco.** Generic simulation service in the framework (tick/queue/budget, speed driven by fluid profile), gameplay hooks in games. V1 behaviour: source/flow 0–7, falling, drain, optional infinite sources, chunk-border propagation, slope preference included if feasible without overcomplicating.

## Q46 — Fluid physics and hooks

**Question:** Addon exposes fluid queries/events; swimming/buoyancy/damage/extinguish/buckets
stay game-layer; water voxel has no collision shape. Should `physics_hints`
(density/drag/buoyancy) live in the fluid profile for game controllers, or only game
constants?

**Recommendation:** Hints in the fluid profile, read by game controllers; no gameplay rules
in the addon.

**Answer:** **DECIDED — Game constants.** No `physics_hints` in the fluid profile: density/drag/buoyancy constants live in game controllers. The addon exposes fluid queries/events only; swimming/buoyancy/damage/extinguishing/buckets stay game-layer; fluid voxels have no collision shape.
