class_name VayloraTranslations
extends RefCounted
## Vaylora translation layer on top of the generic VoxelTranslations catalog.
## Content definitions store translation keys (`name_key`, `description_key`, ...); locale
## files live in `<pack>/locales/<locale>.json` and are seeded from `res://game/locales/`.
## Keys are auto-added (empty) to every locale file when referenced.

const SEED_DIR := "res://game/locales"
const BUILTIN_TYPES := {
	"material": "material_defs",
	"shape": "shape_defs",
	"collision_shape": "collision_shape_defs",
	"voxel": "voxel_defs",
	"part": "part_defs",
	"model": "model_defs",
	"animation": "anim_defs",
}

static var _default_catalog: VoxelTranslations = null


static func default_catalog() -> VoxelTranslations:
	if _default_catalog == null:
		_default_catalog = VoxelTranslations.new()
		_default_catalog.load_dir("")
		_default_catalog.seed_from_dir(SEED_DIR)
	return _default_catalog


static func auto_key(type_id: String, id: String, part: String = "name") -> String:
	return "content.%s.%s.%s" % [type_id, id, part]


static func looks_like_key(text: String) -> bool:
	var value := text.strip_edges()
	if value == "" or value.contains(" ") or not value.contains("."):
		return false
	for i in value.length():
		var ch := value[i]
		var ok := (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "." or ch == "_"
		if not ok:
			return false
	return true


static func ensure_key(pack: VoxelContentPack, key: String) -> void:
	if pack == null or key.strip_edges() == "":
		return
	if pack.translations == null:
		pack.translations = VoxelTranslations.new()
	pack.translations.ensure_key(key)


static func ensure_keys(pack: VoxelContentPack, keys: Array) -> void:
	if pack == null:
		return
	if pack.translations == null:
		pack.translations = VoxelTranslations.new()
	pack.translations.ensure_keys(keys)


## Prepares the pack translation catalog: enables key mode, seeds translations from
## `res://game/locales`, migrates built-in display names to keys (once) and ensures every
## referenced key exists in all locale files.
static func prepare_pack(pack: VoxelContentPack) -> void:
	if pack == null:
		return
	if pack.translations == null:
		pack.translations = VoxelTranslations.new()
		if pack.pack_dir != "":
			pack.translations.load_dir(pack.pack_dir)
	VoxelTranslations.key_mode = true
	pack.translations.seed_from_dir(SEED_DIR)
	_migrate_builtin_display_keys(pack)
	pack.translations.ensure_keys(pack.collect_translation_keys())


static func _ensure_translated(pack: VoxelContentPack, key: String, fallback_text: String) -> void:
	if key == "":
		return
	if not pack.translations.has_key(key):
		pack.translations.ensure_key(key)
	for locale in pack.translations.locale_ids():
		if pack.translations.get_text(key, str(locale)).strip_edges() == "" and fallback_text != "":
			pack.translations.set_translation(key, str(locale), fallback_text)


static func _migrate_builtin_display_keys(pack: VoxelContentPack) -> void:
	for type_id in BUILTIN_TYPES:
		var defs: Dictionary = pack.get(defs_property(type_id))
		if not (defs is Dictionary):
			continue
		for id_variant in defs:
			var id := str(id_variant)
			var def = defs[id_variant]
			if not (def is Dictionary):
				continue
			_migrate_display_field(pack, type_id, id, def, "name")
	var entities: Dictionary = pack.get_content_defs("entity")
	for id_variant in entities:
		var id := str(id_variant)
		var def = entities[id_variant]
		if not (def is Dictionary):
			continue
		_migrate_display_field(pack, "entity", id, def, "name")
		_migrate_display_field(pack, "entity", id, def, "description")


static func defs_property(type_id: String) -> String:
	return str(BUILTIN_TYPES.get(type_id, ""))


static func _migrate_display_field(pack: VoxelContentPack, type_id: String, id: String, def: Dictionary, field: String) -> void:
	var raw := str(def.get(field, "")).strip_edges()
	if raw == "" or looks_like_key(raw):
		return
	var key := auto_key(type_id, id, field)
	def[field] = key
	_ensure_translated(pack, key, raw)


static func translate(pack: VoxelContentPack, key: String, locale: String = "fr", args: Array = []) -> String:
	var clean := key.strip_edges()
	if clean == "":
		return ""
	if pack != null and pack.translations != null:
		if args.is_empty():
			return pack.translations.resolve(clean, locale)
		return pack.translations.format_key(clean, locale, args)
	var fallback := default_catalog()
	if args.is_empty():
		return fallback.resolve(clean, locale)
	return fallback.format_key(clean, locale, args)


static func display(pack: VoxelContentPack, data: Dictionary, fallback: String = "", locale: String = "fr") -> String:
	var key := str(data.get("name_key", "")).strip_edges()
	if key != "":
		if pack != null and pack.translations != null:
			return pack.translations.resolve(key, locale)
		return default_catalog().resolve(key, locale)
	# Legacy fallback for built-in/custom contents that still use `name` or `names`.
	var names = data.get("names", null)
	if names is Dictionary:
		var localized := str((names as Dictionary).get(locale, "")).strip_edges()
		if localized != "":
			return localized
		var fr := str((names as Dictionary).get("fr", "")).strip_edges()
		if fr != "":
			return fr
	var name_value := str(data.get("name", "")).strip_edges()
	if name_value != "":
		if pack != null and pack.translations != null:
			return pack.translations.resolve(name_value, locale)
		return default_catalog().resolve(name_value, locale)
	return fallback
