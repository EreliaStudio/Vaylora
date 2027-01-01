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
	_check(pack.get_content_defs("ability").size() == 10, "10 starter abilities seeded")
	_check(pack.get_content_defs("species").size() == 4, "4 starter species seeded")
	_check(pack.get_content_defs("ai_profile").size() == 4, "4 starter AI profiles seeded")
	_check(pack.get_content_defs("creature").size() == 10, "10 starter unique creatures seeded")
	_check(pack.get_content_defs("encounter").size() == 7, "7 starter encounters (wild/trainer/champion/league) seeded")
	_check(pack.get_content_defs("arena").size() == 1 and pack.get_content_defs("town").size() == 1, "starter arena and town seeded")
	_check(pack.get_content_defs("biome").size() == 2 and pack.get_content_defs("region").size() == 1, "2 starter biomes and 1 region seeded")
	_check(pack.get_content_defs("entity").size() >= 3, "starter visual entities seeded")
	_check(VayloraDefs.prefab_exists("arena_ember_hall_interior") and VayloraDefs.prefab_exists("town_hearthvale_square"), "bundled seed prefabs copied to the prefab directory")
	_check(FileAccess.file_exists(prefab_dir.path_join("arena_ember_hall_interior.json")), "arena interior prefab file exists on disk")
	_check(pack.validate().is_empty(), "seeded pack validates with zero errors")
	VayloraContent.install(pack, true)
	_check(pack.get_content_defs("species").size() == 4 and pack.get_content_defs("encounter").size() == 7, "re-running install is idempotent (no duplicate seed)")

	# ------------------------------------------------------------------
	# 2. Snapshot / builders / runtime helpers.
	# ------------------------------------------------------------------
	var snapshot := pack.build_snapshot(true)
	var custom: Dictionary = snapshot.get("custom", {})
	_check(custom.has("species") and custom.has("encounter") and custom.has("biome") and custom.has("arena") and custom.has("region"), "snapshot exposes every Vaylora custom type under custom")
	var built_species: Dictionary = custom["species"].get("flameling", {})
	_check(built_species.get("base_stats", {}).get("readiness_seconds", 0.0) == 4.2 and built_species.get("feat_index", {}).has("ember_heart"), "species builder resolves base stats and feat index")
	_check(built_species.get("feat_index", {}).get("root", {}).get("ability", "") == "ember_spit", "root feat ability resolves to the species base ability")
	var flameling_ace: Dictionary = pack.build_content("creature", "flameling_ace")
	_check(flameling_ace.get("effective_stats", {}).get("hp", 0) == 90 and flameling_ace.get("effective_stats", {}).get("attack", 0) == 29, "creature builder merges species stats + modifiers + unlocked feat stat bonuses")
	_check(flameling_ace.get("effective_stats", {}).get("ap", 0) == 4 and flameling_ace.get("abilities", []).has("ember_spit"), "creature builder resolves AP modifier and granted abilities")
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
	var town_built: Dictionary = pack.build_content("town", "hearthvale")
	_check(str(town_built.get("biome_name", "")) == "Prairies de Verdant" and str(town_built.get("arena_name", "")) == "Halle de Braise" and bool(town_built.get("prefab_ok", false)), "town builder resolves biome/arena names and prefab")
	var region_built: Dictionary = pack.build_content("region", "vaylora_heartlands")
	_check(str(region_built.get("start_town_name", "")) == "Braiseval" and (region_built.get("towns", []) as Array).size() == 1, "region builder resolves start town and lists")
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
	pack.set_content_def("town", "hearthvale_test_hash", {"name": "Test", "heal": true, "reserve": true, "connections": [], "theme_color": [1, 1, 1, 1], "order_index": 1})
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
	_check(reload_errors.is_empty() and reloaded.get_content_defs("species").size() == 4, "reloaded pack validates after registering types")
	var reloaded_biome: Dictionary = reloaded.get_content_def("biome", "verdant_meadow")
	_check((reloaded_biome.get("sub_biomes", []) as Array).size() == 2 and (reloaded_biome["sub_biomes"][1]["wild_encounters"] as Array).size() == 2, "nested sub-biomes and wild tables survive save/reload")
	_check((reloaded.get_content_def("encounter", "champion_ignis").get("teams", []) as Array).size() == 9, "9-team encounter data survives save/reload")

	# Empty pack: ensure_types only, no seed.
	var empty_dir := "user://vaylora_test_empty"
	_remove_tree(empty_dir)
	var prefab_empty := "user://vaylora_test_prefabs_empty"
	_remove_tree(prefab_empty)
	VayloraDefs.prefab_dir = prefab_empty
	var empty_pack := VoxelContentPack.load_or_create(empty_dir, "res://starter_pack")
	VayloraContent.ensure_types(empty_pack)
	_check(VayloraContent.is_content_empty(empty_pack) and empty_pack.validate().is_empty(), "ensure_types alone leaves the pack empty and valid")
	empty_pack.set_content_def("ability", "x", {"name": "Bad"})
	_check(not empty_pack.validate_content_entry("ability", "x").is_empty(), "empty pack validators still run on authored data")
	VayloraDefs.prefab_dir = prefab_dir

	# ------------------------------------------------------------------
	# 4. Negative validation tests per type.
	# ------------------------------------------------------------------
	VayloraDefs.prefab_dir = prefab_dir

	# Ability
	pack.set_content_def("ability", "test_bad_ability", {
		"name": "", "element": "fire", "kind": "nuke", "target_type": "world", "ap_cost": 11,
		"range_min": 5, "range_max": 2, "line_of_sight": "yes", "area_radius": 9, "power": -1,
		"scaling_stat": "luck", "gauge_seconds": 50.0, "gauge_percent": 150.0, "status_id": "burn",
		"status_duration": 0, "cooldown": 25, "push_distance": 9,
	})
	var errs := pack.validate_content_entry("ability", "test_bad_ability")
	_check(errs.size() >= 15 and _has_error(errs, "nom") and _has_error(errs, "Élément invalide") and _has_error(errs, "portée minimale") and _has_error(errs, "rayon de zone") and (_has_error(errs, "Statut") or _has_error(errs, "statut")), "ability validator rejects every invalid field")
	pack.set_content_def("ability", "test_bad_ability", {
		"name": "Valide", "element": "neutral", "kind": "damage", "target_type": "enemy", "ap_cost": 1,
		"range_min": 0, "range_max": 1, "line_of_sight": false, "area_radius": 0, "power": 10,
		"scaling_stat": "attack", "gauge_seconds": 0.0, "gauge_percent": 0.0, "status_id": "",
		"status_duration": 1, "cooldown": 0, "push_distance": 0,
	})
	_check(pack.validate_content_entry("ability", "test_bad_ability").is_empty(), "ability validator accepts a corrected entry")
	pack.delete_content("ability", "test_bad_ability")

	# AI profile
	pack.set_content_def("ai_profile", "test_bad_ai", {
		"name": "", "archetype": "berserk", "target_policy": "boom", "movement_policy": "teleport",
		"preferred_range_min": 4, "preferred_range_max": 2, "ap_reserve": 11, "mp_reserve": 13,
		"aggression": 1.5, "caution": -0.1, "focus_fire": "yes", "use_terrain": 1,
		"avoid_end_turn_adjacent": "no", "readiness_behavior": "warp", "capture_behavior": "steal",
		"flee_hp_percent": 150, "fallback_action": "explode",
		"ability_rules": [{"ability": "nope", "priority": 200, "condition": "whenever", "threshold": -1}],
	})
	errs = pack.validate_content_entry("ai_profile", "test_bad_ai")
	_check(errs.size() >= 14 and _has_error(errs, "nom") and _has_error(errs, "Archétype") and _has_error(errs, "capacité introuvable") and _has_error(errs, "priorité"), "AI validator rejects invalid options and rules")
	pack.set_content_def("ai_profile", "test_bad_ai", {
		"name": "Valide", "archetype": "aggressive", "target_policy": "nearest", "movement_policy": "approach",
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
		"name": "", "base_form": "", "element": "fire", "role": "wizard", "rarity": 9,
		"visual_entity": "missing_visual", "model": "missing_model", "tint": "red",
		"hp": 0, "ap": 0, "mp": -1, "readiness_seconds": 0.1, "attack": -2, "defense": -3, "crit_chance": 2.0,
		"base_ability": "missing_ability", "capture_conditions": [],
		"feat_nodes": [
			{"id": "Bad ID", "name": "", "circle": 9, "kind": "bogus"},
		],
	})
	errs = pack.validate_content_entry("species", "test_bad_species")
	_check(errs.size() >= 15 and _has_error(errs, "forme de base") and _has_error(errs, "Entité visuelle introuvable") and _has_error(errs, "Capacité de base introuvable") and _has_error(errs, "condition de capture") and _has_error(errs, "cercle 0"), "species validator rejects invalid identity, stats, capture and Feat Board")
	pack.set_content_def("species", "test_bad_species", {
		"name": "Test", "base_form": "Test", "element": "neutral", "role": "striker", "rarity": 1,
		"visual_entity": "", "model": "", "tint": [1, 1, 1, 1],
		"hp": 50, "ap": 3, "mp": 3, "readiness_seconds": 4.0, "attack": 10, "defense": 10, "crit_chance": 0.05,
		"base_ability": "strike",
		"capture_conditions": [{"type": "hp_below", "value": "25", "description": ""}],
		"feat_nodes": [
			{"id": "root", "name": "Base", "circle": 0, "kind": "ability", "description": "", "requires": [], "ability": "", "stat": "hp", "modifier": 0.0, "evolution_species": "", "feat_conditions": []},
		],
	})
	_check(pack.validate_content_entry("species", "test_bad_species").is_empty(), "species validator accepts a minimal valid species with root feat")
	pack.set_content_def("species", "test_bad_species", {
		"name": "Test", "base_form": "Test", "element": "neutral", "role": "striker", "rarity": 1,
		"visual_entity": "", "model": "", "tint": [1, 1, 1, 1],
		"hp": 50, "ap": 3, "mp": 3, "readiness_seconds": 4.0, "attack": 10, "defense": 10, "crit_chance": 0.05,
		"base_ability": "strike",
		"capture_conditions": [
			{"type": "hp_below", "value": "abc"},
			{"type": "has_status", "value": ""},
			{"type": "damaged_by_element", "value": "fire"},
			{"type": "used_ability", "value": "nope"},
			{"type": "survived_turns", "value": "99"},
		],
		"feat_nodes": [
			{"id": "root", "name": "Base", "circle": 0, "kind": "ability", "description": "", "requires": [], "ability": "", "stat": "hp", "modifier": 0.0, "evolution_species": "", "feat_conditions": []},
			{"id": "dup", "name": "A", "circle": 1, "kind": "ability", "requires": [], "ability": "", "feat_conditions": []},
			{"id": "dup", "name": "B", "circle": 1, "kind": "passive", "description": "", "requires": ["ghost"], "feat_conditions": []},
			{"id": "stat0", "name": "S", "circle": 1, "kind": "stat", "requires": ["root"], "stat": "luck", "modifier": 0.0, "feat_conditions": [{"event": "bogus", "count": 0, "scope": "bogus", "target": "bogus"}]},
			{"id": "evo0", "name": "E", "circle": 0, "kind": "evolution", "requires": ["root"], "evolution_species": "test_bad_species", "feat_conditions": [{"event": "battles_won", "count": 1, "scope": "cumulative", "target": "any"}]},
			{"id": "evo_missing", "name": "E2", "circle": 2, "kind": "evolution", "requires": ["ghost"], "evolution_species": "missing_species", "feat_conditions": [{"event": "battles_won", "count": 1, "scope": "cumulative", "target": "any"}]},
			{"id": "selfreq", "name": "Self", "circle": 1, "kind": "ability", "requires": ["selfreq"], "ability": "strike", "feat_conditions": [{"event": "damage_dealt", "count": 1, "scope": "battle", "target": "single"}]},
		],
	})
	errs = pack.validate_content_entry("species", "test_bad_species")
	_check(_has_error(errs, "pourcentage de PV") and _has_error(errs, "statut obligatoire") and _has_error(errs, "élément invalide") and _has_error(errs, "capacité introuvable"), "species capture-condition validator checks type-specific values")
	_check(_has_error(errs, "identifiant de nœud en double") and _has_error(errs, "prérequis introuvable") and _has_error(errs, "capacité obligatoire") and _has_error(errs, "passif doit décrire") and _has_error(errs, "statistique invalide") and _has_error(errs, "modification de statistique") and _has_error(errs, "évolution doit être placée") and _has_error(errs, "évoluer vers elle-même") and _has_error(errs, "espèce d'évolution introuvable") and _has_error(errs, "se requérir lui-même"), "Feat Board validator rejects broken nodes, prerequisites, conditions and evolutions")
	pack.delete_content("species", "test_bad_species")
	pack.set_content_def("species", "test_no_root", {
		"name": "NoRoot", "base_form": "NoRoot", "element": "neutral", "role": "striker", "rarity": 1,
		"visual_entity": "", "model": "", "tint": [1, 1, 1, 1],
		"hp": 50, "ap": 3, "mp": 3, "readiness_seconds": 4.0, "attack": 10, "defense": 10, "crit_chance": 0.05,
		"base_ability": "strike", "capture_conditions": [{"type": "hp_below", "value": "25"}],
		"feat_nodes": [{"id": "n1", "name": "N1", "circle": 1, "kind": "stat", "requires": ["root"], "stat": "hp", "modifier": 5.0, "feat_conditions": [{"event": "damage_dealt", "count": 1, "scope": "battle", "target": "any"}]}],
	})
	_check(_has_error(pack.validate_content_entry("species", "test_no_root"), "cercle 0"), "Feat Board validator requires a circle 0 root node")
	pack.delete_content("species", "test_no_root")

	# Creature
	pack.set_content_def("creature", "test_bad_creature", {
		"name": "", "species": "missing_species", "ai_profile": "missing_ai", "role": "boss",
		"feat_nodes": ["ghost", "ghost", ""], "mod_hp": 2000, "mod_attack": -2000, "mod_defense": 0,
		"mod_ap": 9, "mod_mp": -20, "mod_readiness_seconds": 50.0, "scale": 0.1, "tint": "blue",
	})
	errs = pack.validate_content_entry("creature", "test_bad_creature")
	_check(errs.size() >= 11 and _has_error(errs, "Espèce introuvable") and _has_error(errs, "Profil d'IA introuvable") and _has_error(errs, "Rôle de créature invalide") and _has_error(errs, "Nœud de feat en double") and _has_error(errs, "mod_ap") and _has_error(errs, "échelle"), "creature validator rejects invalid references, feats and modifiers")
	pack.set_content_def("creature", "test_bad_creature", {
		"name": "Test", "species": "flameling", "ai_profile": "wild_instinct", "role": "wild",
		"feat_nodes": ["ghost"], "mod_hp": 0, "mod_attack": 0, "mod_defense": 0,
		"mod_ap": 0, "mod_mp": 0, "mod_readiness_seconds": 0.0, "scale": 1.0, "tint": [1, 1, 1, 1],
	})
	_check(_has_error(pack.validate_content_entry("creature", "test_bad_creature"), "Nœud de feat introuvable dans l'espèce flameling : ghost"), "creature feat nodes are validated against the selected species Feat Board")
	pack.set_content_def("creature", "test_bad_creature", {
		"name": "Test", "species": "flameling", "ai_profile": "wild_instinct", "role": "wild",
		"feat_nodes": ["ember_heart"], "mod_hp": 0, "mod_attack": 0, "mod_defense": 0,
		"mod_ap": 0, "mod_mp": 0, "mod_readiness_seconds": 0.0, "scale": 1.0, "tint": [1, 1, 1, 1],
	})
	_check(pack.validate_content_entry("creature", "test_bad_creature").is_empty(), "creature validator accepts a corrected entry")
	pack.delete_content("creature", "test_bad_creature")

	# Encounter
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name": "", "kind": "raid", "trainer_name": "", "arena": "missing_arena", "town": "missing_town",
		"badge_id": "", "can_flee": "yes", "teams": [],
	})
	errs = pack.validate_content_entry("encounter", "test_bad_encounter")
	_check(_has_error(errs, "nom") and _has_error(errs, "Type de combat invalide") and _has_error(errs, "Arène introuvable") and _has_error(errs, "Ville introuvable") and _has_error(errs, "9 équipes"), "encounter validator rejects invalid identity, links and team count")
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name": "Wild test", "kind": "wild", "trainer_name": "", "arena": "", "town": "", "badge_id": "",
		"can_flee": false,
		"teams": [
			{"creatures": []}, {"creatures": ["ghost"]}, {"creatures": ["flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild", "flameling_wild"]},
			{"creatures": [""]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []},
		],
	})
	errs = pack.validate_content_entry("encounter", "test_bad_encounter")
	_check(_has_error(errs, "can_flee = true") and _has_error(errs, "Équipe 1") and _has_error(errs, "créature introuvable") and _has_error(errs, "6 créatures au maximum") and _has_error(errs, "créature en double") and _has_error(errs, "emplacement de créature vide"), "encounter validator enforces wild flee, max 6, unique/known creatures and non-empty slots")
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name": "Wild valid", "kind": "wild", "trainer_name": "", "arena": "", "town": "", "badge_id": "",
		"can_flee": true, "teams": [{"creatures": ["flameling_wild"]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}],
	})
	_check(pack.validate_content_entry("encounter", "test_bad_encounter").is_empty(), "wild encounter is valid with only team 1 composed and can_flee true")
	pack.set_content_def("encounter", "test_bad_encounter", {
		"name": "Trainer missing name", "kind": "trainer", "trainer_name": "", "arena": "", "town": "", "badge_id": "",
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
		"name": "League bad", "kind": "league_elite", "trainer_name": "X", "arena": "", "town": "", "badge_id": "",
		"can_flee": true, "teams": [{"creatures": ["flameling_ace"]}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}, {"creatures": []}],
	})
	errs = pack.validate_content_entry("encounter", "test_league_bad")
	_check(_has_error(errs, "can_flee = false") and _has_error(errs, "Équipe 2"), "league encounters require 9 teams and cannot be fled")
	pack.delete_content("encounter", "test_league_bad")

	# Arena
	pack.set_content_def("arena", "test_bad_arena", {
		"name": "", "town": "ghost_town", "biome": "ghost_biome", "champion": "trainer_lyra",
		"interior_prefab": "missing_prefab", "interior_marker": "", "exterior_prefab": "bad prefab",
		"badge_id": "", "badge_name": "", "theme_color": "red", "order_index": 1000,
	})
	errs = pack.validate_content_entry("arena", "test_bad_arena")
	_check(errs.size() >= 9 and _has_error(errs, "Ville introuvable") and _has_error(errs, "Biome introuvable") and _has_error(errs, "doit être de type champion") and _has_error(errs, "Prefab intérieur introuvable") and _has_error(errs, "identifiant de prefab invalide") and _has_error(errs, "badge"), "arena validator rejects invalid links, prefab, badge and theme")
	pack.set_content_def("arena", "test_bad_arena", {
		"name": "Valide", "town": "hearthvale", "biome": "verdant_meadow", "champion": "champion_ignis",
		"interior_prefab": "arena_ember_hall_interior", "interior_marker": "entry", "exterior_prefab": "",
		"badge_id": "badge_ember", "badge_name": "Badge Braise", "theme_color": [1, 0.5, 0.2, 1], "order_index": 1,
	})
	_check(pack.validate_content_entry("arena", "test_bad_arena").is_empty(), "arena validator accepts a valid arena with an existing interior prefab")
	pack.delete_content("arena", "test_bad_arena")

	# Town
	pack.set_content_def("town", "test_bad_town", {
		"name": "", "biome": "ghost", "arena": "ghost_arena", "prefab": "missing_prefab",
		"heal": "yes", "reserve": 1, "connections": ["test_bad_town", "ghost_town", "hearthvale", "hearthvale"],
		"theme_color": "blue", "order_index": -1,
	})
	errs = pack.validate_content_entry("town", "test_bad_town")
	_check(errs.size() >= 8 and _has_error(errs, "Biome introuvable") and _has_error(errs, "Arène introuvable") and _has_error(errs, "Prefab de ville introuvable") and _has_error(errs, "elle-même") and _has_error(errs, "Ville connectée introuvable") and _has_error(errs, "Connexion en double"), "town validator rejects invalid links, services and connections")
	pack.set_content_def("town", "test_bad_town", {
		"name": "Valide", "biome": "verdant_meadow", "arena": "arena_ember_hall", "prefab": "town_hearthvale_square",
		"spawn_marker": "spawn", "heal": true, "reserve": true, "connections": ["hearthvale"],
		"theme_color": [1, 0.7, 0.3, 1], "music": "", "order_index": 2,
	})
	_check(pack.validate_content_entry("town", "test_bad_town").is_empty(), "town validator accepts a valid town")
	pack.delete_content("town", "test_bad_town")

	# Biome
	pack.set_content_def("biome", "test_bad_biome", {
		"name": "", "temperature": 2.0, "humidity": -1.0, "weather": "any", "surface_voxel": "ghost",
		"grass_tint": "green", "tree_density": 99,
		"sub_biomes": [
			{"id": "Bad ID", "name": "", "weight": 0.0, "min_badges": 5, "max_badges": 2, "encounter_rate": 200.0, "surface_voxel": "ghost", "wild_encounters": []},
			{"id": "dup", "name": "A", "weight": 1.0, "min_badges": 0, "max_badges": 8, "encounter_rate": 10.0, "surface_voxel": "", "wild_encounters": [
				{"encounter": "ghost", "weight": 0.0, "min_badges": 0, "max_badges": 8, "time": "noon", "weather": "hail"},
				{"encounter": "trainer_lyra", "weight": 1.0, "min_badges": 6, "max_badges": 3, "time": "day", "weather": "clear"},
			]},
			{"id": "dup", "name": "B", "weight": 1.0, "min_badges": 0, "max_badges": 8, "encounter_rate": 10.0, "surface_voxel": "", "wild_encounters": [
				{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
				{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
			]},
		],
	})
	errs = pack.validate_content_entry("biome", "test_bad_biome")
	_check(errs.size() >= 16 and _has_error(errs, "température") and _has_error(errs, "humidité") and _has_error(errs, "Météo invalide") and _has_error(errs, "Voxel de surface introuvable") and _has_error(errs, "au moins un combat sauvage") and _has_error(errs, "identifiant de sous-biome en double") and _has_error(errs, "n'est pas de type sauvage") and _has_error(errs, "combat en double") and _has_error(errs, "min_badges ne peut pas dépasser"), "biome validator rejects invalid climate, sub-biomes and wild tables")
	pack.set_content_def("biome", "test_bad_biome", {
		"name": "Valide", "temperature": 0.0, "humidity": 0.5, "weather": "clear", "surface_voxel": "grass",
		"grass_tint": [0.4, 0.7, 0.3, 1], "tree_density": 5,
		"sub_biomes": [
			{"id": "sub_a", "name": "A", "description": "", "weight": 1.0, "min_badges": 0, "max_badges": 8, "encounter_rate": 15.0, "surface_voxel": "", "wild_encounters": [
				{"encounter": "wild_flameling", "weight": 1.0, "min_badges": 0, "max_badges": 8, "time": "any", "weather": "any"},
			]},
		],
	})
	_check(pack.validate_content_entry("biome", "test_bad_biome").is_empty(), "biome validator accepts a valid biome with sub-biome wild table")
	pack.delete_content("biome", "test_bad_biome")

	# Region
	pack.set_content_def("region", "test_bad_region", {
		"name": "", "start_town": "ghost", "seed": "abc", "order_index": 1000,
		"towns": [], "biomes": ["ghost"], "arenas": ["ghost", "ghost"], "neighbors": ["test_bad_region", "ghost"],
	})
	errs = pack.validate_content_entry("region", "test_bad_region")
	_check(errs.size() >= 7 and _has_error(errs, "Ville de départ introuvable") and _has_error(errs, "au moins un élément") and _has_error(errs, "référence introuvable") and _has_error(errs, "référence en double") and _has_error(errs, "voisine d'elle-même"), "region validator rejects invalid start town, lists and neighbors")
	pack.set_content_def("region", "test_bad_region", {
		"name": "Valide", "start_town": "hearthvale", "seed": 12, "order_index": 1,
		"towns": ["hearthvale"], "biomes": ["verdant_meadow"], "arenas": ["arena_ember_hall"], "neighbors": [],
	})
	_check(pack.validate_content_entry("region", "test_bad_region").is_empty(), "region validator accepts a valid region")
	pack.set_content_def("region", "test_bad_region", {
		"name": "Valide", "start_town": "hearthvale", "seed": 12, "order_index": 1,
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
