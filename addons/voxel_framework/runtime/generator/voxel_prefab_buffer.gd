class_name VoxelPrefabBuffer
extends RefCounted
## Generic prefab placement buffer for chunk-based generation.
##
## Passes register a prefab placement through `place()` (or `context.place_prefab()`).
## The prefab is rotated/expanded once with `PrefabRuntime.build_prefab()`, then split
## into per-chunk buckets so a structure larger than one chunk is only written where each
## generated chunk overlaps it.
##
## Memory is bounded:
## - small/medium prefabs keep their chunk buckets cached while the placement is resident;
## - prefabs considered too large (`spill_chunk_threshold` / `spill_block_threshold`) are
##   marked spilled: their buckets are built lazily on demand and kept in the same bounded
##   bucket cache (oldest buckets/placements are evicted; evicted buckets are recomputed
##   deterministically if the chunk is requested again).
##
## The buffer is only a cache: output is always the deterministic result of
## `PrefabRuntime.build_prefab(prefab, origin, turns)` clipped to the requested chunk.
## `origin` is the target placement cell; if the prefab has an `anchor` marker,
## `PrefabRuntime` aligns that marker's cell to `origin` (override with `options.anchor_tags`).

var chunk_size: int = 16
## A placement touching more chunks than this is spilled (lazy buckets).
var spill_chunk_threshold: int = 64
## A placement with more blocks than this is spilled (lazy buckets).
var spill_block_threshold: int = 16384
## Maximum number of chunk buckets kept in memory (FIFO eviction).
var max_cached_buckets: int = 4096
## Maximum number of registered placements kept in memory (FIFO eviction).
var max_placements: int = 4096

var _mutex: Mutex = Mutex.new()
var _placements: Dictionary = {}
var _placement_order: Array = []
var _buckets: Dictionary = {}
var _bucket_order: Array = []
var _bucket_owner: Dictionary = {}
var _cached_cells: int = 0

var _registered_total: int = 0
var _bucket_hits: int = 0
var _bucket_misses: int = 0
var _lazy_bucket_builds: int = 0
var _cache_evictions: int = 0
var _placement_evictions: int = 0
var _cells_written: int = 0


static func floor_div(value: int, divisor: int) -> int:
	return floori(float(value) / float(divisor))


static func chunk_of_cell(cell: Vector3i, p_chunk_size: int) -> Vector3i:
	return Vector3i(
		floor_div(cell.x, p_chunk_size),
		floor_div(cell.y, p_chunk_size),
		floor_div(cell.z, p_chunk_size))


func clear() -> void:
	_mutex.lock()
	_clear_unlocked()
	_mutex.unlock()


## Updates the chunk size used for buckets; clears cached placements when it changes.
func prepare_chunk_size(p_chunk_size: int) -> bool:
	_mutex.lock()
	var changed := chunk_size != p_chunk_size
	if changed:
		chunk_size = p_chunk_size
		_clear_unlocked()
	_mutex.unlock()
	return changed


func _clear_unlocked() -> void:
	_placements.clear()
	_placement_order.clear()
	_buckets.clear()
	_bucket_order.clear()
	_bucket_owner.clear()
	_cached_cells = 0
	_registered_total = 0
	_bucket_hits = 0
	_bucket_misses = 0
	_lazy_bucket_builds = 0
	_cache_evictions = 0
	_placement_evictions = 0
	_cells_written = 0


func _bucket_key(placement_key: String, coord: Vector3i) -> String:
	return "%s|%d,%d,%d" % [placement_key, coord.x, coord.y, coord.z]


## Registers a placement and returns its cache key. Calling `place()` again with the same
## `options.key` (or the same prefab/origin/turns) reuses the cached placement.
## `options.key` lets passes provide a stable, cheap deterministic key.
func place(prefab: Dictionary, origin: Vector3i = Vector3i.ZERO, turns: int = 0, options: Dictionary = {}) -> String:
	if prefab.is_empty():
		return ""
	_mutex.lock()
	var key := _place_unlocked(prefab, origin, turns, options)
	_mutex.unlock()
	return key


func _place_unlocked(prefab: Dictionary, origin: Vector3i, turns: int, options: Dictionary) -> String:
	var key := str(options.get("key", ""))
	if key == "":
		key = "%d:%d:%d:%d:%d" % [prefab.hash(), origin.x, origin.y, origin.z, posmod(turns, 4)]
	if _placements.has(key):
		return key
	var normalized_turns := posmod(turns, 4)
	var anchor_tags = options.get("anchor_tags", PrefabRuntime.DEFAULT_ANCHOR_TAGS)
	if not (anchor_tags is Array):
		anchor_tags = PrefabRuntime.DEFAULT_ANCHOR_TAGS
	var built := PrefabRuntime.build_prefab(prefab, origin, normalized_turns, anchor_tags)
	var edits: Array = built.get("edits", [])
	var markers: Array = built.get("markers", [])
	var touched: Dictionary = {}
	for edit_variant in edits:
		var edit: Dictionary = edit_variant
		var cell: Vector3i = edit.get("cell", Vector3i.ZERO)
		touched[chunk_of_cell(cell, chunk_size)] = true
	var spilled := touched.size() > spill_chunk_threshold or edits.size() > spill_block_threshold
	var record := {
		"key": key,
		"origin": built.get("origin", origin),
		"target_origin": origin,
		"anchor_found": bool(built.get("anchor_found", false)),
		"anchor_tag": str(built.get("anchor_tag", "")),
		"anchor_cell": built.get("anchor_cell", Vector3i.ZERO),
		"anchor_world_cell": built.get("anchor_world_cell", Vector3i.ZERO),
		"turns": normalized_turns,
		"edits": edits,
		"markers": markers,
		"blocks": edits.size(),
		"chunk_coords": touched.keys(),
		"spilled": spilled,
		"bucket_keys": {},
	}
	_placements[key] = record
	_placement_order.append(key)
	_registered_total += 1
	if not spilled:
		for coord_variant in record["chunk_coords"]:
			var coord: Vector3i = coord_variant
			var entries: Array = []
			for edit_variant in edits:
				var edit: Dictionary = edit_variant
				if chunk_of_cell(edit.get("cell", Vector3i.ZERO), chunk_size) == coord:
					entries.append(edit)
			_store_bucket(key, coord, entries)
	_enforce_placement_limit()
	return key


func _store_bucket(placement_key: String, coord: Vector3i, entries: Array) -> String:
	var bkey := _bucket_key(placement_key, coord)
	if entries.is_empty():
		return bkey
	if not _buckets.has(bkey):
		_bucket_order.append(bkey)
		_buckets[bkey] = entries
		_bucket_owner[bkey] = placement_key
		_cached_cells += entries.size()
	var record: Dictionary = _placements.get(placement_key, {})
	if not record.is_empty():
		(record["bucket_keys"] as Dictionary)[bkey] = true
	while _buckets.size() > maxi(1, max_cached_buckets):
		_evict_oldest_bucket()
	return bkey


func _evict_oldest_bucket() -> void:
	while not _bucket_order.is_empty():
		var oldest = _bucket_order.pop_front()
		var bkey := str(oldest)
		if not _buckets.has(bkey):
			continue
		var entries: Array = _buckets[bkey]
		_cached_cells -= entries.size()
		_buckets.erase(bkey)
		var owner := str(_bucket_owner.get(bkey, ""))
		_bucket_owner.erase(bkey)
		if _placements.has(owner):
			var record: Dictionary = _placements[owner]
			(record["bucket_keys"] as Dictionary).erase(bkey)
		_cache_evictions += 1
		return


func _enforce_placement_limit() -> void:
	while _placements.size() > maxi(1, max_placements) and not _placement_order.is_empty():
		var oldest = _placement_order.pop_front()
		var key := str(oldest)
		if not _placements.has(key):
			continue
		var record: Dictionary = _placements[key]
		for bkey_variant in (record["bucket_keys"] as Dictionary).keys():
			var bkey := str(bkey_variant)
			if _buckets.has(bkey):
				_cached_cells -= (_buckets[bkey] as Array).size()
				_buckets.erase(bkey)
				_bucket_owner.erase(bkey)
		_placements.erase(key)
		_placement_evictions += 1


func _get_bucket(placement_key: String, coord: Vector3i) -> Array:
	var record: Dictionary = _placements.get(placement_key, {})
	if record.is_empty():
		return []
	var bkey := _bucket_key(placement_key, coord)
	if _buckets.has(bkey):
		_bucket_hits += 1
		return _buckets[bkey]
	_bucket_misses += 1
	var entries: Array = []
	for edit_variant in record.get("edits", []):
		var edit: Dictionary = edit_variant
		if chunk_of_cell(edit.get("cell", Vector3i.ZERO), chunk_size) == coord:
			entries.append(edit)
	if bool(record.get("spilled", false)):
		_lazy_bucket_builds += 1
	if not entries.is_empty():
		_store_bucket(placement_key, coord, entries)
	return entries


## Writes the cached bucket for `coord` into `context`. Options: `skip_existing` (skip
## non-air cells already present in the chunk). Returns the number of cells written.
func apply_chunk(context: VoxelGenerationContext, placement_key: String, coord: Vector3i, options: Dictionary = {}) -> int:
	if context == null or placement_key == "":
		return 0
	_mutex.lock()
	var applied := _apply_chunk_unlocked(context, placement_key, coord, options)
	_mutex.unlock()
	return applied


func _apply_chunk_unlocked(context: VoxelGenerationContext, placement_key: String, coord: Vector3i, options: Dictionary) -> int:
	var entries := _get_bucket(placement_key, coord)
	if entries.is_empty():
		return 0
	var skip_existing := bool(options.get("skip_existing", false))
	var origin := context.origin
	var applied := 0
	for edit_variant in entries:
		var edit: Dictionary = edit_variant
		var cell: Vector3i = edit.get("cell", Vector3i.ZERO)
		var lx := cell.x - origin.x
		var ly := cell.y - origin.y
		var lz := cell.z - origin.z
		if not context.is_inside(lx, ly, lz):
			continue
		if skip_existing and context.get_voxel(lx, ly, lz) != 0:
			continue
		context.set_voxel(lx, ly, lz, int(edit.get("id", 0)), int(edit.get("turns", 0)), bool(edit.get("flip", false)))
		applied += 1
	_cells_written += applied
	return applied


## Returns a copy of the edits generated for one chunk of a placement (builds the bucket if
## needed, with the same cache rules as `apply_chunk`). Useful for tests/tools.
func get_chunk_edits(placement_key: String, coord: Vector3i) -> Array:
	_mutex.lock()
	var result := _get_bucket(placement_key, coord).duplicate(true)
	_mutex.unlock()
	return result


func get_placement(placement_key: String) -> Dictionary:
	_mutex.lock()
	var result := _get_placement_unlocked(placement_key)
	_mutex.unlock()
	return result


func _get_placement_unlocked(placement_key: String) -> Dictionary:
	if not _placements.has(placement_key):
		return {}
	var record: Dictionary = _placements[placement_key]
	return {
		"key": placement_key,
		"origin": record.get("origin", Vector3i.ZERO),
		"target_origin": record.get("target_origin", Vector3i.ZERO),
		"anchor_found": bool(record.get("anchor_found", false)),
		"anchor_tag": str(record.get("anchor_tag", "")),
		"anchor_cell": record.get("anchor_cell", Vector3i.ZERO),
		"anchor_world_cell": record.get("anchor_world_cell", Vector3i.ZERO),
		"turns": int(record.get("turns", 0)),
		"blocks": int(record.get("blocks", 0)),
		"markers": (record.get("markers", []) as Array).size(),
		"chunk_coords": (record.get("chunk_coords", []) as Array).duplicate(),
		"spilled": bool(record.get("spilled", false)),
	}


## World-space markers (rotated + translated by the placement origin) for a registered
## placement; empty array when the prefab has no markers or the placement was evicted.
func get_placement_markers(placement_key: String) -> Array:
	_mutex.lock()
	var result: Array = []
	if _placements.has(placement_key):
		var record: Dictionary = _placements[placement_key]
		result = (record.get("markers", []) as Array).duplicate(true)
	_mutex.unlock()
	return result


func has_placement(placement_key: String) -> bool:
	_mutex.lock()
	var present := _placements.has(placement_key)
	_mutex.unlock()
	return present


func stats() -> Dictionary:
	_mutex.lock()
	var result := _stats_unlocked()
	_mutex.unlock()
	return result


func _stats_unlocked() -> Dictionary:
	var spilled := 0
	var multi_chunk := 0
	var overflow_chunks := 0
	for key in _placements:
		var record: Dictionary = _placements[key]
		var chunks := (record.get("chunk_coords", []) as Array).size()
		if bool(record.get("spilled", false)):
			spilled += 1
		if chunks > 1:
			multi_chunk += 1
			overflow_chunks += chunks - 1
	return {
		"placements": _placements.size(),
		"cached_buckets": _buckets.size(),
		"cached_cells": _cached_cells,
		"multi_chunk_placements": multi_chunk,
		"overflow_chunks": overflow_chunks,
		"spilled_placements": spilled,
		"registered_placements": _registered_total,
		"bucket_hits": _bucket_hits,
		"bucket_misses": _bucket_misses,
		"lazy_bucket_builds": _lazy_bucket_builds,
		"cache_evictions": _cache_evictions,
		"placement_evictions": _placement_evictions,
		"cells_written": _cells_written,
	}
