extends RefCounted
## Runtime builders for Vaylora custom content. Exposed through VoxelContentPack's `build`
## hooks so `pack.build_content(type, id)` and `build_snapshot()["custom"]` return normalized,
## cross-referenced runtime data (resolved teams, merged creature stats, prefab summaries...).

const D = preload("res://game/content/vaylora_defs.gd")


static func _int(value, fallback: int = 0) -> int:
	return int(round(float(value))) if value is int or value is float else fallback


static func _float(value, fallback: float = 0.0) -> float:
	return float(value) if value is int or value is float else fallback


static func build_ability(id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["element"] = str(data.get("element", "neutral"))
	result["kind"] = str(data.get("kind", "damage"))
	result["target_type"] = str(data.get("target_type", "enemy"))
	result["ap_cost"] = _int(data.get("ap_cost", 1), 1)
	result["range_min"] = _int(data.get("range_min", 0))
	result["range_max"] = _int(data.get("range_max", 0))
	result["line_of_sight"] = bool(data.get("line_of_sight", false))
	result["area_radius"] = _int(data.get("area_radius", 0))
	result["power"] = _int(data.get("power", 0))
	result["scaling_stat"] = str(data.get("scaling_stat", "none"))
	result["gauge_seconds"] = _float(data.get("gauge_seconds", 0.0))
	result["gauge_percent"] = _float(data.get("gauge_percent", 0.0))
	result["status_id"] = str(data.get("status_id", ""))
	result["status_duration"] = _int(data.get("status_duration", 1), 1)
	result["cooldown"] = _int(data.get("cooldown", 0))
	result["push_distance"] = _int(data.get("push_distance", 0))
	return result


static func build_ai_profile(id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["archetype"] = str(data.get("archetype", "aggressive"))
	result["target_policy"] = str(data.get("target_policy", "nearest"))
	result["movement_policy"] = str(data.get("movement_policy", "approach"))
	result["preferred_range_min"] = _int(data.get("preferred_range_min", 1), 1)
	result["preferred_range_max"] = _int(data.get("preferred_range_max", 2), 2)
	result["ap_reserve"] = _int(data.get("ap_reserve", 0))
	result["mp_reserve"] = _int(data.get("mp_reserve", 0))
	result["aggression"] = _float(data.get("aggression", 0.5), 0.5)
	result["caution"] = _float(data.get("caution", 0.5), 0.5)
	result["focus_fire"] = bool(data.get("focus_fire", false))
	result["use_terrain"] = bool(data.get("use_terrain", true))
	result["avoid_end_turn_adjacent"] = bool(data.get("avoid_end_turn_adjacent", false))
	result["readiness_behavior"] = str(data.get("readiness_behavior", "ignore"))
	result["capture_behavior"] = str(data.get("capture_behavior", "ignore"))
	result["flee_hp_percent"] = _int(data.get("flee_hp_percent", 25), 25)
	result["fallback_action"] = str(data.get("fallback_action", "basic_attack"))
	var rules: Array = []
	var raw_rules = data.get("ability_rules", [])
	if raw_rules is Array:
		for rule in raw_rules:
			if rule is Dictionary:
				rules.append({
					"ability": str(rule.get("ability", "")),
					"priority": _int(rule.get("priority", 50), 50),
					"condition": str(rule.get("condition", "always")),
					"threshold": _int(rule.get("threshold", 50), 50),
				})
	result["ability_rules"] = rules
	return result


static func _normalize_feat_node(node: Dictionary, base_ability: String) -> Dictionary:
	var normalized: Dictionary = node.duplicate(true)
	normalized["id"] = str(node.get("id", ""))
	normalized["name"] = str(node.get("name", ""))
	normalized["circle"] = _int(node.get("circle", 0))
	normalized["kind"] = str(node.get("kind", "ability"))
	normalized["description"] = str(node.get("description", ""))
	var requires: Array = []
	if node.get("requires", []) is Array:
		for req in node.get("requires", []):
			requires.append(str(req))
	normalized["requires"] = requires
	var ability_id := str(node.get("ability", "")).strip_edges()
	if ability_id == "" and normalized["kind"] == "ability" and normalized["circle"] == 0:
		ability_id = base_ability
	normalized["ability"] = ability_id
	normalized["stat"] = str(node.get("stat", "hp"))
	normalized["modifier"] = _float(node.get("modifier", 0.0))
	normalized["evolution_species"] = str(node.get("evolution_species", ""))
	var conditions: Array = []
	if node.get("feat_conditions", []) is Array:
		for condition in node.get("feat_conditions", []):
			if condition is Dictionary:
				conditions.append({
					"event": str(condition.get("event", "")),
					"count": _int(condition.get("count", 1), 1),
					"scope": str(condition.get("scope", "cumulative")),
					"target": str(condition.get("target", "any")),
					"optional": bool(condition.get("optional", false)),
				})
	normalized["feat_conditions"] = conditions
	return normalized


static func build_species(id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["base_form"] = str(data.get("base_form", str(data.get("name", id))))
	result["element"] = str(data.get("element", "neutral"))
	result["role"] = str(data.get("role", "striker"))
	result["rarity"] = _int(data.get("rarity", 1), 1)
	result["base_ability"] = str(data.get("base_ability", ""))
	var base_ability := str(result["base_ability"])
	var feat_index: Dictionary = {}
	var feat_nodes: Array = []
	if data.get("feat_nodes", []) is Array:
		for node in data.get("feat_nodes", []):
			if node is Dictionary:
				var normalized := _normalize_feat_node(node, base_ability)
				feat_nodes.append(normalized)
				feat_index[str(normalized["id"])] = normalized
	result["feat_nodes"] = feat_nodes
	result["feat_index"] = feat_index
	var granted_abilities: Array = []
	if base_ability != "":
		granted_abilities.append(base_ability)
	for node in feat_nodes:
		var node_ability := str(node.get("ability", ""))
		if str(node.get("kind", "")) == "ability" and node_ability != "" and not granted_abilities.has(node_ability):
			granted_abilities.append(node_ability)
	result["granted_abilities"] = granted_abilities
	result["base_stats"] = {
		"hp": _int(data.get("hp", 70), 70),
		"ap": _int(data.get("ap", 3), 3),
		"mp": _int(data.get("mp", 4), 4),
		"readiness_seconds": _float(data.get("readiness_seconds", 4.0), 4.0),
		"attack": _int(data.get("attack", 20), 20),
		"defense": _int(data.get("defense", 14), 14),
		"crit_chance": _float(data.get("crit_chance", 0.05), 0.05),
	}
	return result


static func build_creature(pack: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	var species_id := str(data.get("species", ""))
	var ai_id := str(data.get("ai_profile", ""))
	result["species"] = species_id
	result["ai_profile"] = ai_id
	result["role"] = str(data.get("role", "wild"))
	result["scale"] = _float(data.get("scale", 1.0), 1.0)
	result["tint"] = data.get("tint", [1, 1, 1, 1])
	var feat_nodes: Array = []
	if data.get("feat_nodes", []) is Array:
		for node_id in data.get("feat_nodes", []):
			feat_nodes.append(str(node_id))
	result["feat_nodes"] = feat_nodes
	var modifiers := {
		"hp": _int(data.get("mod_hp", 0)),
		"attack": _int(data.get("mod_attack", 0)),
		"defense": _int(data.get("mod_defense", 0)),
		"ap": _int(data.get("mod_ap", 0)),
		"mp": _int(data.get("mod_mp", 0)),
		"readiness_seconds": _float(data.get("mod_readiness_seconds", 0.0)),
	}
	result["modifiers"] = modifiers
	var species := pack.get_content_def(D.TYPE_SPECIES, species_id) if species_id != "" else {}
	var ai := pack.get_content_def(D.TYPE_AI, ai_id) if ai_id != "" else {}
	result["resolved"] = not species.is_empty()
	result["species_name"] = str(species.get("name", species_id))
	result["ai_name"] = str(ai.get("name", ai_id))
	if not species.is_empty():
		var abilities: Array = []
		var base_ability := str(species.get("base_ability", ""))
		if base_ability != "":
			abilities.append(base_ability)
		var unlocked: Array = []
		var feat_deltas := {"hp": 0.0, "ap": 0.0, "mp": 0.0, "attack": 0.0, "defense": 0.0, "readiness_seconds": 0.0}
		var species_nodes = species.get("feat_nodes", [])
		if species_nodes is Array:
			for node in species_nodes:
				if not (node is Dictionary):
					continue
				var node_id := str(node.get("id", ""))
				if not feat_nodes.has(node_id) and int(node.get("circle", 0)) != 0:
					continue
				var entry := {
					"id": node_id,
					"name": str(node.get("name", node_id)),
					"kind": str(node.get("kind", "")),
					"circle": int(node.get("circle", 0)),
				}
				if str(node.get("kind", "")) == "ability":
					var node_ability := str(node.get("ability", ""))
					if node_ability == "" and int(node.get("circle", 0)) == 0:
						node_ability = base_ability
					if node_ability != "" and not abilities.has(node_ability):
						abilities.append(node_ability)
					entry["ability"] = node_ability
				elif str(node.get("kind", "")) == "stat":
					var stat_id := str(node.get("stat", ""))
					var stat_modifier := _float(node.get("modifier", 0.0))
					entry["stat"] = stat_id
					entry["modifier"] = stat_modifier
					if feat_deltas.has(stat_id):
						feat_deltas[stat_id] += stat_modifier
				elif str(node.get("kind", "")) == "evolution":
					entry["evolution_species"] = str(node.get("evolution_species", ""))
				unlocked.append(entry)
		var stats := {
			"hp": maxi(1, _int(species.get("hp", 1)) + modifiers["hp"] + int(round(feat_deltas["hp"]))),
			"ap": maxi(1, _int(species.get("ap", 1)) + modifiers["ap"] + int(round(feat_deltas["ap"]))),
			"mp": maxi(0, _int(species.get("mp", 0)) + modifiers["mp"] + int(round(feat_deltas["mp"]))),
			"readiness_seconds": maxf(0.1, _float(species.get("readiness_seconds", 1.0)) + modifiers["readiness_seconds"] + feat_deltas["readiness_seconds"]),
			"attack": maxi(0, _int(species.get("attack", 0)) + modifiers["attack"] + int(round(feat_deltas["attack"]))),
			"defense": maxi(0, _int(species.get("defense", 0)) + modifiers["defense"] + int(round(feat_deltas["defense"]))),
			"crit_chance": _float(species.get("crit_chance", 0.0)),
		}
		result["effective_stats"] = stats
		result["abilities"] = abilities
		result["unlocked_feats"] = unlocked
		result["element"] = str(species.get("element", "neutral"))
		result["visual_entity"] = str(species.get("visual_entity", ""))
		result["model"] = str(species.get("model", ""))
		result["capture_conditions"] = species.get("capture_conditions", [])
	else:
		result["effective_stats"] = {}
		result["abilities"] = []
		result["unlocked_feats"] = []
	return result


static func build_encounter(id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["kind"] = str(data.get("kind", "wild"))
	result["trainer_name"] = str(data.get("trainer_name", ""))
	result["trainer_title"] = str(data.get("trainer_title", ""))
	result["arena"] = str(data.get("arena", ""))
	result["town"] = str(data.get("town", ""))
	result["badge_id"] = str(data.get("badge_id", ""))
	result["intro_text"] = str(data.get("intro_text", ""))
	var default_flee: bool = str(result["kind"]) == "wild"
	result["can_flee"] = bool(data.get("can_flee", default_flee))
	result["teams"] = D.normalize_teams(data.get("teams", []))
	var team_sizes: Array = []
	for team in result["teams"]:
		team_sizes.append((team.get("creatures", []) as Array).size())
	result["team_sizes"] = team_sizes
	var resolved: Array = []
	for badges in D.TEAM_COUNT:
		resolved.append(D.team_for_badges(result, badges))
	result["teams_for_badges"] = resolved
	return result


static func _prefab_summary(prefab_id: String) -> Dictionary:
	var summary := {"prefab_ok": false, "prefab_path": "", "prefab_blocks": 0, "prefab_bounds": {}, "prefab_markers": []}
	if prefab_id == "":
		return summary
	summary["prefab_path"] = D.prefab_path(prefab_id)
	var data := D.load_prefab(prefab_id)
	if data.is_empty():
		return summary
	summary["prefab_ok"] = true
	var blocks = data.get("blocks", [])
	if blocks is Array:
		summary["prefab_blocks"] = blocks.size()
		var minimum := Vector3(INF, INF, INF)
		var maximum := Vector3(-INF, -INF, -INF)
		var has_block := false
		for block in blocks:
			if not (block is Dictionary):
				continue
			var pos = block.get("pos", [])
			if not (pos is Array) or pos.size() < 3:
				continue
			var point := Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
			minimum = Vector3(minf(minimum.x, point.x), minf(minimum.y, point.y), minf(minimum.z, point.z))
			maximum = Vector3(maxf(maximum.x, point.x), maxf(maximum.y, point.y), maxf(maximum.z, point.z))
			has_block = true
		if has_block:
			summary["prefab_bounds"] = {
				"min": [minimum.x, minimum.y, minimum.z],
				"max": [maximum.x, maximum.y, maximum.z],
			}
	var markers: Array = []
	var raw_markers = data.get("markers", [])
	if raw_markers is Array:
		for marker in raw_markers:
			if marker is Dictionary:
				markers.append(marker.duplicate(true))
	summary["prefab_markers"] = markers
	return summary


static func build_arena(id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["town"] = str(data.get("town", ""))
	result["biome"] = str(data.get("biome", ""))
	result["champion"] = str(data.get("champion", ""))
	result["interior_prefab"] = str(data.get("interior_prefab", ""))
	result["interior_marker"] = str(data.get("interior_marker", "entry"))
	result["exterior_prefab"] = str(data.get("exterior_prefab", ""))
	result["badge_id"] = str(data.get("badge_id", ""))
	result["badge_name"] = str(data.get("badge_name", ""))
	result["music"] = str(data.get("music", ""))
	result["order_index"] = _int(data.get("order_index", 0))
	result.merge(_prefab_summary(result["interior_prefab"]), true)
	return result


static func build_town(pack: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["biome"] = str(data.get("biome", ""))
	result["arena"] = str(data.get("arena", ""))
	result["prefab"] = str(data.get("prefab", ""))
	result["spawn_marker"] = str(data.get("spawn_marker", "spawn"))
	result["heal"] = bool(data.get("heal", true))
	result["reserve"] = bool(data.get("reserve", true))
	result["music"] = str(data.get("music", ""))
	result["order_index"] = _int(data.get("order_index", 0))
	var connections: Array = []
	if data.get("connections", []) is Array:
		for connection in data.get("connections", []):
			connections.append(str(connection))
	result["connections"] = connections
	var biome := pack.get_content_def(D.TYPE_BIOME, result["biome"]) if result["biome"] != "" else {}
	var arena := pack.get_content_def(D.TYPE_ARENA, result["arena"]) if result["arena"] != "" else {}
	result["biome_name"] = str(biome.get("name", result["biome"]))
	result["arena_name"] = str(arena.get("name", result["arena"]))
	var summary := _prefab_summary(result["prefab"])
	result["prefab_ok"] = summary["prefab_ok"]
	result["prefab_blocks"] = summary["prefab_blocks"]
	result["prefab_markers"] = summary["prefab_markers"]
	return result


static func build_biome(id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["weather"] = str(data.get("weather", "clear"))
	result["surface_voxel"] = str(data.get("surface_voxel", ""))
	result["tree_density"] = _int(data.get("tree_density", 0))
	var sub_biomes: Array = []
	var total_sub_weight := 0.0
	var wild_count := 0
	if data.get("sub_biomes", []) is Array:
		for raw_sub in data.get("sub_biomes", []):
			if not (raw_sub is Dictionary):
				continue
			var sub: Dictionary = raw_sub.duplicate(true)
			sub["id"] = str(raw_sub.get("id", ""))
			sub["name"] = str(raw_sub.get("name", sub["id"]))
			sub["weight"] = _float(raw_sub.get("weight", 1.0), 1.0)
			sub["min_badges"] = _int(raw_sub.get("min_badges", 0))
			sub["max_badges"] = _int(raw_sub.get("max_badges", D.MAX_BADGES), D.MAX_BADGES)
			sub["encounter_rate"] = _float(raw_sub.get("encounter_rate", 0.0))
			var entries: Array = []
			var wild_weight := 0.0
			if raw_sub.get("wild_encounters", []) is Array:
				for raw_entry in raw_sub.get("wild_encounters", []):
					if not (raw_entry is Dictionary):
						continue
					var entry: Dictionary = raw_entry.duplicate(true)
					entry["encounter"] = str(raw_entry.get("encounter", ""))
					entry["weight"] = _float(raw_entry.get("weight", 1.0), 1.0)
					entry["min_badges"] = _int(raw_entry.get("min_badges", 0))
					entry["max_badges"] = _int(raw_entry.get("max_badges", D.MAX_BADGES), D.MAX_BADGES)
					entry["time"] = str(raw_entry.get("time", "any"))
					entry["weather"] = str(raw_entry.get("weather", "any"))
					wild_weight += entry["weight"]
					entries.append(entry)
					wild_count += 1
			sub["wild_encounters"] = entries
			sub["total_wild_weight"] = wild_weight
			total_sub_weight += sub["weight"]
			sub_biomes.append(sub)
	result["sub_biomes"] = sub_biomes
	result["sub_biome_count"] = sub_biomes.size()
	result["wild_encounter_count"] = wild_count
	result["total_sub_weight"] = total_sub_weight
	return result


static func build_region(pack: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["start_town"] = str(data.get("start_town", ""))
	result["seed"] = _int(data.get("seed", 0))
	result["order_index"] = _int(data.get("order_index", 0))
	for list_field in ["towns", "biomes", "arenas", "neighbors"]:
		var values: Array = []
		if data.get(list_field, []) is Array:
			for value in data.get(list_field, []):
				values.append(str(value))
		result[list_field] = values
	var start_town := pack.get_content_def(D.TYPE_TOWN, result["start_town"]) if result["start_town"] != "" else {}
	result["start_town_name"] = str(start_town.get("name", result["start_town"]))
	return result
