class_name VoxelTranslations
extends RefCounted
## Generic data-only translation catalog stored in `<pack>/locales/<locale>.json`.
## Content definitions reference translation keys; locale files hold the formatted strings.
## Template parameters use std::format-style positional placeholders: `{0}`, `{1}`, `{{`/`}}`.
## When `key_mode` is enabled by the game layer, `VoxelContentPack.save()` ensures referenced
## display keys exist in every locale file (missing values are added as empty strings).

const LOCALES_DIR := "locales"
const DEFAULT_LOCALES := ["fr", "en"]

## Enabled by games that store translation keys in content display fields.
static var key_mode := false

var dir_path := ""
var _catalogs: Dictionary = {}
var _dirty: bool = false
var _has_locale_files: bool = false


func load_dir(p_dir: String) -> void:
	dir_path = p_dir
	_catalogs.clear()
	_dirty = false
	_has_locale_files = false
	for locale in DEFAULT_LOCALES:
		_catalogs[locale] = {}
	var locales_root := dir_path.path_join(LOCALES_DIR) if dir_path != "" else ""
	if locales_root == "":
		return
	var dir := DirAccess.open(locales_root)
	if dir == null:
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var locale := file_name.get_basename()
		if locale.strip_edges() == "":
			continue
		if not _catalogs.has(locale):
			_catalogs[locale] = {}
		_has_locale_files = true
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(locales_root.path_join(file_name)))
		if parsed is Dictionary:
			for key_variant in (parsed as Dictionary):
				var key := str(key_variant)
				var value = (parsed as Dictionary)[key_variant]
				if key.strip_edges() != "" and value is String:
					(_catalogs[locale] as Dictionary)[key] = value


func locale_ids() -> Array:
	var ids: Array = []
	for locale in _catalogs.keys():
		ids.append(str(locale))
	ids.sort()
	return ids


func has_locale(locale: String) -> bool:
	return _catalogs.has(locale)


func ensure_locale(locale: String) -> void:
	if not _catalogs.has(locale):
		_catalogs[locale] = {}
		_dirty = true


func has_key(key: String) -> bool:
	for locale in _catalogs:
		if (_catalogs[locale] as Dictionary).has(key):
			return true
	return false


func missing_locales_for(key: String) -> Array:
	var missing: Array = []
	if key.strip_edges() == "":
		return missing
	for locale in _catalogs.keys():
		if not (_catalogs[locale] as Dictionary).has(key):
			missing.append(str(locale))
	return missing


## Adds `key` to every locale catalog with an empty value when missing. Returns true when a
## catalog changed (files are written immediately unless auto_save is disabled).
func ensure_key(key: String) -> bool:
	return ensure_keys([key]) > 0


func ensure_keys(keys: Array) -> int:
	var added := 0
	for key_variant in keys:
		var key := str(key_variant).strip_edges()
		if key == "":
			continue
		for locale in _catalogs.keys():
			var catalog: Dictionary = _catalogs[locale]
			if not catalog.has(key):
				catalog[key] = ""
				added += 1
	if added > 0:
		_dirty = true
		save()
	return added


func set_translation(key: String, locale: String, text: String) -> bool:
	var clean_key := key.strip_edges()
	if clean_key == "" or locale.strip_edges() == "":
		return false
	ensure_locale(locale)
	(_catalogs[locale] as Dictionary)[clean_key] = text
	_dirty = true
	save()
	return true


func get_text(key: String, locale: String = "fr") -> String:
	if _catalogs.has(locale):
		return str((_catalogs[locale] as Dictionary).get(key, ""))
	return ""


## Returns the translated text, falling back to the key itself when untranslated/empty.
func resolve(key: String, locale: String = "fr") -> String:
	var text := get_text(key, locale).strip_edges()
	return text if text != "" else key


## Formats a translation entry with std::format-style positional arguments `{0}`, `{1}`.
## Falls back to the key itself when the entry is missing/empty.
func format_key(key: String, locale: String = "fr", args: Array = []) -> String:
	var text := get_text(key, locale)
	if text.strip_edges() == "":
		return key
	return format_template(text, args)


## Replaces `{0}`, `{1}`, ... placeholders and unescapes `{{` / `}}` (std::format style).
static func format_template(template: String, args: Array = []) -> String:
	var out := ""
	var index := 0
	var length := template.length()
	while index < length:
		var ch := template[index]
		if ch == "{":
			if index + 1 < length and template[index + 1] == "{":
				out += "{"
				index += 2
				continue
			var close := template.find("}", index + 1)
			if close > index + 1:
				var token := template.substr(index + 1, close - index - 1)
				var digits := token
				var colon := token.find(":")
				if colon >= 0:
					digits = token.substr(0, colon)
				if digits.is_valid_int():
					var arg_index := digits.to_int()
					if arg_index >= 0 and arg_index < args.size():
						out += str(args[arg_index])
					else:
						out += template.substr(index, close - index + 1)
					index = close + 1
					continue
			out += ch
			index += 1
		elif ch == "}" and index + 1 < length and template[index + 1] == "}":
			out += "}"
			index += 2
		else:
			out += ch
			index += 1
	return out


func keys() -> Array:
	var result: Array = []
	for locale in _catalogs:
		for key_variant in (_catalogs[locale] as Dictionary).keys():
			var key := str(key_variant)
			if not result.has(key):
				result.append(key)
	result.sort()
	return result


func save() -> void:
	if dir_path == "":
		return
	var has_entries := false
	for locale in _catalogs:
		if not (_catalogs[locale] as Dictionary).is_empty():
			has_entries = true
			break
	if not has_entries and not _has_locale_files and not _dirty:
		return
	var locales_root := dir_path.path_join(LOCALES_DIR)
	DirAccess.make_dir_recursive_absolute(locales_root)
	for locale in _catalogs.keys():
		var catalog: Dictionary = _catalogs[locale]
		var sorted: Dictionary = {}
		var sorted_keys: Array = catalog.keys()
		sorted_keys.sort()
		for key in sorted_keys:
			sorted[str(key)] = str(catalog[key])
		var file := FileAccess.open(locales_root.path_join("%s.json" % str(locale)), FileAccess.WRITE)
		if file == null:
			push_error("Cannot write translations for locale %s" % str(locale))
			continue
		file.store_string(JSON.stringify(sorted, "  ", true) + "\n")
		file.close()
	_dirty = false
	_has_locale_files = true


## Merges locale JSON files from `seed_dir` (e.g. `res://locales`). Missing locales are
## created, missing or empty translations are filled from the seed, and files are saved.
func seed_from_dir(seed_dir: String) -> int:
	var merged := 0
	var dir := DirAccess.open(seed_dir)
	if dir == null:
		return 0
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var locale := file_name.get_basename()
		if locale.strip_edges() == "":
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(seed_dir.path_join(file_name)))
		if not (parsed is Dictionary):
			continue
		ensure_locale(locale)
		for key_variant in (parsed as Dictionary):
			var key := str(key_variant)
			var value = (parsed as Dictionary)[key_variant]
			if key.strip_edges() == "" or not (value is String):
				continue
			var catalog: Dictionary = _catalogs[locale]
			if not catalog.has(key) or str(catalog[key]).strip_edges() == "":
				catalog[key] = value
				merged += 1
				_dirty = true
	if _dirty:
		save()
	return merged
