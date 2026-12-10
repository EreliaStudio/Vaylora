# Deterministic gameplay macro scenarios

The Windows CI discovers every `macros/**/*.macro` file and runs the
`WorldGoldenTest` executable against it. No scenario names or captures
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

This first version drives movement requests directly through the EventCenter
rather than synthesizing OS keyboard events. It does not yet support
`--macro-file` on the normal Vaylora executable, world.json overrides,
mouse input, assertions, or configurable playback speed. Those need
dedicated integration before the macro runner can be considered a complete
game-input test harness.
