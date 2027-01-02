class_name VayloraI18n
extends RefCounted
## Localized automatic descriptions for attacks and passives. Self-contained (no VayloraDefs
## import) so VayloraDefs/builders/pages can all delegate here without cycles.
## Supported locales: fr (default) and en.

const LOCALES := ["fr", "en"]
const DEFAULT_LOCALE := "fr"

const TIMING_LABELS := {
	"fr": {
		"on_apply": "À l'application",
		"on_cast": "Au lancement",
		"on_hit": "À l'impact",
		"on_attack_cast": "Quand la créature lance une attaque",
		"on_attack_received": "Quand la créature subit une attaque",
		"on_turn_start": "Au début du tour",
		"on_turn_end": "À la fin du tour",
		"on_spend_ap": "Quand un AP est dépensé",
		"on_spend_mp": "Quand un MP est dépensé",
		"on_damage_dealt": "Après avoir infligé des dégâts",
		"on_damage_taken": "Après avoir subi des dégâts",
		"on_heal_done": "Après avoir soigné",
		"on_status_applied": "Après avoir appliqué un statut",
		"on_enemy_ko": "Quand un ennemi est mis à terre",
		"on_ally_damaged": "Quand un allié subit des dégâts",
		"on_low_hp": "Sous 50 % de PV",
		"on_capture_ready": "Quand la capture est possible",
	},
	"en": {
		"on_apply": "On apply",
		"on_cast": "On cast",
		"on_hit": "On hit",
		"on_attack_cast": "When the creature uses an attack",
		"on_attack_received": "When the creature is attacked",
		"on_turn_start": "At turn start",
		"on_turn_end": "At turn end",
		"on_spend_ap": "When AP is spent",
		"on_spend_mp": "When MP is spent",
		"on_damage_dealt": "After dealing damage",
		"on_damage_taken": "After taking damage",
		"on_heal_done": "After healing",
		"on_status_applied": "After applying a status",
		"on_enemy_ko": "When an enemy is knocked out",
		"on_ally_damaged": "When an ally takes damage",
		"on_low_hp": "Below 50% HP",
		"on_capture_ready": "When capture is ready",
	},
}

const STAT_LABELS := {
	"fr": {
		"hp": "PV",
		"force": "Force",
		"puissance": "Puissance",
		"defense": "Défense",
		"resistance": "Résistance",
		"ap": "AP",
		"mp": "MP",
		"readiness_seconds": "Readiness",
		"crit_chance": "Chance de critique",
	},
	"en": {
		"hp": "HP",
		"force": "Force",
		"puissance": "Power",
		"defense": "Defense",
		"resistance": "Resistance",
		"ap": "AP",
		"mp": "MP",
		"readiness_seconds": "Readiness",
		"crit_chance": "Crit Chance",
	},
}

const STATUS_LABELS := {
	"fr": {
		"burn": "Brûlure",
		"guard": "Garde",
		"rooted": "Enracinement",
		"chilled": "Gel",
	},
	"en": {
		"burn": "Burn",
		"guard": "Guard",
		"rooted": "Rooted",
		"chilled": "Chilled",
	},
}

const DAMAGE_TYPE_LABELS := {
	"fr": {"physical": "physiques", "magical": "magiques"},
	"en": {"physical": "physical", "magical": "magical"},
}


static func normalize_locale(locale: String) -> String:
	var clean := locale.strip_edges().to_lower()
	if clean.begins_with("en"):
		return "en"
	return DEFAULT_LOCALE


static func locale_label(locale: String) -> String:
	match normalize_locale(locale):
		"en":
			return "English"
		_:
			return "Français"


static func timing_label(timing: String, locale: String = DEFAULT_LOCALE) -> String:
	var code := normalize_locale(locale)
	var table: Dictionary = TIMING_LABELS.get(code, {})
	return str(table.get(timing, timing))


static func stat_label(stat_id: String, locale: String = DEFAULT_LOCALE) -> String:
	var code := normalize_locale(locale)
	var table: Dictionary = STAT_LABELS.get(code, {})
	return str(table.get(stat_id, stat_id))


static func status_label(status_id: String, locale: String = DEFAULT_LOCALE) -> String:
	var code := normalize_locale(locale)
	var table: Dictionary = STATUS_LABELS.get(code, {})
	return str(table.get(status_id, status_id))


static func _ratio_stat_phrase(stat_id: String, locale: String) -> String:
	if locale == "en":
		return stat_label(stat_id, locale)
	match stat_id:
		"force":
			return "la Force"
		"puissance":
			return "la Puissance"
		"defense":
			return "la Défense"
		"resistance":
			return "la Résistance"
	return str(stat_label(stat_id, locale))


## Appends " + 100 % de la Force" style ratio bonuses (multiple stats allowed).
static func _ratios_suffix(effect: Dictionary, locale: String) -> String:
	var ratios = effect.get("ratios", null)
	if ratios is Array and not (ratios as Array).is_empty():
		var parts: Array = []
		for ratio_variant in ratios:
			if not (ratio_variant is Dictionary):
				continue
			var ratio: Dictionary = ratio_variant
			var stat_id := str(ratio.get("stat", ""))
			if stat_id == "":
				continue
			var value := float(ratio.get("ratio", 0.0))
			var percent_text := _format_abs(value, locale) + ("%" if locale == "en" else " %")
			if locale == "en":
				parts.append("%s %s" % [percent_text, stat_label(stat_id, locale)])
			else:
				parts.append("%s de %s" % [percent_text, _ratio_stat_phrase(stat_id, locale)])
		if not parts.is_empty():
			return " + " + " + ".join(parts)
	# Legacy single scaling_stat fallback: 100% scaling on the mapped stat.
	var scaling_id := str(effect.get("scaling_stat", "none"))
	if scaling_id == "" or scaling_id == "none":
		return ""
	if scaling_id == "attack":
		scaling_id = "force"
	if locale == "en":
		return " + 100%% %s" % stat_label(scaling_id, locale)
	return " + 100 %% de %s" % _ratio_stat_phrase(scaling_id, locale)


static func _status_display_label(status_id: String, code: String, status_labels: Dictionary) -> String:
	if status_labels is Dictionary:
		var locale_map = status_labels.get(code, {})
		if locale_map is Dictionary and (locale_map as Dictionary).has(status_id):
			var label := str((locale_map as Dictionary).get(status_id, "")).strip_edges()
			if label != "":
				return label
	return status_label(status_id, code)


static func _format_signed(value: float, locale: String) -> String:
	var text := ""
	if is_equal_approx(value, round(value)):
		text = "%+d" % int(round(value))
	elif absf(value * 10.0 - round(value * 10.0)) < 0.0001:
		text = "%+.1f" % value
	else:
		text = "%+.2f" % value
	if locale == "fr":
		text = text.replace(".", ",")
	return text


static func _format_abs(value: float, locale: String) -> String:
	var text := ""
	var absolute := absf(value)
	if is_equal_approx(absolute, round(absolute)):
		text = "%d" % int(round(absolute))
	elif absf(absolute * 10.0 - round(absolute * 10.0)) < 0.0001:
		text = "%.1f" % absolute
	else:
		text = "%.2f" % absolute
	if locale == "fr":
		text = text.replace(".", ",")
	return text


static func _counted(count: int, singular: String, plural: String) -> String:
	return "%d %s" % [count, singular if absi(count) == 1 else plural]


static func _chance_suffix(chance: int, locale: String) -> String:
	if chance >= 100:
		return ""
	if locale == "en":
		return " (%d%% chance)" % chance
	return " (%d %% de chance)" % chance


static func _lower_first(text: String) -> String:
	if text == "":
		return text
	return text.substr(0, 1).to_lower() + text.substr(1)


static func _target_suffix(target: String, locale: String) -> String:
	var english := locale == "en"
	match target:
		"trigger_target":
			return " (on the trigger target)" if english else " (sur la cible du déclencheur)"
		"event_source":
			return " (on the event source)" if english else " (sur la source de l'événement)"
		"all_allies":
			return " (to all allies)" if english else " (à tous les alliés)"
		"all_enemies":
			return " (to all enemies)" if english else " (à tous les ennemis)"
	return ""


## Builds the natural localized description of one effect (lowercase phrase, no period).
static func describe_effect(effect: Dictionary, locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}) -> String:
	var phrase := _describe_effect_body(effect, locale, status_labels)
	var target := str(effect.get("target", "self"))
	if effect.has("target") and target != "" and target != "self":
		phrase += _target_suffix(target, normalize_locale(locale))
	return phrase


static func _describe_effect_body(effect: Dictionary, locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}) -> String:
	var code := normalize_locale(locale)
	var english := code == "en"
	var effect_type := str(effect.get("type", ""))
	match effect_type:
		"damage":
			var damage_type_id := str(effect.get("damage_type", "physical"))
			if damage_type_id == "elemental" or damage_type_id == "true":
				damage_type_id = "magical"
			var damage_label := str((DAMAGE_TYPE_LABELS.get(code, {}) as Dictionary).get(damage_type_id, damage_type_id))
			var power_text := "%d" % int(round(float(effect.get("power", 1))))
			var phrase := ("deals %s %s damage" if english else "inflige %s dégâts %s") % [power_text, damage_label]
			phrase += _ratios_suffix(effect, code)
			var details: Array = []
			var hits := int(round(float(effect.get("hits", 1))))
			if hits > 1:
				details.append(("%d hits" if english else "en %d coups") % hits)
			if not bool(effect.get("crit_allowed", true)):
				details.append("no crits" if english else "sans critique")
			if not details.is_empty():
				phrase += " (%s)" % ", ".join(details)
			return phrase
		"heal":
			var heal_power_text := "%d" % int(round(float(effect.get("power", 1))))
			var heal_phrase := ("restores %s HP" if english else "soigne %s PV") % heal_power_text
			heal_phrase += _ratios_suffix(effect, code)
			return heal_phrase
		"status":
			var duration := int(round(float(effect.get("duration", 1))))
			var chance := int(round(float(effect.get("chance", 100))))
			var duration_text := _counted(duration, "turn", "turns") if english else _counted(duration, "tour", "tours")
			var label := _status_display_label(str(effect.get("status_id", "")), code, status_labels)
			if english:
				return "applies %s for %s%s" % [label, duration_text, _chance_suffix(chance, code)]
			return "applique %s pendant %s%s" % [label, duration_text, _chance_suffix(chance, code)]
		"gauge":
			var seconds := float(effect.get("seconds", 0.0))
			var percent := float(effect.get("percent", 0.0))
			var has_seconds := not is_zero_approx(seconds)
			var has_percent := not is_zero_approx(percent)
			if has_seconds and has_percent and seconds * percent > 0.0:
				var seconds_text := _format_abs(seconds, code) + " s"
				var percent_text := _format_abs(percent, code) + ("%" if english else " %")
				if english:
					if seconds > 0.0:
						return "speeds up the readiness gauge by %s and %s" % [seconds_text, percent_text]
					return "slows the readiness gauge by %s and %s" % [seconds_text, percent_text]
				if seconds > 0.0:
					return "accélère la jauge de readiness de %s et %s" % [seconds_text, percent_text]
				return "retarde la jauge de readiness de %s et %s" % [seconds_text, percent_text]
			var parts: Array = []
			if has_seconds:
				parts.append(_format_signed(seconds, code) + " s")
			if has_percent:
				parts.append(_format_signed(percent, code) + ("%" if english else " %"))
			if parts.is_empty():
				parts.append("0 s")
			var joined := ", ".join(parts)
			if english:
				return "shifts the readiness gauge (%s)" % joined
			return "modifie la jauge de readiness (%s)" % joined
		"shield":
			var shield_power := int(round(float(effect.get("power", 1))))
			var shield_duration := int(round(float(effect.get("duration", 2))))
			var shield_ratios := _ratios_suffix(effect, code)
			if english:
				return "grants a %d-point shield%s for %s" % [shield_power, shield_ratios, _counted(shield_duration, "turn", "turns")]
			return "accorde un bouclier de %d points%s pendant %s" % [shield_power, shield_ratios, _counted(shield_duration, "tour", "tours")]
		"buff", "debuff":
			var modifier_value := float(effect.get("modifier", 0.0))
			var stat_id := str(effect.get("stat", "hp"))
			var buff_duration := int(round(float(effect.get("duration", 2))))
			var buff_chance := int(round(float(effect.get("chance", 100))))
			var is_crit_stat := stat_id == "crit_chance"
			if english:
				if modifier_value < 0.0:
					if is_crit_stat:
						return "reduces Crit Chance by %s%% for %s%s" % [_format_abs(modifier_value, code), _counted(buff_duration, "turn", "turns"), _chance_suffix(buff_chance, code)]
					return "reduces %s by %s for %s%s" % [stat_label(stat_id, code), _format_abs(modifier_value, code), _counted(buff_duration, "turn", "turns"), _chance_suffix(buff_chance, code)]
				if is_crit_stat:
					return "grants %s%% Crit Chance for %s%s" % [_format_signed(modifier_value, code), _counted(buff_duration, "turn", "turns"), _chance_suffix(buff_chance, code)]
				return "grants %s %s for %s%s" % [_format_signed(modifier_value, code), stat_label(stat_id, code), _counted(buff_duration, "turn", "turns"), _chance_suffix(buff_chance, code)]
			if modifier_value < 0.0:
				if is_crit_stat:
					return "réduit la Chance de critique de %s %% pendant %s%s" % [_format_abs(modifier_value, code), _counted(buff_duration, "tour", "tours"), _chance_suffix(buff_chance, code)]
				return "réduit %s de %s pendant %s%s" % [_stat_with_article(stat_id, code), _format_abs(modifier_value, code), _counted(buff_duration, "tour", "tours"), _chance_suffix(buff_chance, code)]
			if is_crit_stat:
				return "accorde %s %% de Chance de critique pendant %s%s" % [_format_signed(modifier_value, code), _counted(buff_duration, "tour", "tours"), _chance_suffix(buff_chance, code)]
			return "accorde %s %s pendant %s%s" % [_format_signed(modifier_value, code), stat_label(stat_id, code), _counted(buff_duration, "tour", "tours"), _chance_suffix(buff_chance, code)]
		"push":
			var push_distance := int(round(float(effect.get("distance", 1))))
			if english:
				return "pushes the target %s away" % _counted(push_distance, "tile", "tiles")
			return "repousse la cible de %s" % _counted(push_distance, "tuile", "tuiles")
		"pull":
			var pull_distance := int(round(float(effect.get("distance", 1))))
			if english:
				return "pulls the target %s closer" % _counted(pull_distance, "tile", "tiles")
			return "attire la cible de %s" % _counted(pull_distance, "tuile", "tuiles")
		"swap":
			return "swaps positions with the target" if english else "échange sa position avec celle de la cible"
		"cleanse":
			var count := int(round(float(effect.get("count", 1))))
			if english:
				return "cleanses %s" % _counted(count, "status", "statuses")
			return "dissipe %s" % _counted(count, "statut", "statuts")
	return ("applies the %s effect" if english else "applique l'effet %s") % (effect_type if effect_type != "" else ("unknown" if english else "inconnu"))


static func _stat_with_article(stat_id: String, locale: String) -> String:
	if locale == "en":
		return stat_label(stat_id, locale)
	match stat_id:
		"hp":
			return "les PV"
		"force":
			return "la Force"
		"puissance":
			return "la Puissance"
		"defense":
			return "la Défense"
		"resistance":
			return "la Résistance"
		"ap":
			return "les AP"
		"mp":
			return "les MP"
		"readiness_seconds":
			return "la Readiness"
		"crit_chance":
			return "la Chance de critique"
	return stat_label(stat_id, locale)


static func _join_sequence(parts: Array, locale: String) -> String:
	if parts.is_empty():
		return ""
	if parts.size() == 1:
		return str(parts[0])
	var glue := ", then " if locale == "en" else ", puis "
	if parts.size() == 2:
		return "%s%s%s" % [str(parts[0]), glue, str(parts[1])]
	var leading: Array = []
	for index in parts.size() - 1:
		leading.append(str(parts[index]))
	return "%s%s%s" % [", ".join(leading), glue, str(parts[parts.size() - 1])]


## Builds the natural localized description by grouping consecutive effects that share the
## same application timing into one sentence per timing group.
static func describe_effects(effects, fallback_timing: String = "on_hit", locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}) -> String:
	var code := normalize_locale(locale)
	if not (effects is Array) or (effects as Array).is_empty():
		return "No effects." if code == "en" else "Aucun effet."
	var groups: Array = []
	for effect_variant in effects:
		if not (effect_variant is Dictionary):
			continue
		var effect: Dictionary = effect_variant
		var timing := str(effect.get("timing", fallback_timing))
		if timing == "":
			timing = fallback_timing
		if groups.is_empty() or str(groups[groups.size() - 1]["timing"]) != timing:
			groups.append({"timing": timing, "effects": []})
		(groups[groups.size() - 1]["effects"] as Array).append(effect)
	var sentences: Array = []
	for group_variant in groups:
		var group: Dictionary = group_variant
		var phrases: Array = []
		for effect_variant in group["effects"]:
			phrases.append(_lower_first(describe_effect(effect_variant, code, status_labels)))
		if phrases.is_empty():
			continue
		var body := _join_sequence(phrases, code)
		sentences.append("%s: %s." % [timing_label(str(group["timing"]), code), body] if code == "en" else "%s : %s." % [timing_label(str(group["timing"]), code), body])
	if sentences.is_empty():
		return "No effects." if code == "en" else "Aucun effet."
	return " ".join(sentences)


static func localized_descriptions(effects, fallback_timing: String = "on_hit", status_labels: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {}
	for locale in LOCALES:
		result[locale] = describe_effects(effects, fallback_timing, locale, status_labels)
	return result
