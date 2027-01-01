class_name VayloraDefs
extends RefCounted
## Shared Vaylora content definitions: content type ids, option choices, stable labels and
## small runtime helpers (team selection, prefab lookup). Kept free of framework imports so
## validators, seed data and creator pages can all reference it without cycles.

const TYPE_VISUAL_EFFECT := "visual_effect"
const TYPE_PASSIVE := "passive"
const TYPE_ABILITY := "ability"
const TYPE_SPECIES := "species"
const TYPE_AI := "ai_profile"
const TYPE_CREATURE := "creature"
const TYPE_ENCOUNTER := "encounter"
const TYPE_ARENA := "arena"
const TYPE_TOWN := "town"
const TYPE_BIOME := "biome"
const TYPE_REGION := "region"

const ALL_TYPES := [
	TYPE_VISUAL_EFFECT, TYPE_PASSIVE, TYPE_ABILITY, TYPE_SPECIES, TYPE_AI, TYPE_CREATURE,
	TYPE_ENCOUNTER, TYPE_ARENA, TYPE_TOWN, TYPE_BIOME, TYPE_REGION,
]

const TYPE_SPECS := {
	TYPE_VISUAL_EFFECT: {"folder": "visual_effects", "label": "Effet visuel", "plural": "Effets visuels"},
	TYPE_PASSIVE: {"folder": "passives", "label": "Passif", "plural": "Passifs"},
	TYPE_ABILITY: {"folder": "abilities", "label": "Attaque", "plural": "Attaques"},
	TYPE_SPECIES: {"folder": "species", "label": "Espèce", "plural": "Espèces"},
	TYPE_AI: {"folder": "ai_profiles", "label": "IA de créature", "plural": "IA de créatures"},
	TYPE_CREATURE: {"folder": "creatures", "label": "Créature unique", "plural": "Créatures uniques"},
	TYPE_ENCOUNTER: {"folder": "encounters", "label": "Combat", "plural": "Combats"},
	TYPE_ARENA: {"folder": "arenas", "label": "Arène", "plural": "Arènes"},
	TYPE_TOWN: {"folder": "towns", "label": "Ville", "plural": "Villes"},
	TYPE_BIOME: {"folder": "biomes", "label": "Biome", "plural": "Biomes"},
	TYPE_REGION: {"folder": "regions", "label": "Région", "plural": "Régions"},
}

const PAGE_ABILITY := "abilities"
const PAGE_VISUAL_EFFECT := "visual_effects"
const PAGE_PASSIVE := "passives"
const PAGE_SPECIES := "species"
const PAGE_CREATURE := "creatures"
const PAGE_AI := "ai_profiles"
const PAGE_ENCOUNTER := "encounters"
const PAGE_ARENA := "arenas"
const PAGE_TOWN := "towns"
const PAGE_BIOME := "biomes"
const PAGE_REGION := "regions"

const TEAM_COUNT := 9
const MAX_TEAM_MEMBERS := 6
const MAX_BADGES := 8

const TEAM_TIER_LABELS := [
	"0 badge",
	"1 badge",
	"2 badges",
	"3 badges",
	"4 badges",
	"5 badges",
	"6 badges",
	"7 badges",
	"8 badges",
]

const ELEMENT_CHOICES := [
	{"id": "neutral", "label": "Neutre"},
	{"id": "flame", "label": "Braise"},
	{"id": "tide", "label": "Onde"},
	{"id": "leaf", "label": "Feuille"},
	{"id": "stone", "label": "Roche"},
	{"id": "storm", "label": "Tempête"},
	{"id": "umbra", "label": "Ombre"},
	{"id": "light", "label": "Lumière"},
]

const ABILITY_KIND_CHOICES := [
	{"id": "damage", "label": "Dégâts"},
	{"id": "heal", "label": "Soin"},
	{"id": "status", "label": "Statut"},
	{"id": "gauge", "label": "Jauge de readiness"},
	{"id": "buff", "label": "Bonus"},
	{"id": "debuff", "label": "Malus"},
	{"id": "shield", "label": "Bouclier"},
	{"id": "push", "label": "Poussée"},
	{"id": "pull", "label": "Attirance"},
	{"id": "swap", "label": "Échange de position"},
]

const TARGET_TYPE_CHOICES := [
	{"id": "enemy", "label": "Ennemi"},
	{"id": "ally", "label": "Allié"},
	{"id": "self", "label": "Soi-même"},
	{"id": "tile", "label": "Tuile"},
	{"id": "any", "label": "Toute cible"},
]

const DAMAGE_TYPE_CHOICES := [
	{"id": "physical", "label": "Physique"},
	{"id": "elemental", "label": "Élémentaire"},
	{"id": "true", "label": "Pure"},
]

const SCALING_STAT_CHOICES := [
	{"id": "attack", "label": "Attaque"},
	{"id": "defense", "label": "Défense"},
	{"id": "readiness_seconds", "label": "Readiness"},
	{"id": "none", "label": "Aucune"},
]

const ROLE_CHOICES := [
	{"id": "striker", "label": "Frappeur"},
	{"id": "bruiser", "label": "Briseur"},
	{"id": "tank", "label": "Gardien"},
	{"id": "support", "label": "Soutien"},
	{"id": "controller", "label": "Contrôleur"},
	{"id": "skirmisher", "label": "Escarmoucheur"},
]

const CREATURE_ROLE_CHOICES := [
	{"id": "wild", "label": "Sauvage"},
	{"id": "trainer", "label": "Dresseur"},
	{"id": "champion", "label": "Champion"},
	{"id": "league", "label": "Ligue"},
	{"id": "ace", "label": "Ace / Boss"},
]

const CAPTURE_TYPE_CHOICES := [
	{"id": "hp_below", "label": "PV sous un pourcentage"},
	{"id": "hp_above", "label": "PV au-dessus d'un pourcentage"},
	{"id": "has_status", "label": "Porte un statut"},
	{"id": "no_status", "label": "Sans aucun statut"},
	{"id": "survived_turns", "label": "Survit depuis N tours"},
	{"id": "adjacent_enemies_max", "label": "Au plus N ennemis adjacents"},
	{"id": "adjacent_allies_min", "label": "Au moins N alliés adjacents"},
	{"id": "damaged_by_element", "label": "Touché par un élément"},
	{"id": "used_ability", "label": "A utilisé une attaque"},
	{"id": "alone", "label": "Isolé (aucun allié adjacent)"},
]

const FEAT_KIND_CHOICES := [
	{"id": "passive", "label": "Passif"},
	{"id": "ability", "label": "Capacité"},
	{"id": "stat", "label": "Statistique"},
	{"id": "form", "label": "Nouvelle forme"},
]

const FEAT_REWARD_TYPE_CHOICES := [
	{"id": "passive", "label": "Passif"},
	{"id": "ability", "label": "Capacité"},
	{"id": "stat", "label": "Statistique"},
	{"id": "form", "label": "Nouvelle forme"},
]

const FEAT_STAT_CHOICES := [
	{"id": "hp", "label": "PV"},
	{"id": "attack", "label": "Attaque"},
	{"id": "defense", "label": "Défense"},
	{"id": "ap", "label": "AP"},
	{"id": "mp", "label": "MP"},
	{"id": "readiness_seconds", "label": "Readiness (secondes)"},
]

const FEAT_EVENT_CHOICES := [
	{"id": "damage_dealt", "label": "Dégâts infligés"},
	{"id": "damage_taken", "label": "Dégâts subis"},
	{"id": "healing_done", "label": "Soins prodigués"},
	{"id": "status_applied", "label": "Statuts appliqués"},
	{"id": "enemies_affected", "label": "Ennemis affectés"},
	{"id": "turns_survived", "label": "Tours survécus"},
	{"id": "battles_won", "label": "Combats remportés"},
	{"id": "captures", "label": "Captures réussies"},
	{"id": "ko_enemies", "label": "Ennemis mis à terre"},
]

const FEAT_SCOPE_CHOICES := [
	{"id": "cumulative", "label": "Cumulatif"},
	{"id": "battle", "label": "Un seul combat"},
	{"id": "turn", "label": "Un seul tour"},
	{"id": "action", "label": "Une seule action"},
]

const FEAT_TARGET_CHOICES := [
	{"id": "single", "label": "Cible unique"},
	{"id": "multi", "label": "Multi-cibles combinées"},
	{"id": "any", "label": "Peu importe"},
]

const AI_ARCHETYPE_CHOICES := [
	{"id": "aggressive", "label": "Agressif"},
	{"id": "defensive", "label": "Défensif"},
	{"id": "support", "label": "Soutien"},
	{"id": "controller", "label": "Contrôleur"},
	{"id": "opportunist", "label": "Opportuniste"},
	{"id": "scripted", "label": "Scripté"},
]

const AI_TARGET_CHOICES := [
	{"id": "nearest", "label": "Le plus proche"},
	{"id": "lowest_hp", "label": "PV les plus bas"},
	{"id": "lowest_hp_percent", "label": "Pourcentage de PV le plus bas"},
	{"id": "highest_attack", "label": "Attaque la plus haute"},
	{"id": "lowest_defense", "label": "Défense la plus basse"},
	{"id": "support_first", "label": "Soutiens d'abord"},
	{"id": "focus_marked", "label": "Cible marquée"},
	{"id": "random", "label": "Aléatoire"},
]

const AI_MOVEMENT_CHOICES := [
	{"id": "approach", "label": "Approcher"},
	{"id": "keep_range", "label": "Garder ses distances"},
	{"id": "kite", "label": "Kiter"},
	{"id": "hold", "label": "Rester en place"},
	{"id": "flank", "label": "Contourner"},
	{"id": "escort", "label": "Escorter un allié"},
]

const AI_READINESS_CHOICES := [
	{"id": "ignore", "label": "Ignorer la jauge"},
	{"id": "accelerate_self", "label": "Accélérer sa propre jauge"},
	{"id": "delay_enemies", "label": "Retarder les ennemis"},
	{"id": "transfer_to_ally", "label": "Transférer à un allié"},
]

const AI_CAPTURE_CHOICES := [
	{"id": "ignore", "label": "Ignorer"},
	{"id": "avoid_marked", "label": "Éviter les cibles marquées"},
	{"id": "pursue_marked", "label": "Poursuivre les cibles marquées"},
	{"id": "protect_others", "label": "Protéger les autres"},
]

const AI_FALLBACK_CHOICES := [
	{"id": "end_turn", "label": "Terminer le tour"},
	{"id": "basic_attack", "label": "Attaque de base"},
	{"id": "move_then_attack", "label": "Bouger puis attaquer"},
]

const AI_RULE_CONDITION_CHOICES := [
	{"id": "always", "label": "Toujours"},
	{"id": "enemy_below_hp", "label": "Ennemi sous X % PV"},
	{"id": "ally_below_hp", "label": "Allié sous X % PV"},
	{"id": "target_has_status", "label": "Cible porte un statut"},
	{"id": "self_has_status", "label": "Soi-même porte un statut"},
	{"id": "enemy_count_at_least", "label": "Au moins N ennemis"},
	{"id": "off_cooldown", "label": "Hors cooldown"},
]

const RANGE_SHAPE_CHOICES := [
	{"id": "single", "label": "Cible unique"},
	{"id": "line", "label": "Ligne"},
	{"id": "diagonal", "label": "Diagonale"},
	{"id": "circle", "label": "Cercle"},
	{"id": "cone", "label": "Cône"},
	{"id": "cross", "label": "Croix"},
]

const AREA_SHAPE_CHOICES := [
	{"id": "none", "label": "Aucune"},
	{"id": "circle", "label": "Cercle"},
	{"id": "line", "label": "Ligne"},
	{"id": "diagonal", "label": "Diagonale"},
	{"id": "cone", "label": "Cône"},
	{"id": "cross", "label": "Croix"},
]

const EFFECT_TYPE_CHOICES := [
	{"id": "damage", "label": "Dégâts"},
	{"id": "heal", "label": "Soin"},
	{"id": "status", "label": "Statut"},
	{"id": "gauge", "label": "Jauge readiness"},
	{"id": "shield", "label": "Bouclier"},
	{"id": "buff", "label": "Bonus"},
	{"id": "debuff", "label": "Malus"},
	{"id": "push", "label": "Poussée"},
	{"id": "pull", "label": "Attirance"},
	{"id": "swap", "label": "Échange de position"},
	{"id": "cleanse", "label": "Dissipation"},
]

const EFFECT_TIMING_CHOICES := [
	{"id": "on_cast", "label": "Au lancement de l'attaque"},
	{"id": "on_hit", "label": "À l'impact (attaque reçue / infligée)"},
	{"id": "on_attack_cast", "label": "Quand la créature lance une attaque"},
	{"id": "on_attack_received", "label": "Quand la créature reçoit une attaque"},
	{"id": "on_turn_start", "label": "Au début du tour"},
	{"id": "on_turn_end", "label": "À la fin du tour"},
	{"id": "on_spend_ap", "label": "Quand un AP est dépensé"},
	{"id": "on_spend_mp", "label": "Quand un MP est dépensé"},
	{"id": "on_damage_dealt", "label": "Après avoir infligé des dégâts"},
	{"id": "on_damage_taken", "label": "Après avoir subi des dégâts"},
	{"id": "on_heal_done", "label": "Après avoir soigné"},
	{"id": "on_status_applied", "label": "Après avoir appliqué un statut"},
	{"id": "on_enemy_ko", "label": "Quand un ennemi est mis à terre"},
	{"id": "on_ally_damaged", "label": "Quand un allié subit des dégâts"},
	{"id": "on_low_hp", "label": "Sous 50 % de PV"},
	{"id": "on_capture_ready", "label": "Quand la condition de capture est remplie"},
]

const ENCOUNTER_KIND_CHOICES := [
	{"id": "wild", "label": "Sauvage"},
	{"id": "trainer", "label": "Dresseur"},
	{"id": "champion", "label": "Champion d'arène"},
	{"id": "league_elite", "label": "Élite de la Ligue"},
	{"id": "league_champion", "label": "Champion de la Ligue"},
]

const BIOME_WEATHER_CHOICES := [
	{"id": "clear", "label": "Dégagé"},
	{"id": "rain", "label": "Pluie"},
	{"id": "snow", "label": "Neige"},
	{"id": "storm", "label": "Tempête"},
	{"id": "fog", "label": "Brouillard"},
]

const ENCOUNTER_WEATHER_CHOICES := [
	{"id": "any", "label": "Toutes météos"},
	{"id": "clear", "label": "Dégagé"},
	{"id": "rain", "label": "Pluie"},
	{"id": "snow", "label": "Neige"},
	{"id": "storm", "label": "Tempête"},
	{"id": "fog", "label": "Brouillard"},
]

const TIME_CHOICES := [
	{"id": "any", "label": "Tout le temps"},
	{"id": "day", "label": "Jour"},
	{"id": "night", "label": "Nuit"},
]

## Directory containing Studio prefabs used to validate arena/town prefab references.
## Games/tests may override it before validating content.
static var prefab_dir: String = PrefabStore.DEFAULT_DIR


static func normalize_feat_kind(value: String) -> String:
	return "form" if value == "evolution" else value


static func choice_ids(choices: Array) -> Array:
	var ids: Array = []
	for choice in choices:
		if choice is Dictionary:
			ids.append(str(choice.get("id", "")))
		else:
			ids.append(str(choice))
	return ids


static func is_choice(choices: Array, value) -> bool:
	return choice_ids(choices).has(str(value))


static func choice_label(choices: Array, value: String) -> String:
	for choice in choices:
		if choice is Dictionary:
			if str(choice.get("id", "")) == value:
				return str(choice.get("label", value))
		elif str(choice) == value:
			return value
	return value


static func _format_signed(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return "%+d" % int(round(value))
	if absf(value * 10.0 - round(value * 10.0)) < 0.0001:
		return "%+.1f" % value
	return "%+.2f" % value


static func _lower_first(text: String) -> String:
	if text == "":
		return text
	return text.substr(0, 1).to_lower() + text.substr(1)


## Builds the French description of one effect from its type, timing and values.
static func describe_effect(effect: Dictionary) -> String:
	var effect_type := str(effect.get("type", ""))
	match effect_type:
		"damage":
			var damage_type_id := str(effect.get("damage_type", "elemental"))
			var damage_type := choice_label(DAMAGE_TYPE_CHOICES, damage_type_id).to_lower()
			if damage_type_id == "physical":
				damage_type += "s"
			elif damage_type_id == "elemental":
				damage_type += "s"
			elif damage_type_id == "true":
				damage_type = "purs"
			var details: Array = []
			var scaling := str(effect.get("scaling_stat", "attack"))
			if scaling != "none":
				details.append("échelle %s" % choice_label(SCALING_STAT_CHOICES, scaling))
			var accuracy := int(round(float(effect.get("accuracy", 100))))
			if accuracy != 100:
				details.append("précision %d %%" % accuracy)
			var hits := int(round(float(effect.get("hits", 1))))
			if hits > 1:
				details.append("%d coups" % hits)
			if not bool(effect.get("crit_allowed", true)):
				details.append("sans critique")
			return "inflige %d dégâts %s%s" % [int(round(float(effect.get("power", 1)))), damage_type, (" (" + ", ".join(details) + ")") if not details.is_empty() else ""]
		"heal":
			var heal_scaling := str(effect.get("scaling_stat", "none"))
			var heal_suffix := ""
			if heal_scaling != "none":
				heal_suffix = " (échelle %s)" % choice_label(SCALING_STAT_CHOICES, heal_scaling)
			return "soigne %d PV%s" % [int(round(float(effect.get("power", 1)))), heal_suffix]
		"status":
			return "applique le statut %s pendant %d tour(s) (%d %% de chance)" % [
				str(effect.get("status_id", "")),
				int(round(float(effect.get("duration", 1)))),
				int(round(float(effect.get("chance", 100)))),
			]
		"gauge":
			var gauge_parts: Array = []
			var gauge_seconds := float(effect.get("seconds", 0.0))
			var gauge_percent := float(effect.get("percent", 0.0))
			if not is_zero_approx(gauge_seconds):
				gauge_parts.append("%s s" % _format_signed(gauge_seconds))
			if not is_zero_approx(gauge_percent):
				gauge_parts.append("%s %%" % _format_signed(gauge_percent))
			if gauge_parts.is_empty():
				gauge_parts.append("0 s")
			return "modifie la jauge de readiness (%s)" % ", ".join(gauge_parts)
		"shield":
			var shield_scaling := str(effect.get("scaling_stat", "defense"))
			var shield_suffix := ""
			if shield_scaling != "none":
				shield_suffix = " (échelle %s)" % choice_label(SCALING_STAT_CHOICES, shield_scaling)
			return "accorde un bouclier de %d%s pendant %d tour(s)" % [
				int(round(float(effect.get("power", 1)))),
				shield_suffix,
				int(round(float(effect.get("duration", 2)))),
			]
		"buff", "debuff":
			var verb := "accorde" if effect_type == "buff" else "applique"
			return "%s %s %s pendant %d tour(s) (%d %% de chance)" % [
				verb,
				_format_signed(float(effect.get("modifier", 0.0))),
				choice_label(FEAT_STAT_CHOICES, str(effect.get("stat", "hp"))),
				int(round(float(effect.get("duration", 2)))),
				int(round(float(effect.get("chance", 100)))),
			]
		"push":
			return "repousse la cible de %d tuile(s)" % int(round(float(effect.get("distance", 1))))
		"pull":
			return "attire la cible de %d tuile(s)" % int(round(float(effect.get("distance", 1))))
		"swap":
			return "échange la position de la cible avec le lanceur"
		"cleanse":
			return "dissipe %d statut(s)" % int(round(float(effect.get("count", 1))))
	return "applique l'effet %s" % (effect_type if effect_type != "" else "inconnu")


## Builds the automatic description by iterating the ordered effects list. Each effect
## becomes one sentence prefixed by its application timing.
static func describe_effects(effects, fallback_timing: String = "on_hit") -> String:
	if not (effects is Array) or (effects as Array).is_empty():
		return "Aucun effet."
	var sentences: Array = []
	for effect_variant in effects:
		if not (effect_variant is Dictionary):
			continue
		var effect: Dictionary = effect_variant
		var timing := str(effect.get("timing", fallback_timing))
		if timing == "":
			timing = fallback_timing
		var timing_label := choice_label(EFFECT_TIMING_CHOICES, timing)
		sentences.append("%s : %s." % [timing_label, _lower_first(describe_effect(effect))])
	return " ".join(sentences) if not sentences.is_empty() else "Aucun effet."


static func is_identifier(text: String) -> bool:
	return text != "" and VoxelContentPack.slug(text, "") == text


static func empty_teams() -> Array:
	var teams: Array = []
	for _index in TEAM_COUNT:
		teams.append({"creatures": []})
	return teams


static func normalize_teams(raw) -> Array:
	var teams: Array = []
	var source: Array = raw if raw is Array else []
	for index in TEAM_COUNT:
		var entry: Dictionary = {}
		if index < source.size() and source[index] is Dictionary:
			entry = source[index]
		var members: Array = []
		var raw_members = entry.get("creatures", [])
		if raw_members is Array:
			for member in raw_members:
				members.append(str(member))
		teams.append({"creatures": members})
	return teams


static func team_tier_label(index: int) -> String:
	if index >= 0 and index < TEAM_TIER_LABELS.size():
		return TEAM_TIER_LABELS[index]
	return "%d badges" % index


## Returns the team played against `badges` held badges. Index 0..7 maps to 0..7 badges,
## index 8 maps to 8+ badges. Empty tiers fall back to the nearest lower authored tier;
## wild encounters only author the first tier in the seed data.
static func team_for_badges(encounter: Dictionary, badges: int) -> Array:
	var teams := normalize_teams(encounter.get("teams", []))
	var wanted := clampi(badges, 0, TEAM_COUNT - 1)
	for index in range(wanted, -1, -1):
		var members: Array = teams[index].get("creatures", [])
		if not members.is_empty():
			return members.duplicate()
	return []


static func prefab_path(prefab_id: String) -> String:
	return prefab_dir.path_join(PrefabStore.sanitize_id(prefab_id) + ".json")


static func prefab_exists(prefab_id: String) -> bool:
	var clean := prefab_id.strip_edges()
	if clean == "":
		return false
	return FileAccess.file_exists(prefab_path(clean))


static func load_prefab(prefab_id: String) -> Dictionary:
	var clean := prefab_id.strip_edges()
	if clean == "":
		return {}
	var result := PrefabStore.load_file(prefab_path(clean))
	if not bool(result.get("ok", false)):
		return {}
	var data = result.get("data", {})
	return data if data is Dictionary else {}
