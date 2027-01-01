class_name VoxelGenerationPass
extends RefCounted
## Base class for a world-generation pass. Add passes to a `VoxelGenerator`; they run in
## order on a shared `VoxelGenerationContext` (one per requested chunk). A pass can read the
## output of previous passes and write ids/orientations. Override `apply(context)` (or
## `generate(context)`, kept as an alias for convenience). Passes must be deterministic for
## a given world seed so structures that cross chunk borders match on every chunk.

var pass_name: String = "pass"
var enabled: bool = true
## Set to true by game passes that define the surface height. Later passes can then query
## `context.height_at(wx, wz)`.
var provides_height: bool = false
## Set to true by passes that populate `VoxelGenerationColumn` data (height, fields,
## biome/rule ids, ...). Populated columns are cached once per (x, z) by the generator and
## shared by all passes/chunks; later passes read them with `context.column(wx, wz)`.
var provides_columns: bool = false


func apply(_context: VoxelGenerationContext) -> void:
	pass


## Surface-height provider hook. Only called when `provides_height` is true; returns the
## highest solid cell Y at `(world_x, world_z)` for a given world seed.
func sample_height(_world_x: int, _world_z: int, _p_seed: int) -> int:
	return 0


## Column population hook called once per cached column for passes with `provides_columns`.
## Passes add fields/data to `column` (height, climate/noise fields, biome/rule ids, ...).
func populate_column(_column: VoxelGenerationColumn, _p_seed: int) -> void:
	pass


## Called on the main thread before generation (and before dispatching threaded worker
## jobs) to preload data/configure noise so the pass is read-only during parallel chunk
## generation. Custom passes used with `VoxelGenerator.worker_threads > 1` must be
## thread-safe in `apply()`/`populate_column()`/`sample_height()`.
func prepare_generation(_p_seed: int) -> void:
	pass


## Optional alias so passes can implement either `apply` or `generate`.
func generate(context: VoxelGenerationContext) -> void:
	apply(context)


## Describes the pass for debugging / tooling.
func describe() -> Dictionary:
	return {"name": pass_name, "enabled": enabled, "class": get_script().resource_path.get_file() if get_script() != null else ""}
