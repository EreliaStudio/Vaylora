class_name VoxelContentPack
extends RefCounted
## Data-only content pack: JSON definitions + PNG textures in a directory, zippable.
## A pack holds shapes, voxels, model parts, models and animations. It never holds code.

const FORMAT_VERSION := 2
const DEFAULT_DIR := "user://pack"
const STARTER_DIR := "res://starter_pack"
## Built-in content types exposed through the same generic content API as game-defined
## types, so custom pages (and games) can treat every content type uniformly.
const BUILTIN_CONTENT_TYPES := {
	"material": {"id": "material", "folder": "materials", "label": "Matériau", "plural": "Matériaux"},
	"shape": {"id": "shape", "folder": "shapes", "label": "Forme", "plural": "Formes"},
	"collision_shape": {"id": "collision_shape", "folder": "collision_shapes", "label": "Collision", "plural": "Collisions"},
	"voxel": {"id": "voxel", "folder": "voxels", "label": "Voxel", "plural": "Voxels"},
	"part": {"id": "part", "folder": "parts", "label": "Partie", "plural": "Parties"},
	"model": {"id": "model", "folder": "models", "label": "Modèle", "plural": "Modèles"},
	"animation": {"id": "animation", "folder": "animations", "label": "Animation", "plural": "Animations"},
}

var pack_dir := DEFAULT_DIR
var manifest: Dictionary = {}
var material_defs: Dictionary = {}
var shape_defs: Dictionary = {}
var collision_shape_defs: Dictionary = {}
var voxel_defs: Dictionary = {}
var part_defs: Dictionary = {}
var model_defs: Dictionary = {}
var anim_defs: Dictionary = {}
## Custom content types registered by a game: type id -> {id: definition dictionary}.
var custom_defs: Dictionary = {}
var translations: VoxelTranslations = null
var _content_types: Dictionary = {}

var _material_images: Dictionary = {}
var _material_textures: Dictionary = {}
var _part_images: Dictionary = {}
var _part_textures: Dictionary = {}
var _snapshot: Dictionary = {}


func _init() -> void:
	translations = VoxelTranslations.new()


# ---------------------------------------------------------------------------
# Loading / saving
# ---------------------------------------------------------------------------

static func load_or_create(dir_path: String = DEFAULT_DIR, seed_dir: String = STARTER_DIR) -> VoxelContentPack:
	var local_manifest := _read_json(dir_path.path_join("pack.json"))
	var seed_manifest := _read_json(seed_dir.path_join("pack.json"))
	var should_seed := local_manifest.is_empty()
	if not should_seed and not seed_manifest.is_empty():
		# A newer bundled starter pack (version bump) replaces the working copy so new default
		# shapes/voxels reach existing players; edits made in the creator survive same-version runs.
		if _version_greater(str(seed_manifest.get("version", "0")), str(local_manifest.get("version", "0"))):
			_remove_tree(dir_path)
			should_seed = true
	if should_seed:
		_remove_tree(dir_path)
		_copy_tree(seed_dir, dir_path)
	var pack := VoxelContentPack.new()
	pack.pack_dir = dir_path
	pack.load_dir(dir_path)
	return pack


static func _version_parts(version: String) -> Array:
	var parts: Array = []
	for piece in version.split("."):
		parts.append(int(piece) if piece.is_valid_int() else 0)
	return parts


static func _version_greater(a: String, b: String) -> bool:
	var pa := _version_parts(a)
	var pb := _version_parts(b)
	for i in maxi(pa.size(), pb.size()):
		var va := int(pa[i]) if i < pa.size() else 0
		var vb := int(pb[i]) if i < pb.size() else 0
		if va != vb:
			return va > vb
	return false


static func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


static func _copy_tree(source: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target)
	var dir := DirAccess.open(source)
	if dir == null:
		return
	for file_name in dir.get_files():
		if file_name.ends_with(".import") or file_name.ends_with(".uid") or file_name == ".gdignore":
			continue
		DirAccess.copy_absolute(source.path_join(file_name), target.path_join(file_name))
	for sub in dir.get_directories():
		_copy_tree(source.path_join(sub), target.path_join(sub))


func load_dir(dir_path: String) -> void:
	pack_dir = dir_path
	material_defs.clear()
	shape_defs.clear()
	collision_shape_defs.clear()
	voxel_defs.clear()
	part_defs.clear()
	model_defs.clear()
	anim_defs.clear()
	for type_id in custom_defs:
		(custom_defs[type_id] as Dictionary).clear()
	_material_images.clear()
	_material_textures.clear()
	_part_images.clear()
	_part_textures.clear()
	_snapshot = {}
	manifest = _read_json(pack_dir.path_join("pack.json"))
	if manifest.is_empty():
		manifest = {"format": FORMAT_VERSION, "id": "pack", "name": "Content Pack", "version": "2.0.0"}
	_read_defs("materials", material_defs)
	_read_defs("shapes", shape_defs)
	_read_defs("collision_shapes", collision_shape_defs)
	_read_defs("voxels", voxel_defs)
	_read_defs("parts", part_defs)
	_read_defs("models", model_defs)
	_read_defs("animations", anim_defs)
	if translations == null:
		translations = VoxelTranslations.new()
	translations.load_dir(pack_dir)
	for type_id in _content_types:
		var schema: Dictionary = _content_types[type_id]
		_read_defs(str(schema["folder"]), custom_defs[type_id])


func _read_defs(folder: String, target: Dictionary) -> void:
	var dir_path := pack_dir.path_join(folder)
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var data := _read_json(dir_path.path_join(file_name))
		if data.is_empty() or not data.has("id"):
			continue
		target[str(data["id"])] = data


func save() -> void:
	DirAccess.make_dir_recursive_absolute(pack_dir)
	manifest["format"] = FORMAT_VERSION
	manifest.erase("atlas")
	_write_json(pack_dir.path_join("pack.json"), manifest)
	_write_defs("materials", material_defs)
	_write_defs("shapes", shape_defs)
	_write_defs("collision_shapes", collision_shape_defs)
	_write_defs("voxels", voxel_defs)
	_write_defs("parts", part_defs)
	_write_defs("models", model_defs)
	_write_defs("animations", anim_defs)
	for type_id in _content_types:
		_write_defs(str(_content_types[type_id]["folder"]), custom_defs[type_id])
	if translations != null:
		if VoxelTranslations.key_mode:
			translations.ensure_keys(collect_translation_keys())
		translations.save()
	_snapshot = {}


func _write_defs(folder: String, defs: Dictionary) -> void:
	var dir_path := pack_dir.path_join(folder)
	DirAccess.make_dir_recursive_absolute(dir_path)
	var dir := DirAccess.open(dir_path)
	if dir != null:
		for file_name in dir.get_files():
			if file_name.ends_with(".json") and not defs.has(file_name.get_basename()):
				DirAccess.remove_absolute(dir_path.path_join(file_name))
	for id in defs:
		_write_json(dir_path.path_join(str(id) + ".json"), defs[id])


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


func _write_json(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write %s" % path)
		return
	file.store_string(JSON.stringify(data, "  ") + "\n")


## Collects display translation keys referenced by the pack: built-in top-level `name`
## fields, custom top-level `name` fields and every `*_key` string found recursively.
func collect_translation_keys() -> Array:
	var keys: Array = []
	for defs in [material_defs, shape_defs, collision_shape_defs, voxel_defs, part_defs, model_defs, anim_defs]:
		for id_variant in (defs as Dictionary):
			var def = (defs as Dictionary)[id_variant]
			if def is Dictionary:
				var display_key := str((def as Dictionary).get("name", "")).strip_edges()
				if display_key != "":
					keys.append(display_key)
	for type_id in custom_defs:
		var defs: Dictionary = custom_defs[type_id]
		for id_variant in defs:
			var def = defs[id_variant]
			if not (def is Dictionary):
				continue
			var top_name := str((def as Dictionary).get("name", "")).strip_edges()
			if top_name != "":
				keys.append(top_name)
			var top_description := str((def as Dictionary).get("description", "")).strip_edges()
			if top_description != "":
				keys.append(top_description)
			_collect_keys_recursive(def, keys)
	return keys


static func _collect_keys_recursive(value, keys: Array) -> void:
	if value is Dictionary:
		for key_variant in (value as Dictionary):
			var key := str(key_variant)
			var item = (value as Dictionary)[key_variant]
			if (key == "name_key" or key == "description_key" or key.ends_with("_key")) and item is String:
				var text := (item as String).strip_edges()
				if text != "":
					keys.append(text)
			elif item is Dictionary or item is Array:
				_collect_keys_recursive(item, keys)
	elif value is Array:
		for item in value:
			if item is Dictionary or item is Array:
				_collect_keys_recursive(item, keys)


## Resolves a definition's display name through the translation catalog. Supports custom
## `name_key` entries and built-in/schema `name` translation keys, falling back to the raw
## value then `fallback_id`.
func content_display_name(data: Dictionary, fallback_id: String = "", locale: String = "fr") -> String:
	if data.is_empty():
		return fallback_id
	var lookup := str(data.get("name_key", "")).strip_edges()
	if lookup == "":
		lookup = str(data.get("name", "")).strip_edges()
	if lookup == "":
		return fallback_id
	if translations != null:
		var resolved := translations.resolve(lookup, locale)
		if resolved.strip_edges() != "":
			return resolved
	return lookup


## Generates a stored display/description key for a new/duplicated built-in or schema entry.
## In key mode this becomes `content.<type>.<id>.<field>` (e.g. `.name` / `.description`),
## copying existing translation values from `copy_from_key` when present, and ensures the
## key exists in every locale file.
func make_content_display_key(type_id: String, id: String, field: String, fallback_text: String, copy_from_key: String = "") -> String:
	if not VoxelTranslations.key_mode:
		return fallback_text
	var key := "content.%s.%s.%s" % [type_id, id, field]
	if translations != null:
		if copy_from_key != "" and copy_from_key != key and translations.has_key(copy_from_key):
			for locale_variant in translations.locale_ids():
				var locale := str(locale_variant)
				var text := translations.get_text(copy_from_key, locale)
				if text.strip_edges() != "":
					translations.set_translation(key, locale, text)
		translations.ensure_key(key)
	return key


## Convenience wrapper generating the stored `name` key.
func make_content_display_name(type_id: String, id: String, fallback_text: String, copy_from_key: String = "") -> String:
	return make_content_display_key(type_id, id, "name", fallback_text, copy_from_key)


## Ensures a display name key exists in every locale file (no-op outside key mode).
func ensure_display_name_key(value: String) -> void:
	if not VoxelTranslations.key_mode or translations == null:
		return
	var key := value.strip_edges()
	if key != "":
		translations.ensure_key(key)


func invalidate() -> void:
	_snapshot = {}


# ---------------------------------------------------------------------------
# IDs and helpers
# ---------------------------------------------------------------------------

static func slug(text: String, fallback: String = "item") -> String:
	var out := ""
	var lower := text.strip_edges().to_lower()
	for i in lower.length():
		var ch := lower[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif ch == " " or ch == "-" or ch == "_":
			out += "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	out = out.strip_edges().lstrip("_").rstrip("_")
	if out.is_empty():
		out = fallback
	return out


static func next_id(prefix: String, defs: Dictionary) -> String:
	var base := slug(prefix, "item")
	if not defs.has(base):
		return base
	var index := 2
	while defs.has("%s_%d" % [base, index]):
		index += 1
	return "%s_%d" % [base, index]


static func v3(value, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback


static func a3(value) -> Array:
	var vec := v3(value)
	return [vec.x, vec.y, vec.z]


static func color_of(value, fallback: Color = Color(0.65, 0.72, 0.82, 1.0)) -> Color:
	if value is Color:
		return value
	if value is Array and value.size() >= 3:
		return Color(float(value[0]), float(value[1]), float(value[2]), float(value[3]) if value.size() >= 4 else 1.0)
	return fallback


static func acolor(value: Color) -> Array:
	return [value.r, value.g, value.b, value.a]


func next_voxel_registry_id() -> int:
	var max_id := 0
	for id in voxel_defs:
		max_id = maxi(max_id, int(voxel_defs[id].get("registry_id", 0)))
	return max_id + 1


# ---------------------------------------------------------------------------
# Generic content types (built-in + game-defined)
# ---------------------------------------------------------------------------

## Registers a game-defined content type stored as `<pack>/<folder>/<id>.json`.
## Spec keys: id (required), folder (default `<id>s`), label, plural, description,
## validate: Callable(data, pack, id) -> String | Array[String],
## build: Callable(pack, id, data) -> Variant (optional, used by build_snapshot()["custom"]).
func register_content_type(spec: Dictionary) -> bool:
	var type_id := str(spec.get("id", "")).strip_edges()
	if type_id == "" or BUILTIN_CONTENT_TYPES.has(type_id) or _content_types.has(type_id):
		return false
	if type_id.contains("/") or type_id.contains("\\") or type_id.contains(" "):
		return false
	var folder := str(spec.get("folder", type_id + "s")).strip_edges()
	if not _safe_relative_path(folder) or folder == "textures" or folder == ".":
		return false
	for builtin_variant in BUILTIN_CONTENT_TYPES.values():
		if str((builtin_variant as Dictionary).get("folder", "")) == folder:
			return false
	for existing in _content_types.values():
		if str((existing as Dictionary).get("folder", "")) == folder:
			return false
	if spec.has("validate") and not (spec["validate"] is Callable):
		return false
	if spec.has("build") and not (spec["build"] is Callable):
		return false
	var label := str(spec.get("label", type_id.capitalize()))
	var normalized := {
		"id": type_id,
		"folder": folder,
		"label": label,
		"plural": str(spec.get("plural", label + "s")),
		"description": str(spec.get("description", "")),
		"validate": spec.get("validate", Callable()),
		"build": spec.get("build", Callable()),
	}
	_content_types[type_id] = normalized
	var defs: Dictionary = {}
	custom_defs[type_id] = defs
	if pack_dir != "":
		_read_defs(folder, defs)
	invalidate()
	return true


func unregister_content_type(type_id: String) -> bool:
	if not _content_types.has(type_id):
		return false
	_content_types.erase(type_id)
	custom_defs.erase(type_id)
	invalidate()
	return true


func has_content_type(type_id: String) -> bool:
	return BUILTIN_CONTENT_TYPES.has(type_id) or _content_types.has(type_id)


func get_content_type_ids() -> Array:
	var ids: Array = []
	for type_id in BUILTIN_CONTENT_TYPES:
		ids.append(str(type_id))
	for type_id in _content_types:
		ids.append(str(type_id))
	return ids


func get_content_type_schema(type_id: String) -> Dictionary:
	if BUILTIN_CONTENT_TYPES.has(type_id):
		return (BUILTIN_CONTENT_TYPES[type_id] as Dictionary).duplicate(true)
	if _content_types.has(type_id):
		return (_content_types[type_id] as Dictionary).duplicate(false)
	return {}


## Returns the live definitions dictionary for a content type (or an empty dict if unknown).
func get_content_defs(type_id: String) -> Dictionary:
	match type_id:
		"material":
			return material_defs
		"shape":
			return shape_defs
		"collision_shape":
			return collision_shape_defs
		"voxel":
			return voxel_defs
		"part":
			return part_defs
		"model":
			return model_defs
		"animation":
			return anim_defs
	if custom_defs.has(type_id):
		return custom_defs[type_id]
	return {}


func get_content_def(type_id: String, id: String) -> Dictionary:
	var defs := get_content_defs(type_id)
	if defs.has(id) and defs[id] is Dictionary:
		return defs[id]
	return {}


func has_content(type_id: String, id: String) -> bool:
	return get_content_defs(type_id).has(id)


func next_content_id(type_id: String, prefix: String = "item") -> String:
	return next_id(prefix, get_content_defs(type_id))


## Creates a new definition, stores it in memory (call save() to persist) and returns its id.
func create_content(type_id: String, prefix: String = "item", defaults: Dictionary = {}) -> String:
	if not has_content_type(type_id):
		return ""
	var defs := get_content_defs(type_id)
	var new_id := next_id(prefix, defs)
	var data: Dictionary = defaults.duplicate(true)
	data["id"] = new_id
	if not data.has("name") or str(data["name"]).strip_edges() == "":
		data["name"] = str(prefix).capitalize()
	defs[new_id] = data
	invalidate()
	return new_id


func set_content_def(type_id: String, id: String, data: Dictionary) -> bool:
	if not has_content_type(type_id) or id.strip_edges() == "":
		return false
	var defs := get_content_defs(type_id)
	var stored: Dictionary = data.duplicate(true)
	stored["id"] = id
	defs[id] = stored
	invalidate()
	return true


func duplicate_content(type_id: String, source_id: String, suffix: String = "copie") -> String:
	var defs := get_content_defs(type_id)
	if not defs.has(source_id) or not (defs[source_id] is Dictionary):
		return ""
	var clean_suffix := slug(suffix, "copie")
	var new_id := next_id(source_id + "_" + clean_suffix, defs)
	var copy: Dictionary = (defs[source_id] as Dictionary).duplicate(true)
	copy["id"] = new_id
	var suffix_text := "(copie)" if clean_suffix == "copie" else "(%s)" % clean_suffix
	if VoxelTranslations.key_mode and copy.has("name"):
		var source_key := str(copy.get("name", ""))
		copy["name"] = make_content_display_name(type_id, new_id, source_key if source_key != "" else source_id + " " + suffix_text, source_key)
	else:
		var base_name := str(copy.get("name", source_id))
		copy["name"] = base_name + " " + suffix_text
	if VoxelTranslations.key_mode and copy.has("description") and not copy.has("description_key"):
		var source_desc := str(copy.get("description", ""))
		copy["description"] = make_content_display_key(type_id, new_id, "description", source_desc, source_desc)
	defs[new_id] = copy
	invalidate()
	return new_id


func delete_content(type_id: String, id: String) -> bool:
	var defs := get_content_defs(type_id)
	if not defs.has(id):
		return false
	defs.erase(id)
	invalidate()
	return true


func _validate_custom_def(type_id: String, id: String, def) -> Array:
	var errors: Array = []
	if not (def is Dictionary):
		errors.append("définition invalide (objet JSON attendu).")
		return errors
	if str(def.get("id", "")) != id:
		errors.append("l'identifiant interne (« %s ») ne correspond pas au nom de fichier." % str(def.get("id", "")))
	var schema: Dictionary = _content_types.get(type_id, {})
	var validator: Callable = schema.get("validate", Callable())
	if validator.is_valid():
		var result = validator.call(def, self, id)
		if result is String:
			if result.strip_edges() != "":
				errors.append(result)
		elif result is Array:
			for item in result:
				var message := str(item).strip_edges()
				if message != "":
					errors.append(message)
	return errors


## Validates a single definition and returns unprefixed error messages.
func validate_content_entry(type_id: String, id: String) -> Array:
	if custom_defs.has(type_id):
		var defs: Dictionary = custom_defs[type_id]
		if not defs.has(id):
			return ["Entrée introuvable."]
		return _validate_custom_def(type_id, id, defs[id])
	if BUILTIN_CONTENT_TYPES.has(type_id):
		if not get_content_defs(type_id).has(id):
			return ["Entrée introuvable."]
		var prefix := "%s %s : " % [str(BUILTIN_CONTENT_TYPES[type_id]["label"]), id]
		var filtered: Array = []
		for error in validate():
			if str(error).begins_with(prefix):
				filtered.append(str(error).substr(prefix.length()))
		return filtered
	return ["Type de contenu inconnu : %s." % type_id]


## Validates every definition of a content type (prefixed messages, like validate()).
func validate_content_type(type_id: String) -> Array:
	if custom_defs.has(type_id):
		var schema: Dictionary = _content_types[type_id]
		var result: Array = []
		var defs: Dictionary = custom_defs[type_id]
		for id in defs:
			for error in _validate_custom_def(type_id, id, defs[id]):
				result.append("%s %s : %s" % [str(schema["label"]), id, error])
		return result
	if BUILTIN_CONTENT_TYPES.has(type_id):
		var prefix := str(BUILTIN_CONTENT_TYPES[type_id]["label"]) + " "
		var result: Array = []
		for error in validate():
			if str(error).begins_with(prefix):
				result.append(str(error))
		return result
	return []


## Builds the runtime representation of a definition: C++ resources for built-ins, the
## registered `build` callable (or a deep copy) for custom types.
func build_content(type_id: String, id: String):
	if custom_defs.has(type_id):
		var defs: Dictionary = custom_defs[type_id]
		if not defs.has(id):
			return null
		var schema: Dictionary = _content_types[type_id]
		var builder: Callable = schema.get("build", Callable())
		if builder.is_valid():
			return builder.call(self, id, defs[id])
		return (defs[id] as Dictionary).duplicate(true)
	if not has_content(type_id, id):
		return null
	match type_id:
		"material":
			return material_resource(id)
		"shape":
			return shape_resource(id)
		"collision_shape":
			return collision_shape_resource(id)
		"part":
			return build_part(id)
		"model":
			return build_model(id)
		"animation":
			return build_animation(id)
	return get_content_def(type_id, id).duplicate(true)


static func _safe_relative_path(relative_path: String) -> bool:
	var clean := relative_path.strip_edges()
	if clean == "" or clean.begins_with("/") or clean.contains(".."):
		return false
	return true


func read_json_file(relative_path: String) -> Dictionary:
	if not _safe_relative_path(relative_path):
		return {}
	return _read_json(pack_dir.path_join(relative_path))


func write_json_file(relative_path: String, data: Dictionary) -> bool:
	if not _safe_relative_path(relative_path):
		return false
	var path := pack_dir.path_join(relative_path)
	_write_json(path, data)
	invalidate()
	return FileAccess.file_exists(path)


func write_png_file(relative_path: String, image: Image) -> bool:
	if image == null or not _safe_relative_path(relative_path):
		return false
	var path := pack_dir.path_join(relative_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if image.save_png(path) != OK:
		return false
	invalidate()
	return true


# ---------------------------------------------------------------------------
# Shape conversion / resources
# ---------------------------------------------------------------------------

static func shape_to_dict(shape: VoxelShape) -> Dictionary:
	var data := shape.get_shape_data()
	var out_polygons: Array = []
	var source_polygons: Array = data.get("polygons", [])
	for polygon_variant in source_polygons:
		var polygon: Dictionary = polygon_variant
		var positions: PackedVector3Array = polygon.get("positions", PackedVector3Array())
		var uvs: PackedVector2Array = polygon.get("uvs", PackedVector2Array())
		var pos_json: Array = []
		var uv_json: Array = []
		for point in positions:
			pos_json.append([point.x, point.y, point.z])
		for uv in uvs:
			uv_json.append([uv.x, uv.y])
		var out_poly: Dictionary = {"slot": str(polygon.get("slot", "side")), "positions": pos_json, "uvs": uv_json}
		if polygon.has("name") and str(polygon.get("name", "")) != "":
			out_poly["name"] = str(polygon.get("name", ""))
		var holes_json: Array = []
		for hole_variant in polygon.get("holes", []):
			if not (hole_variant is Dictionary):
				continue
			var hole: Dictionary = hole_variant
			var hole_pos: Array = []
			var hole_uv: Array = []
			for point in hole.get("positions", []):
				hole_pos.append([point.x, point.y, point.z])
			for uv in hole.get("uvs", []):
				hole_uv.append([uv.x, uv.y])
			if hole_pos.size() >= 3:
				holes_json.append({"positions": hole_pos, "uvs": hole_uv})
		if not holes_json.is_empty():
			out_poly["holes"] = holes_json
		out_polygons.append(out_poly)
	return {
		"slots": Array(data.get("slots", PackedStringArray())),
		"polygons": out_polygons,
	}


static func shape_from_dict(data: Dictionary) -> VoxelShape:
	var shape := VoxelShape.new()
	var slots: Array = data.get("slots", [])
	shape.set_slots(PackedStringArray(slots))
	var polygons: Array = []
	for polygon_variant in data.get("polygons", []):
		if not (polygon_variant is Dictionary):
			continue
		var polygon: Dictionary = polygon_variant
		var positions := PackedVector3Array()
		for point in polygon.get("positions", []):
			positions.append(v3(point))
		var uvs := PackedVector2Array()
		for uv in polygon.get("uvs", []):
			if uv is Array and uv.size() >= 2:
				uvs.append(Vector2(float(uv[0]), float(uv[1])))
		if uvs.size() != positions.size():
			uvs.resize(positions.size())
		var poly_out: Dictionary = {"slot": str(polygon.get("slot", "side")), "positions": positions, "uvs": uvs}
		if polygon.has("name") and str(polygon.get("name", "")) != "":
			poly_out["name"] = str(polygon.get("name", ""))
		var holes: Array = []
		for hole_variant in polygon.get("holes", []):
			if not (hole_variant is Dictionary):
				continue
			var hole: Dictionary = hole_variant
			var hole_positions := PackedVector3Array()
			for point in hole.get("positions", []):
				hole_positions.append(v3(point))
			var hole_uvs := PackedVector2Array()
			for uv in hole.get("uvs", []):
				if uv is Array and uv.size() >= 2:
					hole_uvs.append(Vector2(float(uv[0]), float(uv[1])))
			if hole_uvs.size() != hole_positions.size():
				hole_uvs.resize(hole_positions.size())
			if hole_positions.size() >= 3:
				holes.append({"positions": hole_positions, "uvs": hole_uvs})
		if not holes.is_empty():
			poly_out["holes"] = holes
		polygons.append(poly_out)
	shape.set_polygons(polygons)
	return shape


func shape_resource(id: String) -> VoxelShape:
	if not shape_defs.has(id):
		return null
	return shape_from_dict(shape_defs[id].get("data", {}))


# ---------------------------------------------------------------------------
# Part textures
# ---------------------------------------------------------------------------

func part_texture_path(id: String) -> String:
	var def: Dictionary = part_defs.get(id, {})
	var rel: String = str(def.get("texture", "textures/parts/%s.png" % id))
	return pack_dir.path_join(rel)


func part_image(id: String, generate_if_missing: bool = true) -> Image:
	if _part_images.has(id):
		return _part_images[id]
	var path := part_texture_path(id)
	if FileAccess.file_exists(path):
		var loaded := Image.load_from_file(ProjectSettings.globalize_path(path))
		if loaded != null:
			_part_images[id] = loaded
			return loaded
	if generate_if_missing and part_defs.has(id):
		var image := build_part(id).generate_texture(512)
		if image != null:
			_part_images[id] = image
			return image
	return null


func save_part_texture(id: String, image: Image) -> void:
	if image == null:
		return
	var rel := "textures/parts/%s.png" % id
	var path := pack_dir.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	image.save_png(path)
	_part_images[id] = image.duplicate()
	_part_textures.erase(id)
	part_defs[id]["texture"] = rel
	invalidate()


func reload_part_texture(id: String) -> bool:
	_part_images.erase(id)
	_part_textures.erase(id)
	var path := part_texture_path(id)
	if not FileAccess.file_exists(path):
		return false
	var loaded := Image.load_from_file(ProjectSettings.globalize_path(path))
	if loaded == null:
		return false
	_part_images[id] = loaded
	invalidate()
	return true


func part_texture(id: String) -> Texture2D:
	if _part_textures.has(id):
		return _part_textures[id]
	var image := part_image(id, true)
	if image == null:
		return null
	var texture := ImageTexture.create_from_image(image)
	_part_textures[id] = texture
	return texture


# ---------------------------------------------------------------------------
# Material textures / resources
# ---------------------------------------------------------------------------

func material_atlas_relative_path(id: String) -> String:
	var def: Dictionary = material_defs.get(id, {})
	var atlas: Dictionary = def.get("atlas", {})
	return str(atlas.get("texture", "textures/materials/%s.png" % id))


func material_texture_path(id: String) -> String:
	return pack_dir.path_join(material_atlas_relative_path(id))


func clear_material_texture_cache() -> void:
	_material_images.clear()
	_material_textures.clear()
	invalidate()


func material_image(id: String, force_reload: bool = false) -> Image:
	if not force_reload and _material_images.has(id):
		return _material_images[id]
	if not material_defs.has(id):
		return null
	var path := material_texture_path(id)
	if not FileAccess.file_exists(path):
		return null
	var loaded := Image.load_from_file(ProjectSettings.globalize_path(path))
	if loaded != null:
		_material_images[id] = loaded
		return loaded
	return null


func material_texture(id: String, force_reload: bool = false) -> Texture2D:
	if not force_reload and _material_textures.has(id):
		return _material_textures[id]
	var image := material_image(id, force_reload)
	if image == null:
		return null
	var texture := ImageTexture.create_from_image(image)
	_material_textures[id] = texture
	return texture


func import_material_atlas(id: String, source_path: String, target_relative: String = "") -> bool:
	if not material_defs.has(id):
		return false
	var image := Image.load_from_file(source_path)
	if image == null:
		image = Image.load_from_file(ProjectSettings.globalize_path(source_path))
	if image == null:
		return false
	var rel := target_relative.strip_edges()
	if rel == "":
		rel = "textures/materials/%s.png" % id
	if not _safe_relative_path(rel):
		return false
	if not write_png_file(rel, image):
		return false
	var def: Dictionary = material_defs[id]
	var atlas: Dictionary = def.get("atlas", {})
	atlas["texture"] = rel
	def["atlas"] = atlas
	clear_material_texture_cache()
	return true


func save_material_atlas_image(id: String, image: Image) -> bool:
	if not material_defs.has(id) or image == null:
		return false
	var rel := material_atlas_relative_path(id)
	if not write_png_file(rel, image):
		return false
	clear_material_texture_cache()
	return true


func material_resource(id: String) -> VoxelMaterial:
	if not material_defs.has(id):
		return null
	var def: Dictionary = material_defs[id]
	var atlas: Dictionary = def.get("atlas", {})
	var material := VoxelMaterial.new()
	material.set_material_id(id)
	material.set_display_name(str(def.get("name", id)))
	material.set_atlas_texture(material_texture(id))
	material.set_atlas_columns(int(atlas.get("columns", 1)))
	material.set_atlas_rows(int(atlas.get("rows", 1)))
	material.set_tint(color_of(def.get("tint", [1, 1, 1, 1]), Color.WHITE))
	material.set_roughness(float(def.get("roughness", 0.85)))
	material.set_metallic(float(def.get("metallic", 0.0)))
	material.set_alpha_mode(str(def.get("alpha_mode", "opaque")))
	material.set_cull_mode(str(def.get("cull_mode", "back")))
	var emission: Dictionary = def.get("emission", {})
	material.set_emission_color(color_of(emission.get("color", [0, 0, 0, 1]), Color(0, 0, 0, 1)))
	material.set_emission_energy(float(emission.get("energy", 0.0)))
	return material


# ---------------------------------------------------------------------------
# Collision shape conversion / resources
# ---------------------------------------------------------------------------

static func collision_shape_to_dict(shape: VoxelCollisionShape) -> Dictionary:
	var data := shape.get_collision_data()
	var out_polygons: Array = []
	for polygon_variant in data.get("polygons", []):
		if not (polygon_variant is Dictionary):
			continue
		var polygon: Dictionary = polygon_variant
		var positions: PackedVector3Array = polygon.get("positions", PackedVector3Array())
		var pos_json: Array = []
		for point in positions:
			pos_json.append([point.x, point.y, point.z])
		out_polygons.append({"positions": pos_json})
	return {"polygons": out_polygons}


static func collision_shape_from_dict(data: Dictionary) -> VoxelCollisionShape:
	var shape := VoxelCollisionShape.new()
	var polygons: Array = []
	for polygon_variant in data.get("polygons", []):
		if not (polygon_variant is Dictionary):
			continue
		var polygon: Dictionary = polygon_variant
		var positions := PackedVector3Array()
		for point in polygon.get("positions", []):
			positions.append(v3(point))
		if positions.size() >= 3:
			polygons.append({"positions": positions})
	shape.set_collision_data({"polygons": polygons})
	return shape


func collision_shape_resource(id: String) -> VoxelCollisionShape:
	if not collision_shape_defs.has(id):
		return null
	return collision_shape_from_dict(collision_shape_defs[id].get("data", {}))


## Returns a geometry-only copy of a render shape's polygon positions (slots/UVs stripped).
func render_polygons_as_collision_data(render_id: String) -> Dictionary:
	if not shape_defs.has(render_id):
		return {"polygons": []}
	var data: Dictionary = shape_defs[render_id].get("data", {})
	var polygons: Array = []
	var shape: VoxelShape = null
	for i in range(data.get("polygons", []).size()):
		var polygon_variant = data["polygons"][i]
		if not (polygon_variant is Dictionary):
			continue
		var polygon: Dictionary = polygon_variant
		var holes: Array = polygon.get("holes", [])
		if holes.is_empty():
			var positions: Array = []
			for point in polygon.get("positions", []):
				positions.append(point)
			if positions.size() >= 3:
				polygons.append({"positions": positions})
			continue
		# A face with holes cannot be a single convex collision polygon: emit ear-clipped triangles.
		if shape == null:
			shape = shape_from_dict(data)
		var all_positions := PackedVector3Array()
		for point in polygon.get("positions", []):
			all_positions.append(v3(point))
		for hole_variant in holes:
			if hole_variant is Dictionary:
				for point in (hole_variant as Dictionary).get("positions", []):
					all_positions.append(v3(point))
		var triangles: PackedInt32Array = shape.get_face_triangles(i)
		for t in range(0, triangles.size(), 3):
			var tri: Array = []
			for k in 3:
				var idx: int = triangles[t + k]
				if idx >= 0 and idx < all_positions.size():
					var point: Vector3 = all_positions[idx]
					tri.append([point.x, point.y, point.z])
			if tri.size() == 3:
				polygons.append({"positions": tri})
	return {"polygons": polygons}


# ---------------------------------------------------------------------------
# Resource builders (C++ objects)
# ---------------------------------------------------------------------------

## Converts serialized part forms (JSON arrays) into the runtime dictionary format used by
## VoxelModelPart (Vector3 values, PackedVector3Array profiles).
func forms_to_runtime(forms: Array) -> Array:
	var out: Array = []
	for form_variant in forms:
		if not (form_variant is Dictionary):
			continue
		var form: Dictionary = form_variant
		var profile := PackedVector3Array()
		var raw_profile = form.get("profile", [])
		if raw_profile is PackedVector3Array:
			profile = raw_profile
		else:
			for point_variant in raw_profile:
				profile.append(v3(point_variant))
		out.append({
			"op": str(form.get("op", "add")),
			"kind": str(form.get("kind", "box")),
			"position": v3(form.get("position", [0, 0, 0])),
			"rotation": v3(form.get("rotation", [0, 0, 0])),
			"size": v3(form.get("size", [1, 1, 1]), Vector3(1, 1, 1)),
			"sides": int(form.get("sides", 6)),
			"profile": profile,
			"normal": v3(form.get("normal", [0, 1, 0]), Vector3(0, 1, 0)),
			"depth": float(form.get("depth", 0.4)),
		})
	return out


func _to_forms_array(id: String) -> Array:
	var def: Dictionary = part_defs.get(id, {})
	return forms_to_runtime(def.get("forms", []) if def.get("forms", []) is Array else [])


func _to_slots_array(id: String) -> Array:
	var out: Array = []
	var def: Dictionary = part_defs.get(id, {})
	for slot_variant in def.get("slots", []):
		if not (slot_variant is Dictionary):
			continue
		var slot: Dictionary = slot_variant
		out.append({
			"name": str(slot.get("name", "slot")),
			"position": v3(slot.get("position", [0, 0, 0])),
			"rotation": v3(slot.get("rotation", [0, 0, 0])),
		})
	return out


func build_part(id: String) -> VoxelModelPart:
	var def: Dictionary = part_defs.get(id, {})
	var part: VoxelModelPart = VoxelModelPart.new()
	part.set_part_id(str(def.get("id", id)))
	part.set_part_name(str(def.get("name", id)))
	part.set_forms(_to_forms_array(id))
	part.set_slots(_to_slots_array(id))
	part.set_base_color(color_of(def.get("base_color", [0.62, 0.72, 0.84, 1.0])))
	part.set_pixels_per_unit(float(def.get("pixels_per_unit", 64.0)))
	var path := part_texture_path(id)
	if FileAccess.file_exists(path):
		var image := part_image(id, false)
		if image != null:
			part.set_texture(ImageTexture.create_from_image(image))
	return part


func build_model(id: String) -> VoxelModel:
	var def: Dictionary = model_defs.get(id, {})
	var model: VoxelModel = VoxelModel.new()
	model.set_model_id(str(def.get("id", id)))
	model.set_model_name(str(def.get("name", id)))
	var nodes: Array = []
	for node_variant in def.get("nodes", []):
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		nodes.append({
			"name": str(node.get("name", "node")),
			"part_id": str(node.get("part_id", "")),
			"parent": int(node.get("parent", -1)),
			"slot": str(node.get("slot", "")),
			"position": v3(node.get("position", [0, 0, 0])),
			"rotation": v3(node.get("rotation", [0, 0, 0])),
			"scale": v3(node.get("scale", [1, 1, 1]), Vector3(1, 1, 1)),
		})
	model.set_nodes(nodes)
	return model


func build_animation(id: String) -> VoxelAnimation:
	var def: Dictionary = anim_defs.get(id, {})
	var animation: VoxelAnimation = VoxelAnimation.new()
	animation.set_animation_id(str(def.get("id", id)))
	animation.set_animation_name(str(def.get("name", id)))
	animation.set_model_id(str(def.get("model", "")))
	animation.set_duration(float(def.get("duration", 1.0)))
	animation.set_loop(bool(def.get("loop", true)))
	var tracks: Array = []
	for track_variant in def.get("tracks", []):
		if not (track_variant is Dictionary):
			continue
		var track: Dictionary = track_variant
		var keys: Array = []
		for key_variant in track.get("keys", []):
			if not (key_variant is Dictionary):
				continue
			var key: Dictionary = key_variant
			keys.append({
				"time": float(key.get("time", 0.0)),
				"value": v3(key.get("value", [0, 0, 0])),
				"interpolation": str(key.get("interpolation", "linear")),
			})
		tracks.append({
			"target": str(track.get("target", "rotation")),
			"node": str(track.get("node", "")),
			"slot": str(track.get("slot", "")),
			"keys": keys,
		})
	animation.set_tracks(tracks)
	return animation


func build_registry() -> VoxelRegistry:
	var registry: VoxelRegistry = VoxelRegistry.new()
	var material_ids: Array = material_defs.keys()
	material_ids.sort()
	var materials: Array = []
	for id in material_ids:
		var material := material_resource(str(id))
		if material != null:
			materials.append(material)
	registry.set_materials(materials)
	var ids: Array = voxel_defs.keys()
	ids.sort_custom(func(a, b): return int(voxel_defs[a].get("registry_id", 0)) < int(voxel_defs[b].get("registry_id", 0)))
	var definitions: Array = []
	for id in ids:
		var def: Dictionary = voxel_defs[id]
		var render_info: Dictionary = def.get("render", {}) if def.get("render", {}) is Dictionary else {}
		var shape: VoxelShape = shape_resource(str(render_info.get("shape", "")))
		if shape == null:
			shape = VoxelShape.new()
			shape.make_box(1.0)
		var definition: VoxelDefinition = VoxelDefinition.new()
		definition.set_registry_id(int(def.get("registry_id", 0)))
		definition.set_display_name(str(def.get("name", id)))
		definition.set_render_shape(shape)
		var collision_info: Dictionary = def.get("collision", {}) if def.get("collision", {}) is Dictionary else {}
		var collision_id := str(collision_info.get("shape", ""))
		if collision_id != "":
			definition.set_collision_shape(collision_shape_resource(collision_id))
		definition.set_material_id(str(def.get("material", "")))
		var raw_slots: Dictionary = def.get("slots", {}) if def.get("slots", {}) is Dictionary else {}
		definition.set_slots(raw_slots.duplicate(true))
		definition.set_tags(PackedStringArray(def.get("tags", [])))
		var raw_light: Dictionary = def.get("light", {}) if def.get("light", {}) is Dictionary else {}
		definition.set_light(raw_light.duplicate(true))
		definitions.append(definition)
	registry.set_definitions(definitions)
	return registry


func build_snapshot(force: bool = false) -> Dictionary:
	if not force and not _snapshot.is_empty():
		return _snapshot
	var parts: Dictionary = {}
	for id in part_defs:
		parts[id] = build_part(id)
	var models: Dictionary = {}
	for id in model_defs:
		models[id] = build_model(id)
	var animations: Dictionary = {}
	for id in anim_defs:
		animations[id] = build_animation(id)
	var custom: Dictionary = {}
	for type_id in _content_types:
		var built: Dictionary = {}
		var defs: Dictionary = custom_defs[type_id]
		for id in defs:
			built[id] = build_content(type_id, id)
		custom[type_id] = built
	var snapshot := {
		"registry": build_registry(),
		"parts": parts,
		"models": models,
		"animations": animations,
		"custom": custom,
	}
	_snapshot = snapshot
	return snapshot


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------

static func _sketch_has_content(sketch) -> bool:
	if not (sketch is Dictionary):
		return false
	var data: Dictionary = sketch
	return not ((data.get("strokes", []) as Array).is_empty() and (data.get("faces", []) as Array).is_empty())


func validate() -> Array:
	var errors: Array = []
	for id in material_defs:
		for err in _validate_material_def(str(id)):
			errors.append("Matériau %s : %s" % [id, err])
	for id in shape_defs:
		var shape := shape_resource(id)
		if shape != null:
			var shape_errors: Array = shape.validate()
			if shape_errors.size() == 1 and str(shape_errors[0]).contains("aucune face") and _sketch_has_content((shape_defs[id] as Dictionary).get("sketch", {})):
				shape_errors = []
			for err in shape_errors:
				errors.append("Forme %s : %s" % [id, err])
	for id in collision_shape_defs:
		for err in _validate_collision_shape_def(str(id)):
			errors.append("Collision %s : %s" % [id, err])
	var seen_ids: Dictionary = {}
	for id in voxel_defs:
		var def: Dictionary = voxel_defs[id]
		var rid := int(def.get("registry_id", 0))
		if rid <= 0:
			errors.append("Voxel %s : identifiant de registre invalide." % id)
		if seen_ids.has(rid):
			errors.append("Voxel %s : identifiant de registre %d déjà utilisé." % [id, rid])
		seen_ids[rid] = true
		var render_info: Dictionary = def.get("render", {}) if def.get("render", {}) is Dictionary else {}
		var shape_id := str(render_info.get("shape", ""))
		if shape_id == "":
			errors.append("Voxel %s : render.shape est obligatoire." % id)
		elif not shape_defs.has(shape_id):
			errors.append("Voxel %s : forme de rendu %s introuvable." % [id, shape_id])
		var collision_info = def.get("collision", null)
		if collision_info != null:
			if not (collision_info is Dictionary):
				errors.append("Voxel %s : collision doit être un objet {shape}." % id)
			else:
				var collision_id := str((collision_info as Dictionary).get("shape", ""))
				if collision_id == "" or not collision_shape_defs.has(collision_id):
					errors.append("Voxel %s : forme de collision %s introuvable." % [id, collision_id])
		var material_id := str(def.get("material", ""))
		if material_id == "":
			errors.append("Voxel %s : material est obligatoire." % id)
		elif not material_defs.has(material_id):
			errors.append("Voxel %s : matériau %s introuvable." % [id, material_id])
		if shape_id != "" and shape_defs.has(shape_id) and material_id != "" and material_defs.has(material_id):
			for err in _validate_voxel_slots(def):
				errors.append("Voxel %s : %s" % [id, err])
		for err in _validate_voxel_tags(def):
			errors.append("Voxel %s : %s" % [id, err])
		for err in _validate_voxel_light(def):
			errors.append("Voxel %s : %s" % [id, err])
	for id in part_defs:
		for err in build_part(id).validate():
			errors.append("Partie %s : %s" % [id, err])
	for id in model_defs:
		var model := build_model(id)
		for err in model.validate():
			errors.append("Modèle %s : %s" % [id, err])
		for node in model.get_nodes():
			var part_id := str(node.get("part_id", ""))
			if not part_defs.has(part_id):
				errors.append("Modèle %s : partie %s introuvable." % [id, part_id])
			else:
				var parent := int(node.get("parent", -1))
				if parent >= 0:
					var parent_node: Dictionary = model.get_nodes()[parent]
					var parent_part_id := str(parent_node.get("part_id", ""))
					if part_defs.has(parent_part_id) and not _part_has_slot(parent_part_id, str(node.get("slot", ""))):
						errors.append("Modèle %s : slot %s introuvable sur %s." % [id, str(node.get("slot", "")), parent_part_id])
	for id in anim_defs:
		var animation := build_animation(id)
		for err in animation.validate():
			errors.append("Animation %s : %s" % [id, err])
		var model_id := str(animation.get_model_id())
		if model_id != "" and not model_defs.has(model_id):
			errors.append("Animation %s : modèle %s introuvable." % [id, model_id])
	for type_id in _content_types:
		var schema: Dictionary = _content_types[type_id]
		var defs: Dictionary = custom_defs[type_id]
		for id in defs:
			for error in _validate_custom_def(type_id, id, defs[id]):
				errors.append("%s %s : %s" % [str(schema["label"]), id, error])
	return errors


func _is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func _as_int(value, fallback: int = -999999) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if typeof(value) == TYPE_FLOAT:
		var f := float(value)
		if is_finite(f) and absf(f - roundf(f)) < 1.0e-6:
			return int(roundi(f))
	return fallback


func _color_array_valid(value) -> bool:
	if not (value is Array) or value.size() < 3 or value.size() > 4:
		return false
	for item in value:
		if not _is_number(item) or float(item) < 0.0 or float(item) > 1.0:
			return false
	return true


func _validate_material_def(id: String) -> Array:
	var errors: Array = []
	var def = material_defs.get(id, null)
	if not (def is Dictionary):
		return ["définition invalide."]
	if str(def.get("id", "")) != id:
		errors.append("l'identifiant interne ne correspond pas au nom de fichier.")
	var atlas = def.get("atlas", null)
	if not (atlas is Dictionary):
		errors.append("bloc atlas manquant.")
	else:
		var texture_rel := str(atlas.get("texture", ""))
		if not _safe_relative_path(texture_rel) or texture_rel == "":
			errors.append("chemin de texture invalide.")
		else:
			var texture_path := pack_dir.path_join(texture_rel)
			if not FileAccess.file_exists(texture_path):
				errors.append("texture introuvable : %s." % texture_rel)
			else:
				var image := Image.load_from_file(ProjectSettings.globalize_path(texture_path))
				if image == null:
					errors.append("texture illisible : %s." % texture_rel)
				else:
					var columns := _as_int(atlas.get("columns", 0))
					var rows := _as_int(atlas.get("rows", 0))
					if columns <= 0 or rows <= 0:
						errors.append("columns et rows doivent être des entiers strictement positifs.")
					elif image.get_width() % columns != 0 or image.get_height() % rows != 0:
						errors.append("les dimensions de la texture (%dx%d) ne sont pas divisibles par la grille %dx%d." % [image.get_width(), image.get_height(), columns, rows])
	if def.has("tint") and not _color_array_valid(def["tint"]):
		errors.append("tint doit être une couleur [r,g,b] ou [r,g,b,a] entre 0 et 1.")
	if def.has("roughness") and (not _is_number(def["roughness"]) or float(def["roughness"]) < 0.0 or float(def["roughness"]) > 1.0):
		errors.append("roughness doit être entre 0 et 1.")
	if def.has("metallic") and (not _is_number(def["metallic"]) or float(def["metallic"]) < 0.0 or float(def["metallic"]) > 1.0):
		errors.append("metallic doit être entre 0 et 1.")
	if not str(def.get("alpha_mode", "opaque")) in ["opaque", "alpha_scissor", "alpha_blend"]:
		errors.append("alpha_mode invalide (opaque, alpha_scissor ou alpha_blend).")
	if not str(def.get("cull_mode", "back")) in ["back", "disabled"]:
		errors.append("cull_mode invalide (back ou disabled).")
	if def.has("emission"):
		var emission = def["emission"]
		if not (emission is Dictionary):
			errors.append("emission doit être un objet {color, energy}.")
		else:
			if emission.has("color") and not _color_array_valid(emission["color"]):
				errors.append("emission.color doit être une couleur entre 0 et 1.")
			if emission.has("energy") and (not _is_number(emission["energy"]) or float(emission["energy"]) < 0.0):
				errors.append("emission.energy doit être >= 0.")
	return errors


func _validate_collision_shape_def(id: String) -> Array:
	var errors: Array = []
	var def = collision_shape_defs.get(id, null)
	if not (def is Dictionary):
		return ["définition invalide."]
	if str(def.get("id", "")) != id:
		errors.append("l'identifiant interne ne correspond pas au nom de fichier.")
	var data = def.get("data", null)
	if not (data is Dictionary):
		errors.append("bloc data manquant.")
		return errors
	for polygon_variant in data.get("polygons", []):
		if polygon_variant is Dictionary:
			if (polygon_variant as Dictionary).has("slot") or (polygon_variant as Dictionary).has("uvs"):
				errors.append("une forme de collision ne contient ni slot ni UV.")
				break
	var shape := collision_shape_from_dict(data)
	for err in shape.validate():
		if str(err).contains("aucune face") and _sketch_has_content(def.get("sketch", {})):
			continue
		errors.append(str(err))
	return errors


func _validate_voxel_slots(def: Dictionary) -> Array:
	var errors: Array = []
	var render_info: Dictionary = def.get("render", {})
	var shape := shape_resource(str(render_info.get("shape", "")))
	if shape == null:
		return errors
	var material: Dictionary = material_defs.get(str(def.get("material", "")), {})
	var atlas: Dictionary = material.get("atlas", {})
	var columns := maxi(1, _as_int(atlas.get("columns", 1), 1))
	var rows := maxi(1, _as_int(atlas.get("rows", 1), 1))
	var slots_value = def.get("slots", null)
	if not (slots_value is Dictionary):
		errors.append("slots doit être un objet.")
		return errors
	var slots: Dictionary = slots_value
	var shape_slots: PackedStringArray = shape.get_slots()
	for slot_name in shape_slots:
		if not slots.has(str(slot_name)):
			errors.append("le slot %s de la forme n'est pas configuré." % str(slot_name))
	for key in slots:
		if not shape_slots.has(str(key)):
			errors.append("le slot %s n'existe pas dans la forme de rendu." % str(key))
	for slot_name in shape_slots:
		if not slots.has(str(slot_name)):
			continue
		var cfg = slots[str(slot_name)]
		if not (cfg is Dictionary):
			errors.append("slot %s : configuration invalide." % str(slot_name))
			continue
		var tile := _as_int(cfg.get("tile", -1))
		if tile < 0:
			errors.append("slot %s : tile doit être un entier >= 0." % str(slot_name))
			continue
		var span_x := 1
		var span_y := 1
		if cfg.has("tile_span"):
			var span = cfg["tile_span"]
			if not (span is Array) or span.size() != 2:
				errors.append("slot %s : tile_span doit être [largeur, hauteur]." % str(slot_name))
				continue
			span_x = _as_int(span[0])
			span_y = _as_int(span[1])
			if span_x < 1 or span_y < 1:
				errors.append("slot %s : tile_span doit être >= 1." % str(slot_name))
				continue
		var start_col := tile % columns
		var start_row := tile / columns
		if start_row + span_y > rows or start_col + span_x > columns:
			errors.append("slot %s : la tuile %d (%dx%d) dépasse de l'atlas %dx%d." % [str(slot_name), tile, span_x, span_y, columns, rows])
			continue
		if not cfg.has("animation"):
			continue
		var anim = cfg["animation"]
		if not (anim is Dictionary):
			errors.append("slot %s : animation doit être un objet." % str(slot_name))
			continue
		var frame_count := _as_int(anim.get("frame_count", 0))
		if frame_count < 1:
			errors.append("slot %s : animation.frame_count doit être un entier >= 1." % str(slot_name))
			continue
		var has_ms: bool = anim.has("duration_ms")
		var has_sec: bool = anim.has("duration")
		if has_ms == has_sec:
			errors.append("slot %s : animation exige exactement duration_ms ou duration." % str(slot_name))
			continue
		var duration_value = anim["duration_ms"] if has_ms else anim["duration"]
		if not _is_number(duration_value) or float(duration_value) <= 0.0:
			errors.append("slot %s : la durée de l'animation doit être > 0." % str(slot_name))
			continue
		var stride := span_x
		if anim.has("frame_stride"):
			stride = _as_int(anim.get("frame_stride", 0))
			if stride < 1:
				errors.append("slot %s : frame_stride doit être un entier >= 1." % str(slot_name))
				continue
		var rects: Array = []
		var frame_error := false
		for frame in frame_count:
			var frame_tile := tile + frame * stride
			var col := frame_tile % columns
			var row := frame_tile / columns
			if row + span_y > rows or col + span_x > columns:
				errors.append("slot %s : la frame %d (tuile %d) dépasse de l'atlas %dx%d." % [str(slot_name), frame, frame_tile, columns, rows])
				frame_error = true
				break
			var rect := Rect2i(col, row, span_x, span_y)
			for existing in rects:
				if rect.intersects(existing):
					errors.append("slot %s : les frames se chevauchent (tuile %d)." % [str(slot_name), frame_tile])
					frame_error = true
					break
			if frame_error:
				break
			rects.append(rect)
	return errors


func _validate_voxel_tags(def: Dictionary) -> Array:
	var errors: Array = []
	if not def.has("tags"):
		return errors
	var tags = def["tags"]
	if not (tags is Array):
		return ["tags doit être une liste de chaînes."]
	var seen: Dictionary = {}
	for tag_variant in tags:
		if not (tag_variant is String):
			errors.append("tags : chaque tag doit être une chaîne.")
			continue
		var tag := (tag_variant as String).strip_edges()
		if tag == "":
			errors.append("tags : un tag ne peut pas être vide.")
		elif tag != str(tag_variant):
			errors.append("tags : le tag « %s » contient des espaces superflus." % str(tag_variant))
		elif seen.has(tag):
			errors.append("tags : le tag « %s » est dupliqué." % tag)
		seen[tag] = true
	return errors


func _validate_voxel_light(def: Dictionary) -> Array:
	var errors: Array = []
	if not def.has("light"):
		return errors
	var light = def["light"]
	if not (light is Dictionary):
		return ["light doit être un objet."]
	var kind := str(light.get("type", "omni"))
	if not kind in ["omni", "spot"]:
		errors.append("light.type invalide (omni ou spot).")
	if light.has("color") and not _color_array_valid(light["color"]):
		errors.append("light.color doit être une couleur entre 0 et 1.")
	if light.has("energy") and (not _is_number(light["energy"]) or float(light["energy"]) < 0.0):
		errors.append("light.energy doit être >= 0.")
	if light.has("range") and (not _is_number(light["range"]) or float(light["range"]) <= 0.0):
		errors.append("light.range doit être > 0.")
	if light.has("attenuation") and (not _is_number(light["attenuation"]) or float(light["attenuation"]) < 0.0):
		errors.append("light.attenuation doit être >= 0.")
	if light.has("offset"):
		var offset = light["offset"]
		if not (offset is Array) or offset.size() != 3 or not _is_number(offset[0]) or not _is_number(offset[1]) or not _is_number(offset[2]):
			errors.append("light.offset doit être [x, y, z].")
	if light.has("shadow") and typeof(light["shadow"]) != TYPE_BOOL:
		errors.append("light.shadow doit être un booléen.")
	if light.has("priority") and _as_int(light.get("priority", 0)) <= -999999:
		errors.append("light.priority doit être un entier.")
	if light.has("flicker"):
		var flicker = light["flicker"]
		if not (flicker is Dictionary):
			errors.append("light.flicker doit être un objet {amplitude, speed}.")
		else:
			if flicker.has("amplitude") and (not _is_number(flicker["amplitude"]) or float(flicker["amplitude"]) < 0.0):
				errors.append("light.flicker.amplitude doit être >= 0.")
			if flicker.has("speed") and (not _is_number(flicker["speed"]) or float(flicker["speed"]) < 0.0):
				errors.append("light.flicker.speed doit être >= 0.")
	if kind == "spot":
		if light.has("direction"):
			var direction = light["direction"]
			if not (direction is Array) or direction.size() != 3 or not _is_number(direction[0]) or not _is_number(direction[1]) or not _is_number(direction[2]):
				errors.append("light.direction doit être [x, y, z].")
			elif Vector3(float(direction[0]), float(direction[1]), float(direction[2])).length_squared() < 1.0e-8:
				errors.append("light.direction ne peut pas être nul.")
		if light.has("angle") and (not _is_number(light["angle"]) or float(light["angle"]) < 1.0 or float(light["angle"]) > 180.0):
			errors.append("light.angle doit être entre 1 et 180 degrés.")
		if light.has("angle_attenuation") and (not _is_number(light["angle_attenuation"]) or float(light["angle_attenuation"]) < 0.0):
			errors.append("light.angle_attenuation doit être >= 0.")
	return errors


func _part_has_slot(part_id: String, slot_name: String) -> bool:
	var def: Dictionary = part_defs.get(part_id, {})
	for slot in def.get("slots", []):
		if slot is Dictionary and str(slot.get("name", "")) == slot_name:
			return true
	return false


# ---------------------------------------------------------------------------
# Hashing / zipping
# ---------------------------------------------------------------------------

func _collect_files() -> Array:
	var files: Array = []
	_collect_files_recursive(pack_dir, "", files)
	files.sort()
	return files


static func _collect_files_recursive(root: String, relative: String, files: Array) -> void:
	var dir_path := root.path_join(relative) if relative != "" else root
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name in dir.get_files():
		if file_name.ends_with(".import") or file_name.ends_with(".uid") or file_name == ".gdignore":
			continue
		files.append(relative.path_join(file_name) if relative != "" else file_name)
	for sub in dir.get_directories():
		_collect_files_recursive(root, relative.path_join(sub) if relative != "" else sub, files)


## SHA-256 of a data-only pack directory (relative file paths + file bytes, sorted). Pure
## read-only helper usable by handshake code on both client and server without rewriting files.
static func hash_directory(dir_path: String) -> String:
	var files: Array = []
	_collect_files_recursive(dir_path, "", files)
	files.sort()
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	for rel in files:
		var file := FileAccess.open(dir_path.path_join(rel), FileAccess.READ)
		if file == null:
			continue
		context.update(str(rel).to_utf8_buffer())
		var bytes := file.get_buffer(file.get_length())
		if not bytes.is_empty():
			context.update(bytes)
	return context.finish().hex_encode()


func content_hash(save_first: bool = true) -> String:
	if save_first:
		save()
	return hash_directory(pack_dir)


func export_zip(zip_path: String) -> bool:
	save()
	DirAccess.make_dir_recursive_absolute(zip_path.get_base_dir())
	var packer := ZIPPacker.new()
	var err := packer.open(zip_path)
	if err != OK:
		return false
	for rel in _collect_files():
		var file := FileAccess.open(pack_dir.path_join(rel), FileAccess.READ)
		if file == null:
			continue
		packer.start_file(rel)
		packer.write_file(file.get_buffer(file.get_length()))
		packer.close_file()
	packer.close()
	return true
