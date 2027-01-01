class_name VoxelGenerator
extends RefCounted
## Ordered, extensible chunk generator built from `VoxelGenerationPass` objects. Attach it to
## a `VoxelWorld` with `attach(world)`: the world emits `chunk_requested(coord)` when a chunk
## enters any observer's stream, and the generator runs all passes and supplies the finished
## volume (`supply_chunk_volume`).
## In an authoritative server process the generator produces the chunks that are streamed to
## clients; clients never run it (they receive chunks from the server). The framework provides only this
## generic pipeline engine, the pass interface, column cache and prefab buffer/marker
## services: concrete generation passes live in the game layer.
##
## `worker_threads = 1` (default) runs chunks synchronously on the main thread. Set
## `worker_threads > 1` to dispatch chunk generation jobs to Godot's native WorkerThreadPool:
## passes run in parallel, finished volumes are supplied on the main thread (per-frame poll),
## and the shared column cache / prefab buffer / marker registry are mutex-protected. Passes
## are prepared on the main thread before the first job (`prepare_generation(seed)`); custom
## passes must be thread-safe in their apply/populate/sample methods when threaded.

signal chunk_generated(coord: Vector3i)
signal passes_changed
## Emitted on the main thread once per newly registered prefab placement that carries markers
## (server-side marker registry: spawns, chests, NPC points, portals, ...).
signal prefab_markers_generated(markers: Array)

const NO_SEED := -2147483648

var passes: Array[VoxelGenerationPass] = []
var world: VoxelWorld
var chunk_size: int = 16
var seed: int = 1337
## When true, a pass may implement `generate(context)` instead of `apply(context)`.
var prefer_generate_alias: bool = false
## >1 enables parallel chunk generation through Godot's native WorkerThreadPool.
var worker_threads: int = 1
var generated_chunks: int = 0
var last_stats: Dictionary = {}
var total_generation_ms: float = 0.0
## Shared prefab placement cache: passes call `context.place_prefab()`; placements larger
## than a chunk are split into chunk buckets and very large ones are spilled/lazy-cached.
var prefab_buffer: VoxelPrefabBuffer = VoxelPrefabBuffer.new()
## Maximum number of cached world columns (FIFO eviction; recomputed deterministically).
var column_cache_limit: int = 32768

var _attached: bool = false
var _column_mutex: Mutex = Mutex.new()
var _state_mutex: Mutex = Mutex.new()
var _prefab_mutex: Mutex = Mutex.new()
var _columns: Dictionary = {}
var _column_order: Array = []
var _column_seed: int = NO_SEED
var _column_cache_hits: int = 0
var _column_cache_misses: int = 0
var _generated_markers: Array = []
var _marker_keys: Dictionary = {}
var _pending_marker_events: Array = []

# Threaded generation state (main thread only unless noted).
var _thread_tree: SceneTree
var _thread_queue: Array = []
var _thread_queued: Dictionary = {}
var _thread_jobs: Array = []
var _thread_inflight: Dictionary = {}
var _thread_epoch: int = 0
var _thread_prepared_seed: int = NO_SEED
var _thread_prepared_size: int = -1


func add_pass(generation_pass: VoxelGenerationPass, at: int = -1) -> VoxelGenerationPass:
	if generation_pass == null:
		return null
	if at < 0 or at >= passes.size():
		passes.append(generation_pass)
	else:
		passes.insert(at, generation_pass)
	clear_column_cache()
	passes_changed.emit()
	return generation_pass


func add_callable(pass_name: String, callable: Callable, at: int = -1) -> VoxelCallablePass:
	var generation_pass := VoxelCallablePass.new(pass_name, callable)
	add_pass(generation_pass, at)
	return generation_pass


func remove_pass(pass_or_name) -> bool:
	var index := get_pass_index(pass_or_name)
	if index < 0:
		return false
	passes.remove_at(index)
	clear_column_cache()
	passes_changed.emit()
	return true


func get_pass_index(pass_or_name) -> int:
	if pass_or_name is VoxelGenerationPass:
		return passes.find(pass_or_name)
	if pass_or_name is String:
		for i in passes.size():
			if passes[i].pass_name == str(pass_or_name):
				return i
	return -1


func get_pass(pass_name: String) -> VoxelGenerationPass:
	var index := get_pass_index(pass_name)
	return passes[index] if index >= 0 else null


func has_pass(pass_or_name) -> bool:
	return get_pass_index(pass_or_name) >= 0


func move_pass(from: int, to: int) -> bool:
	if from < 0 or from >= passes.size() or to < 0 or to >= passes.size():
		return false
	var generation_pass := passes[from]
	passes.remove_at(from)
	passes.insert(to, generation_pass)
	clear_column_cache()
	passes_changed.emit()
	return true


func clear_passes() -> void:
	passes.clear()
	clear_column_cache()
	passes_changed.emit()


func clear_prefab_buffer() -> void:
	prefab_buffer.clear()


## Clears cached columns (height, fields, biome/rule data, pass decisions). Call this after
## mutating pass parameters on a live generator; attached/seed changes clear it automatically.
func clear_column_cache() -> void:
	_column_mutex.lock()
	_columns.clear()
	_column_order.clear()
	_column_seed = NO_SEED
	_column_cache_hits = 0
	_column_cache_misses = 0
	_column_mutex.unlock()
	_thread_prepared_seed = NO_SEED


func clear_generated_markers() -> void:
	_state_mutex.lock()
	_generated_markers.clear()
	_marker_keys.clear()
	_pending_marker_events.clear()
	_state_mutex.unlock()


func column_stats() -> Dictionary:
	_column_mutex.lock()
	var result := {
		"cached_columns": _columns.size(),
		"column_cache_hits": _column_cache_hits,
		"column_cache_misses": _column_cache_misses,
		"column_cache_limit": column_cache_limit,
	}
	_column_mutex.unlock()
	return result


func _ensure_column_seed_for(p_seed: int) -> void:
	_column_mutex.lock()
	if p_seed != _column_seed:
		_column_seed = p_seed
		_columns.clear()
		_column_order.clear()
	_column_mutex.unlock()


func _ensure_column_seed() -> void:
	_ensure_column_seed_for(_effective_seed())


## Returns the cached column for a world (x, z), computing it once on first access. Enabled
## passes with `provides_columns` populate it in pipeline order; if no pass set a height, the
## last `provides_height` pass provides the fallback (or 0 when none does).
## `p_seed` is supplied by `context.column()` so threaded passes never query the world node.
func get_column(world_x: int, world_z: int, p_seed: int = NO_SEED) -> VoxelGenerationColumn:
	var effective_seed := p_seed if p_seed != NO_SEED else _effective_seed()
	_ensure_column_seed_for(effective_seed)
	var key := Vector2i(world_x, world_z)
	_column_mutex.lock()
	if _columns.has(key):
		_column_cache_hits += 1
		var cached: VoxelGenerationColumn = _columns[key]
		_column_mutex.unlock()
		return cached
	_column_cache_misses += 1
	_column_mutex.unlock()
	var column := VoxelGenerationColumn.new(world_x, world_z, effective_seed)
	for generation_pass in passes:
		if generation_pass == null or not generation_pass.enabled or not generation_pass.provides_columns:
			continue
		generation_pass.populate_column(column, effective_seed)
	if not column.has_height:
		column.height = _fallback_height(world_x, world_z, effective_seed)
		column.has_height = true
	_column_mutex.lock()
	if _columns.has(key):
		var existing: VoxelGenerationColumn = _columns[key]
		_column_mutex.unlock()
		return existing
	_columns[key] = column
	_column_order.append(key)
	while _columns.size() > maxi(1, column_cache_limit) and not _column_order.is_empty():
		var oldest = _column_order.pop_front()
		_columns.erase(oldest)
	_column_mutex.unlock()
	return column


func count_passes() -> int:
	return passes.size()


func _fallback_height(world_x: int, world_z: int, effective_seed: int) -> int:
	for i in range(passes.size() - 1, -1, -1):
		var generation_pass := passes[i]
		if generation_pass != null and generation_pass.enabled and generation_pass.provides_height:
			return generation_pass.sample_height(world_x, world_z, effective_seed)
	return 0


## Highest terrain surface from the cached column (computed once per column, shared by all
## passes/chunks), with `provides_height` pass fallback (0 when no pass provides height).
func sample_height(world_x: int, world_z: int) -> int:
	return get_column(world_x, world_z).height


func _prepare_passes(p_seed: int) -> void:
	for generation_pass in passes:
		if generation_pass != null and generation_pass.enabled:
			generation_pass.prepare_generation(p_seed)


## Registers a prefab placement in the shared buffer and applies its bucket for `context`'s
## chunk. Passes normally call `context.place_prefab(...)` instead. Thread-safe.
func stamp_prefab(context: VoxelGenerationContext, prefab: Dictionary, origin: Vector3i = Vector3i.ZERO, turns: int = 0, options: Dictionary = {}) -> int:
	if context == null or prefab.is_empty():
		return 0
	_prefab_mutex.lock()
	prefab_buffer.prepare_chunk_size(context.size)
	var key := prefab_buffer.place(prefab, origin, turns, options)
	if key == "":
		_prefab_mutex.unlock()
		return 0
	_state_mutex.lock()
	var is_new := not _marker_keys.has(key)
	if is_new:
		_marker_keys[key] = true
	_state_mutex.unlock()
	if is_new:
		var markers := prefab_buffer.get_placement_markers(key)
		if not markers.is_empty():
			var added: Array = []
			for marker_variant in markers:
				if marker_variant is Dictionary:
					var marker: Dictionary = (marker_variant as Dictionary).duplicate(true)
					marker["placement_key"] = key
					added.append(marker)
			_state_mutex.lock()
			_generated_markers.append_array(added)
			_pending_marker_events.append(markers.duplicate(true))
			_state_mutex.unlock()
	var applied := prefab_buffer.apply_chunk(context, key, context.coord, options)
	_prefab_mutex.unlock()
	return applied


func _flush_pending_markers() -> void:
	_state_mutex.lock()
	var events := _pending_marker_events.duplicate()
	_pending_marker_events.clear()
	_state_mutex.unlock()
	for markers in events:
		prefab_markers_generated.emit(markers)


## Server-side prefab markers registered by generation (all markers, or only `tag`).
func get_generated_markers(tag: String = "") -> Array:
	_state_mutex.lock()
	var snapshot := _generated_markers.duplicate(true)
	_state_mutex.unlock()
	if tag == "":
		return snapshot
	var result: Array = []
	for marker_variant in snapshot:
		if marker_variant is Dictionary and str((marker_variant as Dictionary).get("tag", "")) == tag:
			result.append(marker_variant)
	return result


func get_pass_names() -> Array:
	var names: Array = []
	for generation_pass in passes:
		names.append(generation_pass.pass_name)
	return names


func set_pass_enabled(pass_name: String, enabled: bool) -> bool:
	var generation_pass := get_pass(pass_name)
	if generation_pass == null:
		return false
	generation_pass.enabled = enabled
	clear_column_cache()
	passes_changed.emit()
	return true


func _effective_chunk_size() -> int:
	if world != null:
		return world.get_chunk_size()
	return chunk_size


func _effective_seed() -> int:
	if world != null:
		return world.get_seed()
	return seed


## Core chunk generation (no shared stats/marker signal emission): safe to run on a worker
## thread once passes/columns/prefab buffer are prepared for `size`/`p_seed`.
func _generate_chunk_data(coord: Vector3i, size: int, p_seed: int) -> Dictionary:
	var context := VoxelGenerationContext.new(coord, size, p_seed, world, self)
	var started := Time.get_ticks_usec()
	var timings: Array = []
	var executed := 0
	for generation_pass in passes:
		if generation_pass == null or not generation_pass.enabled:
			continue
		var pass_start := Time.get_ticks_usec()
		if prefer_generate_alias:
			generation_pass.generate(context)
		else:
			generation_pass.apply(context)
		timings.append({"name": generation_pass.pass_name, "ms": float(Time.get_ticks_usec() - pass_start) / 1000.0})
		executed += 1
	var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0
	return {
		"coord": coord,
		"size": Vector3i(size, size, size),
		"seed": p_seed,
		"ids": context.ids,
		"orientations": context.orientations,
		"hash": _volume_hash(context.ids, context.orientations),
		"voxel_count": context.voxel_count(),
		"pass_timings": timings,
		"pass_count": executed,
		"generation_ms": elapsed_ms,
	}


func _record_stats(packet: Dictionary) -> void:
	var coord: Vector3i = packet.get("coord", Vector3i.ZERO)
	var size_variant = packet.get("size", Vector3i.ZERO)
	var size_int: int = int(size_variant.x) if size_variant is Vector3i else _effective_chunk_size()
	var elapsed := float(packet.get("generation_ms", 0.0))
	total_generation_ms += elapsed
	last_stats = {
		"coord": coord,
		"size": size_int,
		"seed": int(packet.get("seed", 0)),
		"pass_count": int(packet.get("pass_count", 0)),
		"pass_timings": packet.get("pass_timings", []),
		"generation_ms": elapsed,
		"prefab_stats": prefab_buffer.stats(),
		"column_stats": column_stats(),
	}


## Runs all enabled passes for `coord` and returns `{size, coord, seed, ids, orientations, hash,
## voxel_count, pass_timings, pass_count, generation_ms}`. Does not require an attached world.
func generate_chunk(coord: Vector3i) -> Dictionary:
	var size := maxi(8, _effective_chunk_size())
	var effective_seed := _effective_seed()
	_ensure_column_seed_for(effective_seed)
	prefab_buffer.prepare_chunk_size(size)
	_prepare_passes(effective_seed)
	var packet := _generate_chunk_data(coord, size, effective_seed)
	_record_stats(packet)
	_flush_pending_markers()
	return packet


func generate_chunk_with_context(coord: Vector3i) -> VoxelGenerationContext:
	var size := maxi(8, _effective_chunk_size())
	return VoxelGenerationContext.new(coord, size, _effective_seed(), world, self)


static func _volume_hash(ids: PackedInt32Array, orientations: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(ids.to_byte_array())
	ctx.update(orientations)
	return ctx.finish().hex_encode()


## Hooks the generator to `world`: answers every `chunk_requested(coord)` with
## `supply_chunk_volume` (synchronously on the main thread, or through the native
## WorkerThreadPool when `worker_threads > 1`).
func attach(p_world: VoxelWorld) -> void:
	if p_world == null:
		return
	_shutdown_threaded()
	if _attached and world != null and world.chunk_requested.is_connected(_on_chunk_requested):
		world.chunk_requested.disconnect(_on_chunk_requested)
	world = p_world
	prefab_buffer.clear()
	clear_column_cache()
	clear_generated_markers()
	if not world.chunk_requested.is_connected(_on_chunk_requested):
		world.chunk_requested.connect(_on_chunk_requested)
	_attached = true


func detach() -> void:
	_shutdown_threaded()
	if world != null and world.chunk_requested.is_connected(_on_chunk_requested):
		world.chunk_requested.disconnect(_on_chunk_requested)
	_attached = false
	world = null


func is_attached() -> bool:
	return _attached and world != null


func _on_chunk_requested(coord: Vector3i) -> void:
	if world == null or not _attached:
		return
	if worker_threads <= 1 or Engine.get_main_loop() == null or not (Engine.get_main_loop() is SceneTree):
		var packet := generate_chunk(coord)
		if world != null and world.supply_chunk_volume(coord, packet.ids, packet.orientations):
			generated_chunks += 1
			chunk_generated.emit(coord)
		return
	_enqueue_threaded(coord)


# ---------------------------------------------------------------------------
# Native multithreaded generation (Godot WorkerThreadPool, main-thread delivery)
# ---------------------------------------------------------------------------

func _enqueue_threaded(coord: Vector3i) -> void:
	if _thread_queued.has(coord) or _thread_inflight.has(coord):
		return
	_thread_queued[coord] = true
	_thread_queue.append(coord)
	_ensure_thread_polling()
	_drain_threaded_queue()


func _ensure_thread_polling() -> void:
	if _thread_tree == null:
		_thread_tree = Engine.get_main_loop() as SceneTree
	if _thread_tree != null and not _thread_tree.process_frame.is_connected(_poll_threaded):
		_thread_tree.process_frame.connect(_poll_threaded)


func _disconnect_thread_polling() -> void:
	if _thread_tree != null and _thread_tree.process_frame.is_connected(_poll_threaded):
		_thread_tree.process_frame.disconnect(_poll_threaded)


func _drain_threaded_queue() -> void:
	if _thread_queue.is_empty() or not _attached or world == null:
		return
	if _thread_tree == null:
		# No scene tree: fall back to synchronous delivery.
		while not _thread_queue.is_empty():
			var fallback_coord: Vector3i = _thread_queue.pop_front()
			_thread_queued.erase(fallback_coord)
			var fallback_packet := generate_chunk(fallback_coord)
			if world != null and world.supply_chunk_volume(fallback_coord, fallback_packet.ids, fallback_packet.orientations):
				generated_chunks += 1
				chunk_generated.emit(fallback_coord)
		return
	var size := maxi(8, _effective_chunk_size())
	var effective_seed := _effective_seed()
	if _thread_prepared_size != size or _thread_prepared_seed != effective_seed:
		prefab_buffer.prepare_chunk_size(size)
		_ensure_column_seed_for(effective_seed)
		_prepare_passes(effective_seed)
		_thread_prepared_size = size
		_thread_prepared_seed = effective_seed
	var limit := maxi(1, worker_threads)
	while _thread_inflight.size() < limit and not _thread_queue.is_empty():
		var coord: Vector3i = _thread_queue.pop_front()
		_thread_queued.erase(coord)
		if _thread_inflight.has(coord):
			continue
		var job := {
			"coord": coord,
			"size": size,
			"seed": effective_seed,
			"result": {},
			"epoch": _thread_epoch,
		}
		var task_id := WorkerThreadPool.add_task(_thread_generate_job.bind(job), false, "VoxelChunkGeneration")
		job["task_id"] = task_id
		_thread_jobs.append(job)
		_thread_inflight[coord] = job


func _thread_generate_job(job: Dictionary) -> void:
	job["result"] = _generate_chunk_data(job["coord"], int(job["size"]), int(job["seed"]))


func _poll_threaded() -> void:
	if not _attached or world == null:
		_shutdown_threaded()
		return
	var finished: Array = []
	for job_variant in _thread_jobs:
		var job: Dictionary = job_variant
		if WorkerThreadPool.is_task_completed(int(job.get("task_id", -1))):
			finished.append(job)
	for job in finished:
		WorkerThreadPool.wait_for_task_completion(int(job["task_id"]))
		_thread_jobs.erase(job)
		var coord: Vector3i = job["coord"]
		_thread_inflight.erase(coord)
		if int(job.get("epoch", -1)) != _thread_epoch:
			continue
		var packet: Dictionary = job.get("result", {})
		if packet.is_empty():
			continue
		_record_stats(packet)
		_flush_pending_markers()
		if world != null and world.supply_chunk_volume(coord, packet.ids, packet.orientations):
			generated_chunks += 1
			chunk_generated.emit(coord)
	_drain_threaded_queue()
	if _thread_jobs.is_empty() and _thread_queue.is_empty():
		_disconnect_thread_polling()


func _shutdown_threaded() -> void:
	_thread_epoch += 1
	_thread_queue.clear()
	_thread_queued.clear()
	for job_variant in _thread_jobs:
		var job: Dictionary = job_variant
		WorkerThreadPool.wait_for_task_completion(int(job.get("task_id", -1)))
	_thread_jobs.clear()
	_thread_inflight.clear()
	_disconnect_thread_polling()
	_thread_prepared_seed = NO_SEED
	_thread_prepared_size = -1


## Convenience descriptor for debug UI / docs.
func describe() -> Dictionary:
	var pass_descriptions: Array = []
	for generation_pass in passes:
		if generation_pass != null:
			pass_descriptions.append(generation_pass.describe())
	_state_mutex.lock()
	var marker_count := _generated_markers.size()
	_state_mutex.unlock()
	return {
		"passes": pass_descriptions,
		"attached": is_attached(),
		"worker_threads": worker_threads,
		"generated_chunks": generated_chunks,
		"last_stats": last_stats,
		"prefab_buffer": prefab_buffer.stats(),
		"columns": column_stats(),
		"generated_markers": marker_count,
	}
