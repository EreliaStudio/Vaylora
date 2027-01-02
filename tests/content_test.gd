extends SceneTree
## Vaylora content tests: custom content type registration, seed data, cross-reference
## validation for every type, runtime builders, team resolution, wild tables, persistence.

var _passed := 0
var _failed := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[content] ok   ", label)
	else:
		_failed += 1
		print("[content] FAIL ", label)


func _has_error(errors: Array, needle: String) -> bool:
	for error in errors:
		if str(error).contains(needle):
			return true
	return false


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var pack_dir := "user://vaylora_test_pack"
	var prefab_dir := "user://vaylora_test_prefabs"
	VayloraDefs.prefab_dir = prefab_dir
	_remove_tree(pack_dir)
	_remove_tree(prefab_dir)
	var pack := VoxelContentPack.load_or_create(pack_dir, "res://starter_pack")

	# ------------------------------------------------------------------
	# 1. Registration + seed data.
	# ------------------------------------------------------------------
	_check(VayloraContent.install(pack, true), "VayloraContent.install registers types, prefabs and seeds a fresh pack")
	for type_id in VayloraDefs.ALL_TYPES:
		var spec: Dictionary = VayloraDefs.TYPE_SPECS[type_id]
		var schema := pack.get_content_type_schema(type_id)
		_check(pack.has_content_type(type_id) and schema.get("folder", "") == spec["folder"] and schema.get("label", "") == spec["label"] and schema.get("plural", "") == spec["plural"], "type %s registered with folder/labels" % type_id)
	_check(pack.has_content_type("entity"), "framework visual entity catalogue is installed for species visuals")
	_check(not VayloraContent.is_content_empty(pack), "seeded pack is not empty")
	_check(pack.get_content_defs("ability").size() == 10, "10 starter attacks seeded")
	_check(pack.get_content_defs("status").size() == 7 and pack.has_content("status", "ember_instinct") and pack.has_content("status", "tide_ward"), "2 starter passives seeded in the unified passives & statuses content type")
	_check(pack.has_content("status", "burn") and pack.has_content("status", "guard") and pack.has_content("status", "rooted") and pack.has_content("status", "phantom") and pack.has_content("status", "chilled") and VayloraDefs.trait_kind(pack.get_content_def("status", "burn")) == "status" and VayloraDefs.trait_kind(pack.get_content_def("status", "ember_instinct")) == "passive", "5 starter statuses and 2 passives share kind status/passive in the unified content type")
	_check(pack.get_content_defs("species").size() == 4, "4 starter species seeded")
	_check(pack.get_content_defs("ai_profile").size() == 4, "4 starter AI profiles seeded")
	_check(pack.get_content_defs("creature").size() == 10, "10 starter unique creatures seeded")
	_check(pack.get_content_defs("encounter").size() == 7, "7 starter encounters (wild/trainer/champion/league) seeded")
	_check(pack.get_content_defs("arena").size() == 1 and pack.get_content_defs("town").size() == 1, "starter arena and town seeded")
	_check(pack.get_content_defs("biome").size() == 2 and pack.get_content_defs("region").size() == 1, "2 starter biomes and 1 region seeded")
	_check(pack.get_content_defs("entity").size() >= 3, "starter visual entities seeded")
	_check(VayloraDefs.prefab_exists("arena_ember_hall_interior") and VayloraDefs.prefab_exists("town_hearthvale_square") and VayloraDefs.prefab_exists("wild_bush_thicket"), "bundled seed prefabs copied to the prefab directory")
	var bush_prefab := VayloraDefs.load_prefab("wild_bush_thicket")
	var bush_marker_found := false
	for marker in bush_prefab.get("markers", []):
		if marker is Dictionary and str(marker.get("tag", "")) == "bush":
			bush_marker_found = true
	_check(bush_marker_found, "wild bush prefab contains a bush marker for wild encounters")
	_check(FileAccess.file_exists(prefab_dir.path_join("arena_ember_hall_interior.json")), "arena interior prefab file exists on disk")
	_check(pack.validate().is_empty(), "seeded pack validates with zero errors")
	VayloraContent.install(pack, true)
	_check(pack.get_content_defs("species").size() == 4 and pack.get_content_defs("encounter").size() == 7, "re-running install is idempotent (no duplicate seed)")

	# ------------------------------------------------------------------
	# 2. Snapshot / builders / runtime helpers.
	# ------------------------------------------------------------------
	var snapshot := pack.build_snapshot(true)
	var custom: Dictionary = snapshot.get("custom", {})
	_check(custom.has("status") and custom.has("species") and custom.has("encounter") and custom.has("biome") and custom.has("arena") and custom.has("region"), "snapshot exposes every Vaylora custom type under custom")
	var built_attack: Dictionary = pack.build_content("ability", "ember_spit")
	var attack_effects: Array = built_attack.get("effects", [])
	_check(built_attack.get("range_shape", "") == "single" and built_attack.get("line_of_sight", false) == true and built_attack.get("area_shape", "") == "none" and attack_effects.size() == 2, "attack builder normalizes range/LoS/area and effects list")
	_check(int(built_attack.get("precision", 0)) == 14 and int(pack.get_content_def("ability", "strike").get("precision", 0)) == 10 and int(pack.get_content_def("ability", "cinder_lash").get("precision", 0)) == 26, "attack builder exposes the attack precision stat with basic and advanced values")
	_check(not bool(built_attack.get("max_precision", true)) and not bool(pack.build_content("ability", "cinder_lash").get("max_precision", true)) and bool(pack.build_content("ability", "light_pulse").get("max_precision", false)), "attack builder exposes the max_precision never-miss flag with light_pulse seeded as max precision")
	var ember_sources: Array = attack_effects[0].get("sources", [])
	_check(str(attack_effects[0].get("type", "")) == "damage" and str(attack_effects[0].get("timing", "")) == "on_hit" and str(attack_effects[0].get("damage_type", "")) == "magical" and not attack_effects[0].has("accuracy") and not attack_effects[0].has("scaling_stat") and not attack_effects[0].has("power") and not attack_effects[0].has("ratios") and bool(attack_effects[0].get("crit_allowed", false)) and int(attack_effects[0].get("hits", 0)) == 1 and ember_sources.size() == 2 and str(ember_sources[0].get("type", "")) == "flat" and int(ember_sources[0].get("value", 0)) == 30 and str(ember_sources[1].get("type", "")) == "ratio" and str(ember_sources[1].get("stat", "")) == "puissance" and is_equal_approx(float(ember_sources[1].get("value", 0.0)), 1.0), "attack damage effect keeps timing, flat+ratio sources, magical type, crit and hits without hit chance")
	var built_bubble: Dictionary = pack.build_content("ability", "bubble_jet")
	var bubble_sources: Array = built_bubble.get("effects", [])[0].get("sources", [])
	_check(str(built_bubble.get("effects", [])[0].get("damage_type", "")) == "magical" and bubble_sources.size() == 3 and str(bubble_sources[0].get("type", "")) == "flat" and int(bubble_sources[0].get("value", 0)) == 24 and str(bubble_sources[1].get("stat", "")) == "puissance" and is_equal_approx(float(bubble_sources[1].get("value", 0.0)), 0.8) and str(bubble_sources[2].get("stat", "")) == "force" and is_equal_approx(float(bubble_sources[2].get("value", 0.0)), 0.3), "attack builder keeps flat and multiple stat ratio sources on a damage effect")
	_check(str(attack_effects[1].get("type", "")) == "status" and str(attack_effects[1].get("status_id", "")) == "burn" and int(attack_effects[1].get("duration", 0)) == 2 and not attack_effects[1].has("chance"), "attack status effect keeps status and duration with no application chance")
	_check(pack.get_content_def("ability", "cinder_lash").get("range_shape", "") == "cone" and pack.get_content_def("ability", "light_pulse").get("range_shape", "") == "line" and pack.get_content_def("ability", "mend_aura").get("area_shape", "") == "circle", "starter attacks expose varied range shapes and area of effect")
	var built_passive: Dictionary = pack.build_content("status", "ember_instinct")
	var passive_effects: Array = built_passive.get("effects", [])
	_check(passive_effects.size() == 1 and str(passive_effects[0].get("timing", "")) == "on_damage_dealt" and str(passive_effects[0].get("type", "")) == "buff" and str(passive_effects[0].get("stat", "")) == "mp" and str(built_passive.get("kind", "")) == "passive" and bool(built_passive.get("permanent", false)) and str(built_passive.get("duration_unit", "")) == "infinite" and int(built_passive.get("default_duration", -1)) == 0 and not bool(built_passive.get("cleansable", true)) and not built_passive.has("cooldown") and str(built_passive.get("name_key", "")) == "content.status.ember_instinct.name" and VayloraTranslations.translate(pack, built_passive.get("name_key", ""), "fr") == "Instinct de braise" and VayloraTranslations.translate(pack, built_passive.get("name_key", ""), "en") == "Ember Instinct" and not built_passive.has("name") and not built_passive.has("descriptions"), "unified builder normalizes passive kind with infinite duration, name key, never-cleanable and no cooldown")
	var built_tide_ward: Dictionary = pack.build_content("status", "tide_ward")
	_check(str(passive_effects[0].get("target", "")) == "self" and str(built_tide_ward.get("effects", [])[0].get("target", "")) == "trigger_target" and not (built_attack.get("effects", [])[0] as Dictionary).has("target"), "unified builder normalizes effect targets (self / trigger target) while attacks stay target-agnostic")
	_check(str(VayloraDefs.render_description(built_tide_ward, "fr", true, {}, pack.translations)).contains("(sur la cible du déclencheur)") and str(VayloraDefs.render_description(built_tide_ward, "en", true, {}, pack.translations)).contains("(on the trigger target)") and not str(VayloraDefs.render_description(built_passive, "fr", true, {}, pack.translations)).contains("(sur le porteur)"), "passive descriptions mention non-self effect targets in FR/EN")
	var formula_fr := VayloraDefs.render_description(built_attack, "fr", true, {}, pack.translations)
	var formula_en := VayloraDefs.render_description(built_attack, "en", true, {}, pack.translations)
	_check(formula_fr == "À l'impact : inflige (30 + 1 × Puissance) dégâts magiques, puis applique Brûlure pendant 2 tours." and formula_en == "On hit: deals (30 + 1 × Power) magical damage, then applies Burn for 2 turns." and not built_attack.has("description") and not built_attack.has("descriptions") and not built_attack.has("description_formats") and not built_attack.has("description_params") and not formula_fr.contains("chance"), "attack builder stores no localized description text; descriptions render from effects + translation catalog keys in FR/EN without RNG chance")
	_check(FileAccess.file_exists(pack_dir.path_join("locales/fr.json")) and FileAccess.file_exists(pack_dir.path_join("locales/en.json")) and pack.translations.has_key("effect.damage") and pack.translations.get_text("effect.damage", "fr") == "inflige {0} dégâts {1}" and pack.translations.get_text("effect.damage", "en") == "deals {0} {1} damage" and VayloraTranslations.translate(pack, "description.sentence", "fr", ["À l'impact", "inflige {0} dégâts {1}"]) == "À l'impact : inflige {0} dégâts {1}.", "pack locale files hold std::format-style translation templates with positional placeholders {0}, {1}")
	_check(VayloraTranslations.translate(pack, "content.ability.ember_spit.name", "fr") == "Crachat de braise" and VayloraTranslations.translate(pack, "content.status.burn.name", "fr") == "Brûlure" and VayloraTranslations.translate(pack, "content.status.burn.name", "en") == "Burn" and pack.get_content_def("ability", "ember_spit").get("name_key", "") == "content.ability.ember_spit.name" and not pack.get_content_def("ability", "ember_spit").has("name"), "content definitions store translation keys while fr/en.json hold the translations")
	_check(VayloraDefs.render_description(built_bubble, "fr", true, {}, pack.translations).begins_with("À l'impact : inflige (24 + 0,8 × Puissance + 0,3 × Force)") and VayloraDefs.render_description(built_bubble, "en", true, {}, pack.translations).begins_with("On hit: deals (24 + 0.8 × Power + 0.3 × Force)"), "formula coefficients use decimal multipliers with locale separators")
	var real_value_fr := VayloraDefs.render_description(built_attack, "fr", false, {"puissance": 24, "force": 18}, pack.translations)
	var real_value_en := VayloraDefs.render_description(built_attack, "en", false, {"puissance": 24, "force": 18}, pack.translations)
	_check(real_value_fr == "À l'impact : inflige 54 dégâts magiques, puis applique Brûlure pendant 2 tours." and real_value_en == "On hit: deals 54 magical damage, then applies Burn for 2 turns.", "render_description computes real damage values from caster stats while formula mode shows the formula")
	var real_bubble := VayloraDefs.render_description(built_bubble, "fr", false, {"puissance": 24, "force": 22}, pack.translations)
	_check(real_bubble.begins_with("À l'impact : inflige 50 dégâts magiques"), "render_description sums multiple stat ratios with rounding (24 + 80% of 24 + 30% of 22 = 50)")
	var built_mend: Dictionary = pack.build_content("ability", "mend_aura")
	_check(VayloraDefs.render_description(built_mend, "fr", false, {"puissance": 24}, pack.translations) == "À l'impact : soigne 40 PV." and VayloraDefs.render_description(built_mend, "en", false, {"puissance": 24}, pack.translations) == "On hit: restores 40 HP.", "heal real values use base + Puissance ratio from caster stats")
	var built_bulwark: Dictionary = pack.build_content("ability", "bulwark")
	_check(VayloraDefs.render_description(built_bulwark, "fr", false, {"force": 22, "puissance": 24}, pack.translations) == "À l'impact : accorde un bouclier de 24 points pendant 2 tours, puis applique Garde pendant 2 tours.", "shield real values with empty ratios keep base power")
	_check(VayloraDefs.attack_hits(6, 10, 15) and not VayloraDefs.attack_hits(6, 10, 16) and VayloraDefs.attack_hits(8, 26, 30) and not VayloraDefs.attack_hits(8, 26, 34) and not VayloraDefs.attack_hits(0, 0, 0), "deterministic hit rule: creature precision + attack precision must be strictly greater than target esquive (equality is dodged)")
	_check(VayloraDefs.attack_hits(0, 0, 999, true) and not VayloraDefs.attack_hits(0, 0, 0, false, true) and not VayloraDefs.attack_hits(6, 10, 15, true, true) and not VayloraDefs.attack_hits(999, 999, 0, true, true), "max-precision attacks ignore Esquive while guaranteed-evasion (phantom) targets dodge every attack including max precision")
	var built_burn: Dictionary = pack.build_content("status", "burn")
	var burn_sources: Array = built_burn["effects"][0].get("sources", [])
	_check(str(built_burn.get("kind", "")) == "status" and not bool(built_burn.get("permanent", true)) and str(built_burn.get("name_key", "")) == "content.status.burn.name" and not built_burn.has("description_key") and not built_burn.has("color") and VayloraTranslations.translate(pack, built_burn.get("name_key", ""), "en") == "Burn" and int(built_burn.get("default_duration", 0)) == 2 and str(built_burn.get("duration_unit", "")) == "turns" and str(built_burn.get("tick_phase", "")) == "turn_end" and bool(built_burn.get("cleansable", false)) and (built_burn.get("effects", []) as Array).size() == 1 and str(built_burn["effects"][0].get("target", "")) == "self" and str(built_burn["effects"][0].get("damage_type", "")) == "magical" and burn_sources.size() == 1 and str(burn_sources[0].get("type", "")) == "flat" and int(burn_sources[0].get("value", 0)) == 8 and VayloraDefs.render_description(built_burn, "fr", true, {}, pack.translations) == "À la fin du tour : inflige 8 dégâts magiques (sans critique)." and VayloraDefs.render_description(built_burn, "en", true, {}, pack.translations) == "At turn end: deals 8 magical damage (no crits).", "unified builder normalizes status kind, auto description from effects, mechanics, duration unit, effect target and sources")
	var built_rooted: Dictionary = pack.build_content("status", "rooted")
	_check(bool(built_rooted.get("restrictions", {}).get("prevents_move", false)) and not bool(built_rooted.get("restrictions", {}).get("prevents_action", true)) and (built_rooted.get("effects", []) as Array).is_empty(), "status builder exposes restriction flags")
	var built_phantom: Dictionary = pack.build_content("status", "phantom")
	_check(str(built_phantom.get("name_key", "")) == "content.status.phantom.name" and VayloraTranslations.translate(pack, built_phantom.get("name_key", ""), "fr") == "Fantomatique" and VayloraTranslations.translate(pack, built_phantom.get("name_key", ""), "en") == "Phantom" and bool(built_phantom.get("restrictions", {}).get("guaranteed_evasion", false)) and not bool(built_phantom.get("restrictions", {}).get("prevents_move", true)) and not bool(built_phantom.get("restrictions", {}).get("prevents_action", true)) and (built_phantom.get("effects", []) as Array).is_empty() and VayloraDefs.render_description(built_phantom, "fr", true, {}, pack.translations) == "Esquive garantie (esquive toutes les attaques)." and VayloraDefs.render_description(built_phantom, "en", true, {}, pack.translations) == "Guaranteed evasion (dodges every attack).", "phantom status exposes guaranteed_evasion and renders its translated restriction description")
	pack.set_content_def("status", "test_seconds_status", {
		"kind": "status",
		"name_key": "content.status.test_seconds.name",
		"duration_unit": "seconds", "default_duration": 12.5, "stacking": "refresh", "max_stacks": 1,
		"tick_phase": "turn_end", "cleansable": true, "icon": "",
		"restrictions": {"prevents_move": false, "prevents_action": false, "guaranteed_evasion": false},
		"effects": [
			{"timing": "before_attack_received", "type": "shield", "sources": [{"type": "flat", "value": 10}], "duration": 2.5, "duration_unit": "seconds"},
		],
	})
	var built_seconds_status: Dictionary = pack.build_content("status", "test_seconds_status")
	_check(pack.validate_content_entry("status", "test_seconds_status").is_empty() and str(built_seconds_status.get("duration_unit", "")) == "seconds" and is_equal_approx(float(built_seconds_status.get("default_duration", 0.0)), 12.5) and str(built_seconds_status["effects"][0].get("timing", "")) == "before_attack_received" and is_equal_approx(float(built_seconds_status["effects"][0].get("duration", 0.0)), 2.5) and str(built_seconds_status["effects"][0].get("duration_unit", "")) == "seconds" and VayloraDefs.is_choice(VayloraDefs.TRAIT_EFFECT_TIMING_CHOICES, "before_attack_received"), "status builder accepts seconds duration, before-attack timing, effect targets and timed effect units")
	pack.delete_content("status", "test_seconds_status")
	pack.set_content_def("ability", "test_seconds_attack", {
		"name_key": "content.ability.test_seconds.name", "target_type": "enemy", "precision": 10, "range_shape": "single",
		"area_shape": "none", "area_radius": 0, "ap_cost": 1, "range_min": 0, "range_max": 2,
		"line_of_sight": false, "cooldown": 0,
		"effects": [
			{"timing": "on_hit", "type": "status", "status_id": "burn", "duration": 2.5, "duration_unit": "seconds"},
			{"timing": "on_hit", "type": "shield", "sources": [{"type": "flat", "value": 10}], "duration": 1, "duration_unit": "seconds"},
			{"timing": "on_hit", "type": "buff", "stat": "force", "modifier": 2.0, "duration": 3, "duration_unit": "turns"},
		],
	})
	var built_seconds_attack: Dictionary = pack.build_content("ability", "test_seconds_attack")
	_check(pack.validate_content_entry("ability", "test_seconds_attack").is_empty() and is_equal_approx(float(built_seconds_attack["effects"][0].get("duration", 0.0)), 2.5) and str(built_seconds_attack["effects"][0].get("duration_unit", "")) == "seconds" and str(built_seconds_attack["effects"][1].get("duration_unit", "")) == "seconds" and str(built_seconds_attack["effects"][2].get("duration_unit", "")) == "turns" and int(built_seconds_attack["effects"][2].get("duration", 0)) == 3 and VayloraDefs.render_description(built_seconds_attack, "fr", true, {}, pack.translations) == "À l'impact : applique Brûlure pendant 2,5 secondes, accorde un bouclier de 10 points pendant 1 seconde, puis accorde +2 Force pendant 3 tours." and VayloraDefs.render_description(built_seconds_attack, "en", true, {}, pack.translations) == "On hit: applies Burn for 2.5 seconds, grants a 10-point shield for 1 second, then grants +2 Force for 3 turns.", "attack builder and fr/en descriptions support seconds and turns duration units on timed effects")
	pack.delete_content("ability", "test_seconds_attack")
	_check(VayloraDefs.render_description(built_passive, "fr", true, {}, pack.translations) == "Après avoir infligé des dégâts : accorde +1 MP pendant 1 tour." and VayloraDefs.render_description(built_passive, "en", true, {}, pack.translations) == "After dealing damage: grants +1 MP for 1 turn.", "passive builder generates natural fr/en automatic descriptions from catalog keys")
	_check(VayloraDefs.render_description(built_passive, "fr", false, {}, pack.translations) == VayloraDefs.render_description(built_passive, "fr", true, {}, pack.translations) and not built_passive.has("description_formats") and not built_passive.has("description_params"), "passive descriptions render fixed effect values identically in formula and real modes without stored format params")
	var all_effect_summary := VayloraDefs.describe_effects([
		{"timing": "on_hit", "type": "heal", "sources": [{"type": "flat", "value": 28}, {"type": "ratio", "value": 0.5, "stat": "puissance"}]},
		{"timing": "on_hit", "type": "gauge", "seconds": 1.5, "percent": 25.0},
		{"timing": "on_hit", "type": "shield", "sources": [{"type": "flat", "value": 24}, {"type": "ratio", "value": 0.5, "stat": "force"}], "duration": 2},
		{"timing": "on_hit", "type": "debuff", "stat": "defense", "modifier": -2.0, "duration": 2},
		{"timing": "on_hit", "type": "push", "distance": 2},
		{"timing": "on_hit", "type": "pull", "distance": 1},
		{"timing": "on_hit", "type": "swap"},
		{"timing": "on_hit", "type": "remove_status", "status_id": "burn", "duration": 2},
	], "on_hit")
	_check(all_effect_summary == "À l'impact : soigne (28 + 0,5 × Puissance) PV, accélère la jauge de readiness de 1,5 s et 25 %, accorde un bouclier de (24 + 0,5 × Force) points pendant 2 tours, réduit la Défense de 2 pendant 2 tours, repousse la cible de 2 tuiles, attire la cible de 1 tuile, échange sa position avec celle de la cible, puis retire Brûlure pendant 2 tours.", "natural French effect description covers every effect type and ordered grouping")
	var all_effect_summary_en := VayloraDefs.describe_effects([
		{"timing": "on_hit", "type": "heal", "sources": [{"type": "flat", "value": 28}, {"type": "ratio", "value": 0.5, "stat": "puissance"}]},
		{"timing": "on_hit", "type": "gauge", "seconds": 1.5, "percent": 25.0},
		{"timing": "on_hit", "type": "shield", "sources": [{"type": "flat", "value": 24}, {"type": "ratio", "value": 0.5, "stat": "force"}], "duration": 2},
		{"timing": "on_hit", "type": "debuff", "stat": "defense", "modifier": -2.0, "duration": 2},
		{"timing": "on_hit", "type": "push", "distance": 2},
		{"timing": "on_hit", "type": "pull", "distance": 1},
		{"timing": "on_hit", "type": "swap"},
		{"timing": "on_hit", "type": "remove_status", "status_id": "burn", "duration": 2},
	], "on_hit", "en")
	_check(all_effect_summary_en == "On hit: restores (28 + 0.5 × Power) HP, speeds up the readiness gauge by 1.5 s and 25%, grants a (24 + 0.5 × Force)-point shield for 2 turns, reduces Defense by 2 for 2 turns, pushes the target 2 tiles away, pulls the target 1 tile closer, swaps positions with the target, then removes Burn for 2 turns.", "natural English effect description covers every effect type")
	_check(VayloraDefs.describe_effect({"type": "buff", "stat": "crit_chance", "modifier": 5.0, "duration": 2}, "fr") == "accorde +5 % de Chance de critique pendant 2 tours" and VayloraDefs.describe_effect({"type": "debuff", "stat": "crit_chance", "modifier": -3.0, "duration": 1}, "en") == "reduces Crit Chance by 3% for 1 turn", "crit chance stat buffs/debuffs use percent wording in fr/en")
	_check(VayloraDefs.describe_effect({"type": "buff", "stat": "precision", "modifier": 5.0, "duration": 2}, "fr") == "accorde +5 Précision pendant 2 tours" and VayloraDefs.describe_effect({"type": "debuff", "stat": "esquive", "modifier": -3.0, "duration": 1}, "en") == "reduces Evasion by 3 for 1 turn", "evasion/precision stat buffs/debuffs are localized in fr/en")
	_check(VayloraDefs.describe_effects([{"timing": "on_hit", "type": "damage", "sources": [{"type": "flat", "value": 12}, {"type": "ratio", "value": 0.5, "stat": "force"}], "damage_type": "physical", "crit_allowed": true, "hits": 2}, {"timing": "on_hit", "type": "damage", "sources": [{"type": "flat", "value": 5}], "damage_type": "magical", "crit_allowed": false, "hits": 1}], "on_hit", "fr") == "À l'impact : inflige (12 + 0,5 × Force) dégâts physiques (en 2 coups), puis inflige 5 dégâts magiques (sans critique).", "damage descriptions combine flat/ratio sources, hits and crit flags in order")
	_check(VayloraDefs.describe_effects([]) == "Aucun effet." and VayloraDefs.describe_effects([], "on_hit", "en") == "No effects." and VayloraDefs.describe_effects([{"timing": "on_hit", "type": "gauge", "seconds": -1.5, "percent": -20.0}], "on_hit", "fr") == "À l'impact : retarde la jauge de readiness de 1,5 s et 20 %." and VayloraDefs.describe_effects([{"timing": "on_hit", "type": "gauge", "seconds": 1.0, "percent": -10.0}], "on_hit", "fr") == "À l'impact : modifie la jauge de readiness (+1 s, -10 %)." and VayloraDefs.locale_label("en") == "English" and VayloraDefs.describe_effects([{"timing": "on_hit", "type": "status", "status_id": "custom", "duration": 2}], "on_hit", "en", {"en": {"custom": "Custom Label"}}) == "On hit: applies Custom Label for 2 turns.", "effect descriptions handle empty lists, mixed gauge signs, custom status labels and localized labels")
	var manual_attack_def: Dictionary = pack.get_content_def("ability", "ember_spit").duplicate(true)
	manual_attack_def["description_key"] = "content.ability.manual_test.description"
	pack.set_content_def("ability", "desc_test", manual_attack_def)
	var built_manual: Dictionary = pack.build_content("ability", "desc_test")
	_check(VayloraDefs.render_description(built_manual, "fr", true, {}, pack.translations) == VayloraDefs.describe_effects(built_manual.get("effects", []), "on_hit", "fr", {}, pack.translations) and not built_manual.has("description_key") and not built_manual.has("description") and not str(VayloraDefs.render_description(built_manual, "fr", true, {}, pack.translations)).contains("manuelle"), "builder ignores stored manual attack descriptions/keys and renders from effects")
	manual_attack_def = pack.get_content_def("status", "tide_ward").duplicate(true)
	manual_attack_def["description_key"] = "content.status.manual_passive.description"
	pack.set_content_def("status", "desc_test", manual_attack_def)
	var built_manual_passive: Dictionary = pack.build_content("status", "desc_test")
	_check(VayloraDefs.render_description(built_manual_passive, "fr", true, {}, pack.translations) == VayloraDefs.describe_effects(built_manual_passive.get("effects", []), "on_turn_start", "fr", {}, pack.translations) and not built_manual_passive.has("description_key") and not built_manual_passive.has("description"), "unified builder ignores stored manual passive description keys and renders from effects")
	var manual_status_def: Dictionary = pack.get_content_def("status", "burn").duplicate(true)
	manual_status_def["description_key"] = "content.status.manual_status.description"
	pack.set_content_def("status", "status_desc_test", manual_status_def)
	var built_manual_status: Dictionary = pack.build_content("status", "status_desc_test")
	_check(VayloraDefs.render_description(built_manual_status, "fr", true, {}, pack.translations) == VayloraDefs.describe_effects(built_manual_status.get("effects", []), "on_apply", "fr", {}, pack.translations) and VayloraDefs.render_description(built_manual_status, "fr", true, {}, pack.translations) == "À la fin du tour : inflige 8 dégâts magiques (sans critique)." and VayloraDefs.render_description(manual_status_def, "en", true, {}, pack.translations) == "At turn end: deals 8 magical damage (no crits)." and not built_manual_status.has("description_key"), "status descriptions are generated from effects + translations and ignore legacy manual description keys")
	pack.delete_content("status", "status_desc_test")
	pack.delete_content("ability", "desc_test")
	pack.delete_content("status", "desc_test")
	var built_species: Dictionary = custom["species"].get("flameling", {})
	_check(built_species.get("base_stats", {}).get("readiness_seconds", 0.0) == 4.2 and built_species.get("feat_index", {}).has("ember_heart"), "species builder resolves base stats and feat index")
	var root_rewards: Array = built_species.get("feat_index", {}).get("root", {}).get("rewards", [])
	_check(root_rewards.size() == 1 and str(root_rewards[0].get("type", "")) == "ability" and str(root_rewards[0].get("ability", "")) == "ember_spit", "root feat rewards include the species base attack")
	var flameling_ace: Dictionary = pack.build_content("creature", "flameling_ace")
	var built_flameling: Dictionary = pack.build_content("species", "flameling")
	_check(built_flameling.get("base_stats", {}).get("force", 0) == 22 and built_flameling.get("base_stats", {}).get("puissance", 0) == 24 and built_flameling.get("base_stats", {}).get("resistance", 0) == 10 and built_flameling.get("base_stats", {}).get("esquive", 0) == 10 and built_flameling.get("base_stats", {}).get("precision", 0) == 6 and built_flameling.get("base_stats", {}).get("crit_chance", 0.0) == 8.0 and not built_flameling.has("element"), "species builder exposes Force/Puissance/Défense/Résistance/Esquive/Précision and crit chance in percent without element")
	_check(flameling_ace.get("effective_stats", {}).get("hp", 0) == 90 and flameling_ace.get("effective_stats", {}).get("force", 0) == 27 and flameling_ace.get("effective_stats", {}).get("defense", 0) == 13 and flameling_ace.get("effective_stats", {}).get("puissance", 0) == 24 and flameling_ace.get("effective_stats", {}).get("resistance", 0) == 10 and flameling_ace.get("effective_stats", {}).get("esquive", 0) == 10 and flameling_ace.get("effective_stats", {}).get("precision", 0) == 6 and flameling_ace.get("effective_stats", {}).get("crit_chance", 0.0) == 8.0, "creature builder merges species stats + modifiers + multiple feat stat rewards")
	_check(flameling_ace.get("effective_stats", {}).get("ap", 0) == 4 and flameling_ace.get("abilities", []).has("ember_spit") and flameling_ace.get("passives", []).has("ember_instinct"), "creature builder resolves AP modifier, granted attacks and passives")
	_check((pack.build_content("creature", "flameling_wild").get("forms", []) as Array).is_empty(), "creature builder exposes form rewards list")
	var tidepup_healer: Dictionary = pack.build_content("creature", "tidepup_healer")
	_check(tidepup_healer.get("abilities", []).has("mend_aura") and tidepup_healer.get("abilities", []).has("bubble_jet"), "unlocked ability feat nodes add abilities to the creature")
	_check(is_equal_approx(float(tidepup_healer.get("effective_stats", {}).get("readiness_seconds", 0.0)), 3.4), "unlocked readiness feat node modifies readiness duration")
	var report: Dictionary = pack.build_content("ai_profile", "controller")
	_check(report.get("ability_rules", []).size() == 4 and report.get("readiness_behavior", "") == "delay_enemies", "AI builder returns normalized ability rules")
	var champion: Dictionary = pack.build_content("encounter", "champion_ignis")
	_check(champion.get("team_sizes", []) == [2, 3, 3, 3, 4, 4, 5, 6, 6], "champion builder normalizes the 9 teams")
	_check(champion.get("teams_for_badges", []).size() == 9 and (champion.get("teams_for_badges", [])[0] as Array) == ["flameling_scout", "mosspod_wild"], "champion builder resolves per-badge teams")
	_check(VayloraDefs.team_for_badges(champion, 8).size() == 6, "team_for_badges selects the 9th tier at 8 badges")
	_check(VayloraDefs.team_for_badges(champion, 99).size() == 6, "team_for_badges clamps badges above 8 to the 9th tier")
	var wild_encounter: Dictionary = pack.get_content_def("encounter", "wild_flameling")
	_check(VayloraDefs.team_for_badges(wild_encounter, 0) == ["flameling_wild"] and VayloraDefs.team_for_badges(wild_encounter, 8) == ["flameling_wild"], "wild encounter reuses the base team for any badge count via fallback")
	var fallback_teams := {"teams": [{"creatures": ["a"]}, {"creatures": []}, {"creatures": ["c"]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}]}
	_check(VayloraDefs.team_for_badges(fallback_teams, 1) == ["a"] and VayloraDefs.team_for_badges(fallback_teams, 2) == ["c"] and VayloraDefs.team_for_badges(fallback_teams, 8) == ["c"], "empty tiers fall back to the nearest lower authored tier")
	var arena_built: Dictionary = pack.build_content("arena", "arena_ember_hall")
	_check(bool(arena_built.get("prefab_ok", false)) and int(arena_built.get("prefab_blocks", 0)) > 100 and (arena_built.get("prefab_markers", []) as Array).size() == 4, "arena builder embeds prefab summary (blocks/markers)")
	_check(arena_built.get("prefab_bounds", {}).has("min") and arena_built.get("prefab_bounds", {}).has("max"), "arena builder computes prefab bounds")
	var biome_built: Dictionary = pack.build_content("biome", "verdant_meadow")
	_check(biome_built.get("sub_biome_count", 0) == 2 and biome_built.get("wild_encounter_count", 0) == 5, "biome builder aggregates sub-biomes and wild encounters")
	_check(biome_built.get("height_step", 0) == 5 and biome_built.get("level_heights", []) == [8, 13, 18, 23], "biome builder resolves 5-voxel height tiers [8, 13, 18, 23]")
	_check((biome_built.get("strata", []) as Array).size() == 3 and bool(biome_built["strata"][2].get("infinite", false)) and int(biome_built.get("strata_finite_depth", 0)) == 5, "biome builder normalizes geological strata and finite depth")
	_check((biome_built.get("perlin_layers", []) as Array).size() == 2 and (biome_built.get("stairs_voxels", []) as Array).size() == 3 and (biome_built.get("slope_voxels", []) as Array).size() == 3, "biome builder keeps Perlin layers, stairs and slope voxels")
	_check((biome_built.get("road_blocks", []) as Array).size() == 3 and is_equal_approx(float(biome_built.get("total_road_weight", 0.0)), 4.0) and int(biome_built.get("road_width", 0)) == 3, "biome builder aggregates weighted road blocks")
	var meadow_commons_built: Dictionary = biome_built["sub_biomes"][0]
	_check((meadow_commons_built.get("prefabs", []) as Array).size() == 1 and bool(meadow_commons_built["prefabs"][0].get("has_wild_bushes", false)) and bool(meadow_commons_built["prefabs"][0].get("bush_marker_found", false)) and (meadow_commons_built["prefabs"][0].get("bush_wild_encounters", []) as Array).size() == 2, "sub-biome builder resolves prefabs, bush marker and bush wild encounters")
	_check(not biome_built.has("prefabs") and (biome_built["sub_biomes"][1].get("prefabs", []) as Array).size() == 1, "prefabs live only on sub-biomes")
	var sample_level := VayloraContent.sample_biome_level(biome_built, 12.0, 34.0, 2027)
	_check(sample_level == VayloraContent.sample_biome_level(biome_built, 12.0, 34.0, 2027) and sample_level >= 0 and sample_level < 4, "biome Perlin level sampling is deterministic and bounded")
	var grid_levels := VayloraContent.sample_biome_level_grid(biome_built, 56, 22, 4.0, 0.0, 0.0, 2027)
	var distinct_levels: Dictionary = {}
	var heights_match := true
	var allowed_heights: Array = biome_built.get("level_heights", [])
	for row in grid_levels:
		for level_value in row:
			distinct_levels[int(level_value)] = true
			if not allowed_heights.has(int(biome_built.get("base_height", 8)) + int(level_value) * int(biome_built.get("height_step", 5))):
				heights_match = false
	_check(distinct_levels.size() >= 2 and heights_match, "height grid produces multiple 5-voxel tiers and only authored heights")
	_check(VayloraContent.choose_level_transition(biome_built, 0, 0).get("kind", "") == "flat" and VayloraContent.choose_level_transition(biome_built, 0, 1, 0).get("kind", "") == "slope" and VayloraContent.choose_level_transition(biome_built, 0, 1, 1).get("kind", "") == "stairs" and int(VayloraContent.choose_level_transition(biome_built, 0, 2, 1).get("rise", 0)) == 10, "level transition helper picks slopes/stairs with height rise")
	_check(VayloraContent.bush_prefabs_for(meadow_commons_built, 3).size() == 1 and (VayloraContent.bush_prefabs_for(meadow_commons_built, 3)[0].get("bush_wild_encounters", []) as Array).size() == 2, "bush_prefabs_for exposes wild-bush prefabs and encounters")
	var town_built: Dictionary = pack.build_content("town", "hearthvale")
	_check(str(town_built.get("biome_name_key", "")) == "content.biome.verdant_meadow.name" and VayloraTranslations.translate(pack, town_built.get("biome_name_key", ""), "fr") == "Prairies de Verdant" and VayloraTranslations.translate(pack, town_built.get("arena_name_key", ""), "fr") == "Halle de Braise" and bool(town_built.get("prefab_ok", false)), "town builder resolves biome/arena name keys and prefab")
	var region_built: Dictionary = pack.build_content("region", "vaylora_heartlands")
	_check(str(region_built.get("start_town_name_key", "")) == "content.town.hearthvale.name" and VayloraTranslations.translate(pack, region_built.get("start_town_name_key", ""), "fr") == "Braiseval" and (region_built.get("towns", []) as Array).size() == 1, "region builder resolves start town key and lists")
	var verdant: Dictionary = pack.get_content_def("biome", "verdant_meadow")
	var day_entries := VayloraContent.wild_entries_for(verdant, 0, "day", "clear")
	_check(day_entries.size() == 2 and day_entries[0].get("sub_biome", "") == "meadow_commons", "wild_entries_for filters by time/weather/badges (day clear -> 2 entries)")
	var night_entries := VayloraContent.wild_entries_for(verdant, 0, "night", "clear")
	_check(night_entries.size() == 3 and night_entries[2].get("encounter", "") == "wild_mosspod", "wild_entries_for includes night-only entries at night")
	var rain_entries := VayloraContent.wild_entries_for(verdant, 1, "day", "rain")
	_check(rain_entries.size() == 4 and rain_entries[2].get("sub_biome", "") == "meadow_thicket" and rain_entries[3].get("encounter", "") == "wild_mosspod", "wild_entries_for unlocks sub-biomes by badge count and weather")
	var region_entries := VayloraContent.wild_entries_for(verdant, 8, "night", "clear")
	_check(region_entries.size() == 4, "wild_entries_for combines all sub-biome entries at high badges")

	# ------------------------------------------------------------------
	# 3. Save / reload / hash / zip.
	# ------------------------------------------------------------------
	pack.save()
	_check(FileAccess.file_exists(pack_dir.path_join("species/flameling.json")) and FileAccess.file_exists(pack_dir.path_join("encounters/champion_ignis.json")) and FileAccess.file_exists(pack_dir.path_join("biomes/verdant_meadow.json")), "pack.save writes Vaylora JSON in custom folders")
	var hash_before := pack.content_hash()
	pack.set_content_def("town", "hearthvale_test_hash", {"name_key": "test.key.name", "heal": true, "reserve": true, "connections": [], "theme_color": [1, 1, 1, 1], "order_index": 1})
	pack.save()
	var hash_after := pack.content_hash()
	_check(hash_before != hash_after and hash_after.length() == 64, "Vaylora definitions participate in the pack content hash")
	pack.delete_content("town", "hearthvale_test_hash")
	pack.save()
	var zip_path := "user://vaylora_test_pack.zip"
	_check(pack.export_zip(zip_path), "pack export_zip succeeds with Vaylora content")
	var reader := ZIPReader.new()
	var zip_open := reader.open(zip_path) == OK
	var zip_files: PackedStringArray = reader.get_files() if zip_open else PackedStringArray()
	_check(zip_open and zip_files.has("species/flameling.json") and zip_files.has("biomes/verdant_meadow.json") and zip_files.has("encounters/champion_ignis.json"), "exported zip contains Vaylora custom folders")
	if zip_open:
		reader.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(zip_path))
	var reloaded := VoxelContentPack.new()
	reloaded.load_dir(pack_dir)
	_check(reloaded.get_content_defs("species").is_empty(), "custom folders are ignored until the types are registered")
	VayloraContent.ensure_types(reloaded)
	var reload_errors := reloaded.validate()
	_check(reload_errors.is_empty() and reloaded.get_content_defs("species").size() == 4 and reloaded.get_content_defs("status").size() == 7 and reloaded.has_content("status", "burn") and reloaded.has_content("status", "phantom") and reloaded.has_content("status", "ember_instinct") and reloaded.has_content("status", "tide_ward"), "reloaded pack validates after registering types and keeps passives & statuses")
	_check(bool(reloaded.get_content_def("status", "phantom").get("restrictions", {}).get("guaranteed_evasion", false)) and bool(reloaded.get_content_def("ability", "light_pulse").get("max_precision", false)), "phantom guaranteed evasion and max-precision attack survive save/reload")
	var reloaded_biome: Dictionary = reloaded.get_content_def("biome", "verdant_meadow")
	_check((reloaded_biome.get("sub_biomes", []) as Array).size() == 2 and (reloaded_biome["sub_biomes"][1]["wild_encounters"] as Array).size() == 2, "nested sub-biomes and wild tables survive save/reload")
	_check((reloaded.get_content_def("encounter", "champion_ignis").get("teams", []) as Array).size() == 9, "9-team encounter data survives save/reload")
	_check(str(reloaded.get_content_def("status", "tide_ward")["effects"][0].get("target", "")) == "trigger_target" and VayloraDefs.trait_kind(reloaded.get_content_def("status", "tide_ward")) == "passive" and str(reloaded.get_content_def("ability", "ember_spit")["effects"][0].get("type", "")) == "damage", "unified passive targets/kind and attack effects survive save/reload")

	# Empty pack: ensure_types only, no seed.
	var empty_dir := "user://vaylora_test_empty"
	_remove_tree(empty_dir)
	var prefab_empty := "user://vaylora_test_prefabs_empty"
	_remove_tree(prefab_empty)
	VayloraDefs.prefab_dir = prefab_empty
	var empty_pack := VoxelContentPack.load_or_create(empty_dir, "res://starter_pack")
	VayloraContent.ensure_types(empty_pack)
	_check(VayloraContent.is_content_empty(empty_pack) and empty_pack.validate().is_empty(), "ensure_types alone leaves the pack empty and valid")
	empty_pack.set_content_def("ability", "x", {"name_key": "test.key.name"})
	_check(not empty_pack.validate_content_entry("ability", "x").is_empty(), "empty pack validators still run on authored data")
	VayloraDefs.prefab_dir = prefab_dir

	# ------------------------------------------------------------------
	# 4. Negative validation tests per type.
	# ------------------------------------------------------------------
	VayloraDefs.prefab_dir = prefab_dir

	# RNG policy: only critical hits remain random; status/buff application chance is ignored and stripped.
	pack.set_content_def("ability", "test_legacy_chance", {
		"name_key": "test.key.name", "target_type": "enemy", "range_shape": "single",
		"area_shape": "none", "area_radius": 0, "ap_cost": 1, "range_min": 0, "range_max": 2,
		"line_of_sight": false, "cooldown": 0,
		"effects": [
			{"timing": "on_hit", "type": "status", "status_id": "burn", "duration": 2, "chance": 25},
			{"timing": "on_hit", "type": "buff", "stat": "force", "modifier": 2.0, "duration": 2, "chance": 25},
		],
	})
	var legacy_chance_built: Dictionary = pack.build_content("ability", "test_legacy_chance")
	var legacy_chance_effects: Array = legacy_chance_built.get("effects", [])
	_check(pack.validate_content_entry("ability", "test_legacy_chance").is_empty() and not legacy_chance_effects[0].has("chance") and not legacy_chance_effects[1].has("chance") and not VayloraDefs.render_description(legacy_chance_built, "fr", true, {}, pack.translations).contains("chance") and VayloraDefs.render_description(legacy_chance_built, "fr", true, {}, pack.translations) == "À l'impact : applique Brûlure pendant 2 tours, puis accorde +2 Force pendant 2 tours.", "legacy application chance fields on status/buff are ignored and stripped; effects always apply")
	pack.delete_content("ability", "test_legacy_chance")
	_check(not VayloraDefs.is_choice(VayloraDefs.AI_TARGET_CHOICES, "random"), "AI target policies expose no random choice (no RNG outside critical hits)")

	# Ability / attacks
	pack.set_content_def("ability", "test_bad_ability", {
		"name_key": "", "target_type": "world", "precision": 1000, "max_precision": "yes", "range_shape": "spiral",
		"area_shape": "blob", "ap_cost": 11, "range_min": 5, "range_max": 2, "line_of_sight": "yes",
		"area_radius": 9, "cooldown": 25,
		"effects": [
			{"timing": "never", "type": "nuke"},
			{"timing": "on_hit", "type": "damage", "sources": "bad", "damage_type": "sound", "accuracy": 150, "crit_allowed": "yes", "hits": 0},
			{"timing": "on_hit", "type": "heal", "sources": [{"type": "flat", "value": 0}, {"type": "ratio", "value": -1.0, "stat": "luck"}]},
			{"timing": "on_hit", "type": "status", "status_id": "", "duration": 0},
			{"timing": "on_hit", "type": "status", "status_id": "ghost_status", "duration": 1},
			{"timing": "on_hit", "type": "gauge", "seconds": 0.0, "percent": 0.0},
			{"timing": "on_hit", "type": "shield", "sources": [{"type": "flat", "value": 0}, {"type": "ratio", "value": 1200.0, "stat": "force"}], "duration": 0},
			{"timing": "on_hit", "type": "buff", "stat": "luck", "modifier": 0.0, "duration": 30},
			{"timing": "on_hit", "type": "push", "distance": 0},
			{"timing": "on_hit", "type": "remove_status", "status_id": "", "duration": 0},
		],
	})
	var errs: Array = pack.validate_content_entry("ability", "test_bad_ability")
	_check(errs.size() >= 33 and _has_error(errs, "nom") and not _has_error(errs, "Élément invalide") and _has_error(errs, "Type de ciblage invalide") and _has_error(errs, "Précision de l'attaque") and _has_error(errs, "max_precision doit être un booléen") and _has_error(errs, "Type de portée invalide") and _has_error(errs, "Forme de zone d'effet invalide") and _has_error(errs, "portée minimale") and _has_error(errs, "rayon de zone") and _has_error(errs, "cooldown"), "attack validator rejects invalid targeting, LoS/area, AP and cooldown without any element check")
	_check(_has_error(errs, "moment d'application (timing) invalide") and _has_error(errs, "type d'effet invalide") and _has_error(errs, "sources doit être une liste") and _has_error(errs, "type de dégâts invalide") and _has_error(errs, "nombre de coups") and _has_error(errs, "valeur flat doit être un entier entre 1 et 9999") and _has_error(errs, "statistique de ratio invalide") and _has_error(errs, "valeur ratio doit être un nombre entre 0 et 999") and _has_error(errs, "identifiant de statut obligatoire") and _has_error(errs, "statut introuvable : ghost_status") and _has_error(errs, "durée du statut") and _has_error(errs, "variation de jauge non nulle") and _has_error(errs, "durée du bouclier") and _has_error(errs, "modificateur") and _has_error(errs, "distance") and not _has_error(errs, "précision"), "attack validator rejects invalid effects, sources, damage types and unknown statuses without any hit-chance check")
	pack.set_content_def("ability", "test_bad_ability", {
		"name_key": "test.key.name", "target_type": "enemy", "precision": 25, "max_precision": true, "range_shape": "diagonal",
		"area_shape": "diagonal", "area_radius": 2, "ap_cost": 1, "range_min": 0, "range_max": 4,
		"line_of_sight": true, "cooldown": 1,
		"effects": [
			{"timing": "on_hit", "type": "damage", "sources": [{"type": "flat", "value": 10}, {"type": "ratio", "value": 1.0, "stat": "force"}], "damage_type": "physical", "accuracy": 85, "crit_allowed": false, "hits": 2},
			{"timing": "on_hit", "type": "heal", "sources": [{"type": "flat", "value": 12}, {"type": "ratio", "value": 0.5, "stat": "puissance"}, {"type": "ratio", "value": 0.25, "stat": "force"}]},
			{"timing": "on_hit", "type": "status", "status_id": "burn", "duration": 2},
			{"timing": "on_cast", "type": "push", "distance": 2},
		],
	})
	_check(pack.validate_content_entry("ability", "test_bad_ability").is_empty() and bool(pack.build_content("ability", "test_bad_ability").get("max_precision", false)), "attack validator accepts a valid multi-effect attack with flat/ratio sources, diagonal range, max precision and area")
	pack.set_content_def("ability", "test_status_kind_ref", {
		"name_key": "test.key.name", "target_type": "enemy", "precision": 10, "range_shape": "single",
		"area_shape": "none", "area_radius": 0, "ap_cost": 1, "range_min": 0, "range_max": 1,
		"line_of_sight": false, "cooldown": 0,
		"effects": [{"timing": "on_hit", "type": "status", "status_id": "ember_instinct", "duration": 1}],
	})
	_check(_has_error(pack.validate_content_entry("ability", "test_status_kind_ref"), "n'est pas un statut : ember_instinct"), "status effects reject passive-kind definitions")
	pack.delete_content("ability", "test_status_kind_ref")
	pack.set_content_def("ability", "test_legacy_accuracy", {
		"name_key": "test.key.name", "target_type": "enemy", "range_shape": "single",
		"area_shape": "none", "area_radius": 0, "ap_cost": 1, "range_min": 0, "range_max": 2,
		"line_of_sight": false, "cooldown": 0, "accuracy": 35,
		"effects": [{"timing": "on_hit", "type": "damage", "sources": [{"type": "flat", "value": 20}, {"type": "ratio", "value": 1.0, "stat": "force"}], "damage_type": "physical", "accuracy": 15, "crit_allowed": true, "hits": 1}],
	})
	var legacy_accuracy_built: Dictionary = pack.build_content("ability", "test_legacy_accuracy")
	_check(pack.validate_content_entry("ability", "test_legacy_accuracy").is_empty() and int(legacy_accuracy_built.get("precision", 0)) == 10 and not bool(legacy_accuracy_built.get("max_precision", true)) and not (legacy_accuracy_built.get("effects", [])[0] as Dictionary).has("accuracy") and not legacy_accuracy_built.has("accuracy") and not str(VayloraDefs.render_description(legacy_accuracy_built, "fr", true, {}, pack.translations)).contains("précision"), "legacy accuracy fields are ignored and stripped; attack precision defaults to 10 and max precision defaults to false")
	pack.delete_content("ability", "test_legacy_accuracy")
	pack.set_content_def("ability", "test_legacy_visuals", {
		"name_key": "test.key.name", "target_type": "enemy", "range_shape": "single",
		"area_shape": "none", "area_radius": 0, "ap_cost": 1, "range_min": 0, "range_max": 2,
		"line_of_sight": false, "cooldown": 0,
		"visual_casting": "ghost_aura", "visual_projectile": "ghost_projectile",
		"effects": [{"timing": "on_hit", "type": "damage", "sources": [{"type": "flat", "value": 20}, {"type": "ratio", "value": 1.0, "stat": "force"}], "damage_type": "physical", "crit_allowed": true, "hits": 1}],
	})
	var legacy_visual_built: Dictionary = pack.build_content("ability", "test_legacy_visuals")
	_check(pack.validate_content_entry("ability", "test_legacy_visuals").is_empty() and not legacy_visual_built.has("visual_casting") and not legacy_visual_built.has("visual_projectile"), "work-in-progress visual effect keys are ignored by validation and stripped by builders")
	pack.delete_content("ability", "test_legacy_visuals")
	pack.set_content_def("ability", "test_legacy_fields", {
		"name_key": "test.key.name", "kind": "damage", "power": 30, "scaling_stat": "attack",
		"damage_type": "elemental", "target_type": "enemy", "range_shape": "single",
		"area_shape": "none", "area_radius": 0, "ap_cost": 1, "range_min": 0, "range_max": 1,
		"line_of_sight": false, "cooldown": 0,
	})
	var legacy_fields_built: Dictionary = pack.build_content("ability", "test_legacy_fields")
	var legacy_effect: Dictionary = legacy_fields_built.get("effects", [])[0]
	var legacy_sources: Array = legacy_effect.get("sources", [])
	_check(pack.validate_content_entry("ability", "test_legacy_fields").is_empty() and str(legacy_effect.get("damage_type", "")) == "magical" and not legacy_effect.has("power") and not legacy_effect.has("ratios") and legacy_sources.size() == 2 and str(legacy_sources[0].get("type", "")) == "flat" and int(legacy_sources[0].get("value", 0)) == 30 and str(legacy_sources[1].get("type", "")) == "ratio" and str(legacy_sources[1].get("stat", "")) == "force" and is_equal_approx(float(legacy_sources[1].get("value", 0.0)), 1.0), "legacy single-kind ability fields migrate to damage_type and flat/ratio sources")
	pack.delete_content("ability", "test_legacy_fields")
	pack.set_content_def("ability", "test_bad_ability", {
		"name_key": "test.key.name", "target_type": "enemy", "range_shape": "single",
		"area_shape": "circle", "area_radius": 0, "ap_cost": 1, "range_min": 0, "range_max": 1,
		"line_of_sight": false, "cooldown": 0, "effects": [],
	})
	errs = pack.validate_content_entry("ability", "test_bad_ability")
	_check(_has_error(errs, "Au moins un effet est requis") and _has_error(errs, "au moins 1"), "attack requires at least one effect and a non-zero area radius when an area shape is set")
	pack.delete_content("ability", "test_bad_ability")

	# Passive (unified entry, kind = passive; duration/mechanics ignored, legacy cooldown ignored)
	pack.set_content_def("status", "test_bad_passive", {
		"kind": "passive", "name_key": "", "cooldown": 25,
		"duration_unit": "bogus", "default_duration": 0, "stacking": "bogus", "cleansable": "yes",
		"effects": [
			{"timing": "sometime", "target": "bogus", "type": "buff", "stat": "luck", "modifier": 0.0, "duration": 0},
			{"timing": "on_turn_start", "type": "shield", "sources": "bad", "duration": 0},
		],
	})
	errs = pack.validate_content_entry("status", "test_bad_passive")
	_check(errs.size() >= 8 and _has_error(errs, "clé de nom") and not _has_error(errs, "cooldown") and not _has_error(errs, "Unité de durée") and not _has_error(errs, "empilement") and _has_error(errs, "timing") and _has_error(errs, "cible d'effet invalide : bogus") and _has_error(errs, "statistique invalide") and _has_error(errs, "modificateur") and _has_error(errs, "sources doit être une liste"), "unified validator rejects invalid passive effects/names/targets while ignoring duration, mechanics and legacy cooldown")
	pack.set_content_def("status", "test_bad_passive", {
		"kind": "passive", "name_key": "content.status.test_passive.name", "cooldown": 1,
		"duration_unit": "bogus", "default_duration": 0, "stacking": "bogus", "cleansable": "yes",
		"effects": [
			{"timing": "on_turn_start", "target": "self", "type": "buff", "stat": "force", "modifier": 2.0, "duration": 1},
			{"timing": "on_attack_received", "target": "event_source", "type": "shield", "sources": [{"type": "flat", "value": 10}, {"type": "ratio", "value": 0.5, "stat": "force"}], "duration": 1},
			{"timing": "on_spend_ap", "type": "gauge", "seconds": 1.0, "percent": 0.0},
		],
	})
	var built_valid_passive: Dictionary = pack.build_content("status", "test_bad_passive")
	_check(pack.validate_content_entry("status", "test_bad_passive").is_empty() and str(built_valid_passive.get("kind", "")) == "passive" and bool(built_valid_passive.get("permanent", false)) and str(built_valid_passive.get("duration_unit", "")) == "infinite" and int(built_valid_passive.get("default_duration", -1)) == 0 and not bool(built_valid_passive.get("cleansable", true)) and not built_valid_passive.has("cooldown"), "unified validator accepts passive timing+target effects, ignores legacy cooldown/duration/mechanics and builder normalizes infinite permanent")
	pack.delete_content("status", "test_bad_passive")

	# Status (new content type)
	pack.set_content_def("status", "test_bad_status", {
		"kind": "status", "name_key": "",
		"default_duration": 0, "stacking": "bogus", "max_stacks": 0, "tick_phase": "noon",
		"cleansable": "yes", "icon": 5,
		"restrictions": {"prevents_move": "yes", "guaranteed_evasion": "yes", "bogus": true},
		"effects": [
			{"timing": "never", "type": "damage", "sources": "bad", "damage_type": "sound", "crit_allowed": "yes", "hits": 0},
		],
	})
	errs = pack.validate_content_entry("status", "test_bad_status")
	_check(errs.size() >= 14 and _has_error(errs, "clé de nom") and _has_error(errs, "durée par défaut") and _has_error(errs, "empilement") and _has_error(errs, "nombre maximal d'empilements") and _has_error(errs, "Phase de tick") and _has_error(errs, "cleansable") and _has_error(errs, "icône") and not _has_error(errs, "couleur"), "status validator rejects invalid identity, mechanics, appearance and restrictions without requiring color")
	_check(_has_error(errs, "Restriction inconnue") and _has_error(errs, "restriction prevents_move doit être un booléen") and _has_error(errs, "restriction guaranteed_evasion doit être un booléen") and _has_error(errs, "moment d'application (timing) invalide") and _has_error(errs, "type de dégâts invalide") and _has_error(errs, "sources doit être une liste") and _has_error(errs, "nombre de coups"), "status validator validates declarative effects, restrictions and status-only timings")
	pack.set_content_def("status", "test_bad_status", {
		"kind": "status", "name_key": "content.status.test.name",
		"default_duration": 2, "stacking": "stack", "max_stacks": 3, "tick_phase": "turn_start",
		"cleansable": true, "icon": "burn",
		"restrictions": {"prevents_move": false, "prevents_action": true},
		"effects": [
			{"timing": "on_apply", "type": "buff", "stat": "force", "modifier": 2.0, "duration": 1},
			{"timing": "on_turn_end", "type": "damage", "sources": [{"type": "flat", "value": 5}], "damage_type": "physical", "crit_allowed": false, "hits": 1},
		],
	})
	_check(pack.validate_content_entry("status", "test_bad_status").is_empty(), "status validator accepts a complete valid status definition")
	pack.delete_content("status", "test_bad_status")
	pack.set_content_def("status", "test_bad_status_seconds", {
		"kind": "status", "name_key": "content.status.test_seconds.name",
		"duration_unit": "seconds", "default_duration": 0.05, "stacking": "refresh", "max_stacks": 1,
		"tick_phase": "turn_end", "cleansable": true, "restrictions": {},
		"effects": [
			{"timing": "before_attack_received", "type": "shield", "sources": [{"type": "flat", "value": 10}], "duration": 0.0, "duration_unit": "seconds"},
			{"timing": "on_turn_start", "type": "buff", "stat": "force", "modifier": 1.0, "duration": 2, "duration_unit": "minutes"},
		],
	})
	errs = pack.validate_content_entry("status", "test_bad_status_seconds")
	_check(_has_error(errs, "durée par défaut doit être un nombre entre 0,1 et 999 secondes") and _has_error(errs, "durée du bouclier doit être un nombre entre 0,1 et 999 secondes") and _has_error(errs, "unité de durée invalide : minutes"), "status validator rejects invalid seconds durations and unknown effect duration units")
	pack.delete_content("status", "test_bad_status_seconds")
	pack.set_content_def("status", "test_bad_kind", {
		"kind": "trait", "name_key": "content.status.test_kind.name",
		"duration_unit": "turns", "default_duration": 2, "stacking": "refresh", "max_stacks": 1,
		"tick_phase": "turn_end", "cleansable": true, "restrictions": {}, "effects": [],
	})
	errs = pack.validate_content_entry("status", "test_bad_kind")
	_check(_has_error(errs, "Type invalide : trait"), "unified validator rejects unknown kind values")
	pack.delete_content("status", "test_bad_kind")

	# AI profile
	pack.set_content_def("ai_profile", "test_bad_ai", {
		"name_key": "", "archetype": "berserk", "target_policy": "boom", "movement_policy": "teleport",
		"preferred_range_min": 4, "preferred_range_max": 2, "ap_reserve": 11, "mp_reserve": 13,
		"aggression": 1.5, "caution": -0.1, "focus_fire": "yes", "use_terrain": 1,
		"avoid_end_turn_adjacent": "no", "readiness_behavior": "warp", "capture_behavior": "steal",
		"flee_hp_percent": 150, "fallback_action": "explode",
		"ability_rules": [{"ability": "nope", "priority": 200, "condition": "whenever", "threshold": -1}],
	})
	errs = pack.validate_content_entry("ai_profile", "test_bad_ai")
	_check(errs.size() >= 14 and _has_error(errs, "nom") and _has_error(errs, "Archétype") and _has_error(errs, "attaque introuvable") and _has_error(errs, "priorité"), "AI validator rejects invalid options and rules")
	pack.set_content_def("ai_profile", "test_bad_ai", {
		"name_key": "test.key.name", "archetype": "aggressive", "target_policy": "nearest", "movement_policy": "approach",
		"preferred_range_min": 1, "preferred_range_max": 2, "ap_reserve": 0, "mp_reserve": 0,
		"aggression": 0.5, "caution": 0.5, "focus_fire": false, "use_terrain": true,
		"avoid_end_turn_adjacent": false, "readiness_behavior": "ignore", "capture_behavior": "ignore",
		"flee_hp_percent": 25, "fallback_action": "basic_attack",
		"ability_rules": [{"ability": "strike", "priority": 50, "condition": "always", "threshold": 0}],
	})
	_check(pack.validate_content_entry("ai_profile", "test_bad_ai").is_empty(), "AI validator accepts a corrected profile")
	pack.delete_content("ai_profile", "test_bad_ai")

	# Species
	pack.set_content_def("species", "test_bad_species", {
		"name_key": "", "base_form_key": "", "role": "wizard", "rarity": 9,
		"visual_entity": "missing_visual", "model": "missing_model", "tint": "red",
		"hp": 0, "ap": 0, "mp": -1, "readiness_seconds": 0.1, "force": -2, "puissance": -2, "defense": -3, "resistance": -4, "esquive": -5, "precision": -6, "crit_chance": 200.0,
		"base_ability": "missing_ability", "capture_conditions": [],
		"feat_nodes": [
			{"id": "Bad ID", "name_key": "", "circle": 9, "kind": "bogus"},
		],
	})
	errs = pack.validate_content_entry("species", "test_bad_species")
	_check(errs.size() >= 20 and _has_error(errs, "forme de base") and _has_error(errs, "Force de base") and _has_error(errs, "Puissance de base") and _has_error(errs, "Résistance de base") and _has_error(errs, "Esquive de base") and _has_error(errs, "Précision de base") and _has_error(errs, "chance de critique") and _has_error(errs, "Entité visuelle introuvable") and _has_error(errs, "Attaque de base introuvable") and _has_error(errs, "condition de capture") and _has_error(errs, "cercle 0"), "species validator rejects invalid identity, Force/Puissance/Défense/Résistance/Esquive/Précision stats, capture and Feat Board")
	pack.set_content_def("species", "test_bad_species", {
		"name_key": "test.key.name", "base_form_key": "test.key.base_form", "role": "striker", "rarity": 1,
		"visual_entity": "", "model": "", "tint": [1, 1, 1, 1],
		"hp": 50, "ap": 3, "mp": 3, "readiness_seconds": 4.0, "force": 10, "puissance": 10, "defense": 10, "resistance": 10, "crit_chance": 5.0,
		"base_ability": "strike",
		"capture_conditions": [
			{"type": "hp_below", "value": "abc"},
			{"type": "has_status", "value": ""},
			{"type": "has_status", "value": "ghost_status"},
			{"type": "has_status", "value": "ember_instinct"},
			{"type": "damaged_by_element", "value": "fire"},
			{"type": "damaged_by_damage_type", "value": "fire"},
			{"type": "used_ability", "value": "nope"},
			{"type": "survived_turns", "value": "99"},
		],
		"feat_nodes": [
			{"id": "root", "name_key": "test.key.name", "circle": 0, "kind": "ability", "tier": 1, "description_key": "", "requires": [], "feat_conditions": [], "rewards": []},
			{"id": "dup", "name_key": "test.key.name", "circle": 1, "kind": "ability", "requires": [], "feat_conditions": []},
			{"id": "dup", "name_key": "test.key.name", "circle": 1, "kind": "passive", "requires": ["ghost"], "feat_conditions": [], "rewards": [{"type": "passive", "passive": "missing_passive"}, {"type": "passive", "passive": "burn"}]},
			{"id": "stat0", "name_key": "test.key.name", "circle": 1, "kind": "stat", "tier": 0, "pos": "bad", "requires": ["root"],
				"feat_conditions": [{"event": "bogus", "count": 0, "scope": "bogus", "target": "bogus"}],
				"rewards": [
					{"type": "stat", "stat": "luck", "modifier": 0.0},
					{"type": "stat", "stat": "hp", "modifier": 1.0},
					{"type": "stat", "stat": "hp", "modifier": 2.0},
					{"type": "bogus"},
					{"type": "ability", "ability": "nope"},
					{"type": "ability", "ability": ""},
				]},
			{"id": "cycle_a", "name_key": "test.key.name", "circle": 1, "kind": "stat", "requires": ["cycle_b"], "feat_conditions": [{"event": "damage_dealt", "count": 1, "scope": "battle", "target": "any"}], "rewards": [{"type": "stat", "stat": "hp", "modifier": 1.0}]},
			{"id": "cycle_b", "name_key": "test.key.name", "circle": 1, "kind": "stat", "requires": ["cycle_a"], "feat_conditions": [{"event": "damage_dealt", "count": 1, "scope": "battle", "target": "any"}], "rewards": [{"type": "stat", "stat": "hp", "modifier": 1.0}]},
			{"id": "form0", "name_key": "test.key.name", "circle": 0, "kind": "form", "tier": 9, "requires": ["root"], "feat_conditions": [{"event": "battles_won", "count": 1, "scope": "cumulative", "target": "any"}], "rewards": [{"type": "form", "species": "test_bad_species"}]},
			{"id": "form_missing", "name_key": "test.key.name", "circle": 2, "kind": "form", "tier": 1, "requires": ["ghost"], "feat_conditions": [{"event": "battles_won", "count": 1, "scope": "cumulative", "target": "any"}], "rewards": [{"type": "form", "species": "missing_species"}]},
			{"id": "selfreq", "name_key": "test.key.name", "circle": 1, "kind": "ability", "requires": ["selfreq"], "feat_conditions": [{"event": "damage_dealt", "count": 1, "scope": "battle", "target": "single"}], "rewards": [{"type": "ability", "ability": ""}]},
		],
	})
	errs = pack.validate_content_entry("species", "test_bad_species")
	_check(_has_error(errs, "pourcentage de PV") and _has_error(errs, "statut obligatoire") and _has_error(errs, "statut introuvable : ghost_status") and _has_error(errs, "n'est pas un statut : ember_instinct") and _has_error(errs, "type inconnu « damaged_by_element »") and _has_error(errs, "type de dégâts invalide « fire »") and _has_error(errs, "attaque introuvable"), "species capture-condition validator checks type-specific values, status kind and damage-type references")
	_check(_has_error(errs, "identifiant de nœud en double") and _has_error(errs, "prérequis introuvable") and _has_error(errs, "conditions de déblocage") and _has_error(errs, "au moins une récompense") and _has_error(errs, "passif introuvable") and _has_error(errs, "n'est pas un passif : burn") and _has_error(errs, "impossible de débloquer sa propre forme") or _has_error(errs, "sa propre forme"), "Feat Board validator rejects broken nodes, prerequisites, conditions, wrong passive kind and missing rewards")
	_check(_has_error(errs, "type de récompense invalide") and _has_error(errs, "attaque obligatoire") and _has_error(errs, "attaque introuvable") and _has_error(errs, "statistique invalide") and _has_error(errs, "modificateur") and _has_error(errs, "statistique en double") and _has_error(errs, "tier") and _has_error(errs, "nouvelle forme doit être placé") and _has_error(errs, "espèce de nouvelle forme introuvable") and _has_error(errs, "se requérir lui-même"), "Feat Board validator validates reward types, stats, attacks, forms, tier and prerequisites")
	_check(_has_error(errs, "cycle de prérequis") and _has_error(errs, "position invalide"), "Feat Board validator rejects prerequisite cycles and invalid node positions")
	pack.delete_content("species", "test_bad_species")
	pack.set_content_def("species", "test_no_root", {
		"name_key": "test.key.name", "base_form_key": "test.key.base_form", "role": "striker", "rarity": 1,
		"visual_entity": "", "model": "", "tint": [1, 1, 1, 1],
		"hp": 50, "ap": 3, "mp": 3, "readiness_seconds": 4.0, "force": 10, "puissance": 10, "defense": 10, "resistance": 10, "crit_chance": 5.0,
		"base_ability": "strike", "capture_conditions": [{"type": "hp_below", "value": "25"}],
		"feat_nodes": [{"id": "n1", "name_key": "test.key.name", "circle": 1, "kind": "stat", "requires": ["root"], "feat_conditions": [{"event": "damage_dealt", "count": 1, "scope": "battle", "target": "any"}], "rewards": [{"type": "stat", "stat": "hp", "modifier": 5.0}]}],
	})
	_check(_has_error(pack.validate_content_entry("species", "test_no_root"), "cercle 0"), "Feat Board validator requires a circle 0 root node")
	pack.delete_content("species", "test_no_root")

	# Creature
	pack.set_content_def("creature", "test_bad_creature", {
		"name_key": "", "species": "missing_species", "ai_profile": "missing_ai", "role": "boss",
		"feat_nodes": ["ghost", "ghost", ""], "mod_hp": 2000, "mod_force": -2000, "mod_puissance": -2000, "mod_defense": 0, "mod_resistance": -2000, "mod_esquive": -2000, "mod_precision": -2000, "mod_crit_chance": 500.0,
		"mod_ap": 9, "mod_mp": -20, "mod_readiness_seconds": 50.0, "scale": 0.1, "tint": "blue",
	})
	errs = pack.validate_content_entry("creature", "test_bad_creature")
	_check(errs.size() >= 16 and _has_error(errs, "Espèce introuvable") and _has_error(errs, "Profil d'IA introuvable") and _has_error(errs, "Rôle de créature invalide") and _has_error(errs, "Nœud de feat en double") and _has_error(errs, "mod_force") and _has_error(errs, "mod_puissance") and _has_error(errs, "mod_resistance") and _has_error(errs, "mod_esquive") and _has_error(errs, "mod_precision") and _has_error(errs, "mod_crit_chance") and _has_error(errs, "mod_ap") and _has_error(errs, "échelle"), "creature validator rejects invalid references, feats and stat modifiers incl. evasion/precision")
	pack.set_content_def("creature", "test_bad_creature", {
		"name_key": "test.key.name", "species": "flameling", "ai_profile": "wild_instinct", "role": "wild",
		"feat_nodes": ["ghost"], "mod_hp": 0, "mod_force": 0, "mod_defense": 0, "mod_crit_chance": 0.0,
		"mod_ap": 0, "mod_mp": 0, "mod_readiness_seconds": 0.0, "scale": 1.0, "tint": [1, 1, 1, 1],
	})
	_check(_has_error(pack.validate_content_entry("creature", "test_bad_creature"), "Nœud de feat introuvable dans l'espèce flameling : ghost"), "creature feat nodes are validated against the selected species Feat Board")
	pack.set_content_def("creature", "test_bad_creature", {
		"name_key": "test.key.name", "species": "flameling", "ai_profile": "wild_instinct", "role": "wild",
		"feat_nodes": ["ember_heart"], "mod_hp": 0, "mod_force": 0, "mod_defense": 0, "mod_crit_chance": 0.0,
		"mod_ap": 0, "mod_mp": 0, "mod_readiness_seconds": 0.0, "scale": 1.0, "tint": [1, 1, 1, 1],
	})
	_check(pack.validate_content_entry("creature", "test_bad_creature").is_empty(), "creature validator accepts a corrected entry")
	pack.delete_content("creature", "test_bad_creature")
	# Form node tier locking + same-tier exclusivity.
	var tier_form_nodes := [
		{"id": "root", "name_key": "test.key.name", "circle": 0, "kind": "ability", "tier": 1},
		{"id": "form_a", "name_key": "test.key.name", "circle": 1, "kind": "form", "tier": 1},
		{"id": "form_b", "name_key": "test.key.name", "circle": 1, "kind": "form", "tier": 1},
		{"id": "form_c", "name_key": "test.key.name", "circle": 2, "kind": "form", "tier": 2},
	]
	var locked_tier1 := VayloraContent.locked_form_node_ids(tier_form_nodes, ["form_a"])
	var locked_tier2 := VayloraContent.locked_form_node_ids(tier_form_nodes, ["form_c"])
	_check(locked_tier1 == ["form_b"] and locked_tier2.has("form_a") and locked_tier2.has("form_b") and not locked_tier2.has("form_c"), "form tier locking locks other form nodes with tier <= unlocked form tier")
	pack.set_content_def("species", "test_forms", {
		"name_key": "test.key.name", "base_form_key": "test.key.base_form", "role": "striker", "rarity": 1,
		"visual_entity": "", "model": "", "tint": [1, 1, 1, 1],
		"hp": 50, "ap": 3, "mp": 3, "readiness_seconds": 4.0, "force": 10, "puissance": 10, "defense": 10, "resistance": 10, "crit_chance": 5.0,
		"base_ability": "strike", "capture_conditions": [{"type": "hp_below", "value": "25"}],
		"feat_nodes": [
			{"id": "root", "name_key": "test.key.name", "circle": 0, "kind": "ability", "tier": 1, "requires": [], "feat_conditions": []},
			{"id": "form_a", "name_key": "test.key.name", "circle": 1, "kind": "form", "tier": 1, "requires": ["root"], "feat_conditions": [{"event": "battles_won", "count": 1, "scope": "cumulative", "target": "any"}], "rewards": [{"type": "form", "species": "solarion"}]},
			{"id": "form_b", "name_key": "test.key.name", "circle": 1, "kind": "form", "tier": 1, "requires": ["root"], "feat_conditions": [{"event": "battles_won", "count": 1, "scope": "cumulative", "target": "any"}], "rewards": [{"type": "form", "species": "tidepup"}]},
		],
	})
	pack.set_content_def("creature", "test_form_conflict", {
		"name_key": "test.key.name", "species": "test_forms", "ai_profile": "wild_instinct", "role": "wild",
		"feat_nodes": ["form_a", "form_b"], "mod_hp": 0, "mod_force": 0, "mod_defense": 0, "mod_crit_chance": 0.0,
		"mod_ap": 0, "mod_mp": 0, "mod_readiness_seconds": 0.0, "scale": 1.0, "tint": [1, 1, 1, 1],
	})
	_check(_has_error(pack.validate_content_entry("creature", "test_form_conflict"), "mutuellement exclusifs au tier 1"), "creature validator rejects two unlocked form nodes of the same tier")
	pack.delete_content("creature", "test_form_conflict")
	pack.delete_content("species", "test_forms")

	# Encounter
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name_key": "", "kind": "raid", "trainer_name_key": "", "arena": "missing_arena", "town": "missing_town",
		"badge_id": "", "can_flee": "yes", "teams": [],
	})
	errs = pack.validate_content_entry("encounter", "test_bad_encounter")
	_check(_has_error(errs, "nom") and _has_error(errs, "Type de combat invalide") and _has_error(errs, "Arène introuvable") and _has_error(errs, "Ville introuvable") and _has_error(errs, "9 équipes"), "encounter validator rejects invalid identity, links and team count")
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name_key": "test.key.name", "kind": "wild", "trainer_name_key": "", "arena": "", "town": "", "badge_id": "",
		"can_flee": false,
		"teams": [
			{"creatures": []}, {"creatures": ["ghost"]}, {"creatures": ["flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild"]},
			{"creatures": [""]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []},
		],
	})
	errs = pack.validate_content_entry("encounter", "test_bad_encounter")
	_check(_has_error(errs, "can_flee = true") and _has_error(errs, "Équipe 1") and _has_error(errs, "créature introuvable") and _has_error(errs, "6 créatures au maximum") and _has_error(errs, "créature en double") and _has_error(errs, "emplacement de créature vide"), "encounter validator enforces wild flee, max 6, unique/known creatures and non-empty slots")
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name_key": "test.key.name", "kind": "wild", "trainer_name_key": "", "arena": "", "town": "", "badge_id": "",
		"can_flee": true, "teams": [{"creatures": ["flameling_wild"]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}],
	})
	_check(pack.validate_content_entry("encounter", "test_bad_encounter").is_empty(), "wild encounter is valid with only team 1 composed and can_flee true")
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name_key": "test.key.name", "kind": "trainer", "trainer_name_key": "", "arena": "", "town": "", "badge_id": "",
		"can_flee": true, "teams": [{"creatures": ["flameling_scout"]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}],
	})
	_check(_has_error(pack.validate_content_entry("encounter", "test_bad_encounter"), "nom du dresseur"), "trainer encounter requires a trainer name")
	# Champion: all 9 teams required, arena + badge match, no flee.
	var champion_data: Dictionary = pack.get_content_def("encounter", "champion_ignis").duplicate(true)
	champion_data["teams"] = VayloraDefs.empty_teams()
	champion_data["teams"][0] = {"creatures": ["flameling_ace"]}
	champion_data["can_flee"] = true
	champion_data["badge_id"] = "badge_other"
	pack.set_content_def("encounter", "test_bad_encounter", champion_data)
	errs = pack.validate_content_entry("encounter", "test_bad_encounter")
	_check(_has_error(errs, "can_flee = false") and _has_error(errs, "badge") and _has_error(errs, "Équipe 2") and _has_error(errs, "Équipe 9"), "champion validator requires 9 teams, matching arena badge and can_flee false")
	champion_data["badge_id"] = "badge_ember"
	champion_data["can_flee"] = false
	for index in range(1, 9):
		champion_data["teams"][index] = {"creatures": ["flameling_ace"]}
	pack.set_content_def("encounter", "test_bad_encounter", champion_data)
	_check(pack.validate_content_entry("encounter", "test_bad_encounter").is_empty(), "champion encounter is valid with 9 composed teams matching its arena")
	pack.delete_content("encounter", "test_bad_encounter")
	pack.set_content_def("encounter", "test_league_bad", {
		"name_key": "test.key.name", "kind": "league_elite", "trainer_name_key": "test.key.trainer", "arena": "", "town": "", "badge_id": "",
		"can_flee": true, "teams": [{"creatures": ["flameling_ace"]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}],
	})
	errs = pack.validate_content_entry("encounter", "test_league_bad")
	_check(_has_error(errs, "can_flee = false") and _has_error(errs, "Équipe 2"), "league encounters require 9 teams and cannot be fled")
	pack.delete_content("encounter", "test_league_bad")

	# Arena
	pack.set_content_def("arena", "test_bad_arena", {
		"name_key": "", "town": "ghost_town", "biome": "ghost_biome", "champion": "trainer_lyra",
		"interior_prefab": "missing_prefab", "interior_marker": "", "exterior_prefab": "bad prefab",
		"badge_id": "", "badge_name_key": "", "theme_color": "red", "order_index": 1000,
	})
	errs = pack.validate_content_entry("arena", "test_bad_arena")
	_check(errs.size() >= 9 and _has_error(errs, "Ville introuvable") and _has_error(errs, "Biome introuvable") and _has_error(errs, "doit être de type champion") and _has_error(errs, "Prefab intérieur introuvable") and _has_error(errs, "identifiant de prefab invalide") and _has_error(errs, "badge"), "arena validator rejects invalid links, prefab, badge and theme")
	pack.set_content_def("arena", "test_bad_arena", {
		"name_key": "test.key.name", "town": "hearthvale", "biome": "verdant_meadow", "champion": "champion_ignis",
		"interior_prefab": "arena_ember_hall_interior", "interior_marker": "entry", "exterior_prefab": "",
		"badge_id": "badge_ember", "badge_name_key": "test.key.badge", "theme_color": [1, 0.5, 0.2, 1], "order_index": 1,
	})
	_check(pack.validate_content_entry("arena", "test_bad_arena").is_empty(), "arena validator accepts a valid arena with an existing interior prefab")
	pack.delete_content("arena", "test_bad_arena")

	# Town
	pack.set_content_def("town", "test_bad_town", {
		"name_key": "", "biome": "ghost", "arena": "ghost_arena", "prefab": "missing_prefab",
		"heal": "yes", "reserve": 1, "connections": ["test_bad_town", "ghost_town", "hearthvale", "hearthvale"],
		"theme_color": "blue", "order_index": -1,
	})
	errs = pack.validate_content_entry("town", "test_bad_town")
	_check(errs.size() >= 8 and _has_error(errs, "Biome introuvable") and _has_error(errs, "Arène introuvable") and _has_error(errs, "Prefab de ville introuvable") and _has_error(errs, "elle-même") and _has_error(errs, "Ville connectée introuvable") and _has_error(errs, "Connexion en double"), "town validator rejects invalid links, services and connections")
	pack.set_content_def("town", "test_bad_town", {
		"name_key": "test.key.name", "biome": "verdant_meadow", "arena": "arena_ember_hall", "prefab": "town_hearthvale_square",
		"spawn_marker": "spawn", "heal": true, "reserve": true, "connections": ["hearthvale"],
		"theme_color": [1, 0.7, 0.3, 1], "music": "", "order_index": 2,
	})
	_check(pack.validate_content_entry("town", "test_bad_town").is_empty(), "town validator accepts a valid town")
	pack.delete_content("town", "test_bad_town")

	# Biome
	pack.set_content_def("biome", "test_bad_biome", {
		"name_key": "", "temperature": 2.0, "humidity": -1.0, "weather": "any", "surface_voxel": "ghost",
		"grass_tint": "green", "tree_density": 99,
		"prefabs": [{"prefab": "wild_bush_thicket"}],
		"strata": [
			{"name_key": "", "voxel": "ghost", "thickness": 0},
			{"name_key": "test.key.name", "voxel": "dirt", "thickness": 2},
		],
		"height_step": 0, "base_height": 200, "height_levels": 99,
		"perlin_layers": [{"seed_offset": 999999, "frequency": 0.0, "octaves": 0, "persistence": 2.0, "lacunarity": 0.5, "weight": 0.0, "offset": 5.0}],
		"stairs_voxels": [], "slope_voxels": ["ghost"], "road_width": 0,
		"road_blocks": [{"voxel": "ghost", "weight": 0.0}, {"voxel": "planks", "weight": 1.0}, {"voxel": "planks", "weight": 1.0}],
		"sub_biomes": [
			{"id": "Bad ID", "name_key": "", "weight": 0.0, "min_badges": 5, "max_badges": 2, "encounter_rate": 200.0, "surface_voxel": "ghost", "wild_encounters": []},
			{"id": "dup", "name_key": "test.key.name", "weight": 1.0, "min_badges": 0, "max_badges": 8, "encounter_rate": 10.0, "surface_voxel": "", "wild_encounters": [
				{"encounter": "ghost", "weight": 0.0, "min_badges": 0, "max_badges": 8, "time": "noon", "weather": "hail"},
				{"encounter": "trainer_lyra", "weight": 1.0, "min_badges": 6, "max_badges": 3, "time": "day", "weather": "clear"},
			], "prefabs": [
				{"prefab": "missing_prefab", "weight": 0.0, "has_wild_bushes": true, "bush_marker": "", "bush_wild_encounters": []},
			]},
			{"id": "dup", "name_key": "test.key.name", "weight": 1.0, "min_badges": 0, "max_badges": 8, "encounter_rate": 10.0, "surface_voxel": "", "wild_encounters": [
				{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
				{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
			], "prefabs": [
				{"prefab": "wild_bush_thicket", "weight": 1.0, "has_wild_bushes": true, "bush_marker": "no_such_marker", "bush_wild_encounters": [
					{"encounter": "trainer_lyra", "weight": 1.0, "min_badges": 4, "max_badges": 2},
					{"encounter": "ghost", "weight": 0.0, "min_badges": 0, "max_badges": 8},
					{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8},
					{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8},
				]},
			]},
		],
	})
	errs = pack.validate_content_entry("biome", "test_bad_biome")
	_check(errs.size() >= 35 and _has_error(errs, "température") and _has_error(errs, "humidité") and _has_error(errs, "Météo invalide") and _has_error(errs, "Voxel de surface introuvable") and _has_error(errs, "au moins un combat sauvage") and _has_error(errs, "identifiant de sous-biome en double") and _has_error(errs, "n'est pas de type sauvage") and _has_error(errs, "combat en double") and _has_error(errs, "min_badges ne peut pas dépasser"), "biome validator rejects invalid climate, sub-biomes and wild tables")
	_check(_has_error(errs, "uniquement dans les sous-biomes") and _has_error(errs, "seule la dernière strate peut être infinie") and _has_error(errs, "Perlin 1") and _has_error(errs, "height_step") and _has_error(errs, "Voxels d'escalier") and _has_error(errs, "Voxels de pente") and _has_error(errs, "voxel en double") and _has_error(errs, "prefab introuvable : missing_prefab"), "biome validator rejects invalid strata, Perlin, height, road blocks and sub-biome prefabs")
	_check(_has_error(errs, "aucun marqueur de buisson") and _has_error(errs, "combat sauvage de buisson") and _has_error(errs, "n'est pas de type sauvage") and _has_error(errs, "combat en double"), "biome validator validates wild bush markers and bush encounter tables")
	pack.set_content_def("biome", "test_bad_biome", {
		"name_key": "test.key.name", "temperature": 0.0, "humidity": 0.5, "weather": "clear", "surface_voxel": "grass",
		"grass_tint": [0.4, 0.7, 0.3, 1], "tree_density": 5,
		"strata": [{"name_key": "test.key.name", "voxel": "dirt", "thickness": 4}, {"name_key": "test.key.name", "voxel": "stone", "thickness": 0}],
		"height_step": 5, "base_height": 8, "height_levels": 3,
		"perlin_layers": [{"seed_offset": 0, "frequency": 0.02, "octaves": 2, "persistence": 0.5, "lacunarity": 2.0, "weight": 1.0, "offset": 0.0}],
		"stairs_voxels": ["stairs_stone"], "slope_voxels": ["slope_stone"],
		"road_width": 3, "road_blocks": [{"voxel": "planks", "weight": 1.0}],
		"sub_biomes": [
			{"id": "sub_a", "name_key": "test.key.name", "description_key": "", "weight": 1.0, "min_badges": 0, "max_badges": 8, "encounter_rate": 15.0, "surface_voxel": "", "wild_encounters": [
				{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
			], "prefabs": [
				{"prefab": "wild_bush_thicket", "weight": 1.0, "has_wild_bushes": true, "bush_marker": "bush", "bush_wild_encounters": [
					{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8},
				]},
			]},
		],
	})
	_check(pack.validate_content_entry("biome", "test_bad_biome").is_empty(), "biome validator accepts a valid biome with strata, Perlin, roads, sub-biome wild table and bush prefab")
	pack.delete_content("biome", "test_bad_biome")

	# Region
	pack.set_content_def("region", "test_bad_region", {
		"name_key": "", "start_town": "ghost", "seed": "abc", "order_index": 1000,
		"towns": [], "biomes": ["ghost"], "arenas": ["ghost", "ghost"], "neighbors": ["test_bad_region", "ghost"],
	})
	errs = pack.validate_content_entry("region", "test_bad_region")
	_check(errs.size() >= 7 and _has_error(errs, "Ville de départ introuvable") and _has_error(errs, "au moins un élément") and _has_error(errs, "référence introuvable") and _has_error(errs, "référence en double") and _has_error(errs, "voisine d'elle-même"), "region validator rejects invalid start town, lists and neighbors")
	pack.set_content_def("region", "test_bad_region", {
		"name_key": "test.key.name", "start_town": "hearthvale", "seed": 12, "order_index": 1,
		"towns": ["hearthvale"], "biomes": ["verdant_meadow"], "arenas": ["arena_ember_hall"], "neighbors": [],
	})
	_check(pack.validate_content_entry("region", "test_bad_region").is_empty(), "region validator accepts a valid region")
	pack.set_content_def("region", "test_bad_region", {
		"name_key": "test.key.name", "start_town": "hearthvale", "seed": 12, "order_index": 1,
		"towns": [], "biomes": [], "arenas": [], "neighbors": [],
	})
	_check(_has_error(pack.validate_content_entry("region", "test_bad_region"), "au moins un élément"), "region requires at least one town")
	pack.delete_content("region", "test_bad_region")
	_check(pack.validate().is_empty(), "pack returns to zero validation errors after cleanup")

	# Cleanup.
	_remove_tree(pack_dir)
	_remove_tree(prefab_dir)
	_remove_tree(empty_dir)
	_remove_tree(prefab_empty)

	print("[content] RESULT passed=%d failed=%d" % [_passed, _failed])
	print("[content] %s" % ("PASS" if _failed == 0 else "FAIL"))
	quit(0 if _failed == 0 else 1)
