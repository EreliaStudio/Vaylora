class_name VoxelSaveStore
extends RefCounted
## Data-only save slots for authoritative worlds (JSON in `user://saves/<slot>.json`).
## A save stores the world configurations (seed, sizes, view distance, vertical radius), the
## primary player state, each world's edit journal (worlds can be rebuilt from their generator
## + replayed edits without storing full chunk volumes) and free-form game metadata. The store
## is process-agnostic: any game process embedding a `VoxelServer` can capture/restore it.
##
## Schema (format 1, additive multi-world fields):
##   world / edits / meta        primary/default world mirror (backward compatible)
##   worlds: {world_id: {id, config, spawn, edits, revision, game_ready, game_ready_meta, meta}}
##   default_world_id            server primary world id
##   active_world_id             selected world for loading / player's current world
##   player.world_id             player world id (defaults to active_world_id)
## Saves without `worlds` (older files or external tools) are normalized on read as a single
## world under default_world_id = "default" with the top-level `world`/`edits`/`meta`.

const FORMAT := 1
const DEFAULT_DIR := "user://saves"
const GAME_ID := "godot_voxel_framework_demo"


static func sanitize_slot(text: String) -> String:
	var result := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			result += char(code)
		elif code >= 65 and code <= 90:
			result += char(code + 32)
		elif code == 95 or code == 45 or code == 32:
			if result != "" and not result.ends_with("_"):
				result += "_"
	while result.begins_with("_"):
		result = result.substr(1)
	while result.ends_with("_"):
		result = result.substr(0, result.length() - 1)
	return result if result != "" else "slot"


static func slot_path(slot: String, dir_path: String = DEFAULT_DIR) -> String:
	return dir_path.path_join(sanitize_slot(slot) + ".json")


static func _to_vec3(value, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if value is Vector3:
		return value
	if value is Vector3i:
		return Vector3(value)
	if value is Array and value.size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback


static func _vec3_array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


static func encode_player(info: Dictionary) -> Dictionary:
	var pos := _to_vec3(info.get("position", Vector3.ZERO))
	return {
		"name": str(info.get("name", "Joueur")),
		"id": int(info.get("id", 1)),
		"world_id": str(info.get("world_id", "default")),
		"position": [pos.x, pos.y, pos.z],
		"yaw": float(info.get("yaw", 0.0)),
		"pitch": float(info.get("pitch", 0.0)),
		"third_person": bool(info.get("third_person", false)),
	}


static func decode_player(info: Dictionary) -> Dictionary:
	var result := info.duplicate(true)
	result["name"] = str(result.get("name", "Joueur"))
	result["id"] = int(result.get("id", 1))
	result["world_id"] = str(result.get("world_id", "default"))
	result["position"] = _to_vec3(result.get("position", Vector3.ZERO))
	result["yaw"] = float(result.get("yaw", 0.0))
	result["pitch"] = float(result.get("pitch", 0.0))
	result["third_person"] = bool(result.get("third_person", false))
	return result


# ---------------------------------------------------------------------------
# World config helpers
# ---------------------------------------------------------------------------

static func world_config_from(world: VoxelWorld) -> Dictionary:
	if world == null:
		return {}
	return {
		"seed": world.get_seed(),
		"chunk_size": world.get_chunk_size(),
		"voxel_size": world.get_voxel_size(),
		"view_distance": world.get_view_distance(),
		"vertical_radius": world.get_vertical_radius(),
	}


## Applies a saved world config onto a `VoxelWorld` node (caller adds it / reloads streaming).
static func apply_world_config(world: VoxelWorld, config: Dictionary, reload: bool = true) -> bool:
	if world == null or config.is_empty():
		return false
	if config.has("seed"):
		world.set_seed(int(config["seed"]))
	if config.has("chunk_size"):
		world.set_chunk_size(int(config["chunk_size"]))
	if config.has("voxel_size"):
		world.set_voxel_size(float(config["voxel_size"]))
	if config.has("view_distance"):
		world.set_view_distance(int(config["view_distance"]))
	if config.has("vertical_radius"):
		world.set_vertical_radius(int(config["vertical_radius"]))
	if reload:
		world.reload_content()
	return true


# ---------------------------------------------------------------------------
# Multi-world normalization / selection helpers
# ---------------------------------------------------------------------------

static func _normalize_worlds_inplace(data: Dictionary) -> Dictionary:
	if data.is_empty() or not data.has("world") or not data.has("edits"):
		return data
	# Migration: older saves stored a native terrain profile in world configs. VoxelWorld has
	# no built-in terrain generation anymore, so drop the legacy field on normalization.
	if data["world"] is Dictionary:
		(data["world"] as Dictionary).erase("terrain_profile")
	var default_id := str(data.get("default_world_id", "default"))
	if default_id == "":
		default_id = "default"
	var player_data = data.get("player", {})
	var active_id := str(data.get("active_world_id", ""))
	if active_id == "" and player_data is Dictionary:
		active_id = str((player_data as Dictionary).get("world_id", ""))
	if active_id == "":
		active_id = default_id
	if not (data.get("worlds") is Dictionary) or (data["worlds"] as Dictionary).is_empty():
		var meta: Dictionary = data.get("meta", {}) if data.get("meta") is Dictionary else {}
		var entry := {
			"id": default_id,
			"config": (data.get("world", {}) as Dictionary).duplicate(true),
			"spawn": [],
			"edits": (data.get("edits", []) as Array).duplicate(true),
			"revision": 0,
			"game_ready": bool(meta.get("structure_built", false)),
			"game_ready_meta": meta.duplicate(true),
			"meta": {},
		}
		data["worlds"] = {default_id: entry}
		data["world_order"] = [default_id]
	var worlds: Dictionary = data["worlds"]
	if not worlds.has(default_id):
		worlds[default_id] = {
			"id": default_id,
			"config": (data.get("world", {}) as Dictionary).duplicate(true),
			"spawn": [],
			"edits": (data.get("edits", []) as Array).duplicate(true),
			"revision": 0,
			"game_ready": bool((data.get("meta", {}) as Dictionary).get("structure_built", false)) if data.get("meta") is Dictionary else false,
			"game_ready_meta": (data.get("meta", {}) as Dictionary).duplicate(true) if data.get("meta") is Dictionary else {},
			"meta": {},
		}
	for wid_variant in worlds.keys():
		var wid := str(wid_variant)
		var entry_variant = worlds[wid_variant]
		if not (entry_variant is Dictionary):
			entry_variant = {}
		var entry: Dictionary = entry_variant
		entry["id"] = wid
		if not (entry.get("config") is Dictionary):
			entry["config"] = {}
		else:
			(entry["config"] as Dictionary).erase("terrain_profile")
		if not (entry.get("edits") is Array):
			entry["edits"] = []
		if not (entry.get("spawn") is Array):
			entry["spawn"] = []
		if not entry.has("revision"):
			entry["revision"] = 0
		if not entry.has("game_ready"):
			entry["game_ready"] = false
		if not (entry.get("game_ready_meta") is Dictionary):
			entry["game_ready_meta"] = {}
		if not (entry.get("meta") is Dictionary):
			entry["meta"] = {}
		worlds[wid_variant] = entry
	if not worlds.has(active_id):
		active_id = default_id if worlds.has(default_id) else str(worlds.keys()[0])
	# Ensure a deterministic order list.
	var order: Array = []
	if data.get("world_order") is Array:
		for wid_variant in data["world_order"]:
			var wid := str(wid_variant)
			if worlds.has(wid) and not order.has(wid):
				order.append(wid)
	for wid_variant in worlds.keys():
		var wid := str(wid_variant)
		if not order.has(wid):
			order.append(wid)
	data["default_world_id"] = default_id
	data["active_world_id"] = active_id
	data["world_order"] = order
	return data


## Returns a normalized copy of a save dictionary (adds `worlds`/`default_world_id`/
## `active_world_id` for legacy single-world saves).
static func normalize(data: Dictionary) -> Dictionary:
	var copy := data.duplicate(true)
	return _normalize_worlds_inplace(copy)


static func get_default_world_id(data: Dictionary) -> String:
	_normalize_worlds_inplace(data)
	return str(data.get("default_world_id", "default"))


static func get_active_world_id(data: Dictionary) -> String:
	_normalize_worlds_inplace(data)
	return str(data.get("active_world_id", "default"))


static func get_world_ids(data: Dictionary) -> Array:
	_normalize_worlds_inplace(data)
	var result: Array = []
	for wid_variant in data.get("world_order", []):
		var wid := str(wid_variant)
		if not result.has(wid):
			result.append(wid)
	for wid_variant in (data.get("worlds", {}) as Dictionary).keys():
		var wid := str(wid_variant)
		if not result.has(wid):
			result.append(wid)
	return result


static func get_world_entry(data: Dictionary, world_id: String = "") -> Dictionary:
	_normalize_worlds_inplace(data)
	var worlds: Dictionary = data.get("worlds", {})
	var wid := world_id if world_id != "" else get_active_world_id(data)
	if not worlds.has(wid):
		return {}
	return (worlds[wid] as Dictionary).duplicate(true)


static func get_world_config(data: Dictionary, world_id: String = "") -> Dictionary:
	var entry := get_world_entry(data, world_id)
	return (entry.get("config", {}) as Dictionary).duplicate(true)


static func get_world_edits(data: Dictionary, world_id: String = "") -> Array:
	var entry := get_world_entry(data, world_id)
	return (entry.get("edits", []) as Array).duplicate(true)


static func get_world_meta(data: Dictionary, world_id: String = "") -> Dictionary:
	var entry := get_world_entry(data, world_id)
	return (entry.get("meta", {}) as Dictionary).duplicate(true)


static func get_world_spawn(data: Dictionary, world_id: String = "") -> Vector3:
	var entry := get_world_entry(data, world_id)
	var spawn_value = entry.get("spawn", null)
	if spawn_value is Array and (spawn_value as Array).size() >= 3:
		return _to_vec3(spawn_value)
	if world_id == "" or world_id == get_active_world_id(data):
		var player: Dictionary = decode_player(data.get("player", {}))
		return player.get("position", Vector3.ZERO)
	return Vector3.ZERO


## Summaries for world-selection UIs: `{id, active, default, seed, chunk_size, edits,
## revision, game_ready, spawn, meta}` per world in save order.
static func get_world_summaries(data: Dictionary) -> Array:
	_normalize_worlds_inplace(data)
	var summaries: Array = []
	var active_id := get_active_world_id(data)
	var default_id := get_default_world_id(data)
	for wid_variant in get_world_ids(data):
		var wid := str(wid_variant)
		var entry := get_world_entry(data, wid)
		var config: Dictionary = entry.get("config", {})
		summaries.append({
			"id": wid,
			"active": wid == active_id,
			"default": wid == default_id,
			"seed": int(config.get("seed", 0)),
			"chunk_size": int(config.get("chunk_size", 16)),
			"edits": (entry.get("edits", []) as Array).size(),
			"revision": int(entry.get("revision", 0)),
			"game_ready": bool(entry.get("game_ready", false)),
			"spawn": get_world_spawn(data, wid),
			"meta": (entry.get("meta", {}) as Dictionary).duplicate(true),
		})
	return summaries


## Returns a normalized copy with `world_id` selected as active world. When the selection
## differs from the previous active world, the player's encoded position is moved to that
## world's saved spawn (if present). Empty dictionary when the world id is unknown.
static func select_world(data: Dictionary, world_id: String) -> Dictionary:
	var copy := normalize(data)
	var worlds: Dictionary = copy.get("worlds", {})
	if world_id == "" or not worlds.has(world_id):
		return {}
	var previous := str(copy.get("active_world_id", ""))
	copy["active_world_id"] = world_id
	var player: Dictionary = (copy.get("player", {}) as Dictionary).duplicate(true)
	player["world_id"] = world_id
	var entry: Dictionary = worlds[world_id]
	if world_id != previous and entry.get("spawn") is Array and (entry["spawn"] as Array).size() >= 3:
		player["position"] = (entry["spawn"] as Array).duplicate()
	copy["player"] = player
	return copy


# ---------------------------------------------------------------------------
# Capture / persistence / restore
# ---------------------------------------------------------------------------

## Builds a save payload from an authoritative `VoxelServer` (all registered worlds), the
## primary player state and extra game metadata. `extra` may include:
## - `active_world_id` (defaults to primary_player.world_id or server.default_world_id);
## - `world_meta: {world_id: {...}}` per-world custom metadata;
## - any other JSON-friendly game metadata stored in the top-level `meta`.
static func capture(server: VoxelServer, primary_player: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	if server == null or server.world == null:
		return {}
	var meta := extra.duplicate(true)
	var world_meta_input = meta.get("world_meta", {})
	if world_meta_input is Dictionary:
		meta.erase("world_meta")
	else:
		world_meta_input = {}
	var active_world_id := str(extra.get("active_world_id", primary_player.get("world_id", server.default_world_id)))
	if not server.has_world(active_world_id):
		active_world_id = server.default_world_id if server.has_world(server.default_world_id) else ""
	var world_ids: Array = server.get_world_ids()
	if world_ids.is_empty():
		# Unstarted server with only the `world` property assigned: capture it directly.
		world_ids = [server.default_world_id if server.default_world_id != "" else "default"]
	var default_id := server.default_world_id if server.has_world(server.default_world_id) else str(world_ids[0])
	if active_world_id == "" or not world_ids.has(active_world_id):
		active_world_id = default_id
	var worlds_out: Dictionary = {}
	var default_config: Dictionary = {}
	var default_edits: Array = []
	for wid_variant in world_ids:
		var wid := str(wid_variant)
		var world_obj: VoxelWorld = null
		if server.has_world(wid):
			world_obj = server.get_world(wid)
		elif wid == server.default_world_id:
			world_obj = server.world
		if world_obj == null:
			continue
		var config := world_config_from(world_obj)
		var edits: Array = server.export_journal_edits(wid) if server.has_world(wid) else []
		var entry_meta: Dictionary = {}
		if world_meta_input is Dictionary and (world_meta_input as Dictionary).get(wid) is Dictionary:
			entry_meta = ((world_meta_input as Dictionary)[wid] as Dictionary).duplicate(true)
		var entry := {
			"id": wid,
			"config": config,
			"spawn": _vec3_array(server.get_world_spawn(wid) if server.has_world(wid) else Vector3.ZERO),
			"edits": edits,
			"revision": server.get_revision(wid) if server.has_world(wid) else 0,
			"game_ready": server.is_game_ready(wid) if server.has_world(wid) else false,
			"game_ready_meta": server.get_game_ready_meta(wid) if server.has_world(wid) else {},
			"meta": entry_meta,
		}
		worlds_out[wid] = entry
		if wid == default_id:
			default_config = config
			default_edits = edits
	if worlds_out.is_empty():
		return {}
	if default_config.is_empty():
		# Default world was not registered; mirror the first world to keep top-level fields valid.
		default_id = str(worlds_out.keys()[0])
		default_config = (worlds_out[default_id].get("config", {}) as Dictionary).duplicate(true)
		default_edits = (worlds_out[default_id].get("edits", []) as Array).duplicate(true)
	meta["game"] = str(meta.get("game", GAME_ID))
	var player_info := primary_player.duplicate(true)
	player_info["world_id"] = active_world_id
	return {
		"format": FORMAT,
		"saved_at": int(Time.get_unix_time_from_system()),
		"pack_hash": server.pack_hash,
		"world": default_config,
		"edits": default_edits,
		"meta": meta,
		"worlds": worlds_out,
		"world_order": world_ids,
		"default_world_id": default_id,
		"active_world_id": active_world_id,
		"player": encode_player(player_info),
	}


static func write_slot(slot: String, data: Dictionary, dir_path: String = DEFAULT_DIR) -> Dictionary:
	var clean_slot := sanitize_slot(slot)
	if data.is_empty():
		return {"ok": false, "slot": clean_slot, "error": "empty_save"}
	var normalized := normalize(data)
	if normalized.is_empty() or not normalized.has("world") or not normalized.has("edits"):
		return {"ok": false, "slot": clean_slot, "error": "invalid_save"}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path) if dir_path.begins_with("user://") or dir_path.begins_with("res://") else dir_path)
	var path := slot_path(clean_slot, dir_path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "slot": clean_slot, "path": path, "error": "cannot_write"}
	file.store_string(JSON.stringify(normalized, "  ") + "\n")
	return {"ok": true, "slot": clean_slot, "path": path, "error": "", "edits": (normalized.get("edits", []) as Array).size() if normalized.get("edits") is Array else 0, "worlds": (normalized.get("worlds", {}) as Dictionary).size()}


static func read_slot(slot: String, dir_path: String = DEFAULT_DIR) -> Dictionary:
	var path := slot_path(slot, dir_path)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		return {}
	var data: Dictionary = parsed
	if int(data.get("format", 0)) != FORMAT or not data.has("world") or not data.has("edits"):
		return {}
	data = _normalize_worlds_inplace(data)
	# Keep a coherent player world id / active world for legacy saves.
	if data.get("player") is Dictionary:
		var player_data: Dictionary = data["player"]
		if not player_data.has("world_id"):
			player_data["world_id"] = str(data.get("active_world_id", data.get("default_world_id", "default")))
	return data


static func delete_slot(slot: String, dir_path: String = DEFAULT_DIR) -> bool:
	var path := slot_path(slot, dir_path)
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK or not FileAccess.file_exists(path)


static func list_slots(dir_path: String = DEFAULT_DIR) -> Array:
	var result: Array = []
	var abs_dir := ProjectSettings.globalize_path(dir_path)
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return result
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var slot := file_name.get_basename()
		var data := read_slot(slot, dir_path)
		if data.is_empty():
			continue
		var player: Dictionary = decode_player(data.get("player", {}))
		var pos: Vector3 = player["position"]
		var meta: Dictionary = data.get("meta", {})
		var world_ids := get_world_ids(data)
		result.append({
			"slot": slot,
			"path": abs_dir.path_join(file_name),
			"saved_at": int(data.get("saved_at", 0)),
			"pack_hash": str(data.get("pack_hash", "")),
			"player_name": str(player.get("name", "Joueur")),
			"player_position": pos,
			"player_world_id": str(player.get("world_id", get_active_world_id(data))),
			"edits": (data.get("edits", []) as Array).size(),
			"worlds": world_ids.size(),
			"world_ids": world_ids,
			"active_world_id": get_active_world_id(data),
			"default_world_id": get_default_world_id(data),
			"structure_built": bool(meta.get("structure_built", false)),
		})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["saved_at"]) != int(b["saved_at"]):
			return int(a["saved_at"]) > int(b["saved_at"])
		return str(a["slot"]) < str(b["slot"])
	)
	return result


static func is_compatible(data: Dictionary, pack_hash: String) -> bool:
	return not data.is_empty() and int(data.get("format", 0)) == FORMAT and str(data.get("pack_hash", "")) == pack_hash


## Restores one saved world into an already-registered server world: imports its journal with
## its revision, restores its spawn and (when `apply_ready`) its game-ready state/meta.
## Returns `{ok, world_id, imported, revision, entry, error}`.
static func restore_world_into_server(server: VoxelServer, data: Dictionary, world_id: String = "", apply_ready: bool = true) -> Dictionary:
	var normalized := normalize(data)
	if server == null or normalized.is_empty():
		return {"ok": false, "world_id": world_id, "imported": 0, "revision": 0, "entry": {}, "error": "invalid_server_or_save"}
	var wid := world_id if world_id != "" else get_active_world_id(normalized)
	var entry := get_world_entry(normalized, wid)
	if entry.is_empty():
		return {"ok": false, "world_id": wid, "imported": 0, "revision": 0, "entry": {}, "error": "unknown_saved_world"}
	if not server.has_world(wid):
		return {"ok": false, "world_id": wid, "imported": 0, "revision": 0, "entry": entry, "error": "world_not_registered"}
	var imported := server.import_journal_edits(entry.get("edits", []), int(entry.get("revision", 0)), wid)
	if entry.get("spawn") is Array and (entry["spawn"] as Array).size() >= 3:
		server.set_world_spawn(wid, _to_vec3(entry["spawn"]))
	if apply_ready and bool(entry.get("game_ready", false)):
		var ready_meta: Dictionary = entry.get("game_ready_meta", {}) if entry.get("game_ready_meta") is Dictionary else {}
		server.mark_game_ready(ready_meta, wid)
	return {
		"ok": true,
		"world_id": wid,
		"imported": imported,
		"revision": server.get_revision(wid),
		"entry": entry,
		"error": "",
	}


## Restores every saved world that is registered on `server` (unregistered worlds are
## reported in `missing` so the game layer can create them from `get_world_config()` first).
static func restore_all_worlds_into_server(server: VoxelServer, data: Dictionary, apply_ready: bool = true) -> Dictionary:
	var normalized := normalize(data)
	var report := {"ok": true, "worlds": {}, "restored": 0, "missing": []}
	if server == null or normalized.is_empty():
		report["ok"] = false
		return report
	for wid_variant in get_world_ids(normalized):
		var wid := str(wid_variant)
		if not server.has_world(wid):
			report["missing"].append(wid)
			report["ok"] = false
			continue
		var result := restore_world_into_server(server, normalized, wid, apply_ready)
		report["worlds"][wid] = result
		if bool(result.get("ok", false)):
			report["restored"] = int(report["restored"]) + 1
		else:
			report["ok"] = false
	return report
