class_name VayloraContent
extends RefCounted
## Vaylora content pack installer: registers the game content types on a generic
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
		D.TYPE_VISUAL_EFFECT: {
			"id": D.TYPE_VISUAL_EFFECT,
			"folder": D.TYPE_SPECS[D.TYPE_VISUAL_EFFECT]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_VISUAL_EFFECT]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_VISUAL_EFFECT]["plural"],
			"description": "Effet visuel réutilisable : modèle/animation optionnels, teinte, échelle, durée et boucle. Référencé par les emplacements visuels des attaques et passifs.",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_visual_effect(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_visual_effect(id, data),
		},
		D.TYPE_PASSIVE: {
			"id": D.TYPE_PASSIVE,
			"folder": D.TYPE_SPECS[D.TYPE_PASSIVE]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_PASSIVE]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_PASSIVE]["plural"],
			"description": "Passif de créature : déclencheur, cooldown et liste d'effets (bonus/malus, bouclier, jauge, soin...).",
			"validate": func(data: Dictionary, p: VoxelContentPack, id: String) -> Array:
				return Validators.validate_passive(data, p, id),
			"build": func(_p: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
				return Builders.build_passive(id, data),
		},
		D.TYPE_ABILITY: {
			"id": D.TYPE_ABILITY,
			"folder": D.TYPE_SPECS[D.TYPE_ABILITY]["folder"],
			"label": D.TYPE_SPECS[D.TYPE_ABILITY]["label"],
			"plural": D.TYPE_SPECS[D.TYPE_ABILITY]["plural"],
			"description": "Attaque ou capacité active : forme de portée (ligne, diagonale, cercle...), LoS, zone d'effet et liste d'effets configurables.",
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

## Returns the Y heights of each discrete plateau level: [base, base+step, ...].
static func biome_level_heights(biome: Dictionary) -> Array:
	var step := maxi(1, int(biome.get("height_step", 5)))
	var base := int(biome.get("base_height", 8))
	var levels := maxi(1, int(biome.get("height_levels", 4)))
	var result: Array = []
	for level in levels:
		result.append(base + level * step)
	return result


## Samples the biome Perlin layers at world (x, z) and returns the discrete plateau level
## index (0 .. height_levels-1). Deterministic for a given biome, coordinates and world seed.
static func sample_biome_level(biome: Dictionary, x: float, z: float, world_seed: int = 0) -> int:
	var raw_layers = biome.get("perlin_layers", [])
	if not (raw_layers is Array) or raw_layers.is_empty():
		return 0
	var weighted := 0.0
	var weight_total := 0.0
	for layer_variant in raw_layers:
		if not (layer_variant is Dictionary):
			continue
		var layer: Dictionary = layer_variant
		var weight := float(layer.get("weight", 1.0))
		if is_zero_approx(weight):
			continue
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_PERLIN
		noise.seed = int(layer.get("seed_offset", 0)) + world_seed
		noise.frequency = clampf(float(layer.get("frequency", 0.02)), 0.0001, 1.0)
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = clampi(int(layer.get("octaves", 2)), 1, 8)
		noise.fractal_gain = clampf(float(layer.get("persistence", 0.5)), 0.0, 1.0)
		noise.fractal_lacunarity = clampf(float(layer.get("lacunarity", 2.0)), 1.0, 4.0)
		var value := noise.get_noise_2d(x, z) + float(layer.get("offset", 0.0))
		weighted += clampf(value, -1.0, 1.0) * weight
		weight_total += absf(weight)
	if weight_total <= 0.0:
		return 0
	var normalized := clampf(weighted / weight_total, -1.0, 1.0)
	var t := clampf((normalized + 1.0) * 0.5, 0.0, 0.999999)
	var levels := maxi(1, int(biome.get("height_levels", 4)))
	return clampi(int(floor(t * float(levels))), 0, levels - 1)


## Samples the biome terrain height in voxels: base_height + level * height_step
## (the starter biomes use 5-voxel-tall levels).
static func sample_biome_height(biome: Dictionary, x: float, z: float, world_seed: int = 0) -> int:
	var step := maxi(1, int(biome.get("height_step", 5)))
	var base := int(biome.get("base_height", 8))
	return base + sample_biome_level(biome, x, z, world_seed) * step


## Samples a width x depth grid of plateau level indices (rows along Z, columns along X).
static func sample_biome_level_grid(biome: Dictionary, width: int, depth: int, cell_size: float = 4.0, origin_x: float = 0.0, origin_z: float = 0.0, world_seed: int = 0) -> Array:
	var rows: Array = []
	for row in maxi(1, depth):
		var line: Array = []
		for column in maxi(1, width):
			line.append(sample_biome_level(biome, origin_x + float(column) * cell_size, origin_z + float(row) * cell_size, world_seed))
		rows.append(line)
	return rows


## Picks a transition block between two adjacent plateau levels: slopes for gentle
## one-level ramps (alternating by salt) and stairs otherwise. Returns
## {kind, voxel, rise} where rise is the height difference in voxels.
static func choose_level_transition(biome: Dictionary, from_level: int, to_level: int, salt: int = 0) -> Dictionary:
	var step := maxi(1, int(biome.get("height_step", 5)))
	var delta := to_level - from_level
	if delta == 0:
		return {"kind": "flat", "voxel": "", "rise": 0}
	var stairs: Array = biome.get("stairs_voxels", []) if biome.get("stairs_voxels", []) is Array else []
	var slopes: Array = biome.get("slope_voxels", []) if biome.get("slope_voxels", []) is Array else []
	var use_slope := absi(delta) == 1 and posmod(salt, 2) == 0 and not slopes.is_empty()
	var kind := "slope" if use_slope else "stairs"
	var pool: Array = slopes if use_slope else stairs
	if pool.is_empty():
		pool = stairs if use_slope else slopes
	var voxel := str(pool[posmod(salt, pool.size())]) if not pool.is_empty() else ""
	return {"kind": kind, "voxel": voxel, "rise": absi(delta) * step}


## Returns the available wild-bush prefab entries for a sub-biome at a badge count.
static func bush_prefabs_for(sub_biome: Dictionary, badges: int) -> Array:
	var result: Array = []
	var prefabs = sub_biome.get("prefabs", [])
	if not (prefabs is Array):
		return result
	for entry_variant in prefabs:
		if not (entry_variant is Dictionary):
			continue
		var entry: Dictionary = entry_variant
		if not bool(entry.get("has_wild_bushes", false)):
			continue
		var encounters: Array = []
		var entries = entry.get("bush_wild_encounters", [])
		if entries is Array:
			for bush_variant in entries:
				if not (bush_variant is Dictionary):
					continue
				var bush: Dictionary = bush_variant
				if badges < int(bush.get("min_badges", 0)) or badges > int(bush.get("max_badges", D.MAX_BADGES)):
					continue
				encounters.append(bush.duplicate(true))
		if not encounters.is_empty():
			var copy: Dictionary = entry.duplicate(true)
			copy["bush_wild_encounters"] = encounters
			result.append(copy)
	return result

## Form-node locking rule: unlocking a form node with tier T locks every other form node
## whose tier is <= T. Returns the locked node ids for the given unlocked node ids.
static func locked_form_node_ids(nodes: Array, unlocked_node_ids: Array) -> Array:
	var max_tier := 0
	var unlocked_forms: Array = []
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var node_id := str(node.get("id", ""))
		if not unlocked_node_ids.has(node_id):
			continue
		if D.normalize_feat_kind(str(node.get("kind", ""))) == "form":
			max_tier = maxi(max_tier, int(node.get("tier", 1)))
			unlocked_forms.append(node_id)
	if max_tier <= 0:
		return []
	var locked: Array = []
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var node_id := str(node.get("id", ""))
		if unlocked_forms.has(node_id):
			continue
		if D.normalize_feat_kind(str(node.get("kind", ""))) == "form" and int(node.get("tier", 1)) <= max_tier:
			locked.append(node_id)
	return locked

