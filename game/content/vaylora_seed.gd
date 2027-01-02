extends RefCounted
## Starter Vaylora content: 10 abilities, 2 permanent passives, 5 temporary statuses, 4 species with Feat Boards, 4 AI profiles,
## 10 unique creatures, wild/trainer/champion/league encounters with 9 teams each,
## one arena + town + two biomes with sub-biome wild tables, and one region.
## Everything is data-only and written through the regular VoxelContentPack API.

const D = preload("res://game/content/vaylora_defs.gd")


static func _effect(effect_type: String, extra: Dictionary = {}) -> Dictionary:
	var effect := {"timing": "on_hit", "type": effect_type}
	effect.merge(extra, true)
	if effect_type in ["status", "shield", "buff", "debuff"] and not effect.has("duration_unit"):
		effect["duration_unit"] = "turns"
	return effect


static func _attack(id: String, name: String, precision: int, target_type: String, ap_cost: int, range_min: int, range_max: int, range_shape: String, line_of_sight: bool, area_shape: String, area_radius: int, effects: Array, extra: Dictionary = {}) -> Dictionary:
	var data := {
		"id": id,
		"name": name,
		"description": "",
		"target_type": target_type,
		"precision": precision,
		"max_precision": false,
		"range_shape": range_shape,
		"ap_cost": ap_cost,
		"range_min": range_min,
		"range_max": range_max,
		"line_of_sight": line_of_sight,
		"area_shape": area_shape,
		"area_radius": area_radius,
		"cooldown": 0,
		"effects": effects,
	}
	data.merge(extra, true)
	return data


static func _restrictions(prevents_move: bool = false, prevents_action: bool = false, guaranteed_evasion: bool = false) -> Dictionary:
	return {"prevents_move": prevents_move, "prevents_action": prevents_action, "guaranteed_evasion": guaranteed_evasion}


static func _seed_statuses(pack: VoxelContentPack) -> void:
	var defs := {
		"burn": {
			"names": {"fr": "Brûlure", "en": "Burn"},
			"descriptions": {
				"fr": "Subit des dégâts magiques à la fin de chaque tour.",
				"en": "Takes magical damage at the end of each turn.",
			},
			"default_duration": 2,
			"stacking": "refresh",
			"max_stacks": 1,
			"tick_phase": "turn_end",
			"cleansable": true,
			"icon": "",
			"effects": [
				{"timing": "on_turn_end", "type": "damage", "sources": [{"type": "flat", "value": 8}], "damage_type": "magical", "crit_allowed": false, "hits": 1},
			],
			"restrictions": _restrictions(),
		},
		"guard": {
			"names": {"fr": "Garde", "en": "Guard"},
			"descriptions": {
				"fr": "Position défensive de référence.",
				"en": "Reference defensive stance.",
			},
			"default_duration": 2,
			"stacking": "refresh",
			"max_stacks": 1,
			"tick_phase": "turn_end",
			"cleansable": true,
			"icon": "",
			"effects": [],
			"restrictions": _restrictions(),
		},
		"rooted": {
			"names": {"fr": "Enracinement", "en": "Rooted"},
			"descriptions": {
				"fr": "Empêche tout déplacement.",
				"en": "Prevents any movement.",
			},
			"default_duration": 1,
			"stacking": "refresh",
			"max_stacks": 1,
			"tick_phase": "turn_end",
			"cleansable": true,
			"icon": "",
			"effects": [],
			"restrictions": _restrictions(true, false),
		},
		"phantom": {
			"names": {"fr": "Fantomatique", "en": "Phantom"},
			"descriptions": {
				"fr": "Esquive toutes les attaques qui la ciblent.",
				"en": "Dodges every attack targeting it.",
			},
			"default_duration": 1,
			"stacking": "refresh",
			"max_stacks": 1,
			"tick_phase": "turn_end",
			"cleansable": true,
			"icon": "",
			"effects": [],
			"restrictions": _restrictions(false, false, true),
		},
		"chilled": {
			"names": {"fr": "Gel", "en": "Chilled"},
			"descriptions": {
				"fr": "Ralentit la jauge de readiness au début de chaque tour.",
				"en": "Slows the readiness gauge at the start of each turn.",
			},
			"default_duration": 2,
			"stacking": "refresh",
			"max_stacks": 1,
			"tick_phase": "turn_start",
			"cleansable": true,
			"icon": "",
			"effects": [
				{"timing": "on_turn_start", "type": "gauge", "seconds": -0.5, "percent": 0.0},
			],
			"restrictions": _restrictions(),
		},
	}
	for id in defs:
		if not defs[id].has("duration_unit"):
			defs[id]["duration_unit"] = "turns"
		if not defs[id].has("kind"):
			defs[id]["kind"] = "status"
	for id in defs:
		pack.set_content_def(D.TYPE_STATUS, id, defs[id])


static func _seed_passives(pack: VoxelContentPack) -> void:
	# Passives are permanent entries of the unified status/passive content type: kind =
	# passive, infinite duration, never dispensable.
	var defs := {
		"ember_instinct": {
			"names": {"fr": "Instinct de braise", "en": "Ember Instinct"},
			"effects": [
				_effect("buff", {"timing": "on_damage_dealt", "target": "self", "stat": "mp", "modifier": 1.0, "duration": 1}),
			],
		},
		"tide_ward": {
			"names": {"fr": "Écume protectrice", "en": "Tide Ward"},
			"effects": [
				_effect("shield", {"timing": "on_ally_damaged", "target": "trigger_target", "sources": [{"type": "flat", "value": 12}, {"type": "ratio", "value": 0.5, "stat": "force"}], "duration": 1}),
			],
		},
	}
	var status_labels := D.localized_status_labels(pack)
	for id in defs:
		var entry: Dictionary = defs[id]
		entry["kind"] = D.TRAIT_KIND_PASSIVE
		entry["duration_unit"] = D.DURATION_UNIT_INFINITE
		entry["default_duration"] = 0
		entry["stacking"] = "refresh"
		entry["max_stacks"] = 1
		entry["tick_phase"] = "turn_end"
		entry["cleansable"] = false
		entry["icon"] = ""
		entry["restrictions"] = _restrictions()
		var desc_data := D.description_data(entry.get("effects", []), "on_turn_start", status_labels)
		entry["descriptions"] = desc_data.get("descriptions", {})
		entry["description"] = str((desc_data.get("descriptions", {}) as Dictionary).get("fr", ""))
		entry["description_formats"] = desc_data.get("formats", {})
		entry["description_params"] = desc_data.get("params", {})
		pack.set_content_def(D.TYPE_STATUS, id, entry)


static func _feat(id: String, name: String, circle: int, kind: String, requires: Array, extra: Dictionary = {}) -> Dictionary:
	var data := {
		"id": id,
		"name": name,
		"circle": circle,
		"kind": kind,
		"tier": 1,
		"description": "",
		"requires": requires,
		"feat_conditions": [],
		"rewards": [],
	}
	data.merge(extra, true)
	return data


static func _condition(event: String, count: int, scope: String, target: String = "any", optional: bool = false) -> Dictionary:
	return {"event": event, "count": count, "scope": scope, "target": target, "optional": optional}


static func _root_feat(description: String, base_attack: String) -> Dictionary:
	return _feat("root", "Forme de base", 0, "ability", [], {
		"description": description,
		"tier": 1,
		"feat_conditions": [],
		"rewards": [{"type": "ability", "ability": base_attack}],
	})


static func _creature(id: String, name: String, species: String, ai_profile: String, role: String, feats: Array = [], extra: Dictionary = {}) -> Dictionary:
	var data := {
		"id": id,
		"name": name,
		"description": "",
		"species": species,
		"ai_profile": ai_profile,
		"role": role,
		"feat_nodes": feats,
		"mod_hp": 0,
		"mod_force": 0,
		"mod_puissance": 0,
		"mod_defense": 0,
		"mod_resistance": 0,
		"mod_esquive": 0,
		"mod_precision": 0,
		"mod_ap": 0,
		"mod_mp": 0,
		"mod_readiness_seconds": 0.0,
		"mod_crit_chance": 0.0,
		"scale": 0.9,
		"tint": [1.0, 1.0, 1.0, 1.0],
	}
	data.merge(extra, true)
	return data


static func _teams(team_lists: Array) -> Array:
	var teams: Array = []
	for index in D.TEAM_COUNT:
		var members: Array = []
		if index < team_lists.size() and team_lists[index] is Array:
			members = (team_lists[index] as Array).duplicate()
		teams.append({"creatures": members})
	return teams


static func _encounter(id: String, name: String, kind: String, team_lists: Array, extra: Dictionary = {}) -> Dictionary:
	var data := {
		"id": id,
		"name": name,
		"description": "",
		"kind": kind,
		"trainer_name": "",
		"trainer_title": "",
		"arena": "",
		"town": "",
		"badge_id": "",
		"intro_text": "",
		"can_flee": kind == "wild",
		"teams": _teams(team_lists),
	}
	data.merge(extra, true)
	return data


static func seed_demo(pack: VoxelContentPack) -> void:
	_seed_visual_entities(pack)
	_seed_statuses(pack)
	_seed_passives(pack)
	_seed_abilities(pack)
	_seed_species(pack)
	_seed_ai_profiles(pack)
	_seed_creatures(pack)
	_seed_encounters(pack)
	_seed_arena(pack)
	_seed_town(pack)
	_seed_biomes(pack)
	_seed_region(pack)
	_convert_seed_texts_to_keys(pack)
	pack.invalidate()


## Seed definitions are authored with readable text for convenience; before being stored in
## the pack they are converted to translation keys (`name_key`, `description_key`, ...).
## The actual translations live in `res://game/locales/*.json` / `<pack>/locales/*.json`.
static func _convert_seed_texts_to_keys(pack: VoxelContentPack) -> void:
	for id_variant in pack.get_content_defs(D.TYPE_ABILITY):
		var id := str(id_variant)
		var def: Dictionary = pack.get_content_def("ability", id)
		def.erase("name")
		def.erase("description")
		def.erase("descriptions")
		def.erase("description_formats")
		def.erase("description_params")
		def["name_key"] = "content.ability.%s.name" % id
	for id_variant in pack.get_content_defs(D.TYPE_STATUS):
		var id := str(id_variant)
		var def: Dictionary = pack.get_content_def("status", id)
		var kind := D.trait_kind(def)
		def.erase("name")
		def.erase("names")
		def.erase("description")
		def.erase("descriptions")
		def.erase("description_formats")
		def.erase("description_params")
		def["name_key"] = "content.status.%s.name" % id
		def.erase("description_key")
	for type_id in ["creature", "ai_profile", "town", "region"]:
		for id_variant in pack.get_content_defs(type_id):
			var id := str(id_variant)
			var def: Dictionary = pack.get_content_def(type_id, id)
			var base := "content.%s.%s" % [type_id, id]
			def.erase("name")
			def.erase("description")
			def["name_key"] = base + ".name"
			def["description_key"] = base + ".description"
	for id_variant in pack.get_content_defs("species"):
		var id := str(id_variant)
		var def: Dictionary = pack.get_content_def("species", id)
		var base := "content.species.%s" % id
		def.erase("name")
		def.erase("description")
		def.erase("base_form")
		def["name_key"] = base + ".name"
		def["description_key"] = base + ".description"
		def["base_form_key"] = base + ".base_form"
		for node_variant in def.get("feat_nodes", []):
			if not (node_variant is Dictionary):
				continue
			var node: Dictionary = node_variant
			var nid := str(node.get("id", ""))
			var nbase := "%s.feat.%s" % [base, nid]
			node.erase("name")
			node.erase("description")
			node["name_key"] = nbase + ".name"
			node["description_key"] = nbase + ".description"
		for i in (def.get("capture_conditions", []) as Array).size():
			var cond = def["capture_conditions"][i]
			if cond is Dictionary and str((cond as Dictionary).get("description", "")).strip_edges() != "":
				var desc := str((cond as Dictionary).get("description", ""))
				(cond as Dictionary).erase("description")
				(cond as Dictionary)["description_key"] = "%s.capture.%d.description" % [base, i]
	for id_variant in pack.get_content_defs("encounter"):
		var id := str(id_variant)
		var def: Dictionary = pack.get_content_def("encounter", id)
		var base := "content.encounter.%s" % id
		def.erase("name")
		def.erase("description")
		def["name_key"] = base + ".name"
		def["description_key"] = base + ".description"
		for field in ["trainer_name", "intro_text"]:
			var raw := str(def.get(field, "")).strip_edges()
			def.erase(field)
			def[field + "_key"] = base + "." + field if raw != "" else ""
	for id_variant in pack.get_content_defs("arena"):
		var id := str(id_variant)
		var def: Dictionary = pack.get_content_def("arena", id)
		var base := "content.arena.%s" % id
		def.erase("name")
		def.erase("description")
		def.erase("badge_name")
		def["name_key"] = base + ".name"
		def["description_key"] = base + ".description"
		def["badge_name_key"] = base + ".badge_name"
	for id_variant in pack.get_content_defs("biome"):
		var id := str(id_variant)
		var def: Dictionary = pack.get_content_def("biome", id)
		var base := "content.biome.%s" % id
		def.erase("name")
		def.erase("description")
		def["name_key"] = base + ".name"
		def["description_key"] = base + ".description"
		for i in (def.get("strata", []) as Array).size():
			var layer = def["strata"][i]
			if layer is Dictionary:
				(layer as Dictionary).erase("name")
				(layer as Dictionary)["name_key"] = "%s.stratum.%d.name" % [base, i]
		for sub_variant in def.get("sub_biomes", []):
			if not (sub_variant is Dictionary):
				continue
			var sub: Dictionary = sub_variant
			var sid := str(sub.get("id", ""))
			var sbase := "%s.sub_biome.%s" % [base, sid]
			sub.erase("name")
			sub.erase("description")
			sub["name_key"] = sbase + ".name"
			sub["description_key"] = sbase + ".description"


static func _seed_visual_entities(pack: VoxelContentPack) -> void:
	if pack.get_content_defs("entity").is_empty():
		if pack.model_defs.has("golem"):
			pack.set_content_def("entity", "flameling_visual", {
				"name": "Flamillon (visuel)",
				"model": "golem",
				"scale": 0.55,
				"animations": {"idle": "idle", "walk": "walk", "attack": "walk"},
				"walk_threshold": 0.15,
				"run_threshold": 4.0,
				"description": "Placeholder visuel de Flamillon et Solarion.",
			})
		if pack.model_defs.has("statue"):
			pack.set_content_def("entity", "tidepup_visual", {
				"name": "Ondin (visuel)",
				"model": "statue",
				"scale": 0.5,
				"animations": {"idle": "idle", "walk": "walk", "attack": "idle"},
				"walk_threshold": 0.15,
				"run_threshold": 4.0,
				"description": "Placeholder visuel d'Ondin.",
			})
		if pack.model_defs.has("golem"):
			pack.set_content_def("entity", "mosspod_visual", {
				"name": "Moussillon (visuel)",
				"model": "golem",
				"scale": 0.65,
				"animations": {"idle": "idle", "walk": "walk", "attack": "walk"},
				"walk_threshold": 0.15,
				"run_threshold": 4.0,
				"description": "Placeholder visuel de Moussillon.",
			})


static func _seed_abilities(pack: VoxelContentPack) -> void:
	var defs := {
		"strike": _attack("strike", "Frappe", 10, "enemy", 1, 1, 1, "single", false, "none", 0, [
			_effect("damage", {"sources": [{"type": "flat", "value": 20}, {"type": "ratio", "value": 1.0, "stat": "force"}], "damage_type": "physical", "crit_allowed": true, "hits": 1}),
		]),
		"ember_spit": _attack("ember_spit", "Crachat de braise", 14, "enemy", 2, 2, 5, "single", true, "none", 0, [
			_effect("damage", {"sources": [{"type": "flat", "value": 30}, {"type": "ratio", "value": 1.0, "stat": "puissance"}], "damage_type": "magical", "crit_allowed": true, "hits": 1}),
			_effect("status", {"status_id": "burn", "duration": 2}),
		], {
			"cooldown": 1,
		}),
		"bubble_jet": _attack("bubble_jet", "Jet d'écume", 11, "enemy", 1, 1, 3, "single", false, "none", 0, [
			_effect("damage", {"sources": [{"type": "flat", "value": 24}, {"type": "ratio", "value": 0.8, "stat": "puissance"}, {"type": "ratio", "value": 0.3, "stat": "force"}], "damage_type": "magical", "crit_allowed": true, "hits": 1}),
			_effect("push", {"distance": 1}),
		]),
		"mend_aura": _attack("mend_aura", "Souffle réparateur", 16, "ally", 1, 0, 3, "single", false, "circle", 1, [
			_effect("heal", {"sources": [{"type": "flat", "value": 28}, {"type": "ratio", "value": 0.5, "stat": "puissance"}]}),
		], {
			"cooldown": 1,
		}),
		"time_snare": _attack("time_snare", "Entrave temporelle", 16, "enemy", 1, 1, 4, "single", true, "none", 0, [
			_effect("gauge", {"seconds": -1.5, "percent": -20.0}),
		], {
			"cooldown": 2,
		}),
		"haste_call": _attack("haste_call", "Appel véloce", 14, "ally", 1, 0, 4, "single", false, "none", 0, [
			_effect("gauge", {"seconds": 1.5, "percent": 25.0}),
		], {
			"cooldown": 2,
		}),
		"bulwark": _attack("bulwark", "Rempart", 18, "self", 1, 0, 0, "single", false, "none", 0, [
			_effect("shield", {"sources": [{"type": "flat", "value": 24}], "duration": 2}),
			_effect("status", {"status_id": "guard", "duration": 2}),
		], {
			"cooldown": 2,
		}),
		"cinder_lash": _attack("cinder_lash", "Fouet de cendres", 26, "enemy", 2, 1, 2, "cone", false, "none", 0, [
			_effect("damage", {"sources": [{"type": "flat", "value": 34}, {"type": "ratio", "value": 1.0, "stat": "puissance"}], "damage_type": "magical", "crit_allowed": true, "hits": 1}),
			_effect("status", {"status_id": "burn", "duration": 2}),
		], {
			"cooldown": 2,
		}),
		"root_snare": _attack("root_snare", "Ronces entravantes", 12, "enemy", 1, 1, 3, "single", false, "none", 0, [
			_effect("status", {"status_id": "rooted", "duration": 1}),
		], {
			"cooldown": 1,
		}),
		"light_pulse": _attack("light_pulse", "Impulsion lumineuse", 22, "enemy", 2, 1, 4, "line", true, "none", 0, [
			_effect("damage", {"sources": [{"type": "flat", "value": 28}, {"type": "ratio", "value": 1.0, "stat": "puissance"}], "damage_type": "magical", "crit_allowed": true, "hits": 1}),
		], {"max_precision": true}),
	}
	var status_labels := D.localized_status_labels(pack)
	for id in defs:
		var desc_data := D.description_data(defs[id].get("effects", []), "on_hit", status_labels)
		defs[id]["descriptions"] = desc_data.get("descriptions", {})
		defs[id]["description"] = str((desc_data.get("descriptions", {}) as Dictionary).get("fr", ""))
		defs[id]["description_formats"] = desc_data.get("formats", {})
		defs[id]["description_params"] = desc_data.get("params", {})
		pack.set_content_def(D.TYPE_ABILITY, id, defs[id])


static func _seed_species(pack: VoxelContentPack) -> void:
	var defs := {
		"flameling": {
			"name": "Flamillon",
			"description": "Petit prédateur des prairies chaudes, vif et imprévisible.",
			"base_form": "Flamillon",
			"role": "striker",
			"rarity": 2,
			"tint": [1.0, 0.45, 0.2, 1.0],
			"hp": 68,
			"ap": 3,
			"mp": 4,
			"readiness_seconds": 4.2,
			"force": 22,
			"puissance": 24,
			"defense": 12,
			"resistance": 10,
			"esquive": 10,
			"precision": 6,
			"crit_chance": 8.0,
			"base_ability": "ember_spit",
			"capture_conditions": [
				{"type": "hp_below", "value": "30", "description": "Réduire ses PV sous 30 %."},
			],
			"feat_nodes": [
				_root_feat("Forme de base et Crachat de braise.", "ember_spit"),
				_feat("ember_heart", "Cœur de braise", 1, "stat", ["root"], {
					"description": "Gagne 12 PV et 1 défense permanents.",
					"feat_conditions": [_condition("damage_dealt", 30, "battle")],
					"rewards": [
						{"type": "stat", "stat": "hp", "modifier": 12.0},
						{"type": "stat", "stat": "defense", "modifier": 1.0},
					],
				}),
				_feat("fast_ember", "Élan ardent", 1, "passive", ["root"], {
					"description": "Passif accordé : gagne 1 MP après avoir infligé des dégâts.",
					"feat_conditions": [_condition("damage_dealt", 2, "turn", "single")],
					"rewards": [{"type": "passive", "passive": "ember_instinct"}],
				}),
				_feat("flare_wings", "Ailes solaires", 2, "form", ["ember_heart"], {
					"description": "Nouvelle forme : Solarion.",
					"tier": 1,
					"feat_conditions": [_condition("battles_won", 2, "cumulative")],
					"rewards": [{"type": "form", "species": "solarion"}],
				}),
			],
		},
		"solarion": {
			"name": "Solarion",
			"description": "Forme évoluée de Flamillon, brûlante et offensive.",
			"base_form": "Solarion",
			"role": "bruiser",
			"rarity": 4,
			"tint": [1.0, 0.78, 0.25, 1.0],
			"hp": 86,
			"ap": 3,
			"mp": 4,
			"readiness_seconds": 4.5,
			"force": 26,
			"puissance": 32,
			"defense": 16,
			"resistance": 14,
			"esquive": 12,
			"precision": 8,
			"crit_chance": 10.0,
			"base_ability": "cinder_lash",
			"capture_conditions": [
				{"type": "hp_below", "value": "25", "description": "Réduire ses PV sous 25 %."},
				{"type": "damaged_by_damage_type", "value": "magical", "description": "La toucher avec une attaque magique."},
			],
			"feat_nodes": [
				_root_feat("Forme de base et Fouet de cendres.", "cinder_lash"),
				_feat("sun_plumage", "Plumage solaire", 1, "stat", ["root"], {
					"description": "Gagne 5 de Force permanente.",
					"feat_conditions": [_condition("damage_taken", 20, "battle")],
					"rewards": [{"type": "stat", "stat": "force", "modifier": 5.0}],
				}),
			],
		},
		"tidepup": {
			"name": "Ondin",
			"description": "Créature aquatique solidaire qui soutient son équipe.",
			"base_form": "Ondin",
			"role": "support",
			"rarity": 2,
			"tint": [0.3, 0.7, 1.0, 1.0],
			"hp": 72,
			"ap": 3,
			"mp": 5,
			"readiness_seconds": 3.8,
			"force": 18,
			"puissance": 22,
			"defense": 14,
			"resistance": 16,
			"esquive": 9,
			"precision": 5,
			"crit_chance": 4.0,
			"base_ability": "bubble_jet",
			"capture_conditions": [
				{"type": "hp_below", "value": "40", "description": "Réduire ses PV sous 40 %."},
			],
			"feat_nodes": [
				_root_feat("Forme de base et Jet d'écume.", "bubble_jet"),
				_feat("tide_bond", "Lien des flots", 1, "ability", ["root"], {
					"description": "Débloque Souffle réparateur.",
					"feat_conditions": [_condition("turns_survived", 2, "battle")],
					"rewards": [{"type": "ability", "ability": "mend_aura"}],
				}),
				_feat("swift_current", "Courant vif", 1, "stat", ["root"], {
					"description": "Réduit le temps de readiness de 0,4 s.",
					"feat_conditions": [_condition("turns_survived", 3, "battle")],
					"rewards": [{"type": "stat", "stat": "readiness_seconds", "modifier": -0.4}],
				}),
				_feat("tide_ward", "Écume protectrice", 2, "passive", ["tide_bond"], {
					"description": "Passif accordé : réduit les dégâts subis par un allié adjacent.",
					"feat_conditions": [_condition("healing_done", 40, "cumulative")],
					"rewards": [{"type": "passive", "passive": "tide_ward"}],
				}),
			],
		},
		"mosspod": {
			"name": "Moussillon",
			"description": "Créature lente et robuste recouverte de mousse.",
			"base_form": "Moussillon",
			"role": "tank",
			"rarity": 2,
			"tint": [0.35, 0.65, 0.3, 1.0],
			"hp": 90,
			"ap": 2,
			"mp": 3,
			"readiness_seconds": 5.0,
			"force": 16,
			"puissance": 14,
			"defense": 24,
			"resistance": 22,
			"esquive": 4,
			"precision": 2,
			"crit_chance": 2.0,
			"base_ability": "bulwark",
			"capture_conditions": [
				{"type": "hp_below", "value": "25", "description": "Réduire ses PV sous 25 %."},
				{"type": "no_status", "value": "", "description": "Ne doit porter aucun statut."},
			],
			"feat_nodes": [
				_root_feat("Forme de base et Rempart.", "bulwark"),
				_feat("bark_skin", "Écorce épaisse", 1, "stat", ["root"], {
					"description": "Gagne 4 de défense permanente.",
					"feat_conditions": [_condition("damage_taken", 25, "battle")],
					"rewards": [{"type": "stat", "stat": "defense", "modifier": 4.0}],
				}),
				_feat("root_snare_node", "Ronces", 1, "ability", ["root"], {
					"description": "Débloque Ronces entravantes.",
					"feat_conditions": [_condition("turns_survived", 2, "battle")],
					"rewards": [{"type": "ability", "ability": "root_snare"}],
				}),
			],
		},
	}
	for id in defs:
		pack.set_content_def(D.TYPE_SPECIES, id, defs[id])


static func _seed_ai_profiles(pack: VoxelContentPack) -> void:
	var defs := {
		"wild_instinct": {
			"name": "Instinct sauvage",
			"description": "Comportement par défaut des créatures sauvages : attaque la cible la plus proche avec ses attaques de base.",
			"archetype": "opportunist",
			"target_policy": "nearest",
			"movement_policy": "approach",
			"preferred_range_min": 1,
			"preferred_range_max": 2,
			"ap_reserve": 0,
			"mp_reserve": 0,
			"aggression": 0.55,
			"caution": 0.35,
			"focus_fire": false,
			"use_terrain": true,
			"avoid_end_turn_adjacent": true,
			"readiness_behavior": "ignore",
			"capture_behavior": "ignore",
			"flee_hp_percent": 20,
			"fallback_action": "basic_attack",
			"ability_rules": [
				{"ability": "ember_spit", "priority": 70, "condition": "off_cooldown", "threshold": 0},
				{"ability": "bubble_jet", "priority": 65, "condition": "always", "threshold": 0},
				{"ability": "root_snare", "priority": 60, "condition": "always", "threshold": 0},
				{"ability": "bulwark", "priority": 55, "condition": "off_cooldown", "threshold": 0},
				{"ability": "strike", "priority": 50, "condition": "always", "threshold": 0},
			],
		},
		"aggressive_melee": {
			"name": "Mêlée agressive",
			"description": "Fonce au contact, concentre ses attaques sur la cible aux PV les plus bas.",
			"archetype": "aggressive",
			"target_policy": "lowest_hp",
			"movement_policy": "approach",
			"preferred_range_min": 1,
			"preferred_range_max": 1,
			"ap_reserve": 0,
			"mp_reserve": 0,
			"aggression": 0.85,
			"caution": 0.2,
			"focus_fire": true,
			"use_terrain": true,
			"avoid_end_turn_adjacent": false,
			"readiness_behavior": "ignore",
			"capture_behavior": "ignore",
			"flee_hp_percent": 10,
			"fallback_action": "move_then_attack",
			"ability_rules": [
				{"ability": "cinder_lash", "priority": 85, "condition": "always", "threshold": 0},
				{"ability": "ember_spit", "priority": 75, "condition": "off_cooldown", "threshold": 0},
				{"ability": "strike", "priority": 50, "condition": "always", "threshold": 0},
			],
		},
		"defensive_support": {
			"name": "Soutien défensif",
			"description": "Se tient à distance, soigne les alliés blessés et se protège.",
			"archetype": "support",
			"target_policy": "support_first",
			"movement_policy": "keep_range",
			"preferred_range_min": 2,
			"preferred_range_max": 4,
			"ap_reserve": 1,
			"mp_reserve": 1,
			"aggression": 0.35,
			"caution": 0.75,
			"focus_fire": false,
			"use_terrain": true,
			"avoid_end_turn_adjacent": true,
			"readiness_behavior": "accelerate_self",
			"capture_behavior": "protect_others",
			"flee_hp_percent": 35,
			"fallback_action": "basic_attack",
			"ability_rules": [
				{"ability": "mend_aura", "priority": 95, "condition": "ally_below_hp", "threshold": 60},
				{"ability": "bulwark", "priority": 80, "condition": "always", "threshold": 0},
				{"ability": "light_pulse", "priority": 55, "condition": "always", "threshold": 0},
			],
		},
		"controller": {
			"name": "Contrôleur tactique",
			"description": "Kite, manipule la jauge de readiness et entrave les menaces.",
			"archetype": "controller",
			"target_policy": "highest_attack",
			"movement_policy": "kite",
			"preferred_range_min": 2,
			"preferred_range_max": 4,
			"ap_reserve": 0,
			"mp_reserve": 1,
			"aggression": 0.45,
			"caution": 0.6,
			"focus_fire": true,
			"use_terrain": true,
			"avoid_end_turn_adjacent": true,
			"readiness_behavior": "delay_enemies",
			"capture_behavior": "avoid_marked",
			"flee_hp_percent": 30,
			"fallback_action": "move_then_attack",
			"ability_rules": [
				{"ability": "time_snare", "priority": 95, "condition": "always", "threshold": 0},
				{"ability": "root_snare", "priority": 85, "condition": "always", "threshold": 0},
				{"ability": "bubble_jet", "priority": 60, "condition": "always", "threshold": 0},
				{"ability": "haste_call", "priority": 50, "condition": "ally_below_hp", "threshold": 70},
			],
		},
	}
	for id in defs:
		pack.set_content_def(D.TYPE_AI, id, defs[id])


static func _seed_creatures(pack: VoxelContentPack) -> void:
	var defs := {
		"flameling_wild": _creature("flameling_wild", "Flamillon sauvage", "flameling", "wild_instinct", "wild", [], {
			"description": "Individu sauvage standard.",
			"scale": 0.85,
			"tint": [1.0, 0.45, 0.2, 1.0],
		}),
		"flameling_scout": _creature("flameling_scout", "Braise", "flameling", "aggressive_melee", "trainer", ["ember_heart"], {
			"description": "Éclaireur de Lyra.",
			"mod_hp": 4,
			"mod_force": 2,
			"scale": 0.9,
			"tint": [1.0, 0.48, 0.22, 1.0],
		}),
		"flameling_ace": _creature("flameling_ace", "Braise royale", "flameling", "aggressive_melee", "ace", ["ember_heart", "fast_ember"], {
			"description": "Ace de l'arène de la Halle de Braise.",
			"mod_hp": 10,
			"mod_force": 5,
			"mod_ap": 1,
			"scale": 1.0,
			"tint": [1.0, 0.38, 0.12, 1.0],
		}),
		"solarion_alpha": _creature("solarion_alpha", "Solarion alpha", "solarion", "aggressive_melee", "champion", ["sun_plumage"], {
			"description": "Forme évoluée de l'arène.",
			"mod_hp": 6,
			"mod_force": 4,
			"scale": 1.15,
			"tint": [1.0, 0.78, 0.25, 1.0],
		}),
		"tidepup_wild": _creature("tidepup_wild", "Ondin sauvage", "tidepup", "wild_instinct", "wild", [], {
			"description": "Individu sauvage standard.",
			"scale": 0.85,
			"tint": [0.3, 0.7, 1.0, 1.0],
		}),
		"tidepup_healer": _creature("tidepup_healer", "Écume", "tidepup", "defensive_support", "trainer", ["tide_bond", "swift_current"], {
			"description": "Soigneuse de l'équipe de Lyra.",
			"mod_hp": 6,
			"mod_defense": 2,
			"scale": 0.9,
			"tint": [0.35, 0.75, 1.0, 1.0],
		}),
		"tidepup_controller": _creature("tidepup_controller", "Marée", "tidepup", "controller", "trainer", ["tide_bond"], {
			"description": "Contrôleuse du terrain.",
			"mod_hp": 2,
			"mod_mp": 1,
			"scale": 0.9,
			"tint": [0.25, 0.6, 0.95, 1.0],
		}),
		"mosspod_wild": _creature("mosspod_wild", "Moussillon sauvage", "mosspod", "wild_instinct", "wild", [], {
			"description": "Individu sauvage standard.",
			"scale": 0.9,
			"tint": [0.35, 0.65, 0.3, 1.0],
		}),
		"mosspod_guard": _creature("mosspod_guard", "Racine", "mosspod", "defensive_support", "trainer", ["bark_skin"], {
			"description": "Gardien de l'équipe.",
			"mod_hp": 8,
			"mod_defense": 3,
			"scale": 1.0,
			"tint": [0.3, 0.6, 0.28, 1.0],
		}),
		"mosspod_controller": _creature("mosspod_controller", "Ronce", "mosspod", "controller", "champion", ["root_snare_node"], {
			"description": "Gardien entravant de l'arène.",
			"mod_hp": 4,
			"mod_ap": 1,
			"scale": 1.05,
			"tint": [0.28, 0.58, 0.3, 1.0],
		}),
	}
	for id in defs:
		pack.set_content_def(D.TYPE_CREATURE, id, defs[id])


static func _seed_encounters(pack: VoxelContentPack) -> void:
	var defs := {
		"wild_flameling": _encounter("wild_flameling", "Rencontre sauvage — Flamillon", "wild", [
			["flameling_wild"],
		], {
			"description": "Rencontre sauvage de base dans les prairies et la crête de cendre.",
			"intro_text": "Un Flamillon bondit hors des herbes !",
		}),
		"wild_tidepup": _encounter("wild_tidepup", "Rencontre sauvage — Ondin", "wild", [
			["tidepup_wild"],
		], {
			"description": "Rencontre sauvage de base dans les zones humides.",
			"intro_text": "Un Ondin surgit d'une flaque !",
		}),
		"wild_mosspod": _encounter("wild_mosspod", "Rencontre sauvage — Moussillon", "wild", [
			["mosspod_wild"],
		], {
			"description": "Rencontre sauvage de base des sous-bois et des pentes.",
			"intro_text": "Un Moussillon se dresse lentement devant vous.",
		}),
		"trainer_lyra": _encounter("trainer_lyra", "Dresseuse Lyra", "trainer", [
			["tidepup_controller", "flameling_scout"],
			["tidepup_controller", "flameling_scout", "mosspod_guard"],
			["tidepup_healer", "flameling_scout", "mosspod_guard"],
			["tidepup_healer", "flameling_ace", "mosspod_wild"],
			["tidepup_healer", "flameling_ace", "mosspod_guard", "tidepup_controller"],
			["tidepup_healer", "flameling_ace", "solarion_alpha", "mosspod_guard"],
			["tidepup_healer", "tidepup_controller", "flameling_ace", "solarion_alpha", "mosspod_guard"],
			["tidepup_healer", "tidepup_controller", "flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller"],
			["tidepup_healer", "tidepup_controller", "flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller"],
		], {
			"description": "Dresseuse optionnelle des prairies, évolue avec les badges.",
			"trainer_name": "Lyra",
			"trainer_title": "Dresseuse des prés",
			"can_flee": false,
			"intro_text": "Lyra ajuste sa casquette : « Montre-moi ce que valent tes créatures ! »",
		}),
		"champion_ignis": _encounter("champion_ignis", "Champion Ignis", "champion", [
			["flameling_scout", "mosspod_wild"],
			["flameling_scout", "mosspod_wild", "flameling_ace"],
			["flameling_scout", "flameling_ace", "mosspod_guard"],
			["flameling_ace", "solarion_alpha", "mosspod_guard"],
			["flameling_scout", "flameling_ace", "solarion_alpha", "mosspod_guard"],
			["flameling_ace", "solarion_alpha", "mosspod_guard", "tidepup_controller"],
			["flameling_ace", "solarion_alpha", "mosspod_guard", "tidepup_healer", "tidepup_controller"],
			["flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller", "tidepup_healer", "tidepup_controller"],
			["flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller", "tidepup_healer", "tidepup_controller"],
		], {
			"description": "Champion de l'arène de la Halle de Braise — 9 paliers de difficulté.",
			"trainer_name": "Ignis",
			"trainer_title": "Champion de la Halle de Braise",
			"arena": "arena_ember_hall",
			"town": "hearthvale",
			"badge_id": "badge_ember",
			"can_flee": false,
			"intro_text": "Ignis fait crépiter les braziers : « La Halle de Braise ne s'éteint jamais ! »",
		}),
		"league_elite_nyx": _encounter("league_elite_nyx", "Élite Nyx", "league_elite", [
			["tidepup_controller", "mosspod_wild"],
			["tidepup_controller", "mosspod_guard"],
			["tidepup_healer", "flameling_ace", "mosspod_guard"],
			["tidepup_healer", "tidepup_controller", "mosspod_guard", "mosspod_controller"],
			["tidepup_healer", "flameling_ace", "solarion_alpha", "mosspod_guard"],
			["tidepup_healer", "tidepup_controller", "flameling_ace", "solarion_alpha", "mosspod_guard"],
			["tidepup_healer", "tidepup_controller", "flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller"],
			["flameling_scout", "flameling_ace", "solarion_alpha", "mosspod_guard", "tidepup_healer", "tidepup_controller"],
			["flameling_scout", "flameling_ace", "solarion_alpha", "mosspod_guard", "tidepup_healer", "tidepup_controller"],
		], {
			"description": "Première élite de la Ligue, spécialisée dans le contrôle du terrain.",
			"trainer_name": "Nyx",
			"trainer_title": "Élite de la Ligue",
			"can_flee": false,
			"intro_text": "Nyx sourit : « Chaque tuile de ce champ est à moi. »",
		}),
		"league_champion_vayra": _encounter("league_champion_vayra", "Championne de la Ligue Vayra", "league_champion", [
			["flameling_ace", "mosspod_guard"],
			["flameling_ace", "solarion_alpha", "mosspod_guard"],
			["flameling_ace", "solarion_alpha", "tidepup_healer"],
			["flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller"],
			["flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller", "tidepup_healer"],
			["flameling_scout", "flameling_ace", "solarion_alpha", "mosspod_guard", "tidepup_healer"],
			["flameling_scout", "flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller", "tidepup_healer"],
			["flameling_scout", "flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller", "tidepup_controller"],
			["flameling_ace", "solarion_alpha", "mosspod_guard", "mosspod_controller", "tidepup_healer", "tidepup_controller"],
		], {
			"description": "Dernière championne de la Ligue, équipe complète à six créatures.",
			"trainer_name": "Vayra",
			"trainer_title": "Championne de la Ligue",
			"can_flee": false,
			"intro_text": "Vayra s'avance : « Le monde fini de Vaylora t'a mené jusqu'à moi. »",
		}),
	}
	for id in defs:
		pack.set_content_def(D.TYPE_ENCOUNTER, id, defs[id])


static func _seed_arena(pack: VoxelContentPack) -> void:
	pack.set_content_def(D.TYPE_ARENA, "arena_ember_hall", {
		"name": "Halle de Braise",
		"description": "Arène de Braiseval dédiée au champion Ignis.",
		"town": "hearthvale",
		"biome": "verdant_meadow",
		"champion": "champion_ignis",
		"interior_prefab": "arena_ember_hall_interior",
		"interior_marker": "entry",
		"exterior_prefab": "",
		"badge_id": "badge_ember",
		"badge_name": "Badge Braise",
		"theme_color": [0.95, 0.4, 0.2, 1.0],
		"music": "vaylora_ember",
		"order_index": 1,
	})


static func _seed_town(pack: VoxelContentPack) -> void:
	pack.set_content_def(D.TYPE_TOWN, "hearthvale", {
		"name": "Braiseval",
		"description": "Ville de départ : soin complet, réserve de créatures et accès à l'arène de la Halle de Braise.",
		"biome": "verdant_meadow",
		"arena": "arena_ember_hall",
		"prefab": "town_hearthvale_square",
		"spawn_marker": "spawn",
		"heal": true,
		"reserve": true,
		"theme_color": [0.95, 0.65, 0.25, 1.0],
		"music": "vaylora_town",
		"order_index": 1,
		"connections": [],
	})


static func _seed_biomes(pack: VoxelContentPack) -> void:
	pack.set_content_def(D.TYPE_BIOME, "verdant_meadow", {
		"name": "Prairies de Verdant",
		"description": "Prairies tempérées autour de Braiseval, avec quelques bosquets humides.",
		"temperature": 0.35,
		"humidity": 0.55,
		"weather": "clear",
		"surface_voxel": "grass",
		"grass_tint": [0.42, 0.72, 0.35, 1.0],
		"tree_density": 14,
		"strata": [
			{"name": "Humus", "voxel": "grass", "thickness": 1},
			{"name": "Terre", "voxel": "dirt", "thickness": 4},
			{"name": "Socle rocheux", "voxel": "stone", "thickness": 0},
		],
		"height_step": 5,
		"base_height": 8,
		"height_levels": 4,
		"perlin_layers": [
			{"seed_offset": 0, "frequency": 0.015, "octaves": 2, "persistence": 0.5, "lacunarity": 2.0, "weight": 1.0, "offset": 0.0},
			{"seed_offset": 137, "frequency": 0.045, "octaves": 1, "persistence": 0.5, "lacunarity": 2.0, "weight": 0.35, "offset": 0.0},
		],
		"stairs_voxels": ["stairs_stone", "stairs_planks", "stairs_bricks"],
		"slope_voxels": ["slope_stone", "slope_planks", "slope_bricks"],
		"road_blocks": [
			{"voxel": "planks", "weight": 2.0},
			{"voxel": "slab_stone", "weight": 1.0},
			{"voxel": "bricks", "weight": 1.0},
		],
		"road_width": 3,
		"sub_biomes": [
			{
				"id": "meadow_commons",
				"name": "Prairies communes",
				"description": "Rencontres sauvages de base, de jour comme de nuit.",
				"weight": 1.0,
				"min_badges": 0,
				"max_badges": 8,
				"encounter_rate": 18.0,
				"surface_voxel": "grass",
				"wild_encounters": [
					{"encounter": "wild_flameling", "weight": 3.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
					{"encounter": "wild_tidepup", "weight": 2.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
					{"encounter": "wild_mosspod", "weight": 1.0, "min_badges": 0, "max_badges": 8, "time": "night", "weather": "clear"},
				],
				"prefabs": [
					{
						"prefab": "wild_bush_thicket",
						"weight": 1.5,
						"has_wild_bushes": true,
						"bush_marker": "bush",
						"bush_wild_encounters": [
							{"encounter": "wild_flameling", "weight": 3.0, "min_badges": 0, "max_badges": 8},
							{"encounter": "wild_tidepup", "weight": 2.0, "min_badges": 0, "max_badges": 8},
						],
					},
				],
			},
			{
				"id": "meadow_thicket",
				"name": "Bosquets humides",
				"description": "Sous-bois moussus, rencontres orientées Onde et Feuille.",
				"weight": 0.45,
				"min_badges": 1,
				"max_badges": 8,
				"encounter_rate": 24.0,
				"surface_voxel": "moss_stone",
				"wild_encounters": [
					{"encounter": "wild_tidepup", "weight": 2.5, "min_badges": 1, "max_badges": 8, "time": "any", "weather": "rain"},
					{"encounter": "wild_mosspod", "weight": 2.0, "min_badges": 1, "max_badges": 8, "time": "any", "weather": "any"},
				],
				"prefabs": [
					{
						"prefab": "wild_bush_thicket",
						"weight": 1.0,
						"has_wild_bushes": true,
						"bush_marker": "bush",
						"bush_wild_encounters": [
							{"encounter": "wild_tidepup", "weight": 2.5, "min_badges": 1, "max_badges": 8},
							{"encounter": "wild_mosspod", "weight": 1.5, "min_badges": 1, "max_badges": 8},
						],
					},
				],
			},
		],
	})
	pack.set_content_def(D.TYPE_BIOME, "ashen_ridge", {
		"name": "Crête de cendre",
		"description": "Crête sèche et orageuse, plus dangereuse après quelques badges.",
		"temperature": 0.8,
		"humidity": 0.18,
		"weather": "storm",
		"surface_voxel": "sand",
		"grass_tint": [0.72, 0.56, 0.4, 1.0],
		"tree_density": 2,
		"strata": [
			{"name": "Cendre", "voxel": "sand", "thickness": 2},
			{"name": "Roche moussue", "voxel": "moss_stone", "thickness": 3},
			{"name": "Roche profonde", "voxel": "stone", "thickness": 0},
		],
		"height_step": 5,
		"base_height": 10,
		"height_levels": 5,
		"perlin_layers": [
			{"seed_offset": 211, "frequency": 0.018, "octaves": 3, "persistence": 0.55, "lacunarity": 2.0, "weight": 1.0, "offset": 0.0},
			{"seed_offset": 307, "frequency": 0.06, "octaves": 2, "persistence": 0.45, "lacunarity": 2.0, "weight": 0.4, "offset": 0.0},
		],
		"stairs_voxels": ["stairs_bricks", "stairs_stone"],
		"slope_voxels": ["slope_bricks", "slope_stone"],
		"road_blocks": [
			{"voxel": "bricks", "weight": 2.0},
			{"voxel": "slab_stone", "weight": 2.0},
			{"voxel": "stone", "weight": 1.0},
		],
		"road_width": 3,
		"sub_biomes": [
			{
				"id": "cinder_slope",
				"name": "Pentes cendreuses",
				"description": "Pentes sèches accessibles dès deux badges.",
				"weight": 1.0,
				"min_badges": 2,
				"max_badges": 8,
				"encounter_rate": 22.0,
				"surface_voxel": "sand",
				"wild_encounters": [
					{"encounter": "wild_flameling", "weight": 3.0, "min_badges": 2, "max_badges": 8, "time": "any", "weather": "any"},
					{"encounter": "wild_mosspod", "weight": 1.2, "min_badges": 2, "max_badges": 8, "time": "any", "weather": "any"},
				],
				"prefabs": [],
			},
			{
				"id": "ember_scar",
				"name": "Balafre ardente",
				"description": "Zone rare et nocturne réservée aux équipes expérimentées.",
				"weight": 0.5,
				"min_badges": 4,
				"max_badges": 8,
				"encounter_rate": 26.0,
				"surface_voxel": "stone",
				"wild_encounters": [
					{"encounter": "wild_flameling", "weight": 2.0, "min_badges": 4, "max_badges": 8, "time": "night", "weather": "clear"},
					{"encounter": "wild_mosspod", "weight": 1.0, "min_badges": 4, "max_badges": 8, "time": "any", "weather": "any"},
				],
				"prefabs": [],
			},
		],
	})


static func _seed_region(pack: VoxelContentPack) -> void:
	pack.set_content_def(D.TYPE_REGION, "vaylora_heartlands", {
		"name": "Terres de Cœur",
		"description": "Région de départ finie reliant Braiseval, ses prairies, la crête de cendre et la première arène.",
		"start_town": "hearthvale",
		"seed": 2027,
		"order_index": 1,
		"towns": ["hearthvale"],
		"biomes": ["verdant_meadow", "ashen_ridge"],
		"arenas": ["arena_ember_hall"],
		"neighbors": [],
	})
