class_name VayloraFormPage
extends VoxelCreatorSchemaPage
## Vaylora creator page: extends the generic declarative schema page with nested list
## editors used by Vaylora content (Feat Board nodes, capture conditions, AI ability rules,
## sub-biomes + wild tables, reference lists and the 9-team encounter composer).
## Standard field types are delegated to VoxelCreatorSchemaPage unchanged.

const D = preload("res://game/content/vaylora_defs.gd")

const CUSTOM_FIELD_TYPES := ["content_ref_list", "string_list", "list", "team_picker", "prefab_ref", "feat_board", "effects", "auto_description", "localized", "flags", "trait_kind", "translation_key"]

var _feat_selected_node_id := ""
var _active_feat_graph = null
var _feat_node_mode := false
var _feat_node_mode_box: VBoxContainer = null
var _feat_board_species_id := ""
var _form_layout := false
var _form_scroll: ScrollContainer = null
var _description_locale := "fr"
var _section_cards: Dictionary = {}
var _section_order: Array = []
var _section_nav_bar: PanelContainer = null
var _section_nav_buttons: Dictionary = {}
# Content browser (left list + search), entry header (title, validation, prev/next and
# document actions) and validation error banner.
var _root_row: HBoxContainer = null
var _workspace_box: VBoxContainer = null
var _workspace_row: HBoxContainer = null
var _browser_panel: PanelContainer = null
var _browser_search: LineEdit = null
var _browser_rows: VBoxContainer = null
var _browser_scroll: ScrollContainer = null
var _browser_count_badge: Label = null
var _browser_new_button: Button = null
var _browser_query := ""
var _browser_signature := ""
var _entry_rows: Dictionary = {}
var _entry_header: PanelContainer = null
var _entry_title_label: Label = null
var _entry_meta_row: HBoxContainer = null
var _entry_tag_label: Label = null
var _entry_position_label: Label = null
var _entry_toggle_button: Button = null
var _entry_prev_button: Button = null
var _entry_next_button: Button = null
var _entry_new_button: Button = null
var _entry_duplicate_button: Button = null
var _entry_delete_button: Button = null
var _error_banner_panel: PanelContainer = null
var _error_banner: Label = null
var _new_key_serial := 0


func prepare_pack(p_pack: VoxelContentPack) -> void:
	VayloraContent.ensure_types(p_pack)
	super.prepare_pack(p_pack)


func _resolve_config() -> void:
	super._resolve_config()
	var has_name_key := false
	for field_variant in _fields:
		if field_variant is Dictionary and str((field_variant as Dictionary).get("key", "")) == "name_key":
			has_name_key = true
			break
	if not has_name_key:
		_fields.push_front({"key": "name_key", "label": "Clé du nom", "type": "translation_key", "default": "", "section": "Général"})


func _build_new_defaults() -> Dictionary:
	var defaults: Dictionary = super._build_new_defaults()
	if bool(page_config.get("hide_name", false)):
		defaults.erase("name")
	for field_variant in _fields:
		if field_variant is Dictionary and bool((field_variant as Dictionary).get("transient", false)):
			defaults.erase(str((field_variant as Dictionary).get("key", "")))
	return defaults


func _build_page() -> void:
	super._build_page()
	_install_content_browser()
	if bool(page_config.get("form_layout", content_type != "species")):
		_apply_form_first_layout()
	else:
		_strip_inline_inspector_hints()
	if content_type == "species" and _fields_box != null:
		var parent := _fields_box.get_parent()
		if parent != null:
			_feat_node_mode_box = Ui.vbox(8)
			_feat_node_mode_box.name = "FeatNodeModeBox"
			_feat_node_mode_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_feat_node_mode_box.visible = false
			parent.add_child(_feat_node_mode_box)
			parent.move_child(_feat_node_mode_box, _fields_box.get_index())


func _apply_form_first_layout() -> void:
	_form_layout = true
	if _center_box == null or _right_panel == null:
		return
	for index in range(_center_box.get_child_count() - 1, -1, -1):
		var child := _center_box.get_child(index)
		if child == _document_bar:
			continue
		_center_box.remove_child(child)
		child.queue_free()
	_preview_host = null
	if _right_panel.get_child_count() == 0:
		return
	var right_scroll := _right_panel.get_child(0)
	if not (right_scroll is ScrollContainer):
		return
	var right_box := (right_scroll as ScrollContainer).get_child(0)
	if right_box == null:
		return
	# The old inspector header (PROPRIÉTÉS section label + divider; id and validation labels
	# were already moved to the entry header) is no longer needed in the full-width form.
	for child in right_box.get_children():
		if child == _fields_box:
			break
		right_box.remove_child(child)
		child.queue_free()
	(right_scroll as ScrollContainer).remove_child(right_box)
	_right_panel.remove_child(right_scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := Ui.hbox(0)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left_spacer := Control.new()
	left_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left_spacer)
	var right_box_control: Control = right_box
	right_box_control.custom_minimum_size.x = int(page_config.get("form_width", 940))
	right_box_control.size_flags_horizontal = Control.SIZE_FILL
	right_box_control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(right_box_control)
	var right_spacer := Control.new()
	right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right_spacer)
	margin.add_child(row)
	(right_scroll as ScrollContainer).add_child(margin)
	(right_scroll as ScrollContainer).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(right_scroll as ScrollContainer).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center_box.add_child(right_scroll)
	_right_panel.visible = false
	_form_scroll = right_scroll as ScrollContainer
	_restructure_form_into_sections()
	_build_section_nav_bar()


func _pretty_section(title: String) -> String:
	var lower := title.to_lower()
	if lower == "":
		return title
	return lower.substr(0, 1).to_upper() + lower.substr(1)


func _section_slug(title: String) -> String:
	return VoxelContentPack.slug(title, "section")


func _hint_indicator(hint_text: String) -> Label:
	var indicator := Ui.label("?", "MutedLabel")
	indicator.tooltip_text = hint_text
	indicator.mouse_filter = Control.MOUSE_FILTER_STOP
	indicator.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	indicator.custom_minimum_size = Vector2(14, 0)
	indicator.add_theme_color_override("font_color", Color("#38BDF8"))
	return indicator


func _compact_field_wrapper(wrapper: VBoxContainer, key: String) -> void:
	if key == "" or not _field_nodes.has(key):
		return
	var entry: Dictionary = _field_nodes[key]
	var field: Dictionary = entry.get("field", {})
	var field_type := str(entry.get("type", "string"))
	var control: Control = entry.get("node") as Control
	var old_children := wrapper.get_children()
	for child in old_children:
		wrapper.remove_child(child)
		if child != control:
			child.queue_free()
	wrapper.add_theme_constant_override("separation", 3)
	var hint_text := str(field.get("hint", "")).strip_edges()
	var label_text := str(field.get("label", key))
	if field_type == "bool":
		var bool_row := Ui.hbox(6)
		bool_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if control != null:
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if hint_text != "":
				control.tooltip_text = hint_text
			bool_row.add_child(control)
		if hint_text != "":
			bool_row.add_child(_hint_indicator(hint_text))
		wrapper.add_child(bool_row)
		return
	var full_width := ["list", "content_ref_list", "string_list", "team_picker", "feat_board", "effects", "auto_description", "localized", "flags"].has(field_type)
	if full_width:
		var header := Ui.hbox(4)
		header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var header_label := Ui.label(label_text, "MutedLabel")
		header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if hint_text != "":
			header_label.tooltip_text = hint_text
		header.add_child(header_label)
		if hint_text != "":
			header.add_child(_hint_indicator(hint_text))
		wrapper.add_child(header)
		entry["label_node"] = header_label
		if control != null:
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wrapper.add_child(control)
		return
	var row := Ui.hbox(10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label_col := Ui.hbox(4)
	label_col.custom_minimum_size.x = 150
	label_col.size_flags_horizontal = Control.SIZE_FILL
	label_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var label_node := Ui.label(label_text, "MutedLabel")
	label_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label_node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if hint_text != "":
		label_node.tooltip_text = hint_text
	label_col.add_child(label_node)
	if hint_text != "":
		label_col.add_child(_hint_indicator(hint_text))
	row.add_child(label_col)
	if control != null:
		control.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if field_type == "color" else Control.SIZE_EXPAND_FILL
		if field_type == "text":
			control.size_flags_vertical = Control.SIZE_EXPAND_FILL
		else:
			control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if hint_text != "":
			control.tooltip_text = hint_text
		row.add_child(control)
	wrapper.add_child(row)
	entry["label_node"] = label_node


func _restructure_form_into_sections() -> void:
	if _fields_box == null or _field_nodes.is_empty():
		return
	var wrapper_to_key: Dictionary = {}
	for key_variant in _field_nodes:
		var entry: Dictionary = _field_nodes[key_variant]
		if entry.has("wrapper"):
			wrapper_to_key[entry["wrapper"]] = str(key_variant)
	var children: Array = []
	for child in _fields_box.get_children():
		_fields_box.remove_child(child)
		children.append(child)
	var groups: Array = []
	var current: Dictionary = {}
	var default_title := str(page_config.get("default_section", "Général")).to_upper()
	for child in children:
		if child is Label and (child as Label).theme_type_variation == "SectionLabel":
			current = {"title": str((child as Label).text), "nodes": []}
			groups.append(current)
			(child as Node).queue_free()
			continue
		if current.is_empty():
			current = {"title": default_title, "nodes": []}
			groups.append(current)
		(current["nodes"] as Array).append(child)
	_fields_box.add_theme_constant_override("separation", 12)
	_section_cards.clear()
	_section_order.clear()
	_section_nav_buttons.clear()
	for group_variant in groups:
		var group: Dictionary = group_variant
		var title := str(group.get("title", default_title))
		var body := Ui.vbox(9)
		body.name = "SectionBody_%s" % _section_slug(title)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for node_variant in group.get("nodes", []):
			var node := node_variant as Control
			if node is VBoxContainer and wrapper_to_key.has(node):
				var key := str(wrapper_to_key[node])
				_compact_field_wrapper(node as VBoxContainer, key)
				_field_nodes[key]["section_title"] = title
			body.add_child(node)
		var card := PanelContainer.new()
		card.name = "SectionCard_%s" % _section_slug(title)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fields_box.add_child(card)
		var card_box := Ui.vbox(4)
		card.add_child(card_box)
		var header := Button.new()
		header.name = "SectionHeader_%s" % _section_slug(title)
		header.theme_type_variation = "GhostButton"
		header.focus_mode = Control.FOCUS_NONE
		header.toggle_mode = true
		header.button_pressed = true
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.custom_minimum_size.y = 30
		header.text = "▾  %s" % title
		header.tooltip_text = "Replier ou déplier la section"
		card_box.add_child(header)
		card_box.add_child(body)
		header.toggled.connect(func(expanded: bool) -> void:
			_set_section_expanded(title, expanded)
		)
		_section_cards[title] = {
			"panel": card,
			"body": body,
			"header": header,
			"expanded": true,
		}
		_section_order.append(title)
	_apply_inline_field_layouts()


func _apply_inline_field_layouts() -> void:
	for key_variant in _field_nodes.keys():
		var entry: Dictionary = _field_nodes[key_variant]
		var field: Dictionary = entry.get("field", {})
		var inline_with := str(field.get("inline_with", ""))
		if inline_with != "" and _field_nodes.has(inline_with):
			_merge_inline_control(entry, _field_nodes[inline_with])
		var inline_pair := str(field.get("inline_pair", ""))
		if inline_pair != "" and _field_nodes.has(inline_pair):
			_merge_inline_pair(entry, _field_nodes[inline_pair])
		var inline_extra := str(field.get("inline_extra", ""))
		if inline_extra != "" and _field_nodes.has(inline_extra):
			_merge_inline_extra(entry, _field_nodes[inline_extra])
	_apply_hidden_when_rules()


## Moves a control (e.g. a bool checkbox) to the end of another field's compact row.
func _merge_inline_control(entry: Dictionary, anchor_entry: Dictionary) -> void:
	var control = entry.get("node")
	var anchor_wrapper = anchor_entry.get("wrapper")
	if not (control is Control) or not (anchor_wrapper is Control):
		return
	var anchor_wrapper_control := anchor_wrapper as Control
	if anchor_wrapper_control.get_child_count() == 0:
		return
	var anchor_row = anchor_wrapper_control.get_child(0)
	if not (anchor_row is HBoxContainer):
		return
	var source_wrapper = entry.get("wrapper")
	if control.get_parent() != null:
		control.get_parent().remove_child(control)
	(control as Control).size_flags_horizontal = Control.SIZE_SHRINK_END
	(control as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if source_wrapper is Control:
		var body = (source_wrapper as Control).get_parent()
		if body != null:
			body.remove_child(source_wrapper)
		(source_wrapper as Control).queue_free()
	(anchor_row as HBoxContainer).add_child(control)
	entry["wrapper"] = anchor_wrapper_control


## Merges two numeric fields into one row: "Label : [min] - [max]".
func _merge_inline_pair(entry: Dictionary, partner_entry: Dictionary) -> void:
	var control = entry.get("node")
	var partner_control = partner_entry.get("node")
	var wrapper = entry.get("wrapper")
	var partner_wrapper = partner_entry.get("wrapper")
	if not (control is Control) or not (partner_control is Control) or not (wrapper is VBoxContainer):
		return
	var wrapper_box := wrapper as VBoxContainer
	var body = wrapper_box.get_parent()
	if body == null or not (partner_wrapper is Control):
		return
	if control.get_parent() != null:
		control.get_parent().remove_child(control)
	if partner_control.get_parent() != null:
		partner_control.get_parent().remove_child(partner_control)
	for child in wrapper_box.get_children():
		wrapper_box.remove_child(child)
		child.queue_free()
	if (partner_wrapper as Control).get_parent() == body:
		body.remove_child(partner_wrapper)
	(partner_wrapper as Control).queue_free()
	var row := Ui.hbox(8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label_col := Ui.hbox(4)
	label_col.custom_minimum_size.x = 150
	label_col.size_flags_horizontal = Control.SIZE_FILL
	label_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label_node := Ui.label(str((entry.get("field", {}) as Dictionary).get("label", "")), "MutedLabel")
	label_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label_col.add_child(label_node)
	row.add_child(label_col)
	(control as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(control as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	var dash := Ui.muted("-")
	dash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dash)
	(partner_control as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(partner_control as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(partner_control)
	wrapper_box.add_child(row)
	entry["label_node"] = label_node
	entry["wrapper"] = wrapper_box
	partner_entry["wrapper"] = wrapper_box
	partner_entry["label_node"] = null


## Appends a secondary control to a field's compact row (e.g. "Zone d'effet : [combo]  Taille : [spin]").
func _merge_inline_extra(entry: Dictionary, extra_entry: Dictionary) -> void:
	var source_control = entry.get("node")
	var extra_control = extra_entry.get("node")
	var wrapper = entry.get("wrapper")
	var extra_wrapper = extra_entry.get("wrapper")
	if not (source_control is Control) or not (extra_control is Control) or not (wrapper is Control):
		return
	var wrapper_control := wrapper as Control
	if wrapper_control.get_child_count() == 0:
		return
	var row = wrapper_control.get_child(0)
	if not (row is HBoxContainer):
		return
	if extra_control.get_parent() != null:
		extra_control.get_parent().remove_child(extra_control)
	if extra_wrapper is Control:
		var body = (extra_wrapper as Control).get_parent()
		if body != null:
			body.remove_child(extra_wrapper)
		(extra_wrapper as Control).queue_free()
	var extra_box := Ui.hbox(6)
	extra_box.name = "InlineExtra_%s" % str((extra_entry.get("field", {}) as Dictionary).get("key", ""))
	extra_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	extra_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var extra_label := Ui.muted(str((extra_entry.get("field", {}) as Dictionary).get("label", "")))
	extra_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	extra_box.add_child(extra_label)
	(extra_control as Control).size_flags_horizontal = Control.SIZE_SHRINK_END
	(extra_control as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if extra_control is SpinBox:
		(extra_control as SpinBox).custom_minimum_size.x = 110
	extra_box.add_child(extra_control)
	(row as HBoxContainer).add_child(extra_box)
	extra_entry["wrapper"] = wrapper_control
	extra_entry["inline_extra_box"] = extra_box
	extra_entry["label_node"] = null
	if source_control is OptionButton:
		(source_control as OptionButton).item_selected.connect(func(_index: int) -> void:
			_apply_hidden_when_rules()
		)


func _apply_hidden_when_rules() -> void:
	var data := get_selected_data()
	for key_variant in _field_nodes.keys():
		var entry: Dictionary = _field_nodes[key_variant]
		var field: Dictionary = entry.get("field", {})
		var hidden_when = field.get("hidden_when", {})
		if not (hidden_when is Dictionary) or (hidden_when as Dictionary).is_empty():
			continue
		var ref_key := str((hidden_when as Dictionary).get("field", ""))
		var ref_entry: Dictionary = _field_nodes.get(ref_key, {})
		var ref_node = ref_entry.get("node")
		var current := ""
		if ref_node is OptionButton:
			current = VoxelCreatorUi.option_value(ref_node as OptionButton)
		elif ref_key == "kind":
			current = D.trait_kind(data) if not data.is_empty() else D.TRAIT_KIND_STATUS
		else:
			current = str(data.get(ref_key, "")) if not data.is_empty() else ""
		var should_show := current != str((hidden_when as Dictionary).get("value", ""))
		var extra_box = entry.get("inline_extra_box")
		if extra_box is CanvasItem:
			(extra_box as CanvasItem).visible = should_show
		else:
			var wrapper = entry.get("wrapper")
			if wrapper is CanvasItem:
				(wrapper as CanvasItem).visible = should_show
	for title_variant in _section_order:
		var title := str(title_variant)
		if not _section_cards.has(title):
			continue
		var any_visible := false
		for key_variant in _field_nodes.keys():
			var entry: Dictionary = _field_nodes[key_variant]
			if str(entry.get("section_title", "")) != title:
				continue
			var wrapper = entry.get("wrapper")
			if wrapper is CanvasItem and (wrapper as CanvasItem).visible:
				any_visible = true
				break
		var card = _section_cards[title].get("panel")
		if card is CanvasItem:
			(card as CanvasItem).visible = any_visible
		if _section_nav_buttons.has(title):
			(_section_nav_buttons[title] as Control).visible = any_visible


func _set_section_expanded(title: String, expanded: bool) -> void:
	if not _section_cards.has(title):
		return
	var data: Dictionary = _section_cards[title]
	var header: Button = data["header"]
	var body: VBoxContainer = data["body"]
	if header.button_pressed != expanded:
		header.set_pressed_no_signal(expanded)
	body.visible = expanded
	header.text = ("▾  " if expanded else "▸  ") + title
	data["expanded"] = expanded


func _scroll_to_section(title: String) -> void:
	if not _section_cards.has(title):
		return
	_set_section_expanded(title, true)
	call_deferred("_apply_scroll_to_section", title)


func _apply_scroll_to_section(title: String) -> void:
	if _form_scroll == null or not _section_cards.has(title):
		return
	var card: Control = _section_cards[title]["panel"]
	var delta := int(card.get_global_rect().position.y - _form_scroll.get_global_rect().position.y)
	_form_scroll.scroll_vertical = maxi(0, _form_scroll.scroll_vertical + delta - 8)


func _toggle_all_sections() -> void:
	var any_expanded := false
	for title in _section_order:
		if bool(_section_cards[title].get("expanded", true)):
			any_expanded = true
			break
	var expand := not any_expanded
	for title in _section_order:
		_set_section_expanded(title, expand)
	if _section_nav_bar != null:
		var toggle := _section_nav_bar.find_child("SectionToggleAll", true, false) as Button
		if toggle != null:
			toggle.text = "Tout replier" if expand else "Tout déplier"


func _build_section_nav_bar() -> void:
	if _section_order.is_empty() or _center_box == null:
		return
	_section_nav_bar = PanelContainer.new()
	_section_nav_bar.name = "SectionNavBar"
	_section_nav_bar.theme_type_variation = "PageBar"
	_section_nav_bar.custom_minimum_size.y = 42
	var nav_row := Ui.hbox(6)
	_section_nav_bar.add_child(nav_row)
	var nav_scroll := ScrollContainer.new()
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	nav_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_scroll.custom_minimum_size.y = 32
	nav_row.add_child(nav_scroll)
	var buttons_row := Ui.hbox(4)
	nav_scroll.add_child(buttons_row)
	for title_variant in _section_order:
		var title := str(title_variant)
		var button := Ui.button(_pretty_section(title), false, false, true)
		button.name = "SectionNav_%s" % _section_slug(title)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.tooltip_text = "Aller à la section %s" % _pretty_section(title)
		button.pressed.connect(func() -> void:
			_scroll_to_section(title)
		)
		buttons_row.add_child(button)
		_section_nav_buttons[title] = button
	var toggle := Ui.button("Tout replier", false, false, true)
	toggle.name = "SectionToggleAll"
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggle.tooltip_text = "Replier ou déplier toutes les sections"
	toggle.pressed.connect(_toggle_all_sections)
	nav_row.add_child(toggle)
	var scroll_index := _form_scroll.get_index()
	_center_box.add_child(_section_nav_bar)
	_center_box.move_child(_section_nav_bar, scroll_index)


func _expand_field_section(key: String) -> void:
	var entry: Dictionary = _field_nodes.get(key, {})
	var wrapper = entry.get("wrapper")
	if wrapper == null:
		return
	for title_variant in _section_cards:
		var body = _section_cards[title_variant].get("body")
		if body != null and (body == wrapper or (body as Node).is_ancestor_of(wrapper as Node)):
			_set_section_expanded(str(title_variant), true)
			return


func _inspector_scroll() -> ScrollContainer:
	if _form_scroll != null and is_instance_valid(_form_scroll):
		return _form_scroll
	if _right_panel != null and _right_panel.get_child_count() > 0 and _right_panel.get_child(0) is ScrollContainer:
		return _right_panel.get_child(0) as ScrollContainer
	return null


func _auto_description_for(data: Dictionary, locale: String = "") -> String:
	var code := locale if locale != "" else _description_locale
	var status_labels: Dictionary = D.localized_status_labels(pack) if pack != null else {}
	return D.render_description(data, code, true, {}, pack.translations if pack != null else null, status_labels)


func _refresh_auto_description_all_entries() -> void:
	_refresh_all_auto_descriptions()


func _refresh_auto_description(entry: Dictionary) -> void:
	var custom: Dictionary = entry.get("custom", {})
	var label: Label = custom.get("label")
	if label == null:
		return
	var data := get_selected_data()
	label.text = _auto_description_for(data) if not data.is_empty() else "—"


func _refresh_all_auto_descriptions() -> void:
	var entry: Dictionary = _field_nodes.get("description", {})
	if not entry.is_empty() and str(entry.get("type", "")) == "auto_description":
		_refresh_auto_description(entry)


func set_auto_description_locale(locale: String) -> bool:
	var code := D.I18n.normalize_locale(locale)
	if not D.I18n.LOCALES.has(code):
		return false
	_description_locale = code
	var entry: Dictionary = _field_nodes.get("description", {})
	if not entry.is_empty():
		var custom: Dictionary = entry.get("custom", {})
		var option: OptionButton = custom.get("locale_option")
		if option != null:
			VoxelCreatorUi.option_select(option, code)
		_refresh_auto_description(entry)
	return true


func _refresh_props() -> void:
	super._refresh_props()
	if content_type == D.TYPE_STATUS:
		_refresh_trait_kind_controls(_field_nodes.get("kind", {}))
		_apply_hidden_when_rules()
	_refresh_all_auto_descriptions()
	_sync_feat_inspector_mode()
	_refresh_entry_header()


func _refresh_validation() -> void:
	super._refresh_validation()
	_update_validation_chrome()
	if _browser_rows != null:
		_refresh_browser()


# ---------------------------------------------------------------------------
# Content browser (visible list + search), entry header and validation banner
# ---------------------------------------------------------------------------

func _install_content_browser() -> void:
	if _center_panel == null or _right_panel == null or _center_box == null:
		return
	var row := _center_panel.get_parent()
	if not (row is HBoxContainer):
		return
	_root_row = row as HBoxContainer
	_root_row.remove_child(_center_panel)
	_root_row.remove_child(_right_panel)
	_workspace_box = Ui.vbox(10)
	_workspace_box.name = "EntryWorkspace"
	_workspace_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_entry_header = _build_entry_header()
	_workspace_box.add_child(_entry_header)
	_error_banner_panel = PanelContainer.new()
	_error_banner_panel.name = "EntryErrorBanner"
	_error_banner_panel.visible = false
	_error_banner_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_error_banner = Ui.label("", "BodyLabel")
	_error_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_error_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_banner.add_theme_color_override("font_color", Color("#FCA5A5"))
	_error_banner_panel.add_child(_error_banner)
	_workspace_box.add_child(_error_banner_panel)
	_workspace_row = Ui.hbox(12)
	_workspace_row.name = "EntryWorkspaceRow"
	_workspace_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workspace_row.add_child(_center_panel)
	_workspace_row.add_child(_right_panel)
	_workspace_box.add_child(_workspace_row)
	_root_row.add_child(_workspace_box)
	_browser_panel = _build_content_browser()
	_root_row.add_child(_browser_panel)
	_root_row.move_child(_browser_panel, 0)
	# Move id + validation labels into the entry header and drop the old document bar.
	if _id_label != null:
		var id_parent := _id_label.get_parent()
		if id_parent != null:
			id_parent.remove_child(_id_label)
		_entry_meta_row.add_child(_id_label)
		_id_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_id_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_id_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _validation_label != null:
		var validation_parent := _validation_label.get_parent()
		if validation_parent != null:
			validation_parent.remove_child(_validation_label)
		_entry_meta_row.add_child(_validation_label)
		_validation_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_validation_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_validation_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _entry_meta_row != null:
		_entry_tag_label = Ui.label("", "MutedLabel")
		_entry_tag_label.name = "EntryTag"
		_entry_tag_label.add_theme_font_size_override("font_size", 12)
		_entry_tag_label.add_theme_color_override("font_color", Color("#7DD3FC"))
		_entry_tag_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_entry_tag_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_entry_tag_label.visible = false
		_entry_meta_row.add_child(_entry_tag_label)
	if _document_bar != null:
		if _document_bar.get_parent() != null:
			_document_bar.get_parent().remove_child(_document_bar)
		_document_bar.queue_free()
		_document_bar = null


func _strip_inline_inspector_hints() -> void:
	# Inspector-layout pages (Espèces) keep the generic label-above-control rows: move
	# visible hint paragraphs to control tooltips (no descriptive copy in the creator UI).
	for key_variant in _field_nodes:
		var entry: Dictionary = _field_nodes[key_variant]
		var field: Dictionary = entry.get("field", {})
		var hint_text := str(field.get("hint", "")).strip_edges()
		var control: Control = entry.get("node") as Control
		if control != null and hint_text != "":
			control.tooltip_text = hint_text
		var wrapper = entry.get("wrapper")
		if wrapper == null or hint_text == "":
			continue
		for child in (wrapper as Node).get_children():
			if child is Label and (child as Label).theme_type_variation == "MutedLabel" and (child as Label).text.strip_edges() == hint_text:
				(wrapper as Node).remove_child(child)
				child.queue_free()


func _build_entry_header() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "EntryHeader"
	panel.theme_type_variation = "PageBar"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 7)
	margin.add_theme_constant_override("margin_bottom", 7)
	panel.add_child(margin)
	var row := Ui.hbox(8)
	margin.add_child(row)
	_entry_toggle_button = Ui.button("☰", false, false, true)
	_entry_toggle_button.name = "EntryToggleList"
	_entry_toggle_button.custom_minimum_size = Vector2(34, 30)
	_entry_toggle_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_entry_toggle_button.tooltip_text = "Masquer la liste des contenus"
	_entry_toggle_button.pressed.connect(_toggle_content_browser)
	row.add_child(_entry_toggle_button)
	var title_col := Ui.vbox(1)
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title_col)
	_entry_title_label = Ui.label("", "BoldLabel")
	_entry_title_label.name = "EntryTitle"
	_entry_title_label.add_theme_font_size_override("font_size", 15)
	_entry_title_label.clip_text = true
	_entry_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_col.add_child(_entry_title_label)
	_entry_meta_row = Ui.hbox(10)
	_entry_meta_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_child(_entry_meta_row)
	_entry_position_label = Ui.muted("")
	_entry_position_label.name = "EntryPosition"
	_entry_position_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_entry_position_label)
	_entry_prev_button = _make_header_button("EntryPrev", "‹", "Entrée précédente dans la liste", func() -> void: _browser_step(-1), 32)
	row.add_child(_entry_prev_button)
	_entry_next_button = _make_header_button("EntryNext", "›", "Entrée suivante dans la liste", func() -> void: _browser_step(1), 32)
	row.add_child(_entry_next_button)
	row.add_child(VSeparator.new())
	_entry_new_button = _make_header_icon_button("EntryNew", "new", "Nouvelle entrée")
	_entry_new_button.pressed.connect(_on_new)
	row.add_child(_entry_new_button)
	_entry_duplicate_button = _make_header_icon_button("EntryDuplicate", "duplicate", "Dupliquer l'entrée sélectionnée")
	_entry_duplicate_button.pressed.connect(_on_duplicate)
	row.add_child(_entry_duplicate_button)
	_entry_delete_button = _make_header_icon_button("EntryDelete", "delete", "Supprimer l'entrée sélectionnée")
	_entry_delete_button.theme_type_variation = "DangerButton"
	_entry_delete_button.pressed.connect(_on_delete)
	row.add_child(_entry_delete_button)
	return panel


func _make_header_button(node_name: String, text: String, tooltip: String, callback: Callable, width: int = 34) -> Button:
	var button := Ui.button(text, false, false, true)
	button.name = node_name
	button.custom_minimum_size = Vector2(width, 30)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.tooltip_text = tooltip
	button.pressed.connect(callback)
	return button


func _make_header_icon_button(node_name: String, icon_name: String, tooltip: String) -> Button:
	var button := Ui.button("")
	button.name = node_name
	button.custom_minimum_size = Vector2(34, 30)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Icons.apply_icon(button, icon_name, tooltip, 18)
	return button


func _build_content_browser() -> PanelContainer:
	var panel := Ui.panel()
	panel.name = "ContentBrowser"
	panel.custom_minimum_size.x = 264
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := Ui.vbox(8)
	panel.add_child(box)
	var head := Ui.hbox(6)
	var title := Ui.section("CONTENUS")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_browser_count_badge = Ui.badge("0", Color("#38BDF8"))
	_browser_count_badge.name = "ContentCount"
	head.add_child(_browser_count_badge)
	box.add_child(head)
	_browser_search = Ui.line_edit("", "Rechercher (nom ou id)…")
	_browser_search.name = "ContentSearch"
	_browser_search.clear_button_enabled = true
	_browser_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser_search.text_changed.connect(_on_browser_search_changed)
	box.add_child(_browser_search)
	_browser_scroll = ScrollContainer.new()
	_browser_scroll.name = "ContentListScroll"
	_browser_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_browser_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_browser_scroll)
	_browser_rows = Ui.vbox(4)
	_browser_rows.name = "ContentList"
	_browser_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser_scroll.add_child(_browser_rows)
	_browser_new_button = Ui.button("+ Nouveau")
	_browser_new_button.name = "BrowserNew"
	_browser_new_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser_new_button.tooltip_text = "Créer une nouvelle entrée"
	_browser_new_button.pressed.connect(_on_new)
	box.add_child(_browser_new_button)
	return panel


func _display_name(id: String, data: Dictionary) -> String:
	return D.display_name(data, id, "fr", pack.translations if pack != null else null)


func _browser_visible_ids() -> Array:
	var ids: Array = []
	if pack == null or not pack.has_content_type(content_type):
		return ids
	var defs: Dictionary = pack.get_content_defs(content_type)
	var query := _browser_query.strip_edges().to_lower()
	for id_variant in defs.keys():
		if not (defs[id_variant] is Dictionary):
			continue
		var id := str(id_variant)
		if query != "":
			var data: Dictionary = defs[id_variant]
			if not _display_name(id, data).to_lower().contains(query) and not id.to_lower().contains(query):
				continue
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var def_a = defs.get(a, {})
		var def_b = defs.get(b, {})
		var name_a := _display_name(a, def_a if def_a is Dictionary else {}).to_lower()
		var name_b := _display_name(b, def_b if def_b is Dictionary else {}).to_lower()
		if name_a != name_b:
			return name_a < name_b
		return a < b
	)
	return ids


func _refresh_browser() -> void:
	if _browser_rows == null or _browser_search == null or pack == null or not pack.has_content_type(content_type):
		return
	var defs: Dictionary = pack.get_content_defs(content_type)
	var ids := _browser_visible_ids()
	var signature := "%s|%s" % [_browser_query, "|".join(PackedStringArray(ids))]
	if signature != _browser_signature:
		_browser_signature = signature
		_browser_rebuild_rows(ids, defs)
	else:
		_browser_update_rows(ids, defs)
	var has_query := _browser_query.strip_edges() != ""
	_browser_count_badge.text = ("%d/%d" % [ids.size(), defs.size()]) if has_query else str(defs.size())
	_refresh_entry_header(ids)


func _browser_rebuild_rows(ids: Array, defs: Dictionary) -> void:
	var saved_scroll := _browser_scroll.scroll_vertical if _browser_scroll != null else 0
	Ui.clear(_browser_rows)
	_entry_rows.clear()
	for id_variant in ids:
		var id := str(id_variant)
		var data = defs.get(id, {})
		_browser_rows.add_child(_build_entry_row(id, data if data is Dictionary else {}))
	if ids.is_empty():
		var message := "Aucun contenu." if _browser_query.strip_edges() == "" else "Aucun résultat pour « %s »." % _browser_query.strip_edges()
		_browser_rows.add_child(Ui.wrapped_muted(message))
	if _browser_scroll != null:
		_browser_scroll.set_deferred("scroll_vertical", saved_scroll)


func _browser_update_rows(ids: Array, defs: Dictionary) -> void:
	for id_variant in ids:
		var id := str(id_variant)
		var data = defs.get(id, {})
		_style_entry_row(id, data if data is Dictionary else {})


func _build_entry_row(id: String, data: Dictionary) -> Button:
	var row := Button.new()
	row.name = "EntryRow_%s" % id
	row.theme_type_variation = "ListButton"
	row.toggle_mode = true
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size.y = 44
	row.clip_contents = true
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.pressed.connect(_on_browser_entry_pressed.bind(id))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(margin)
	var line := Ui.hbox(6)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(line)
	var texts := Ui.vbox(0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(texts)
	var name_label := Ui.label(_display_name(id, data), "BodyLabel")
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(name_label)
	var id_label := Ui.label(id, "MutedLabel")
	id_label.add_theme_font_size_override("font_size", 10)
	id_label.clip_text = true
	id_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	id_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(id_label)
	var badge := Ui.label("", "MutedLabel")
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(badge)
	_entry_rows[id] = {"button": row, "name_label": name_label, "badge": badge}
	_style_entry_row(id, data)
	return row


func _style_entry_row(id: String, data: Dictionary) -> void:
	if not _entry_rows.has(id):
		return
	var row_data: Dictionary = _entry_rows[id]
	var button: Button = row_data["button"]
	button.set_pressed_no_signal(id == _selected_id)
	var name_label: Label = row_data["name_label"]
	name_label.text = _display_name(id, data)
	var badge: Label = row_data["badge"]
	var errors: Array = []
	if pack != null and pack.has_content_type(content_type):
		errors = pack.validate_content_entry(content_type, id)
	if errors.is_empty():
		badge.text = "✓"
		badge.add_theme_color_override("font_color", Color("#34D399"))
		button.tooltip_text = "%s (%s)" % [_display_name(id, data), id]
	else:
		badge.text = "⚠"
		badge.add_theme_color_override("font_color", Color("#F87171"))
		button.tooltip_text = "%s (%s) — %d erreur(s) :
%s" % [_display_name(id, data), id, errors.size(), "
".join(errors.slice(0, 6))]


func _refresh_entry_header(ids: Array = []) -> void:
	if _entry_title_label == null:
		return
	var defs: Dictionary = pack.get_content_defs(content_type) if (pack != null and pack.has_content_type(content_type)) else {}
	var has_selection := _selected_id != "" and defs.has(_selected_id) and defs[_selected_id] is Dictionary
	var data: Dictionary = defs.get(_selected_id, {}) if has_selection else {}
	_entry_title_label.text = _display_name(_selected_id, data) if has_selection else "Aucune entrée"
	_entry_title_label.tooltip_text = ("%s (%s)" % [_display_name(_selected_id, data), _selected_id]) if has_selection else ""
	if _entry_tag_label != null:
		var header_tag := str(page_config.get("header_tag", ""))
		if content_type == D.TYPE_STATUS and has_selection:
			header_tag = "Passif" if D.trait_kind(data) == D.TRAIT_KIND_PASSIVE else "Statut"
		_entry_tag_label.text = header_tag
		_entry_tag_label.visible = has_selection and header_tag != ""
	if ids.is_empty() and has_selection:
		ids = _browser_visible_ids()
	var index := ids.find(_selected_id) if has_selection else -1
	_entry_position_label.text = ("%d / %d" % [index + 1, ids.size()]) if index >= 0 else ""
	if _entry_prev_button != null:
		_entry_prev_button.disabled = ids.size() <= 1
	if _entry_next_button != null:
		_entry_next_button.disabled = ids.size() <= 1
	if _entry_new_button != null:
		_entry_new_button.disabled = pack == null
	if _entry_duplicate_button != null:
		_entry_duplicate_button.disabled = not has_selection
	if _entry_delete_button != null:
		_entry_delete_button.disabled = not has_selection
	if _browser_new_button != null:
		_browser_new_button.disabled = pack == null


func _update_validation_chrome() -> void:
	if _validation_label == null:
		return
	var errors: Array = []
	if pack != null and _selected_id != "" and pack.has_content_type(content_type):
		errors = pack.validate_content_entry(content_type, _selected_id)
	if errors.is_empty():
		_validation_label.text = "✓ Valide"
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
		_validation_label.tooltip_text = "Aucune erreur de validation."
	else:
		_validation_label.text = "⚠ %d erreur(s)" % errors.size()
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))
		_validation_label.tooltip_text = "
".join(errors)
	if _error_banner_panel == null or _error_banner == null:
		return
	_error_banner_panel.visible = not errors.is_empty()
	if errors.is_empty():
		_error_banner.text = ""
		return
	var lines: Array = []
	for error in errors.slice(0, 8):
		lines.append("• %s" % str(error))
	if errors.size() > 8:
		lines.append("… et %d autre(s) erreur(s)." % (errors.size() - 8))
	_error_banner.text = "
".join(lines)


func _on_browser_search_changed(text: String) -> void:
	_browser_query = text
	_refresh_browser()


func _on_browser_entry_pressed(id: String) -> void:
	select_entry(id)


func _reset_browser_filter() -> void:
	if _browser_query == "" and (_browser_search == null or _browser_search.text == ""):
		return
	_browser_query = ""
	if _browser_search != null:
		_browser_search.text = ""


func _commit_translation_key(key: String, text: String) -> void:
	if _updating:
		return
	var clean := text.strip_edges()
	_store_field_value(key, clean, false)
	VayloraTranslations.ensure_key(pack, clean)
	var entry: Dictionary = _field_nodes.get(key, {})
	var edit: LineEdit = (entry.get("custom", {}) as Dictionary).get("edit")
	if edit != null and edit.text != clean:
		_updating = true
		edit.text = clean
		_updating = false
	_refresh_validation()


func _auto_assign_entry_keys(id: String, previous_id: String = "") -> void:
	if pack == null or id == "":
		return
	var data := pack.get_content_def(content_type, id)
	if data.is_empty():
		return
	var new_name_key := VayloraTranslations.auto_key(content_type, id, "name")
	var old_data: Dictionary = pack.get_content_def(content_type, previous_id) if previous_id != "" and previous_id != id else {}
	var keys_to_ensure: Array = []
	if previous_id != "" and previous_id != id:
		_copy_translation(str(old_data.get("name_key", "")), new_name_key)
	data.erase("name")
	data["name_key"] = new_name_key
	keys_to_ensure.append(new_name_key)
	var has_description_field := false
	for field_variant in _fields:
		if field_variant is Dictionary and str((field_variant as Dictionary).get("key", "")) == "description_key":
			has_description_field = true
			break
	if has_description_field:
		var new_desc_key := VayloraTranslations.auto_key(content_type, id, "description")
		if previous_id != "" and previous_id != id:
			_copy_translation(str(old_data.get("description_key", "")), new_desc_key)
		data["description_key"] = new_desc_key
		keys_to_ensure.append(new_desc_key)
	# Kind-specific default translation keys for new/duplicated entries.
	if content_type == D.TYPE_SPECIES:
		if not VayloraTranslations.looks_like_key(str(data.get("base_form_key", ""))):
			data["base_form_key"] = "content.species.%s.base_form" % id
			keys_to_ensure.append(str(data["base_form_key"]))
		for node_variant in data.get("feat_nodes", []):
			if not (node_variant is Dictionary):
				continue
			var node: Dictionary = node_variant
			var nid := str(node.get("id", ""))
			if nid == "":
				continue
			if not VayloraTranslations.looks_like_key(str(node.get("name_key", ""))):
				node["name_key"] = "content.species.%s.feat.%s.name" % [id, nid]
				keys_to_ensure.append(str(node["name_key"]))
			if not VayloraTranslations.looks_like_key(str(node.get("description_key", ""))):
				node["description_key"] = "content.species.%s.feat.%s.description" % [id, nid]
				keys_to_ensure.append(str(node["description_key"]))
		var capture_index := 0
		for condition_variant in data.get("capture_conditions", []):
			if condition_variant is Dictionary:
				var condition: Dictionary = condition_variant
				if not VayloraTranslations.looks_like_key(str(condition.get("description_key", ""))):
					condition["description_key"] = "content.species.%s.capture.%d.description" % [id, capture_index]
					keys_to_ensure.append(str(condition["description_key"]))
			capture_index += 1
	if content_type == D.TYPE_BIOME:
		for i in (data.get("strata", []) as Array).size():
			var layer = data["strata"][i]
			if layer is Dictionary and not VayloraTranslations.looks_like_key(str((layer as Dictionary).get("name_key", ""))):
				(layer as Dictionary)["name_key"] = "content.biome.%s.stratum.%d.name" % [id, i]
				keys_to_ensure.append(str((layer as Dictionary)["name_key"]))
		for sub_variant in data.get("sub_biomes", []):
			if not (sub_variant is Dictionary):
				continue
			var sub: Dictionary = sub_variant
			var sid := str(sub.get("id", "sub_biome"))
			if not VayloraTranslations.looks_like_key(str(sub.get("name_key", ""))):
				sub["name_key"] = "content.biome.%s.sub_biome.%s.name" % [id, sid]
				keys_to_ensure.append(str(sub["name_key"]))
			if not VayloraTranslations.looks_like_key(str(sub.get("description_key", ""))):
				sub["description_key"] = "content.biome.%s.sub_biome.%s.description" % [id, sid]
				keys_to_ensure.append(str(sub["description_key"]))
	if content_type == D.TYPE_ARENA and not VayloraTranslations.looks_like_key(str(data.get("badge_name_key", ""))):
		data["badge_name_key"] = "content.arena.%s.badge_name" % id
		keys_to_ensure.append(str(data["badge_name_key"]))
	if content_type == D.TYPE_ENCOUNTER and str(data.get("kind", "wild")) != "wild" and not VayloraTranslations.looks_like_key(str(data.get("trainer_name_key", ""))):
		data["trainer_name_key"] = "content.encounter.%s.trainer_name" % id
		keys_to_ensure.append(str(data["trainer_name_key"]))
	VayloraTranslations.ensure_keys(pack, keys_to_ensure)
	pack.invalidate()


func _copy_translation(old_key: String, new_key: String) -> void:
	if pack == null or pack.translations == null or old_key == "" or new_key == "" or old_key == new_key:
		return
	for locale in pack.translations.locale_ids():
		var text := pack.translations.get_text(old_key, str(locale))
		if text.strip_edges() != "":
			pack.translations.set_translation(new_key, str(locale), text)


func _on_new() -> void:
	_reset_browser_filter()
	super._on_new()
	if pack != null and _selected_id != "":
		_auto_assign_entry_keys(_selected_id)
		refresh()


func _on_duplicate() -> void:
	_reset_browser_filter()
	var previous_id := _selected_id
	super._on_duplicate()
	if pack != null and _selected_id != "" and _selected_id != previous_id:
		_auto_assign_entry_keys(_selected_id, previous_id)
		refresh()


func _browser_step(delta: int) -> void:
	var ids := _browser_visible_ids()
	if ids.is_empty():
		return
	var index := ids.find(_selected_id)
	var next_index := 0 if index < 0 else posmod(index + delta, ids.size())
	select_entry(str(ids[next_index]))


func _toggle_content_browser() -> void:
	if _browser_panel == null:
		return
	_browser_panel.visible = not _browser_panel.visible
	if _entry_toggle_button != null:
		_entry_toggle_button.tooltip_text = "Masquer la liste des contenus" if _browser_panel.visible else "Afficher la liste des contenus"


# ---------------------------------------------------------------------------
# Defaults / write / coerce overrides
# ---------------------------------------------------------------------------

func _default_for_field(field: Dictionary) -> Variant:
	var field_type := str(field.get("type", "string"))
	match field_type:
		"auto_description":
			return ""
		"content_ref_list", "string_list":
			var raw = field.get("default", [])
			return (raw as Array).duplicate(true) if raw is Array else []
		"list", "feat_board", "effects":
			var raw_list = field.get("default", [])
			return (raw_list as Array).duplicate(true) if raw_list is Array else []
		"team_picker":
			return _normalize_team_state(field.get("default", []), field)
		"prefab_ref":
			return str(field.get("default", ""))
		"localized":
			var localized: Dictionary = {}
			var raw_localized = field.get("default", {})
			for locale in D.I18n.LOCALES:
				localized[locale] = str((raw_localized as Dictionary).get(locale, "")) if raw_localized is Dictionary else ""
			return localized
		"flags":
			var flags: Dictionary = {}
			var raw_flags = field.get("default", {})
			for choice_variant in field.get("choices", []):
				var choice_id := str((choice_variant as Dictionary).get("id", "")) if choice_variant is Dictionary else str(choice_variant)
				flags[choice_id] = bool((raw_flags as Dictionary).get(choice_id, false)) if raw_flags is Dictionary else false
			return flags
		"trait_kind":
			return D.normalize_trait_kind(field.get("default", D.TRAIT_KIND_STATUS))
		"translation_key":
			return str(field.get("default", ""))
	return super._default_for_field(field)


func _build_field_control(key: String, field: Dictionary, entry: Dictionary) -> Control:
	var field_type := str(field.get("type", "string"))
	match field_type:
		"content_ref_list", "string_list", "list", "team_picker", "feat_board", "effects", "localized", "flags":
			var root := Ui.vbox(6)
			root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			entry["custom"] = {
				"type": field_type,
				"root": root,
				"state": _default_for_field(field),
			}
			return root
		"auto_description":
			var auto_box := Ui.vbox(4)
			auto_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var locale_row := Ui.hbox(6)
			var locale_spacer := Control.new()
			locale_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			locale_row.add_child(locale_spacer)
			locale_row.add_child(Ui.muted("Langue"))
			var locale_option := OptionButton.new()
			locale_option.name = "AutoDescriptionLocale"
			locale_option.focus_mode = Control.FOCUS_NONE
			locale_option.custom_minimum_size.x = 136
			locale_option.tooltip_text = "Langue de la description automatique"
			for locale in D.I18n.LOCALES:
				locale_option.add_item(D.I18n.locale_label(locale))
				locale_option.set_item_metadata(locale_option.item_count - 1, locale)
			VoxelCreatorUi.option_select(locale_option, _description_locale)
			locale_option.item_selected.connect(func(_index: int) -> void:
				_description_locale = D.I18n.normalize_locale(VoxelCreatorUi.option_value(locale_option))
				_refresh_all_auto_descriptions()
			)
			locale_row.add_child(locale_option)
			auto_box.add_child(locale_row)
			var auto_panel := PanelContainer.new()
			auto_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			auto_box.add_child(auto_panel)
			var auto_label := Ui.label("", "BodyLabel")
			auto_label.name = "AutoDescription_%s" % key
			auto_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			auto_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			auto_panel.add_child(auto_label)
			entry["custom"] = {
				"type": "auto_description",
				"root": auto_box,
				"label": auto_label,
				"locale_option": locale_option,
			}
			return auto_box
		"translation_key":
			var key_row := Ui.hbox(4)
			key_row.name = "TranslationKeyRow_%s" % key
			key_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var key_edit := Ui.line_edit("", str(field.get("placeholder", "ex. content.ability.ember_spit.name")))
			key_edit.name = "TranslationKey_%s" % key
			key_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			key_edit.tooltip_text = "Clé de traduction (ajoutée automatiquement dans locales/fr.json et en.json)"
			key_edit.text_changed.connect(func(text: String) -> void:
				if _updating:
					return
				_store_field_value(key, text, false)
			)
			key_edit.text_submitted.connect(func(text: String) -> void:
				_commit_translation_key(key, text)
			)
			key_edit.focus_exited.connect(func() -> void:
				_commit_translation_key(key, key_edit.text)
			)
			key_row.add_child(key_edit)
			entry["custom"] = {"type": "translation_key", "root": key_row, "edit": key_edit}
			return key_row
		"trait_kind":
			var kind_row := Ui.hbox(6)
			kind_row.name = "TraitKindRow"
			kind_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var kind_option := _effect_option(D.TRAIT_KIND_CHOICES, D.TRAIT_KIND_STATUS, "TraitKindOption", func(value: String) -> void:
				if _updating:
					return
				set_field_value("kind", value)
			)
			kind_option.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			kind_option.custom_minimum_size.x = 150
			kind_row.add_child(kind_option)
			var duration_box := Ui.hbox(6)
			duration_box.name = "TraitDurationBox"
			duration_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var duration_label := Ui.muted("Durée :")
			duration_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			duration_box.add_child(duration_label)
			var duration_spin := Ui.spin(1.0, 20.0, 1.0, 2.0, 0)
			duration_spin.name = "TraitDuration"
			duration_spin.custom_minimum_size.x = 120
			duration_spin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			duration_spin.tooltip_text = "Durée du statut (entier en tours, décimal en secondes)"
			duration_box.add_child(duration_spin)
			var duration_unit_option := _effect_option(D.STATUS_DURATION_UNIT_CHOICES, "turns", "TraitDurationUnit", func(value: String) -> void:
				if _updating:
					return
				_store_field_value("duration_unit", value, true)
			)
			duration_unit_option.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			duration_unit_option.custom_minimum_size.x = 120
			duration_box.add_child(duration_unit_option)
			kind_row.add_child(duration_box)
			entry["custom"] = {
				"type": "trait_kind",
				"root": kind_row,
				"kind_option": kind_option,
				"duration_box": duration_box,
				"duration_spin": duration_spin,
				"duration_unit_option": duration_unit_option,
			}
			duration_spin.value_changed.connect(func(value: float) -> void:
				if _updating:
					return
				_store_field_value("default_duration", value, true)
			)
			return kind_row
		"prefab_ref":
			var prefab_row := Ui.hbox(4)
			prefab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var prefab_option := OptionButton.new()
			prefab_option.focus_mode = Control.FOCUS_NONE
			prefab_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prefab_option.name = "PrefabOption_%s" % key
			prefab_row.add_child(prefab_option)
			var refresh_button := Ui.button("", false, false, true)
			refresh_button.custom_minimum_size = Vector2(32, 30)
			refresh_button.name = "RefreshPrefab_%s" % key
			Icons.apply_icon(refresh_button, "open", "Actualiser la liste des prefabs", 16)
			prefab_row.add_child(refresh_button)
			var create_button: Button = null
			if bool(field.get("allow_create", false)):
				create_button = Ui.button("", false, false, true)
				create_button.custom_minimum_size = Vector2(32, 30)
				create_button.name = "CreatePrefab_%s" % key
				Icons.apply_icon(create_button, "new", "Créer ce prefab dans le Studio", 16)
				prefab_row.add_child(create_button)
			entry["custom"] = {
				"type": "prefab_ref",
				"root": prefab_row,
				"option": prefab_option,
				"refresh": refresh_button,
				"create": create_button,
			}
			prefab_option.item_selected.connect(func(_choice: int) -> void:
				_store_field_value(key, VoxelCreatorUi.option_value(prefab_option), false)
			)
			refresh_button.pressed.connect(func() -> void:
				var data := get_selected_data()
				_populate_prefab_option(entry, str(data.get(key, "")))
				refresh_preview()
			)
			if create_button != null:
				create_button.pressed.connect(func() -> void:
					var prefix := str(field.get("new_prefab_prefix", "prefab_"))
					var suffix := _selected_id if _selected_id != "" else "nouveau"
					var suggested := VoxelContentPack.slug(prefix + suffix, "prefab")
					if VayloraCreator.request_new_prefab(suggested):
						notify_changed("Prefab « %s » créé — construisez-le puis enregistrez-le, revenez ici et actualisez la liste." % suggested, true)
				)
			return prefab_row
	return super._build_field_control(key, field, entry)


func _write_control(entry: Dictionary, value: Variant) -> void:
	var field: Dictionary = entry.get("field", {})
	var field_type := str(field.get("type", "string"))
	if not CUSTOM_FIELD_TYPES.has(field_type):
		super._write_control(entry, value)
		_apply_hidden_when_rules()
		return
	if not entry.has("custom"):
		return
	if field_type == "prefab_ref":
		_populate_prefab_option(entry, str(value) if value != null else "")
		return
	if field_type == "auto_description":
		_refresh_auto_description(entry)
		return
	if field_type == "trait_kind":
		_refresh_trait_kind_controls(entry)
		_apply_hidden_when_rules()
		return
	if field_type == "translation_key":
		var key_edit: LineEdit = (entry.get("custom", {}) as Dictionary).get("edit")
		if key_edit != null:
			key_edit.text = str(value) if value != null else ""
		return
	if field_type == "localized" or field_type == "flags":
		entry["custom"]["state"] = _coerce_value(entry, value)
		_rebuild_custom(entry)
		return
	var state = value
	match field_type:
		"content_ref_list", "string_list":
			state = _normalize_string_array(value)
		"list", "feat_board", "effects":
			state = (value as Array).duplicate(true) if value is Array else []
		"team_picker":
			state = _normalize_team_state(value, field)
	entry["custom"]["state"] = state
	_rebuild_custom(entry)


func _set_control_enabled(entry: Dictionary, enabled: bool) -> void:
	var field: Dictionary = entry.get("field", {})
	var field_type := str(field.get("type", "string"))
	if not CUSTOM_FIELD_TYPES.has(field_type):
		super._set_control_enabled(entry, enabled)
		return
	if field_type == "auto_description":
		return
	if not entry.has("custom"):
		return
	var root: Control = entry["custom"].get("root")
	if root != null and not enabled:
		# Rebuilding controls already applies each widget's intentional disabled state
		# (add buttons at max items, up/down at bounds...). Only the no-selection state
		# needs to disable every control recursively.
		_set_enabled_recursive(root, false)


func _coerce_value(entry: Dictionary, value: Variant) -> Variant:
	var field: Dictionary = entry.get("field", {})
	var field_type := str(field.get("type", "string"))
	match field_type:
		"content_ref_list", "string_list":
			return _normalize_string_array(value)
		"list", "feat_board", "effects":
			return (value as Array).duplicate(true) if value is Array else []
		"team_picker":
			return _normalize_team_state(value, field)
		"prefab_ref":
			return str(value).strip_edges() if value != null else ""
		"auto_description":
			return str(value) if value != null else ""
		"trait_kind":
			return D.normalize_trait_kind(value)
		"translation_key":
			return str(value).strip_edges() if value != null else ""
		"localized":
			var localized: Dictionary = {}
			for locale in D.I18n.LOCALES:
				localized[locale] = str((value as Dictionary).get(locale, "")) if value is Dictionary else ""
			return localized
		"flags":
			var flags: Dictionary = {}
			for choice_variant in field.get("choices", []):
				var choice_id := str((choice_variant as Dictionary).get("id", "")) if choice_variant is Dictionary else str(choice_variant)
				flags[choice_id] = bool((value as Dictionary).get(choice_id, false)) if value is Dictionary else false
			return flags
	return super._coerce_value(entry, value)


# ---------------------------------------------------------------------------
# Custom field rebuild dispatcher
# ---------------------------------------------------------------------------

func _refresh_trait_kind_controls(entry: Dictionary) -> void:
	var custom: Dictionary = entry.get("custom", {})
	if str(custom.get("type", "")) != "trait_kind":
		return
	var data := get_selected_data()
	var kind := D.trait_kind(data) if not data.is_empty() else D.TRAIT_KIND_STATUS
	var unit := D.normalize_duration_unit(data.get("duration_unit", "turns")) if not data.is_empty() else "turns"
	var duration_value := float(data.get("default_duration", 2)) if not data.is_empty() else 2.0
	var kind_option: OptionButton = custom.get("kind_option")
	var duration_box: Control = custom.get("duration_box")
	var duration_spin: SpinBox = custom.get("duration_spin")
	var duration_unit_option: OptionButton = custom.get("duration_unit_option")
	if kind_option == null or duration_box == null or duration_spin == null or duration_unit_option == null:
		return
	_updating = true
	VoxelCreatorUi.option_select(kind_option, kind)
	duration_box.visible = kind == D.TRAIT_KIND_STATUS
	VoxelCreatorUi.option_select(duration_unit_option, unit)
	_configure_duration_spin(duration_spin, unit, false)
	duration_spin.set_value_no_signal(duration_value)
	_updating = false


func set_field_value(key: String, value: Variant) -> bool:
	if content_type == D.TYPE_STATUS and (key == "kind" or key == "duration_unit" or key == "default_duration"):
		return _store_field_value(key, value, true)
	return super.set_field_value(key, value)


func _store_field_value(key: String, value: Variant, sync_control: bool) -> bool:
	if key == "description" and (content_type == D.TYPE_ABILITY or content_type == D.TYPE_STATUS):
		return false
	if content_type == D.TYPE_STATUS and key == "kind":
		var data := get_selected_data()
		if data.is_empty():
			return false
		var old_kind := D.trait_kind(data)
		var new_kind := D.normalize_trait_kind(value)
		data["kind"] = new_kind
		if new_kind == D.TRAIT_KIND_PASSIVE:
			data["duration_unit"] = D.DURATION_UNIT_INFINITE
			data["default_duration"] = 0
		elif old_kind != D.TRAIT_KIND_STATUS or not D.is_choice(D.STATUS_DURATION_UNIT_CHOICES, data.get("duration_unit", "")):
			data["duration_unit"] = "turns"
			data["default_duration"] = 2
		pack.invalidate()
		notify_changed("", true)
		_refresh_trait_kind_controls(_field_nodes.get("kind", {}))
		_refresh_all_auto_descriptions()
		_apply_hidden_when_rules()
		_refresh_validation()
		_refresh_entry_header()
		data_changed.emit(_selected_id, data)
		return true
	if content_type == D.TYPE_STATUS and (key == "duration_unit" or key == "default_duration"):
		var data := get_selected_data()
		if data.is_empty() or D.trait_kind(data) != D.TRAIT_KIND_STATUS:
			return false
		if key == "duration_unit":
			var new_unit := D.normalize_duration_unit(value)
			data["duration_unit"] = new_unit
			data["default_duration"] = _normalize_duration_value(data.get("default_duration", 2), new_unit)
		else:
			var unit := D.normalize_duration_unit(data.get("duration_unit", "turns"))
			data["default_duration"] = _normalize_duration_value(value, unit)
		pack.invalidate()
		notify_changed("", true)
		_refresh_trait_kind_controls(_field_nodes.get("kind", {}))
		_refresh_validation()
		data_changed.emit(_selected_id, data)
		return true
	var entry_for_key: Dictionary = _field_nodes.get(key, {})
	var is_translation_key := str(entry_for_key.get("field", {}).get("type", "")) == "translation_key"
	var stored := super._store_field_value(key, value, sync_control)
	if stored:
		var data := get_selected_data()
		if is_translation_key and sync_control:
			VayloraTranslations.ensure_key(pack, str(data.get(key, "")))
		if sync_control and not is_translation_key:
			var keys: Array = []
			_collect_translation_keys(data, keys)
			VayloraTranslations.ensure_keys(pack, keys)
		if key == "effects":
			_refresh_all_auto_descriptions()
	return stored


func _collect_translation_keys(value, keys: Array) -> void:
	if value is Dictionary:
		for key_variant in (value as Dictionary):
			var k := str(key_variant)
			var item = (value as Dictionary)[key_variant]
			if (k.ends_with("_key")) and item is String:
				var text := (item as String).strip_edges()
				if text != "" and VayloraTranslations.looks_like_key(text) and not keys.has(text):
					keys.append(text)
			elif item is Dictionary or item is Array:
				_collect_translation_keys(item, keys)
	elif value is Array:
		for item in value:
			if item is Dictionary or item is Array:
				_collect_translation_keys(item, keys)


func _rebuild_custom(entry: Dictionary) -> void:
	var custom: Dictionary = entry.get("custom", {})
	if custom.is_empty():
		return
	var root: VBoxContainer = custom.get("root")
	if root == null:
		return
	Ui.clear(root)
	match str(custom.get("type", "")):
		"content_ref_list":
			_populate_content_ref_list(entry, root)
		"string_list":
			_populate_string_list(entry, root)
		"list":
			_populate_list_editor(entry, root)
		"team_picker":
			_populate_team_picker(entry, root)
		"feat_board":
			_populate_feat_board_editor(entry, root)
		"effects":
			_populate_effects_editor(entry, root)
		"localized":
			_populate_localized_editor(entry, root)
		"flags":
			_populate_flags_editor(entry, root)


func _commit_custom(entry: Dictionary) -> void:
	var key := str((entry.get("field", {}) as Dictionary).get("key", ""))
	var custom: Dictionary = entry.get("custom", {})
	if custom.is_empty():
		return
	var state = custom.get("state")
	var snapshot = state.duplicate(true) if (state is Array or state is Dictionary) else state
	_store_field_value(key, snapshot, false)


func _normalize_string_array(value) -> Array:
	var result: Array = []
	if value is Array:
		for item in value:
			result.append(str(item).strip_edges())
	return result


func _normalize_team_state(value, field: Dictionary) -> Array:
	var count := maxi(1, int(field.get("count", D.TEAM_COUNT)))
	var source: Array = value if value is Array else []
	var result: Array = []
	for index in count:
		var creatures: Array = []
		if index < source.size() and source[index] is Dictionary:
			var raw_members = (source[index] as Dictionary).get("creatures", [])
			if raw_members is Array:
				for member in raw_members:
					creatures.append(str(member))
		result.append({"creatures": creatures})
	return result


# ---------------------------------------------------------------------------
# prefab_ref (lists Studio prefabs from VayloraDefs.prefab_dir)
# ---------------------------------------------------------------------------

func _populate_prefab_option(entry: Dictionary, current_value: String) -> void:
	var custom: Dictionary = entry.get("custom", {})
	var option: OptionButton = custom.get("option")
	if option == null:
		return
	_populate_prefab_choice_list(option, current_value)


func _populate_prefab_choice_list(option: OptionButton, current_value: String) -> void:
	option.clear()
	option.clip_text = true
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	option.add_item("(aucun)")
	option.set_item_metadata(0, "")
	var prefabs := PrefabStore.list_prefabs(D.prefab_dir)
	for prefab_variant in prefabs:
		if not (prefab_variant is Dictionary):
			continue
		var prefab: Dictionary = prefab_variant
		var prefab_id := str(prefab.get("id", ""))
		if prefab_id == "":
			continue
		var label := "%s (%s)" % [str(prefab.get("name", prefab_id)), prefab_id]
		option.add_item(label)
		option.set_item_tooltip(option.item_count - 1, "%d blocs · %d marqueurs" % [int(prefab.get("blocks", 0)), int(prefab.get("markers", 0))])
		option.set_item_metadata(option.item_count - 1, prefab_id)
	var wanted := current_value.strip_edges()
	VoxelCreatorUi.option_select(option, wanted)
	if wanted != "" and VoxelCreatorUi.option_value(option) != wanted:
		option.add_item("%s (introuvable)" % wanted)
		option.set_item_metadata(option.item_count - 1, wanted)
		VoxelCreatorUi.option_select(option, wanted)


# ---------------------------------------------------------------------------
# Effects list editor (attacks & passives)
# ---------------------------------------------------------------------------

func _default_effect(effect_type: String = "damage", timing: String = "on_hit", with_target: bool = false) -> Dictionary:
	var effect := {"timing": timing, "type": effect_type}
	match effect_type:
		"heal":
			effect.merge({"sources": [{"type": "flat", "value": 20}]}, true)
		"status", "remove_status":
			effect.merge({"status_id": "burn", "duration": 1, "duration_unit": "turns"}, true)
		"gauge":
			effect.merge({"seconds": 1.0, "percent": 0.0}, true)
		"shield":
			effect.merge({"sources": [{"type": "flat", "value": 20}], "duration": 2, "duration_unit": "turns"}, true)
		"buff":
			effect.merge({"stat": "force", "modifier": 1.0, "duration": 2, "duration_unit": "turns"}, true)
		"debuff":
			effect.merge({"stat": "defense", "modifier": -1.0, "duration": 2, "duration_unit": "turns"}, true)
		"push":
			effect["distance"] = 1
		"pull":
			effect["distance"] = 1
		"swap":
			pass
		_:
			effect.merge({"sources": [{"type": "flat", "value": 20}, {"type": "ratio", "value": 1.0, "stat": "force"}], "damage_type": "physical", "crit_allowed": true, "hits": 1}, true)
	if with_target:
		effect["target"] = "self"
	return effect


func _convert_effect(effect: Dictionary, new_type: String, with_target: bool = false) -> void:
	if str(effect.get("type", "")) == new_type:
		return
	var kept_timing := str(effect.get("timing", "on_hit"))
	if kept_timing == "":
		kept_timing = "on_hit"
	var kept_target := str(effect.get("target", "self"))
	if kept_target == "":
		kept_target = "self"
	effect.clear()
	var fresh := _default_effect(new_type, kept_timing, with_target)
	for key in fresh:
		effect[key] = fresh[key]
	if with_target:
		effect["target"] = kept_target


func _effect_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var row := Ui.hbox(4)
	parent.add_child(row)
	var label := Ui.muted(label_text)
	label.custom_minimum_size.x = 140
	row.add_child(label)
	return row


func _effect_option(choices: Array, current: String, control_name: String, on_selected: Callable) -> OptionButton:
	var option := OptionButton.new()
	option.name = control_name
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice_variant in choices:
		if choice_variant is Dictionary:
			option.add_item(str((choice_variant as Dictionary).get("label", "")))
			option.set_item_metadata(option.item_count - 1, str((choice_variant as Dictionary).get("id", "")))
		else:
			option.add_item(str(choice_variant))
			option.set_item_metadata(option.item_count - 1, str(choice_variant))
	VoxelCreatorUi.option_select(option, current)
	option.item_selected.connect(func(_index: int) -> void: on_selected.call(VoxelCreatorUi.option_value(option)))
	return option


func _populate_localized_editor(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Dictionary = entry["custom"]["state"]
	var multiline := bool(field.get("multiline", false))
	var key := str(field.get("key", "localized"))
	for locale in D.I18n.LOCALES:
		var row := Ui.hbox(6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var locale_label := Ui.muted(D.I18n.locale_label(locale))
		locale_label.custom_minimum_size.x = 64
		row.add_child(locale_label)
		if multiline:
			var edit := TextEdit.new()
			edit.custom_minimum_size = Vector2(0, 54)
			edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			edit.text = str(state.get(locale, ""))
			edit.name = "Localized_%s_%s" % [key, locale]
			edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			edit.text_changed.connect(func() -> void:
				var current: Dictionary = entry["custom"]["state"]
				current[locale] = edit.text
				_commit_custom(entry)
			)
			row.add_child(edit)
		else:
			var line := Ui.line_edit(str(state.get(locale, "")), "")
			line.name = "Localized_%s_%s" % [key, locale]
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.text_changed.connect(func(text: String) -> void:
				var current: Dictionary = entry["custom"]["state"]
				current[locale] = text
				_commit_custom(entry)
			)
			row.add_child(line)
		root.add_child(row)


func _populate_flags_editor(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Dictionary = entry["custom"]["state"]
	var key := str(field.get("key", "flags"))
	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 14)
	row.add_theme_constant_override("v_separation", 4)
	for choice_variant in field.get("choices", []):
		var flag_id := str((choice_variant as Dictionary).get("id", "")) if choice_variant is Dictionary else str(choice_variant)
		var flag_label := str((choice_variant as Dictionary).get("label", flag_id)) if choice_variant is Dictionary else str(choice_variant)
		var check := CheckBox.new()
		check.name = "Flag_%s_%s" % [key, flag_id]
		check.text = flag_label
		check.focus_mode = Control.FOCUS_NONE
		check.button_pressed = bool(state.get(flag_id, false))
		check.toggled.connect(func(value: bool) -> void:
			var current: Dictionary = entry["custom"]["state"]
			current[flag_id] = value
			_commit_custom(entry)
		)
		row.add_child(check)
	root.add_child(row)


func _configure_duration_spin(spin: SpinBox, unit: String, with_suffix: bool = true) -> void:
	if unit == "seconds":
		spin.min_value = 0.1
		spin.max_value = 999.0
		spin.step = 0.1
		spin.custom_arrow_step = 0.1
		spin.suffix = " s" if with_suffix else ""
		spin.get_line_edit().custom_minimum_size.x = 54
	else:
		spin.min_value = 1.0
		spin.max_value = 20.0
		spin.step = 1.0
		spin.custom_arrow_step = 1.0
		spin.suffix = " tours" if with_suffix else ""
		spin.get_line_edit().custom_minimum_size.x = 0


func _normalize_duration_value(value, unit: String) -> Variant:
	var numeric := float(value) if (value is int or value is float) else 1.0
	if unit == "seconds":
		return clampf(roundf(numeric * 10.0) / 10.0, 0.1, 999.0)
	return clampi(int(round(numeric)), 1, 20)


func _build_effect_duration_editor(card_box: VBoxContainer, effect: Dictionary, index: int, default_duration: float, entry: Dictionary) -> void:
	var unit := D.normalize_duration_unit(effect.get("duration_unit", "turns"))
	var duration_row := _effect_row(card_box, "Durée")
	var duration_spin := Ui.spin(1.0, 20.0, 1.0, float(effect.get("duration", default_duration)), 0)
	duration_spin.name = "EffectDuration_%d" % index
	duration_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_updating = true
	_configure_duration_spin(duration_spin, unit, false)
	duration_spin.set_value_no_signal(float(effect.get("duration", default_duration)))
	_updating = false
	duration_row.add_child(duration_spin)
	var unit_option := _effect_option(D.STATUS_DURATION_UNIT_CHOICES, unit, "EffectDurationUnit_%d" % index, func(value: String) -> void:
		var new_unit := D.normalize_duration_unit(value)
		var old_unit := D.normalize_duration_unit(effect.get("duration_unit", "turns"))
		effect["duration_unit"] = new_unit
		if new_unit != old_unit:
			var normalized = _normalize_duration_value(effect.get("duration", default_duration), new_unit)
			effect["duration"] = normalized
			_updating = true
			_configure_duration_spin(duration_spin, new_unit, false)
			duration_spin.set_value_no_signal(float(normalized))
			_updating = false
		_commit_custom(entry)
	)
	unit_option.size_flags_horizontal = Control.SIZE_SHRINK_END
	unit_option.custom_minimum_size.x = 116
	duration_row.add_child(unit_option)
	duration_spin.value_changed.connect(func(value: float) -> void:
		if _updating:
			return
		var active_unit := D.normalize_duration_unit(effect.get("duration_unit", "turns"))
		effect["duration_unit"] = active_unit
		effect["duration"] = _normalize_duration_value(value, active_unit)
		_commit_custom(entry)
	)


func _build_effect_sources_editor(parent: VBoxContainer, effect: Dictionary, effect_index: int, entry: Dictionary) -> void:
	if not (effect.get("sources") is Array):
		effect["sources"] = D.effect_sources(effect)
	var sources: Array = effect["sources"]
	if sources.is_empty():
		sources.append({"type": "flat", "value": 20})
	for source_index in sources.size():
		if not (sources[source_index] is Dictionary):
			sources[source_index] = {"type": "flat", "value": 20}
		var source: Dictionary = sources[source_index]
		var source_type := str(source.get("type", "flat"))
		if source_type != "flat" and source_type != "ratio":
			source_type = "flat"
		var source_row := Ui.hbox(4)
		parent.add_child(source_row)
		var type_option := _effect_option(D.EFFECT_SOURCE_TYPE_CHOICES, source_type, "EffectSourceType_%d_%d" % [effect_index, source_index], func(value: String) -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index >= current_effects.size() or not (current_effects[effect_index] is Dictionary):
				return
			var current_sources = (current_effects[effect_index] as Dictionary).get("sources", [])
			if not (current_sources is Array) or source_index >= (current_sources as Array).size():
				return
			var current_source = (current_sources as Array)[source_index]
			if not (current_source is Dictionary):
				return
			if str((current_source as Dictionary).get("type", "")) == value:
				return
			(current_source as Dictionary)["type"] = value
			if value == "flat":
				(current_source as Dictionary)["value"] = 20
				(current_source as Dictionary).erase("stat")
			else:
				(current_source as Dictionary)["value"] = 1.0
				var stat_choices: Array = D.choice_ids(D.RATIO_STAT_CHOICES)
				(current_source as Dictionary)["stat"] = str(stat_choices[0]) if not stat_choices.is_empty() else "force"
			_commit_custom(entry)
			_rebuild_custom(entry)
		)
		type_option.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		type_option.custom_minimum_size.x = 106
		source_row.add_child(type_option)
		if source_type == "flat":
			var flat_spin := Ui.spin(1.0, 9999.0, 1.0, float(source.get("value", 20)), 0)
			flat_spin.name = "EffectSourceValue_%d_%d" % [effect_index, source_index]
			flat_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flat_spin.value_changed.connect(func(value: float) -> void:
				var current_effects: Array = entry["custom"]["state"]
				if effect_index >= current_effects.size() or not (current_effects[effect_index] is Dictionary):
					return
				var current_sources = (current_effects[effect_index] as Dictionary).get("sources", [])
				if current_sources is Array and source_index < (current_sources as Array).size() and (current_sources as Array)[source_index] is Dictionary:
					((current_sources as Array)[source_index] as Dictionary)["value"] = int(round(value))
					_commit_custom(entry)
			)
			source_row.add_child(flat_spin)
		else:
			var ratio_spin := Ui.spin(0.0, 999.0, 0.1, float(source.get("value", 1.0)), 1)
			ratio_spin.name = "EffectSourceValue_%d_%d" % [effect_index, source_index]
			ratio_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ratio_spin.value_changed.connect(func(value: float) -> void:
				var current_effects: Array = entry["custom"]["state"]
				if effect_index >= current_effects.size() or not (current_effects[effect_index] is Dictionary):
					return
				var current_sources = (current_effects[effect_index] as Dictionary).get("sources", [])
				if current_sources is Array and source_index < (current_sources as Array).size() and (current_sources as Array)[source_index] is Dictionary:
					((current_sources as Array)[source_index] as Dictionary)["value"] = float(value)
					_commit_custom(entry)
			)
			source_row.add_child(ratio_spin)
			var stat_option := _effect_option(D.RATIO_STAT_CHOICES, str(source.get("stat", "force")), "EffectSourceStat_%d_%d" % [effect_index, source_index], func(value: String) -> void:
				var current_effects: Array = entry["custom"]["state"]
				if effect_index >= current_effects.size() or not (current_effects[effect_index] is Dictionary):
					return
				var current_sources = (current_effects[effect_index] as Dictionary).get("sources", [])
				if current_sources is Array and source_index < (current_sources as Array).size() and (current_sources as Array)[source_index] is Dictionary:
					((current_sources as Array)[source_index] as Dictionary)["stat"] = value
					_commit_custom(entry)
			)
			stat_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			source_row.add_child(stat_option)
		var remove_source := Ui.button("", false, true)
		remove_source.name = "EffectSourceRemove_%d_%d" % [effect_index, source_index]
		remove_source.custom_minimum_size = Vector2(28, 28)
		Icons.apply_icon(remove_source, "delete", "Retirer cette source", 15)
		remove_source.pressed.connect(func() -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index >= current_effects.size() or not (current_effects[effect_index] is Dictionary):
				return
			var current_sources = (current_effects[effect_index] as Dictionary).get("sources", [])
			if current_sources is Array and source_index < (current_sources as Array).size():
				(current_sources as Array).remove_at(source_index)
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		source_row.add_child(remove_source)
	var add_source_button := Ui.button("Ajouter une source", true, false, false)
	add_source_button.name = "EffectAddSource_%d" % effect_index
	add_source_button.disabled = sources.size() >= 8
	add_source_button.tooltip_text = "Ajouter une source de calcul" if sources.size() < 8 else "8 sources au maximum"
	add_source_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_source_button.custom_minimum_size = Vector2(200, 38)
	add_source_button.add_theme_font_size_override("font_size", 14)
	parent.add_child(add_source_button)
	add_source_button.pressed.connect(func() -> void:
		var current_effects: Array = entry["custom"]["state"]
		if effect_index >= current_effects.size() or not (current_effects[effect_index] is Dictionary):
			return
		var current_effect: Dictionary = current_effects[effect_index]
		if not (current_effect.get("sources") is Array):
			current_effect["sources"] = D.effect_sources(current_effect)
		var current_sources: Array = current_effect["sources"]
		if current_sources.size() >= 8:
			return
		var stat_choices: Array = D.choice_ids(D.RATIO_STAT_CHOICES)
		var used_stats: Array = []
		for source_variant in current_sources:
			if source_variant is Dictionary and str((source_variant as Dictionary).get("type", "")) == "ratio":
				used_stats.append(str((source_variant as Dictionary).get("stat", "")))
		var next_stat := str(stat_choices[0]) if not stat_choices.is_empty() else "force"
		for stat_id_variant in stat_choices:
			if not used_stats.has(str(stat_id_variant)):
				next_stat = str(stat_id_variant)
				break
		current_sources.append({"type": "ratio", "value": 0.5, "stat": next_stat})
		_commit_custom(entry)
		_rebuild_custom(entry)
	)

func _populate_effects_editor(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var default_timing := str(field.get("default_timing", "on_hit"))
	var with_target := bool(field.get("effect_target", false))
	var timing_choices = field.get("timing_choices", D.EFFECT_TIMING_CHOICES)
	if not (timing_choices is Array) or (timing_choices as Array).is_empty():
		timing_choices = D.EFFECT_TIMING_CHOICES
	var state: Array = entry["custom"]["state"]
	var normalized_sources := false
	for index in state.size():
		if not (state[index] is Dictionary):
			state[index] = _default_effect("damage", default_timing, with_target)
		elif not (state[index] as Dictionary).has("timing") or str((state[index] as Dictionary).get("timing", "")) == "":
			(state[index] as Dictionary)["timing"] = default_timing
		if with_target and state[index] is Dictionary:
			var target_value := str((state[index] as Dictionary).get("target", "self"))
			if target_value == "":
				target_value = "self"
			(state[index] as Dictionary)["target"] = target_value
		if state[index] is Dictionary and D.normalize_effect_sources_in_place(state[index]):
			normalized_sources = true
	if normalized_sources:
		_commit_custom(entry)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted("Aucun effet."))
	for index in state.size():
		var effect: Dictionary = state[index]
		var card := PanelContainer.new()
		var card_box := Ui.vbox(4)
		card.add_child(card_box)
		root.add_child(card)
		var effect_index := index
		var timing_row := _effect_row(card_box, "Moment d'application")
		timing_row.add_child(_effect_option(timing_choices, str(effect.get("timing", default_timing)), "EffectTiming_%d" % index, func(value: String) -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index < current_effects.size() and current_effects[effect_index] is Dictionary:
				(current_effects[effect_index] as Dictionary)["timing"] = value
				_commit_custom(entry)
		))
		if with_target:
			var target_row := _effect_row(card_box, "Cible de l'effet")
			target_row.add_child(_effect_option(D.PASSIVE_EFFECT_TARGET_CHOICES, str(effect.get("target", "self")), "EffectTarget_%d" % index, func(value: String) -> void:
				var current_effects: Array = entry["custom"]["state"]
				if effect_index < current_effects.size() and current_effects[effect_index] is Dictionary:
					(current_effects[effect_index] as Dictionary)["target"] = value
					_commit_custom(entry)
			))
		var header := Ui.hbox(4)
		card_box.add_child(header)
		var type_option := _effect_option(D.EFFECT_TYPE_CHOICES, str(effect.get("type", "damage")), "EffectType_%d" % index, func(new_type: String) -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index < current_effects.size() and current_effects[effect_index] is Dictionary:
				_convert_effect(current_effects[effect_index], new_type, with_target)
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		header.add_child(type_option)
		var move_up_button := Ui.button("↑", false, false, true)
		move_up_button.name = "EffectMoveUp_%d" % index
		move_up_button.custom_minimum_size = Vector2(28, 28)
		move_up_button.tooltip_text = "Monter l'effet"
		move_up_button.disabled = index <= 0
		move_up_button.pressed.connect(func() -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index > 0 and effect_index < current_effects.size():
				var previous = current_effects[effect_index - 1]
				current_effects[effect_index - 1] = current_effects[effect_index]
				current_effects[effect_index] = previous
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		header.add_child(move_up_button)
		var move_down_button := Ui.button("↓", false, false, true)
		move_down_button.name = "EffectMoveDown_%d" % index
		move_down_button.custom_minimum_size = Vector2(28, 28)
		move_down_button.tooltip_text = "Descendre l'effet"
		move_down_button.disabled = index >= state.size() - 1
		move_down_button.pressed.connect(func() -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index >= 0 and effect_index < current_effects.size() - 1:
				var next = current_effects[effect_index + 1]
				current_effects[effect_index + 1] = current_effects[effect_index]
				current_effects[effect_index] = next
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		header.add_child(move_down_button)
		var duplicate_button := Ui.button("", false, false, true)
		duplicate_button.name = "EffectDuplicate_%d" % index
		duplicate_button.custom_minimum_size = Vector2(28, 28)
		Icons.apply_icon(duplicate_button, "duplicate", "Dupliquer l'effet", 15)
		duplicate_button.pressed.connect(func() -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index >= 0 and effect_index < current_effects.size() and current_effects[effect_index] is Dictionary:
				current_effects.insert(effect_index + 1, (current_effects[effect_index] as Dictionary).duplicate(true))
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		header.add_child(duplicate_button)
		var remove_button := Ui.button("", false, true)
		remove_button.name = "EffectRemove_%d" % index
		remove_button.custom_minimum_size = Vector2(30, 28)
		Icons.apply_icon(remove_button, "delete", "Retirer cet effet", 15)
		remove_button.pressed.connect(func() -> void:
			var current_effects: Array = entry["custom"]["state"]
			if effect_index < current_effects.size():
				current_effects.remove_at(effect_index)
				_commit_custom(entry)
				_rebuild_custom(entry)
		)
		header.add_child(remove_button)
		var effect_type := str(effect.get("type", "damage"))
		match effect_type:
			"damage":
				var damage_row := _effect_row(card_box, "Type de dégâts")
				damage_row.add_child(_effect_option(D.DAMAGE_TYPE_CHOICES, str(effect.get("damage_type", "physical")), "EffectDamageType_%d" % index, func(value: String) -> void:
					effect["damage_type"] = value
					_commit_custom(entry)
				))
				_build_effect_sources_editor(card_box, effect, effect_index, entry)
				var hits_row := _effect_row(card_box, "Nombre de coups")
				var hits_spin := Ui.spin(1.0, 10.0, 1.0, float(effect.get("hits", 1)), 0)
				hits_spin.name = "EffectHits_%d" % index
				hits_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				hits_spin.value_changed.connect(func(value: float) -> void:
					effect["hits"] = int(round(value))
					_commit_custom(entry)
				)
				hits_row.add_child(hits_spin)
				var crit_check := CheckBox.new()
				crit_check.name = "EffectCrit_%d" % index
				crit_check.text = "Critiques autorisés"
				crit_check.focus_mode = Control.FOCUS_NONE
				crit_check.button_pressed = bool(effect.get("crit_allowed", true))
				crit_check.toggled.connect(func(value: bool) -> void:
					effect["crit_allowed"] = value
					_commit_custom(entry)
				)
				card_box.add_child(crit_check)
			"heal":
				_build_effect_sources_editor(card_box, effect, effect_index, entry)
			"status", "remove_status":
				var is_remove_status := effect_type == "remove_status"
				var status_row := _effect_row(card_box, "Statut à retirer" if is_remove_status else "Statut à appliquer")
				var status_option := _make_option_button(D.TYPE_STATUS, str(effect.get("status_id", "")), {"empty_label": "(aucun statut)", "kind_filter": D.TRAIT_KIND_STATUS})
				status_option.name = "EffectStatusId_%d" % index
				status_option.item_selected.connect(func(_choice: int) -> void:
					var current_effects: Array = entry["custom"]["state"]
					if effect_index < current_effects.size() and current_effects[effect_index] is Dictionary:
						(current_effects[effect_index] as Dictionary)["status_id"] = VoxelCreatorUi.option_value(status_option)
						_commit_custom(entry)
				)
				status_row.add_child(status_option)
				_build_effect_duration_editor(card_box, effect, index, 1.0, entry)
			"gauge":
				var seconds_row := _effect_row(card_box, "Secondes (signé)")
				var seconds_spin := Ui.spin(-30.0, 30.0, 0.1, float(effect.get("seconds", 0.0)), 2)
				seconds_spin.name = "EffectSeconds_%d" % index
				seconds_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				seconds_spin.suffix = " s"
				seconds_spin.value_changed.connect(func(value: float) -> void:
					effect["seconds"] = float(value)
					_commit_custom(entry)
				)
				seconds_row.add_child(seconds_spin)
				var percent_row := _effect_row(card_box, "Pourcentage (signé)")
				var percent_spin := Ui.spin(-100.0, 100.0, 1.0, float(effect.get("percent", 0.0)), 0)
				percent_spin.name = "EffectPercent_%d" % index
				percent_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				percent_spin.suffix = " %"
				percent_spin.value_changed.connect(func(value: float) -> void:
					effect["percent"] = float(value)
					_commit_custom(entry)
				)
				percent_row.add_child(percent_spin)
			"shield":
				_build_effect_sources_editor(card_box, effect, effect_index, entry)
				_build_effect_duration_editor(card_box, effect, index, 2.0, entry)
			"buff", "debuff":
				var stat_row := _effect_row(card_box, "Statistique")
				stat_row.add_child(_effect_option(D.STAT_CHOICES, str(effect.get("stat", "force")), "EffectStat_%d" % index, func(value: String) -> void:
					effect["stat"] = value
					_commit_custom(entry)
				))
				var mod_row := _effect_row(card_box, "Modificateur")
				var mod_spin := Ui.spin(-999.0, 999.0, 0.1, float(effect.get("modifier", 1.0)), 2)
				mod_spin.name = "EffectModifier_%d" % index
				mod_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				mod_spin.value_changed.connect(func(value: float) -> void:
					effect["modifier"] = float(value)
					_commit_custom(entry)
				)
				mod_row.add_child(mod_spin)
				_build_effect_duration_editor(card_box, effect, index, 2.0, entry)
			"push", "pull":
				var move_row := _effect_row(card_box, "Distance (tuiles)")
				var move_spin := Ui.spin(1.0, 6.0, 1.0, float(effect.get("distance", 1)), 0)
				move_spin.name = "EffectDistance_%d" % index
				move_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				move_spin.value_changed.connect(func(value: float) -> void:
					effect["distance"] = int(round(value))
					_commit_custom(entry)
				)
				move_row.add_child(move_spin)
			"swap":
				pass
	var add_button := Ui.button("Ajouter un effet", true, false, false)
	add_button.name = "EffectAdd"
	add_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_button.custom_minimum_size = Vector2(200, 38)
	add_button.add_theme_font_size_override("font_size", 14)
	add_button.pressed.connect(func() -> void:
		var current_effects: Array = entry["custom"]["state"]
		current_effects.append(_default_effect("damage", default_timing, with_target))
		_commit_custom(entry)
		_rebuild_custom(entry)
	)
	root.add_child(add_button)


# ---------------------------------------------------------------------------
# Feat Board graph field (embedded in species definitions) + node-mode inspector
# ---------------------------------------------------------------------------

func _default_feat_node(node_id: String, circle: int, kind: String, requires: Array = [], description_key: String = "") -> Dictionary:
	var name_key := "content.species.%s.feat.%s.name" % [_selected_id, node_id]
	var desc_key := description_key
	if desc_key == "":
		desc_key = "content.species.%s.feat.%s.description" % [_selected_id, node_id]
	VayloraTranslations.ensure_keys(pack, [name_key, desc_key])
	return {
		"id": node_id,
		"name_key": name_key,
		"circle": circle,
		"kind": D.normalize_feat_kind(kind),
		"tier": 1,
		"description_key": desc_key,
		"requires": requires.duplicate(),
		"feat_conditions": [],
		"rewards": [],
	}


func _feat_find_node(nodes: Array, node_id: String) -> Dictionary:
	for node_variant in nodes:
		if node_variant is Dictionary and str((node_variant as Dictionary).get("id", "")) == node_id:
			return node_variant
	return {}


func _feat_would_create_cycle(nodes: Array, child_id: String, parent_id: String) -> bool:
	# Adding child -> parent (child requires parent) cycles if parent already depends on child.
	var stack: Array = [parent_id]
	var visited: Dictionary = {}
	while not stack.is_empty():
		var current := str(stack.pop_back())
		if current == child_id:
			return true
		if current == "" or visited.has(current):
			continue
		visited[current] = true
		var node := _feat_find_node(nodes, current)
		if node.is_empty():
			continue
		var reqs = node.get("requires", [])
		if reqs is Array:
			for req_variant in reqs:
				stack.append(str(req_variant))
	return false


func _feat_node_children(nodes: Array, node_id: String) -> Array:
	var children: Array = []
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var reqs = node.get("requires", [])
		if reqs is Array and reqs.has(node_id):
			children.append(str(node.get("id", "")))
	return children


func _feat_node_choice_label(node: Dictionary) -> String:
	var node_id := str(node.get("id", ""))
	var node_name := VayloraTranslations.display(pack, node, node_id)
	var kind := D.normalize_feat_kind(str(node.get("kind", "ability")))
	return "%s (%s) · %s · cercle %d" % [
		node_name if node_name != "" else "(sans nom)",
		node_id if node_id != "" else "?",
		D.choice_label(D.FEAT_KIND_CHOICES, kind),
		int(node.get("circle", 0)),
	]


func _feat_ensure_selection(state: Array) -> void:
	var wanted_ids: Array = []
	for node_variant in state:
		if node_variant is Dictionary:
			wanted_ids.append(str((node_variant as Dictionary).get("id", "")))
	if wanted_ids.has(_feat_selected_node_id):
		return
	_feat_selected_node_id = ""
	for node_variant in state:
		if node_variant is Dictionary and int((node_variant as Dictionary).get("circle", 0)) == 0:
			_feat_selected_node_id = str((node_variant as Dictionary).get("id", ""))
			break
	if _feat_selected_node_id == "" and not wanted_ids.is_empty():
		_feat_selected_node_id = str(wanted_ids[0])


func _feat_node_selector(state: Array) -> OptionButton:
	var selector := OptionButton.new()
	selector.name = "FeatNodeSelector"
	selector.focus_mode = Control.FOCUS_NONE
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for node_variant in state:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		selector.add_item(_feat_node_choice_label(node))
		selector.set_item_metadata(selector.item_count - 1, str(node.get("id", "")))
	VoxelCreatorUi.option_select(selector, _feat_selected_node_id)
	return selector


func _populate_feat_board_editor(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	for index in state.size():
		if not (state[index] is Dictionary):
			state[index] = {}
	if _feat_board_species_id != _selected_id:
		_feat_board_species_id = _selected_id
		_feat_node_mode = false
		_feat_selected_node_id = ""
	_feat_ensure_selection(state)
	var summary_row := Ui.hbox(6)
	var count_label := Ui.label("%d nœud(s)" % state.size(), "BoldLabel")
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_row.add_child(count_label)
	var add_button := Ui.button("", false, false, true)
	add_button.name = "FeatInspectorAddNode"
	add_button.custom_minimum_size = Vector2(32, 30)
	Icons.apply_icon(add_button, "new", "Ajouter un nœud (relié au nœud sélectionné)", 16)
	add_button.pressed.connect(func() -> void: feat_add_node())
	summary_row.add_child(add_button)
	var delete_button := Ui.button("", false, true)
	delete_button.name = "FeatInspectorDeleteNode"
	delete_button.custom_minimum_size = Vector2(32, 30)
	Icons.apply_icon(delete_button, "delete", "Supprimer le nœud sélectionné", 16)
	delete_button.disabled = state.size() <= 1 or _feat_selected_node_id == ""
	delete_button.pressed.connect(func() -> void: feat_remove_node(_feat_selected_node_id))
	summary_row.add_child(delete_button)
	root.add_child(summary_row)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted("Aucun nœud de Feat Board : créez le nœud racine (cercle 0) puis ajoutez des nœuds reliés."))
		return
	var selector_row := Ui.hbox(4)
	root.add_child(selector_row)
	selector_row.add_child(Ui.muted("Ouvrir le nœud"))
	var selector := _feat_node_selector(state)
	selector.item_selected.connect(func(_index: int) -> void:
		open_feat_node(VoxelCreatorUi.option_value(selector))
	)
	selector_row.add_child(selector)


func _sync_feat_inspector_mode() -> void:
	if content_type != "species" or _feat_node_mode_box == null or _fields_box == null:
		return
	_fields_box.visible = not _feat_node_mode
	_feat_node_mode_box.visible = _feat_node_mode
	if _feat_node_mode:
		_populate_feat_node_mode()
	else:
		Ui.clear(_feat_node_mode_box)


func _scroll_inspector_to_top() -> void:
	var inspector_scroll := _inspector_scroll()
	if inspector_scroll != null:
		inspector_scroll.scroll_vertical = 0


func _scroll_inspector_to_feat_field() -> void:
	var entry: Dictionary = _field_nodes.get("feat_nodes", {})
	var inspector_scroll := _inspector_scroll()
	if inspector_scroll != null and entry.has("wrapper"):
		inspector_scroll.scroll_vertical = maxi(0, int((entry["wrapper"] as Control).position.y) - 8)


func _populate_feat_node_mode() -> void:
	if _feat_node_mode_box == null:
		return
	Ui.clear(_feat_node_mode_box)
	var entry: Dictionary = _field_nodes.get("feat_nodes", {})
	if entry.is_empty() or not entry.has("custom"):
		return
	var state: Array = entry["custom"]["state"]
	for index in state.size():
		if not (state[index] is Dictionary):
			state[index] = {}
	_feat_ensure_selection(state)
	var selected_node := _feat_find_node(state, _feat_selected_node_id)
	if selected_node.is_empty():
		_feat_node_mode_box.add_child(Ui.wrapped_muted("Aucun nœud sélectionné."))
		return
	var header := Ui.hbox(6)
	var title := Ui.section("NŒUD DU FEAT BOARD")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var delete_button := Ui.button("", false, true)
	delete_button.name = "FeatNodeDelete"
	delete_button.custom_minimum_size = Vector2(32, 30)
	Icons.apply_icon(delete_button, "delete", "Supprimer ce nœud", 16)
	delete_button.disabled = state.size() <= 1
	delete_button.pressed.connect(func() -> void: feat_remove_node(_feat_selected_node_id))
	header.add_child(delete_button)
	var back_button := Ui.button("Retour à l'espèce", false, false, true)
	back_button.name = "FeatBackToSpecies"
	back_button.pressed.connect(func() -> void: close_feat_node())
	header.add_child(back_button)
	_feat_node_mode_box.add_child(header)
	var selector_row := Ui.hbox(4)
	_feat_node_mode_box.add_child(selector_row)
	selector_row.add_child(Ui.muted("Nœud"))
	var selector := _feat_node_selector(state)
	selector.item_selected.connect(func(_index: int) -> void:
		select_feat_node(VoxelCreatorUi.option_value(selector))
	)
	selector_row.add_child(selector)
	var fields_by_key: Dictionary = {}
	for field_variant in _find_field("feat_nodes").get("item_fields", []):
		if field_variant is Dictionary and str((field_variant as Dictionary).get("key", "")) != "":
			fields_by_key[str((field_variant as Dictionary)["key"])] = field_variant
	var order := ["name_key", "kind", "tier", "__requires__", "feat_conditions", "rewards", "id", "circle", "description_key"]
	for key in order:
		if key == "__requires__":
			_build_feat_requires_editor(_feat_node_mode_box, selected_node, state, entry)
			continue
		if key == "rewards":
			_build_feat_rewards_editor(_feat_node_mode_box, selected_node, state, entry)
			continue
		if not fields_by_key.has(key):
			continue
		var before_count := _feat_node_mode_box.get_child_count()
		_build_record_fields(_feat_node_mode_box, [fields_by_key[key]], selected_node, func() -> void: _commit_custom(entry))
		if _feat_node_mode_box.get_child_count() > before_count:
			var wrapper := _feat_node_mode_box.get_child(before_count)
			wrapper.name = "FeatNodeField_%s" % key


func _build_feat_requires_editor(parent: VBoxContainer, node: Dictionary, nodes: Array, entry: Dictionary) -> void:
	var node_id := str(node.get("id", ""))
	if not (node.get("requires", []) is Array):
		node["requires"] = []
	var requires: Array = node.get("requires", [])
	var wrapper := Ui.vbox(3)
	wrapper.name = "FeatNodeField_requires"
	parent.add_child(wrapper)
	wrapper.add_child(Ui.muted("Prérequis (liens du graphe)"))
	var rows := Ui.vbox(4)
	wrapper.add_child(rows)
	for index in requires.size():
		var parent_id := str(requires[index])
		var row := Ui.hbox(4)
		rows.add_child(row)
		var option := OptionButton.new()
		option.focus_mode = Control.FOCUS_NONE
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.name = "FeatRequireOption_%d" % index
		var current_valid := false
		for candidate_variant in nodes:
			if not (candidate_variant is Dictionary):
				continue
			var candidate: Dictionary = candidate_variant
			var candidate_id := str(candidate.get("id", ""))
			if candidate_id == node_id:
				continue
			if _feat_would_create_cycle(nodes, node_id, candidate_id) and candidate_id != parent_id:
				continue
			option.add_item("%s (%s)" % [VayloraTranslations.display(pack, candidate, candidate_id), candidate_id])
			option.set_item_metadata(option.item_count - 1, candidate_id)
			if candidate_id == parent_id:
				current_valid = true
		if parent_id != "" and not current_valid:
			option.add_item("%s (introuvable)" % parent_id)
			option.set_item_metadata(option.item_count - 1, parent_id)
		VoxelCreatorUi.option_select(option, parent_id)
		var row_index := index
		option.item_selected.connect(func(_choice: int) -> void:
			var current_requires: Array = node.get("requires", []) if node.get("requires", []) is Array else []
			if row_index < current_requires.size():
				current_requires[row_index] = VoxelCreatorUi.option_value(option)
				node["requires"] = current_requires
				_commit_custom(entry)
				_sync_feat_inspector_mode()
		)
		row.add_child(option)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(30, 28)
		remove_button.name = "FeatRemoveRequire_%d" % index
		Icons.apply_icon(remove_button, "delete", "Retirer ce prérequis", 15)
		remove_button.pressed.connect(func() -> void:
			var current_requires: Array = node.get("requires", []) if node.get("requires", []) is Array else []
			if row_index < current_requires.size():
				current_requires.remove_at(row_index)
				node["requires"] = current_requires
				_commit_custom(entry)
				_sync_feat_inspector_mode()
		)
		row.add_child(remove_button)
	var candidates: Array = []
	for candidate_variant in nodes:
		if not (candidate_variant is Dictionary):
			continue
		var candidate: Dictionary = candidate_variant
		var candidate_id := str(candidate.get("id", ""))
		if candidate_id == "" or candidate_id == node_id or requires.has(candidate_id):
			continue
		if _feat_would_create_cycle(nodes, node_id, candidate_id):
			continue
		candidates.append(candidate_id)
	var add_button := Ui.button("Ajouter un prérequis", false, false, true)
	add_button.name = "FeatAddRequire"
	add_button.disabled = candidates.is_empty()
	add_button.pressed.connect(func() -> void:
		var current_requires: Array = node.get("requires", []) if node.get("requires", []) is Array else []
		for candidate_variant in nodes:
			if not (candidate_variant is Dictionary):
				continue
			var candidate_id := str((candidate_variant as Dictionary).get("id", ""))
			if candidate_id == "" or candidate_id == node_id or current_requires.has(candidate_id):
				continue
			if _feat_would_create_cycle(nodes, node_id, candidate_id):
				continue
			current_requires.append(candidate_id)
			node["requires"] = current_requires
			_commit_custom(entry)
			_sync_feat_inspector_mode()
			return
	)
	wrapper.add_child(add_button)
	var children := _feat_node_children(nodes, node_id)
	if not children.is_empty():
		var names: Array = []
		for child_id in children:
			var child := _feat_find_node(nodes, str(child_id))
			names.append(VayloraTranslations.display(pack, child, child_id))
		wrapper.add_child(Ui.wrapped_muted("Débloque : %s" % ", ".join(PackedStringArray(names))))


func _default_reward_for_node(node: Dictionary) -> Dictionary:
	var kind := D.normalize_feat_kind(str(node.get("kind", "stat")))
	var rewards: Array = node.get("rewards", []) if node.get("rewards", []) is Array else []
	match kind:
		"passive":
			return {"type": "passive", "passive": ""}
		"ability":
			return {"type": "ability", "ability": ""}
		"form":
			return {"type": "form", "species": ""}
		_:
			var used: Dictionary = {}
			for reward_variant in rewards:
				if reward_variant is Dictionary and str((reward_variant as Dictionary).get("type", "")) == "stat":
					used[str((reward_variant as Dictionary).get("stat", ""))] = true
			for choice_variant in D.STAT_CHOICES:
				var stat_id := str((choice_variant as Dictionary).get("id", "")) if choice_variant is Dictionary else str(choice_variant)
				if not used.has(stat_id):
					return {"type": "stat", "stat": stat_id, "modifier": 1.0}
			return {"type": "stat", "stat": "hp", "modifier": 1.0}


func _convert_reward_type(reward: Dictionary, new_type: String, node: Dictionary) -> void:
	if str(reward.get("type", "")) == new_type:
		return
	for key in ["passive", "stat", "modifier", "ability", "species"]:
		reward.erase(key)
	reward["type"] = new_type
	var default_reward := {"type": new_type}
	match new_type:
		"passive":
			default_reward["passive"] = ""
		"ability":
			default_reward["ability"] = ""
		"form":
			default_reward["species"] = ""
		_:
			var used: Dictionary = {}
			var rewards = node.get("rewards", [])
			if rewards is Array:
				for other_variant in rewards:
					if other_variant is Dictionary and other_variant != reward and str((other_variant as Dictionary).get("type", "")) == "stat":
						used[str((other_variant as Dictionary).get("stat", ""))] = true
			var chosen_stat := "hp"
			for choice_variant in D.STAT_CHOICES:
				var stat_id := str((choice_variant as Dictionary).get("id", "")) if choice_variant is Dictionary else str(choice_variant)
				if not used.has(stat_id):
					chosen_stat = stat_id
					break
			default_reward["stat"] = chosen_stat
			default_reward["modifier"] = 1.0
	for key in default_reward:
		reward[key] = default_reward[key]


func _build_feat_rewards_editor(parent: VBoxContainer, node: Dictionary, _nodes: Array, entry: Dictionary) -> void:
	if not (node.get("rewards", []) is Array):
		node["rewards"] = []
	var rewards: Array = node.get("rewards", [])
	var wrapper := Ui.vbox(4)
	wrapper.name = "FeatNodeField_rewards"
	parent.add_child(wrapper)
	wrapper.add_child(Ui.muted("Récompenses débloquées"))
	if rewards.is_empty():
		wrapper.add_child(Ui.wrapped_muted("Aucune récompense (au moins une requise hors nœud racine)."))
	for index in rewards.size():
		if not (rewards[index] is Dictionary):
			rewards[index] = {"type": "stat", "stat": "hp", "modifier": 1.0}
		var reward: Dictionary = rewards[index]
		var card := PanelContainer.new()
		var card_box := Ui.vbox(4)
		card.add_child(card_box)
		wrapper.add_child(card)
		var header := Ui.hbox(4)
		card_box.add_child(header)
		var type_option := OptionButton.new()
		type_option.name = "FeatRewardType_%d" % index
		type_option.focus_mode = Control.FOCUS_NONE
		type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for choice_variant in D.FEAT_REWARD_TYPE_CHOICES:
			type_option.add_item(str((choice_variant as Dictionary).get("label", "")))
			type_option.set_item_metadata(type_option.item_count - 1, str((choice_variant as Dictionary).get("id", "")))
		VoxelCreatorUi.option_select(type_option, str(reward.get("type", "")))
		var reward_index := index
		type_option.item_selected.connect(func(_choice: int) -> void:
			var current_rewards = node.get("rewards", [])
			if current_rewards is Array and reward_index < current_rewards.size() and current_rewards[reward_index] is Dictionary:
				var current_reward: Dictionary = current_rewards[reward_index]
				_convert_reward_type(current_reward, VoxelCreatorUi.option_value(type_option), node)
				_commit_custom(entry)
				_sync_feat_inspector_mode()
		)
		header.add_child(type_option)
		var remove_button := Ui.button("", false, true)
		remove_button.name = "FeatRemoveReward_%d" % index
		remove_button.custom_minimum_size = Vector2(30, 28)
		Icons.apply_icon(remove_button, "delete", "Retirer cette récompense", 15)
		remove_button.pressed.connect(func() -> void:
			var current_rewards = node.get("rewards", [])
			if current_rewards is Array and reward_index < current_rewards.size():
				current_rewards.remove_at(reward_index)
				node["rewards"] = current_rewards
				_commit_custom(entry)
				_sync_feat_inspector_mode()
		)
		header.add_child(remove_button)
		var reward_type := str(reward.get("type", ""))
		match reward_type:
			"passive":
				card_box.add_child(Ui.muted("Passif à ajouter"))
				var passive_option := _make_option_button(D.TYPE_STATUS, str(reward.get("passive", "")), {"empty_label": "(choisir un passif)", "kind_filter": D.TRAIT_KIND_PASSIVE})
				passive_option.name = "FeatRewardPassive_%d" % index
				passive_option.item_selected.connect(func(_choice: int) -> void:
					reward["passive"] = VoxelCreatorUi.option_value(passive_option)
					_commit_custom(entry)
				)
				card_box.add_child(passive_option)
			"stat":
				var stat_row := Ui.hbox(4)
				card_box.add_child(stat_row)
				var stat_label := Ui.muted("Statistique")
				stat_label.custom_minimum_size.x = 96
				stat_row.add_child(stat_label)
				var stat_option := OptionButton.new()
				stat_option.name = "FeatRewardStat_%d" % index
				stat_option.focus_mode = Control.FOCUS_NONE
				stat_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				for choice_variant in D.STAT_CHOICES:
					stat_option.add_item(str((choice_variant as Dictionary).get("label", "")))
					stat_option.set_item_metadata(stat_option.item_count - 1, str((choice_variant as Dictionary).get("id", "")))
				VoxelCreatorUi.option_select(stat_option, str(reward.get("stat", "hp")))
				stat_option.item_selected.connect(func(_choice: int) -> void:
					reward["stat"] = VoxelCreatorUi.option_value(stat_option)
					_commit_custom(entry)
				)
				stat_row.add_child(stat_option)
				var mod_row := Ui.hbox(4)
				card_box.add_child(mod_row)
				var mod_label := Ui.muted("Modificateur")
				mod_label.custom_minimum_size.x = 96
				mod_row.add_child(mod_label)
				var mod_spin := Ui.spin(-999.0, 999.0, 0.1, float(reward.get("modifier", 0.0)) if (reward.get("modifier", 0.0) is int or reward.get("modifier", 0.0) is float) else 0.0, 2)
				mod_spin.name = "FeatRewardModifier_%d" % index
				mod_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				mod_spin.value_changed.connect(func(value: float) -> void:
					reward["modifier"] = float(value)
					_commit_custom(entry)
				)
				mod_row.add_child(mod_spin)
			"ability":
				card_box.add_child(Ui.muted("Attaque débloquée"))
				var ability_option := _make_option_button(D.TYPE_ABILITY, str(reward.get("ability", "")), {"empty_label": "(choisir une attaque)"})
				ability_option.name = "FeatRewardAbility_%d" % index
				ability_option.item_selected.connect(func(_choice: int) -> void:
					reward["ability"] = VoxelCreatorUi.option_value(ability_option)
					_commit_custom(entry)
				)
				card_box.add_child(ability_option)
			"form":
				card_box.add_child(Ui.muted("Nouvelle forme"))
				var form_option := _make_option_button(D.TYPE_SPECIES, str(reward.get("species", "")), {"empty_label": "(choisir une forme)"})
				form_option.name = "FeatRewardForm_%d" % index
				form_option.item_selected.connect(func(_choice: int) -> void:
					reward["species"] = VoxelCreatorUi.option_value(form_option)
					_commit_custom(entry)
				)
				card_box.add_child(form_option)
	var add_reward := Ui.button("Ajouter une récompense", false, false, true)
	add_reward.name = "FeatAddReward"
	add_reward.pressed.connect(func() -> void:
		var current_rewards = node.get("rewards", [])
		if not (current_rewards is Array):
			current_rewards = []
		current_rewards.append(_default_reward_for_node(node))
		node["rewards"] = current_rewards
		_commit_custom(entry)
		_sync_feat_inspector_mode()
	)
	wrapper.add_child(add_reward)


func register_feat_graph(graph) -> void:
	_active_feat_graph = graph
	_update_feat_graph_selected(_feat_selected_node_id)


func _update_feat_graph_selected(node_id: String) -> void:
	if _active_feat_graph != null and is_instance_valid(_active_feat_graph) and _active_feat_graph.has_method("set_selected_node"):
		_active_feat_graph.set_selected_node(node_id)


func get_selected_feat_node_id() -> String:
	return _feat_selected_node_id


func _feat_nodes_from_record() -> Array:
	var record := get_selected_data()
	if record.is_empty():
		return []
	var nodes = record.get("feat_nodes", [])
	return nodes if nodes is Array else []


func _feat_node_exists(node_id: String) -> bool:
	for node_variant in _feat_nodes_from_record():
		if node_variant is Dictionary and str((node_variant as Dictionary).get("id", "")) == node_id:
			return true
	return false


## Selects a feat node (graph highlight + summary selector) without leaving species mode.
func select_feat_node(node_id: String) -> bool:
	if not _feat_node_exists(node_id):
		return false
	_feat_selected_node_id = node_id
	_update_feat_graph_selected(node_id)
	var entry: Dictionary = _field_nodes.get("feat_nodes", {})
	if _feat_node_mode:
		_sync_feat_inspector_mode()
	elif not entry.is_empty() and entry.has("custom"):
		_rebuild_custom(entry)
	return true


## Selects a node and switches the right inspector to node mode (name, type, conditions, rewards).
func open_feat_node(node_id: String) -> bool:
	if not _feat_node_exists(node_id):
		return false
	_feat_selected_node_id = node_id
	_feat_node_mode = true
	_update_feat_graph_selected(node_id)
	_sync_feat_inspector_mode()
	_scroll_inspector_to_top()
	return true


func close_feat_node() -> void:
	_feat_node_mode = false
	var entry: Dictionary = _field_nodes.get("feat_nodes", {})
	if not entry.is_empty() and entry.has("custom"):
		_rebuild_custom(entry)
	_sync_feat_inspector_mode()
	_scroll_inspector_to_feat_field()


func clear_feat_node_selection() -> void:
	_feat_selected_node_id = ""
	_feat_node_mode = false
	_update_feat_graph_selected("")
	var entry: Dictionary = _field_nodes.get("feat_nodes", {})
	if not entry.is_empty() and entry.has("custom"):
		_rebuild_custom(entry)
	_sync_feat_inspector_mode()


func feat_add_node(parent_id: String = "") -> String:
	if pack == null or _selected_id == "" or content_type != "species":
		return ""
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var parent_node: Dictionary = {}
	if parent_id != "":
		parent_node = _feat_find_node(nodes, parent_id)
	if parent_node.is_empty() and _feat_selected_node_id != "":
		parent_node = _feat_find_node(nodes, _feat_selected_node_id)
	if parent_node.is_empty():
		for node_variant in nodes:
			if node_variant is Dictionary and int((node_variant as Dictionary).get("circle", 0)) == 0:
				parent_node = node_variant
				break
	if parent_node.is_empty() and not nodes.is_empty() and nodes[0] is Dictionary:
		parent_node = nodes[0]
	var new_node: Dictionary
	if nodes.is_empty():
		new_node = _default_feat_node("root", 0, "ability", [], "content.species.%s.feat.root.description" % _selected_id)
	else:
		var used_ids: Dictionary = {}
		for node_variant in nodes:
			if node_variant is Dictionary:
				used_ids[str((node_variant as Dictionary).get("id", ""))] = true
		var suffix := 1
		while used_ids.has("feat_%d" % suffix):
			suffix += 1
		var new_id := "feat_%d" % suffix
		var parent_value := str(parent_node.get("id", ""))
		var parent_circle := int(parent_node.get("circle", 0))
		new_node = _default_feat_node(new_id, clampi(parent_circle + 1, 1, 8), "stat", [parent_value] if parent_value != "" else [])
		new_node["rewards"] = [{"type": "stat", "stat": "hp", "modifier": 5.0}]
		new_node["feat_conditions"] = [{"event": "damage_dealt", "count": 10, "scope": "cumulative", "target": "any", "optional": false}]
	nodes.append(new_node)
	var new_node_id := str(new_node.get("id", ""))
	_feat_selected_node_id = new_node_id
	_feat_node_mode = true
	set_field_value("feat_nodes", nodes)
	_sync_feat_inspector_mode()
	_scroll_inspector_to_top()
	return new_node_id


func feat_remove_node(node_id: String) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	if nodes.size() <= 1:
		return false
	var removed_index := -1
	for index in nodes.size():
		if nodes[index] is Dictionary and str((nodes[index] as Dictionary).get("id", "")) == node_id:
			removed_index = index
			break
	if removed_index < 0:
		return false
	nodes.remove_at(removed_index)
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var reqs = node.get("requires", [])
		if reqs is Array and reqs.has(node_id):
			var filtered: Array = []
			for req in reqs:
				if str(req) != node_id:
					filtered.append(req)
			node["requires"] = filtered
	_feat_selected_node_id = ""
	for node_variant in nodes:
		if node_variant is Dictionary and int((node_variant as Dictionary).get("circle", 0)) == 0:
			_feat_selected_node_id = str((node_variant as Dictionary).get("id", ""))
			break
	if _feat_selected_node_id == "" and nodes[0] is Dictionary:
		_feat_selected_node_id = str((nodes[0] as Dictionary).get("id", ""))
	_feat_node_mode = false
	set_field_value("feat_nodes", nodes)
	_sync_feat_inspector_mode()
	return true


func feat_link_nodes(child_id: String, parent_id: String) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	if child_id == "" or parent_id == "" or child_id == parent_id:
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var child := _feat_find_node(nodes, child_id)
	if child.is_empty() or _feat_find_node(nodes, parent_id).is_empty():
		return false
	if not (child.get("requires", []) is Array):
		child["requires"] = []
	var requires: Array = child.get("requires", [])
	if requires.has(parent_id):
		return false
	if _feat_would_create_cycle(nodes, child_id, parent_id):
		notify_changed("Lien refusé : cycle dans le Feat Board.", false)
		return false
	requires.append(parent_id)
	child["requires"] = requires
	_feat_selected_node_id = child_id
	set_field_value("feat_nodes", nodes)
	_sync_feat_inspector_mode()
	return true


func feat_unlink_nodes(child_id: String, parent_id: String) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var child := _feat_find_node(nodes, child_id)
	if child.is_empty() or not (child.get("requires", []) is Array):
		return false
	var requires: Array = child.get("requires", [])
	if not requires.has(parent_id):
		return false
	var filtered: Array = []
	for req in requires:
		if str(req) != parent_id:
			filtered.append(req)
	child["requires"] = filtered
	_feat_selected_node_id = child_id
	set_field_value("feat_nodes", nodes)
	_sync_feat_inspector_mode()
	return true


func feat_toggle_link(child_id: String, other_id: String) -> bool:
	var child := _feat_find_node(_feat_nodes_from_record(), child_id)
	if child.is_empty():
		return false
	var reqs = child.get("requires", [])
	if reqs is Array and reqs.has(other_id):
		return feat_unlink_nodes(child_id, other_id)
	return feat_link_nodes(child_id, other_id)


func feat_set_positions(positions: Dictionary) -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	var changed := false
	for node_variant in nodes:
		if not (node_variant is Dictionary):
			continue
		var node: Dictionary = node_variant
		var node_id := str(node.get("id", ""))
		if not positions.has(node_id):
			continue
		var point = positions[node_id]
		if point is Vector2:
			node["pos"] = [point.x, point.y]
			changed = true
		elif point is Array and (point as Array).size() >= 2 and (point[0] is int or point[0] is float) and (point[1] is int or point[1] is float):
			node["pos"] = [float(point[0]), float(point[1])]
			changed = true
	if not changed:
		return false
	set_field_value("feat_nodes", nodes)
	_sync_feat_inspector_mode()
	return true


func feat_auto_layout() -> bool:
	if pack == null or _selected_id == "" or content_type != "species":
		return false
	var nodes: Array = _feat_nodes_from_record().duplicate(true)
	for node_variant in nodes:
		if node_variant is Dictionary:
			(node_variant as Dictionary).erase("pos")
	set_field_value("feat_nodes", nodes)
	_sync_feat_inspector_mode()
	return true


# ---------------------------------------------------------------------------
# content_ref_list / string_list
# ---------------------------------------------------------------------------

func _populate_content_ref_list(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var target_type := str(field.get("content", "voxel"))
	var rebuild := func() -> void: _rebuild_custom(entry)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucune référence."))))
	for index in state.size():
		var row := Ui.hbox(4)
		root.add_child(row)
		var option := _make_option_button(target_type, str(state[index]), field)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.name = "RefRow_%s_%d" % [str(field.get("key", "")), index]
		var row_index := index
		option.item_selected.connect(func(_choice: int) -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current[row_index] = VoxelCreatorUi.option_value(option)
				_commit_custom(entry)
		)
		row.add_child(option)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(32, 30)
		remove_button.name = "RemoveRef_%s_%d" % [str(field.get("key", "")), index]
		Icons.apply_icon(remove_button, "delete", "Retirer", 16)
		remove_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current.remove_at(row_index)
				_commit_custom(entry)
				rebuild.call()
		)
		row.add_child(remove_button)
	var available: Array = _available_ref_ids(target_type, state)
	var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
	add_button.name = "AddRef_%s" % str(field.get("key", ""))
	add_button.disabled = available.is_empty() or (field.has("max_items") and state.size() >= int(field["max_items"]))
	add_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		var candidates := _available_ref_ids(target_type, current)
		if candidates.is_empty():
			return
		current.append(candidates[0])
		_commit_custom(entry)
		rebuild.call()
	)
	root.add_child(add_button)


func _available_ref_ids(target_type: String, current: Array) -> Array:
	var result: Array = []
	if pack == null:
		return result
	var defs := pack.get_content_defs(target_type)
	var ids: Array = defs.keys()
	ids.sort()
	for id_variant in ids:
		var id := str(id_variant)
		if not current.has(id):
			result.append(id)
	return result


func _populate_string_list(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var rebuild := func() -> void: _rebuild_custom(entry)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucune entrée."))))
	for index in state.size():
		var row := Ui.hbox(4)
		root.add_child(row)
		var line := Ui.line_edit(str(state[index]), str(field.get("item_placeholder", "")))
		line.name = "StringItem_%s_%d" % [str(field.get("key", "")), index]
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_index := index
		line.text_changed.connect(func(text: String) -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current[row_index] = text.strip_edges()
				_commit_custom(entry)
		)
		row.add_child(line)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(32, 30)
		remove_button.name = "RemoveString_%s_%d" % [str(field.get("key", "")), index]
		Icons.apply_icon(remove_button, "delete", "Retirer", 16)
		remove_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if row_index < current.size():
				current.remove_at(row_index)
				_commit_custom(entry)
				rebuild.call()
		)
		row.add_child(remove_button)
	var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
	add_button.name = "AddString_%s" % str(field.get("key", ""))
	add_button.disabled = field.has("max_items") and state.size() >= int(field["max_items"])
	add_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		if field.has("max_items") and current.size() >= int(field["max_items"]):
			return
		current.append("")
		_commit_custom(entry)
		rebuild.call()
	)
	root.add_child(add_button)


## Builds an OptionButton listing a content type, keeping stale ids visible.
func _make_option_button(target_type: String, current_value: String, field: Dictionary = {}) -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.add_item(str(field.get("empty_label", "(aucune)")))
	option.set_item_metadata(0, "")
	if pack != null:
		var defs := pack.get_content_defs(target_type)
		var ids: Array = defs.keys()
		ids.sort()
		var kind_filter := str(field.get("kind_filter", ""))
		for id_variant in ids:
			var id := str(id_variant)
			var def: Dictionary = defs[id] if defs[id] is Dictionary else {}
			if kind_filter != "" and D.trait_kind(def) != kind_filter:
				continue
			var label := D.display_name(def, id, "fr", pack.translations if pack != null else null)
			option.add_item("%s (%s)" % [label, id] if label != id else id)
			option.set_item_metadata(option.item_count - 1, id)
	var wanted := current_value.strip_edges()
	VoxelCreatorUi.option_select(option, wanted)
	if wanted != "" and VoxelCreatorUi.option_value(option) != wanted:
		option.add_item("%s (introuvable)" % wanted)
		option.set_item_metadata(option.item_count - 1, wanted)
		VoxelCreatorUi.option_select(option, wanted)
	return option


# ---------------------------------------------------------------------------
# Generic list editor (array of records, recursive)
# ---------------------------------------------------------------------------

func _populate_list_editor(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var rebuild := func() -> void: _rebuild_custom(entry)
	if state.is_empty():
		root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucun élément."))))
	for index in state.size():
		if not (state[index] is Dictionary):
			state[index] = {}
		var item: Dictionary = state[index]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_box := Ui.vbox(6)
		card.add_child(card_box)
		root.add_child(card)
		var header := Ui.hbox(4)
		var item_title := str(field.get("item_title", "Élément"))
		var title_text := "%s %d" % [item_title, index + 1]
		var title_field := str(field.get("item_title_field", ""))
		if title_field != "":
			var suffix := _item_title_display(item, field.get("item_fields", []), title_field)
			if suffix != "":
				title_text += " — " + suffix
		var title_label := Ui.label(title_text, "BoldLabel")
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.clip_text = true
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		header.add_child(title_label)
		var item_index := index
		var up_button := Ui.button("", false, false, true)
		up_button.custom_minimum_size = Vector2(28, 28)
		up_button.name = "MoveUpList_%s_%d" % [str(field.get("key", "")), index]
		up_button.text = "↑"
		up_button.tooltip_text = "Monter"
		up_button.disabled = index == 0
		up_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if item_index > 0 and item_index < current.size():
				var moved = current[item_index]
				current.remove_at(item_index)
				current.insert(item_index - 1, moved)
				_commit_custom(entry)
				rebuild.call()
		)
		header.add_child(up_button)
		var down_button := Ui.button("", false, false, true)
		down_button.custom_minimum_size = Vector2(28, 28)
		down_button.name = "MoveDownList_%s_%d" % [str(field.get("key", "")), index]
		down_button.text = "↓"
		down_button.tooltip_text = "Descendre"
		down_button.disabled = index >= state.size() - 1
		down_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if item_index < current.size() - 1:
				var moved = current[item_index]
				current.remove_at(item_index)
				current.insert(item_index + 1, moved)
				_commit_custom(entry)
				rebuild.call()
		)
		header.add_child(down_button)
		var remove_button := Ui.button("", false, true)
		remove_button.custom_minimum_size = Vector2(28, 28)
		remove_button.name = "RemoveList_%s_%d" % [str(field.get("key", "")), index]
		Icons.apply_icon(remove_button, "delete", "Retirer", 16)
		remove_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if item_index < current.size():
				current.remove_at(item_index)
				_commit_custom(entry)
				rebuild.call()
		)
		header.add_child(remove_button)
		card_box.add_child(header)
		_build_record_fields(card_box, field.get("item_fields", []), item, func() -> void: _commit_custom(entry))
	var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
	add_button.name = "AddList_%s" % str(field.get("key", ""))
	add_button.disabled = field.has("max_items") and state.size() >= int(field["max_items"])
	add_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		if field.has("max_items") and current.size() >= int(field["max_items"]):
			return
		current.append(_default_item(field.get("item_fields", []), field, current.size()))
		_commit_custom(entry)
		rebuild.call()
	)
	root.add_child(add_button)


func _item_title_display(item: Dictionary, item_fields: Array, title_field: String) -> String:
	var raw := str(item.get(title_field, "")).strip_edges()
	if raw == "":
		return ""
	var field_type := ""
	var target_content := ""
	for field_variant in item_fields:
		if field_variant is Dictionary and str((field_variant as Dictionary).get("key", "")) == title_field:
			field_type = str((field_variant as Dictionary).get("type", "string"))
			target_content = str((field_variant as Dictionary).get("content", ""))
			break
	if field_type == "translation_key" or title_field.ends_with("_key"):
		if pack != null and pack.translations != null:
			return pack.translations.resolve(raw, "fr").strip_edges()
		return raw
	if field_type == "content_ref" and target_content != "" and pack != null:
		var def: Dictionary = pack.get_content_def(target_content, raw)
		if not def.is_empty():
			var label := D.display_name(def, raw, "fr", pack.translations)
			return label if label != "" else raw
	return raw


func _nested_translation_key(field: Dictionary, item: Dictionary, sub_key: String, index: int) -> String:
	var field_key := str(field.get("key", ""))
	if content_type == D.TYPE_BIOME and field_key == "strata" and sub_key == "name_key":
		return "content.biome.%s.stratum.%d.name" % [_selected_id, index]
	if content_type == D.TYPE_BIOME and field_key == "sub_biomes":
		var sid := VoxelContentPack.slug(str(item.get("id", "sub_biome")), "sub_biome")
		if sub_key == "name_key":
			return "content.biome.%s.sub_biome.%s.name" % [_selected_id, sid]
		if sub_key == "description_key":
			return "content.biome.%s.sub_biome.%s.description" % [_selected_id, sid]
	if content_type == D.TYPE_SPECIES and field_key == "capture_conditions" and sub_key == "description_key":
		return "content.species.%s.capture.%d.description" % [_selected_id, index]
	return ""


func _default_item(item_fields: Array, owner_field: Dictionary = {}, index: int = 0) -> Dictionary:
	var item: Dictionary = {}
	for field_variant in item_fields:
		if not (field_variant is Dictionary):
			continue
		var field: Dictionary = field_variant
		var key := str(field.get("key", "")).strip_edges()
		if key == "":
			continue
		var field_type := str(field.get("type", "string"))
		match field_type:
			"int":
				item[key] = int(field.get("default", 0)) if field.has("default") else 0
			"float":
				item[key] = float(field.get("default", 0.0)) if field.has("default") else 0.0
			"bool":
				item[key] = bool(field.get("default", false)) if field.has("default") else false
			"color":
				item[key] = VoxelContentPack.acolor(VoxelContentPack.color_of(field.get("default", [0.65, 0.72, 0.82, 1.0])))
			"vec3":
				item[key] = VoxelContentPack.a3(field.get("default", [0, 0, 0]))
			"option":
				if field.has("default"):
					item[key] = str(field["default"])
				else:
					var choices: Array = field.get("choices", [])
					if choices.is_empty():
						item[key] = ""
					else:
						var first = choices[0]
						item[key] = str(first.get("id", "")) if first is Dictionary else str(first)
			"content_ref":
				item[key] = str(field.get("default", "")) if field.has("default") else ""
			"translation_key":
				var default_key := str(field.get("default", "")) if field.has("default") else ""
				if default_key == "":
					default_key = _nested_translation_key(owner_field, item, key, index)
				if default_key == "":
					_new_key_serial += 1
					default_key = "content.new.%s_%d" % [key, _new_key_serial]
				VayloraTranslations.ensure_key(pack, default_key)
				item[key] = default_key
			"list":
				var raw_list = field.get("default", [])
				item[key] = (raw_list as Array).duplicate(true) if raw_list is Array else []
			"content_ref_list", "string_list":
				var raw_refs = field.get("default", [])
				item[key] = (raw_refs as Array).duplicate(true) if raw_refs is Array else []
			_:
				item[key] = str(field.get("default", "")) if field.has("default") else ""
	return item


## Builds a record's fields into `parent`, binding getters/setters directly to `item`.
func _build_record_fields(parent: VBoxContainer, item_fields: Array, item: Dictionary, forced_on_change: Callable = Callable()) -> void:
	for field_variant in item_fields:
		if not (field_variant is Dictionary):
			continue
		var field: Dictionary = field_variant
		var key := str(field.get("key", "")).strip_edges()
		if key == "":
			continue
		var field_type := str(field.get("type", "string"))
		var section := str(field.get("section", ""))
		if section != "":
			parent.add_child(Ui.section(section.to_upper()))
		var wrapper := Ui.vbox(3)
		wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(wrapper)
		if field_type != "bool":
			wrapper.add_child(Ui.muted(str(field.get("label", key))))
		var on_change := func() -> void:
			if forced_on_change.is_valid():
				forced_on_change.call()
		var getter := func() -> Variant:
			if field.has("default") and not item.has(key):
				return field["default"]
			return item.get(key)
		var setter := func(new_value: Variant) -> void:
			item[key] = new_value
			on_change.call()
		var control := _build_bound_control(field, getter, setter, on_change)
		wrapper.add_child(control)
		if field.has("hint"):
			wrapper.add_child(Ui.wrapped_muted(str(field["hint"])))


## Builds a control bound to getter/setter used inside nested list items.
func _build_bound_control(field: Dictionary, get_value: Callable, set_value: Callable, on_change: Callable) -> Control:
	var field_type := str(field.get("type", "string"))
	match field_type:
		"translation_key":
			var key_line := Ui.line_edit(str(get_value.call()), str(field.get("placeholder", "ex. content.ability.ember_spit.name")))
			key_line.name = "TranslationKey_%s" % str(field.get("key", ""))
			key_line.text_changed.connect(func(text: String) -> void:
				set_value.call(text.strip_edges())
			)
			key_line.text_submitted.connect(func(text: String) -> void:
				set_value.call(text.strip_edges())
				VayloraTranslations.ensure_key(pack, text.strip_edges())
			)
			key_line.focus_exited.connect(func() -> void:
				var current := str(get_value.call()).strip_edges()
				set_value.call(current)
				VayloraTranslations.ensure_key(pack, current)
			)
			return key_line
		"text":
			var edit := TextEdit.new()
			edit.custom_minimum_size = Vector2(0, 68)
			edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			edit.text = str(get_value.call())
			edit.text_changed.connect(func() -> void:
				set_value.call(edit.text)
			)
			return edit
		"int":
			var spin := Ui.spin(
				float(field.get("min", -1000000.0)),
				float(field.get("max", 1000000.0)),
				float(field.get("step", 1.0)),
				float(get_value.call()) if (get_value.call() is int or get_value.call() is float) else float(field.get("default", 0)),
				0)
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spin.value_changed.connect(func(value: float) -> void:
				set_value.call(int(round(value)))
			)
			return spin
		"float":
			var step := float(field.get("step", 0.1))
			var spin := Ui.spin(
				float(field.get("min", -1000000.0)),
				float(field.get("max", 1000000.0)),
				step,
				float(get_value.call()) if (get_value.call() is int or get_value.call() is float) else float(field.get("default", 0)),
				int(field.get("decimals", 2 if step < 1.0 else 1)))
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if field.has("suffix"):
				spin.suffix = str(field["suffix"])
			spin.value_changed.connect(func(value: float) -> void:
				set_value.call(float(value))
			)
			return spin
		"bool":
			var check := CheckBox.new()
			check.text = str(field.get("label", str(field.get("key", ""))))
			check.focus_mode = Control.FOCUS_NONE
			check.button_pressed = bool(get_value.call()) if get_value.call() is bool else false
			check.toggled.connect(func(value: bool) -> void:
				set_value.call(value)
			)
			return check
		"color":
			var picker := ColorPickerButton.new()
			picker.edit_alpha = bool(field.get("alpha", true))
			picker.custom_minimum_size = Vector2(80, 30)
			picker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			picker.color = VoxelContentPack.color_of(get_value.call(), VoxelContentPack.color_of(field.get("default", [0.65, 0.72, 0.82, 1.0])))
			picker.color_changed.connect(func(value: Color) -> void:
				set_value.call(VoxelContentPack.acolor(value))
			)
			return picker
		"vec3":
			var row := Ui.hbox(4)
			var spins: Array = []
			var vec := VoxelContentPack.v3(get_value.call(), VoxelContentPack.v3(field.get("default", [0, 0, 0])))
			for axis in 3:
				var spin := Ui.spin(
					float(field.get("min", -100.0)),
					float(field.get("max", 100.0)),
					float(field.get("step", 0.1)),
					vec[axis],
					int(field.get("decimals", 2 if float(field.get("step", 0.1)) < 1.0 else 0)))
				spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				spin.prefix = ["X", "Y", "Z"][axis]
				row.add_child(spin)
				spins.append(spin)
			for spin in spins:
				(spin as SpinBox).value_changed.connect(func(_value: float) -> void:
					set_value.call([spins[0].value, spins[1].value, spins[2].value])
				)
			return row
		"option":
			var option := OptionButton.new()
			option.focus_mode = Control.FOCUS_NONE
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for choice_variant in field.get("choices", []):
				if choice_variant is Dictionary:
					option.add_item(str(choice_variant.get("label", choice_variant.get("id", ""))))
					option.set_item_metadata(option.item_count - 1, str(choice_variant.get("id", "")))
				else:
					option.add_item(str(choice_variant))
					option.set_item_metadata(option.item_count - 1, str(choice_variant))
			VoxelCreatorUi.option_select(option, str(get_value.call()))
			option.item_selected.connect(func(_int_index: int) -> void:
				set_value.call(VoxelCreatorUi.option_value(option))
			)
			return option
		"content_ref":
			var option := _make_option_button(str(field.get("content", "voxel")), str(get_value.call()), field)
			option.item_selected.connect(func(_int_index: int) -> void:
				set_value.call(VoxelCreatorUi.option_value(option))
			)
			return option
		"prefab_ref":
			var prefab_row := Ui.hbox(4)
			var prefab_option := OptionButton.new()
			prefab_option.focus_mode = Control.FOCUS_NONE
			prefab_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prefab_row.add_child(prefab_option)
			_populate_prefab_choice_list(prefab_option, str(get_value.call()) if get_value.call() != null else "")
			prefab_option.item_selected.connect(func(_int_index: int) -> void:
				set_value.call(VoxelCreatorUi.option_value(prefab_option))
			)
			var prefab_refresh := Ui.button("", false, false, true)
			prefab_refresh.custom_minimum_size = Vector2(30, 28)
			Icons.apply_icon(prefab_refresh, "open", "Actualiser la liste des prefabs", 15)
			prefab_refresh.pressed.connect(func() -> void:
				_populate_prefab_choice_list(prefab_option, str(get_value.call()) if get_value.call() != null else "")
			)
			prefab_row.add_child(prefab_refresh)
			if bool(field.get("allow_create", false)):
				var prefab_create := Ui.button("", false, false, true)
				prefab_create.custom_minimum_size = Vector2(30, 28)
				Icons.apply_icon(prefab_create, "new", "Créer ce prefab dans le Studio", 15)
				prefab_create.pressed.connect(func() -> void:
					var prefix := str(field.get("new_prefab_prefix", "prefab_"))
					var suffix := _selected_id if _selected_id != "" else "nouveau"
					var suggested := VoxelContentPack.slug(prefix + suffix, "prefab")
					if VayloraCreator.request_new_prefab(suggested):
						notify_changed("Prefab « %s » créé — construisez-le puis enregistrez-le, revenez ici et actualisez la liste." % suggested, true)
				)
				prefab_row.add_child(prefab_create)
			return prefab_row
		"string_list":
			return _build_nested_string_list(field, get_value, set_value, on_change)
		"content_ref_list":
			return _build_nested_content_ref_list(field, get_value, set_value, on_change)
		"list":
			return _build_nested_list(field, get_value, set_value, on_change)
		_:
			var line := Ui.line_edit(str(get_value.call()) if get_value.call() != null else "", str(field.get("placeholder", "")))
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.text_changed.connect(func(text: String) -> void:
				set_value.call(text.strip_edges())
			)
			return line


func _build_nested_string_list(field: Dictionary, get_value: Callable, set_value: Callable, _on_change: Callable) -> Control:
	var root := Ui.vbox(4)
	var key := str(field.get("key", "list"))
	var rebuild_holder: Array = [Callable()]
	root.tree_exiting.connect(func() -> void: rebuild_holder[0] = Callable())
	rebuild_holder[0] = func() -> void:
		Ui.clear(root)
		var values: Array = get_value.call() if get_value.call() is Array else []
		for index in values.size():
			var row := Ui.hbox(4)
			root.add_child(row)
			var line := Ui.line_edit(str(values[index]), str(field.get("item_placeholder", "")))
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var row_index := index
			line.text_changed.connect(func(text: String) -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current[row_index] = text.strip_edges()
					set_value.call(current)
			)
			row.add_child(line)
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(30, 28)
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current.remove_at(row_index)
					set_value.call(current)
					rebuild_holder[0].call()
			)
			row.add_child(remove_button)
		var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
		add_button.name = "NestedAddString_%s" % key
		add_button.pressed.connect(func() -> void:
			var current: Array = get_value.call() if get_value.call() is Array else []
			current.append("")
			set_value.call(current)
			rebuild_holder[0].call()
		)
		root.add_child(add_button)
	rebuild_holder[0].call()
	return root


func _build_nested_content_ref_list(field: Dictionary, get_value: Callable, set_value: Callable, _on_change: Callable) -> Control:
	var root := Ui.vbox(4)
	var key := str(field.get("key", "refs"))
	var target_type := str(field.get("content", "voxel"))
	var rebuild_holder: Array = [Callable()]
	root.tree_exiting.connect(func() -> void: rebuild_holder[0] = Callable())
	rebuild_holder[0] = func() -> void:
		Ui.clear(root)
		var values: Array = get_value.call() if get_value.call() is Array else []
		for index in values.size():
			var row := Ui.hbox(4)
			root.add_child(row)
			var option := _make_option_button(target_type, str(values[index]), field)
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			option.name = "NestedRef_%s_%d" % [key, index]
			var row_index := index
			option.item_selected.connect(func(_choice: int) -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current[row_index] = VoxelCreatorUi.option_value(option)
					set_value.call(current)
			)
			row.add_child(option)
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(30, 28)
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if row_index < current.size():
					current.remove_at(row_index)
					set_value.call(current)
					rebuild_holder[0].call()
			)
			row.add_child(remove_button)
		var current_now: Array = get_value.call() if get_value.call() is Array else []
		var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
		add_button.name = "NestedAddRef_%s" % key
		add_button.disabled = _available_ref_ids(target_type, current_now).is_empty()
		add_button.pressed.connect(func() -> void:
			var current: Array = get_value.call() if get_value.call() is Array else []
			var candidates := _available_ref_ids(target_type, current)
			if candidates.is_empty():
				return
			current.append(candidates[0])
			set_value.call(current)
			rebuild_holder[0].call()
		)
		root.add_child(add_button)
	rebuild_holder[0].call()
	return root


func _build_nested_list(field: Dictionary, get_value: Callable, set_value: Callable, on_change: Callable) -> Control:
	var root := Ui.vbox(6)
	var key := str(field.get("key", "list"))
	var item_fields: Array = field.get("item_fields", [])
	var rebuild_holder: Array = [Callable()]
	root.tree_exiting.connect(func() -> void: rebuild_holder[0] = Callable())
	rebuild_holder[0] = func() -> void:
		Ui.clear(root)
		var values: Array = get_value.call() if get_value.call() is Array else []
		if values.is_empty():
			root.add_child(Ui.wrapped_muted(str(field.get("empty_text", "Aucun élément."))))
		for index in values.size():
			if not (values[index] is Dictionary):
				values[index] = {}
			var item: Dictionary = values[index]
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var card_box := Ui.vbox(5)
			card.add_child(card_box)
			root.add_child(card)
			var header := Ui.hbox(4)
			var item_title := str(field.get("item_title", "Élément"))
			var title_text := "%s %d" % [item_title, index + 1]
			var title_field := str(field.get("item_title_field", ""))
			if title_field != "":
				var suffix := _item_title_display(item, item_fields, title_field)
				if suffix != "":
					title_text += " — " + suffix
			var title_label := Ui.label(title_text, "BoldLabel")
			title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title_label.clip_text = true
			header.add_child(title_label)
			var item_index := index
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(28, 28)
			remove_button.name = "NestedRemoveList_%s_%d" % [key, item_index]
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = get_value.call() if get_value.call() is Array else []
				if item_index < current.size():
					current.remove_at(item_index)
					set_value.call(current)
					rebuild_holder[0].call()
			)
			header.add_child(remove_button)
			card_box.add_child(header)
			_build_record_fields(card_box, item_fields, item, on_change)
		var add_button := Ui.button(str(field.get("add_label", "Ajouter")), false, false, true)
		add_button.name = "NestedAddList_%s" % key
		add_button.pressed.connect(func() -> void:
			var current: Array = get_value.call() if get_value.call() is Array else []
			current.append(_default_item(item_fields, field, current.size()))
			set_value.call(current)
			rebuild_holder[0].call()
		)
		root.add_child(add_button)
	rebuild_holder[0].call()
	return root


# ---------------------------------------------------------------------------
# 9-team encounter composer
# ---------------------------------------------------------------------------

func _populate_team_picker(entry: Dictionary, root: VBoxContainer) -> void:
	var field: Dictionary = entry.get("field", {})
	var state: Array = entry["custom"]["state"]
	var content_type := str(field.get("content", D.TYPE_CREATURE))
	var max_members := int(field.get("max_members", D.MAX_TEAM_MEMBERS))
	var rebuild := func() -> void: _rebuild_custom(entry)
	var top_row := Ui.hbox(6)
	var fill_button := Ui.button("Copier l'équipe 1 dans les 9", false, false, true)
	fill_button.name = "TeamsCopyFirstAll"
	fill_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		if current.is_empty():
			return
		var source: Array = (current[0].get("creatures", []) as Array).duplicate()
		for team in current:
			(team as Dictionary)["creatures"] = source.duplicate()
		_commit_custom(entry)
		rebuild.call()
	)
	top_row.add_child(fill_button)
	var clear_all_button := Ui.button("Vider toutes les équipes", false, true)
	clear_all_button.name = "TeamsClearAll"
	clear_all_button.pressed.connect(func() -> void:
		var current: Array = entry["custom"]["state"]
		for team in current:
			(team as Dictionary)["creatures"] = []
		_commit_custom(entry)
		rebuild.call()
	)
	top_row.add_child(clear_all_button)
	root.add_child(top_row)
	for team_index in state.size():
		if not (state[team_index] is Dictionary):
			state[team_index] = {"creatures": []}
		var team: Dictionary = state[team_index]
		var members: Array = team.get("creatures", [])
		if not (members is Array):
			members = []
			team["creatures"] = members
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_box := Ui.vbox(5)
		card.add_child(card_box)
		root.add_child(card)
		var header := Ui.hbox(6)
		var title_label := Ui.label("Équipe %d" % (team_index + 1), "BoldLabel")
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(title_label)
		header.add_child(Ui.muted(D.team_tier_label(team_index)))
		header.add_child(Ui.badge("%d/%d" % [members.size(), max_members], Color("#34D399") if not members.is_empty() else Color("#64748B")))
		card_box.add_child(header)
		var t_index := team_index
		var members_box := Ui.vbox(4)
		card_box.add_child(members_box)
		if members.is_empty():
			members_box.add_child(Ui.wrapped_muted("— équipe vide —"))
		for member_index in members.size():
			var row := Ui.hbox(4)
			members_box.add_child(row)
			var option := _make_option_button(content_type, str(members[member_index]), {"empty_label": "(choisir une créature)"})
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			option.name = "TeamMember_%d_%d" % [team_index, member_index]
			var m_index := member_index
			option.item_selected.connect(func(_choice: int) -> void:
				var current: Array = entry["custom"]["state"]
				if t_index < current.size():
					var current_members: Array = (current[t_index] as Dictionary).get("creatures", [])
					if m_index < current_members.size():
						current_members[m_index] = VoxelCreatorUi.option_value(option)
						_commit_custom(entry)
			)
			row.add_child(option)
			var remove_button := Ui.button("", false, true)
			remove_button.custom_minimum_size = Vector2(30, 28)
			remove_button.name = "TeamRemove_%d_%d" % [team_index, member_index]
			Icons.apply_icon(remove_button, "delete", "Retirer", 15)
			remove_button.pressed.connect(func() -> void:
				var current: Array = entry["custom"]["state"]
				if t_index < current.size():
					var current_members: Array = (current[t_index] as Dictionary).get("creatures", [])
					if m_index < current_members.size():
						current_members.remove_at(m_index)
						_commit_custom(entry)
						rebuild.call()
			)
			row.add_child(remove_button)
		var actions_row := Ui.hbox(6)
		var add_member := Ui.button("+ Ajouter une créature", false, false, true)
		add_member.name = "TeamAdd_%d" % team_index
		add_member.disabled = members.size() >= max_members
		add_member.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if t_index < current.size():
				var current_members: Array = (current[t_index] as Dictionary).get("creatures", [])
				if current_members.size() < max_members:
					current_members.append("")
					_commit_custom(entry)
					rebuild.call()
		)
		actions_row.add_child(add_member)
		if team_index > 0:
			var copy_button := Ui.button("Copier équipe 1", false, false, true)
			copy_button.name = "TeamCopyFirst_%d" % team_index
			copy_button.pressed.connect(func() -> void:
				var current: Array = entry["custom"]["state"]
				if t_index < current.size() and not current.is_empty():
					var source: Array = ((current[0] as Dictionary).get("creatures", []) as Array).duplicate()
					(current[t_index] as Dictionary)["creatures"] = source
					_commit_custom(entry)
					rebuild.call()
			)
			actions_row.add_child(copy_button)
		var clear_button := Ui.button("Vider", false, true)
		clear_button.name = "TeamClear_%d" % team_index
		clear_button.pressed.connect(func() -> void:
			var current: Array = entry["custom"]["state"]
			if t_index < current.size():
				(current[t_index] as Dictionary)["creatures"] = []
				_commit_custom(entry)
				rebuild.call()
		)
		actions_row.add_child(clear_button)
		card_box.add_child(actions_row)


# ---------------------------------------------------------------------------
# Programmatic helpers (tests / scripts)
# ---------------------------------------------------------------------------

func get_selected_data() -> Dictionary:
	if pack == null or _selected_id == "":
		return {}
	return pack.get_content_def(content_type, _selected_id)


func team_add_member(team_index: int, creature_id: String = "", field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if team_index < 0 or team_index >= teams.size():
		return false
	var members: Array = teams[team_index]["creatures"]
	var max_members := int(field.get("max_members", D.MAX_TEAM_MEMBERS))
	if members.size() >= max_members:
		return false
	members.append(creature_id)
	return set_field_value(field_key, teams)


func team_remove_member(team_index: int, member_index: int, field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if team_index < 0 or team_index >= teams.size():
		return false
	var members: Array = teams[team_index]["creatures"]
	if member_index < 0 or member_index >= members.size():
		return false
	members.remove_at(member_index)
	return set_field_value(field_key, teams)


func team_clear(team_index: int, field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if team_index < 0 or team_index >= teams.size():
		return false
	teams[team_index]["creatures"] = []
	return set_field_value(field_key, teams)


func team_copy(from_index: int, to_index: int, field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if from_index < 0 or from_index >= teams.size() or to_index < 0 or to_index >= teams.size():
		return false
	teams[to_index]["creatures"] = (teams[from_index]["creatures"] as Array).duplicate()
	return set_field_value(field_key, teams)


func team_fill_empty_from_first(field_key: String = "teams") -> bool:
	var data := get_selected_data()
	if data.is_empty():
		return false
	var field := _find_field(field_key)
	var teams := _normalize_team_state(data.get(field_key, []), field)
	if teams.is_empty():
		return false
	var source: Array = (teams[0]["creatures"] as Array).duplicate()
	for index in range(1, teams.size()):
		if (teams[index]["creatures"] as Array).is_empty():
			teams[index]["creatures"] = source.duplicate()
	return set_field_value(field_key, teams)


func _find_field(key: String) -> Dictionary:
	for field_variant in _fields:
		if field_variant is Dictionary and str((field_variant as Dictionary).get("key", "")) == key:
			return field_variant
	return {}


func _set_enabled_recursive(node: Node, enabled: bool) -> void:
	for child in node.get_children():
		if child is OptionButton:
			(child as OptionButton).disabled = not enabled
		elif child is BaseButton:
			(child as BaseButton).disabled = not enabled
		elif child is LineEdit:
			(child as LineEdit).editable = enabled
		elif child is TextEdit:
			(child as TextEdit).editable = enabled
		elif child is SpinBox:
			(child as SpinBox).editable = enabled
		_set_enabled_recursive(child, enabled)
