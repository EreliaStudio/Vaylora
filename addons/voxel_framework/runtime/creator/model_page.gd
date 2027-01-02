extends Control
## In-game Model editor: assemble parts through named articulation slots, edit transforms
## and preview animations.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")

var pack: VoxelContentPack
var creator = null

var _built := false
var _header_bar: PanelContainer
var _header_row: HBoxContainer
var _open_menu_button: MenuButton
var _new_button: Button
var _duplicate_button: Button
var _preview: VoxelPreviewStage
var _instance: VoxelModelInstance
var _name_edit: LineEdit
var _info_label: Label
var _validation_label: Label
var _message_label: Label
var _delete_button: Button
var _open_part_button: Button
var _nodes_list: VBoxContainer
var _node_props: VBoxContainer
var _node_summary: Label
var _add_part_select: OptionButton
var _add_parent_select: OptionButton
var _add_slot_select: OptionButton
var _add_node_button: Button
var _delete_node_button: Button
var _anim_select: OptionButton
var _play_button: Button
var _stop_button: Button
var _anim_label: Label

var _selected_id := ""
var _selected_node := -1
var _preview_anim_id := ""
var _playing_preview := false
var _updating := false
var _preview_initialized := false
var _mesh_cache: Dictionary = {}


func setup(p_pack: VoxelContentPack, p_creator) -> void:
	pack = p_pack
	creator = p_creator
	if not _built:
		_build()
		_built = true
	_refresh_list()
	var ids := _sorted_ids()
	if _selected_id != "" and pack.model_defs.has(_selected_id):
		_select(_selected_id, false)
	elif not ids.is_empty():
		_select(str(ids[0]), true)
	else:
		_selected_id = ""
		_refresh_all()


func on_shown() -> void:
	_mesh_cache.clear()
	_refresh_list()
	_refresh_all()


func _sorted_ids() -> Array:
	var ids: Array = pack.model_defs.keys()
	ids.sort()
	return ids


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	var root := Ui.hbox(12)
	margin.add_child(root)

	# ---- Center: viewport-first workspace with document bar ----
	var center_panel := Ui.panel("InspectorPanel")
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center_panel)
	var center_box := Ui.vbox(0)
	center_panel.add_child(center_box)
	_build_document_bar(center_box)
	var preview_wrap := Control.new()
	preview_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_wrap.clip_contents = true
	center_box.add_child(preview_wrap)
	_preview = VoxelPreviewStage.new()
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_wrap.add_child(_preview)
	var hint_top := Ui.label("APERÇU DU MODÈLE", "SectionLabel")
	hint_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_top.position = Vector2(14, 10)
	preview_wrap.add_child(hint_top)
	var hint := Ui.muted("Clic droit glisser : orbiter  ·  Molette : zoom")
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(14, 34)
	preview_wrap.add_child(hint)
	var anim_bar := Ui.panel("PageBar")
	anim_bar.custom_minimum_size.y = 46
	center_box.add_child(anim_bar)
	var anim_row := Ui.hbox(8)
	anim_bar.add_child(anim_row)
	anim_row.add_child(Ui.muted("Animation"))
	_anim_select = Ui.option([], "")
	_anim_select.custom_minimum_size.x = 190
	_anim_select.item_selected.connect(_on_anim_selected)
	anim_row.add_child(_anim_select)
	_play_button = Ui.button("Lire", true)
	_play_button.pressed.connect(_on_play_preview)
	anim_row.add_child(_play_button)
	_stop_button = Ui.button("Stop")
	_stop_button.pressed.connect(_on_stop_preview)
	anim_row.add_child(_stop_button)
	_anim_label = Ui.muted("")
	anim_row.add_child(_anim_label)

	# ---- Right ----
	var right := Ui.panel()
	right.custom_minimum_size.x = 392
	root.add_child(right)
	var right_scroll := Ui.scroll()
	right.add_child(right_scroll)
	var props := Ui.vbox(8)
	props.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(props)
	props.add_child(Ui.section("PROPRIÉTÉS"))
	props.add_child(Ui.muted("Clé du nom" if VoxelTranslations.key_mode else "Nom affiché"))
	_name_edit = Ui.line_edit("", "Nom du modèle")
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.focus_exited.connect(func() -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	props.add_child(_name_edit)
	_info_label = Ui.muted("")
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_info_label)
	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_validation_label)
	props.add_child(Ui.divider())

	props.add_child(Ui.section("HIÉRARCHIE DES NŒUDS"))
	_nodes_list = Ui.vbox(3)
	props.add_child(_nodes_list)
	_node_summary = Ui.muted("Sélectionnez un nœud pour le modifier.")
	props.add_child(_node_summary)
	_node_props = Ui.vbox(6)
	props.add_child(_node_props)
	_delete_node_button = Ui.button("Supprimer le nœud et ses enfants", false, true)
	_delete_node_button.pressed.connect(_on_delete_node)
	props.add_child(_delete_node_button)
	props.add_child(Ui.divider())

	props.add_child(Ui.section("AJOUTER UN NŒUD"))
	_add_part_select = Ui.option([], "")
	props.add_child(_labeled("Partie", _add_part_select))
	_add_parent_select = Ui.option([], "")
	_add_parent_select.item_selected.connect(func(_i): _refresh_add_slots())
	props.add_child(_labeled("Parent", _add_parent_select))
	_add_slot_select = Ui.option([], "")
	props.add_child(_labeled("Slot", _add_slot_select))
	_add_node_button = Ui.button("Ajouter le nœud", true)
	_add_node_button.pressed.connect(_on_add_node)
	props.add_child(_add_node_button)
	props.add_child(Ui.divider())
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)
	props.add_child(Ui.divider())
	var tip := Ui.muted("Chaque nœud référence une partie. Un nœud enfant est attaché à un slot de son parent ; c'est ce joint qui tourne pendant les animations.")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(tip)


func _build_document_bar(parent: Control) -> void:
	_header_bar = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0A1424")
	style.border_color = Color("#223652")
	style.border_width_bottom = 1
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	_header_bar.add_theme_stylebox_override("panel", style)
	parent.add_child(_header_bar)
	_header_row = Ui.hbox(6)
	_header_bar.add_child(_header_row)
	_open_menu_button = MenuButton.new()
	_open_menu_button.custom_minimum_size = Vector2(36, 30)
	Icons.apply_menu_icon(_open_menu_button, "open", "Ouvrir un modèle", 20)
	var popup := _open_menu_button.get_popup()
	popup.about_to_popup.connect(func(): _populate_open_menu(popup))
	popup.index_pressed.connect(func(index):
		var model_id := str(popup.get_item_metadata(index))
		if pack.model_defs.has(model_id):
			_select(model_id, true)
	)
	_header_row.add_child(_open_menu_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_row.add_child(spacer)
	_new_button = _header_action_button("new", "Nouveau modèle", false, _on_new)
	_duplicate_button = _header_action_button("duplicate", "Dupliquer le modèle", false, _on_duplicate)
	_delete_button = _header_action_button("delete", "Supprimer le modèle", true, _on_delete)
	_open_part_button = _header_action_button("voxel", "Ouvrir l'éditeur Partie", false, _open_part_editor)


func _header_action_button(icon_name: String, tooltip: String, danger: bool, callback: Callable) -> Button:
	var btn := Ui.button("", false, danger)
	btn.custom_minimum_size = Vector2(36, 30)
	Icons.apply_icon(btn, icon_name, tooltip, 20)
	btn.pressed.connect(callback)
	_header_row.add_child(btn)
	return btn


func _populate_open_menu(popup: PopupMenu) -> void:
	popup.clear()
	var ids := _sorted_ids()
	if ids.is_empty():
		popup.add_item("Aucun modèle", 0)
		popup.set_item_disabled(0, true)
		return
	for id_variant in ids:
		var id := str(id_variant)
		var def: Dictionary = pack.model_defs[id]
		var idx := popup.item_count
		popup.add_radio_check_item(pack.content_display_name(def, id), idx)
		popup.set_item_metadata(idx, id)
		if id == _selected_id:
			popup.set_item_checked(idx, true)


func _open_part_editor() -> void:
	if creator != null and creator.has_method("open_page"):
		creator.open_page("part")


func _labeled(text: String, control: Control) -> HBoxContainer:
	var row := Ui.hbox(6)
	var lbl := Ui.muted(text)
	lbl.custom_minimum_size.x = 76
	row.add_child(lbl)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


# ---------------------------------------------------------------------------
# Data helpers
# ---------------------------------------------------------------------------

func _def() -> Dictionary:
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		return {}
	return pack.model_defs[_selected_id]


func _nodes() -> Array:
	var d := _def()
	if not d.has("nodes"):
		d["nodes"] = []
	return d["nodes"]


func _part_slots(part_id: String) -> Array:
	var result: Array = []
	if not pack.part_defs.has(part_id):
		return result
	for slot in pack.part_defs[part_id].get("slots", []):
		if slot is Dictionary:
			result.append(str(slot.get("name", "")))
	return result


func _node_name_unique(base: String, ignore_index: int = -1) -> String:
	var used: Dictionary = {}
	var nodes := _nodes()
	for i in nodes.size():
		if i != ignore_index:
			used[str(nodes[i].get("name", ""))] = true
	var candidate := VoxelContentPack.slug(base, "node")
	if not used.has(candidate):
		return candidate
	var index := 2
	while used.has("%s_%d" % [candidate, index]):
		index += 1
	return "%s_%d" % [candidate, index]


func _node_depth(index: int) -> int:
	var nodes := _nodes()
	var depth := 0
	var cursor := index
	var guard := 0
	while cursor >= 0 and cursor < nodes.size() and guard < 64:
		cursor = int(nodes[cursor].get("parent", -1))
		depth += 1
		guard += 1
	return depth - 1


func _descendants(index: int) -> Array:
	var nodes := _nodes()
	var result: Array = [index]
	var changed := true
	while changed:
		changed = false
		for i in nodes.size():
			if result.has(i):
				continue
			if result.has(int(nodes[i].get("parent", -1))):
				result.append(i)
				changed = true
	return result


# ---------------------------------------------------------------------------
# Lists and selection
# ---------------------------------------------------------------------------

func _refresh_list() -> void:
	var has_model := _selected_id != "" and pack.model_defs.has(_selected_id)
	if _open_menu_button != null:
		_open_menu_button.disabled = pack.model_defs.is_empty()
	if _duplicate_button != null:
		_duplicate_button.disabled = not has_model
	if _delete_button != null:
		_delete_button.disabled = not has_model
	if _open_part_button != null:
		_open_part_button.disabled = not has_model


func _select(id: String, reset_camera: bool) -> void:
	if not pack.model_defs.has(id):
		return
	if id != _selected_id:
		_preview_anim_id = ""
		_playing_preview = false
	_selected_id = id
	_selected_node = -1
	_message_label.text = ""
	_preview_initialized = false if reset_camera else _preview_initialized
	_refresh_list()
	_refresh_all()
	if reset_camera or not _preview_initialized:
		_frame_camera()


func _frame_camera() -> void:
	_preview.target = Vector3(0.0, 2.0, 0.0)
	_preview.distance = 9.6
	_preview.yaw = deg_to_rad(35.0)
	_preview.pitch = deg_to_rad(-16.0)
	_preview._update_camera()
	_preview_initialized = true


func _refresh_all() -> void:
	_updating = true
	var has_model := _selected_id != "" and pack.model_defs.has(_selected_id)
	var def: Dictionary = pack.model_defs.get(_selected_id, {}) if has_model else {}
	_name_edit.editable = has_model
	_delete_button.disabled = not has_model
	_duplicate_button.disabled = not has_model
	_open_part_button.disabled = not has_model
	_open_menu_button.disabled = pack.model_defs.is_empty()
	_name_edit.text = str(def.get("name", _selected_id)) if has_model else ""
	_updating = false
	_rebuild_nodes_list()
	_rebuild_node_props()
	_rebuild_add_controls()
	_rebuild_anim_select()
	_refresh_preview()
	_update_validation()
	if creator != null:
		creator.notify_changed("", false)


func _rebuild_nodes_list() -> void:
	Ui.clear(_nodes_list)
	var nodes := _nodes()
	for i in nodes.size():
		var node: Dictionary = nodes[i]
		var depth := maxi(0, _node_depth(i))
		var prefix := "  ".repeat(depth) + ("└ " if depth > 0 else "")
		var parent := int(node.get("parent", -1))
		var slot_part := "" if parent < 0 else "  ←  slot " + str(node.get("slot", ""))
		var text := "%s%s  [%s]%s" % [prefix, str(node.get("name", "node")), str(node.get("part_id", "")), slot_part]
		var btn := Ui.list_button(text, i == _selected_node, func():
			_selected_node = i
			_rebuild_nodes_list()
			_rebuild_node_props()
			_refresh_add_controls_selection()
		)
		_nodes_list.add_child(btn)


func _rebuild_node_props() -> void:
	Ui.clear(_node_props)
	var nodes := _nodes()
	_delete_node_button.disabled = _selected_node < 0 or _selected_node >= nodes.size()
	if _selected_node < 0 or _selected_node >= nodes.size():
		_node_summary.text = "Aucun nœud sélectionné." if nodes.is_empty() else "Sélectionnez un nœud dans la hiérarchie."
		return
	var node: Dictionary = nodes[_selected_node]
	var parent := int(node.get("parent", -1))
	_node_summary.text = "Nœud « %s » · %s" % [str(node.get("name", "node")), "racine" if parent < 0 else "enfant"]
	var name_row := Ui.hbox(6)
	var name_lbl := Ui.muted("Nom")
	name_lbl.custom_minimum_size.x = 76
	name_row.add_child(name_lbl)
	var name_edit := Ui.line_edit(str(node.get("name", "node")), "nom du nœud")
	name_edit.text_submitted.connect(func(text):
		if _updating:
			return
		var new_name := _node_name_unique(text, _selected_node)
		node["name"] = new_name
		_node_structural_changed(false)
		_rebuild_nodes_list()
		_rebuild_node_props()
	)
	name_edit.focus_exited.connect(func():
		if _updating or not is_instance_valid(name_edit):
			return
		var new_name := _node_name_unique(name_edit.text, _selected_node)
		if new_name != str(node.get("name", "")):
			node["name"] = new_name
			_node_structural_changed(false)
			_rebuild_nodes_list()
			_rebuild_node_props()
	)
	name_row.add_child(name_edit)
	_node_props.add_child(name_row)

	var part_select := Ui.option(pack.part_defs.keys(), str(node.get("part_id", "")))
	part_select.item_selected.connect(func(_i):
		var new_part := Ui.option_value(part_select)
		node["part_id"] = new_part
		if parent >= 0:
			var slots := _part_slots(new_part)
			if not slots.has(str(node.get("slot", ""))) and not slots.is_empty():
				node["slot"] = str(slots[0])
		_node_structural_changed(true)
		_rebuild_node_props()
	)
	_node_props.add_child(_labeled("Partie", part_select))

	# Parent selector (cannot pick self or a descendant).
	var parent_select := Ui.option([], "")
	parent_select.add_item("— Racine —", 0)
	parent_select.set_item_metadata(0, "-1")
	var forbidden := _descendants(_selected_node)
	for i in nodes.size():
		if forbidden.has(i):
			continue
		parent_select.add_item("%d · %s" % [i + 1, str(nodes[i].get("name", "node"))], parent_select.item_count)
		parent_select.set_item_metadata(parent_select.item_count - 1, str(i))
		if i == parent:
			parent_select.select(parent_select.item_count - 1)
	if parent < 0:
		parent_select.select(0)
	parent_select.item_selected.connect(func(_i):
		var new_parent := int(Ui.option_value(parent_select))
		node["parent"] = new_parent
		if new_parent < 0:
			node["slot"] = ""
		else:
			var slots := _part_slots(str(nodes[new_parent].get("part_id", "")))
			if not slots.has(str(node.get("slot", ""))) and not slots.is_empty():
				node["slot"] = str(slots[0])
		_node_structural_changed(true)
		_rebuild_nodes_list()
		_rebuild_node_props()
	)
	_node_props.add_child(_labeled("Parent", parent_select))

	if parent >= 0:
		var slot_select := Ui.option(_part_slots(str(nodes[parent].get("part_id", ""))), str(node.get("slot", "")))
		slot_select.item_selected.connect(func(_i):
			node["slot"] = Ui.option_value(slot_select)
			_node_structural_changed(false)
			_rebuild_nodes_list()
		)
		_node_props.add_child(_labeled("Slot", slot_select))

	_node_props.add_child(Ui.vec3_row("Position", VoxelContentPack.v3(node.get("position", [0, 0, 0])), -8.0, 8.0, 0.05, func(v):
		node["position"] = VoxelContentPack.a3(v)
		_node_value_changed()
	))
	_node_props.add_child(Ui.vec3_row("Rotation", VoxelContentPack.v3(node.get("rotation", [0, 0, 0])), -180.0, 180.0, 5.0, func(v):
		node["rotation"] = VoxelContentPack.a3(v)
		_node_value_changed()
	))
	_node_props.add_child(Ui.vec3_row("Échelle", VoxelContentPack.v3(node.get("scale", [1, 1, 1]), Vector3.ONE), 0.05, 6.0, 0.05, func(v):
		node["scale"] = VoxelContentPack.a3(v)
		_node_value_changed()
	))


func _rebuild_add_controls() -> void:
	Ui.clear_option(_add_part_select)
	var part_ids: Array = pack.part_defs.keys()
	part_ids.sort()
	for id in part_ids:
		_add_part_select.add_item(pack.content_display_name(pack.part_defs[id], str(id)), _add_part_select.item_count)
		_add_part_select.set_item_metadata(_add_part_select.item_count - 1, str(id))
	_add_node_button.disabled = part_ids.is_empty()
	_rebuild_add_parent_options()
	_refresh_add_slots()


func _rebuild_add_parent_options() -> void:
	Ui.clear_option(_add_parent_select)
	var nodes := _nodes()
	_add_parent_select.add_item("— Racine —", 0)
	_add_parent_select.set_item_metadata(0, "-1")
	var default_index := 0
	for i in nodes.size():
		_add_parent_select.add_item("%d · %s" % [i + 1, str(nodes[i].get("name", "node"))], _add_parent_select.item_count)
		_add_parent_select.set_item_metadata(_add_parent_select.item_count - 1, str(i))
		if i == _selected_node:
			default_index = _add_parent_select.item_count - 1
	_add_parent_select.select(default_index)
	_add_parent_select.disabled = nodes.is_empty()


func _refresh_add_controls_selection() -> void:
	# Pre-select the selected node as parent for the next added node.
	var nodes := _nodes()
	if _selected_node >= 0 and _selected_node < nodes.size():
		for i in _add_parent_select.item_count:
			if str(_add_parent_select.get_item_metadata(i)) == str(_selected_node):
				_add_parent_select.select(i)
				break
	_refresh_add_slots()


func _refresh_add_slots() -> void:
	Ui.clear_option(_add_slot_select)
	var parent_index := int(Ui.option_value(_add_parent_select)) if _add_parent_select.item_count > 0 else -1
	if parent_index < 0:
		_add_slot_select.add_item("— (racine) —")
		_add_slot_select.set_item_metadata(0, "")
		_add_slot_select.disabled = true
		return
	var nodes := _nodes()
	if parent_index < 0 or parent_index >= nodes.size():
		return
	var slots := _part_slots(str(nodes[parent_index].get("part_id", "")))
	if slots.is_empty():
		_add_slot_select.add_item("— aucun slot —")
		_add_slot_select.set_item_metadata(0, "")
		_add_slot_select.disabled = true
		return
	for slot in slots:
		_add_slot_select.add_item(str(slot), _add_slot_select.item_count)
		_add_slot_select.set_item_metadata(_add_slot_select.item_count - 1, str(slot))
	_add_slot_select.disabled = false


func _rebuild_anim_select() -> void:
	Ui.clear_option(_anim_select)
	_anim_select.add_item("— Aucune —")
	_anim_select.set_item_metadata(0, "")
	var valid_ids: Array = []
	var ids: Array = pack.anim_defs.keys()
	ids.sort()
	for id in ids:
		var def: Dictionary = pack.anim_defs[id]
		if str(def.get("model", "")) == _selected_id:
			valid_ids.append(str(id))
			_anim_select.add_item(pack.content_display_name(def, str(id)), _anim_select.item_count)
			_anim_select.set_item_metadata(_anim_select.item_count - 1, str(id))
	if not valid_ids.has(_preview_anim_id):
		_preview_anim_id = ""
		_playing_preview = false
	for i in _anim_select.item_count:
		if str(_anim_select.get_item_metadata(i)) == _preview_anim_id:
			_anim_select.select(i)
			break
	_anim_select.disabled = ids.is_empty()
	_play_button.disabled = _preview_anim_id == ""
	_stop_button.disabled = _preview_anim_id == ""
	_anim_label.text = "Aucune animation liée à ce modèle." if valid_ids.is_empty() else ("Lecture : %s" % _preview_anim_id if _playing_preview else "Arrêtée")


func _on_anim_selected(index: int) -> void:
	_preview_anim_id = str(_anim_select.get_item_metadata(index))
	_playing_preview = _preview_anim_id != ""
	_update_anim_controls()
	if _instance != null and _playing_preview and _preview_anim_id != "":
		_instance.play(_preview_anim_id)
	elif _instance != null:
		_instance.stop_animation()


func _on_play_preview() -> void:
	if _preview_anim_id == "":
		return
	_playing_preview = true
	if _instance != null:
		_instance.play(_preview_anim_id)
	_update_anim_controls()


func _on_stop_preview() -> void:
	_playing_preview = false
	if _instance != null:
		_instance.stop_animation()
	_update_anim_controls()


func _update_anim_controls() -> void:
	_play_button.disabled = _preview_anim_id == ""
	_stop_button.disabled = _preview_anim_id == ""
	_anim_label.text = "Aucune animation liée à ce modèle." if _preview_anim_id == "" else ("Lecture : %s" % _preview_anim_id if _playing_preview else "Arrêtée")


# ---------------------------------------------------------------------------
# Structural changes
# ---------------------------------------------------------------------------

func _node_structural_changed(rebuild_add: bool) -> void:
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_nodes_list()
	_rebuild_node_props()
	if rebuild_add:
		_rebuild_add_parent_options()
		_refresh_add_slots()
	_rebuild_anim_select()
	_refresh_preview()
	_update_validation()


func _node_value_changed() -> void:
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_preview()
	_update_validation()


func _on_add_node() -> void:
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		return
	if pack.part_defs.is_empty():
		_message_label.text = "Créez d'abord une partie dans l'éditeur Partie."
		_message_label.add_theme_color_override("font_color", Color("#F87171"))
		return
	var part_id := Ui.option_value(_add_part_select)
	if part_id == "":
		return
	var parent_index := int(Ui.option_value(_add_parent_select))
	var slot_name := ""
	var nodes := _nodes()
	if parent_index >= 0:
		if parent_index >= nodes.size():
			return
		var parent_part := str(nodes[parent_index].get("part_id", ""))
		var slots := _part_slots(parent_part)
		if slots.is_empty():
			_message_label.text = "La partie parente n'a aucun slot d'articulation."
			_message_label.add_theme_color_override("font_color", Color("#F87171"))
			return
		slot_name = Ui.option_value(_add_slot_select)
		if not slots.has(slot_name):
			slot_name = str(slots[0])
	elif nodes.size() > 0:
		parent_index = -1
	var node := {
		"name": _node_name_unique(part_id),
		"part_id": part_id,
		"parent": parent_index,
		"slot": slot_name,
		"position": [0.0, 0.0, 0.0],
		"rotation": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
	}
	nodes.append(node)
	_selected_node = nodes.size() - 1
	_message_label.text = "Nœud « %s » ajouté." % node["name"]
	_message_label.add_theme_color_override("font_color", Color("#34D399"))
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_nodes_list()
	_rebuild_node_props()
	_rebuild_add_parent_options()
	_refresh_add_slots()
	_rebuild_anim_select()
	_refresh_preview()
	_update_validation()


func _on_delete_node() -> void:
	if _selected_node < 0:
		return
	var nodes := _nodes()
	if _selected_node >= nodes.size():
		return
	var remove_set := _descendants(_selected_node)
	var mapping: Dictionary = {}
	var new_nodes: Array = []
	for i in nodes.size():
		if remove_set.has(i):
			continue
		mapping[i] = new_nodes.size()
		var node: Dictionary = (nodes[i] as Dictionary).duplicate(true)
		var parent := int(node.get("parent", -1))
		if parent >= 0:
			node["parent"] = mapping.get(parent, -1)
		new_nodes.append(node)
	var removed_count := nodes.size() - new_nodes.size()
	pack.model_defs[_selected_id]["nodes"] = new_nodes
	_selected_node = -1
	_message_label.text = "%d nœud(s) supprimé(s)." % removed_count
	_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_nodes_list()
	_rebuild_node_props()
	_rebuild_add_parent_options()
	_refresh_add_slots()
	_rebuild_anim_select()
	_refresh_preview()
	_update_validation()


# ---------------------------------------------------------------------------
# Preview & validation
# ---------------------------------------------------------------------------

func _refresh_preview() -> void:
	if _preview == null:
		return
	_preview.clear_content()
	_instance = null
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		return
	if pack.model_defs[_selected_id].get("nodes", []).is_empty():
		return
	var snapshot: Dictionary = pack.build_snapshot(true)
	var model: VoxelModel = pack.build_model(_selected_id)
	_instance = VoxelModelInstance.new()
	_instance.name = "ModelPreview"
	_instance.setup(model, snapshot["parts"], snapshot["animations"], _mesh_cache)
	_preview.get_content_root().add_child(_instance)
	if _playing_preview and _preview_anim_id != "":
		_instance.play(_preview_anim_id)


func _update_validation() -> void:
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		_info_label.text = "Aucun modèle."
		_validation_label.text = ""
		return
	var nodes := _nodes()
	_info_label.text = "%d nœud(s) · %d partie(s) disponible(s) · %d animation(s) liée(s)" % [nodes.size(), pack.part_defs.size(), _count_model_animations()]
	var model := pack.build_model(_selected_id)
	var errors: Array = model.validate()
	for node in nodes:
		var part_id := str(node.get("part_id", ""))
		if not pack.part_defs.has(part_id):
			errors.append("partie « %s » introuvable" % part_id)
		else:
			var parent := int(node.get("parent", -1))
			if parent >= 0 and parent < nodes.size():
				var parent_part := str(nodes[parent].get("part_id", ""))
				if pack.part_defs.has(parent_part) and not _part_slots(parent_part).has(str(node.get("slot", ""))):
					errors.append("slot « %s » introuvable sur %s" % [str(node.get("slot", "")), parent_part])
	if errors.is_empty():
		_validation_label.text = "Modèle valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_validation_label.text = "%d erreur(s) : %s" % [errors.size(), " · ".join(errors.slice(0, 2))]
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))


func _count_model_animations() -> int:
	var count := 0
	for id in pack.anim_defs:
		if str(pack.anim_defs[id].get("model", "")) == _selected_id:
			count += 1
	return count


# ---------------------------------------------------------------------------
# Name / CRUD
# ---------------------------------------------------------------------------

func _on_name_changed(text: String) -> void:
	if _updating or _selected_id == "" or not pack.model_defs.has(_selected_id):
		return
	pack.model_defs[_selected_id]["name"] = text.strip_edges()
	if creator != null:
		creator.notify_changed("")


func _on_new() -> void:
	var id := VoxelContentPack.next_id("model", pack.model_defs)
	var nodes: Array = []
	var part_ids: Array = pack.part_defs.keys()
	part_ids.sort()
	if not part_ids.is_empty():
		var part_id := str(part_ids[0])
		nodes.append({
			"name": _node_name_unique(part_id),
			"part_id": part_id,
			"parent": -1,
			"slot": "",
			"position": [0.0, 0.0, 0.0],
			"rotation": [0.0, 0.0, 0.0],
			"scale": [1.0, 1.0, 1.0],
		})
	pack.model_defs[id] = {"id": id, "name": pack.make_content_display_name("model", id, "Modèle %d" % (pack.model_defs.size() + 1)), "nodes": nodes}
	pack.invalidate()
	_selected_id = ""
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Nouveau modèle créé." + ("" if not nodes.is_empty() else " Ajoutez une partie."))


func _on_duplicate() -> void:
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		return
	var source: Dictionary = pack.model_defs[_selected_id]
	var id := VoxelContentPack.next_id(str(_selected_id), pack.model_defs)
	var copy: Dictionary = source.duplicate(true)
	copy["id"] = id
	var base_name := str(source.get("name", _selected_id))
	copy["name"] = pack.make_content_display_name("model", id, base_name + " copie", base_name)
	pack.model_defs[id] = copy
	pack.invalidate()
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Modèle dupliqué.")


func _on_delete() -> void:
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		return
	pack.model_defs.erase(_selected_id)
	pack.invalidate()
	_selected_id = ""
	_selected_node = -1
	_refresh_list()
	var ids := _sorted_ids()
	if not ids.is_empty():
		_select(str(ids[0]), true)
	else:
		_refresh_all()
	if creator != null:
		creator.notify_changed("Modèle supprimé.")
