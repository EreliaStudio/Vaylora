# Vaylora

Solo creature-capture game built with [Sparkle](https://github.com/EreliaStudio/Sparkle).

Initial milestone: a deterministic voxel test world with walls, stairs and slopes, a third-person camera, and grid-based character movement.

## Build

The CMake project retrieves Sparkle from the `V0.1.5` branch. A fixed commit is used to keep builds reproducible.

```sh
cmake -S . -B build
cmake --build build --config Release
```

Graphics builds require Sparkle's GLEW, OpenGL and Stb dependencies.
