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
and desired cardinal direction (zero stops further steps). Movement::System stores
that intent, validates terrain and occupancy before each transition, and advances
the Movement::Component using the original update deltaTime. Movement::Component has
no world or registry reference. It stores the start and target world-space
positions, linearly interpolates using Sparkle's Vector3::lerp, applies the
resulting position and publishes EntityMovementStarted
and EntityMovementFinished with the entity pointer and source/destination navigation
cell coordinates. Movement::System reserves the destination at start and releases
the source on completion; both cells remain occupied during traversal. Residual
update time can be consumed by additional validated transitions in the same update.
Spawn, teleport and removal also pass through Movement::System. Entity destruction
releases its reservations. Entity derives from spk::Entity3D and automatically
owns a Movement::Info and a Movement::Component via addComponent. The component
holds a const reference to the info attachment. Entity retains references to its movement and body components; BodyComponent owns its visual child.
Player and NPC derive from Entity.
Player additionally owns a PlayerController behaviour via addBehaviour.
Both attachments are exposed through reference getters. NPCs use the same
component and request channel; no NPC AI is introduced by this change.

## Navigation cell geometry

Each chunk stores navigation cells keyed by their supporting voxel coordinate.
The cell contains five local surface heights (north, east, south, west, center)
and measured headroom, capped at ten world units. Missing samples use -1.
Headroom is conservatively measured from the highest floor sample to the lowest
sampled underside of the first overhead voxel; cells below one unit are omitted.
Cardinal connections are computed on demand from adjacent cells rather than
stored as neighbor lists. Queries check the requested height on both endpoints.
Entity height is configurable at construction (default two units) and is owned
by Movement::Info alongside move speed. The movement system reads it from
the info attachment for placement and transitions. The movement component reads
move speed at the beginning of each authorized transition. The flat-world generator currently
only generates vertical chunk layers -1 and 0, so ungenerated space above them
is treated as air. This is a sampled clearance test, not a full body sweep.

## Player camera control

PlayerController owns the camera turn state and first-person toggle. Its cardinal
orientation (North, West, South, East) maps local movement input to world axes
using sign changes and axis swaps; no trigonometry is needed for movement.
During a 500 ms quarter-turn the input orientation changes at the halfway point,
while camera rendering uses the smooth interpolated yaw. Holding a turn key
only starts one turn until released. Player owns a CameraHolder child (the pivot),
which owns its camera child and CameraComponent3D. PlayerController holds a reference
to the holder and controls its orientation. Sparkle transform inheritance
supplies the world pose automatically. Only the pivot rotates during a turn; the
camera's local pose changes when switching view modes. WorldWidget creates the
view using Player::camera() and handles player renderer visibility.
Debug capture overrides are converted into local camera transforms and restored
on the next input update or teleport. First-person and third-person views face
the same cardinal direction.

## Entity body

Every Vaylora Entity attaches a BodyComponent to its root, including Player and NPC.
BodyComponent owns the Body child and automatically parents it to its owner
on attachment. The renderer is attached to that child, not to the root.
The root retains only the BodyComponent reference for convenient access.
It exposes mesh binding, color and access to the child entity, whose native
Sparkle activation controls visibility. Scene composition does not depend on
the renderer implementation. This is the
extension point for Model3D and animation. The grid movement components and
navigation collider stay on the entity root. For the player, Body and Camera
pivot are siblings. Rotating the body affects its visual mesh but not the root,
camera orientation, or input mapping. Translation of the root moves both branches.
Automatic facing changes are deliberately not introduced yet.
