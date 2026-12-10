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
gifshot stairs.gif 5632
pressKey S
wait 2816
releaseKey S
assert player.position == 2.5 0 13.5
pressKey Z
wait 2816
releaseKey Z
assert player.position == 2.5 0 2.5
snapshot final.png
```

All durations are simulated milliseconds. Simulation uses fixed 16 ms ticks;
GIF capture samples at 25 FPS (40 ms per frame, supported by GIF encoding).
The recording includes the initial state. CI verifies that each declared capture
exists, is nonempty and has the expected PNG/GIF signature, then publishes
the Gameplay-Captures artifact. These checks do not replace visual review.

Commands: `pressKey <key>`, `releaseKey <key>`,
`wait <ms>`, `teleport <x> <y> <z>`,
`camera <eyeX> <eyeY> <eyeZ> <targetX> <targetY> <targetZ>`,
`snapshot <relative.png>`,
`gifshot <relative.gif> <duration-ms>`.
Key names are Sparkle Keyboard names (e.g. Z, A, E, F7, Space). Keys remain held until released; simultaneous keys are independent. Input is sampled on simulation ticks, so allow at least one tick between a press and its release. The macro runner builds a DeviceContext and invokes the same widget update and ActionMapper as real input. Camera turns rotate 90 degrees over 500 ms via the normal key binding. Assertions support
`assert camera.yaw == degrees` and `assert player.position == x y z`
(position tolerance 0.001). Failed assertions fail the macro and CI.

The campaign covers map overview, normal gameplay, stairs, slopes, slabs, walls,
world boundaries, chunk transitions, NPC occupation and camera-relative movement.
The macro runner and its CLI are Debug-only (VLR_ENABLE_MACROS); Release builds
and runs GoogleTest independently and rejects macro options.
Movement uses the same controller and world navigation as interactive play.
Grid steps use linear interpolation and take exactly 16 simulation ticks
(256 ms). Held keys are sampled before each tick, allowing consecutive
steps without a slowdown or idle tick. Releasing a key completes the
current step but does not start another. The continuous-movement scenario
checks positions on the ticks before, at and after cell boundaries.
Mouse input and configurable playback speed remain outside this phase.
