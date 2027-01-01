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

static func validate_ability(data: Dictionary, _pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
	if not D.is_choice(D.ELEMENT_CHOICES, data.get("element", "")):
		errors.append("Élément invalide : %s." % str(data.get("element", "")))
	if not D.is_choice(D.ABILITY_KIND_CHOICES, data.get("kind", "")):
		errors.append("Type de capacité invalide : %s." % str(data.get("kind", "")))
	if not D.is_choice(D.TARGET_TYPE_CHOICES, data.get("target_type", "")):
		errors.append("Type de ciblage invalide : %s." % str(data.get("target_type", "")))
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
	if not _int_in(data.get("power", 0), 0, 999):
		errors.append("La puissance doit être un entier entre 0 et 999.")
	if not D.is_choice(D.SCALING_STAT_CHOICES, data.get("scaling_stat", "")):
		errors.append("Statistique d'échelle invalide : %s." % str(data.get("scaling_stat", "")))
	if not _float_in(data.get("gauge_seconds", 0.0), -30.0, 30.0):
		errors.append("La variation de jauge (secondes) doit être entre -30 et 30.")
	if not _float_in(data.get("gauge_percent", 0.0), -100.0, 100.0):
		errors.append("La variation de jauge (%) doit être entre -100 et 100.")
	var status_id := _text(data.get("status_id", ""))
	if status_id != "" and not _int_in(data.get("status_duration", 1), 1, 20):
		errors.append("La durée du statut doit être un entier entre 1 et 20.")
	if not _int_in(data.get("cooldown", 0), 0, 20):
		errors.append("Le cooldown doit être un entier entre 0 et 20.")
	if not _int_in(data.get("push_distance", 0), 0, 6):
		errors.append("La distance de poussée doit être un entier entre 0 et 6.")
	return errors


# ---------------------------------------------------------------------------
# AI profile
# ---------------------------------------------------------------------------

static func validate_ai_profile(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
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
			errors.append("32 règles de capacité au maximum.")
		for index in rules.size():
			var rule = rules[index]
			if not (rule is Dictionary):
				errors.append("Règle de capacité %d invalide." % (index + 1))
				continue
			var ability_id := _text(rule.get("ability", ""))
			if ability_id == "":
				errors.append("Règle %d : capacité obligatoire." % (index + 1))
			elif not pack.has_content(D.TYPE_ABILITY, ability_id):
				errors.append("Règle %d : capacité introuvable : %s." % [index + 1, ability_id])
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
			"survived_turns":
				var turns := _int_text(value)
				if turns < 1 or turns > 20:
					errors.append("Condition de capture %d : nombre de tours attendu entre 1 et 20." % (index + 1))
			"adjacent_enemies_max", "adjacent_allies_min":
				var count := _int_text(value)
				if count < 0 or count > 8:
					errors.append("Condition de capture %d : nombre attendu entre 0 et 8." % (index + 1))
			"damaged_by_element":
				if not D.is_choice(D.ELEMENT_CHOICES, value):
					errors.append("Condition de capture %d : élément invalide « %s »." % [index + 1, value])
			"used_ability":
				if value == "" or not pack.has_content(D.TYPE_ABILITY, value):
					errors.append("Condition de capture %d : capacité introuvable : %s." % [index + 1, value])


static func _validate_feat_conditions(conditions, errors: Array, prefix: String, required: bool) -> void:
	if not (conditions is Array):
		errors.append("%s : feat_conditions doit être une liste." % prefix)
		return
	if required and conditions.is_empty():
		errors.append("%s : au moins une condition de feat est requise (hors nœud racine)." % prefix)
		return
	for index in conditions.size():
		var condition = conditions[index]
		if not (condition is Dictionary):
			errors.append("%s : condition de feat %d invalide." % [prefix, index + 1])
			continue
		if not D.is_choice(D.FEAT_EVENT_CHOICES, condition.get("event", "")):
			errors.append("%s : événement de feat %d invalide : %s." % [prefix, index + 1, str(condition.get("event", ""))])
		if not _int_in(condition.get("count", 1), 1, 99999):
			errors.append("%s : condition %d, compteur invalide (entier >= 1)." % [prefix, index + 1])
		if not D.is_choice(D.FEAT_SCOPE_CHOICES, condition.get("scope", "")):
			errors.append("%s : condition %d, portée invalide : %s." % [prefix, index + 1, str(condition.get("scope", ""))])
		if not D.is_choice(D.FEAT_TARGET_CHOICES, condition.get("target", "")):
			errors.append("%s : condition %d, cible invalide : %s." % [prefix, index + 1, str(condition.get("target", ""))])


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
		if _text(node.get("name", "")) == "":
			errors.append("%s : nom obligatoire." % prefix)
		var kind := _text(node.get("kind", ""))
		if not D.is_choice(D.FEAT_KIND_CHOICES, kind):
			errors.append("%s : type de nœud invalide : %s." % [prefix, kind])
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
		match kind:
			"ability":
				var ability_id := _text(node.get("ability", ""))
				if ability_id != "" and not pack.has_content(D.TYPE_ABILITY, ability_id):
					errors.append("%s : capacité introuvable : %s." % [prefix, ability_id])
				elif ability_id == "" and circle > 0:
					errors.append("%s : capacité obligatoire pour un nœud de capacité hors racine." % prefix)
			"passive":
				if _text(node.get("description", "")) == "":
					errors.append("%s : un passif doit décrire son effet." % prefix)
			"stat":
				if not D.is_choice(D.FEAT_STAT_CHOICES, node.get("stat", "")):
					errors.append("%s : statistique invalide : %s." % [prefix, str(node.get("stat", ""))])
				if not _is_number(node.get("modifier", 0.0)) or is_zero_approx(float(node.get("modifier", 0.0))):
					errors.append("%s : la modification de statistique doit être un nombre non nul." % prefix)
			"evolution":
				if circle < 1:
					errors.append("%s : une évolution doit être placée en cercle 1 ou plus." % prefix)
				var evolution_species := _text(node.get("evolution_species", ""))
				if evolution_species == "":
					errors.append("%s : espèce d'évolution obligatoire." % prefix)
				elif evolution_species == species_id:
					errors.append("%s : une espèce ne peut pas évoluer vers elle-même." % prefix)
				elif not pack.has_content(D.TYPE_SPECIES, evolution_species):
					errors.append("%s : espèce d'évolution introuvable : %s." % [prefix, evolution_species])
		parsed.append({"id": node_id, "prefix": prefix, "requires": requires_list})
	if not has_circle_zero:
		errors.append("Le Feat Board doit contenir au moins un nœud de cercle 0.")
	for entry in parsed:
		for req_id in entry["requires"]:
			if req_id == entry["id"]:
				errors.append("%s : un nœud ne peut pas se requérir lui-même." % entry["prefix"])
			elif not node_ids.has(req_id):
				errors.append("%s : prérequis introuvable : %s." % [entry["prefix"], req_id])


static func validate_species(data: Dictionary, pack: VoxelContentPack, id: String) -> Array:
	var errors: Array = []
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
	if _text(data.get("base_form", "")) == "":
		errors.append("Le nom de la forme de base est obligatoire.")
	if not D.is_choice(D.ELEMENT_CHOICES, data.get("element", "")):
		errors.append("Élément invalide : %s." % str(data.get("element", "")))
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
	if not _int_in(data.get("attack", 0), 0, 999):
		errors.append("L'attaque de base doit être un entier entre 0 et 999.")
	if not _int_in(data.get("defense", 0), 0, 999):
		errors.append("La défense de base doit être un entier entre 0 et 999.")
	if not _float_in(data.get("crit_chance", 0.0), 0.0, 1.0):
		errors.append("La chance de critique doit être entre 0 et 1.")
	var base_ability := _text(data.get("base_ability", ""))
	if base_ability == "":
		errors.append("La capacité de base est obligatoire.")
	elif not pack.has_content(D.TYPE_ABILITY, base_ability):
		errors.append("Capacité de base introuvable : %s." % base_ability)
	_validate_capture_conditions(data.get("capture_conditions", []), pack, errors)
	_validate_feat_nodes(data.get("feat_nodes", []), pack, id, errors)
	return errors


# ---------------------------------------------------------------------------
# Unique creature instance
# ---------------------------------------------------------------------------

static func validate_creature(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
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
					known_nodes[str(node.get("id", ""))] = true
		var seen: Dictionary = {}
		for index in feat_nodes.size():
			var node_id := _text(feat_nodes[index])
			if node_id == "":
				errors.append("Nœud de feat %d vide." % (index + 1))
			elif seen.has(node_id):
				errors.append("Nœud de feat en double : %s." % node_id)
			elif species_id != "" and pack.has_content(D.TYPE_SPECIES, species_id) and not known_nodes.has(node_id):
				errors.append("Nœud de feat introuvable dans l'espèce %s : %s." % [species_id, node_id])
			seen[node_id] = true
	for field in ["mod_hp", "mod_attack", "mod_defense"]:
		if not _int_in(data.get(field, 0), -999, 999):
			errors.append("%s doit être un entier entre -999 et 999." % field)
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
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
	var kind := _text(data.get("kind", ""))
	if not D.is_choice(D.ENCOUNTER_KIND_CHOICES, kind):
		errors.append("Type de combat invalide : %s." % kind)
	if kind != "wild" and _text(data.get("trainer_name", "")) == "":
		errors.append("Le nom du dresseur / champion est obligatoire pour ce type de combat.")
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
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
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
	if _text(data.get("badge_name", "")) == "":
		errors.append("Le nom du badge est obligatoire.")
	if not _is_color(data.get("theme_color", [1, 1, 1, 1])):
		errors.append("La couleur de thème doit être une couleur RGBA.")
	if not _int_in(data.get("order_index", 0), 0, 999):
		errors.append("L'ordre doit être un entier entre 0 et 999.")
	return errors


static func validate_town(data: Dictionary, pack: VoxelContentPack, id: String) -> Array:
	var errors: Array = []
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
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

static func validate_biome(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
	var errors: Array = []
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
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
		if _text(sub.get("name", "")) == "":
			errors.append("%s : nom obligatoire." % prefix)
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
	if _text(data.get("name", "")) == "":
		errors.append("Le nom est obligatoire.")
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
