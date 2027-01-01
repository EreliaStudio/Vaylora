class_name PrefabRuntime
extends RefCounted
## Runtime placement helpers for data-only prefabs (`PrefabStore` JSON: oriented blocks +
## tagged markers). Games load a prefab by id/name (or pass its data), rotate it by quarter
## turns around its local origin, build world-space voxel edits and world-space markers, or
## apply it directly to a loaded VoxelWorld.
##
## Rotation uses the same Y-turn convention as voxel shapes:
##   cell index:  turns 1 -> (x, z) -> (z, -x)
##   continuous:  turns 1 -> (x, z) -> (z, 1 - x)
## Block `turns` add up modulo 4 and `flip` is preserved. Marker tags/text are untouched and
## their positions are transformed with the continuous rotation; returned markers add `cell`
## (floor of the world position) for convenience.

const DEFAULT_PREFAB_DIR := PrefabStore.DEFAULT_DIR
## Marker tagged `anchor` drives prefab placement: its containing cell is aligned to the
## requested placement cell (several anchor markers: first one in the marker list wins).
const ANCHOR_TAG := "anchor"
const DEFAULT_ANCHOR_TAGS := [ANCHOR_TAG]


static func normalize_turns(turns: int) -> int:
	return posmod(turns, 4)


static func transform_cell(cell: Vector3i, turns: int = 0) -> Vector3i:
	var x := cell.x
	var y := cell.y
	var z := cell.z
	for _i in normalize_turns(turns):
		var next_x := z
		var next_z := -x
		x = next_x
		z = next_z
	return Vector3i(x, y, z)


static func transform_position(position: Vector3, turns: int = 0) -> Vector3:
	var point := position
	for _i in normalize_turns(turns):
		point = Vector3(point.z, point.y, 1.0 - point.x)
	return point


static func _read_position(value) -> Vector3:
	if value is Vector3:
		return value
	if value is Vector3i:
		return Vector3(value)
	if value is Array and value.size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO


static func _read_cell(value) -> Vector3i:
	if value is Vector3i:
		return value
	if value is Vector3:
		return Vector3i(roundi(value.x), roundi(value.y), roundi(value.z))
	if value is Array and value.size() >= 3:
		return Vector3i(int(round(float(value[0]))), int(round(float(value[1]))), int(round(float(value[2]))))
	return Vector3i.ZERO


static func transform_block(block: Dictionary, turns: int = 0) -> Dictionary:
	if not block.has("pos") and not block.has("cell"):
		return {}
	var cell := _read_cell(block.get("pos", block.get("cell", [0, 0, 0])))
	var rotated := transform_cell(cell, turns)
	var block_turns := posmod(int(block.get("turns", 0)), 4)
	return {
		"pos": [rotated.x, rotated.y, rotated.z],
		"cell": rotated,
		"id": int(block.get("id", 0)),
		"turns": posmod(block_turns + normalize_turns(turns), 4),
		"flip": bool(block.get("flip", false)),
	}


static func transform_marker(marker: Dictionary, turns: int = 0) -> Dictionary:
	var local := _read_position(marker.get("position", Vector3.ZERO))
	var rotated := transform_position(local, turns)
	return {
		"id": int(marker.get("id", 0)),
		"tag": str(marker.get("tag", "marker")),
		"text": str(marker.get("text", "")),
		"position": rotated,
		"local_position": local,
	}


## Returns the anchor marker of a prefab (`markers`, raw prefab data): the first marker
## matching `anchor_tags` (default: the single `anchor` tag), or `{}`.
static func find_anchor_marker(markers: Array, anchor_tags: Array = DEFAULT_ANCHOR_TAGS) -> Dictionary:
	for tag_variant in anchor_tags:
		var tag := str(tag_variant).strip_edges()
		if tag == "":
			continue
		for marker_variant in markers:
			if marker_variant is Dictionary and str((marker_variant as Dictionary).get("tag", "")).strip_edges() == tag:
				return (marker_variant as Dictionary).duplicate(true)
	return {}


## Integer cell containing a marker point (`floor(position)`). Marker positions are points
## (grid centres / block-face centres); this cell is what anchor placement aligns on the world
## cell grid.
static func anchor_cell(marker: Dictionary) -> Vector3i:
	var local := _read_position(marker.get("position", Vector3.ZERO))
	return Vector3i(floori(local.x), floori(local.y), floori(local.z))


## Resolves where the prefab's local block origin must be placed so that its `anchor` marker
## lands on `target_origin` (integer cell). Without an anchor marker the prefab local origin
## is placed directly at `target_origin`. Returns
## `{origin, target_origin, anchor_found, anchor_tag, anchor_cell, anchor_rotated_cell,
## anchor_marker}`.
static func resolve_placement_origin(data: Dictionary, target_origin: Vector3i = Vector3i.ZERO, turns: int = 0, anchor_tags: Array = DEFAULT_ANCHOR_TAGS) -> Dictionary:
	var normalized := normalize_turns(turns)
	var markers_variant = data.get("markers", [])
	var markers: Array = markers_variant if markers_variant is Array else []
	var anchor := find_anchor_marker(markers, anchor_tags) if not anchor_tags.is_empty() else {}
	if anchor.is_empty():
		return {
			"origin": target_origin,
			"target_origin": target_origin,
			"anchor_found": false,
			"anchor_tag": "",
			"anchor_cell": Vector3i.ZERO,
			"anchor_rotated_cell": Vector3i.ZERO,
			"anchor_marker": {},
		}
	var local_cell := anchor_cell(anchor)
	var rotated_cell := transform_cell(local_cell, normalized)
	return {
		"origin": target_origin - rotated_cell,
		"target_origin": target_origin,
		"anchor_found": true,
		"anchor_tag": str(anchor.get("tag", "")).strip_edges(),
		"anchor_cell": local_cell,
		"anchor_rotated_cell": rotated_cell,
		"anchor_marker": anchor,
	}


## Builds world-space edits, markers and bounds for `data` placed at `origin` (target cell)
## with `turns` quarter-turns. If the prefab has an `anchor` marker, that marker's containing
## cell is aligned to `origin` (so `origin` is the anchor target cell); pass an empty
## `anchor_tags` array to disable anchor alignment.
## Result:
## `{edits: [{cell, id, turns, flip}], markers: [{id, tag, text, position, local_position,
##   prefab_position, cell}], bounds: AABB (world), local_bounds: AABB (rotated prefab),
##   origin (effective local origin), target_origin (requested cell), anchor_found, anchor_tag,
##   anchor_cell, anchor_rotated_cell, anchor_marker, anchor_world_cell, turns, block_count,
##   marker_count}`.
static func build_prefab(data: Dictionary, origin: Vector3i = Vector3i.ZERO, turns: int = 0, anchor_tags: Array = DEFAULT_ANCHOR_TAGS) -> Dictionary:
	var normalized := normalize_turns(turns)
	var placement := resolve_placement_origin(data, origin, normalized, anchor_tags)
	var resolved_origin: Vector3i = placement.get("origin", origin)
	var origin_vec := Vector3(resolved_origin)
	var edits: Array = []
	var markers: Array = []
	var has_bounds := false
	var min_point := Vector3.ZERO
	var max_point := Vector3.ZERO
	var blocks_variant = data.get("blocks", [])
	if blocks_variant is Array:
		for block_variant in blocks_variant:
			if not (block_variant is Dictionary):
				continue
			var rotated_block := transform_block(block_variant, normalized)
			if rotated_block.is_empty():
				continue
			var pos: Array = rotated_block["pos"]
			var local_cell := Vector3i(int(pos[0]), int(pos[1]), int(pos[2]))
			var world_cell := resolved_origin + local_cell
			edits.append({
				"cell": world_cell,
				"id": int(rotated_block["id"]),
				"turns": int(rotated_block["turns"]),
				"flip": bool(rotated_block["flip"]),
			})
			var lo := Vector3(local_cell)
			var hi := lo + Vector3.ONE
			if not has_bounds:
				min_point = lo
				max_point = hi
				has_bounds = true
			else:
				min_point = Vector3(minf(min_point.x, lo.x), minf(min_point.y, lo.y), minf(min_point.z, lo.z))
				max_point = Vector3(maxf(max_point.x, hi.x), maxf(max_point.y, hi.y), maxf(max_point.z, hi.z))
	var markers_variant = data.get("markers", [])
	if markers_variant is Array:
		for marker_variant in markers_variant:
			if not (marker_variant is Dictionary):
				continue
			var rotated_marker := transform_marker(marker_variant, normalized)
			var prefab_pos: Vector3 = rotated_marker["position"]
			var world_pos := prefab_pos + origin_vec
			markers.append({
				"id": int(rotated_marker["id"]),
				"tag": str(rotated_marker["tag"]),
				"text": str(rotated_marker["text"]),
				"position": world_pos,
				"local_position": rotated_marker["local_position"],
				"prefab_position": prefab_pos,
				"cell": Vector3i(floori(world_pos.x), floori(world_pos.y), floori(world_pos.z)),
			})
			if not has_bounds:
				min_point = prefab_pos
				max_point = prefab_pos
				has_bounds = true
			else:
				min_point = Vector3(minf(min_point.x, prefab_pos.x), minf(min_point.y, prefab_pos.y), minf(min_point.z, prefab_pos.z))
				max_point = Vector3(maxf(max_point.x, prefab_pos.x), maxf(max_point.y, prefab_pos.y), maxf(max_point.z, prefab_pos.z))
	var local_size := max_point - min_point if has_bounds else Vector3.ZERO
	var local_bounds := AABB(min_point, local_size)
	var bounds := AABB(min_point + origin_vec, local_size) if has_bounds else AABB()
	var anchor_found := bool(placement.get("anchor_found", false))
	return {
		"edits": edits,
		"markers": markers,
		"bounds": bounds,
		"local_bounds": local_bounds,
		"origin": resolved_origin,
		"target_origin": origin,
		"anchor_found": anchor_found,
		"anchor_tag": str(placement.get("anchor_tag", "")),
		"anchor_cell": placement.get("anchor_cell", Vector3i.ZERO),
		"anchor_rotated_cell": placement.get("anchor_rotated_cell", Vector3i.ZERO),
		"anchor_marker": placement.get("anchor_marker", {}),
		"anchor_world_cell": origin if anchor_found else Vector3i.ZERO,
		"turns": normalized,
		"block_count": edits.size(),
		"marker_count": markers.size(),
	}


## Loads a prefab by sanitized id, filename or case-insensitive name.
static func load_prefab(query: String, prefab_dir: String = DEFAULT_PREFAB_DIR) -> Dictionary:
	var clean := query.strip_edges()
	if clean == "":
		return {"ok": false, "error": "Nom de prefab vide."}
	var sanitized := PrefabStore.sanitize_id(clean)
	var direct_path := prefab_dir.path_join(sanitized + ".json")
	if FileAccess.file_exists(direct_path):
		return PrefabStore.load_file(direct_path)
	var lowered := clean.to_lower()
	for entry_variant in PrefabStore.list_prefabs(prefab_dir):
		var entry: Dictionary = entry_variant
		if str(entry.get("id", "")) == sanitized or str(entry.get("name", "")).to_lower() == lowered:
			return PrefabStore.load_file(str(entry.get("path", "")))
	return {"ok": false, "error": "Prefab introuvable : %s" % clean}


## Returns markers matching `tag` (all markers when `tag` is empty), copying dictionaries.
static func find_markers(markers: Array, tag: String = "") -> Array:
	var result: Array = []
	for marker_variant in markers:
		if not (marker_variant is Dictionary):
			continue
		var marker: Dictionary = marker_variant
		if tag == "" or str(marker.get("tag", "")) == tag:
			result.append(marker.duplicate(true))
	return result


## First marker with `tag`, or an empty dictionary.
static func find_marker(markers: Array, tag: String) -> Dictionary:
	for marker_variant in markers:
		if marker_variant is Dictionary and str((marker_variant as Dictionary).get("tag", "")) == tag:
			return (marker_variant as Dictionary).duplicate(true)
	return {}


## Builds the prefab and applies its blocks to a loaded VoxelWorld (`apply_voxel_edits`).
## `prefab` can be prefab data (Dictionary) or a prefab id/name (String) loaded from
## `prefab_dir`. Returns `{ok, applied, missing, edits, markers, bounds, local_bounds, ...}`;
## `missing` counts blocks in chunks that were not loaded (and therefore not applied).
static func apply_to_world(
		world: VoxelWorld,
		prefab,
		origin: Vector3i = Vector3i.ZERO,
		turns: int = 0,
		prefab_dir: String = DEFAULT_PREFAB_DIR,
		anchor_tags: Array = DEFAULT_ANCHOR_TAGS) -> Dictionary:
	var data: Dictionary
	var loaded_path := ""
	if prefab is Dictionary:
		data = prefab
	elif prefab is String or prefab is StringName:
		var loaded := load_prefab(str(prefab), prefab_dir)
		if not bool(loaded.get("ok", false)):
			return {"ok": false, "error": str(loaded.get("error", "Prefab introuvable."))}
		data = loaded["data"]
		loaded_path = str(loaded.get("path", ""))
	else:
		return {"ok": false, "error": "Prefab invalide (dictionnaire ou id/nom attendu)."}
	var errors := PrefabStore.validate(data)
	if not errors.is_empty():
		return {"ok": false, "error": " ; ".join(errors)}
	var built := build_prefab(data, origin, turns, anchor_tags)
	var edits: Array = built["edits"]
	var applied := 0
	if world == null:
		return {"ok": false, "error": "VoxelWorld manquant.", "applied": 0, "missing": edits.size()}
	if not edits.is_empty():
		applied = world.apply_voxel_edits(edits)
	var result := built
	result["ok"] = true
	result["applied"] = applied
	result["missing"] = edits.size() - applied
	result["id"] = str(data.get("id", PrefabStore.sanitize_id(str(data.get("name", "prefab")))))
	result["name"] = str(data.get("name", ""))
	result["path"] = loaded_path
	return result
