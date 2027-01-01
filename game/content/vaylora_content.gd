class_name VayloraContent
extends RefCounted
## Vaylora content pack installer: registers the nine game content types on a generic
## VoxelContentPack, seeds starter data/prefabs for a fresh pack and exposes runtime helpers.
## The framework addon never imports this file; Vaylora is strictly a consumer layer.

const D = preload("res://game/content/vaylora_defs.gd")
const Validators = preload("res://game/content/vaylora_validators.gd")
const Builders = preload("res://game/content/vaylora_builders.gd")
const Seed = preload("res://game/content/vaylora_seed.gd")

const SEED_PREFAB_DIR := "res://game/seed_prefabs"


static func install(pack: VoxelContentPack, seed_demo: bool = true) -> bool:
	if pack == null:
		return false
	ensure_types(pack)
	ensure_seed_prefabs()
	if seed_demo and is_content_empty(pack):
		Seed.seed_demo(pack)
	return true


## Registers every Vaylora custom content type that is not registered yet. Safe to call
## repeatedly and from creator pages' prepare_pack().
static func ensure_types(pack: VoxelContentPack) -> void:
	if pack == null:
		return
	VoxelVisualKit.install(pack)
	var schemas := content_schemas()
	for type_id in D.ALL_TYPES:
		if not pack.has_content_type(type_id):
			pack.register_content_type(schemas[type_id])


static func is_content_empty(pack: VoxelContentPack) -> bool:
	if pack == null:
		return true
	for type_id in D.ALL_TYPES:
		if not pack.get_content_defs(type_id).is_empty():
			return false
	return true


static func content_schemas() -> Dictionary:
	return {
		D.TYPE_ABILITY: {
			"id": D.TYPE_ABILITY,
			"folder": D.TYPE_SPECS[D.TYPE_ABILITY]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_ABILITY]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_ABILITY]["plural"],
			"description": "Capacité tactique : coût AP, portée, dégâts/soin/statut/jauge de readiness.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_ability(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_ability(id, data),
		},
		D.TYPE_SPECIES: {
			"id": D.TYPE_SPECIES,
			"folder": D.TYPE_SPECS[D.TYPE_SPECIES]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_SPECIES]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_SPECIES]["plural"],
			"description": "Espèce de créature : statistiques de base, conditions de capture et Feat Board.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_species(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_species(id, data),
		},
		D.TYPE_AI: {
			"id": D.TYPE_AI,
			"folder": D.TYPE_SPECS[D.TYPE_AI]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_AI]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_AI]["plural"],
			"description": "Profil d'IA tactique partagé par les créatures uniques.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_ai_profile(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_ai_profile(id, data),
		},
		D.TYPE_CREATURE: {
			"id": D.TYPE_CREATURE,
			"folder": D.TYPE_SPECS[D.TYPE_CREATURE]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_CREATURE]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_CREATURE]["plural"],
			"description": "Créature unique : espèce, IA, nœuds de Feat Board débloqués et ajustements.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_creature(data, p, id),
			"build": func(p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_creature(p, id, data),
		},
		D.TYPE_ENCOUNTER: {
			"id": D.TYPE_ENCOUNTER,
			"folder": D.TYPE_SPECS[D.TYPE_ENCOUNTER]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_ENCOUNTER]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_ENCOUNTER]["plural"],
			"description": "Combat sauvage, dresseur, champion ou Ligue avec ses 9 équipes.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_encounter(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_encounter(id, data),
		},
		D.TYPE_ARENA: {
			"id": D.TYPE_ARENA,
			"folder": D.TYPE_SPECS[D.TYPE_ARENA]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_ARENA]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_ARENA]["plural"],
			"description": "Arène : badge, champion, ville et prefab intérieur du bâtiment.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_arena(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_arena(id, data),
		},
		D.TYPE_TOWN: {
			"id": D.TYPE_TOWN,
			"folder": D.TYPE_SPECS[D.TYPE_TOWN]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_TOWN]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_TOWN]["plural"],
			"description": "Ville : soin, réserve, arène, biome, prefab et connexions.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_town(data, p, id),
			"build": func(p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_town(p, id, data),
		},
		D.TYPE_BIOME: {
			"id": D.TYPE_BIOME,
			"folder": D.TYPE_SPECS[D.TYPE_BIOME]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_BIOME]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_BIOME]["plural"],
			"description": "Biome avec sous-biomes et tables de combats sauvages par sous-biome.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_biome(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_biome(id, data),
		},
		D.TYPE_REGION: {
			"id": D.TYPE_REGION,
			"folder": D.TYPE_SPECS[D.TYPE_REGION]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_REGION]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_REGION]["plural"],
			"description": "Région finie : ville de départ, villes, biomes, arènes et régions voisines.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_region(data, p, id),
			"build": func(p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_region(p, id, data),
		},
	}


static func ensure_seed_prefabs() -> int:
	var access := DirAccess.open(SEED_PREFAB_DIR)
	if access == null:
		return 0
	if not DirAccess.dir_exists_absolute(D.prefab_dir):
		DirAccess.make_dir_recursive_absolute(D.prefab_dir)
	var copied := 0
	for file_name in access.get_files():
		if not file_name.ends_with(".json"):
			continue
		var target := D.prefab_dir.path_join(file_name)
		if FileAccess.file_exists(target):
			continue
		var source := SEED_PREFAB_DIR.path_join(file_name)
		var content := FileAccess.get_file_as_string(source)
		if content == "":
			continue
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file != null:
			file.store_string(content)
			file.close()
			copied += 1
	return copied


static func def_name(pack: VoxelContentPack, type_id: String, id: String) -> String:
	if id == "":
		return ""
	var def := pack.get_content_def(type_id, id) if pack != null else {}
	if def.is_empty():
		return id
	return str(def.get("name", id))


## Wild encounter entries available for a biome at a given badge count, time and weather.
## Each returned entry is a copy with `sub_biome` and the encounter id / weight / filters.
static func wild_entries_for(biome: Dictionary, badges: int, time: String = "any", weather: String = "any") -> Array:
	var result: Array = []
	var sub_biomes = biome.get("sub_biomes", [])
	if not (sub_biomes is Array):
		return result
	for sub in sub_biomes:
		if not (sub is Dictionary):
			continue
		if badges < int(sub.get("min_badges", 0)) or badges > int(sub.get("max_badges", D.MAX_BADGES)):
			continue
		var entries = sub.get("wild_encounters", [])
		if not (entries is Array):
			continue
		for entry in entries:
			if not (entry is Dictionary):
				continue
			if badges < int(entry.get("min_badges", 0)) or badges > int(entry.get("max_badges", D.MAX_BADGES)):
				continue
			var entry_time := str(entry.get("time", "any"))
			if entry_time != "any" and time != "any" and entry_time != time:
				continue
			var entry_weather := str(entry.get("weather", "any"))
			if entry_weather != "any" and weather != "any" and entry_weather != weather:
				continue
			var copy: Dictionary = entry.duplicate(true)
			copy["sub_biome"] = str(sub.get("id", ""))
			result.append(copy)
	return result
