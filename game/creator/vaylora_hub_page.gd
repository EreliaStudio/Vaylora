class_name VayloraHubPage
extends VoxelCreatorPage
## Vaylora creator home: category cards (Combat, Créatures, Monde, Visuels) linking to every
## content page, entry counts, quick "new entry" buttons and the pack validation summary.

const D = preload("res://game/content/vaylora_defs.gd")

const CATEGORIES := [
	{
		"id": "combat",
		"title": "Combat",
		"subtitle": "Attaques, passifs et effets réordonnables",
		"pages": [
			{"id": "abilities", "type": "ability", "title": "Attaques", "summary": "Portée, zone, coût en AP, cooldown et effets ; description auto FR/EN."},
			{"id": "passives", "type": "passive", "title": "Passifs", "summary": "Moments d'application, cibles et effets ; description auto FR/EN."},
		],
	},
	{
		"id": "creatures",
		"title": "Créatures",
		"subtitle": "Espèces, individus et comportements",
		"pages": [
			{"id": "species", "type": "species", "title": "Espèces", "summary": "Statistiques, conditions de capture et Feat Board (graphe + inspecteur nœud)."},
			{"id": "creatures", "type": "creature", "title": "Créatures", "summary": "Individus uniques : espèce, IA, nœuds débloqués et ajustements."},
			{"id": "ai_profiles", "type": "ai_profile", "title": "IA", "summary": "Archétypes, politiques de ciblage/déplacement et règles d'attaque."},
		],
	},
	{
		"id": "world",
		"title": "Monde",
		"subtitle": "Combats, lieux et géographie",
		"pages": [
			{"id": "encounters", "type": "encounter", "title": "Combats", "summary": "9 équipes de 6 créatures (0 à 8 badges et plus) pour sauvages, dresseurs, champions et Ligue."},
			{"id": "arenas", "type": "arena", "title": "Arènes", "summary": "Badge, champion, ville, thème et prefab intérieur du bâtiment."},
			{"id": "towns", "type": "town", "title": "Villes", "summary": "Biome, arène, services de soin/réserve, prefab et connexions."},
			{"id": "biomes", "type": "biome", "title": "Biomes", "summary": "Strates, Perlin, paliers de 5 voxels, routes, sous-biomes, combats sauvages et prefabs."},
			{"id": "regions", "type": "region", "title": "Régions", "summary": "Ville de départ, villes, biomes, arènes et régions voisines."},
		],
	},
	{
		"id": "assets",
		"title": "Visuels",
		"subtitle": "Entités et ressources 3D du pack",
		"pages": [
			{"id": "entities", "type": "entity", "title": "Entités", "summary": "Modèle, échelle et animations clé → animation utilisés par les espèces et créatures."},
		],
		"builtin_pages": ["material", "shape", "collision_shape", "voxel", "part", "model", "animation"],
	},
]

var _body: VBoxContainer = null


func _build_page() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var scroll := Ui.scroll()
	margin.add_child(scroll)
	_body = Ui.vbox(12)
	_body.name = "HubBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)


func refresh() -> void:
	if _body == null or pack == null:
		return
	Ui.clear(_body)
	var errors: Array = pack.validate()
	_body.add_child(_build_hero(errors))
	if not errors.is_empty():
		_body.add_child(_build_error_card(errors))
	_body.add_child(_build_category_grid())


func _page_titles() -> Dictionary:
	var titles: Dictionary = {}
	if creator != null and creator.has_method("get_page_specs"):
		for spec in creator.get_page_specs():
			titles[str(spec.get("id", ""))] = str(spec.get("title", ""))
	return titles


func _build_hero(errors: Array) -> Control:
	var panel := Ui.panel()
	panel.name = "HubHero"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := Ui.hbox(14)
	panel.add_child(row)
	var text_box := Ui.vbox(3)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_box)
	var title := Ui.title("Que voulez-vous créer ?")
	title.add_theme_font_size_override("font_size", 20)
	text_box.add_child(title)
	text_box.add_child(Ui.wrapped_muted("Choisissez une catégorie, ouvrez un contenu existant ou créez une nouvelle entrée. Chaque page affiche la liste de ses contenus (recherche, validation) et un formulaire en sections repliables."))
	var chips := Ui.vbox(4)
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(chips)
	var total := 0
	for type_id in D.ALL_TYPES:
		total += pack.get_content_defs(type_id).size()
	var entries_chip := Ui.badge("%d entrées" % total, Color("#38BDF8"))
	entries_chip.name = "HubEntryCount"
	entries_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chips.add_child(entries_chip)
	var status_chip := Ui.badge("✓ Pack valide" if errors.is_empty() else "⚠ %d erreur(s)" % errors.size(), Color("#34D399") if errors.is_empty() else Color("#F87171"))
	status_chip.name = "HubValidationBadge"
	status_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chips.add_child(status_chip)
	return panel


func _build_error_card(errors: Array) -> Control:
	var panel := Ui.panel()
	panel.name = "HubValidationErrors"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := Ui.vbox(6)
	panel.add_child(box)
	var heading := Ui.section("VALIDATION DU PACK")
	box.add_child(heading)
	var lines: Array = []
	for error in errors.slice(0, 10):
		lines.append("• %s" % str(error))
	if errors.size() > 10:
		lines.append("… et %d autre(s) erreur(s)." % (errors.size() - 10))
	var label := Ui.label("\n".join(lines), "BodyLabel")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("#FCA5A5"))
	box.add_child(label)
	return panel


func _build_category_grid() -> Control:
	var grid := GridContainer.new()
	grid.name = "HubCategories"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for category_variant in CATEGORIES:
		grid.add_child(_build_category_card(category_variant as Dictionary))
	return grid


func _build_category_card(category: Dictionary) -> Control:
	var panel := Ui.panel()
	panel.name = "HubCategory_%s" % str(category.get("id", ""))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := Ui.vbox(8)
	panel.add_child(box)
	var titles := _page_titles()
	var pages: Array = category.get("pages", [])
	var total := 0
	for page_variant in pages:
		total += pack.get_content_defs(str((page_variant as Dictionary).get("type", ""))).size()
	var head := Ui.hbox(8)
	var heading := Ui.section(str(category.get("title", "")).to_upper())
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	if total > 0:
		head.add_child(Ui.badge("%d" % total, Color("#38BDF8")))
	box.add_child(head)
	var subtitle := str(category.get("subtitle", "")).strip_edges()
	if subtitle != "":
		box.add_child(Ui.wrapped_muted(subtitle))
	box.add_child(Ui.divider())
	var first := true
	for page_variant in pages:
		if not first:
			box.add_child(Ui.divider())
		first = false
		var page: Dictionary = page_variant
		box.add_child(_build_page_row(page, titles))
	var builtin_pages: Array = category.get("builtin_pages", [])
	if not builtin_pages.is_empty():
		box.add_child(Ui.divider())
		var caption := Ui.muted("Ressources 3D")
		caption.add_theme_font_size_override("font_size", 10)
		box.add_child(caption)
		var flow := HFlowContainer.new()
		flow.name = "HubBuiltinPages"
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		for builtin_id_variant in builtin_pages:
			var builtin_id := str(builtin_id_variant)
			var title := str(titles.get(builtin_id, builtin_id.capitalize()))
			var button := Ui.button(title, false, false, true)
			button.name = "HubOpen_%s" % builtin_id
			button.tooltip_text = "Ouvrir la page %s" % title
			button.pressed.connect(_open_page.bind(builtin_id))
			flow.add_child(button)
		box.add_child(flow)
	return panel


func _build_page_row(page: Dictionary, titles: Dictionary) -> Control:
	var page_id := str(page.get("id", ""))
	var type_id := str(page.get("type", ""))
	var title := str(titles.get(page_id, page.get("title", page_id)))
	var defs: Dictionary = pack.get_content_defs(type_id)
	var count := defs.size()
	var errors: Array = pack.validate_content_type(type_id)
	var row := Ui.hbox(8)
	row.name = "HubRow_%s" % page_id
	var text_box := Ui.vbox(2)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_box)
	var title_row := Ui.hbox(6)
	var name_label := Ui.label(title, "BoldLabel")
	name_label.add_theme_font_size_override("font_size", 14)
	title_row.add_child(name_label)
	title_row.add_child(Ui.badge("%d" % count, Color("#38BDF8")))
	if not errors.is_empty():
		var error_badge := Ui.badge("⚠ %d" % errors.size(), Color("#F87171"))
		error_badge.tooltip_text = "\n".join(errors.slice(0, 6))
		title_row.add_child(error_badge)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(spacer)
	text_box.add_child(title_row)
	var summary := Ui.wrapped_muted(str(page.get("summary", "")))
	summary.add_theme_font_size_override("font_size", 11)
	text_box.add_child(summary)
	var open_button := Ui.button("Ouvrir")
	open_button.name = "HubOpen_%s" % page_id
	open_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	open_button.tooltip_text = "Ouvrir la page %s" % title
	open_button.pressed.connect(_open_page.bind(page_id))
	row.add_child(open_button)
	var new_button := Ui.button("+", false, false, true)
	new_button.name = "HubNew_%s" % page_id
	new_button.custom_minimum_size = Vector2(32, 30)
	new_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	new_button.tooltip_text = "Nouvelle entrée dans %s" % title
	new_button.pressed.connect(_new_in_page.bind(page_id))
	row.add_child(new_button)
	return row


func _open_page(page_id: String) -> void:
	if creator != null and creator.has_method("open_page"):
		creator.open_page(page_id)


func _new_in_page(page_id: String) -> void:
	if creator == null:
		return
	creator.open_page(page_id)
	var page = creator.get_page(page_id)
	if page != null and page.has_method("_on_new"):
		page._on_new()
