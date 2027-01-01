# Projectiles & effect triggering — keeping the four moments in the game layer

Status: **analysis / proposal — not implemented**.

## Decisions applied (scope questionnaire)

- **Q42**: confirmed — zero projectile/moment logic in the addon; the four moments (windup,
  action, projectile, impact) and the choice of effects/sounds/anchors stay 100% game layer.
- **Q38/Q41/Q41b**: the VFX runtime only exposes “play this effect at this location” (and
  stop); trails = replaying the same effect at successive positions; the network trigger is a
  fire-and-forget broadcast with no server state, unreliable by default (caller may opt into
  reliable).
- **Q22/Q24/Q25**: entities use native Godot scripts/subclasses/hooks/signals; authoritative
  replication and persistence ship with entity V1 (so projectile entities can rely on the
  generic entity runtime when that chantier is approved).

## 1. Simple projectile model

The proposed projectile is intentionally simple and lives in the **game layer**:

- an entity/world object with a model (or simple mesh/visual) and a gameplay component;
- server-authoritative movement (fixed velocity/ballistics/steering chosen by the game);
- collision/lifetime/owner/damage logic in game code;
- visual/audio presentation through generic effects and sound events at game-chosen moments.

The framework provides entity runtime/replication, transform/anchors, effect playback and
sound playback; it must **not** contain a “fireball”/“projectile” class or know what cast,
windup, action, impact mean.

## 2. The four moments are composition, not engine concepts

A typical spell/attack has four visual moments:

| Moment | Triggered by | Where / anchor | Example effect |
| --- | --- | --- | --- |
| 1. Cast windup (prepare) | Game/anim cue/script | Caster hand/weapon (`hand_r`, `weapon_tip`) | Looping charge particles, converging energy, rising glow, hum sound |
| 2. Action / release | Game animation cue / attack event | Caster hand/weapon + forward direction | Muzzle flash, slash arc/trail, light flash, whoosh sound |
| 3. Projectile in flight | Projectile spawn/update | Follows projectile entity; trail in world space | Flame trail, glow/light, smoke, trail ribbon |
| 4. Impact on target/world | Collision result | Impact point + surface normal/target anchor | Explosion, sparks, smoke, shockwave, target flash/shield ripple, impact sound |

The **effect editor only authors reusable assets** (e.g. `charge_energy`, `muzzle_flash`,
`fireball_trail`, `small_explosion`, `sword_slash`). The **game layer** decides which asset
to play, when, with which parameters, and at which anchor. This keeps effects reusable
across spells/weapons/creatures and keeps the addon generic.

## 3. Trigger contract (generic APIs)

### 3.1 Play effect

```gdscript
# Client/local presentation (host local or client responding to server event)
var handle := effect_kit.play_attached("charge_energy", caster, "hand_r", {
    "params": {"color": color},
    "loop": true,
})
handle.stop(0.15)

var slash := effect_kit.play_attached("sword_slash", caster, "weapon_tip", {
    "params": {"color": Color.CYAN, "radius": 2.2},
})
```

- `play`/`play_attached` take: effect id, world transform or target node + anchor name,
  parameter overrides, seed, time scale, parent/layer options, loop/duration overrides.
- Effects are **not** attached automatically by entities/animations; game code or a script
  action calls the kit.

### 3.2 Server trigger and replication

Server gameplay triggers effects through a generic event, not by creating GPU nodes:

```gdscript
# On the authoritative server, when an effect should be visible to players:
effect_events.play_at("small_explosion", impact_position, {"params": {"scale": 1.2}})
# or a game-layer helper wrapping server.broadcast_message("voxel_effect", payload)
```

- Clients receive `voxel_effect` payloads and call `VoxelEffectKit.play_networked(payload)`
  (or `play_attached` for an entity/anchor reference).
- The server may filter recipients by observer/world/interest (same as other state); V1 can
  broadcast to active world peers.
- Own-player prediction: a game may play `muzzle_flash` locally immediately for
  responsiveness and treat the server event as confirmation; cosmetic only.
- **Looping effects tied to entities** (aura, shield, projectile trail) should be started on
  the client when the entity is spawned (derived from entity state/component flags) or by
  the play event; stop when the effect handle/entity is removed. Do not send per-frame
  effect sync.

### 3.3 Sound/audio and animation cues

- Discrete sound events use the same server-triggered generic sound payload (see
  `animation-audio.md`); animations can define sound cues (`hurt`, `cast`, `swing`,
  `impact`) resolved locally via entity/model bindings.
- For projectile casts, the game triggers windup/action effects either:
  - from animation **events/cues** at the right track time (e.g. animation cue
    `{"type": "effect", "cue": "muzzle"}` later), or
  - from gameplay timeline/state code (cast timer), or
  - from server script actions (e.g. VoxelScriptRunner action `play_effect`).
  Framework only forwards events; it doesn't interpret “swing hit frame”.

## 4. Worked example: fireball spell (game-layer recipe)

### Definitions

- Effect assets (EreliaStudio / Studio Effets): `charge_energy` (loop attached to hand),
  `muzzle_flash` (one-shot static), `fireball_trail` (particles + light + optional trail
  following projectile), `small_explosion` (impact one-shot + sound).
- Entity visual: `fireball_model` (small orb/mesh) + maybe simple animation; projectile
  entity prototype references visual + game component `projectile`.
- Sound assets: `cast_charge_loop`, `fireball_whoosh`, `explosion_small`; animation cue
  bindings optional.

### Timing (all game-side)

1. **Windup (0.0–0.8 s)**: server starts cast state; caster client/game plays
   `charge_energy` attached `hand_r` (loop, params color); charge sound loop; maybe particles
   converge inward. On cancel/interrupt: stop handle with fade.
2. **Release (0.8 s)**: server spawns projectile entity at hand/muzzle anchor with velocity;
   broadcasts `voxel_effect` muzzle flash at hand; plays `fireball_whoosh`; starts
   `fireball_trail` attached to projectile (or clients start it on spawn); caster stops
   `charge_energy`.
3. **Flight**: server moves projectile each tick; replicates entity transform (unreliable
   updates + interpolation); clients play trail effect following entity (world-space
   particles ensure flames remain behind). Server checks voxel/entity collision (game
   rules).
4. **Impact (hit or expiry)**: server despawns projectile (clients stop trail with short
   fade) and broadcasts `small_explosion` at impact point + `voxel_effect`/sound; optionally
   target-specific effect at hit entity anchor (`shield_ripple`, `hit_sparks`); applies
   damage in game component. Clients render local explosion.

### What the framework knows

- Entity spawn/despawn/transform replication, anchors, effect kit/runtime, sound kit,
  script runner optional trigger, generic network messages.
- It does **not** know phase names, damage, projectile speed/collision, cast cancellation,
  target shields or that windup precedes release. Those live in game components/scripts.

## 5. EreliaStudio authoring split

- **Effect assets** (`effects/` in pack, Studio Effets): reusable visual compositions with
  params/anchors; no gameplay references needed. Effect authors can preview with dummy
  anchor/models and test variations.
- **Entity visuals/animations** (`entities/`, `models/`, `animations/`): visual creature/
  projectile definitions, semantic articulation anchors and sound cue bindings.
- **Game / world data** (game content types or scripts): spell/weapon/projectile prototypes
  reference visual/effect/sound ids and choose anchors/timings via components or scripts.
  These are game-specific and can be server-only or data-driven depending on game needs.
- This layered split prevents effects from becoming game logic and lets other games reuse
  `small_explosion`, `protection_dome`, `charge_energy` with different rules.

## 6. VFX/audio event payload sketch

```json
{
  "phase": "play",
  "instance_id": 8412,
  "effect": "small_explosion",
  "space": "world",
  "transform": [[1,0,0,4.5], [0,1,0,11.0], [0,0,1,27.5], [0,0,0,1]],
  "params": {"scale": 1.2},
  "seed": 55123
}
```

Attached form uses `{"follow_entity": 42, "anchor": "hand_r"}` instead of world transform.
The same pattern applies to sound events (`sound_id`, transform or entity/anchor, volume,
pitch, seed).

## 7. Tests / validation ideas

- Game-layer recipe tests: host + remote client; trigger `charge_energy` loop attached,
  stop it; spawn projectile & trail follow; impact explosion; verify effect events received
  by remote client, handles lifecycle, no leaks when entity/despawn/follow target freed.
- Headless tests assert layered effect definition validation, timelines, child rules,
  budgets, anchor fallback; visual screenshot tests optional for preview scenes.
- Server tests assert no GPU nodes are created on dedicated server and only events are
  emitted when game calls trigger.

## 8. Boundaries and later extensions

- Projectile gameplay (ballistics, homing, piercing, gravity, collision shape, splash
  damage, status effects) stays game-layer components; not in addon.
- Optional later generic helpers: an effect-event helper attached to `VoxelServer`
  (`broadcast_effect`), animation `effect` events (like sound cues) forwarding cue names,
  script runner `play_effect`/`play_sound` actions.
- Avoid encoding “cast”, “projectile”, “impact” as framework action types; they are game
  vocabulary mapped by games/scripts to effect assets and anchors.
