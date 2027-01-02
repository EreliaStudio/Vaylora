class_name VayloraPages
extends RefCounted
## Creator page descriptors for every Vaylora content type. Registered on VoxelStudio via
## VayloraCreator.install(); each page uses VayloraFormPage. Non-species pages are a single
## full-width form; species adds the Feat Board graph workspace from VayloraPreviews.

const D = preload("res://game/content/vaylora_defs.gd")


static func all_page_specs() -> Array:
	return [
		ability_page_spec(),
		passive_page_spec(),
		status_page_spec(),
		species_page_spec(),
		creature_page_spec(),
		ai_page_spec(),
		encounter_page_spec(),
		arena_page_spec(),
		town_page_spec(),
		biome_page_spec(),
		region_page_spec(),
	]


static func _common(content_type: String, default_name: String, id_prefix: String, title: String) -> Dictionary:
	return {
		"content_type": content_type,
		"default_name": default_name,
		"id_prefix": id_prefix,
		"open_tooltip": "Ouvrir : %s" % title.to_lower(),
		"new_tooltip": "Nouveau : %s" % title.to_lower(),
		"duplicate_tooltip": "Dupliquer",
		"delete_tooltip": "Supprimer",
		"preview": VayloraPreviews.species_preview if content_type == D.TYPE_SPECIES else Callable(),
	}


static func _wrap(page_id: String, title: String, tooltip: String, order: int, config: Dictionary, right_width: int = 380, group_id: String = "game", group_title: String = "", group_order: int = 100) -> Dictionary:
	config["right_width"] = right_width
	return {
		"id": page_id,
		"title": title,
		"tooltip": tooltip,
		"script": VayloraFormPage,
		"order": order,
		"group": group_id,
		"group_title": group_title,
		"group_order": group_order,
		"config": config,
	}


static func ability_page_spec() -> Dictionary:
	var config := _common(D.TYPE_ABILITY, "Nouvelle attaque", "ability", "Attaques")
	config["hint"] = "Créez une attaque : précision, type de portée (cible, ligne, diagonale, cercle, cône, croix), LoS, zone d'effet, coût AP, cooldown et liste d'effets configurables. La description est générée automatiquement à partir des effets."
	config["new_defaults"] = {
		"effects": [
			{"timing": "on_hit", "type": "damage", "power": 20, "damage_type": "physical", "ratios": [{"stat": "force", "ratio": 100.0}], "crit_allowed": true, "hits": 1},
		],
	}
	config["fields"] = [
		{"key": "target_type", "label": "Ciblage", "type": "option", "choices": D.TARGET_TYPE_CHOICES, "default": "enemy"},
		{"key": "precision", "label": "Précision", "type": "int", "min": 0, "max": 999, "default": 10},
		{"key": "max_precision", "label": "Précision maximale (ne rate jamais)", "type": "bool", "default": false, "hint": "Ignore l'Esquive de la cible : l'attaque touche toujours, sauf si la cible possède un statut d'Esquive garantie (fantomatique)."},
		{"key": "range_shape", "label": "Type de portée", "type": "option", "choices": D.RANGE_SHAPE_CHOICES, "default": "single", "section": "Portée et zone"},
		{"key": "range_min", "label": "Portée", "type": "int", "min": 0, "max": 12, "default": 0, "inline_pair": "range_max"},
		{"key": "range_max", "label": "Portée max", "type": "int", "min": 0, "max": 12, "default": 3, "inline_pair_of": "range_min"},
		{"key": "line_of_sight", "label": "Ligne de vue (LoS) requise", "type": "bool", "default": false, "inline_with": "range_shape"},
		{"key": "area_shape", "label": "Zone d'effet", "type": "option", "choices": D.AREA_SHAPE_CHOICES, "default": "none", "inline_extra": "area_radius"},
		{"key": "area_radius", "label": "Taille", "type": "int", "min": 0, "max": 6, "default": 0, "inline_extra_of": "area_shape", "hidden_when": {"field": "area_shape", "value": "none"}},
		{"key": "ap_cost", "label": "Coût en AP", "type": "int", "min": 0, "max": 10, "default": 1},
		{"key": "cooldown", "label": "Cooldown", "type": "int", "min": 0, "max": 20, "default": 0, "suffix": " tours"},
		{
			"key": "effects",
			"label": "Effets de l'attaque",
			"type": "effects",
			"default": [],
			"default_timing": "on_hit",
			"section": "Effets",
			"hint": "Ajoutez un ou plusieurs effets, choisissez leur type puis réglez leurs valeurs (base, ratios, type de dégâts, critique, coups, statut). Ils sont appliqués dans l'ordre.",
		},
		{
			"key": "description",
			"label": "Description automatique (générée depuis les effets)",
			"type": "auto_description",
			"default": "",
			"default_timing": "on_hit",
			"section": "Description",
			"hint": "Construite automatiquement en parcourant la liste des effets ci-dessus ; aucune saisie manuelle.",
		},
	]
	return _wrap(D.PAGE_ABILITY, "Attaques", "Attaques : portée/ligne/diagonale/cercle, LoS, zone, coût AP, cooldown et effets configurables", 10, config, 440, "combat", "Combat", 10)


static func passive_page_spec() -> Dictionary:
	var config := _common(D.TYPE_PASSIVE, "Nouveau passif", "passive", "Passifs")
	config["hint"] = "Créez un passif permanent : toujours actif dans tous les combats et non dissipable. C'est une liste de couples « moment d'application (timing) + effet » (début de tour, dépense d'AP/MP, lancement/réception d'attaque, dégâts, soin, statut...), chacun avec sa cible ; les effets déclenchés gardent leur propre durée. La description est générée automatiquement. Les passifs sont référencés comme récompenses des nœuds de Feat Board."
	config["header_tag"] = "Permanent"
	config["new_defaults"] = {
		"effects": [
			{"timing": "on_turn_start", "target": "self", "type": "buff", "stat": "force", "modifier": 1.0, "duration": 2},
		],
	}
	config["fields"] = [
		{
			"key": "effects",
			"label": "Couples moment d'application + effet",
			"type": "effects",
			"default": [],
			"default_timing": "on_turn_start",
			"effect_target": true,
			"section": "Effets",
			"hint": "Chaque entrée associe un moment d'application (début de tour, dépense d'AP/MP, lancement ou réception d'attaque, dégâts...) à un effet et ses valeurs.",
		},
		{
			"key": "description",
			"label": "Description automatique (générée depuis les effets)",
			"type": "auto_description",
			"default": "",
			"default_timing": "on_turn_start",
			"section": "Description",
			"hint": "Construite automatiquement en parcourant la liste des effets ci-dessus ; aucune saisie manuelle.",
		},
	]
	return _wrap(D.PAGE_PASSIVE, "Passifs", "Passifs permanents : couples moment d'application + cible + effet, réordonnables et duplicables", 15, config, 440, "combat", "Combat", 10)


static func status_page_spec() -> Dictionary:
	var config := _common(D.TYPE_STATUS, "Nouveau statut", "status", "Statuts")
	config["hide_name"] = true
	config["hint"] = "Créez un statut temporaire (dissipable, limité à une durée en tours ou en secondes) : noms et descriptions FR/EN, unité et durée par défaut, empilement, phase de tick, effets déclaratifs et restrictions."
	config["new_defaults"] = {
		"names": {"fr": "Nouveau statut", "en": "New status"},
		"descriptions": {"fr": "", "en": ""},
		"duration_unit": "turns",
		"default_duration": 2,
		"stacking": "refresh",
		"max_stacks": 1,
		"tick_phase": "turn_end",
		"cleansable": true,
		"color": [0.65, 0.72, 0.82, 1.0],
		"icon": "",
		"effects": [],
		"restrictions": {"prevents_move": false, "prevents_action": false, "guaranteed_evasion": false},
	}
	config["fields"] = [
		{"key": "names", "label": "Noms (FR / EN)", "type": "localized", "default": {"fr": "", "en": ""}, "section": "Général"},
		{"key": "descriptions", "label": "Descriptions (FR / EN)", "type": "localized", "multiline": true, "default": {"fr": "", "en": ""}},
		{"key": "duration_unit", "label": "Unité de durée", "type": "option", "choices": D.STATUS_DURATION_UNIT_CHOICES, "default": "turns", "section": "Comportement"},
		{"key": "default_duration", "label": "Durée par défaut", "type": "float", "min": 1.0, "max": 20.0, "step": 1.0, "decimals": 0, "default": 2, "suffix": " tours"},
		{"key": "stacking", "label": "Empilement", "type": "option", "choices": D.STATUS_STACKING_CHOICES, "default": "refresh"},
		{"key": "max_stacks", "label": "Empilements max", "type": "int", "min": 1, "max": 10, "default": 1},
		{"key": "tick_phase", "label": "Phase de tick", "type": "option", "choices": D.STATUS_TICK_PHASE_CHOICES, "default": "turn_end"},
		{"key": "cleansable", "label": "Dissipable", "type": "bool", "default": true},
		{"key": "color", "label": "Couleur", "type": "color", "alpha": true, "default": [0.65, 0.72, 0.82, 1.0], "section": "Apparence"},
		{"key": "icon", "label": "Icône", "type": "string", "default": "", "placeholder": "identifiant d'icône (optionnel)"},
		{
			"key": "effects",
			"label": "Effets du statut",
			"type": "effects",
			"default": [],
			"default_timing": "on_apply",
			"timing_choices": D.STATUS_EFFECT_TIMING_CHOICES,
			"section": "Effets",
			"hint": "Effets mécaniques déclaratifs appliqués par le statut (dégâts par tour, soin, jauge, bouclier, bonus/malus...), avec leur moment d'application. La cible est le porteur du statut.",
		},
		{
			"key": "restrictions",
			"label": "Restrictions",
			"type": "flags",
			"choices": D.STATUS_RESTRICTION_CHOICES,
			"default": {"prevents_move": false, "prevents_action": false},
			"section": "Restrictions",
		},
	]
	return _wrap(D.PAGE_STATUS, "Statuts", "Statuts temporaires : noms/descriptions FR/EN, durée en tours ou secondes, empilement, tick, effets déclaratifs et restrictions", 18, config, 440, "combat", "Combat", 10)


static func species_page_spec() -> Dictionary:
	var config := _common(D.TYPE_SPECIES, "Nouvelle espèce", "species", "Espèces")
	config["hint"] = "Une espèce porte ses statistiques de base, son attaque de base, ses conditions de capture tactiques et tout son Feat Board (graphe de nœuds : Passif, Capacité, Statistique, Nouvelle forme avec conditions de déblocage et liste de récompenses, tier de forme verrouillant les formes de tier <=)."
	config["new_defaults"] = {
		"base_form": "Nouvelle espèce",
		"feat_nodes": [
			{
				"id": "root",
				"name": "Forme de base",
				"circle": 0,
				"kind": "ability",
				"tier": 1,
				"description": "",
				"requires": [],
				"feat_conditions": [],
				"rewards": [],
			},
		],
	}
	config["fields"] = [
		{"key": "base_form", "label": "Forme de base", "type": "string", "default": "Forme de base", "section": "Identité"},
		{"key": "role", "label": "Rôle", "type": "option", "choices": D.ROLE_CHOICES, "default": "striker"},
		{"key": "rarity", "label": "Rareté (1–5)", "type": "int", "min": 1, "max": 5, "default": 1},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{"key": "visual_entity", "label": "Entité visuelle", "type": "content_ref", "content": "entity", "default": "", "section": "Visuel", "hint": "Entité du catalogue visuel (page Entités) utilisée pour représenter l'espèce."},
		{"key": "tint", "label": "Teinte", "type": "color", "alpha": true, "default": [1.0, 1.0, 1.0, 1.0]},
		{"key": "hp", "label": "PV de base", "type": "int", "min": 1, "max": 9999, "default": 70, "section": "Statistiques"},
		{"key": "ap", "label": "AP de base", "type": "int", "min": 1, "max": 10, "default": 3},
		{"key": "mp", "label": "MP de base", "type": "int", "min": 0, "max": 20, "default": 4},
		{"key": "readiness_seconds", "label": "Readiness (durée de remplissage)", "type": "float", "min": 0.5, "max": 999.0, "step": 0.1, "default": 4.0, "suffix": " s"},
		{"key": "force", "label": "Force", "type": "int", "min": 0, "max": 999, "default": 20},
		{"key": "puissance", "label": "Puissance", "type": "int", "min": 0, "max": 999, "default": 20},
		{"key": "defense", "label": "Défense", "type": "int", "min": 0, "max": 999, "default": 14},
		{"key": "resistance", "label": "Résistance", "type": "int", "min": 0, "max": 999, "default": 14},
		{"key": "esquive", "label": "Esquive", "type": "int", "min": 0, "max": 999, "default": 10},
		{"key": "precision", "label": "Précision", "type": "int", "min": 0, "max": 999, "default": 10},
		{"key": "crit_chance", "label": "Chance de critique (%)", "type": "float", "min": 0.0, "max": 100.0, "step": 0.5, "default": 5.0, "suffix": " %"},
		{"key": "base_ability", "label": "Attaque de base", "type": "content_ref", "content": D.TYPE_ABILITY, "default": "", "section": "Combat et capture"},
		{
			"key": "capture_conditions",
			"label": "Conditions de capture",
			"type": "list",
			"item_title": "Condition",
			"add_label": "Ajouter une condition de capture",
			"empty_text": "Aucune condition de capture (au moins une requise).",
			"default": [{"type": "hp_below", "value": "25", "description": ""}],
			"hint": "Toutes les conditions listées doivent être remplies simultanément (ET).",
			"item_fields": [
				{"key": "type", "label": "Type", "type": "option", "choices": D.CAPTURE_TYPE_CHOICES, "default": "hp_below"},
				{"key": "value", "label": "Valeur", "type": "string", "default": "", "placeholder": "25, burn, physical, ability_id…"},
				{"key": "description", "label": "Description / indice bestiaire", "type": "string", "default": ""},
			],
		},
		{
			"key": "feat_nodes",
			"label": "Feat Board (graphe de déblocage)",
			"type": "feat_board",
			"item_title": "Nœud",
			"item_title_field": "name",
			"add_label": "Ajouter un nœud de feat",
			"empty_text": "Aucun nœud de Feat Board (un nœud racine cercle 0 est requis).",
			"section": "Feat Board",
			"default": [],
			"hint": "Feat Board intégré à l'espèce : graphe acyclique de nœuds reliés par des prérequis. Chaque nœud a un nom, un type d'affichage (Passif, Capacité, Statistique, Nouvelle forme), des conditions de déblocage et une liste de récompenses (plusieurs possibles). Les nœuds de nouvelle forme utilisent un tier : débloquer une forme verrouille toutes les autres formes de tier <=.",
			"item_fields": [
				{"key": "id", "label": "Identifiant du nœud", "type": "string", "default": "", "placeholder": "root, ember_heart…"},
				{"key": "name", "label": "Nom", "type": "string", "default": "Nouveau nœud"},
				{"key": "kind", "label": "Type (affichage graphe)", "type": "option", "choices": D.FEAT_KIND_CHOICES, "default": "stat"},
				{"key": "tier", "label": "Tier de forme (verrouille les formes de tier <=)", "type": "int", "min": 1, "max": 8, "default": 1},
				{"key": "circle", "label": "Cercle", "type": "int", "min": 0, "max": 8, "default": 0},
				{"key": "description", "label": "Description / notes", "type": "text", "default": ""},
				{
					"key": "requires",
					"label": "Prérequis (liens du graphe)",
					"type": "string_list",
					"item_placeholder": "id du nœud parent",
					"default": [],
				},
				{
					"key": "feat_conditions",
					"label": "Conditions de déblocage",
					"type": "list",
					"item_title": "Condition de déblocage",
					"add_label": "Ajouter une condition de déblocage",
					"empty_text": "Aucune condition de déblocage (au moins une requise hors nœud racine).",
					"default": [],
					"item_fields": [
						{"key": "event", "label": "Événement", "type": "option", "choices": D.FEAT_EVENT_CHOICES, "default": "damage_dealt"},
						{"key": "count", "label": "Compteur", "type": "int", "min": 1, "max": 99999, "default": 1},
						{"key": "scope", "label": "Portée", "type": "option", "choices": D.FEAT_SCOPE_CHOICES, "default": "battle"},
						{"key": "target", "label": "Cible", "type": "option", "choices": D.FEAT_TARGET_CHOICES, "default": "any"},
						{"key": "optional", "label": "Condition optionnelle", "type": "bool", "default": false},
					],
				},
				{
					"key": "rewards",
					"label": "Récompenses débloquées",
					"type": "feat_rewards",
					"default": [],
					"hint": "Récompenses ajoutées à la créature à l'obtention du nœud : passif (défini dans la page Passifs), capacité (attaque), statistique (stat + modificateur, une par stat) ou nouvelle forme (espèce).",
				},
			],
		},
	]
	return _wrap(D.PAGE_SPECIES, "Espèces", "Espèces : statistiques, capture tactique et Feat Boards", 20, config, 410, "creatures", "Créatures", 20)


static func creature_page_spec() -> Dictionary:
	var config := _common(D.TYPE_CREATURE, "Nouvelle créature", "creature", "Créatures")
	config["hint"] = "Une créature unique configure un individu : espèce, profil d'IA, nœuds du Feat Board déjà débloqués et ajustements de statistiques. Les équipes des combats référencent ces créatures uniques."
	config["fields"] = [
		{"key": "species", "label": "Espèce", "type": "content_ref", "content": D.TYPE_SPECIES, "default": "", "section": "Identité"},
		{"key": "ai_profile", "label": "Profil d'IA", "type": "content_ref", "content": D.TYPE_AI, "default": ""},
		{"key": "role", "label": "Rôle dans les combats", "type": "option", "choices": D.CREATURE_ROLE_CHOICES, "default": "wild"},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{
			"key": "feat_nodes",
			"label": "Nœuds de Feat Board débloqués",
			"type": "string_list",
			"item_placeholder": "id du nœud (ex. ember_heart)",
			"add_label": "Ajouter un nœud débloqué",
			"empty_text": "Aucun nœud supplémentaire (forme de base uniquement).",
			"default": [],
			"section": "Progression",
			"hint": "Chaque id doit exister dans le Feat Board de l'espèce sélectionnée. Le nœud racine cercle 0 est toujours actif.",
		},
		{"key": "mod_hp", "label": "Modificateur PV", "type": "int", "min": -999, "max": 999, "default": 0, "section": "Ajustements"},
		{"key": "mod_force", "label": "Modificateur Force", "type": "int", "min": -999, "max": 999, "default": 0},
		{"key": "mod_puissance", "label": "Modificateur Puissance", "type": "int", "min": -999, "max": 999, "default": 0},
		{"key": "mod_defense", "label": "Modificateur Défense", "type": "int", "min": -999, "max": 999, "default": 0},
		{"key": "mod_resistance", "label": "Modificateur Résistance", "type": "int", "min": -999, "max": 999, "default": 0},
		{"key": "mod_esquive", "label": "Modificateur Esquive", "type": "int", "min": -999, "max": 999, "default": 0},
		{"key": "mod_precision", "label": "Modificateur Précision", "type": "int", "min": -999, "max": 999, "default": 0},
		{"key": "mod_crit_chance", "label": "Modificateur Chance de critique", "type": "float", "min": -100.0, "max": 100.0, "step": 0.5, "default": 0.0, "suffix": " %"},
		{"key": "mod_ap", "label": "Modificateur AP", "type": "int", "min": -5, "max": 5, "default": 0},
		{"key": "mod_mp", "label": "Modificateur MP", "type": "int", "min": -10, "max": 10, "default": 0},
		{"key": "mod_readiness_seconds", "label": "Modificateur Readiness", "type": "float", "min": -10.0, "max": 10.0, "step": 0.1, "default": 0.0, "suffix": " s"},
		{"key": "scale", "label": "Échelle visuelle", "type": "float", "min": 0.25, "max": 4.0, "step": 0.05, "default": 1.0},
		{"key": "tint", "label": "Teinte", "type": "color", "alpha": true, "default": [1.0, 1.0, 1.0, 1.0]},
	]
	return _wrap(D.PAGE_CREATURE, "Créatures", "Créatures uniques : espèce + IA + Feat Board débloqué + ajustements", 30, config, 380, "creatures", "Créatures", 20)


static func ai_page_spec() -> Dictionary:
	var config := _common(D.TYPE_AI, "Nouvelle IA", "ai", "IA")
	config["hint"] = "Un profil d'IA décrit une politique tactique réutilisable par plusieurs créatures uniques : ciblage, déplacement, réserves d'AP/MP, readiness, capture et règles d'attaque."
	config["fields"] = [
		{"key": "archetype", "label": "Archétype", "type": "option", "choices": D.AI_ARCHETYPE_CHOICES, "default": "aggressive", "section": "Identité"},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{"key": "target_policy", "label": "Politique de ciblage", "type": "option", "choices": D.AI_TARGET_CHOICES, "default": "nearest", "section": "Ciblage et déplacement"},
		{"key": "movement_policy", "label": "Politique de déplacement", "type": "option", "choices": D.AI_MOVEMENT_CHOICES, "default": "approach"},
		{"key": "preferred_range_min", "label": "Portée préférée min", "type": "int", "min": 0, "max": 12, "default": 1},
		{"key": "preferred_range_max", "label": "Portée préférée max", "type": "int", "min": 0, "max": 12, "default": 2},
		{"key": "ap_reserve", "label": "Réserve d'AP", "type": "int", "min": 0, "max": 10, "default": 0},
		{"key": "mp_reserve", "label": "Réserve de MP", "type": "int", "min": 0, "max": 12, "default": 0},
		{"key": "flee_hp_percent", "label": "Seuil de fuite (PV %)", "type": "int", "min": 0, "max": 100, "default": 25, "suffix": " %"},
		{"key": "fallback_action", "label": "Action de repli", "type": "option", "choices": D.AI_FALLBACK_CHOICES, "default": "basic_attack"},
		{"key": "aggression", "label": "Agressivité (0–1)", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.5, "section": "Priorités"},
		{"key": "caution", "label": "Prudence (0–1)", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.5},
		{"key": "focus_fire", "label": "Concentration du feu (focus fire)", "type": "bool", "default": false},
		{"key": "use_terrain", "label": "Utilise le terrain", "type": "bool", "default": true},
		{"key": "avoid_end_turn_adjacent", "label": "Évite de finir son tour au contact", "type": "bool", "default": false},
		{"key": "readiness_behavior", "label": "Comportement readiness", "type": "option", "choices": D.AI_READINESS_CHOICES, "default": "ignore"},
		{"key": "capture_behavior", "label": "Comportement face aux cibles de capture", "type": "option", "choices": D.AI_CAPTURE_CHOICES, "default": "ignore"},
		{
			"key": "ability_rules",
			"label": "Règles d'attaque",
			"type": "list",
			"item_title": "Règle",
			"add_label": "Ajouter une règle d'attaque",
			"empty_text": "Aucune règle d'attaque : l'action de repli est utilisée.",
			"section": "Règles d'attaque",
			"max_items": 32,
			"default": [],
			"hint": "Les règles sont évaluées par priorité décroissante. Le seuil sert aux conditions chiffrées (% de PV, nombre d'ennemis).",
			"item_fields": [
				{"key": "ability", "label": "Attaque", "type": "content_ref", "content": D.TYPE_ABILITY, "default": ""},
				{"key": "priority", "label": "Priorité (0–100)", "type": "int", "min": 0, "max": 100, "default": 50},
				{"key": "condition", "label": "Condition", "type": "option", "choices": D.AI_RULE_CONDITION_CHOICES, "default": "always"},
				{"key": "threshold", "label": "Seuil", "type": "int", "min": 0, "max": 100, "default": 0},
			],
		},
	]
	return _wrap(D.PAGE_AI, "IA", "Profils d'IA tactique réutilisables par les créatures uniques", 40, config, 410, "creatures", "Créatures", 20)


static func encounter_page_spec() -> Dictionary:
	var config := _common(D.TYPE_ENCOUNTER, "Nouveau combat", "encounter", "Combats")
	config["hint"] = "Un combat sert aux rencontres sauvages, aux dresseurs, aux champions d'arène et à la Ligue. Composez chacune des 9 équipes (maximum 6 créatures uniques par équipe)."
	config["new_defaults"] = {"teams": D.empty_teams()}
	config["fields"] = [
		{"key": "kind", "label": "Type de combat", "type": "option", "choices": D.ENCOUNTER_KIND_CHOICES, "default": "wild", "section": "Identité"},
		{"key": "trainer_name", "label": "Nom du dresseur / champion", "type": "string", "default": "", "hint": "Requis pour un dresseur, un champion ou la Ligue."},
		{"key": "trainer_title", "label": "Titre", "type": "string", "default": ""},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{"key": "intro_text", "label": "Texte d'introduction", "type": "text", "default": ""},
		{"key": "arena", "label": "Arène (champion)", "type": "content_ref", "content": D.TYPE_ARENA, "default": "", "section": "Liens"},
		{"key": "town", "label": "Ville", "type": "content_ref", "content": D.TYPE_TOWN, "default": ""},
		{"key": "badge_id", "label": "Identifiant du badge (champion)", "type": "string", "default": ""},
		{"key": "can_flee", "label": "Fuite autorisée", "type": "bool", "default": true, "hint": "Sauvage : oui (obligatoire). Champion / Ligue : non (obligatoire)."},
		{
			"key": "teams",
			"label": "Composition des 9 équipes",
			"type": "team_picker",
			"content": D.TYPE_CREATURE,
			"count": D.TEAM_COUNT,
			"max_members": D.MAX_TEAM_MEMBERS,
			"default": D.empty_teams(),
			"section": "Les 9 équipes",
			"hint": "Équipe 1 = 0 badge, équipe 2 = 1 badge, … équipe 8 = 7 badges, équipe 9 = 8 badges et plus. Un champion / la Ligue exige les 9 équipes ; un sauvage ou un dresseur peut laisser les paliers suivants vides (repli vers le palier inférieur).",
		},
	]
	return _wrap(D.PAGE_ENCOUNTER, "Combats", "Combats sauvages, dresseurs, champions et Ligue — 9 équipes de 6 créatures", 50, config, 470, "world", "Monde", 30)


static func arena_page_spec() -> Dictionary:
	var config := _common(D.TYPE_ARENA, "Nouvelle arène", "arena", "Arènes")
	config["hint"] = "Une arène relie un badge, un champion, une ville et un prefab intérieur créé dans un document Prefab du Studio (marqueur d'entrée inclus)."
	config["fields"] = [
		{"key": "town", "label": "Ville", "type": "content_ref", "content": D.TYPE_TOWN, "default": "", "section": "Localisation et champion"},
		{"key": "biome", "label": "Biome", "type": "content_ref", "content": D.TYPE_BIOME, "default": ""},
		{"key": "champion", "label": "Combat de champion", "type": "content_ref", "content": D.TYPE_ENCOUNTER, "default": ""},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{"key": "badge_id", "label": "Identifiant du badge", "type": "string", "default": "badge_1", "section": "Badge et thème"},
		{"key": "badge_name", "label": "Nom du badge", "type": "string", "default": "Nouveau badge"},
		{"key": "theme_color", "label": "Couleur de thème", "type": "color", "alpha": true, "default": [0.95, 0.4, 0.2, 1.0]},
		{"key": "music", "label": "Musique", "type": "string", "default": ""},
		{"key": "order_index", "label": "Ordre", "type": "int", "min": 0, "max": 999, "default": 1},
		{"key": "interior_prefab", "label": "Prefab intérieur du bâtiment", "type": "prefab_ref", "default": "", "allow_create": true, "new_prefab_prefix": "arena_interior_", "section": "Bâtiment (prefab)", "hint": "Obligatoire : l'intérieur de l'arène est un prefab du Studio (blocs + marqueurs). Utilisez + pour créer un document Prefab, ou actualisez la liste après sauvegarde."},
		{"key": "interior_marker", "label": "Marqueur d'entrée", "type": "string", "default": "entry"},
		{"key": "exterior_prefab", "label": "Prefab extérieur (optionnel)", "type": "prefab_ref", "default": "", "allow_create": true, "new_prefab_prefix": "arena_exterior_"},
	]
	return _wrap(D.PAGE_ARENA, "Arènes", "Arènes : badge, champion, ville et prefab intérieur du bâtiment", 60, config, 420, "world", "Monde", 30)


static func town_page_spec() -> Dictionary:
	var config := _common(D.TYPE_TOWN, "Nouvelle ville", "town", "Villes")
	config["hint"] = "Une ville fournit le soin complet, l'accès à la réserve, les connexions de routes, et peut porter une arène et un prefab de ville."
	config["fields"] = [
		{"key": "biome", "label": "Biome", "type": "content_ref", "content": D.TYPE_BIOME, "default": "", "section": "Localisation"},
		{"key": "arena", "label": "Arène", "type": "content_ref", "content": D.TYPE_ARENA, "default": ""},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{"key": "heal", "label": "Soin complet disponible", "type": "bool", "default": true, "section": "Services"},
		{"key": "reserve", "label": "Réserve de créatures accessible", "type": "bool", "default": true},
		{"key": "spawn_marker", "label": "Marqueur de spawn", "type": "string", "default": "spawn"},
		{"key": "theme_color", "label": "Couleur de thème", "type": "color", "alpha": true, "default": [0.95, 0.65, 0.25, 1.0]},
		{"key": "music", "label": "Musique", "type": "string", "default": ""},
		{"key": "order_index", "label": "Ordre", "type": "int", "min": 0, "max": 999, "default": 1},
		{"key": "prefab", "label": "Prefab de ville", "type": "prefab_ref", "default": "", "allow_create": true, "new_prefab_prefix": "town_", "section": "Prefab et routes"},
		{
			"key": "connections",
			"label": "Connexions de routes",
			"type": "content_ref_list",
			"content": D.TYPE_TOWN,
			"add_label": "Ajouter une connexion",
			"empty_text": "Aucune connexion de ville.",
			"max_items": 32,
			"default": [],
		},
	]
	return _wrap(D.PAGE_TOWN, "Villes", "Villes : services, biome, arène, prefab et connexions", 70, config, 410, "world", "Monde", 30)


static func biome_page_spec() -> Dictionary:
	var config := _common(D.TYPE_BIOME, "Nouveau biome", "biome", "Biomes")
	config["hint"] = "Un biome définit ses strates géologiques, ses couches de Perlin pour la hauteur (paliers de 5 voxels par défaut avec escaliers et pentes), ses blocs de route, puis ses sous-biomes avec leurs combats sauvages et leurs prefabs (dont les buissons à rencontres sauvages)."
	var default_perlin := {"seed_offset": 0, "frequency": 0.02, "octaves": 2, "persistence": 0.5, "lacunarity": 2.0, "weight": 1.0, "offset": 0.0}
	var default_sub_biome := {
		"id": "sub_biome_1",
		"name": "Sous-biome 1",
		"description": "",
		"weight": 1.0,
		"min_badges": 0,
		"max_badges": D.MAX_BADGES,
		"encounter_rate": 18.0,
		"surface_voxel": "",
		"wild_encounters": [],
		"prefabs": [],
	}
	config["new_defaults"] = {
		"height_step": 5,
		"base_height": 8,
		"height_levels": 4,
		"strata": [
			{"name": "Humus", "voxel": "grass", "thickness": 1},
			{"name": "Terre", "voxel": "dirt", "thickness": 4},
			{"name": "Roche", "voxel": "stone", "thickness": 0},
		],
		"perlin_layers": [default_perlin.duplicate(true)],
		"stairs_voxels": ["stairs_stone"],
		"slope_voxels": ["slope_stone"],
		"road_blocks": [{"voxel": "planks", "weight": 1.0}],
		"road_width": 3,
		"sub_biomes": [default_sub_biome.duplicate(true)],
	}
	config["fields"] = [
		{"key": "temperature", "label": "Température (-1 à 1)", "type": "float", "min": -1.0, "max": 1.0, "step": 0.05, "default": 0.4, "section": "Climat"},
		{"key": "humidity", "label": "Humidité (0 à 1)", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.5},
		{"key": "weather", "label": "Météo", "type": "option", "choices": D.BIOME_WEATHER_CHOICES, "default": "clear"},
		{"key": "surface_voxel", "label": "Voxel de surface", "type": "content_ref", "content": "voxel", "default": "grass"},
		{"key": "grass_tint", "label": "Teinte d'herbe", "type": "color", "alpha": true, "default": [0.42, 0.72, 0.35, 1.0]},
		{"key": "tree_density", "label": "Densité d'arbres (0–64)", "type": "int", "min": 0, "max": 64, "default": 12},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{
			"key": "strata",
			"label": "Strates géologiques",
			"type": "list",
			"item_title": "Strate",
			"item_title_field": "name",
			"add_label": "Ajouter une strate",
			"empty_text": "Aucune strate (au moins une requise, de haut en bas).",
			"section": "Strates géologiques",
			"default": [],
			"hint": "Strates ordonnées de haut en bas. L'épaisseur est en voxels ; 0 = strate infinie, autorisée uniquement en dernière position.",
			"item_fields": [
				{"key": "name", "label": "Nom de la strate", "type": "string", "default": "Nouvelle strate"},
				{"key": "voxel", "label": "Voxel", "type": "content_ref", "content": "voxel", "default": ""},
				{"key": "thickness", "label": "Épaisseur (0 = infinie)", "type": "int", "min": 0, "max": 256, "default": 1},
			],
		},
		{"key": "height_step", "label": "Hauteur d'un palier (5 voxels recommandé)", "type": "int", "min": 1, "max": 16, "default": 5, "suffix": " voxels", "section": "Relief (Perlin, escaliers, pentes)"},
		{"key": "base_height", "label": "Hauteur de base (niveau 0)", "type": "int", "min": 0, "max": 128, "default": 8},
		{"key": "height_levels", "label": "Nombre de paliers de hauteur", "type": "int", "min": 1, "max": 12, "default": 4},
		{
			"key": "perlin_layers",
			"label": "Couches de Perlin (hauteur)",
			"type": "list",
			"item_title": "Perlin",
			"add_label": "Ajouter une couche de Perlin",
			"empty_text": "Aucune couche de Perlin (au moins une requise).",
			"default": [],
			"hint": "Les couches sont combinées par moyenne pondérée puis quantifiées en paliers de height_step voxels (5 par défaut).",
			"item_fields": [
				{"key": "seed_offset", "label": "Décalage de graine", "type": "int", "min": -100000, "max": 100000, "default": 0},
				{"key": "frequency", "label": "Fréquence / scale", "type": "float", "min": 0.0001, "max": 1.0, "step": 0.001, "default": 0.02},
				{"key": "octaves", "label": "Octaves", "type": "int", "min": 1, "max": 8, "default": 2},
				{"key": "persistence", "label": "Persistance", "type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.5},
				{"key": "lacunarity", "label": "Lacunarité", "type": "float", "min": 1.0, "max": 4.0, "step": 0.05, "default": 2.0},
				{"key": "weight", "label": "Poids", "type": "float", "min": -10.0, "max": 10.0, "step": 0.05, "default": 1.0},
				{"key": "offset", "label": "Décalage", "type": "float", "min": -1.0, "max": 1.0, "step": 0.05, "default": 0.0},
			],
		},
		{"key": "stairs_voxels", "label": "Voxels d'escalier (montée/descente)", "type": "content_ref_list", "content": "voxel", "add_label": "Ajouter un escalier", "empty_text": "Aucun voxel d'escalier.", "default": []},
		{"key": "slope_voxels", "label": "Voxels de pente (rampes)", "type": "content_ref_list", "content": "voxel", "add_label": "Ajouter une pente", "empty_text": "Aucun voxel de pente.", "default": []},
		{"key": "road_width", "label": "Largeur des routes", "type": "int", "min": 1, "max": 9, "default": 3, "suffix": " tuiles", "section": "Routes"},
		{
			"key": "road_blocks",
			"label": "Blocs pour les routes",
			"type": "list",
			"item_title": "Bloc de route",
			"item_title_field": "voxel",
			"add_label": "Ajouter un bloc de route",
			"empty_text": "Aucun bloc de route (au moins un requis).",
			"default": [],
			"hint": "Blocs pondérés utilisés par le générateur pour tracer les routes du biome.",
			"item_fields": [
				{"key": "voxel", "label": "Voxel de route", "type": "content_ref", "content": "voxel", "default": ""},
				{"key": "weight", "label": "Poids", "type": "float", "min": 0.001, "max": 1000.0, "step": 0.05, "default": 1.0},
			],
		},
		{
			"key": "sub_biomes",
			"label": "Sous-biomes",
			"type": "list",
			"item_title": "Sous-biome",
			"item_title_field": "name",
			"add_label": "Ajouter un sous-biome",
			"empty_text": "Aucun sous-biome (au moins un requis).",
			"section": "Sous-biomes, combats sauvages et prefabs",
			"default": [default_sub_biome.duplicate(true)],
			"item_fields": [
				{"key": "id", "label": "Identifiant du sous-biome", "type": "string", "default": "sub_biome", "placeholder": "ex. meadow_commons"},
				{"key": "name", "label": "Nom", "type": "string", "default": "Nouveau sous-biome"},
				{"key": "description", "label": "Description", "type": "text", "default": ""},
				{"key": "weight", "label": "Poids", "type": "float", "min": 0.001, "max": 1000.0, "step": 0.05, "default": 1.0},
				{"key": "min_badges", "label": "Badges min", "type": "int", "min": 0, "max": D.MAX_BADGES, "default": 0},
				{"key": "max_badges", "label": "Badges max", "type": "int", "min": 0, "max": D.MAX_BADGES, "default": D.MAX_BADGES},
				{"key": "encounter_rate", "label": "Taux de rencontre (%)", "type": "float", "min": 0.0, "max": 100.0, "step": 0.5, "default": 18.0, "suffix": " %"},
				{"key": "surface_voxel", "label": "Voxel de surface (surcharge)", "type": "content_ref", "content": "voxel", "default": "", "empty_label": "(surface du biome)"},
				{
					"key": "wild_encounters",
					"label": "Combats sauvages du sous-biome",
					"type": "list",
					"item_title": "Combat sauvage",
					"add_label": "Ajouter un combat sauvage",
					"empty_text": "Aucun combat sauvage (au moins un requis par sous-biome).",
					"default": [],
					"hint": "Chaque entrée doit référencer un combat de type sauvage.",
					"item_fields": [
						{"key": "encounter", "label": "Combat sauvage", "type": "content_ref", "content": D.TYPE_ENCOUNTER, "default": ""},
						{"key": "weight", "label": "Poids", "type": "float", "min": 0.001, "max": 1000.0, "step": 0.05, "default": 1.0},
						{"key": "min_badges", "label": "Badges min", "type": "int", "min": 0, "max": D.MAX_BADGES, "default": 0},
						{"key": "max_badges", "label": "Badges max", "type": "int", "min": 0, "max": D.MAX_BADGES, "default": D.MAX_BADGES},
						{"key": "time", "label": "Moment", "type": "option", "choices": D.TIME_CHOICES, "default": "any"},
						{"key": "weather", "label": "Météo", "type": "option", "choices": D.ENCOUNTER_WEATHER_CHOICES, "default": "any"},
					],
				},
				{
					"key": "prefabs",
					"label": "Prefabs du sous-biome",
					"type": "list",
					"item_title": "Prefab",
					"item_title_field": "prefab",
					"add_label": "Ajouter un prefab au sous-biome",
					"empty_text": "Aucun prefab dans ce sous-biome.",
					"default": [],
					"hint": "Prefabs placés uniquement dans ce sous-biome. Pour un buisson à rencontre sauvage, activez has_wild_bushes : le prefab doit contenir un marqueur bush_marker et les combats doivent être de type sauvage.",
					"item_fields": [
						{"key": "prefab", "label": "Prefab", "type": "prefab_ref", "default": "", "allow_create": true, "new_prefab_prefix": "subbiome_"},
						{"key": "weight", "label": "Poids de placement", "type": "float", "min": 0.001, "max": 1000.0, "step": 0.05, "default": 1.0},
						{"key": "has_wild_bushes", "label": "Contient des buissons à rencontres sauvages", "type": "bool", "default": false},
						{"key": "bush_marker", "label": "Marqueur de buisson dans le prefab", "type": "string", "default": "bush", "placeholder": "bush"},
						{
							"key": "bush_wild_encounters",
							"label": "Combats sauvages des buissons",
							"type": "list",
							"item_title": "Combat de buisson",
							"add_label": "Ajouter un combat de buisson",
							"empty_text": "Aucun combat de buisson.",
							"default": [],
							"item_fields": [
								{"key": "encounter", "label": "Combat sauvage", "type": "content_ref", "content": D.TYPE_ENCOUNTER, "default": ""},
								{"key": "weight", "label": "Poids", "type": "float", "min": 0.001, "max": 1000.0, "step": 0.05, "default": 1.0},
								{"key": "min_badges", "label": "Badges min", "type": "int", "min": 0, "max": D.MAX_BADGES, "default": 0},
								{"key": "max_badges", "label": "Badges max", "type": "int", "min": 0, "max": D.MAX_BADGES, "default": D.MAX_BADGES},
							],
						},
					],
				},
			],
		},
	]
	return _wrap(D.PAGE_BIOME, "Biomes", "Biomes : strates, Perlin/hauteur 5 voxels, escaliers/pentes, routes, sous-biomes et prefabs à buissons sauvages", 80, config, 450, "world", "Monde", 30)


static func region_page_spec() -> Dictionary:
	var config := _common(D.TYPE_REGION, "Nouvelle région", "region", "Régions")
	config["hint"] = "Une région finie regroupe une ville de départ, des villes, des biomes, des arènes et des régions voisines."
	config["new_defaults"] = {"seed": 2027, "order_index": 1}
	config["fields"] = [
		{"key": "start_town", "label": "Ville de départ", "type": "content_ref", "content": D.TYPE_TOWN, "default": "", "section": "Identité"},
		{"key": "description", "label": "Description", "type": "text", "default": ""},
		{"key": "seed", "label": "Graine", "type": "int", "min": -2147483647, "max": 2147483647, "default": 2027},
		{"key": "order_index", "label": "Ordre", "type": "int", "min": 0, "max": 999, "default": 1},
		{"key": "towns", "label": "Villes de la région", "type": "content_ref_list", "content": D.TYPE_TOWN, "add_label": "Ajouter une ville", "empty_text": "Aucune ville.", "section": "Contenu de la région", "default": []},
		{"key": "biomes", "label": "Biomes de la région", "type": "content_ref_list", "content": D.TYPE_BIOME, "add_label": "Ajouter un biome", "empty_text": "Aucun biome.", "default": []},
		{"key": "arenas", "label": "Arènes de la région", "type": "content_ref_list", "content": D.TYPE_ARENA, "add_label": "Ajouter une arène", "empty_text": "Aucune arène.", "default": []},
		{"key": "neighbors", "label": "Régions voisines", "type": "content_ref_list", "content": D.TYPE_REGION, "add_label": "Ajouter une région voisine", "empty_text": "Aucune région voisine.", "default": []},
	]
	return _wrap(D.PAGE_REGION, "Régions", "Régions finies : ville de départ, villes, biomes, arènes et voisins", 90, config, 400, "world", "Monde", 30)
