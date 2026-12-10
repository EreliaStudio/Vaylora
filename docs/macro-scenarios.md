# Deterministic gameplay macro scenarios

Windows CI runs every `macros/**/*.macro` file with the real Debug
`Vaylora.exe --macro-file <path> --macro-output <dir>` executable.
All scenarios use the generated voxel world, its real chunk meshes, navigation and player.
Individual voxel geometry is tested in Release GoogleTest, not in isolated visual scenes.

Example:

```text
debug
teleport 2.5 0 2.5
gifshot stairs.gif 5632
move S
wait 2816
keyup S
assert player.position == 2.5 0 13.5
move Z
wait 2816
keyup Z
assert player.position == 2.5 0 2.5
snapshot final.png
```

All durations are simulated milliseconds. Simulation uses fixed 16 ms ticks;
GIF capture samples at 25 FPS (40 ms per frame, supported by GIF encoding).
The recording includes the initial state. CI verifies that each declared capture
exists, is nonempty and has the expected PNG/GIF signature, then publishes
the Gameplay-Captures artifact. These checks do not replace visual review.

Commands: `move Z|Q|S|D` (also `keydown`), `keyup <key>`,
`wait <ms>`, `teleport <x> <y> <z>`,
`camera <eyeX> <eyeY> <eyeZ> <targetX> <targetY> <targetZ>`,
`camera-turn A|E`, `debug`, `snapshot <relative.png>`,
`gifshot <relative.gif> <duration-ms>`.
Camera turns rotate 90 degrees over 500 ms. Assertions support
`assert camera.yaw == degrees` and `assert player.position == x y z`
(position tolerance 0.001). Failed assertions fail the macro and CI.

The campaign covers map overview, normal gameplay, stairs, slopes, slabs, walls,
world boundaries, chunk transitions, NPC occupation and camera-relative movement.
The macro runner and its CLI are Debug-only (VLR_ENABLE_MACROS); Release builds
and runs GoogleTest independently and rejects macro options.
Movement uses the same controller and world navigation as interactive play.
Mouse input and configurable playback speed remain outside this phase.
