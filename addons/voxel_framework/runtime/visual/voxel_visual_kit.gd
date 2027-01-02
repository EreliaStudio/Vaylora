class_name VoxelVisualKit
extends RefCounted
## Installs the framework's generic visual entity catalogue into a data-only content pack
## and Voxel Studio:
##   * content type `entity` (folder `entities/`) — pure visual entity: shared model id,
##     scale, free key -> animation dictionary (`animations`, e.g. {"idle": "idle",
##     "attack": "walk"}) and movement thresholds. No gameplay stats/AI/loot and no
##     attached effect: gameplay modules
##     (Erelia/Vaylora/custom games) drive animations and spawn any gameplay/visual element
##     themselves.
##   * Studio page `entities` (declarative VoxelCreatorSchemaPage) with a live 3D preview
##     (`VoxelVisualPreview`) when a VoxelStudio is passed.
## Nothing is seeded by the framework itself: games decide which visual definitions to add
## (`pack.set_content_def`) and ship/share them in their content packs. The example game
## seeds golem/statue entities in `examples/mini_minecraft/mini_game_visuals.gd`.
##
## A future visual-effects system is intentionally not part of the framework right now (see
## docs/VISUAL_CONTENT.md — design notes for static/mobile effects, child effects, texture
## flipbooks and shaders).

const ENTITY_TYPE := "entity"
const ENTITY_PAGE_ID := "entities"


## Registers the `entity` content type on `pack` and (when `studio != null`) its creator page.
## Safe to call again after Studio setup: existing type/page are kept.
static func install(pack: VoxelContentPack, studio: VoxelStudio = null) -> bool:
	if pack == null:
		return false
	if not pack.has_content_type(ENTITY_TYPE):
		pack.register_content_type(entity_content_schema())
	if studio != null:
		var existing: Array = studio.get_custom_content_page_ids()
		if not existing.has(ENTITY_PAGE_ID):
			studio.register_content_page(entity_page_spec())
	return true


static func _is_number(value) -> bool:
	return value is int or value is float


# ---------------------------------------------------------------------------
# Content type schema / validator / builder
# ---------------------------------------------------------------------------

static func entity_content_schema() -> Dictionary:
	return {
		"id": ENTITY_TYPE,
		"folder": "entities",
		"label": "Entité visuelle",
		"plural": "Entités visuelles",
		"description": "Entité visuelle générique : modèle, échelle et dictionnaire clé → animation. La gameplay reste dans le jeu.",
		"validate": func(data: Dictionary, pack: VoxelContentPack, _id: String) -> Array:
			return validate_entity(data, pack),
		"build": func(_pack: VoxelContentPack, id: String, data: Dictionary) -> Dictionary:
			return build_entity(id, data),
	}


static func validate_entity(data: Dictionary, pack: VoxelContentPack) -> Array:
	var errors: Array = []
	if str(data.get("name", "")).strip_edges() == "":
		errors.append("Le nom est obligatoire.")
	var model_id := str(data.get("model", "")).strip_edges()
	if model_id == "":
		errors.append("Un modèle est obligatoire.")
	elif pack != null and not pack.model_defs.has(model_id):
		errors.append("Modèle introuvable : %s." % model_id)
	var scale_value = data.get("scale", 1.0)
	if not _is_number(scale_value) or float(scale_value) <= 0.0:
		errors.append("L'échelle doit être un nombre strictement positif.")
	var raw_animations = data.get("animations", {})
	if not (raw_animations is Dictionary):
		errors.append("Le champ animations doit être un dictionnaire clé → animation.")
	else:
		var seen_keys: Dictionary = {}
		for key_variant in (raw_animations as Dictionary):
			var key := str(key_variant).strip_edges()
			if key == "":
				errors.append("Clé d'animation vide.")
				continue
			if seen_keys.has(key):
				errors.append("Clé d'animation dupliquée : %s." % key)
				continue
			seen_keys[key] = true
			var animation_id := str((raw_animations as Dictionary)[key_variant]).strip_edges()
			if animation_id == "":
				errors.append("Animation manquante pour la clé « %s »." % key)
			elif pack != null and not pack.anim_defs.has(animation_id):
				errors.append("Animation introuvable pour « %s » : %s." % [key, animation_id])
	for field in ["walk_threshold", "run_threshold"]:
		if data.has(field) and (not _is_number(data[field]) or float(data[field]) < 0.0):
			errors.append("Seuil invalide (%s)." % field)
	return errors


static func build_entity(id: String, data: Dictionary) -> Dictionary:
	var result := data.duplicate(true)
	for legacy_field in ["animation_idle", "animation_walk", "animation_run", "animation_attack", "animation_hurt", "animation_death"]:
		result.erase(legacy_field)
	result["id"] = id
	result["name"] = str(data.get("name", id))
	result["model"] = str(data.get("model", ""))
	result["scale"] = float(data.get("scale", 1.0))
	var animations: Dictionary = {}
	var raw_animations = data.get("animations", {})
	if raw_animations is Dictionary:
		for key_variant in (raw_animations as Dictionary):
			var key := str(key_variant).strip_edges()
			if key != "":
				animations[key] = str((raw_animations as Dictionary)[key_variant]).strip_edges()
	result["animations"] = animations
	result["walk_threshold"] = float(data.get("walk_threshold", 0.15))
	result["run_threshold"] = float(data.get("run_threshold", 4.0))
	result["description"] = str(data.get("description", ""))
	return result


# ---------------------------------------------------------------------------
# Creator page (declarative schema page + live 3D preview)
# ---------------------------------------------------------------------------

static func entity_page_spec() -> Dictionary:
	return {
		"id": ENTITY_PAGE_ID,
		"title": "Entités",
		"tooltip": "Catalogue visuel générique : entités (modèle + échelle + dictionnaire clé → animation)",
		"script": VoxelCreatorSchemaPage,
		"group": "assets",
		"group_title": "Visuels",
		"group_order": 40,
		"config": {
			"content_type": ENTITY_TYPE,
			"fields": [
				{"key": "model", "label": "Modèle", "type": "content_ref", "content": "model", "default": "golem", "section": "Visuel"},
				{"key": "scale", "label": "Échelle", "type": "float", "min": 0.05, "max": 10.0, "step": 0.05, "default": 1.0},
				{
					"key": "animations",
					"label": "Animations (clé → animation)",
					"type": "map",
					"value_type": "content_ref",
					"content": "animation",
					"empty_label": "(aucune)",
					"default": {},
					"section": "Animations",
					"add_label": "Ajouter une animation",
					"key_placeholder": "clé (ex. idle)",
					"value_placeholder": "animation",
					"new_key_base": "cle",
					"hint": "Chaque clé est libre (ex. idle, walk, attaque, danse) et pointe vers une animation du pack. Le runtime joue ensuite une animation par sa clé.",
				},
				{"key": "walk_threshold", "label": "Seuil marche (vitesse)", "type": "float", "min": 0.0, "max": 20.0, "step": 0.05, "default": 0.15, "section": "Déplacements"},
				{"key": "run_threshold", "label": "Seuil course (vitesse)", "type": "float", "min": 0.0, "max": 40.0, "step": 0.1, "default": 4.0},
				{"key": "description", "label": "Clé de description" if VoxelTranslations.key_mode else "Description", "type": "text", "default": "", "section": "Note"},
			],
			"hint": "Une entité visuelle = modèle partagé + échelle + dictionnaire clé → animation. La gameplay (PV, IA, équipement, feat board) et les effets visuels sont gérés par le jeu.",
			"open_tooltip": "Ouvrir une entité",
			"new_tooltip": "Nouvelle entité",
			"duplicate_tooltip": "Dupliquer l'entité",
			"delete_tooltip": "Supprimer l'entité",
			"default_name": "Nouvelle entité",
			"id_prefix": "entity",
			"preview": func(page, id: String, data: Dictionary) -> Control:
				return build_visual_preview(page, ENTITY_TYPE, id, data),
		},
	}


static func build_visual_preview(page, _content_type: String, id: String, data: Dictionary) -> Control:
	if page == null or page.pack == null:
		return Control.new()
	var snapshot: Dictionary = page.pack.build_snapshot(false)
	var display_name: String = page.pack.content_display_name(data, id)
	var model_id := str(data.get("model", ""))
	var model_name: String = page.pack.content_display_name(page.pack.model_defs.get(model_id, {}), model_id)
	return VoxelVisualPreview.make("entity", snapshot, data, id, display_name, model_name)
