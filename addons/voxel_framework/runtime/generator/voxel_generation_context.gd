class_name VoxelGenerationContext
extends RefCounted
## Per-chunk working buffer handed to every `VoxelGenerationPass`. Passes run in order on the
## same context, so each pass sees and edits the ids/orientations produced by previous passes.
## Coordinates are local to the chunk for `*_voxel` helpers and world cells for `*_world_*`.
## Hash/noise helpers are deterministic for a given seed and safe to use for structures that
## cross chunk borders (the same world cell always gets the same value in every chunk).

var coord: Vector3i
var size: int = 16
var seed: int = 1337
var origin: Vector3i
var world: VoxelWorld
var generator: VoxelGenerator
var ids: PackedInt32Array
var orientations: PackedByteArray
## Free-form per-chunk metadata passes can share (biome id, surface height, ...).
var state: Dictionary = {}

var _generation_index: int = 0


func _init(p_coord: Vector3i = Vector3i.ZERO, p_size: int = 16, p_seed: int = 1337, p_world: VoxelWorld = null, p_generator: VoxelGenerator = null) -> void:
	coord = p_coord
	size = p_size
	seed = p_seed
	origin = coord * p_size
	world = p_world
	generator = p_generator
	var count := size * size * size
	ids = PackedInt32Array()
	ids.resize(count)
	ids.fill(0)
	orientations = PackedByteArray()
	orientations.resize(count)
	orientations.fill(0)


func cell_count() -> int:
	return size * size * size


func index(lx: int, ly: int, lz: int) -> int:
	return lx + ly * size + lz * size * size


func is_inside(lx: int, ly: int, lz: int) -> bool:
	return lx >= 0 and ly >= 0 and lz >= 0 and lx < size and ly < size and lz < size


func local_to_world(lx: int, ly: int, lz: int) -> Vector3i:
	return origin + Vector3i(lx, ly, lz)


func get_voxel(lx: int, ly: int, lz: int) -> int:
	if not is_inside(lx, ly, lz):
		return 0
	return ids[index(lx, ly, lz)]


func get_orientation(lx: int, ly: int, lz: int) -> int:
	if not is_inside(lx, ly, lz):
		return 0
	return int(orientations[index(lx, ly, lz)]) & 7


func set_voxel(lx: int, ly: int, lz: int, id: int, turns: int = 0, flip: bool = false) -> void:
	if not is_inside(lx, ly, lz):
		return
	var i := index(lx, ly, lz)
	ids[i] = id
	orientations[i] = 0 if id == 0 else (posmod(turns, 4) | (4 if flip else 0))


func get_world_voxel(wx: int, wy: int, wz: int) -> int:
	return get_voxel(wx - origin.x, wy - origin.y, wz - origin.z)


func set_world_voxel(wx: int, wy: int, wz: int, id: int, turns: int = 0, flip: bool = false) -> bool:
	var lx := wx - origin.x
	var ly := wy - origin.y
	var lz := wz - origin.z
	if not is_inside(lx, ly, lz):
		return false
	set_voxel(lx, ly, lz, id, turns, flip)
	return true


## Replaces every cell in the local box `[from, to]` (inclusive, clamped to the chunk).
func fill_box(from: Vector3i, to: Vector3i, id: int, turns: int = 0, flip: bool = false) -> int:
	var x0 := maxi(0, mini(from.x, to.x))
	var y0 := maxi(0, mini(from.y, to.y))
	var z0 := maxi(0, mini(from.z, to.z))
	var x1 := mini(size - 1, maxi(from.x, to.x))
	var y1 := mini(size - 1, maxi(from.y, to.y))
	var z1 := mini(size - 1, maxi(from.z, to.z))
	if x0 > x1 or y0 > y1 or z0 > z1:
		return 0
	var count := 0
	for lz in range(z0, z1 + 1):
		for ly in range(y0, y1 + 1):
			for lx in range(x0, x1 + 1):
				set_voxel(lx, ly, lz, id, turns, flip)
				count += 1
	return count


## Same as `fill_box` but in world cell coordinates; only the part inside this chunk is written.
func fill_world_box(world_from: Vector3i, world_to: Vector3i, id: int, turns: int = 0, flip: bool = false) -> int:
	var lo := Vector3i(mini(world_from.x, world_to.x), mini(world_from.y, world_to.y), mini(world_from.z, world_to.z))
	var hi := Vector3i(maxi(world_from.x, world_to.x), maxi(world_from.y, world_to.y), maxi(world_from.z, world_to.z))
	return fill_box(lo - origin, hi - origin, id, turns, flip)


## Highest non-empty cell in a local column (or -1 when the column is empty).
func column_top(lx: int, lz: int) -> int:
	if lx < 0 or lz < 0 or lx >= size or lz >= size:
		return -1
	for ly in range(size - 1, -1, -1):
		if ids[index(lx, ly, lz)] != 0:
			return ly
	return -1


## Number of non-empty cells in the chunk.
func voxel_count() -> int:
	var count := 0
	for i in ids.size():
		if ids[i] != 0:
			count += 1
	return count


func count_id(id: int) -> int:
	var count := 0
	for i in ids.size():
		if ids[i] == id:
			count += 1
	return count


## Cached world column for `(world_x, world_z)` (height, sampled fields, biome/rule data and
## pass decisions), computed once by the generator's column-providing passes and shared by
## every pass/chunk. Without a generator, returns a fresh column with height 0.
func column(world_x: int, world_z: int) -> VoxelGenerationColumn:
	if generator != null:
		return generator.get_column(world_x, world_z, seed)
	var fallback := VoxelGenerationColumn.new(world_x, world_z, seed)
	fallback.height = 0
	fallback.has_height = true
	return fallback


## Highest solid cell Y at a world column, read from the cached column (height-providing
## passes, falling back to the last `sample_height` pass, or 0 when none provides height).
func height_at(world_x: int, world_z: int) -> int:
	if generator != null:
		return column(world_x, world_z).height
	return 0


## Places a prefab through the generator's `VoxelPrefabBuffer` and writes only the cells
## belonging to this chunk. Prefabs larger than a chunk are split into chunk buckets, so a
## pass can call this for every anchor/chunk without manually clipping blocks. Options:
## `key` (stable cache key), `skip_existing`. Returns the number of cells written here.
func place_prefab(prefab: Dictionary, origin: Vector3i = Vector3i.ZERO, turns: int = 0, options: Dictionary = {}) -> int:
	if generator == null:
		return 0
	return generator.stamp_prefab(self, prefab, origin, turns, options)


# ---------------------------------------------------------------------------
# Deterministic hashing and value noise (no engine RNG state involved)
# ---------------------------------------------------------------------------

static func hash_int(value: int, salt: int = 0) -> int:
	var h: int = (value + salt * 1442695041 + 0x2545F491) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = ((h ^ (h >> 16)) * 2654435761) & 0x7FFFFFFF
	return (h ^ (h >> 15)) & 0x7FFFFFFF


static func hash_cell(x: int, y: int, z: int, salt: int = 0, p_seed: int = 0) -> int:
	var h: int = (x * 374761393 + y * 668265263 + z * 2147483647 + salt * 1442695041 + p_seed * 2246822519) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = ((h ^ (h >> 16)) * 2654435761) & 0x7FFFFFFF
	return (h ^ (h >> 15)) & 0x7FFFFFFF


## Uniform float in [0, 1] for a 2D world column and salt.
func unit2(x: int, z: int, salt: int = 0) -> float:
	return float(hash_cell(x, 0, z, salt, seed)) / 2147483648.0


## Uniform float in [0, 1] for a 3D world cell and salt.
func unit3(x: int, y: int, z: int, salt: int = 0) -> float:
	return float(hash_cell(x, y, z, salt, seed)) / 2147483648.0


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func value_noise2(world_x: float, world_z: float, frequency: float = 0.05, salt: int = 0) -> float:
	var px := world_x * frequency
	var pz := world_z * frequency
	var ix := floori(px)
	var iz := floori(pz)
	var fx := _smooth(px - float(ix))
	var fz := _smooth(pz - float(iz))
	var a := float(hash_cell(ix, 0, iz, salt, seed)) / 2147483647.0
	var b := float(hash_cell(ix + 1, 0, iz, salt, seed)) / 2147483647.0
	var c := float(hash_cell(ix, 0, iz + 1, salt, seed)) / 2147483647.0
	var d := float(hash_cell(ix + 1, 0, iz + 1, salt, seed)) / 2147483647.0
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)


func fbm2(world_x: float, world_z: float, frequency: float = 0.02, salt: int = 0, octaves: int = 3, gain: float = 0.5, lacunarity: float = 2.0) -> float:
	var sum := 0.0
	var weight := 1.0
	var total := 0.0
	var freq := frequency
	var norm := 0.0
	for octave in maxi(1, octaves):
		sum += value_noise2(world_x, world_z, freq, salt + octave * 101) * weight
		total += weight
		norm += weight
		weight *= gain
		freq *= lacunarity
	return sum / maxf(total, 0.0001)


func value_noise3(world_x: float, world_y: float, world_z: float, frequency: float = 0.06, salt: int = 0) -> float:
	var px := world_x * frequency
	var py := world_y * frequency
	var pz := world_z * frequency
	var ix := floori(px)
	var iy := floori(py)
	var iz := floori(pz)
	var fx := _smooth(px - float(ix))
	var fy := _smooth(py - float(iy))
	var fz := _smooth(pz - float(iz))
	var c000 := float(hash_cell(ix, iy, iz, salt, seed)) / 2147483647.0
	var c100 := float(hash_cell(ix + 1, iy, iz, salt, seed)) / 2147483647.0
	var c010 := float(hash_cell(ix, iy + 1, iz, salt, seed)) / 2147483647.0
	var c110 := float(hash_cell(ix + 1, iy + 1, iz, salt, seed)) / 2147483647.0
	var c001 := float(hash_cell(ix, iy, iz + 1, salt, seed)) / 2147483647.0
	var c101 := float(hash_cell(ix + 1, iy, iz + 1, salt, seed)) / 2147483647.0
	var c011 := float(hash_cell(ix, iy + 1, iz + 1, salt, seed)) / 2147483647.0
	var c111 := float(hash_cell(ix + 1, iy + 1, iz + 1, salt, seed)) / 2147483647.0
	var x00 := lerpf(c000, c100, fx)
	var x10 := lerpf(c010, c110, fx)
	var x01 := lerpf(c001, c101, fx)
	var x11 := lerpf(c011, c111, fx)
	return lerpf(lerpf(x00, x10, fy), lerpf(x01, x11, fy), fz)


func fbm3(world_x: float, world_y: float, world_z: float, frequency: float = 0.06, salt: int = 0, octaves: int = 2, gain: float = 0.5, lacunarity: float = 2.0) -> float:
	var sum := 0.0
	var total := 0.0
	var weight := 1.0
	var freq := frequency
	for octave in maxi(1, octaves):
		sum += value_noise3(world_x, world_y, world_z, freq, salt + octave * 131) * weight
		total += weight
		weight *= gain
		freq *= lacunarity
	return sum / maxf(total, 0.0001)
