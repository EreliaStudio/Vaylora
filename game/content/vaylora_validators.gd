extends RefCounted
## Vaylora content validators. Every validator returns an Array of French error messages
## (shown live in the creator inspector and prefixed by VoxelContentPack.validate()).

const D = preload("res://game/content/vaylora_defs.gd")


static func _is_number(value) -> bool:
	return value is int or value is float


static func _is_bool(value) -> bool:
	return value is bool


static func _int_in(value, minimum: int, maximum: int) -> bool:
	if not _is_number(value):
		return false
	var numeric := float(value)
	if numeric != floor(numeric):
		return false
	return numeric >= float(minimum) and numeric <= float(maximum)


static func _float_in(value, minimum: float, maximum: float) -> bool:
	return _is_number(value) and float(value) >= minimum and float(value) <= maximum


static func _is_color(value) -> bool:
	if not (value is Array) or value.size() < 3 or value.size() > 4:
		return false
	for component in value:
		if not _is_number(component):
			return false
	return true


static func _text(value) -> String:
	return str(value).strip_edges() if value != null else ""


static func _int_text(value: String) -> int:
	var clean := value.strip_edges()
	if clean == "" or not clean.is_valid_int():
		return -999999
	return clean.to_int()


static func _valid_translation_key(value) -> bool:
	return value is String and VayloraTranslations.looks_like_key(value)


static func _validate_optional_key(value, label: String, errors: Array) -> void:
	if value == null or not (value is String):
		errors.append("%s invalide." % label)
		return
	var text := (value as String).strip_edges()
	if text != "" and not VayloraTranslations.looks_like_key(text):
		errors.append("%s invalide : %s (minuscules, chiffres, points et _ attendus)." % [label, text])


static func _validate_effect_duration(effect: Dictionary, prefix: String, label: String, fallback: float, errors: Array) -> void:
	var unit_raw = effect.get("duration_unit", "turns")
	if not D.is_choice(D.STATUS_DURATION_UNIT_CHOICES, unit_raw):
		errors.append("%s : unité de durée invalide : %s." % [prefix, str(unit_raw)])
		return
	var unit := str(unit_raw)
	if unit == "seconds":
		if not _float_in(effect.get("duration", fallback), 0.1, 999.0):
			errors.append("%s : %s doit être un nombre entre 0,1 et 999 secondes." % [prefix, label])
	elif not _int_in(effect.get("duration", fallback), 1, 20):
		errors.append("%s : %s doit être un entier entre 1 et 20." % [prefix, label])


static func _check_ref(pack: VoxelContentPack, type_id: String, value: String, label: String, errors: Array) -> bool:
	if value == "":
		errors.append("%s obligatoire." % label)
		return false
	if not pack.has_content(type_id, value):
		errors.append("%s introuvable : %s." % [label, value])
		return false
	return true


# ---------------------------------------------------------------------------
# Ability
# ---------------------------------------------------------------------------

## Returns the ability effects list, migrating legacy single-kind/power/gauge/status/
## push fields when a pack predates the effects list.
static func _ability_effects(data: Dictionary) -> Array:
	if data.has("effects"):
		return data["effects"] if data["effects"] is Array else []
	var legacy = _legacy_ability_effects(data)
	for effect_variant in legacy:
		if effect_variant is Dictionary and not (effect_variant as Dictionary).has("timing"):
			(effect_variant as Dictionary)["timing"] = "on_hit"
	return legacy


static func _legacy_ability_effects(data: Dictionary) -> Array:
	var kind := _text(data.get("kind", "damage"))
	var legacy: Array = []
	match kind:
		"damage":
			var legacy_damage_type := _text(data.get("damage_type", "magical"))
			if legacy_damage_type != "physical":
				legacy_damage_type = "magical"
			legacy.append({
				"type": "damage",
				"power": data.get("power", 0),
				"ratios": _legacy_ratios(data.get("scaling_stat", "attack")),
				"damage_type": legacy_damage_type,
				"crit_allowed": data.get("crit_allowed", true),
				"hits": data.get("hits", 1),
			})
		"heal":
			legacy.append({"type": "heal", "power": data.get("power", 0), "ratios": _legacy_ratios(data.get("scaling_stat", "none"))})
		"status":
			legacy.append({"type": "status", "status_id": data.get("status_id", ""), "duration": data.get("status_duration", 1)})
		"gauge":
			legacy.append({"type": "gauge", "seconds": data.get("gauge_seconds", 0.0), "percent": data.get("gauge_percent", 0.0)})
		"shield":
			legacy.append({"type": "shield", "power": data.get("power", 0), "ratios": _legacy_ratios(data.get("scaling_stat", "none")), "duration": maxi(1, _int_text(str(data.get("status_duration", 2))))})
		"buff", "debuff":
			legacy.append({"type": kind, "stat": data.get("stat", "hp"), "modifier": data.get("modifier", 0.0), "duration": maxi(1, _int_text(str(data.get("status_duration", 1))))})
		"push":
			legacy.append({"type": "push", "distance": data.get("push_distance", 1)})
		"pull":
			legacy.append({"type": "pull", "distance": data.get("push_distance", 1)})
		"swap":
			legacy.append({"type": "swap"})
	if kind != "status" and _text(data.get("status_id", "")) != "":
		legacy.append({"type": "status", "status_id": data.get("status_id", ""), "duration": data.get("status_duration", 1)})
	if kind != "gauge" and (not is_zero_approx(float(data.get("gauge_seconds", 0.0))) or not is_zero_approx(float(data.get("gauge_percent", 0.0)))):
		legacy.append({"type": "gauge", "seconds": data.get("gauge_seconds", 0.0), "percent": data.get("gauge_percent", 0.0)})
	if kind != "push" and int(data.get("push_distance", 0)) > 0:
		legacy.append({"type": "push", "distance": data.get("push_distance", 0)})
	return legacy


static func _legacy_ratios(scaling_stat) -> Array:
	var scaling := _text(scaling_stat)
	if scaling == "attack" or scaling == "force":
		return [{"stat": "force", "ratio": 100.0}]
	if scaling == "puissance":
		return [{"stat": "puissance", "ratio": 100.0}]
	return []


static func _validate_ratios(ratios, prefix: String, errors: Array) -> void:
	if not (ratios is Array):
		errors.append("%s : ratios doit être une liste {stat, ratio}." % prefix)
		return
	if ratios.size() > 4:
		errors.append("%s : 4 ratios au maximum." % prefix)
	var seen_stats: Dictionary = {}
	for index in ratios.size():
		var ratio = ratios[index]
		var ratio_prefix := "%s · ratio %d" % [prefix, index + 1]
		if not (ratio is Dictionary):
			errors.append("%s : objet {stat, ratio} attendu." % ratio_prefix)
			continue
		var stat_id := _text((ratio as Dictionary).get("stat", ""))
		if not D.is_choice(D.RATIO_STAT_CHOICES, stat_id):
			errors.append("%s : statistique de ratio invalide : %s." % [ratio_prefix, stat_id])
		elif seen_stats.has(stat_id):
			errors.append("%s : statistique en double : %s." % [ratio_prefix, stat_id])
		seen_stats[stat_id] = true
		if not _float_in((ratio as Dictionary).get("ratio", -1.0), 0.0, 999.0):
			errors.append("%s : le ratio doit être entre 0 et 999 %%." % ratio_prefix)


static func _validate_effects(effects, errors: Array, required: bool, allow_target: bool = false, timing_choices: Array = [], pack: VoxelContentPack = null) -> void:
	var allowed_timings: Array = timing_choices if not timing_choices.is_empty() else D.EFFECT_TIMING_CHOICES
	if not (effects is Array):
		errors.append("Le champ effects doit être une liste.")
		return
	if required and effects.is_empty():
		errors.append("Au moins un effet est requis.")
		return
	if effects.size() > 16:
		errors.append("16 effets au maximum.")
	for index in effects.size():
		var effect = effects[index]
		var prefix := "Effet %d" % (index + 1)
		if not (effect is Dictionary):
			errors.append("%s : objet attendu." % prefix)
			continue
		if not D.is_choice(allowed_timings, effect.get("timing", "")):
			errors.append("%s : moment d'application (timing) invalide : %s." % [prefix, str(effect.get("timing", ""))])
		if allow_target and not D.is_choice(D.PASSIVE_EFFECT_TARGET_CHOICES, effect.get("target", "self")):
			errors.append("%s : cible d'effet invalide : %s." % [prefix, str(effect.get("target", ""))])
		var effect_type := _text(effect.get("type", ""))
		if not D.is_choice(D.EFFECT_TYPE_CHOICES, effect_type):
			errors.append("%s : type d'effet invalide : %s." % [prefix, effect_type])
			continue
		match effect_type:
			"damage":
				if not _int_in(effect.get("power", 0), 1, 9999):
					errors.append("%s : la puissance de dégâts doit être un entier entre 1 et 9999." % prefix)
				if not D.is_choice(D.DAMAGE_TYPE_CHOICES, effect.get("damage_type", "physical")):
					errors.append("%s : type de dégâts invalide : %s." % [prefix, str(effect.get("damage_type", ""))])
				_validate_ratios(effect.get("ratios", null), prefix, errors)
				if not _is_bool(effect.get("crit_allowed", true)):
					errors.append("%s : crit_allowed doit être un booléen." % prefix)
				if not _int_in(effect.get("hits", 1), 1, 10):
					errors.append("%s : le nombre de coups doit être un entier entre 1 et 10." % prefix)
			"heal":
				if not _int_in(effect.get("power", 0), 1, 9999):
					errors.append("%s : la puissance de soin doit être un entier entre 1 et 9999." % prefix)
				_validate_ratios(effect.get("ratios", null), prefix, errors)
			"status":
				var status_id := _text(effect.get("status_id", ""))
				if status_id == "":
					errors.append("%s : identifiant de statut obligatoire." % prefix)
				elif pack != null:
					if not pack.has_content(D.TYPE_STATUS, status_id):
						errors.append("%s : statut introuvable : %s." % [prefix, status_id])
					elif not D.is_trait_kind(pack.get_content_def(D.TYPE_STATUS, status_id), D.TRAIT_KIND_STATUS):
						errors.append("%s : l'élément référencé n'est pas un statut : %s." % [prefix, status_id])
				_validate_effect_duration(effect, prefix, "la durée du statut", 1.0, errors)
			"gauge":
				if not _float_in(effect.get("seconds", 0.0), -30.0, 30.0):
					errors.append("%s : la variation de jauge (secondes) doit être entre -30 et 30." % prefix)
				if not _float_in(effect.get("percent", 0.0), -100.0, 100.0):
					errors.append("%s : la variation de jauge (%%) doit être entre -100 et 100." % prefix)
				if is_zero_approx(float(effect.get("seconds", 0.0))) and is_zero_approx(float(effect.get("percent", 0.0))):
					errors.append("%s : au moins une variation de jauge non nulle est requise." % prefix)
			"shield":
				if not _int_in(effect.get("power", 0), 1, 9999):
					errors.append("%s : la puissance du bouclier doit être un entier entre 1 et 9999." % prefix)
				_validate_ratios(effect.get("ratios", null), prefix, errors)
				_validate_effect_duration(effect, prefix, "la durée du bouclier", 2.0, errors)
			"buff", "debuff":
				if not D.is_choice(D.STAT_CHOICES, effect.get("stat", "")):
					errors.append("%s : statistique invalide : %s." % [prefix, str(effect.get("stat", ""))])
				if not _is_number(effect.get("modifier", 0.0)) or is_zero_approx(float(effect.get("modifier", 0.0))):
					errors.append("%s : le modificateur doit être un nombre non nul." % prefix)
				elif not _float_in(effect.get("modifier", 0.0), -999.0, 999.0):
					errors.append("%s : le modificateur doit être entre -999 et 999." % prefix)
				_validate_effect_duration(effect, prefix, "la durée", 2.0, errors)
			"push", "pull":
				if not _int_in(effect.get("distance", 1), 1, 6):
					errors.append("%s : la distance doit être un entier entre 1 et 6." % prefix)
			"cleanse":
				if not _int_in(effect.get("count", 1), 1, 10):
					errors.append("%s : le nombre de statuts dissipés doit être un entier entre 1 et 10." % prefix)


static func validate_ability(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	if not D.is_choice(D.TARGET_TYPE_CHOICES, data.get("target_type", "")):
		errors.append("Type de ciblage invalide : %s." % str(data.get("target_type", "")))
	if not _int_in(data.get("precision", 10), 0, 999):
		errors.append("La Précision de l'attaque doit être un entier entre 0 et 999.")
	if not _is_bool(data.get("max_precision", false)):
		errors.append("Le champ max_precision doit être un booléen.")
	var range_shape := _text(data.get("range_shape", data.get("pattern", "single")))
	if not D.is_choice(D.RANGE_SHAPE_CHOICES, range_shape):
		errors.append("Type de portée invalide : %s." % range_shape)
	if not D.is_choice(D.AREA_SHAPE_CHOICES, data.get("area_shape", "none")):
		errors.append("Forme de zone d'effet invalide : %s." % str(data.get("area_shape", "")))
	if not _int_in(data.get("ap_cost", 0), 0, 10):
		errors.append("Le coût en AP doit être un entier entre 0 et 10.")
	if not _int_in(data.get("range_min", 0), 0, 12):
		errors.append("La portée minimale doit être un entier entre 0 et 12.")
	if not _int_in(data.get("range_max", 0), 0, 12):
		errors.append("La portée maximale doit être un entier entre 0 et 12.")
	if _int_in(data.get("range_min", 0), 0, 12) and _int_in(data.get("range_max", 0), 0, 12) and int(data.get("range_min", 0)) > int(data.get("range_max", 0)):
		errors.append("La portée minimale ne peut pas dépasser la portée maximale.")
	if not _is_bool(data.get("line_of_sight", false)):
		errors.append("Le champ line_of_sight doit être un booléen.")
	if not _int_in(data.get("area_radius", 0), 0, 6):
		errors.append("Le rayon de zone doit être un entier entre 0 et 6.")
	elif _text(data.get("area_shape", "none")) != "none" and int(data.get("area_radius", 0)) < 1:
		errors.append("La zone d'effet requiert un rayon/taille d'au moins 1.")
	if not _int_in(data.get("cooldown", 0), 0, 20):
		errors.append("Le cooldown doit être un entier entre 0 et 20.")
	_validate_effects(_ability_effects(data), errors, true, false, D.EFFECT_TIMING_CHOICES, pack)
	return errors


static func validate_status(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	var kind_raw = data.get("kind", D.TRAIT_KIND_STATUS)
	if not D.is_choice(D.TRAIT_KIND_CHOICES, kind_raw):
		errors.append("Type invalide : %s." % str(kind_raw))
	var kind := D.trait_kind(data)
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	if kind == D.TRAIT_KIND_STATUS:
		_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
		var status_duration_unit = data.get("duration_unit", "turns")
		if not D.is_choice(D.STATUS_DURATION_UNIT_CHOICES, status_duration_unit):
			errors.append("Unité de durée invalide : %s." % str(status_duration_unit))
		elif str(status_duration_unit) == "seconds":
			if not _float_in(data.get("default_duration", 2), 0.1, 999.0):
				errors.append("La durée par défaut doit être un nombre entre 0,1 et 999 secondes.")
		elif not _int_in(data.get("default_duration", 2), 1, 20):
			errors.append("La durée par défaut doit être un entier entre 1 et 20.")
		if not D.is_choice(D.STATUS_STACKING_CHOICES, data.get("stacking", "")):
			errors.append("Mode d'empilement invalide : %s." % str(data.get("stacking", "")))
		if not _int_in(data.get("max_stacks", 1), 1, 10):
			errors.append("Le nombre maximal d'empilements doit être un entier entre 1 et 10.")
		if not D.is_choice(D.STATUS_TICK_PHASE_CHOICES, data.get("tick_phase", "")):
			errors.append("Phase de tick invalide : %s." % str(data.get("tick_phase", "")))
		if not _is_bool(data.get("cleansable", true)):
			errors.append("Le champ cleansable doit être un booléen.")
	# Passives are permanent (infinite duration, not dispellable): duration/stacking/tick
	# fields are ignored by validation and normalized by builders.
	if data.has("color") and not _is_color(data.get("color", [])):
		errors.append("La couleur doit être une couleur RGBA.")
	if data.has("icon") and not (data.get("icon") is String):
		errors.append("L'icône doit être un texte.")
	var restrictions = data.get("restrictions", {})
	if not (restrictions is Dictionary):
		errors.append("Le champ restrictions doit être un objet de drapeaux booléens.")
	else:
		var known_flags := D.choice_ids(D.STATUS_RESTRICTION_CHOICES)
		for flag_variant in (restrictions as Dictionary).keys():
			var flag := str(flag_variant)
			if not known_flags.has(flag):
				errors.append("Restriction inconnue : %s." % flag)
			elif not _is_bool((restrictions as Dictionary).get(flag_variant, false)):
				errors.append("La restriction %s doit être un booléen." % flag)
	_validate_effects(data.get("effects", []), errors, false, true, D.TRAIT_EFFECT_TIMING_CHOICES, pack)
	return errors


# ---------------------------------------------------------------------------
# AI profile
# ---------------------------------------------------------------------------

static func validate_ai_profile(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	var option_fields := [
		["archetype", D.AI_ARCHETYPE_CHOICES, "Archétype"],
		["target_policy", D.AI_TARGET_CHOICES, "Politique de ciblage"],
		["movement_policy", D.AI_MOVEMENT_CHOICES, "Politique de déplacement"],
		["readiness_behavior", D.AI_READINESS_CHOICES, "Comportement readiness"],
		["capture_behavior", D.AI_CAPTURE_CHOICES, "Comportement de capture"],
		["fallback_action", D.AI_FALLBACK_CHOICES, "Action de repli"],
	]
	for entry in option_fields:
		if not D.is_choice(entry[1], data.get(entry[0], "")):
			errors.append("%s invalide : %s." % [entry[2], str(data.get(entry[0], ""))])
	if not _int_in(data.get("preferred_range_min", 1), 0, 12):
		errors.append("La portée préférée minimale doit être un entier entre 0 et 12.")
	if not _int_in(data.get("preferred_range_max", 2), 0, 12):
		errors.append("La portée préférée maximale doit être un entier entre 0 et 12.")
	if _int_in(data.get("preferred_range_min", 1), 0, 12) and _int_in(data.get("preferred_range_max", 2), 0, 12) and int(data.get("preferred_range_min", 1)) > int(data.get("preferred_range_max", 2)):
		errors.append("La portée préférée minimale ne peut pas dépasser la maximale.")
	if not _int_in(data.get("ap_reserve", 0), 0, 10):
		errors.append("La réserve d'AP doit être un entier entre 0 et 10.")
	if not _int_in(data.get("mp_reserve", 0), 0, 12):
		errors.append("La réserve de MP doit être un entier entre 0 et 12.")
	if not _float_in(data.get("aggression", 0.5), 0.0, 1.0):
		errors.append("L'agressivité doit être entre 0 et 1.")
	if not _float_in(data.get("caution", 0.5), 0.0, 1.0):
		errors.append("La prudence doit être entre 0 et 1.")
	for flag in ["focus_fire", "use_terrain", "avoid_end_turn_adjacent"]:
		if not _is_bool(data.get(flag, false)):
			errors.append("Le champ %s doit être un booléen." % flag)
	if not _int_in(data.get("flee_hp_percent", 25), 0, 100):
		errors.append("Le seuil de fuite (PV %) doit être un entier entre 0 et 100.")
	var rules = data.get("ability_rules", [])
	if not (rules is Array):
		errors.append("Le champ ability_rules doit être une liste.")
	else:
		if rules.size() > 32:
			errors.append("32 règles d'attaque au maximum.")
		for index in rules.size():
			var rule = rules[index]
			if not (rule is Dictionary):
				errors.append("Règle d'attaque %d invalide." % (index + 1))
				continue
			var ability_id := _text(rule.get("ability", ""))
			if ability_id == "":
				errors.append("Règle %d : attaque obligatoire." % (index + 1))
			elif not pack.has_content(D.TYPE_ABILITY, ability_id):
				errors.append("Règle %d : attaque introuvable : %s." % [index + 1, ability_id])
			if not _int_in(rule.get("priority", 50), 0, 100):
				errors.append("Règle %d : la priorité doit être un entier entre 0 et 100." % (index + 1))
			if not D.is_choice(D.AI_RULE_CONDITION_CHOICES, rule.get("condition", "")):
				errors.append("Règle %d : condition invalide : %s." % [index + 1, str(rule.get("condition", ""))])
			if not _int_in(rule.get("threshold", 50), 0, 100):
				errors.append("Règle %d : le seuil doit être un entier entre 0 et 100." % (index + 1))
	return errors


# ---------------------------------------------------------------------------
# Species (capture conditions + feat board)
# ---------------------------------------------------------------------------

static func _validate_capture_conditions(conditions, pack: VoxelContentPack, errors: Array) -> void:
	if not (conditions is Array):
		errors.append("Le champ capture_conditions doit être une liste.")
		return
	if conditions.is_empty():
		errors.append("Au moins une condition de capture est requise.")
		return
	for index in conditions.size():
		var condition = conditions[index]
		if not (condition is Dictionary):
			errors.append("Condition de capture %d invalide." % (index + 1))
			continue
		var type := _text(condition.get("type", ""))
		if not D.is_choice(D.CAPTURE_TYPE_CHOICES, type):
			errors.append("Condition de capture %d : type inconnu « %s »." % [index + 1, type])
			continue
		var value := _text(condition.get("value", ""))
		match type:
			"hp_below", "hp_above":
				var percent := _int_text(value)
				if percent < 1 or percent > 99:
					errors.append("Condition de capture %d : pourcentage de PV attendu entre 1 et 99." % (index + 1))
			"has_status":
				if value == "":
					errors.append("Condition de capture %d : identifiant de statut obligatoire." % (index + 1))
				elif pack != null:
					if not pack.has_content(D.TYPE_STATUS, value):
						errors.append("Condition de capture %d : statut introuvable : %s." % [index + 1, value])
					elif not D.is_trait_kind(pack.get_content_def(D.TYPE_STATUS, value), D.TRAIT_KIND_STATUS):
						errors.append("Condition de capture %d : l'élément référencé n'est pas un statut : %s." % [index + 1, value])
			"survived_turns":
				var turns := _int_text(value)
				if turns < 1 or turns > 20:
					errors.append("Condition de capture %d : nombre de tours attendu entre 1 et 20." % (index + 1))
			"adjacent_enemies_max", "adjacent_allies_min":
				var count := _int_text(value)
				if count < 0 or count > 8:
					errors.append("Condition de capture %d : nombre attendu entre 0 et 8." % (index + 1))
			"damaged_by_damage_type":
				if not D.is_choice(D.DAMAGE_TYPE_CHOICES, value):
					errors.append("Condition de capture %d : type de dégâts invalide « %s »." % [index + 1, value])
			"used_ability":
				if value == "" or not pack.has_content(D.TYPE_ABILITY, value):
					errors.append("Condition de capture %d : attaque introuvable : %s." % [index + 1, value])


static func _validate_feat_conditions(conditions, errors: Array, prefix: String, required: bool) -> void:
	if not (conditions is Array):
		errors.append("%s : feat_conditions doit être une liste." % prefix)
		return
	if required and conditions.is_empty():
		errors.append("%s : au moins une condition de déblocage est requise (hors nœud racine)." % prefix)
		return
	for index in conditions.size():
		var condition = conditions[index]
		if not (condition is Dictionary):
			errors.append("%s : condition de déblocage %d invalide." % [prefix, index + 1])
			continue
		if not D.is_choice(D.FEAT_EVENT_CHOICES, condition.get("event", "")):
			errors.append("%s : événement de déblocage %d invalide : %s." % [prefix, index + 1, str(condition.get("event", ""))])
		if not _int_in(condition.get("count", 1), 1, 99999):
			errors.append("%s : condition %d, compteur invalide (entier >= 1)." % [prefix, index + 1])
		if not D.is_choice(D.FEAT_SCOPE_CHOICES, condition.get("scope", "")):
			errors.append("%s : condition %d, portée invalide : %s." % [prefix, index + 1, str(condition.get("scope", ""))])
		if not D.is_choice(D.FEAT_TARGET_CHOICES, condition.get("target", "")):
			errors.append("%s : condition %d, cible invalide : %s." % [prefix, index + 1, str(condition.get("target", ""))])


## Returns the node rewards list, migrating legacy ability/stat/modifier/evolution_species
## fields when a pack predates the `rewards` list.
static func _feat_rewards_from_node(node: Dictionary, kind: String) -> Array:
	if node.has("rewards"):
		return node["rewards"] if node["rewards"] is Array else []
	var legacy: Array = []
	match kind:
		"ability":
			var ability_id := _text(node.get("ability", ""))
			if ability_id != "":
				legacy.append({"type": "ability", "ability": ability_id})
		"passive":
			var passive_text := _text(node.get("description_key", ""))
			if passive_text != "":
				legacy.append({"type": "passive", "passive": passive_text})
		"stat":
			if _is_number(node.get("modifier", 0.0)) and not is_zero_approx(float(node.get("modifier", 0.0))):
				legacy.append({"type": "stat", "stat": str(node.get("stat", "hp")), "modifier": float(node.get("modifier", 0.0))})
		"form":
			var species := _text(node.get("evolution_species", ""))
			if species != "":
				legacy.append({"type": "form", "species": species})
	return legacy


static func _validate_feat_rewards(rewards, pack: VoxelContentPack, species_id: String, prefix: String, errors: Array, required: bool) -> void:
	if not (rewards is Array):
		errors.append("%s : rewards doit être une liste." % prefix)
		return
	if required and rewards.is_empty():
		errors.append("%s : au moins une récompense est requise (hors nœud racine)." % prefix)
		return
	if rewards.size() > 16:
		errors.append("%s : 16 récompenses au maximum." % prefix)
	var seen_stats: Dictionary = {}
	var seen_abilities: Dictionary = {}
	var seen_forms: Dictionary = {}
	var seen_passives: Dictionary = {}
	for index in rewards.size():
		var reward = rewards[index]
		var reward_prefix := "%s · récompense %d" % [prefix, index + 1]
		if not (reward is Dictionary):
			errors.append("%s : objet attendu." % reward_prefix)
			continue
		var reward_type := _text(reward.get("type", ""))
		if not D.is_choice(D.FEAT_REWARD_TYPE_CHOICES, reward_type):
			errors.append("%s : type de récompense invalide : %s." % [reward_prefix, reward_type])
			continue
		match reward_type:
			"passive":
				var passive_id := _text(reward.get("passive", ""))
				if passive_id == "":
					errors.append("%s : passif obligatoire." % reward_prefix)
				elif not pack.has_content(D.TYPE_STATUS, passive_id):
					errors.append("%s : passif introuvable : %s." % [reward_prefix, passive_id])
				elif not D.is_trait_kind(pack.get_content_def(D.TYPE_STATUS, passive_id), D.TRAIT_KIND_PASSIVE):
					errors.append("%s : l'élément référencé n'est pas un passif : %s." % [reward_prefix, passive_id])
				elif seen_passives.has(passive_id):
					errors.append("%s : passif en double : %s." % [reward_prefix, passive_id])
				seen_passives[passive_id] = true
			"stat":
				var stat_id := _text(reward.get("stat", ""))
				if not D.is_choice(D.STAT_CHOICES, stat_id):
					errors.append("%s : statistique invalide : %s." % [reward_prefix, stat_id])
				elif seen_stats.has(stat_id):
					errors.append("%s : statistique en double : %s." % [reward_prefix, stat_id])
				seen_stats[stat_id] = true
				if not _is_number(reward.get("modifier", 0.0)) or is_zero_approx(float(reward.get("modifier", 0.0))):
					errors.append("%s : le modificateur de statistique doit être un nombre non nul." % reward_prefix)
				elif not _float_in(reward.get("modifier", 0.0), -999.0, 999.0):
					errors.append("%s : le modificateur doit être entre -999 et 999." % reward_prefix)
			"ability":
				var ability_id := _text(reward.get("ability", ""))
				if ability_id == "":
					errors.append("%s : attaque obligatoire." % reward_prefix)
				elif not pack.has_content(D.TYPE_ABILITY, ability_id):
					errors.append("%s : attaque introuvable : %s." % [reward_prefix, ability_id])
				elif seen_abilities.has(ability_id):
					errors.append("%s : attaque en double : %s." % [reward_prefix, ability_id])
				seen_abilities[ability_id] = true
			"form":
				var target_species := _text(reward.get("species", ""))
				if target_species == "":
					errors.append("%s : espèce de nouvelle forme obligatoire." % reward_prefix)
				elif target_species == species_id:
					errors.append("%s : une espèce ne peut pas débloquer sa propre forme." % reward_prefix)
				elif not pack.has_content(D.TYPE_SPECIES, target_species):
					errors.append("%s : espèce de nouvelle forme introuvable : %s." % [reward_prefix, target_species])
				elif seen_forms.has(target_species):
					errors.append("%s : forme en double : %s." % [reward_prefix, target_species])
				seen_forms[target_species] = true


static func _validate_feat_nodes(nodes, pack: VoxelContentPack, species_id: String, errors: Array) -> void:
	if not (nodes is Array):
		errors.append("Le champ feat_nodes doit être une liste.")
		return
	if nodes.is_empty():
		errors.append("Au moins un nœud de Feat Board est requis (nœud racine cercle 0).")
		return
	var node_ids: Dictionary = {}
	var parsed: Array = []
	var has_circle_zero := false
	for index in nodes.size():
		var node = nodes[index]
		if not (node is Dictionary):
			errors.append("Nœud de feat %d invalide." % (index + 1))
			continue
		var node_id := _text(node.get("id", ""))
		var prefix := "Nœud %s" % node_id if node_id != "" else "Nœud %d" % (index + 1)
		if node_id == "" or not D.is_identifier(node_id):
			errors.append("%s : identifiant invalide (minuscules, chiffres et _ uniquement)." % prefix)
		elif node_ids.has(node_id):
			errors.append("%s : identifiant de nœud en double." % prefix)
		else:
			node_ids[node_id] = true
		var circle_ok := _int_in(node.get("circle", 0), 0, 8)
		if not circle_ok:
			errors.append("%s : le cercle doit être un entier entre 0 et 8." % prefix)
		var circle := int(node.get("circle", 0)) if circle_ok else 0
		if circle_ok and circle == 0:
			has_circle_zero = true
		if not _valid_translation_key(node.get("name_key", "")):
			errors.append("%s : clé de nom obligatoire et valide." % prefix)
		_validate_optional_key(node.get("description_key", ""), "%s : clé de description" % prefix, errors)
		var kind := D.normalize_feat_kind(_text(node.get("kind", "")))
		if not D.is_choice(D.FEAT_KIND_CHOICES, kind):
			errors.append("%s : type de nœud invalide : %s." % [prefix, _text(node.get("kind", ""))])
		if not _int_in(node.get("tier", 1), 1, 8):
			errors.append("%s : le tier doit être un entier entre 1 et 8." % prefix)
		if kind == "form" and circle < 1:
			errors.append("%s : un nœud de nouvelle forme doit être placé en cercle 1 ou plus." % prefix)
		if node.has("pos"):
			var pos = node["pos"]
			if not (pos is Array) or pos.size() < 2 or not _is_number(pos[0]) or not _is_number(pos[1]):
				errors.append("%s : position invalide (paire [x, y] attendue)." % prefix)
		var requires = node.get("requires", [])
		var requires_list: Array = []
		if not (requires is Array):
			errors.append("%s : requires doit être une liste." % prefix)
		else:
			for req in requires:
				var req_id := _text(req)
				if req_id == "":
					errors.append("%s : prérequis vide." % prefix)
				else:
					requires_list.append(req_id)
			if circle > 0 and requires_list.is_empty():
				errors.append("%s : un nœud de cercle > 0 doit avoir au moins un prérequis." % prefix)
		var condition_required := circle > 0
		_validate_feat_conditions(node.get("feat_conditions", []), errors, prefix, condition_required)
		var rewards := _feat_rewards_from_node(node, kind)
		_validate_feat_rewards(rewards, pack, species_id, prefix, errors, circle > 0)
		parsed.append({"id": node_id, "prefix": prefix, "requires": requires_list})
	if not has_circle_zero:
		errors.append("Le Feat Board doit contenir au moins un nœud de cercle 0.")
	for entry in parsed:
		for req_id in entry["requires"]:
			if req_id == entry["id"]:
				errors.append("%s : un nœud ne peut pas se requérir lui-même." % entry["prefix"])
			elif not node_ids.has(req_id):
				errors.append("%s : prérequis introuvable : %s." % [entry["prefix"], req_id])
	var dependency_map: Dictionary = {}
	for entry in parsed:
		dependency_map[str(entry["id"])] = entry["requires"]
	if _feat_graph_has_cycle(dependency_map):
		errors.append("Le Feat Board contient un cycle de prérequis (les liens doivent former un arbre/graphe acyclique).")


static func _feat_graph_has_cycle(dependency_map: Dictionary) -> bool:
	var states: Dictionary = {}
	for node_id in dependency_map:
		if _feat_cycle_visit(str(node_id), dependency_map, states):
			return true
	return false


static func _feat_cycle_visit(node_id: String, dependency_map: Dictionary, states: Dictionary) -> bool:
	var state := int(states.get(node_id, 0))
	if state == 1:
		return true
	if state == 2:
		return false
	states[node_id] = 1
	var requires = dependency_map.get(node_id, [])
	if requires is Array:
		for parent_variant in requires:
			var parent_id := str(parent_variant)
			if not dependency_map.has(parent_id):
				continue
			if _feat_cycle_visit(parent_id, dependency_map, states):
				return true
	states[node_id] = 2
	return false


static func validate_species(data: Dictionary, pack: VoxelContentPack, id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	if not _valid_translation_key(data.get("base_form_key", "")):
		errors.append("La clé de nom de la forme de base est obligatoire et valide.")
	if not D.is_choice(D.ROLE_CHOICES, data.get("role", "")):
		errors.append("Rôle invalide : %s." % str(data.get("role", "")))
	if not _int_in(data.get("rarity", 1), 1, 5):
		errors.append("La rareté doit être un entier entre 1 et 5.")
	var visual_entity := _text(data.get("visual_entity", ""))
	if visual_entity != "" and not pack.has_content("entity", visual_entity):
		errors.append("Entité visuelle introuvable : %s." % visual_entity)
	var model_id := _text(data.get("model", ""))
	if model_id != "" and not pack.model_defs.has(model_id):
		errors.append("Modèle introuvable : %s." % model_id)
	if not _is_color(data.get("tint", [1, 1, 1, 1])):
		errors.append("La teinte doit être une couleur RGBA.")
	if not _int_in(data.get("hp", 1), 1, 9999):
		errors.append("Les PV de base doivent être un entier entre 1 et 9999.")
	if not _int_in(data.get("ap", 1), 1, 10):
		errors.append("Les AP de base doivent être un entier entre 1 et 10.")
	if not _int_in(data.get("mp", 0), 0, 20):
		errors.append("Les MP de base doivent être un entier entre 0 et 20.")
	if not _float_in(data.get("readiness_seconds", 1.0), 0.5, 999.0):
		errors.append("Le temps de readiness doit être entre 0.5 et 999 secondes.")
	if not _int_in(data.get("force", 0), 0, 999):
		errors.append("La Force de base doit être un entier entre 0 et 999.")
	if not _int_in(data.get("puissance", 0), 0, 999):
		errors.append("La Puissance de base doit être un entier entre 0 et 999.")
	if not _int_in(data.get("defense", 0), 0, 999):
		errors.append("La Défense de base doit être un entier entre 0 et 999.")
	if not _int_in(data.get("resistance", 0), 0, 999):
		errors.append("La Résistance de base doit être un entier entre 0 et 999.")
	if not _int_in(data.get("esquive", 0), 0, 999):
		errors.append("L'Esquive de base doit être un entier entre 0 et 999.")
	if not _int_in(data.get("precision", 0), 0, 999):
		errors.append("La Précision de base doit être un entier entre 0 et 999.")
	if not _float_in(data.get("crit_chance", 0.0), 0.0, 100.0):
		errors.append("La chance de critique doit être entre 0 et 100 %.")
	var base_ability := _text(data.get("base_ability", ""))
	if base_ability == "":
		errors.append("L'attaque de base est obligatoire.")
	elif not pack.has_content(D.TYPE_ABILITY, base_ability):
		errors.append("Attaque de base introuvable : %s." % base_ability)
	_validate_capture_conditions(data.get("capture_conditions", []), pack, errors)
	_validate_feat_nodes(data.get("feat_nodes", []), pack, id, errors)
	return errors


# ---------------------------------------------------------------------------
# Unique creature instance
# ---------------------------------------------------------------------------

static func validate_creature(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	var species_id := _text(data.get("species", ""))
	if species_id == "":
		errors.append("L'espèce est obligatoire.")
	elif not pack.has_content(D.TYPE_SPECIES, species_id):
		errors.append("Espèce introuvable : %s." % species_id)
	var ai_id := _text(data.get("ai_profile", ""))
	if ai_id == "":
		errors.append("Le profil d'IA est obligatoire.")
	elif not pack.has_content(D.TYPE_AI, ai_id):
		errors.append("Profil d'IA introuvable : %s." % ai_id)
	if not D.is_choice(D.CREATURE_ROLE_CHOICES, data.get("role", "")):
		errors.append("Rôle de créature invalide : %s." % str(data.get("role", "")))
	var feat_nodes = data.get("feat_nodes", [])
	if not (feat_nodes is Array):
		errors.append("Le champ feat_nodes doit être une liste.")
	else:
		var species_def: Dictionary = pack.get_content_def(D.TYPE_SPECIES, species_id) if species_id != "" else {}
		var known_nodes: Dictionary = {}
		if species_def.get("feat_nodes", []) is Array:
			for node in species_def.get("feat_nodes", []):
				if node is Dictionary:
					known_nodes[str(node.get("id", ""))] = node
		var seen: Dictionary = {}
		var selected_form_tiers: Dictionary = {}
		for index in feat_nodes.size():
			var node_id := _text(feat_nodes[index])
			if node_id == "":
				errors.append("Nœud de feat %d vide." % (index + 1))
			elif seen.has(node_id):
				errors.append("Nœud de feat en double : %s." % node_id)
			elif species_id != "" and pack.has_content(D.TYPE_SPECIES, species_id) and not known_nodes.has(node_id):
				errors.append("Nœud de feat introuvable dans l'espèce %s : %s." % [species_id, node_id])
			elif known_nodes.has(node_id):
				var node_def: Dictionary = known_nodes[node_id]
				if D.normalize_feat_kind(_text(node_def.get("kind", ""))) == "form":
					var tier := int(node_def.get("tier", 1))
					if selected_form_tiers.has(tier):
						errors.append("Nœuds de nouvelle forme mutuellement exclusifs au tier %d : %s et %s." % [tier, str(selected_form_tiers[tier]), node_id])
					else:
						selected_form_tiers[tier] = node_id
			seen[node_id] = true
	for field in ["mod_hp", "mod_force", "mod_puissance", "mod_defense", "mod_resistance", "mod_esquive", "mod_precision"]:
		if not _int_in(data.get(field, 0), -999, 999):
			errors.append("%s doit être un entier entre -999 et 999." % field)
	if not _float_in(data.get("mod_crit_chance", 0.0), -100.0, 100.0):
		errors.append("mod_crit_chance doit être entre -100 et 100.")
	if not _int_in(data.get("mod_ap", 0), -5, 5):
		errors.append("mod_ap doit être un entier entre -5 et 5.")
	if not _int_in(data.get("mod_mp", 0), -10, 10):
		errors.append("mod_mp doit être un entier entre -10 et 10.")
	if not _float_in(data.get("mod_readiness_seconds", 0.0), -10.0, 10.0):
		errors.append("mod_readiness_seconds doit être entre -10 et 10.")
	if not _float_in(data.get("scale", 1.0), 0.25, 4.0):
		errors.append("L'échelle doit être entre 0.25 et 4.0.")
	if not _is_color(data.get("tint", [1, 1, 1, 1])):
		errors.append("La teinte doit être une couleur RGBA.")
	return errors


# ---------------------------------------------------------------------------
# Encounter (wild / trainer / champion / league, 9 teams of 6)
# ---------------------------------------------------------------------------

static func validate_encounter(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	_validate_optional_key(data.get("trainer_name_key", ""), "La clé de nom du dresseur", errors)
	_validate_optional_key(data.get("intro_text_key", ""), "La clé de texte d'introduction", errors)
	var kind := _text(data.get("kind", ""))
	if not D.is_choice(D.ENCOUNTER_KIND_CHOICES, kind):
		errors.append("Type de combat invalide : %s." % kind)
	if kind != "wild" and not _valid_translation_key(data.get("trainer_name_key", "")):
		errors.append("La clé de nom du dresseur / champion est obligatoire pour ce type de combat.")
	var arena_id := _text(data.get("arena", ""))
	if kind == "champion" and arena_id == "":
		errors.append("Une arène est obligatoire pour un champion.")
	if arena_id != "" and not pack.has_content(D.TYPE_ARENA, arena_id):
		errors.append("Arène introuvable : %s." % arena_id)
	var town_id := _text(data.get("town", ""))
	if town_id != "" and not pack.has_content(D.TYPE_TOWN, town_id):
		errors.append("Ville introuvable : %s." % town_id)
	var badge_id := _text(data.get("badge_id", ""))
	if kind == "champion":
		if badge_id == "":
			errors.append("Un identifiant de badge est obligatoire pour un champion.")
		elif arena_id != "" and pack.has_content(D.TYPE_ARENA, arena_id):
			var arena_badge := _text(pack.get_content_def(D.TYPE_ARENA, arena_id).get("badge_id", ""))
			if arena_badge != "" and arena_badge != badge_id:
				errors.append("Le badge (%s) ne correspond pas à celui de l'arène (%s)." % [badge_id, arena_badge])
	if not _is_bool(data.get("can_flee", true)):
		errors.append("Le champ can_flee doit être un booléen.")
	elif not bool(data.get("can_flee", true)) and kind == "wild":
		errors.append("Une rencontre sauvage doit pouvoir être fuie (can_flee = true).")
	elif bool(data.get("can_flee", true)) and kind in ["champion", "league_elite", "league_champion"]:
		errors.append("Un champion ou la Ligue ne peut pas être fui (can_flee = false).")
	var require_all := kind in ["champion", "league_elite", "league_champion"]
	var teams = data.get("teams", [])
	if not (teams is Array):
		errors.append("Le champ teams doit être une liste.")
	elif teams.size() != D.TEAM_COUNT:
		errors.append("Le combat doit définir exactement %d équipes (reçu %d)." % [D.TEAM_COUNT, teams.size()])
	else:
		for index in D.TEAM_COUNT:
			var team = teams[index]
			var prefix := "Équipe %d (%s)" % [index + 1, D.team_tier_label(index)]
			if not (team is Dictionary):
				errors.append("%s : objet attendu." % prefix)
				continue
			var members = team.get("creatures", [])
			if not (members is Array):
				errors.append("%s : creatures doit être une liste." % prefix)
				continue
			if members.size() > D.MAX_TEAM_MEMBERS:
				errors.append("%s : %d créatures au maximum." % [prefix, D.MAX_TEAM_MEMBERS])
			if members.is_empty() and (index == 0 or require_all):
				if index == 0:
					errors.append("%s : au moins une créature est requise." % prefix)
				else:
					errors.append("%s : équipe vide (les %d équipes sont requises pour ce type de combat)." % [prefix, D.TEAM_COUNT])
			var seen: Dictionary = {}
			for member in members:
				var creature_id := _text(member)
				if creature_id == "":
					errors.append("%s : emplacement de créature vide." % prefix)
				elif not pack.has_content(D.TYPE_CREATURE, creature_id):
					errors.append("%s : créature introuvable : %s." % [prefix, creature_id])
				elif seen.has(creature_id):
					errors.append("%s : créature en double : %s." % [prefix, creature_id])
				seen[creature_id] = true
	return errors


# ---------------------------------------------------------------------------
# Arena, town
# ---------------------------------------------------------------------------

static func _validate_prefab(ref: String, label: String, required: bool, errors: Array) -> void:
	if ref == "":
		if required:
			errors.append("%s obligatoire." % label)
		return
	if not D.is_identifier(ref):
		errors.append("%s : identifiant de prefab invalide « %s »." % [label, ref])
		return
	if not D.prefab_exists(ref):
		errors.append("%s introuvable : %s (créez-le dans un document Prefab du Studio)." % [label, ref])


static func validate_arena(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	var town_id := _text(data.get("town", ""))
	if town_id != "" and not pack.has_content(D.TYPE_TOWN, town_id):
		errors.append("Ville introuvable : %s." % town_id)
	var biome_id := _text(data.get("biome", ""))
	if biome_id != "" and not pack.has_content(D.TYPE_BIOME, biome_id):
		errors.append("Biome introuvable : %s." % biome_id)
	var champion_id := _text(data.get("champion", ""))
	if champion_id != "":
		if not pack.has_content(D.TYPE_ENCOUNTER, champion_id):
			errors.append("Combat de champion introuvable : %s." % champion_id)
		elif _text(pack.get_content_def(D.TYPE_ENCOUNTER, champion_id).get("kind", "")) != "champion":
			errors.append("Le combat associé à l'arène doit être de type champion : %s." % champion_id)
	_validate_prefab(_text(data.get("interior_prefab", "")), "Prefab intérieur", true, errors)
	if _text(data.get("interior_marker", "")) == "":
		errors.append("Le marqueur d'entrée intérieur est obligatoire (ex. entry).")
	_validate_prefab(_text(data.get("exterior_prefab", "")), "Prefab extérieur", false, errors)
	if _text(data.get("badge_id", "")) == "":
		errors.append("L'identifiant du badge est obligatoire.")
	if not _valid_translation_key(data.get("badge_name_key", "")):
		errors.append("La clé de nom du badge est obligatoire et valide.")
	if not _is_color(data.get("theme_color", [1, 1, 1, 1])):
		errors.append("La couleur de thème doit être une couleur RGBA.")
	if not _int_in(data.get("order_index", 0), 0, 999):
		errors.append("L'ordre doit être un entier entre 0 et 999.")
	return errors


static func validate_town(data: Dictionary, pack: VoxelContentPack, id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	var biome_id := _text(data.get("biome", ""))
	if biome_id != "" and not pack.has_content(D.TYPE_BIOME, biome_id):
		errors.append("Biome introuvable : %s." % biome_id)
	var arena_id := _text(data.get("arena", ""))
	if arena_id != "" and not pack.has_content(D.TYPE_ARENA, arena_id):
		errors.append("Arène introuvable : %s." % arena_id)
	_validate_prefab(_text(data.get("prefab", "")), "Prefab de ville", false, errors)
	for flag in ["heal", "reserve"]:
		if not _is_bool(data.get(flag, true)):
			errors.append("Le champ %s doit être un booléen." % flag)
	var connections = data.get("connections", [])
	if not (connections is Array):
		errors.append("Le champ connections doit être une liste.")
	else:
		var seen: Dictionary = {}
		for connection in connections:
			var target := _text(connection)
			if target == "":
				errors.append("Connexion de ville vide.")
			elif target == id:
				errors.append("Une ville ne peut pas être connectée à elle-même.")
			elif not pack.has_content(D.TYPE_TOWN, target):
				errors.append("Ville connectée introuvable : %s." % target)
			elif seen.has(target):
				errors.append("Connexion en double : %s." % target)
			seen[target] = true
	if not _is_color(data.get("theme_color", [1, 1, 1, 1])):
		errors.append("La couleur de thème doit être une couleur RGBA.")
	if not _int_in(data.get("order_index", 0), 0, 999):
		errors.append("L'ordre doit être un entier entre 0 et 999.")
	return errors


# ---------------------------------------------------------------------------
# Biome + sub-biomes + wild encounter tables
# ---------------------------------------------------------------------------

static func _validate_strata(strata, pack: VoxelContentPack, errors: Array) -> void:
	if not (strata is Array):
		errors.append("Le champ strata doit être une liste.")
		return
	if strata.is_empty():
		errors.append("Au moins une strate géologique est requise.")
		return
	if strata.size() > 32:
		errors.append("32 strates géologiques au maximum.")
	for index in strata.size():
		var layer = strata[index]
		var prefix := "Strate %d" % (index + 1)
		if not (layer is Dictionary):
			errors.append("%s : objet attendu." % prefix)
			continue
		if not _valid_translation_key(layer.get("name_key", "")):
			errors.append("%s : clé de nom obligatoire et valide." % prefix)
		var voxel_id := _text(layer.get("voxel", ""))
		if voxel_id == "":
			errors.append("%s : voxel obligatoire." % prefix)
		elif not pack.voxel_defs.has(voxel_id):
			errors.append("%s : voxel introuvable : %s." % [prefix, voxel_id])
		var thickness_ok := _int_in(layer.get("thickness", -1), 0, 256)
		if not thickness_ok:
			errors.append("%s : l'épaisseur doit être un entier entre 0 et 256." % prefix)
		elif int(layer.get("thickness", 0)) == 0 and index < strata.size() - 1:
			errors.append("%s : seule la dernière strate peut être infinie (épaisseur 0)." % prefix)


static func _validate_perlin_layers(layers, errors: Array) -> void:
	if not (layers is Array):
		errors.append("Le champ perlin_layers doit être une liste.")
		return
	if layers.is_empty():
		errors.append("Au moins une couche de Perlin est requise pour la hauteur.")
		return
	if layers.size() > 16:
		errors.append("16 couches de Perlin au maximum.")
	for index in layers.size():
		var layer = layers[index]
		var prefix := "Perlin %d" % (index + 1)
		if not (layer is Dictionary):
			errors.append("%s : objet attendu." % prefix)
			continue
		if not _int_in(layer.get("seed_offset", 0), -100000, 100000):
			errors.append("%s : le décalage de graine doit être un entier entre -100000 et 100000." % prefix)
		if not _float_in(layer.get("frequency", 0.02), 0.0001, 1.0):
			errors.append("%s : la fréquence (scale) doit être entre 0.0001 et 1.0." % prefix)
		if not _int_in(layer.get("octaves", 2), 1, 8):
			errors.append("%s : les octaves doivent être un entier entre 1 et 8." % prefix)
		if not _float_in(layer.get("persistence", 0.5), 0.0, 1.0):
			errors.append("%s : la persistance doit être entre 0 et 1." % prefix)
		if not _float_in(layer.get("lacunarity", 2.0), 1.0, 4.0):
			errors.append("%s : la lacunarité doit être entre 1 et 4." % prefix)
		if not _float_in(layer.get("weight", 1.0), -10.0, 10.0) or is_zero_approx(float(layer.get("weight", 1.0))):
			errors.append("%s : le poids doit être entre -10 et 10 et non nul." % prefix)
		if not _float_in(layer.get("offset", 0.0), -1.0, 1.0):
			errors.append("%s : le décalage doit être entre -1 et 1." % prefix)


static func _validate_bush_wild_encounters(entries, pack: VoxelContentPack, prefix: String, errors: Array, required: bool) -> void:
	if not (entries is Array):
		errors.append("%s : bush_wild_encounters doit être une liste." % prefix)
		return
	if required and entries.is_empty():
		errors.append("%s : au moins un combat sauvage de buisson est requis quand has_wild_bushes est activé." % prefix)
		return
	var seen: Dictionary = {}
	for index in entries.size():
		var entry = entries[index]
		var entry_prefix := "%s · buisson %d" % [prefix, index + 1]
		if not (entry is Dictionary):
			errors.append("%s : objet attendu." % entry_prefix)
			continue
		var encounter_id := _text(entry.get("encounter", ""))
		if encounter_id == "":
			errors.append("%s : combat sauvage obligatoire." % entry_prefix)
		elif not pack.has_content(D.TYPE_ENCOUNTER, encounter_id):
			errors.append("%s : combat introuvable : %s." % [entry_prefix, encounter_id])
		elif _text(pack.get_content_def(D.TYPE_ENCOUNTER, encounter_id).get("kind", "")) != "wild":
			errors.append("%s : le combat %s n'est pas de type sauvage." % [entry_prefix, encounter_id])
		elif seen.has(encounter_id):
			errors.append("%s : combat en double : %s." % [entry_prefix, encounter_id])
		seen[encounter_id] = true
		if not _float_in(entry.get("weight", 1.0), 0.0001, 1000.0):
			errors.append("%s : le poids doit être > 0 et <= 1000." % entry_prefix)
		var min_ok := _int_in(entry.get("min_badges", 0), 0, D.MAX_BADGES)
		var max_ok := _int_in(entry.get("max_badges", D.MAX_BADGES), 0, D.MAX_BADGES)
		if not min_ok or not max_ok:
			errors.append("%s : la plage de badges doit être entre 0 et %d." % [entry_prefix, D.MAX_BADGES])
		elif int(entry.get("min_badges", 0)) > int(entry.get("max_badges", D.MAX_BADGES)):
			errors.append("%s : min_badges ne peut pas dépasser max_badges." % entry_prefix)


static func _validate_sub_biome_prefabs(prefabs, pack: VoxelContentPack, prefix: String, errors: Array) -> void:
	if not (prefabs is Array):
		errors.append("%s : prefabs doit être une liste." % prefix)
		return
	if prefabs.size() > 32:
		errors.append("%s : 32 prefabs au maximum." % prefix)
	for index in prefabs.size():
		var entry = prefabs[index]
		var entry_prefix := "%s · prefab %d" % [prefix, index + 1]
		if not (entry is Dictionary):
			errors.append("%s : objet attendu." % entry_prefix)
			continue
		var prefab_id := _text(entry.get("prefab", ""))
		var prefab_path_ok := false
		if prefab_id == "":
			errors.append("%s : prefab obligatoire." % entry_prefix)
		elif not D.is_identifier(prefab_id):
			errors.append("%s : identifiant de prefab invalide « %s »." % [entry_prefix, prefab_id])
		elif not D.prefab_exists(prefab_id):
			errors.append("%s : prefab introuvable : %s." % [entry_prefix, prefab_id])
		else:
			prefab_path_ok = true
		if not _float_in(entry.get("weight", 1.0), 0.0001, 1000.0):
			errors.append("%s : le poids doit être > 0 et <= 1000." % entry_prefix)
		if not _is_bool(entry.get("has_wild_bushes", false)):
			errors.append("%s : has_wild_bushes doit être un booléen." % entry_prefix)
		var has_bushes := bool(entry.get("has_wild_bushes", false)) if _is_bool(entry.get("has_wild_bushes", false)) else false
		var marker := _text(entry.get("bush_marker", "bush"))
		if has_bushes:
			if marker == "":
				errors.append("%s : un marqueur de buisson (bush_marker) est obligatoire." % entry_prefix)
			elif prefab_path_ok:
				var prefab_data := D.load_prefab(prefab_id)
				var markers = prefab_data.get("markers", [])
				var found_marker := false
				if markers is Array:
					for marker_variant in markers:
						if marker_variant is Dictionary and _text((marker_variant as Dictionary).get("tag", "")) == marker:
							found_marker = true
							break
				if not found_marker:
					errors.append("%s : le prefab %s ne contient aucun marqueur de buisson « %s »." % [entry_prefix, prefab_id, marker])
		_validate_bush_wild_encounters(entry.get("bush_wild_encounters", []), pack, entry_prefix, errors, has_bushes)


static func validate_biome(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	if not _float_in(data.get("temperature", 0.0), -1.0, 1.0):
		errors.append("La température doit être entre -1 et 1.")
	if not _float_in(data.get("humidity", 0.0), 0.0, 1.0):
		errors.append("L'humidité doit être entre 0 et 1.")
	if not D.is_choice(D.BIOME_WEATHER_CHOICES, data.get("weather", "")):
		errors.append("Météo invalide : %s." % str(data.get("weather", "")))
	var surface := _text(data.get("surface_voxel", ""))
	if surface == "":
		errors.append("Le voxel de surface est obligatoire.")
	elif not pack.voxel_defs.has(surface):
		errors.append("Voxel de surface introuvable : %s." % surface)
	if not _is_color(data.get("grass_tint", [0.42, 0.72, 0.35, 1.0])):
		errors.append("La teinte d'herbe doit être une couleur RGBA.")
	if not _int_in(data.get("tree_density", 0), 0, 64):
		errors.append("La densité d'arbres doit être un entier entre 0 et 64.")
	if data.has("prefabs"):
		errors.append("Les prefabs se définissent uniquement dans les sous-biomes, pas à la racine du biome.")
	_validate_strata(data.get("strata", []), pack, errors)
	_validate_perlin_layers(data.get("perlin_layers", []), errors)
	if not _int_in(data.get("height_step", 5), 1, 16):
		errors.append("La hauteur d'un niveau (height_step) doit être un entier entre 1 et 16 voxels.")
	if not _int_in(data.get("base_height", 8), 0, 128):
		errors.append("La hauteur de base doit être un entier entre 0 et 128.")
	if not _int_in(data.get("height_levels", 4), 1, 12):
		errors.append("Le nombre de niveaux de hauteur doit être un entier entre 1 et 12.")
	_validate_ref_list(data.get("stairs_voxels", []), "voxel", "Voxels d'escalier", pack, errors, true)
	_validate_ref_list(data.get("slope_voxels", []), "voxel", "Voxels de pente", pack, errors, true)
	if not _int_in(data.get("road_width", 3), 1, 9):
		errors.append("La largeur des routes doit être un entier entre 1 et 9.")
	var road_blocks = data.get("road_blocks", [])
	if not (road_blocks is Array):
		errors.append("Le champ road_blocks doit être une liste.")
	elif road_blocks.is_empty():
		errors.append("Au moins un bloc de route est requis.")
	else:
		var seen_road_voxels: Dictionary = {}
		for index in road_blocks.size():
			var road = road_blocks[index]
			var road_prefix := "Route %d" % (index + 1)
			if not (road is Dictionary):
				errors.append("%s : objet attendu." % road_prefix)
				continue
			var road_voxel := _text(road.get("voxel", ""))
			if road_voxel == "":
				errors.append("%s : voxel obligatoire." % road_prefix)
			elif not pack.voxel_defs.has(road_voxel):
				errors.append("%s : voxel introuvable : %s." % [road_prefix, road_voxel])
			elif seen_road_voxels.has(road_voxel):
				errors.append("%s : voxel en double : %s." % [road_prefix, road_voxel])
			seen_road_voxels[road_voxel] = true
			if not _float_in(road.get("weight", 1.0), 0.0001, 1000.0):
				errors.append("%s : le poids doit être > 0 et <= 1000." % road_prefix)
	var sub_biomes = data.get("sub_biomes", [])
	if not (sub_biomes is Array):
		errors.append("Le champ sub_biomes doit être une liste.")
		return errors
	if sub_biomes.is_empty():
		errors.append("Au moins un sous-biome est requis.")
		return errors
	var seen_sub_ids: Dictionary = {}
	for index in sub_biomes.size():
		var sub = sub_biomes[index]
		var prefix := "Sous-biome %d" % (index + 1)
		if not (sub is Dictionary):
			errors.append("%s : objet attendu." % prefix)
			continue
		var sub_id := _text(sub.get("id", ""))
		if sub_id == "" or not D.is_identifier(sub_id):
			errors.append("%s : identifiant invalide (minuscules, chiffres et _ uniquement)." % prefix)
		elif seen_sub_ids.has(sub_id):
			errors.append("%s : identifiant de sous-biome en double « %s »." % [prefix, sub_id])
		else:
			seen_sub_ids[sub_id] = true
			prefix = "Sous-biome %s" % sub_id
		if not _valid_translation_key(sub.get("name_key", "")):
			errors.append("%s : clé de nom obligatoire et valide." % prefix)
		_validate_optional_key(sub.get("description_key", ""), "%s : clé de description" % prefix, errors)
		if not _float_in(sub.get("weight", 1.0), 0.0001, 1000.0):
			errors.append("%s : le poids doit être > 0 et <= 1000." % prefix)
		var min_badges_ok := _int_in(sub.get("min_badges", 0), 0, D.MAX_BADGES)
		var max_badges_ok := _int_in(sub.get("max_badges", D.MAX_BADGES), 0, D.MAX_BADGES)
		if not min_badges_ok or not max_badges_ok:
			errors.append("%s : la plage de badges doit être entre 0 et %d." % [prefix, D.MAX_BADGES])
		elif int(sub.get("min_badges", 0)) > int(sub.get("max_badges", D.MAX_BADGES)):
			errors.append("%s : min_badges ne peut pas dépasser max_badges." % prefix)
		if not _float_in(sub.get("encounter_rate", 0.0), 0.0, 100.0):
			errors.append("%s : le taux de rencontre doit être entre 0 et 100." % prefix)
		var sub_surface := _text(sub.get("surface_voxel", ""))
		if sub_surface != "" and not pack.voxel_defs.has(sub_surface):
			errors.append("%s : voxel de surface introuvable : %s." % [prefix, sub_surface])
		var wild_encounters = sub.get("wild_encounters", [])
		if not (wild_encounters is Array):
			errors.append("%s : wild_encounters doit être une liste." % prefix)
			continue
		if wild_encounters.is_empty():
			errors.append("%s : au moins un combat sauvage doit être défini." % prefix)
		var seen_encounters: Dictionary = {}
		for entry_index in wild_encounters.size():
			var entry = wild_encounters[entry_index]
			var entry_prefix := "%s · combat %d" % [prefix, entry_index + 1]
			if not (entry is Dictionary):
				errors.append("%s : objet attendu." % entry_prefix)
				continue
			var encounter_id := _text(entry.get("encounter", ""))
			if encounter_id == "":
				errors.append("%s : combat sauvage obligatoire." % entry_prefix)
			elif not pack.has_content(D.TYPE_ENCOUNTER, encounter_id):
				errors.append("%s : combat introuvable : %s." % [entry_prefix, encounter_id])
			elif _text(pack.get_content_def(D.TYPE_ENCOUNTER, encounter_id).get("kind", "")) != "wild":
				errors.append("%s : le combat %s n'est pas de type sauvage." % [entry_prefix, encounter_id])
			elif seen_encounters.has(encounter_id):
				errors.append("%s : combat en double : %s." % [entry_prefix, encounter_id])
			seen_encounters[encounter_id] = true
			if not _float_in(entry.get("weight", 1.0), 0.0001, 1000.0):
				errors.append("%s : le poids doit être > 0 et <= 1000." % entry_prefix)
			var entry_min_ok := _int_in(entry.get("min_badges", 0), 0, D.MAX_BADGES)
			var entry_max_ok := _int_in(entry.get("max_badges", D.MAX_BADGES), 0, D.MAX_BADGES)
			if not entry_min_ok or not entry_max_ok:
				errors.append("%s : la plage de badges doit être entre 0 et %d." % [entry_prefix, D.MAX_BADGES])
			elif int(entry.get("min_badges", 0)) > int(entry.get("max_badges", D.MAX_BADGES)):
				errors.append("%s : min_badges ne peut pas dépasser max_badges." % entry_prefix)
			if not D.is_choice(D.TIME_CHOICES, entry.get("time", "")):
				errors.append("%s : moment invalide : %s." % [entry_prefix, str(entry.get("time", ""))])
			if not D.is_choice(D.ENCOUNTER_WEATHER_CHOICES, entry.get("weather", "")):
				errors.append("%s : météo invalide : %s." % [entry_prefix, str(entry.get("weather", ""))])
		_validate_sub_biome_prefabs(sub.get("prefabs", []), pack, prefix, errors)
	return errors


# ---------------------------------------------------------------------------
# Region
# ---------------------------------------------------------------------------

static func _validate_ref_list(values, type_id: String, label: String, pack: VoxelContentPack, errors: Array, required: bool = false) -> Array:
	var ids: Array = []
	if not (values is Array):
		errors.append("%s doit être une liste." % label)
		return ids
	if required and values.is_empty():
		errors.append("%s : au moins un élément est requis." % label)
		return ids
	var seen: Dictionary = {}
	for value in values:
		var ref := _text(value)
		if ref == "":
			errors.append("%s : référence vide." % label)
			continue
		if seen.has(ref):
			errors.append("%s : référence en double : %s." % [label, ref])
			continue
		seen[ref] = true
		if not pack.has_content(type_id, ref):
			errors.append("%s : référence introuvable : %s." % [label, ref])
		else:
			ids.append(ref)
	return ids


static func validate_region(data: Dictionary, pack: VoxelContentPack, id: String) -> Array:
	var errors: Array = []
	if not _valid_translation_key(data.get("name_key", "")):
		errors.append("La clé de nom est obligatoire et doit être une clé de traduction valide.")
	_validate_optional_key(data.get("description_key", ""), "La clé de description", errors)
	if not _int_in(data.get("seed", 0), -2147483647, 2147483647):
		errors.append("La graine doit être un entier.")
	if not _int_in(data.get("order_index", 0), 0, 999):
		errors.append("L'ordre doit être un entier entre 0 et 999.")
	var towns := _validate_ref_list(data.get("towns", []), D.TYPE_TOWN, "Villes", pack, errors, true)
	_validate_ref_list(data.get("biomes", []), D.TYPE_BIOME, "Biomes", pack, errors)
	_validate_ref_list(data.get("arenas", []), D.TYPE_ARENA, "Arènes", pack, errors)
	var start_town := _text(data.get("start_town", ""))
	if start_town == "":
		errors.append("La ville de départ est obligatoire.")
	elif not pack.has_content(D.TYPE_TOWN, start_town):
		errors.append("Ville de départ introuvable : %s." % start_town)
	elif not towns.is_empty() and not towns.has(start_town):
		errors.append("La ville de départ doit être incluse dans la liste des villes.")
	var neighbors = data.get("neighbors", [])
	if not (neighbors is Array):
		errors.append("Le champ neighbors doit être une liste.")
	else:
		for neighbor in neighbors:
			var ref := _text(neighbor)
			if ref == id:
				errors.append("Une région ne peut pas être voisine d'elle-même.")
			elif ref != "" and not pack.has_content(D.TYPE_REGION, ref):
				errors.append("Région voisine introuvable : %s." % ref)
	return errors
