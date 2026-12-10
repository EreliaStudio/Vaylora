# Deterministic gameplay macro scenarios

The Windows CI discovers every `macros/**/*.macro` file and runs the
Debug `Vaylora.exe --macro-file <path> --macro-output <dir>` executable against it. No scenario names or captures
are hard-coded in CMake or the workflow.

Example:

```text
debug
teleport 2.5 0 2.5
gifshot stairs.gif 3200
move S
wait 1600
move Z
wait 1600
snapshot final.png
```

All durations are simulated milliseconds; execution is not wall-clock paced.
The runner advances the engine in fixed 16 ms ticks. GIF capture runs while
other commands continue, and is automatically finalized at its duration.
The runner writes outputs under the output directory passed as argument.

Commands: `shape cube|slope|slab|stair` (before scene construction),
`move Z|Q|S|D` (also `keydown`), `keyup <key>`,
`wait <ms>`, `teleport <x> <y> <z>`,
`camera <eyeX> <eyeY> <eyeZ> <targetX> <targetY> <targetZ>`,
`orbit on [radius height]`, `orbit off`, `debug`,
`snapshot <relative.png>`, `gifshot <relative.gif> <duration-ms>`.

The macro engine and its command-line options are compiled only in Debug (`VLR_ENABLE_MACROS`). Release omits the runner entirely. This first version drives movement requests directly through the EventCenter
using the same controller and world navigation as interactive play, rather than synthesizing OS keyboard events. Use the main configuration file to select a world.json. Mouse input and configurable playback speed remain outside this phase.

Camera commands: `camera-turn A|E` (90 degrees over 500 ms). Assertions support `assert camera.yaw == degrees` and `assert player.position == x y z` (absolute position tolerance 0.001). Failed assertions return a nonzero process status and fail CI. Other gameplay properties can be registered as their systems are implemented.
