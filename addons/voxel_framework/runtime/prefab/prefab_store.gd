class_name PrefabStore
extends RefCounted
## Data-only prefab files (`user://prefabs/<id>.json`).
## A prefab stores oriented voxel blocks (registry id + turns + vertical flip) and tagged
## markers carrying free text notes. Markers are authoring metadata: the game layer reads
## them (anchors, connections, spawns, chest points, ...) and they are never rendered to
## the player in game.

const FORMAT := 1
const DEFAULT_DIR := "user://prefabs"


static func sanitize_id(text: String) -> String:
	var result := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			result += char(code)
		elif code >= 65 and code <= 90:
			result += char(code + 32)
		elif code == 95 or code == 45 or code == 32 or code == 9 or code == 46:
			if result != "" and not result.ends_with("_"):
				result += "_"
	while result.begins_with("_"):
		result = result.substr(1)
	while result.ends_with("_"):
		result = result.substr(0, result.length() - 1)
	if result == "":
		return "prefab"
	return result


static func _is_number(value) -> bool:
	return value is int or value is float


static func _to_vec3_array(value) -> Array:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Vector3i:
		return [value.x, value.y, value.z]
	if value is Array and value.size() >= 3:
		return [float(value[0]), float(value[1]), float(value[2])]
	return [0.0, 0.0, 0.0]


static func _block_less(a: Dictionary, b: Dictionary) -> bool:
	var pa = a.get("pos", [0, 0, 0])
	var pb = b.get("pos", [0, 0, 0])
	for axis in 3:
		var va := int(pa[axis])
		var vb := int(pb[axis])
		if va != vb:
			return va < vb
	return int(a.get("id", 0)) < int(b.get("id", 0))


static func make_data(prefab_name: String, blocks: Array, markers: Array) -> Dictionary:
	var clean_name := prefab_name.strip_edges()
	if clean_name == "":
		clean_name = "prefab"
	var clean_blocks: Array = []
	for block_variant in blocks:
		if not (block_variant is Dictionary):
			continue
		var block: Dictionary = block_variant
		var pos = block.get("pos", block.get("cell", [0, 0, 0]))
		if pos is Vector3i:
			pos = [pos.x, pos.y, pos.z]
		if not (pos is Array) or pos.size() < 3:
			continue
		clean_blocks.append({
			"pos": [int(pos[0]), int(pos[1]), int(pos[2])],
			"id": int(block.get("id", 0)),
			"turns": posmod(int(block.get("turns", 0)), 4),
			"flip": bool(block.get("flip", false)),
		})
	clean_blocks.sort_custom(_block_less)
	var clean_markers: Array = []
	for marker_variant in markers:
		if not (marker_variant is Dictionary):
			continue
		var marker: Dictionary = marker_variant
		var arr := _to_vec3_array(marker.get("position", Vector3.ZERO))
		clean_markers.append({
			"id": int(marker.get("id", clean_markers.size() + 1)),
			"tag": str(marker.get("tag", "marker")).strip_edges(),
			"text": str(marker.get("text", "")),
			"position": arr,
		})
	return {
		"format": FORMAT,
		"id": sanitize_id(clean_name),
		"name": clean_name,
		"blocks": clean_blocks,
		"markers": clean_markers,
	}


static func validate(data: Dictionary) -> Array:
	var errors: Array = []
	if int(data.get("format", 0)) != FORMAT:
		errors.append("Format de prefab non supporté (attendu %d)." % FORMAT)
	if str(data.get("name", "")).strip_edges() == "":
		errors.append("Le nom du prefab est vide.")
	var blocks_variant = data.get("blocks", [])
	if not (blocks_variant is Array):
		errors.append("Le champ blocks doit être une liste.")
	else:
		var seen_cells: Dictionary = {}
		for block_variant in blocks_variant:
			if not (block_variant is Dictionary):
				errors.append("Bloc invalide.")
				continue
			var block: Dictionary = block_variant
			var pos = block.get("pos", [])
			if not (pos is Array) or pos.size() != 3 or not (_is_number(pos[0]) and _is_number(pos[1]) and _is_number(pos[2])):
				errors.append("Bloc avec position invalide.")
				continue
			var cell := Vector3i(int(round(float(pos[0]))), int(round(float(pos[1]))), int(round(float(pos[2]))))
			if seen_cells.has(cell):
				errors.append("Bloc en double à %s." % str(cell))
			seen_cells[cell] = true
			if int(block.get("id", 0)) <= 0:
				errors.append("Bloc %s avec identifiant de voxel invalide." % str(cell))
			var turns := int(block.get("turns", 0))
			if turns < 0 or turns > 3:
				errors.append("Bloc %s avec rotation invalide." % str(cell))
	var markers_variant = data.get("markers", [])
	if not (markers_variant is Array):
		errors.append("Le champ markers doit être une liste.")
	else:
		var seen_markers: Dictionary = {}
		for marker_variant in markers_variant:
			if not (marker_variant is Dictionary):
				errors.append("Marqueur invalide.")
				continue
			var marker: Dictionary = marker_variant
			if str(marker.get("tag", "")).strip_edges() == "":
				errors.append("Marqueur sans tag.")
			var pos = marker.get("position", [])
			if not (pos is Array) or pos.size() != 3 or not (_is_number(pos[0]) and _is_number(pos[1]) and _is_number(pos[2])):
				errors.append("Marqueur avec position invalide.")
			if not (marker.get("text", "") is String):
				errors.append("Le texte du marqueur doit être une chaîne.")
			var marker_id := int(marker.get("id", 0))
			if seen_markers.has(marker_id):
				errors.append("Identifiant de marqueur en double : %d." % marker_id)
			seen_markers[marker_id] = true
	return errors


static func save_data(data: Dictionary, dir: String = DEFAULT_DIR) -> Dictionary:
	var errors := validate(data)
	if not errors.is_empty():
		return {"ok": false, "error": " ; ".join(errors)}
	var prefab_id := sanitize_id(str(data.get("name", "prefab")))
	var payload := data.duplicate(true)
	payload["id"] = prefab_id
	var mk := DirAccess.make_dir_recursive_absolute(dir)
	if mk != OK and mk != ERR_ALREADY_EXISTS:
		return {"ok": false, "error": "Impossible de créer le dossier %s." % dir}
	var path := dir.path_join(prefab_id + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Impossible d'écrire %s." % path}
	file.store_string(JSON.stringify(payload, "  ") + "\n")
	file.close()
	return {"ok": true, "path": path, "id": prefab_id}


static func save_prefab(prefab_name: String, blocks: Array, markers: Array, dir: String = DEFAULT_DIR) -> Dictionary:
	return save_data(make_data(prefab_name, blocks, markers), dir)


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Fichier introuvable : %s" % path}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {"ok": false, "error": "JSON invalide dans %s." % path}
	var errors := validate(parsed)
	if not errors.is_empty():
		return {"ok": false, "error": " ; ".join(errors)}
	return {"ok": true, "data": parsed, "path": path}


static func list_prefabs(dir: String = DEFAULT_DIR) -> Array:
	var result: Array = []
	var access := DirAccess.open(dir)
	if access == null:
		return result
	for file_name in access.get_files():
		if not file_name.ends_with(".json"):
			continue
		var path := dir.path_join(file_name)
		var loaded := load_file(path)
		if not bool(loaded.get("ok", false)):
			continue
		var data: Dictionary = loaded["data"]
		var blocks = data.get("blocks", [])
		var markers = data.get("markers", [])
		result.append({
			"id": str(data.get("id", file_name.get_basename())),
			"name": str(data.get("name", file_name.get_basename())),
			"path": path,
			"blocks": blocks.size() if blocks is Array else 0,
			"markers": markers.size() if markers is Array else 0,
			"modified": FileAccess.get_modified_time(path),
		})
	result.sort_custom(func(a, b): return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return result


static func delete_prefab(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK
