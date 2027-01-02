class_name VayloraPreviews
extends RefCounted
## Center workspace for the Vaylora creator pages. Only the species page keeps a center
## pane: the interactive Feat Board graph editor. Every other page is a single full-width
## form (spinboxes, combo boxes, lists and nested editors), with no preview/right inspector.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const D = preload("res://game/content/vaylora_defs.gd")

static func _root() -> Dictionary:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var box := Ui.vbox(10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(box)
	return {"root": scroll, "box": box}


static func _card() -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := Ui.vbox(7)
	panel.add_child(box)
	return {"panel": panel, "box": box}


static func _kv(box: VBoxContainer, label_text: String, value_text: String, value_color: Color = Color("#E2E8F0")) -> void:
	var row := Ui.hbox(8)
	var key_label := Ui.muted(label_text)
	key_label.custom_minimum_size.x = 150
	row.add_child(key_label)
	var value_label := Ui.label(value_text, "BodyLabel")
	value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.add_theme_color_override("font_color", value_color)
	row.add_child(value_label)
	box.add_child(row)


static func _stat_tiles(stats: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for entry_variant in stats:
		var entry: Array = entry_variant
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var inner := Ui.vbox(1)
		panel.add_child(inner)
		var caption := Ui.muted(str(entry[0]))
		caption.add_theme_font_size_override("font_size", 10)
		inner.add_child(caption)
		var value_label := Ui.label(str(entry[1]), "BoldLabel")
		value_label.add_theme_font_size_override("font_size", 16)
		inner.add_child(value_label)
		grid.add_child(panel)
	return grid


static func _bullets(box: VBoxContainer, lines: Array, empty_text: String = "Aucun élément.") -> void:
	if lines.is_empty():
		box.add_child(Ui.wrapped_muted(empty_text))
		return
	for line in lines:
		var row := Ui.hbox(6)
		var dot := Ui.muted("•")
		dot.custom_minimum_size.x = 10
		row.add_child(dot)
		var text_label := Ui.label(str(line), "BodyLabel")
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text_label)
		box.add_child(row)


static func _swatch(color_value, size: Vector2 = Vector2(18, 18)) -> ColorRect:
	var swatch := ColorRect.new()
	swatch.color = VoxelContentPack.color_of(color_value)
	swatch.custom_minimum_size = size
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return swatch


static func _id_footer(box: VBoxContainer, type_label: String, id: String, pack: VoxelContentPack) -> void:
	box.add_child(Ui.divider())
	box.add_child(Ui.wrapped_muted("%s · id : %s · pack : %s" % [type_label, id, str(pack.pack_dir) if pack != null else "—"]))


static func _ref_name(pack: VoxelContentPack, type_id: String, id: String) -> String:
	if id == "":
		return "—"
	if pack == null:
		return id
	var name := VayloraContent.def_name(pack, type_id, id)
	return name if name == id else "%s (%s)" % [name, id]


static func _condition_text(condition: Dictionary, pack: VoxelContentPack = null) -> String:
	var type_id := str(condition.get("type", ""))
	var label := D.choice_label(D.CAPTURE_TYPE_CHOICES, type_id)
	var value := str(condition.get("value", "")).strip_edges()
	var detail := ""
	match type_id:
		"hp_below", "hp_above":
			detail = "%s %%" % value
		"has_status":
			detail = "statut %s" % (VayloraContent.def_name(pack, D.TYPE_STATUS, value) if pack != null and value != "" else value)
		"survived_turns":
			detail = "%s tour(s)" % value
		"adjacent_enemies_max", "adjacent_allies_min":
			detail = "N = %s" % value
		"damaged_by_damage_type":
			detail = D.choice_label(D.DAMAGE_TYPE_CHOICES, value)
		"used_ability":
			detail = VayloraContent.def_name(pack, D.TYPE_ABILITY, value) if pack != null and value != "" else value
	var description := VayloraTranslations.translate(pack, str(condition.get("description_key", "")), "fr") if str(condition.get("description_key", "")) != "" else ""
	var text := "%s%s" % [label, (" : " + detail) if detail != "" else ""]
	if description != "":
		text += " — " + description
	return text


static func species_preview(page, id: String, data: Dictionary) -> Control:
	var built := _root()
	var box: VBoxContainer = built["box"]
	var pack: VoxelContentPack = page.pack
	var role := str(data.get("role", "striker"))
	var title_row := Ui.hbox(8)
	title_row.add_child(_swatch(data.get("tint", [1, 1, 1, 1]), Vector2(22, 22)))
	var title := Ui.title(VayloraTranslations.display(pack, data, id))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	title_row.add_child(Ui.badge(D.choice_label(D.ROLE_CHOICES, role), Color("#A78BFA")))
	title_row.add_child(Ui.badge("Rareté %d" % int(data.get("rarity", 1)), Color("#F59E0B")))
	box.add_child(title_row)
	box.add_child(Ui.wrapped_muted("Forme de base : %s · Visuel : %s" % [
		VayloraTranslations.translate(pack, str(data.get("base_form_key", "")), "fr") if str(data.get("base_form_key", "")) != "" else "—",
		_ref_name(pack, "entity", str(data.get("visual_entity", ""))),
	]))
	var description := VayloraTranslations.translate(pack, str(data.get("description_key", "")), "fr") if str(data.get("description_key", "")) != "" else ""
	if description != "":
		box.add_child(Ui.wrapped_muted(description))

	# ---- Feat Board graph editor (embedded in the species definition) ----------
	var raw_nodes = data.get("feat_nodes", [])
	var feat_nodes: Array = raw_nodes if raw_nodes is Array else []
	var board_card := _card()
	box.add_child(board_card["panel"])
	var board_box: VBoxContainer = board_card["box"]
	var board_header := Ui.hbox(6)
	var board_title := Ui.section("FEAT BOARD — ARBRE DE DÉBLOCAGE")
	board_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_header.add_child(board_title)
	board_header.add_child(Ui.badge("%d nœud(s)" % feat_nodes.size(), Color("#38BDF8")))
	board_box.add_child(board_header)
	var toolbar := Ui.hbox(6)
	var add_feat_button := Ui.button("+ Nouveau nœud", false, false, true)
	add_feat_button.name = "FeatAddNode"
	add_feat_button.tooltip_text = "Ajouter un nœud relié au nœud sélectionné"
	add_feat_button.pressed.connect(func() -> void:
		if page != null and page.has_method("feat_add_node"):
			page.feat_add_node()
	)
	toolbar.add_child(add_feat_button)
	var delete_feat_button := Ui.button("Supprimer", false, true)
	delete_feat_button.name = "FeatDeleteNode"
	delete_feat_button.disabled = feat_nodes.size() <= 1
	delete_feat_button.pressed.connect(func() -> void:
		if page != null and page.has_method("feat_remove_node"):
			page.feat_remove_node(page.get_selected_feat_node_id())
	)
	toolbar.add_child(delete_feat_button)
	var auto_layout_button := Ui.button("Disposition auto", false, false, true)
	auto_layout_button.name = "FeatAutoLayout"
	auto_layout_button.tooltip_text = "Effacer les positions manuelles et recalculer l'arbre radial"
	auto_layout_button.pressed.connect(func() -> void:
		if page != null and page.has_method("feat_auto_layout"):
			page.feat_auto_layout()
	)
	toolbar.add_child(auto_layout_button)
	board_box.add_child(toolbar)
	var graph := VayloraFeatBoardGraph.new()
	graph.name = "FeatBoardGraph"
	graph.setup(page, id, feat_nodes)
	board_box.add_child(graph)

	# ---- Base stats / capture --------------------------------------------------
	var card := _card()
	box.add_child(card["panel"])
	var card_box: VBoxContainer = card["box"]
	card_box.add_child(Ui.section("STATISTIQUES DE BASE"))
	card_box.add_child(_stat_tiles([
		["PV", int(data.get("hp", 0))],
		["AP", int(data.get("ap", 0))],
		["MP", int(data.get("mp", 0))],
		["Readiness", "%.1f s" % float(data.get("readiness_seconds", 0.0))],
		["Force", int(data.get("force", 0))],
		["Puissance", int(data.get("puissance", 0))],
		["Défense", int(data.get("defense", 0))],
		["Résistance", int(data.get("resistance", 0))],
		["Esquive", int(data.get("esquive", 0))],
		["Précision", int(data.get("precision", 0))],
		["Critique", "%.0f %%" % float(data.get("crit_chance", 0.0))],
	]))
	card_box.add_child(Ui.divider())
	_kv(card_box, "Attaque de base", _ref_name(pack, D.TYPE_ABILITY, str(data.get("base_ability", ""))))
	var capture_count_text := "—"
	if data.get("capture_conditions", []) is Array:
		capture_count_text = "%d condition(s) requise(s) (ET)" % (data.get("capture_conditions", []) as Array).size()
	_kv(card_box, "Condition de capture", capture_count_text)

	var capture_card := _card()
	box.add_child(capture_card["panel"])
	var capture_box: VBoxContainer = capture_card["box"]
	capture_box.add_child(Ui.section("CONDITIONS DE CAPTURE"))
	var capture_lines: Array = []
	if data.get("capture_conditions", []) is Array:
		for condition in data.get("capture_conditions", []):
			if condition is Dictionary:
				capture_lines.append(_condition_text(condition, pack))
	_bullets(capture_box, capture_lines, "Aucune condition de capture.")
	_id_footer(box, "Espèce", id, pack)
	return built["root"]


# ---------------------------------------------------------------------------
# AI profile
# ---------------------------------------------------------------------------
