class_name VayloraHubPage
extends VoxelCreatorPage
## Vaylora creator home: category cards (Combat, Créatures, Monde, Visuels) linking to every
## content page, entry counts, quick "new entry" buttons and the pack validation errors list.

const D = preload("res://game/content/vaylora_defs.gd")

const CATEGORIES := [
	{
		"id": "combat",
		"title": "Combat",
		"pages": [
			{"id": "abilities", "type": "ability", "title": "Attaques"},
			{"id": "passives", "type": "passive", "title": "Passifs"},
			{"id": "statuses", "type": "status", "title": "Statuts"},
		],
	},
	{
		"id": "creatures",
		"title": "Créatures",
		"pages": [
			{"id": "species", "type": "species", "title": "Espèces"},
			{"id": "creatures", "type": "creature", "title": "Créatures"},
			{"id": "ai_profiles", "type": "ai_profile", "title": "IA"},
		],
	},
	{
		"id": "world",
		"title": "Monde",
		"pages": [
			{"id": "encounters", "type": "encounter", "title": "Combats"},
			{"id": "arenas", "type": "arena", "title": "Arènes"},
			{"id": "towns", "type": "town", "title": "Villes"},
			{"id": "biomes", "type": "biome", "title": "Biomes"},
			{"id": "regions", "type": "region", "title": "Régions"},
		],
	},
	{
		"id": "assets",
		"title": "Visuels",
		"pages": [
			{"id": "entities", "type": "entity", "title": "Entités"},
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
	if not errors.is_empty():
		_body.add_child(_build_error_card(errors))
	_body.add_child(_build_category_grid())


func _page_titles() -> Dictionary:
	var titles: Dictionary = {}
	if creator != null and creator.has_method("get_page_specs"):
		for spec in creator.get_page_specs():
			titles[str(spec.get("id", ""))] = str(spec.get("title", ""))
	return titles


func _build_error_card(errors: Array) -> Control:
	var panel := Ui.panel()
	panel.name = "HubValidationErrors"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := Ui.vbox(6)
	panel.add_child(box)
	box.add_child(Ui.section("ERREURS DE VALIDATION"))
	var lines: Array = []
	for error in errors.slice(0, 10):
		lines.append("• %s" % str(error))
	if errors.size() > 10:
		lines.append("… et %d autre(s)." % (errors.size() - 10))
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
	box.add_child(Ui.divider())
	var first := true
	for page_variant in pages:
		if not first:
			box.add_child(Ui.divider())
		first = false
		box.add_child(_build_page_row(page_variant as Dictionary, titles))
	var builtin_pages: Array = category.get("builtin_pages", [])
	if not builtin_pages.is_empty():
		box.add_child(Ui.divider())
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
			button.tooltip_text = "Ouvrir %s" % title
			button.pressed.connect(_open_page.bind(builtin_id))
			flow.add_child(button)
		box.add_child(flow)
	return panel


func _build_page_row(page: Dictionary, titles: Dictionary) -> Control:
	var page_id := str(page.get("id", ""))
	var type_id := str(page.get("type", ""))
	var title := str(titles.get(page_id, page.get("title", page_id)))
	var count := pack.get_content_defs(type_id).size()
	var errors: Array = pack.validate_content_type(type_id)
	var row := Ui.hbox(8)
	row.name = "HubRow_%s" % page_id
	row.custom_minimum_size.y = 32
	var name_label := Ui.label(title, "BoldLabel")
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)
	var count_badge := Ui.badge("%d" % count, Color("#38BDF8"))
	count_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count_badge)
	if not errors.is_empty():
		var error_badge := Ui.badge("⚠ %d" % errors.size(), Color("#F87171"))
		error_badge.tooltip_text = "\n".join(errors.slice(0, 6))
		error_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(error_badge)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var open_button := Ui.button("Ouvrir")
	open_button.name = "HubOpen_%s" % page_id
	open_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	open_button.tooltip_text = "Ouvrir %s" % title
	open_button.pressed.connect(_open_page.bind(page_id))
	row.add_child(open_button)
	var new_button := Ui.button("+", false, false, true)
	new_button.name = "HubNew_%s" % page_id
	new_button.custom_minimum_size = Vector2(32, 30)
	new_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	new_button.tooltip_text = "Nouvelle entrée : %s" % title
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
