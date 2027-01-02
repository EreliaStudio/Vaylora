class_name VayloraDefs
extends RefCounted
## Shared Vaylora content definitions: content type ids, option choices, stable labels and
## small runtime helpers (team selection, prefab lookup). Kept free of framework imports so
## validators, seed data and creator pages can all reference it without cycles.

const I18n = preload("res://game/content/vaylora_i18n.gd")

const TYPE_ABILITY := "ability"
const TYPE_STATUS := "status"
const TYPE_SPECIES := "species"
const TYPE_AI := "ai_profile"
const TYPE_CREATURE := "creature"
const TYPE_ENCOUNTER := "encounter"
const TYPE_ARENA := "arena"
const TYPE_TOWN := "town"
const TYPE_BIOME := "biome"
const TYPE_REGION := "region"

const ALL_TYPES := [
	TYPE_ABILITY, TYPE_STATUS, TYPE_SPECIES, TYPE_AI, TYPE_CREATURE, TYPE_ENCOUNTER,
	TYPE_ARENA, TYPE_TOWN, TYPE_BIOME, TYPE_REGION,
]

const TYPE_SPECS := {
	TYPE_ABILITY: {"folder": "abilities", "label": "Attaque", "plural": "Attaques"},
	TYPE_STATUS: {"folder": "statuses", "label": "Passif / Statut", "plural": "Passifs & Statuts"},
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
const PAGE_STATUS := "statuses"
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

const TARGET_TYPE_CHOICES := [
	{"id": "enemy", "label": "Ennemi"},
	{"id": "ally", "label": "Allié"},
	{"id": "self", "label": "Soi-même"},
	{"id": "tile", "label": "Tuile"},
	{"id": "any", "label": "Toute cible"},
]

const DAMAGE_TYPE_CHOICES := [
	{"id": "physical", "label": "Physique"},
	{"id": "magical", "label": "Magique"},
]

const RATIO_STAT_CHOICES := [
	{"id": "force", "label": "Force"},
	{"id": "puissance", "label": "Puissance"},
]

const EFFECT_SOURCE_TYPE_CHOICES := [
	{"id": "flat", "label": "Flat"},
	{"id": "ratio", "label": "Ratio"},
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
	{"id": "damaged_by_damage_type", "label": "Touché par un type de dégâts"},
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

const STAT_CHOICES := [
	{"id": "hp", "label": "PV"},
	{"id": "force", "label": "Force"},
	{"id": "puissance", "label": "Puissance"},
	{"id": "defense", "label": "Défense"},
	{"id": "resistance", "label": "Résistance"},
	{"id": "esquive", "label": "Esquive"},
	{"id": "precision", "label": "Précision"},
	{"id": "ap", "label": "AP"},
	{"id": "mp", "label": "MP"},
	{"id": "readiness_seconds", "label": "Readiness (secondes)"},
	{"id": "crit_chance", "label": "Chance de critique (%)"},
]

const TRAIT_KIND_PASSIVE := "passive"
const TRAIT_KIND_STATUS := "status"

const TRAIT_KIND_CHOICES := [
	{"id": "passive", "label": "Passif"},
	{"id": "status", "label": "Statut"},
]

const STATUS_STACKING_CHOICES := [
	{"id": "refresh", "label": "Rafraîchir la durée"},
	{"id": "stack", "label": "Empiler (max_stacks)"},
	{"id": "independent", "label": "Instances indépendantes"},
]

const STATUS_TICK_PHASE_CHOICES := [
	{"id": "turn_start", "label": "Début du tour"},
	{"id": "turn_end", "label": "Fin du tour"},
]

const STATUS_DURATION_UNIT_CHOICES := [
	{"id": "turns", "label": "Tours"},
	{"id": "seconds", "label": "Secondes"},
]

const DURATION_UNIT_INFINITE := "infinite"

const STATUS_RESTRICTION_CHOICES := [
	{"id": "prevents_move", "label": "Empêche le déplacement"},
	{"id": "prevents_action", "label": "Empêche les actions"},
	{"id": "guaranteed_evasion", "label": "Esquive garantie (esquive toutes les attaques)"},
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
	{"id": "highest_attack", "label": "Force/Puissance les plus hautes"},
	{"id": "lowest_defense", "label": "Défense la plus basse"},
	{"id": "support_first", "label": "Soutiens d'abord"},
	{"id": "focus_marked", "label": "Cible marquée"},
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

const PASSIVE_EFFECT_TARGET_CHOICES := [
	{"id": "self", "label": "Porteur (caster)"},
	{"id": "trigger_target", "label": "Cible du déclencheur"},
	{"id": "event_source", "label": "Source de l'événement"},
	{"id": "all_allies", "label": "Tous les alliés"},
	{"id": "all_enemies", "label": "Tous les ennemis"},
]

const EFFECT_TYPE_CHOICES := [
	{"id": "damage", "label": "Infliger des dégâts"},
	{"id": "heal", "label": "Appliquer un soin"},
	{"id": "status", "label": "Appliquer un statut"},
	{"id": "remove_status", "label": "Retirer un statut"},
	{"id": "gauge", "label": "Modifier la jauge de readiness"},
	{"id": "shield", "label": "Donner un bouclier"},
	{"id": "buff", "label": "Don de statistique"},
	{"id": "debuff", "label": "Malus de statistique"},
	{"id": "push", "label": "Repousser la cible"},
	{"id": "pull", "label": "Attirer la cible"},
	{"id": "swap", "label": "Échanger les positions"},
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

const TRAIT_EFFECT_TIMING_CHOICES := [
	{"id": "on_apply", "label": "À l'application"},
	{"id": "before_attack_received", "label": "Avant de subir une attaque"},
	{"id": "on_attack_received", "label": "Quand la créature reçoit une attaque"},
	{"id": "on_attack_cast", "label": "Quand la créature lance une attaque"},
	{"id": "on_cast", "label": "Au lancement de l'attaque"},
	{"id": "on_hit", "label": "À l'impact (attaque reçue / infligée)"},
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


## Returns the calculation sources of a damage/heal/shield effect. New content stores a
## `sources` array (`{type: "flat", value}` / `{type: "ratio", value, stat}`); legacy
## `power` + `ratios` (percent) fields are converted on read (ratio % / 100).
static func effect_sources(effect: Dictionary) -> Array:
	if effect.has("sources"):
		return (effect["sources"] as Array).duplicate(true) if effect["sources"] is Array else []
	var result: Array = []
	var raw_power = effect.get("power", null)
	if (raw_power is int or raw_power is float) and float(raw_power) > 0.0:
		result.append({"type": "flat", "value": int(round(float(raw_power)))})
	var has_ratio_list := false
	if effect.get("ratios") is Array:
		has_ratio_list = true
		for ratio_variant in effect.get("ratios", []):
			if not (ratio_variant is Dictionary):
				continue
			var ratio: Dictionary = ratio_variant
			var stat_id := str(ratio.get("stat", ""))
			if stat_id == "attack":
				stat_id = "force"
			result.append({"type": "ratio", "value": float(ratio.get("ratio", 0.0)) / 100.0, "stat": stat_id})
	if not has_ratio_list:
		var scaling := str(effect.get("scaling_stat", ""))
		if scaling == "attack" or scaling == "force":
			result.append({"type": "ratio", "value": 1.0, "stat": "force"})
		elif scaling == "puissance":
			result.append({"type": "ratio", "value": 1.0, "stat": "puissance"})
	return result


## Migrates a damage/heal/shield effect to the `sources` model in place and strips legacy
## `power` / `ratios` / `scaling_stat` keys. Returns true when the effect changed.
static func normalize_effect_sources_in_place(effect: Dictionary) -> bool:
	var effect_type := str(effect.get("type", ""))
	if effect_type != "damage" and effect_type != "heal" and effect_type != "shield":
		return false
	var changed := false
	if not (effect.get("sources") is Array):
		effect["sources"] = effect_sources(effect)
		changed = true
	for legacy_key in ["power", "ratios", "scaling_stat"]:
		if effect.has(legacy_key):
			effect.erase(legacy_key)
			changed = true
	return changed


static func is_choice(choices: Array, value) -> bool:
	return choice_ids(choices).has(str(value))


static func normalize_duration_unit(value) -> String:
	return "seconds" if str(value) == "seconds" else "turns"


static func normalize_trait_kind(value) -> String:
	return TRAIT_KIND_PASSIVE if str(value) == TRAIT_KIND_PASSIVE else TRAIT_KIND_STATUS


static func trait_kind(data: Dictionary) -> String:
	return TRAIT_KIND_PASSIVE if str(data.get("kind", TRAIT_KIND_STATUS)) == TRAIT_KIND_PASSIVE else TRAIT_KIND_STATUS


static func is_trait_kind(data: Dictionary, kind: String) -> bool:
	return trait_kind(data) == kind


static func choice_label(choices: Array, value: String) -> String:
	for choice in choices:
		if choice is Dictionary:
			if str(choice.get("id", "")) == value:
				return str(choice.get("label", value))
		elif str(choice) == value:
			return value
	return value


## Localized display name of a content definition: resolves `name_key` through the
## translation catalog (pack.translations when given, else the seeded default catalog).
## Legacy `names {fr, en}` and raw `name` values remain supported as fallbacks.
static func display_name(data: Dictionary, fallback: String = "", locale: String = "fr", translations = null) -> String:
	var code := I18n.normalize_locale(locale)
	var catalog: VoxelTranslations = null
	if translations is VoxelTranslations:
		catalog = translations
	elif translations is VoxelContentPack and (translations as VoxelContentPack).translations != null:
		catalog = (translations as VoxelContentPack).translations
	var key := str(data.get("name_key", "")).strip_edges()
	if key != "":
		if catalog != null:
			return catalog.resolve(key, code)
		return VayloraTranslations.default_catalog().resolve(key, code)
	var names = data.get("names", null)
	if names is Dictionary:
		var localized := str((names as Dictionary).get(code, "")).strip_edges()
		if localized != "":
			return localized
		var fr := str((names as Dictionary).get("fr", "")).strip_edges()
		if fr != "":
			return fr
	var name_value := str(data.get("name", "")).strip_edges()
	if name_value != "":
		if VayloraTranslations.looks_like_key(name_value):
			if catalog != null:
				return catalog.resolve(name_value, code)
			return VayloraTranslations.default_catalog().resolve(name_value, code)
		return name_value
	return fallback


## Returns {fr: {status_id: label}, en: {status_id: label}} resolved from the pack status
## definitions so generated descriptions use authored FR/EN status names.
static func localized_status_labels(pack: VoxelContentPack) -> Dictionary:
	var labels := {"fr": {}, "en": {}}
	if pack == null or not pack.has_content_type(TYPE_STATUS):
		return labels
	var defs := pack.get_content_defs(TYPE_STATUS)
	for id_variant in defs.keys():
		var id := str(id_variant)
		var def = defs[id_variant]
		var data: Dictionary = def if def is Dictionary else {}
		if trait_kind(data) != TRAIT_KIND_STATUS:
			continue
		for locale in I18n.LOCALES:
			(labels[locale] as Dictionary)[id] = display_name(data, id, locale, pack.translations)
	return labels


static func describe_effect(effect: Dictionary, locale: String = "fr", status_labels: Dictionary = {}, translations = null) -> String:
	return I18n.describe_effect(effect, locale, status_labels, translations)


## Builds the natural localized description by grouping consecutive effects with the same
## application timing into one sentence per timing group.
static func describe_effects(effects, fallback_timing: String = "on_hit", locale: String = "fr", status_labels: Dictionary = {}, translations = null) -> String:
	return I18n.describe_effects(effects, fallback_timing, locale, status_labels, translations)


## Returns {fr: ..., en: ...} generated descriptions for the ordered effects list.
static func localized_descriptions(effects, fallback_timing: String = "on_hit", status_labels: Dictionary = {}, translations = null) -> Dictionary:
	return I18n.localized_descriptions(effects, fallback_timing, status_labels, translations)


static func description_data(effects, fallback_timing: String = "on_hit", status_labels: Dictionary = {}, translations = null) -> Dictionary:
	return I18n.description_data(effects, fallback_timing, status_labels, translations)


## Replaces {key} placeholders from a template: formula text when `use_formula` is true,
## otherwise computed scaled values using caster `stats`.
static func format_description(template_key: String, locale: String = "fr", args: Array = [], translations = null) -> String:
	return I18n.format_description(template_key, locale, args, translations)


## Renders the description from `effects` (ability / passive kind) or `description_key`
## (manual). Runtime passes actual caster stats with `use_formula = false`.
static func render_description(data: Dictionary, locale: String = "fr", use_formula: bool = true, stats: Dictionary = {}, translations = null, status_labels: Dictionary = {}) -> String:
	return I18n.render_description(data, locale, use_formula, stats, translations, status_labels)


static func locale_label(locale: String) -> String:
	return I18n.locale_label(locale)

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


## Deterministic hit rule (no RNG): a target under a guaranteed-evasion (phantom) status
## dodges every attack; otherwise a max-precision attack ("never misses") always hits;
## otherwise attacker Precision + attack Precision must be strictly greater than the
## target's Esquive (equality is dodged).
static func attack_hits(attacker_precision: float, attack_precision: float, target_esquive: float, max_precision: bool = false, target_guaranteed_evasion: bool = false) -> bool:
	if target_guaranteed_evasion:
		return false
	if max_precision:
		return true
	return attacker_precision + attack_precision > target_esquive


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
