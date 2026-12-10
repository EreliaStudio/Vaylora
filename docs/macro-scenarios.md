# Deterministic gameplay macro scenarios

Windows CI runs every `macros/**/*.macro` file with the real Debug
`Vaylora.exe --macro-file <path> --macro-output <dir>` executable.
All scenarios use the generated voxel world, its real chunk meshes, navigation and player.
Individual voxel geometry is tested in Release GoogleTest, not in isolated visual scenes.

Example:

```text
pressKey F7
wait 16
releaseKey F7
wait 16
teleport 2.5 0 2.5
gifshot stairs.gif 5500
pressKey S
wait 2750
releaseKey S
assert player.position == 2.5 0 13.5
pressKey Z
wait 2750
releaseKey Z
assert player.position == 2.5 0 2.5
snapshot final.png
```

All durations are simulated milliseconds. The macro runner supplies updates of at most 16 ms, including shorter
updates to honor the exact requested elapsed time;
GIF capture samples at 25 FPS (40 ms per frame, supported by GIF encoding).
The recording includes the initial state. CI verifies that each declared capture
exists, is nonempty and has the expected PNG/GIF signature, then publishes
the Gameplay-Captures artifact. These checks do not replace visual review.

Commands: `pressKey <key>`, `releaseKey <key>`,
`wait <ms>`, `teleport <x> <y> <z>`,
`camera <eyeX> <eyeY> <eyeZ> <targetX> <targetY> <targetZ>`,
`snapshot <relative.png>`,
`gifshot <relative.gif> <duration-ms>`.
Key names are Sparkle Keyboard names (e.g. Z, A, E, F7, Space). Keys remain held until released; simultaneous keys are independent. Input is sampled on updates, so allow a positive wait between a press and its release. The macro runner builds a DeviceContext and invokes the same widget update and ActionMapper as real input. Camera turns rotate 90 degrees over 500 ms via the normal key binding. Assertions support
`assert camera.yaw == degrees` and `assert player.position == x y z`
(position tolerance 0.001). Failed assertions fail the macro and CI.

The campaign covers map overview, normal gameplay, stairs, slopes, slabs, walls,
world boundaries, chunk transitions, NPC occupation and camera-relative movement.
The macro runner and its CLI are Debug-only (VLR_ENABLE_MACROS); Release builds
and runs GoogleTest independently and rejects macro options.
Movement uses the same controller and world navigation as interactive play.
Grid movement uses linear interpolation and each object has its own move speed,
expressed as the duration of a cell transition (250 ms for the player).
The original UpdateContext deltaTime drives movement, including any time remaining
after a cell transition. Held keys allow continuous movement without an idle
update. Releasing a key completes the current step but does not start another.
The continuous-movement scenario checks irregular intervals and cell boundaries.
Mouse input and configurable playback speed remain outside this phase.

## Movement ownership

Player and NPC controllers publish EntityMovementRequested with the entity pointer
and desired cardinal direction (zero stops further steps). MovementSystem stores
that intent, validates terrain and occupancy before each transition, and advances
the MovementComponent using the original update deltaTime. MovementComponent has
no world or registry reference. GridMovement stores only the start and target
world-space positions and linearly interpolates all three axes. The component
applies the resulting position and publishes EntityMovementStarted
and EntityMovementFinished with the entity pointer and source/destination navigation
cell coordinates. MovementSystem reserves the destination at start and releases
the source on completion; both cells remain occupied during traversal. Residual
update time can be consumed by additional validated transitions in the same update.
Spawn, teleport and removal also pass through MovementSystem. Entity destruction
releases its reservations. Entity derives from spk::Entity3D and automatically
owns a MovementComponent via addComponent. Player and NPC derive from Entity.
Player additionally owns a PlayerController behaviour via addBehaviour.
Both attachments are exposed through reference getters. NPCs use the same
component and request channel; no NPC AI is introduced by this change.
