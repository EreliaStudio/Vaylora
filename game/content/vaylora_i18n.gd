class_name VayloraI18n
extends RefCounted
## Localized automatic descriptions for attacks and passives. Self-contained (no VayloraDefs
## import) so VayloraDefs/builders/pages can all delegate here without cycles.
## Supported locales: fr (default) and en.
##
## Descriptions are generated as localized format templates with `{key}` placeholders (one
## per value) plus parameter descriptors (`description_params`). Rendering can either insert
## formula text (creator default, e.g. "(30 + 100 % de la Puissance)") or compute real values
## from caster stats for the future runtime (`use_formula = false` + stats dictionary).

const LOCALES := ["fr", "en"]
const DEFAULT_LOCALE := "fr"

const TIMING_LABELS := {
	"fr": {
		"on_apply": "À l'application",
		"on_cast": "Au lancement",
		"on_hit": "À l'impact",
		"on_attack_cast": "Quand la créature lance une attaque",
		"before_attack_received": "Avant de subir une attaque",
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
		"before_attack_received": "Before being attacked",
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
		"esquive": "Esquive",
		"precision": "Précision",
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
		"esquive": "Evasion",
		"precision": "Precision",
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
		"phantom": "Fantomatique",
		"chilled": "Gel",
	},
	"en": {
		"burn": "Burn",
		"guard": "Guard",
		"rooted": "Rooted",
		"phantom": "Phantom",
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


## Formats a percentage ratio as a decimal multiplier for formula display:
## 100 -> 1, 50 -> 0.5 (0,5 in French), 33.33 -> 0.3333, trailing zeros removed.
static func _format_coefficient(ratio_percent: float, locale: String) -> String:
	var coefficient := ratio_percent / 100.0
	var text := ""
	if is_equal_approx(coefficient, round(coefficient)):
		text = "%d" % int(round(coefficient))
	else:
		text = ("%.4f" % coefficient).rstrip("0").rstrip(".")
	if locale == "fr":
		text = text.replace(".", ",")
	return text


static func _counted(count: int, singular: String, plural: String) -> String:
	return "%d %s" % [count, singular if absi(count) == 1 else plural]


static func _counted_template(token: String, count: int, singular: String, plural: String) -> String:
	return "%s %s" % [token, singular if absi(count) == 1 else plural]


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


static func _normalize_damage_type_id(raw) -> String:
	var damage_type := str(raw)
	if damage_type == "physical" or damage_type == "magical":
		return damage_type
	if damage_type == "elemental" or damage_type == "true":
		return "magical"
	return "physical"


static func _register_fixed_param(params: Dictionary, key: String, value, locale: String, text: String) -> String:
	var param := {"kind": "fixed", "value": value}
	param["formula_" + locale] = text
	params[key] = param
	return "{%s}" % key


static func _register_scaled_param(params: Dictionary, key: String, effect: Dictionary, locale: String) -> String:
	var effect_type := str(effect.get("type", "damage"))
	var base := int(round(float(effect.get("power", 1))))
	var ratios_array: Array = []
	var ratio_parts: Array = []
	if effect.get("ratios") is Array:
		for ratio_variant in effect.get("ratios", []):
			if not (ratio_variant is Dictionary):
				continue
			var ratio: Dictionary = ratio_variant
			var stat_id := str(ratio.get("stat", ""))
			if stat_id == "attack":
				stat_id = "force"
			if stat_id == "":
				continue
			var ratio_value := float(ratio.get("ratio", 0.0))
			ratios_array.append({"stat": stat_id, "ratio": ratio_value})
			ratio_parts.append("%s × %s" % [_format_coefficient(ratio_value, locale), stat_label(stat_id, locale)])
	else:
		# Legacy single scaling_stat fallback: 100% scaling on the mapped stat.
		var scaling_id := str(effect.get("scaling_stat", "none"))
		if scaling_id != "" and scaling_id != "none":
			if scaling_id == "attack":
				scaling_id = "force"
			ratios_array.append({"stat": scaling_id, "ratio": 100.0})
			ratio_parts.append("1 × %s" % stat_label(scaling_id, locale))
	var base_text := _format_abs(float(base), locale)
	var formula := base_text
	if not ratio_parts.is_empty():
		formula = "(%s + %s)" % [base_text, " + ".join(ratio_parts)]
	var param := {
		"kind": "scaled",
		"base": base,
		"ratios": ratios_array,
		"effect_type": effect_type,
		"formula_" + locale: formula,
	}
	if effect_type == "damage":
		param["damage_type"] = _normalize_damage_type_id(effect.get("damage_type", "physical"))
	params[key] = param
	return "{%s}" % key


static func _effect_duration_unit(effect: Dictionary) -> String:
	return "seconds" if str(effect.get("duration_unit", "turns")) == "seconds" else "turns"


static func _duration_template(params: Dictionary, index: int, duration: float, unit: String, code: String) -> String:
	if unit == "seconds":
		var seconds_value := maxf(0.0, duration)
		var seconds_token := _register_fixed_param(params, "duration_%d" % index, seconds_value, code, _format_abs(seconds_value, code))
		var singular := seconds_value <= 1.0
		if code == "en":
			return "%s %s" % [seconds_token, "second" if singular else "seconds"]
		return "%s %s" % [seconds_token, "seconde" if singular else "secondes"]
	var count := int(round(duration))
	var token := _register_fixed_param(params, "duration_%d" % index, count, code, str(count))
	if code == "en":
		return _counted_template(token, count, "turn", "turns")
	return _counted_template(token, count, "tour", "tours")


## Builds the localized format template of one effect (lowercase phrase, no period) and
## registers each displayed value as a parameter placeholder.
static func _describe_effect_template(effect: Dictionary, code: String, status_labels: Dictionary, index: int, params: Dictionary) -> String:
	var english := code == "en"
	var effect_type := str(effect.get("type", ""))
	match effect_type:
		"damage":
			var damage_type_id := _normalize_damage_type_id(effect.get("damage_type", "physical"))
			var damage_label := str((DAMAGE_TYPE_LABELS.get(code, {}) as Dictionary).get(damage_type_id, damage_type_id))
			var power_token := _register_scaled_param(params, "damage_%d" % index, effect, code)
			var phrase := ("deals %s %s damage" if english else "inflige %s dégâts %s") % [power_token, damage_label]
			var details: Array = []
			var hits := int(round(float(effect.get("hits", 1))))
			if hits > 1:
				var hits_token := _register_fixed_param(params, "hits_%d" % index, hits, code, str(hits))
				details.append(("%s hits" if english else "en %s coups") % hits_token)
			if not bool(effect.get("crit_allowed", true)):
				details.append("no crits" if english else "sans critique")
			if not details.is_empty():
				phrase += " (%s)" % ", ".join(details)
			return phrase
		"heal":
			var heal_token := _register_scaled_param(params, "heal_%d" % index, effect, code)
			return ("restores %s HP" if english else "soigne %s PV") % heal_token
		"status":
			var duration := float(effect.get("duration", 1))
			var duration_text := _duration_template(params, index, duration, _effect_duration_unit(effect), code)
			var label := _status_display_label(str(effect.get("status_id", "")), code, status_labels)
			if english:
				return "applies %s for %s" % [label, duration_text]
			return "applique %s pendant %s" % [label, duration_text]
		"gauge":
			var seconds := float(effect.get("seconds", 0.0))
			var percent := float(effect.get("percent", 0.0))
			var has_seconds := not is_zero_approx(seconds)
			var has_percent := not is_zero_approx(percent)
			if has_seconds and has_percent and seconds * percent > 0.0:
				var seconds_token := _register_fixed_param(params, "seconds_%d" % index, seconds, code, _format_abs(seconds, code) + " s")
				var percent_token := _register_fixed_param(params, "percent_%d" % index, percent, code, _format_abs(percent, code) + ("%" if english else " %"))
				if english:
					if seconds > 0.0:
						return "speeds up the readiness gauge by %s and %s" % [seconds_token, percent_token]
					return "slows the readiness gauge by %s and %s" % [seconds_token, percent_token]
				if seconds > 0.0:
					return "accélère la jauge de readiness de %s et %s" % [seconds_token, percent_token]
				return "retarde la jauge de readiness de %s et %s" % [seconds_token, percent_token]
			var parts: Array = []
			if has_seconds:
				parts.append(_register_fixed_param(params, "seconds_%d" % index, seconds, code, _format_signed(seconds, code) + " s"))
			if has_percent:
				parts.append(_register_fixed_param(params, "percent_%d" % index, percent, code, _format_signed(percent, code) + ("%" if english else " %")))
			if parts.is_empty():
				parts.append("0 s")
			var joined := ", ".join(parts)
			if english:
				return "shifts the readiness gauge (%s)" % joined
			return "modifie la jauge de readiness (%s)" % joined
		"shield":
			var shield_power_token := _register_scaled_param(params, "shield_%d" % index, effect, code)
			var shield_duration := float(effect.get("duration", 2))
			var shield_duration_text := _duration_template(params, index, shield_duration, _effect_duration_unit(effect), code)
			if english:
				return "grants a %s-point shield for %s" % [shield_power_token, shield_duration_text]
			return "accorde un bouclier de %s points pendant %s" % [shield_power_token, shield_duration_text]
		"buff", "debuff":
			var modifier_value := float(effect.get("modifier", 0.0))
			var stat_id := str(effect.get("stat", "hp"))
			var buff_duration := float(effect.get("duration", 2))
			var is_crit_stat := stat_id == "crit_chance"
			var duration_text := _duration_template(params, index, buff_duration, _effect_duration_unit(effect), code)
			var modifier_key := "modifier_%d" % index
			if english:
				if modifier_value < 0.0:
					var abs_token := _register_fixed_param(params, modifier_key, modifier_value, code, _format_abs(modifier_value, code))
					if is_crit_stat:
						return "reduces Crit Chance by %s%% for %s" % [abs_token, duration_text]
					return "reduces %s by %s for %s" % [stat_label(stat_id, code), abs_token, duration_text]
				var signed_token := _register_fixed_param(params, modifier_key, modifier_value, code, _format_signed(modifier_value, code))
				if is_crit_stat:
					return "grants %s%% Crit Chance for %s" % [signed_token, duration_text]
				return "grants %s %s for %s" % [signed_token, stat_label(stat_id, code), duration_text]
			if modifier_value < 0.0:
				var fr_abs_token := _register_fixed_param(params, modifier_key, modifier_value, code, _format_abs(modifier_value, code))
				if is_crit_stat:
					return "réduit la Chance de critique de %s %% pendant %s" % [fr_abs_token, duration_text]
				return "réduit %s de %s pendant %s" % [_stat_with_article(stat_id, code), fr_abs_token, duration_text]
			var fr_signed_token := _register_fixed_param(params, modifier_key, modifier_value, code, _format_signed(modifier_value, code))
			if is_crit_stat:
				return "accorde %s %% de Chance de critique pendant %s" % [fr_signed_token, duration_text]
			return "accorde %s %s pendant %s" % [fr_signed_token, stat_label(stat_id, code), duration_text]
		"push":
			var push_distance := int(round(float(effect.get("distance", 1))))
			var push_token := _register_fixed_param(params, "distance_%d" % index, push_distance, code, str(push_distance))
			if english:
				return "pushes the target %s away" % _counted_template(push_token, push_distance, "tile", "tiles")
			return "repousse la cible de %s" % _counted_template(push_token, push_distance, "tuile", "tuiles")
		"pull":
			var pull_distance := int(round(float(effect.get("distance", 1))))
			var pull_token := _register_fixed_param(params, "distance_%d" % index, pull_distance, code, str(pull_distance))
			if english:
				return "pulls the target %s closer" % _counted_template(pull_token, pull_distance, "tile", "tiles")
			return "attire la cible de %s" % _counted_template(pull_token, pull_distance, "tuile", "tuiles")
		"swap":
			return "swaps positions with the target" if english else "échange sa position avec celle de la cible"
		"cleanse":
			var count := int(round(float(effect.get("count", 1))))
			var count_token := _register_fixed_param(params, "count_%d" % index, count, code, str(count))
			if english:
				return "cleanses %s" % _counted_template(count_token, count, "status", "statuses")
			return "dissipe %s" % _counted_template(count_token, count, "statut", "statuts")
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
		"esquive":
			return "l'Esquive"
		"precision":
			return "la Précision"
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


## Builds the localized description template of one effect (lowercase phrase, no period).
static func describe_effect_template(effect: Dictionary, locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}) -> Dictionary:
	var code := normalize_locale(locale)
	var params: Dictionary = {}
	var phrase := _describe_effect_template(effect, code, status_labels, 0, params)
	var target := str(effect.get("target", "self"))
	if effect.has("target") and target != "" and target != "self":
		phrase += _target_suffix(target, code)
	return {"template": phrase, "params": params}


static func _build_locale_data(effects, fallback_timing: String, locale: String, status_labels: Dictionary) -> Dictionary:
	var code := normalize_locale(locale)
	var params: Dictionary = {}
	if not (effects is Array) or (effects as Array).is_empty():
		return {"template": "No effects." if code == "en" else "Aucun effet.", "params": params}
	var groups: Array = []
	for effect_index in (effects as Array).size():
		var effect_variant = effects[effect_index]
		if not (effect_variant is Dictionary):
			continue
		var effect: Dictionary = effect_variant
		var timing := str(effect.get("timing", fallback_timing))
		if timing == "":
			timing = fallback_timing
		if groups.is_empty() or str(groups[groups.size() - 1]["timing"]) != timing:
			groups.append({"timing": timing, "effects": []})
		(groups[groups.size() - 1]["effects"] as Array).append({"effect": effect, "index": effect_index})
	var sentences: Array = []
	for group_variant in groups:
		var group: Dictionary = group_variant
		var phrases: Array = []
		for item_variant in group["effects"]:
			var item: Dictionary = item_variant
			var effect: Dictionary = item["effect"]
			var phrase := _describe_effect_template(effect, code, status_labels, int(item["index"]), params)
			var target := str(effect.get("target", "self"))
			if effect.has("target") and target != "" and target != "self":
				phrase += _target_suffix(target, code)
			phrases.append(_lower_first(phrase))
		if phrases.is_empty():
			continue
		var body := _join_sequence(phrases, code)
		sentences.append("%s: %s." % [timing_label(str(group["timing"]), code), body] if code == "en" else "%s : %s." % [timing_label(str(group["timing"]), code), body])
	if sentences.is_empty():
		return {"template": "No effects." if code == "en" else "Aucun effet.", "params": params}
	return {"template": " ".join(sentences), "params": params}


## Generates localized description templates, parameters and formula-rendered descriptions.
## Returns {"formats": {fr, en}, "params": {key: descriptor}, "descriptions": {fr, en}}.
static func description_data(effects, fallback_timing: String = "on_hit", status_labels: Dictionary = {}) -> Dictionary:
	var formats: Dictionary = {}
	var params: Dictionary = {}
	for locale in LOCALES:
		var locale_result := _build_locale_data(effects, fallback_timing, locale, status_labels)
		formats[locale] = str(locale_result.get("template", ""))
		var locale_params: Dictionary = locale_result.get("params", {})
		for key_variant in locale_params.keys():
			var key := str(key_variant)
			var source: Dictionary = locale_params[key_variant]
			if not params.has(key):
				params[key] = source.duplicate(true)
			else:
				(params[key] as Dictionary)["formula_" + locale] = str(source.get("formula_" + locale, ""))
	var descriptions: Dictionary = {}
	for locale in LOCALES:
		descriptions[locale] = format_description(str(formats.get(locale, "")), params, locale, true, {})
	return {"formats": formats, "params": params, "descriptions": descriptions}


## Replaces `{key}` placeholders in a description template. `use_formula = true` inserts the
## creator formula text; `use_formula = false` computes scaled values from caster `stats`
## (Force, Puissance, ...) while fixed values keep their text.
static func format_description(template: String, params: Dictionary, locale: String = DEFAULT_LOCALE, use_formula: bool = true, stats: Dictionary = {}) -> String:
	var code := normalize_locale(locale)
	var result := template
	for key_variant in params.keys():
		var key := str(key_variant)
		var param = params[key_variant]
		if not (param is Dictionary):
			continue
		var descriptor: Dictionary = param
		var replacement := ""
		var kind := str(descriptor.get("kind", "fixed"))
		if use_formula or kind != "scaled":
			replacement = str(descriptor.get("formula_" + code, descriptor.get("formula_fr", descriptor.get("formula_en", ""))))
		else:
			var total := float(descriptor.get("base", 0.0))
			var ratios = descriptor.get("ratios", [])
			if ratios is Array:
				for ratio_variant in ratios:
					if not (ratio_variant is Dictionary):
						continue
					var stat_id := str((ratio_variant as Dictionary).get("stat", ""))
					total += float((ratio_variant as Dictionary).get("ratio", 0.0)) / 100.0 * float(stats.get(stat_id, 0.0))
			replacement = _format_abs(float(int(round(total))), code)
		result = result.replace("{%s}" % key, replacement)
	return result


## Renders a built/content dictionary carrying `description_formats` + `description_params`
## (falls back to `descriptions` / `description`). Use `use_formula = true` for the creator;
## runtime passes the actual caster stats with `use_formula = false`.
static func render_description(data: Dictionary, locale: String = DEFAULT_LOCALE, use_formula: bool = true, stats: Dictionary = {}) -> String:
	var code := normalize_locale(locale)
	var formats = data.get("description_formats", null)
	if formats is Dictionary and (formats as Dictionary).has(code):
		var params = data.get("description_params", {})
		if params is Dictionary:
			return format_description(str((formats as Dictionary)[code]), params, code, use_formula, stats)
	var descriptions = data.get("descriptions", null)
	if descriptions is Dictionary and (descriptions as Dictionary).has(code):
		return str((descriptions as Dictionary)[code])
	return str(data.get("description", ""))


## Builds the formula description of one effect (lowercase phrase, no period).
static func describe_effect(effect: Dictionary, locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}) -> String:
	var code := normalize_locale(locale)
	var data := describe_effect_template(effect, code, status_labels)
	return format_description(str(data.get("template", "")), data.get("params", {}), code, true, {})


## Builds the natural localized formula description by grouping consecutive effects that share
## the same application timing into one sentence per timing group.
static func describe_effects(effects, fallback_timing: String = "on_hit", locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}) -> String:
	var data := description_data(effects, fallback_timing, status_labels)
	var code := normalize_locale(locale)
	return str((data.get("descriptions", {}) as Dictionary).get(code, ""))


static func localized_descriptions(effects, fallback_timing: String = "on_hit", status_labels: Dictionary = {}) -> Dictionary:
	return description_data(effects, fallback_timing, status_labels).get("descriptions", {})
