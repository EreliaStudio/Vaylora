class_name VayloraI18n
extends RefCounted
## Catalog-driven automatic descriptions for attacks and Passifs & Statuts entries.
## Every displayed word comes from translation keys in `<pack>/locales/<locale>.json`
## (stdlib-style positional parameters `{0}`, `{1}`), resolved through VoxelTranslations.
## Content stores no localized text: effects + key references are enough to render a
## description in any locale, in formula mode (creator) or with real caster stats (runtime).

const Translations = preload("res://game/content/vaylora_translations.gd")

const LOCALES := ["fr", "en"]
const DEFAULT_LOCALE := "fr"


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


static func _catalog(translations = null) -> VoxelTranslations:
	if translations is VoxelTranslations:
		return translations
	if translations is VoxelContentPack and (translations as VoxelContentPack).translations != null:
		return (translations as VoxelContentPack).translations
	return Translations.default_catalog()


static func timing_label(timing: String, locale: String = DEFAULT_LOCALE, translations = null) -> String:
	return _catalog(translations).resolve("timing." + timing, normalize_locale(locale))


static func stat_label(stat_id: String, locale: String = DEFAULT_LOCALE, translations = null) -> String:
	return _catalog(translations).resolve("stat." + stat_id, normalize_locale(locale))


static func status_label(status_id: String, locale: String = DEFAULT_LOCALE, translations = null) -> String:
	var code := normalize_locale(locale)
	var catalog := _catalog(translations)
	var key := "content.status.%s.name" % status_id
	if catalog.has_key(key):
		return catalog.resolve(key, code)
	return status_id


static func _status_display_label(status_id: String, code: String, status_labels: Dictionary, catalog: VoxelTranslations) -> String:
	if status_labels is Dictionary:
		var locale_map = status_labels.get(code, status_labels.get("fr", {}))
		if locale_map is Dictionary and (locale_map as Dictionary).has(status_id):
			var label := str((locale_map as Dictionary).get(status_id, "")).strip_edges()
			if label != "":
				if catalog.has_key(label) and Translations.looks_like_key(label):
					return catalog.resolve(label, code)
				return label
	var key := "content.status.%s.name" % status_id
	if catalog.has_key(key):
		return catalog.resolve(key, code)
	return status_id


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


static func _format_coefficient(coefficient: float, locale: String) -> String:
	var text := ""
	if is_equal_approx(coefficient, round(coefficient)):
		text = "%d" % int(round(coefficient))
	else:
		text = ("%.4f" % coefficient).rstrip("0").rstrip(".")
	if locale == "fr":
		text = text.replace(".", ",")
	return text


static func _lower_first(text: String) -> String:
	if text == "":
		return text
	return text.substr(0, 1).to_lower() + text.substr(1)


static func _normalize_damage_type_id(raw) -> String:
	var damage_type := str(raw)
	if damage_type == "physical" or damage_type == "magical":
		return damage_type
	if damage_type == "elemental" or damage_type == "true":
		return "magical"
	return "physical"


static func _effect_sources(effect: Dictionary) -> Array:
	if effect.has("sources"):
		return (effect["sources"] as Array).duplicate(true) if effect["sources"] is Array else []
	var result: Array = []
	var raw_power = effect.get("power", null)
	if (raw_power is int or raw_power is float) and float(raw_power) > 0.0:
		result.append({"type": "flat", "value": float(raw_power)})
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
			if stat_id != "":
				result.append({"type": "ratio", "value": float(ratio.get("ratio", 0.0)) / 100.0, "stat": stat_id})
	if not has_ratio_list:
		var scaling_id := str(effect.get("scaling_stat", "none"))
		if scaling_id == "attack" or scaling_id == "force":
			result.append({"type": "ratio", "value": 1.0, "stat": "force"})
		elif scaling_id == "puissance":
			result.append({"type": "ratio", "value": 1.0, "stat": "puissance"})
	return result


static func _scaled_value(effect: Dictionary, code: String, use_formula: bool, stats: Dictionary) -> String:
	var sources := _effect_sources(effect)
	if sources.is_empty():
		return _format_abs(0.0, code)
	if not use_formula:
		var total := 0.0
		for source_variant in sources:
			if not (source_variant is Dictionary):
				continue
			var source: Dictionary = source_variant
			var source_type := str(source.get("type", ""))
			if source_type == "flat":
				total += float(source.get("value", 0.0))
			elif source_type == "ratio":
				var stat_id := str(source.get("stat", ""))
				if stat_id == "attack":
					stat_id = "force"
				total += float(source.get("value", 0.0)) * float(stats.get(stat_id, 0.0))
		return _format_abs(float(int(round(total))), code)
	var catalog := Translations.default_catalog()
	var terms: Array = []
	for source_variant in sources:
		if not (source_variant is Dictionary):
			continue
		var source: Dictionary = source_variant
		var source_type := str(source.get("type", ""))
		if source_type == "flat":
			terms.append(_format_abs(float(source.get("value", 0.0)), code))
		elif source_type == "ratio":
			var stat_id := str(source.get("stat", ""))
			if stat_id == "attack":
				stat_id = "force"
			var stat_name := catalog.resolve("stat." + stat_id, code)
			terms.append("%s × %s" % [_format_coefficient(float(source.get("value", 0.0)), code), stat_name])
	if terms.is_empty():
		return _format_abs(0.0, code)
	if terms.size() == 1 and str((sources[0] as Dictionary).get("type", "")) == "flat":
		return str(terms[0])
	return "(%s)" % " + ".join(terms)


static func _duration_text(duration: float, unit: String, code: String, catalog: VoxelTranslations) -> String:
	if unit == "seconds":
		var seconds_value := maxf(0.0, duration)
		var singular := seconds_value <= 1.0
		return catalog.format_key("duration.second" if singular else "duration.seconds", code, [_format_abs(seconds_value, code)])
	var count := int(round(duration))
	return catalog.format_key("duration.turn" if absi(count) == 1 else "duration.turns", code, [str(count)])


static func _seconds_text(value: float, code: String, catalog: VoxelTranslations) -> String:
	return catalog.format_key("format.seconds", code, [_format_abs(value, code)])


static func _percent_text(value: float, code: String, catalog: VoxelTranslations) -> String:
	return catalog.format_key("format.percent", code, [_format_abs(value, code)])


static func _describe_effect_phrase(effect: Dictionary, code: String, status_labels: Dictionary, catalog: VoxelTranslations, use_formula: bool, stats: Dictionary) -> String:
	var effect_type := str(effect.get("type", ""))
	match effect_type:
		"damage":
			var damage_type_id := _normalize_damage_type_id(effect.get("damage_type", "physical"))
			var damage_label := catalog.resolve("damage_type." + damage_type_id, code)
			var power_text := _scaled_value(effect, code, use_formula, stats)
			var phrase := catalog.format_key("effect.damage", code, [power_text, damage_label])
			var details: Array = []
			var hits := int(round(float(effect.get("hits", 1))))
			if hits > 1:
				details.append(catalog.format_key("effect.damage.hits", code, [str(hits)]))
			if not bool(effect.get("crit_allowed", true)):
				details.append(catalog.format_key("effect.damage.no_crit", code, []))
			if not details.is_empty():
				phrase += " " + catalog.format_key("description.parenthetical", code, [", ".join(details)])
			return phrase
		"heal":
			var heal_text := _scaled_value(effect, code, use_formula, stats)
			return catalog.format_key("effect.heal", code, [heal_text])
		"status", "remove_status":
			var unit := "seconds" if str(effect.get("duration_unit", "turns")) == "seconds" else "turns"
			var duration_text := _duration_text(float(effect.get("duration", 1)), unit, code, catalog)
			var label := _status_display_label(str(effect.get("status_id", "")), code, status_labels, catalog)
			var format_key := "effect.remove_status" if effect_type == "remove_status" else "effect.status"
			return catalog.format_key(format_key, code, [label, duration_text])
		"gauge":
			var seconds := float(effect.get("seconds", 0.0))
			var percent := float(effect.get("percent", 0.0))
			var has_seconds := not is_zero_approx(seconds)
			var has_percent := not is_zero_approx(percent)
			if has_seconds and has_percent and seconds * percent > 0.0:
				var key := "effect.gauge.speed_both" if seconds > 0.0 else "effect.gauge.slow_both"
				return catalog.format_key(key, code, [_seconds_text(seconds, code, catalog), _percent_text(percent, code, catalog)])
			var parts: Array = []
			if has_seconds:
				parts.append(catalog.format_key("format.seconds", code, [_format_signed(seconds, code)]))
			if has_percent:
				parts.append(catalog.format_key("format.percent", code, [_format_signed(percent, code)]))
			if parts.is_empty():
				parts.append(catalog.format_key("format.seconds", code, ["0"]))
			return catalog.format_key("effect.gauge.shift", code, [", ".join(parts)])
		"shield":
			var shield_power := _scaled_value(effect, code, use_formula, stats)
			var shield_unit := "seconds" if str(effect.get("duration_unit", "turns")) == "seconds" else "turns"
			var shield_duration := _duration_text(float(effect.get("duration", 2)), shield_unit, code, catalog)
			return catalog.format_key("effect.shield", code, [shield_power, shield_duration])
		"buff", "debuff":
			var modifier_value := float(effect.get("modifier", 0.0))
			var stat_id := str(effect.get("stat", "hp"))
			var buff_unit := "seconds" if str(effect.get("duration_unit", "turns")) == "seconds" else "turns"
			var buff_duration := _duration_text(float(effect.get("duration", 2)), buff_unit, code, catalog)
			var is_crit_stat := stat_id == "crit_chance"
			if modifier_value < 0.0:
				var abs_text := _format_abs(modifier_value, code)
				if is_crit_stat:
					return catalog.format_key("effect.debuff.crit", code, [abs_text, buff_duration])
				var stat_article := catalog.resolve("stat.art." + stat_id, code)
				return catalog.format_key("effect.debuff.stat", code, [stat_article, abs_text, buff_duration])
			var signed_text := _format_signed(modifier_value, code)
			if is_crit_stat:
				return catalog.format_key("effect.buff.crit", code, [signed_text, buff_duration])
			var stat_name := catalog.resolve("stat." + stat_id, code)
			return catalog.format_key("effect.buff.stat", code, [signed_text, stat_name, buff_duration])
		"push", "pull":
			var distance := int(round(float(effect.get("distance", 1))))
			var distance_text := catalog.format_key("distance.tile" if absi(distance) == 1 else "distance.tiles", code, [str(distance)])
			return catalog.format_key("effect.push" if effect_type == "push" else "effect.pull", code, [distance_text])
		"swap":
			return catalog.resolve("effect.swap", code)
	return catalog.format_key("effect.unknown", code, [effect_type if effect_type != "" else "?"])


static func _target_suffix(target: String, code: String, catalog: VoxelTranslations) -> String:
	if target == "" or target == "self":
		return ""
	var key := "target." + target
	if catalog.has_key(key):
		return catalog.resolve(key, code)
	return ""


static func _describe_effect_with_target(effect: Dictionary, code: String, status_labels: Dictionary, catalog: VoxelTranslations, use_formula: bool, stats: Dictionary) -> String:
	var phrase := _describe_effect_phrase(effect, code, status_labels, catalog, use_formula, stats)
	if effect.has("target"):
		phrase += _target_suffix(str(effect.get("target", "self")), code, catalog)
	return phrase


static func describe_effect(effect: Dictionary, locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}, translations = null) -> String:
	var code := normalize_locale(locale)
	var catalog := _catalog(translations)
	return _describe_effect_with_target(effect, code, status_labels, catalog, true, {})


static func _join_phrases(phrases: Array, code: String, catalog: VoxelTranslations) -> String:
	if phrases.is_empty():
		return ""
	if phrases.size() == 1:
		return str(phrases[0])
	var head := str(phrases[0])
	for i in range(1, phrases.size() - 1):
		head = catalog.format_key("description.join_middle", code, [head, str(phrases[i])])
	return catalog.format_key("description.join_last", code, [head, str(phrases[phrases.size() - 1])])


static func _render_effects(effects, fallback_timing: String, locale: String, status_labels: Dictionary, translations, use_formula: bool, stats: Dictionary) -> String:
	var code := normalize_locale(locale)
	var catalog := _catalog(translations)
	if not (effects is Array) or (effects as Array).is_empty():
		return catalog.resolve("description.none", code)
	var groups: Array = []
	for effect_variant in effects:
		if not (effect_variant is Dictionary):
			continue
		var effect: Dictionary = effect_variant
		var timing := str(effect.get("timing", fallback_timing))
		if timing == "":
			timing = fallback_timing
		if groups.is_empty() or str((groups[groups.size() - 1] as Dictionary)["timing"]) != timing:
			groups.append({"timing": timing, "effects": []})
		((groups[groups.size() - 1] as Dictionary)["effects"] as Array).append(effect)
	var sentences: Array = []
	for group_variant in groups:
		var group: Dictionary = group_variant
		var phrases: Array = []
		for effect_variant in group["effects"]:
			var phrase := _describe_effect_with_target(effect_variant as Dictionary, code, status_labels, catalog, use_formula, stats)
			phrases.append(_lower_first(phrase))
		if phrases.is_empty():
			continue
		var body := _join_phrases(phrases, code, catalog)
		var timing_text := catalog.resolve("timing." + str(group["timing"]), code)
		sentences.append(catalog.format_key("description.sentence", code, [timing_text, body]))
	if sentences.is_empty():
		return catalog.resolve("description.none", code)
	return " ".join(sentences)


## Builds the natural localized formula description by grouping consecutive effects sharing
## the same timing into one sentence per timing group.
static func describe_effects(effects, fallback_timing: String = "on_hit", locale: String = DEFAULT_LOCALE, status_labels: Dictionary = {}, translations = null) -> String:
	return _render_effects(effects, fallback_timing, locale, status_labels, translations, true, {})


static func localized_descriptions(effects, fallback_timing: String = "on_hit", status_labels: Dictionary = {}, translations = null) -> Dictionary:
	var result := {}
	for locale in LOCALES:
		result[locale] = describe_effects(effects, fallback_timing, locale, status_labels, translations)
	return result


static func description_data(effects, fallback_timing: String = "on_hit", status_labels: Dictionary = {}, translations = null) -> Dictionary:
	return {"descriptions": localized_descriptions(effects, fallback_timing, status_labels, translations)}


static func _restrictions_text(restrictions, code: String, catalog: VoxelTranslations) -> String:
	if not (restrictions is Dictionary):
		return ""
	var lines: Array = []
	for flag_id_variant in ["prevents_move", "prevents_action", "guaranteed_evasion"]:
		var flag_id := str(flag_id_variant)
		if bool((restrictions as Dictionary).get(flag_id, false)):
			var key := "restriction." + flag_id
			if catalog.has_key(key):
				lines.append(catalog.resolve(key, code))
	return " ".join(lines)


## Renders the description of an ability / Passifs & Statuts / any content dictionary.
## Ability, passive and status entries compute their description from `effects` + catalog
## templates (and status restrictions); other content types resolve their `description_key`.
## `use_formula = true` shows formula parameters (creator); `use_formula = false` computes
## values from caster `stats`.
static func render_description(data: Dictionary, locale: String = DEFAULT_LOCALE, use_formula: bool = true, stats: Dictionary = {}, translations = null, status_labels: Dictionary = {}) -> String:
	var code := normalize_locale(locale)
	var catalog := _catalog(translations)
	var kind := str(data.get("kind", ""))
	if data.has("effects") and (kind == "passive" or kind == "status" or not data.has("kind")):
		var fallback := "on_hit"
		if kind == "passive":
			fallback = "on_turn_start"
		elif kind == "status":
			fallback = "on_apply"
		var rendered := _render_effects(data.get("effects", []), fallback, code, status_labels, catalog, use_formula, stats)
		var restriction_text := _restrictions_text(data.get("restrictions", {}), code, catalog)
		if restriction_text != "":
			if rendered == catalog.resolve("description.none", code):
				return restriction_text
			return rendered + " " + restriction_text
		return rendered
	var description_key := str(data.get("description_key", "")).strip_edges()
	if description_key != "":
		return catalog.resolve(description_key, code)
	var legacy_descriptions = data.get("descriptions", null)
	if legacy_descriptions is Dictionary:
		var localized := str((legacy_descriptions as Dictionary).get(code, "")).strip_edges()
		if localized != "":
			return localized
	var legacy := str(data.get("description", "")).strip_edges()
	if legacy != "":
		return catalog.resolve(legacy, code) if catalog.has_key(legacy) else legacy
	return catalog.resolve("description.none", code)


static func format_description(template_key: String, locale: String = DEFAULT_LOCALE, args: Array = [], translations = null) -> String:
	return _catalog(translations).format_key(template_key, normalize_locale(locale), args)
