extends RefCounted
## Runtime builders for Vaylora custom content. Exposed through VoxelContentPack's `build`
## hooks so `pack.build_content(type, id)` and `build_snapshot()["custom"]` return normalized,
## cross-referenced runtime data (resolved teams, merged creature stats, prefab summaries...).

const D = preload("res://game/content/vaylora_defs.gd")


static func _int(value, fallback: int = 0) -> int:
	return int(round(float(value))) if value is int or value is float else fallback


static func _float(value, fallback: float = 0.0) -> float:
	return float(value) if value is int or value is float else fallback


static func _normalize_ratios(raw_ratios, legacy_scaling = "") -> Array:
	var ratios: Array = []
	if raw_ratios is Array:
		for ratio_variant in raw_ratios:
			if not (ratio_variant is Dictionary):
				continue
			var ratio: Dictionary = ratio_variant
			var stat_id := str(ratio.get("stat", ""))
			if stat_id == "attack":
				stat_id = "force"
			ratios.append({"stat": stat_id, "ratio": _float(ratio.get("ratio", 0.0))})
		return ratios
	var scaling := str(legacy_scaling)
	if scaling == "attack" or scaling == "force":
		ratios.append({"stat": "force", "ratio": 100.0})
	elif scaling == "puissance":
		ratios.append({"stat": "puissance", "ratio": 100.0})
	return ratios


static func _normalize_damage_type(raw) -> String:
	var damage_type := str(raw)
	if damage_type == "physical" or damage_type == "magical":
		return damage_type
	if damage_type == "elemental" or damage_type == "true":
		return "magical"
	return "physical"


static func _normalize_duration(value, unit: String, fallback: float) -> Variant:
	if unit == "seconds":
		return _float(value, fallback)
	return _int(value, int(round(fallback)))


static func _normalize_effect(effect: Dictionary, fallback_timing: String = "on_hit", include_target: bool = false) -> Dictionary:
	var effect_type := str(effect.get("type", "damage"))
	var timing := str(effect.get("timing", fallback_timing))
	if timing == "":
		timing = fallback_timing
	var result := {"timing": timing, "type": effect_type}
	match effect_type:
		"damage":
			result["power"] = _int(effect.get("power", 1), 1)
			result["damage_type"] = _normalize_damage_type(effect.get("damage_type", "physical"))
			result["ratios"] = _normalize_ratios(effect.get("ratios", null), effect.get("scaling_stat", ""))
			result["crit_allowed"] = bool(effect.get("crit_allowed", true))
			result["hits"] = _int(effect.get("hits", 1), 1)
		"heal":
			result["power"] = _int(effect.get("power", 1), 1)
			result["ratios"] = _normalize_ratios(effect.get("ratios", null), effect.get("scaling_stat", ""))
		"status":
			result["status_id"] = str(effect.get("status_id", ""))
			var status_unit := D.normalize_duration_unit(effect.get("duration_unit", "turns"))
			result["duration"] = _normalize_duration(effect.get("duration", 1), status_unit, 1.0)
			result["duration_unit"] = status_unit
		"gauge":
			result["seconds"] = _float(effect.get("seconds", 0.0))
			result["percent"] = _float(effect.get("percent", 0.0))
		"shield":
			result["power"] = _int(effect.get("power", 1), 1)
			result["ratios"] = _normalize_ratios(effect.get("ratios", null), effect.get("scaling_stat", ""))
			var shield_unit := D.normalize_duration_unit(effect.get("duration_unit", "turns"))
			result["duration"] = _normalize_duration(effect.get("duration", 2), shield_unit, 2.0)
			result["duration_unit"] = shield_unit
		"buff", "debuff":
			result["stat"] = str(effect.get("stat", "force"))
			result["modifier"] = _float(effect.get("modifier", 0.0))
			var buff_unit := D.normalize_duration_unit(effect.get("duration_unit", "turns"))
			result["duration"] = _normalize_duration(effect.get("duration", 2), buff_unit, 2.0)
			result["duration_unit"] = buff_unit
		"push", "pull":
			result["distance"] = _int(effect.get("distance", 1), 1)
		"cleanse":
			result["count"] = _int(effect.get("count", 1), 1)
	if include_target:
		var target := str(effect.get("target", "self"))
		result["target"] = target if target != "" else "self"
	return result


static func _normalize_effects(raw_effects, fallback_timing: String = "on_hit", include_target: bool = false) -> Array:
	var effects: Array = []
	if raw_effects is Array:
		for effect_variant in raw_effects:
			if effect_variant is Dictionary:
				effects.append(_normalize_effect(effect_variant, fallback_timing, include_target))
	return effects


static func _legacy_ability_effects(data: Dictionary) -> Array:
	var kind := str(data.get("kind", "damage"))
	var legacy: Array = []
	match kind:
		"damage":
			legacy.append({"type": "damage", "power": data.get("power", 1), "ratios": _normalize_ratios(null, data.get("scaling_stat", "attack")), "damage_type": _normalize_damage_type(data.get("damage_type", "magical")), "crit_allowed": data.get("crit_allowed", true), "hits": data.get("hits", 1)})
		"heal":
			legacy.append({"type": "heal", "power": data.get("power", 1), "ratios": _normalize_ratios(null, data.get("scaling_stat", "none"))})
		"status":
			legacy.append({"type": "status", "status_id": data.get("status_id", ""), "duration": data.get("status_duration", 1)})
		"gauge":
			legacy.append({"type": "gauge", "seconds": data.get("gauge_seconds", 0.0), "percent": data.get("gauge_percent", 0.0)})
		"shield":
			legacy.append({"type": "shield", "power": data.get("power", 1), "ratios": _normalize_ratios(null, data.get("scaling_stat", "none")), "duration": data.get("status_duration", 2)})
		"push":
			legacy.append({"type": "push", "distance": data.get("push_distance", 1)})
		"pull":
			legacy.append({"type": "pull", "distance": data.get("push_distance", 1)})
		"swap":
			legacy.append({"type": "swap"})
	if kind != "status" and str(data.get("status_id", "")) != "":
		legacy.append({"type": "status", "status_id": data.get("status_id", ""), "duration": data.get("status_duration", 1)})
	if kind != "gauge" and (not is_zero_approx(_float(data.get("gauge_seconds", 0.0))) or not is_zero_approx(_float(data.get("gauge_percent", 0.0)))):
		legacy.append({"type": "gauge", "seconds": data.get("gauge_seconds", 0.0), "percent": data.get("gauge_percent", 0.0)})
	if kind != "push" and _int(data.get("push_distance", 0)) > 0:
		legacy.append({"type": "push", "distance": data.get("push_distance", 0)})
	return legacy


static func build_ability(pack: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
	var raw_effects = data.get("effects", null) if data.has("effects") else _legacy_ability_effects(data)
	var normalized_effects := _normalize_effects(raw_effects)
	var description_data := D.description_data(normalized_effects, "on_hit", D.localized_status_labels(pack))
	var descriptions: Dictionary = description_data.get("descriptions", {})
	var result := {
		"id": id,
		"name": str(data.get("name", id)),
		"description": str(descriptions.get(D.I18n.DEFAULT_LOCALE, "")),
		"descriptions": descriptions,
		"description_formats": description_data.get("formats", {}),
		"description_params": description_data.get("params", {}),
		"target_type": str(data.get("target_type", "enemy")),
		"precision": _int(data.get("precision", 10), 10),
		"max_precision": bool(data.get("max_precision", false)),
		"range_shape": str(data.get("range_shape", data.get("pattern", "single"))),
		"ap_cost": _int(data.get("ap_cost", 1), 1),
		"range_min": _int(data.get("range_min", 0)),
		"range_max": _int(data.get("range_max", 0)),
		"line_of_sight": bool(data.get("line_of_sight", false)),
		"area_shape": str(data.get("area_shape", "none")),
		"area_radius": _int(data.get("area_radius", 0)),
		"cooldown": _int(data.get("cooldown", 0)),
		"effects": normalized_effects,
	}
	return result


static func _localized_map(raw, fallback_text: String = "") -> Dictionary:
	var result := {"fr": "", "en": ""}
	if raw is Dictionary:
		for locale in ["fr", "en"]:
			result[locale] = str((raw as Dictionary).get(locale, "")).strip_edges()
	return result


## Unified builder for passive/status definitions (kind = passive | status). Passives have an
## infinite duration and are never dispensable; statuses use a finite duration in turns or
## seconds. Passive descriptions are auto-generated from effects; status descriptions are
## authored per locale.
static func build_status(pack: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
	var kind := D.trait_kind(data)
	var names := _localized_map(data.get("names", {}))
	if names["fr"] == "":
		names["fr"] = str(data.get("name", id))
	if names["en"] == "":
		names["en"] = str(names["fr"])
	var normalized_effects := _normalize_effects(data.get("effects", []), "on_turn_start" if kind == D.TRAIT_KIND_PASSIVE else "on_apply", true)
	var descriptions: Dictionary = {}
	var description_formats: Dictionary = {}
	var description_params: Dictionary = {}
	if kind == D.TRAIT_KIND_PASSIVE:
		var description_data := D.description_data(normalized_effects, "on_turn_start", D.localized_status_labels(pack))
		descriptions = description_data.get("descriptions", {})
		description_formats = description_data.get("formats", {})
		description_params = description_data.get("params", {})
	else:
		descriptions = _localized_map(data.get("descriptions", {}))
		if descriptions["fr"] == "":
			descriptions["fr"] = str(data.get("description", ""))
		if descriptions["en"] == "":
			descriptions["en"] = str(descriptions["fr"])
	var restrictions: Dictionary = {}
	for flag_id in D.choice_ids(D.STATUS_RESTRICTION_CHOICES):
		restrictions[flag_id] = bool((data.get("restrictions", {}) as Dictionary).get(flag_id, false)) if data.get("restrictions", {}) is Dictionary else false
	var is_passive := kind == D.TRAIT_KIND_PASSIVE
	var duration_unit := D.DURATION_UNIT_INFINITE if is_passive else D.normalize_duration_unit(data.get("duration_unit", "turns"))
	var default_duration: Variant = 0
	if not is_passive:
		default_duration = _normalize_duration(data.get("default_duration", 2), duration_unit, 2.0)
	return {
		"id": id,
		"kind": kind,
		"permanent": is_passive,
		"names": names,
		"descriptions": descriptions,
		"name": names["fr"],
		"description": str(descriptions.get(D.I18n.DEFAULT_LOCALE, "")),
		"description_formats": description_formats,
		"description_params": description_params,
		"duration_unit": duration_unit,
		"default_duration": default_duration,
		"stacking": "refresh" if is_passive else str(data.get("stacking", "refresh")),
		"max_stacks": 1 if is_passive else _int(data.get("max_stacks", 1), 1),
		"tick_phase": "turn_end" if is_passive else str(data.get("tick_phase", "turn_end")),
		"cleansable": false if is_passive else bool(data.get("cleansable", true)),
		"color": data.get("color", [0.65, 0.72, 0.82, 1.0]),
		"icon": str(data.get("icon", "")),
		"effects": normalized_effects,
		"restrictions": restrictions,
	}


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


static func _normalize_feat_rewards(node: Dictionary, kind: String, base_ability: String, circle: int) -> Array:
	var source: Array = []
	if node.get("rewards") is Array:
		source = node.get("rewards", [])
	else:
		match kind:
			"ability":
				var ability_id := str(node.get("ability", "")).strip_edges()
				if ability_id == "" and circle == 0:
					ability_id = base_ability
				if ability_id != "":
					source.append({"type": "ability", "ability": ability_id})
			"passive":
				var passive_text := str(node.get("description", "")).strip_edges()
				if passive_text != "":
					source.append({"type": "passive", "passive": passive_text})
			"stat":
				if not is_zero_approx(_float(node.get("modifier", 0.0))):
					source.append({"type": "stat", "stat": str(node.get("stat", "hp")), "modifier": _float(node.get("modifier", 0.0))})
			"form":
				var species := str(node.get("evolution_species", "")).strip_edges()
				if species != "":
					source.append({"type": "form", "species": species})
	var rewards: Array = []
	for reward_variant in source:
		if not (reward_variant is Dictionary):
			continue
		var reward: Dictionary = reward_variant
		var reward_type := str(reward.get("type", ""))
		match reward_type:
			"passive":
				rewards.append({"type": "passive", "passive": str(reward.get("passive", "")).strip_edges()})
			"stat":
				rewards.append({"type": "stat", "stat": str(reward.get("stat", "hp")), "modifier": _float(reward.get("modifier", 0.0))})
			"ability":
				rewards.append({"type": "ability", "ability": str(reward.get("ability", "")).strip_edges()})
			"form":
				rewards.append({"type": "form", "species": str(reward.get("species", "")).strip_edges()})
	return rewards


static func _normalize_feat_node(node: Dictionary, base_ability: String) -> Dictionary:
	var kind := D.normalize_feat_kind(str(node.get("kind", "ability")))
	var circle := _int(node.get("circle", 0))
	var normalized := {
		"id": str(node.get("id", "")),
		"name": str(node.get("name", "")),
		"circle": circle,
		"kind": kind,
		"tier": clampi(_int(node.get("tier", 1), 1), 1, 8),
		"description": str(node.get("description", "")),
		"requires": [],
		"feat_conditions": [],
		"rewards": _normalize_feat_rewards(node, kind, base_ability, circle),
	}
	if node.get("requires", []) is Array:
		for req in node.get("requires", []):
			(normalized["requires"] as Array).append(str(req))
	if node.get("pos") is Array and (node["pos"] as Array).size() >= 2 and (node["pos"][0] is int or node["pos"][0] is float) and (node["pos"][1] is int or node["pos"][1] is float):
		normalized["pos"] = [float(node["pos"][0]), float(node["pos"][1])]
	if node.get("feat_conditions", []) is Array:
		for condition in node.get("feat_conditions", []):
			if condition is Dictionary:
				(normalized["feat_conditions"] as Array).append({
					"event": str(condition.get("event", "")),
					"count": _int(condition.get("count", 1), 1),
					"scope": str(condition.get("scope", "cumulative")),
					"target": str(condition.get("target", "any")),
					"optional": bool(condition.get("optional", false)),
				})
	return normalized


static func build_species(id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result["base_form"] = str(data.get("base_form", str(data.get("name", id))))
	result.erase("element")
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
		var rewards = node.get("rewards", [])
		if rewards is Array:
			for reward_variant in rewards:
				if reward_variant is Dictionary and str((reward_variant as Dictionary).get("type", "")) == "ability":
					var ability_id := str((reward_variant as Dictionary).get("ability", ""))
					if ability_id != "" and not granted_abilities.has(ability_id):
						granted_abilities.append(ability_id)
	result["granted_abilities"] = granted_abilities
	result["base_stats"] = {
		"hp": _int(data.get("hp", 70), 70),
		"ap": _int(data.get("ap", 3), 3),
		"mp": _int(data.get("mp", 4), 4),
		"readiness_seconds": _float(data.get("readiness_seconds", 4.0), 4.0),
		"force": _int(data.get("force", 20), 20),
		"puissance": _int(data.get("puissance", 20), 20),
		"defense": _int(data.get("defense", 14), 14),
		"resistance": _int(data.get("resistance", 14), 14),
		"esquive": _int(data.get("esquive", 10), 10),
		"precision": _int(data.get("precision", 10), 10),
		"crit_chance": _float(data.get("crit_chance", 5.0), 5.0),
	}
	return result


static func build_creature(pack: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["description"] = str(data.get("description", ""))
	result.erase("element")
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
		"force": _int(data.get("mod_force", 0)),
		"puissance": _int(data.get("mod_puissance", 0)),
		"defense": _int(data.get("mod_defense", 0)),
		"resistance": _int(data.get("mod_resistance", 0)),
		"esquive": _int(data.get("mod_esquive", 0)),
		"precision": _int(data.get("mod_precision", 0)),
		"ap": _int(data.get("mod_ap", 0)),
		"mp": _int(data.get("mod_mp", 0)),
		"readiness_seconds": _float(data.get("mod_readiness_seconds", 0.0)),
		"crit_chance": _float(data.get("mod_crit_chance", 0.0)),
	}
	result["modifiers"] = modifiers
	var species := pack.get_content_def(D.TYPE_SPECIES, species_id) if species_id != "" else {}
	var ai := pack.get_content_def(D.TYPE_AI, ai_id) if ai_id != "" else {}
	result["resolved"] = not species.is_empty()
	result["species_name"] = str(species.get("name", species_id))
	result["ai_name"] = str(ai.get("name", ai_id))
	if not species.is_empty():
		var abilities: Array = []
		var passives: Array = []
		var forms: Array = []
		var base_ability := str(species.get("base_ability", ""))
		if base_ability != "":
			abilities.append(base_ability)
		var unlocked: Array = []
		var feat_deltas := {"hp": 0.0, "ap": 0.0, "mp": 0.0, "force": 0.0, "puissance": 0.0, "defense": 0.0, "resistance": 0.0, "esquive": 0.0, "precision": 0.0, "readiness_seconds": 0.0, "crit_chance": 0.0}
		var species_nodes = species.get("feat_nodes", [])
		if species_nodes is Array:
			for raw_node in species_nodes:
				if not (raw_node is Dictionary):
					continue
				var node_id := str(raw_node.get("id", ""))
				if not feat_nodes.has(node_id) and int(raw_node.get("circle", 0)) != 0:
					continue
				var node := _normalize_feat_node(raw_node, base_ability)
				var entry := {
					"id": node_id,
					"name": str(node.get("name", node_id)),
					"kind": str(node.get("kind", "")),
					"circle": int(node.get("circle", 0)),
					"tier": int(node.get("tier", 1)),
					"rewards": (node.get("rewards", []) as Array).duplicate(true),
				}
				for reward_variant in node.get("rewards", []):
					if not (reward_variant is Dictionary):
						continue
					var reward: Dictionary = reward_variant
					match str(reward.get("type", "")):
						"ability":
							var ability_id := str(reward.get("ability", ""))
							if ability_id != "" and not abilities.has(ability_id):
								abilities.append(ability_id)
						"stat":
							var stat_id := str(reward.get("stat", ""))
							if feat_deltas.has(stat_id):
								feat_deltas[stat_id] += _float(reward.get("modifier", 0.0))
						"passive":
							var passive_id := str(reward.get("passive", ""))
							if passive_id != "" and not passives.has(passive_id):
								passives.append(passive_id)
						"form":
							var form_species := str(reward.get("species", ""))
							if form_species != "" and not forms.has(form_species):
								forms.append(form_species)
				unlocked.append(entry)
		var stats := {
			"hp": maxi(1, _int(species.get("hp", 1)) + modifiers["hp"] + int(round(feat_deltas["hp"]))),
			"ap": maxi(1, _int(species.get("ap", 1)) + modifiers["ap"] + int(round(feat_deltas["ap"]))),
			"mp": maxi(0, _int(species.get("mp", 0)) + modifiers["mp"] + int(round(feat_deltas["mp"]))),
			"readiness_seconds": maxf(0.1, _float(species.get("readiness_seconds", 1.0)) + modifiers["readiness_seconds"] + feat_deltas["readiness_seconds"]),
			"force": maxi(0, _int(species.get("force", 0)) + modifiers["force"] + int(round(feat_deltas["force"]))),
			"puissance": maxi(0, _int(species.get("puissance", 0)) + modifiers["puissance"] + int(round(feat_deltas["puissance"]))),
			"defense": maxi(0, _int(species.get("defense", 0)) + modifiers["defense"] + int(round(feat_deltas["defense"]))),
			"resistance": maxi(0, _int(species.get("resistance", 0)) + modifiers["resistance"] + int(round(feat_deltas["resistance"]))),
			"esquive": maxi(0, _int(species.get("esquive", 0)) + modifiers["esquive"] + int(round(feat_deltas["esquive"]))),
			"precision": maxi(0, _int(species.get("precision", 0)) + modifiers["precision"] + int(round(feat_deltas["precision"]))),
			"crit_chance": clampf(_float(species.get("crit_chance", 0.0)) + modifiers["crit_chance"] + feat_deltas["crit_chance"], 0.0, 100.0),
		}
		result["effective_stats"] = stats
		result["abilities"] = abilities
		result["passives"] = passives
		result["forms"] = forms
		result["unlocked_feats"] = unlocked
		result["visual_entity"] = str(species.get("visual_entity", ""))
		result["model"] = str(species.get("model", ""))
		result["capture_conditions"] = species.get("capture_conditions", [])
	else:
		result["effective_stats"] = {}
		result["abilities"] = []
		result["passives"] = []
		result["forms"] = []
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
	# ---- Geological strata ----
	var strata: Array = []
	var finite_depth := 0
	if data.get("strata", []) is Array:
		for raw_layer in data.get("strata", []):
			if not (raw_layer is Dictionary):
				continue
			var thickness := _int(raw_layer.get("thickness", 0))
			var layer := {
				"name": str(raw_layer.get("name", "")),
				"voxel": str(raw_layer.get("voxel", "")),
				"thickness": thickness,
				"infinite": thickness == 0,
			}
			if thickness > 0:
				finite_depth += thickness
			strata.append(layer)
	result["strata"] = strata
	result["strata_finite_depth"] = finite_depth
	# ---- Height generation: Perlin layers + 5-voxel tiers (stairs/slopes) ----
	var height_step := _int(data.get("height_step", 5), 5)
	var base_height := _int(data.get("base_height", 8), 8)
	var height_levels := maxi(1, _int(data.get("height_levels", 4), 4))
	result["height_step"] = height_step
	result["base_height"] = base_height
	result["height_levels"] = height_levels
	var level_heights: Array = []
	for level in height_levels:
		level_heights.append(base_height + level * height_step)
	result["level_heights"] = level_heights
	var perlin_layers: Array = []
	if data.get("perlin_layers", []) is Array:
		for raw_layer in data.get("perlin_layers", []):
			if not (raw_layer is Dictionary):
				continue
			perlin_layers.append({
				"seed_offset": _int(raw_layer.get("seed_offset", 0)),
				"frequency": _float(raw_layer.get("frequency", 0.02), 0.02),
				"octaves": clampi(_int(raw_layer.get("octaves", 2), 2), 1, 8),
				"persistence": _float(raw_layer.get("persistence", 0.5), 0.5),
				"lacunarity": _float(raw_layer.get("lacunarity", 2.0), 2.0),
				"weight": _float(raw_layer.get("weight", 1.0), 1.0),
				"offset": _float(raw_layer.get("offset", 0.0), 0.0),
			})
	result["perlin_layers"] = perlin_layers
	for list_field in ["stairs_voxels", "slope_voxels"]:
		var voxels: Array = []
		if data.get(list_field, []) is Array:
			for value in data.get(list_field, []):
				voxels.append(str(value))
		result[list_field] = voxels
	var road_blocks: Array = []
	var total_road_weight := 0.0
	if data.get("road_blocks", []) is Array:
		for raw_road in data.get("road_blocks", []):
			if not (raw_road is Dictionary):
				continue
			var road := {
				"voxel": str(raw_road.get("voxel", "")),
				"weight": _float(raw_road.get("weight", 1.0), 1.0),
			}
			total_road_weight += road["weight"]
			road_blocks.append(road)
	result["road_blocks"] = road_blocks
	result["total_road_weight"] = total_road_weight
	result["road_width"] = _int(data.get("road_width", 3), 3)
	# ---- Sub-biomes: wild encounter table + prefab list with optional wild bushes ----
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
			var prefabs: Array = []
			var total_prefab_weight := 0.0
			var bush_prefab_count := 0
			if raw_sub.get("prefabs", []) is Array:
				for raw_prefab in raw_sub.get("prefabs", []):
					if not (raw_prefab is Dictionary):
						continue
					var prefab_id := str(raw_prefab.get("prefab", ""))
					var has_bushes := bool(raw_prefab.get("has_wild_bushes", false))
					var prefab_entry := {
						"prefab": prefab_id,
						"weight": _float(raw_prefab.get("weight", 1.0), 1.0),
						"has_wild_bushes": has_bushes,
						"bush_marker": str(raw_prefab.get("bush_marker", "bush")) if has_bushes else "",
						"bush_wild_encounters": [],
						"prefab_ok": D.prefab_exists(prefab_id) if prefab_id != "" else false,
						"bush_marker_found": false,
						"total_bush_weight": 0.0,
					}
					if has_bushes and prefab_entry["prefab_ok"] and prefab_entry["bush_marker"] != "":
						var prefab_data := D.load_prefab(prefab_id)
						var markers = prefab_data.get("markers", [])
						if markers is Array:
							for marker in markers:
								if marker is Dictionary and str(marker.get("tag", "")) == prefab_entry["bush_marker"]:
									prefab_entry["bush_marker_found"] = true
									break
					if raw_prefab.get("bush_wild_encounters", []) is Array:
						for raw_encounter in raw_prefab.get("bush_wild_encounters", []):
							if not (raw_encounter is Dictionary):
								continue
							var bush_entry := {
								"encounter": str(raw_encounter.get("encounter", "")),
								"weight": _float(raw_encounter.get("weight", 1.0), 1.0),
								"min_badges": _int(raw_encounter.get("min_badges", 0)),
								"max_badges": _int(raw_encounter.get("max_badges", D.MAX_BADGES), D.MAX_BADGES),
							}
							prefab_entry["bush_wild_encounters"].append(bush_entry)
							prefab_entry["total_bush_weight"] += bush_entry["weight"]
					total_prefab_weight += prefab_entry["weight"]
					if has_bushes:
						bush_prefab_count += 1
					prefabs.append(prefab_entry)
			sub["prefabs"] = prefabs
			sub["total_prefab_weight"] = total_prefab_weight
			sub["bush_prefab_count"] = bush_prefab_count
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
