extends Control
## In-game Model editor: assemble parts through named articulation slots, edit transforms
## and preview animations.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")

const GIZMO_AXIS_COLORS := [Color("#F87171"), Color("#34D399"), Color("#38BDF8")]
const GIZMO_AXIS_LENGTH := 0.92
const GIZMO_RING_RADIUS := 0.86
const ANCHOR_SNAP_DISTANCE := 0.45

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
var _validation_label: Label
var _message_label: Label
var _delete_button: Button
var _open_part_button: Button
var _nodes_list: VBoxContainer
var _node_props: VBoxContainer
var _node_summary: Label
var _add_part_button: Button
var _explorer_overlay: Control
var _explorer_window: PanelContainer
var _explorer_search: LineEdit
var _explorer_folders_box: VBoxContainer
var _explorer_files_box: VBoxContainer
var _explorer_files_scroll: ScrollContainer
var _explorer_path_label: Label
var _explorer_selection_label: Label
var _explorer_add_button: Button
var _explorer_empty_label: Label
var _explorer_folder_id := "parts"
var _explorer_selected_id := ""
var _explorer_query := ""
var _explorer_folder_buttons: Dictionary = {}
var _explorer_file_rows: Dictionary = {}
var _explorer_empty_entries: Array = []
var _slot_markers: Array = []
var _root_anchor_markers: Array = []
var _central_anchor_marker: MeshInstance3D
var _slot_marker_gold_material: StandardMaterial3D
var _slot_marker_selected_material: StandardMaterial3D
var _root_anchor_material: StandardMaterial3D
var _selected_slot_marker_node := -1
var _selected_slot_marker_slot := ""
var _anchor_drag: Dictionary = {"active": false}
var _gizmo_mode_bar: HBoxContainer
var _gizmo_mode_buttons: Dictionary = {}
var _gizmo_root: Node3D
var _gizmo_groups: Dictionary = {}
var _gizmo_materials: Dictionary = {}
var _gizmo_mode := "translate"
var _gizmo_hover_axis := -1
var _gizmo_active_axis := -1
var _gizmo_pivot_world := Vector3.ZERO
var _gizmo_basis_world := Basis.IDENTITY
var _gizmo_scale := 1.0
var _gizmo_drag: Dictionary = {"active": false}

var _selected_id := ""
var _selected_node := -1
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


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if _explorer_overlay != null and _explorer_overlay.visible:
		var explorer_code := key_event.keycode if key_event.keycode != KEY_NONE else key_event.physical_keycode
		if explorer_code == KEY_ESCAPE:
			_close_part_explorer()
		elif explorer_code == KEY_ENTER or explorer_code == KEY_KP_ENTER:
			_confirm_explorer_selection()
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var code := key_event.keycode if key_event.keycode != KEY_NONE else key_event.physical_keycode
	match code:
		KEY_R:
			_set_gizmo_mode("rotate")
		KEY_T:
			_set_gizmo_mode("translate")
		KEY_E:
			_set_gizmo_mode("scale")
		KEY_DELETE:
			if _selected_node >= 0 and not bool(_anchor_drag.get("active", false)) and not bool(_gizmo_drag.get("active", false)):
				_delete_node_at(_selected_node)
		_:
			return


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
	_preview.clicked.connect(_on_preview_clicked)
	_preview.pointer_moved.connect(_on_preview_pointer_moved)
	_preview.pointer_released.connect(_on_preview_pointer_released)
	_preview.camera_changed.connect(_refresh_gizmo)
	var hint_top := Ui.label("APERÇU DU MODÈLE", "SectionLabel")
	hint_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_top.position = Vector2(14, 10)
	preview_wrap.add_child(hint_top)
	var hint := Ui.muted("Clic droit glisser : orbiter  ·  Molette : zoom")
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(14, 34)
	preview_wrap.add_child(hint)
	_gizmo_mode_bar = Ui.hbox(4)
	_gizmo_mode_bar.name = "GizmoModeBar"
	_gizmo_mode_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gizmo_mode_bar.alignment = BoxContainer.ALIGNMENT_END
	preview_wrap.add_child(_gizmo_mode_bar)
	_gizmo_mode_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_gizmo_mode_bar.offset_left = 12.0
	_gizmo_mode_bar.offset_right = -12.0
	_gizmo_mode_bar.offset_top = 8.0
	_gizmo_mode_bar.offset_bottom = 38.0
	for mode_def in [["translate", "Déplacer", "T"], ["rotate", "Pivoter", "R"], ["scale", "Échelle", "E"]]:
		var mode_id := str(mode_def[0])
		var mode_button := Ui.button(str(mode_def[1]), false, false, false)
		mode_button.name = "GizmoMode_" + mode_id
		mode_button.custom_minimum_size = Vector2(76, 26)
		mode_button.add_theme_font_size_override("font_size", 12)
		mode_button.tooltip_text = "Gizmo : %s (%s)" % [str(mode_def[1]).to_lower(), str(mode_def[2])]
		mode_button.pressed.connect(_set_gizmo_mode.bind(mode_id))
		_gizmo_mode_bar.add_child(mode_button)
		_gizmo_mode_buttons[mode_id] = mode_button
	_gizmo_mode_bar.visible = false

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
	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_validation_label)
	props.add_child(Ui.divider())

	props.add_child(Ui.section("PARTIES"))
	_nodes_list = Ui.vbox(6)
	props.add_child(_nodes_list)
	_add_part_button = Ui.button("Ajouter partie", true, false, false)
	_add_part_button.name = "AddPartButton"
	_add_part_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_add_part_button.custom_minimum_size = Vector2(200, 38)
	_add_part_button.add_theme_font_size_override("font_size", 14)
	_add_part_button.tooltip_text = "Ajouter une partie sur l'ancre centrale"
	_add_part_button.pressed.connect(_open_part_explorer)
	props.add_child(_add_part_button)
	props.add_child(Ui.divider())
	_node_summary = Ui.muted("")
	props.add_child(_node_summary)
	_node_props = Ui.vbox(6)
	props.add_child(_node_props)
	props.add_child(Ui.divider())
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)
	_build_part_explorer()


func _build_part_explorer() -> void:
	_explorer_overlay = Control.new()
	_explorer_overlay.name = "PartExplorerOverlay"
	_explorer_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_explorer_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_explorer_overlay.visible = false
	add_child(_explorer_overlay)
	var dim := ColorRect.new()
	dim.name = "ExplorerDim"
	dim.color = Color(0.02, 0.04, 0.07, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_explorer_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_explorer_overlay.add_child(center)
	_explorer_window = PanelContainer.new()
	_explorer_window.name = "PartExplorerWindow"
	_explorer_window.custom_minimum_size = Vector2(880, 560)
	var window_style := StyleBoxFlat.new()
	window_style.bg_color = Color("#0B1423")
	window_style.border_color = Color("#2E4A70")
	window_style.set_border_width_all(1)
	window_style.set_corner_radius_all(12)
	window_style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	window_style.shadow_size = 18
	_explorer_window.add_theme_stylebox_override("panel", window_style)
	center.add_child(_explorer_window)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_explorer_window.add_child(margin)
	var box := Ui.vbox(10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(box)
	var header := Ui.hbox(8)
	header.add_child(Ui.section("EXPLORATEUR DE PARTIES"))
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var close_btn := Ui.button("×", false, false, true)
	close_btn.name = "ExplorerClose"
	close_btn.custom_minimum_size = Vector2(30, 28)
	close_btn.tooltip_text = "Fermer"
	close_btn.pressed.connect(_close_part_explorer)
	header.add_child(close_btn)
	box.add_child(header)
	_explorer_search = Ui.line_edit("", "Rechercher par nom ou id…")
	_explorer_search.name = "ExplorerSearch"
	_explorer_search.clear_button_enabled = true
	_explorer_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_explorer_search.text_changed.connect(_on_explorer_search_changed)
	_explorer_search.text_submitted.connect(func(_text: String) -> void: _confirm_explorer_selection())
	box.add_child(_explorer_search)
	_explorer_path_label = Ui.muted("workspace / parts")
	_explorer_path_label.name = "ExplorerPath"
	box.add_child(_explorer_path_label)
	box.add_child(Ui.divider())
	var body := Ui.hbox(12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	var sidebar := PanelContainer.new()
	var side_style := StyleBoxFlat.new()
	side_style.bg_color = Color("#0D1A2E")
	side_style.border_color = Color("#223652")
	side_style.set_border_width_all(1)
	side_style.set_corner_radius_all(8)
	side_style.content_margin_left = 8.0
	side_style.content_margin_right = 8.0
	side_style.content_margin_top = 8.0
	side_style.content_margin_bottom = 8.0
	sidebar.add_theme_stylebox_override("panel", side_style)
	sidebar.custom_minimum_size.x = 190
	sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(sidebar)
	var side_box := Ui.vbox(6)
	sidebar.add_child(side_box)
	var root_row := Ui.hbox(4)
	var folder_icon := TextureRect.new()
	folder_icon.texture = Icons.texture("open")
	folder_icon.custom_minimum_size = Vector2(16, 16)
	folder_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	folder_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root_row.add_child(folder_icon)
	var root_label := Ui.label("workspace", "BodyLabel")
	root_label.add_theme_font_size_override("font_size", 13)
	root_row.add_child(root_label)
	side_box.add_child(root_row)
	var side_scroll := ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_box.add_child(side_scroll)
	_explorer_folders_box = Ui.vbox(3)
	_explorer_folders_box.name = "ExplorerFolders"
	_explorer_folders_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(_explorer_folders_box)
	var main_panel := PanelContainer.new()
	var main_style := StyleBoxFlat.new()
	main_style.bg_color = Color("#0D1A2E")
	main_style.border_color = Color("#223652")
	main_style.set_border_width_all(1)
	main_style.set_corner_radius_all(8)
	main_style.content_margin_left = 8.0
	main_style.content_margin_right = 8.0
	main_style.content_margin_top = 8.0
	main_style.content_margin_bottom = 8.0
	main_panel.add_theme_stylebox_override("panel", main_style)
	main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(main_panel)
	var main_box := Ui.vbox(6)
	main_panel.add_child(main_box)
	var columns := Ui.hbox(8)
	var name_col := Ui.muted("Fichier")
	name_col.custom_minimum_size.x = 180
	columns.add_child(name_col)
	var key_col := Ui.muted("Nom / clé")
	columns.add_child(key_col)
	main_box.add_child(columns)
	main_box.add_child(Ui.divider())
	_explorer_files_scroll = ScrollContainer.new()
	_explorer_files_scroll.name = "ExplorerFilesScroll"
	_explorer_files_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_explorer_files_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_explorer_files_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_box.add_child(_explorer_files_scroll)
	_explorer_files_box = Ui.vbox(3)
	_explorer_files_box.name = "ExplorerFiles"
	_explorer_files_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_explorer_files_scroll.add_child(_explorer_files_box)
	_explorer_empty_label = Ui.muted("")
	_explorer_empty_label.name = "ExplorerEmpty"
	_explorer_empty_label.visible = false
	main_box.add_child(_explorer_empty_label)
	box.add_child(Ui.divider())
	var footer := Ui.hbox(8)
	_explorer_selection_label = Ui.muted("")
	_explorer_selection_label.name = "ExplorerSelection"
	_explorer_selection_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_explorer_selection_label.clip_text = true
	_explorer_selection_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(_explorer_selection_label)
	var cancel_btn := Ui.button("Annuler", false, false, true)
	cancel_btn.name = "ExplorerCancel"
	cancel_btn.pressed.connect(_close_part_explorer)
	footer.add_child(cancel_btn)
	_explorer_add_button = Ui.button("Ajouter la partie", true, false, false)
	_explorer_add_button.name = "ExplorerAdd"
	_explorer_add_button.custom_minimum_size = Vector2(170, 36)
	_explorer_add_button.disabled = true
	_explorer_add_button.pressed.connect(_confirm_explorer_selection)
	footer.add_child(_explorer_add_button)
	box.add_child(footer)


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
		var model_label := str(def.get("name_key", "")).strip_edges()
		if model_label == "":
			model_label = str(def.get("name", id)).strip_edges()
		if model_label == "":
			model_label = id
		popup.add_radio_check_item(model_label, idx)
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
	_selected_id = id
	_selected_node = -1
	_selected_slot_marker_node = -1
	_selected_slot_marker_slot = ""
	_anchor_drag = {"active": false}
	_gizmo_drag = {"active": false}
	_gizmo_active_axis = -1
	_gizmo_hover_axis = -1
	_close_part_explorer()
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
	if _add_part_button != null:
		_add_part_button.disabled = not has_model or pack.part_defs.is_empty()
	_name_edit.text = str(def.get("name", _selected_id)) if has_model else ""
	_updating = false
	_rebuild_nodes_list()
	_rebuild_node_props()
	_refresh_preview()
	_update_validation()
	if creator != null:
		creator.notify_changed("", false)


func _part_display_name(part_id: String) -> String:
	# Creator labels are stored translation keys, never resolved locale strings.
	if part_id == "":
		return ""
	if pack != null and pack.part_defs.has(part_id):
		var def: Dictionary = pack.part_defs[part_id]
		var key := str(def.get("name_key", "")).strip_edges()
		if key == "":
			key = str(def.get("name", "")).strip_edges()
		if key != "":
			return key
	return part_id


func _rebuild_nodes_list() -> void:
	Ui.clear(_nodes_list)
	var nodes := _nodes()
	var children_by_parent: Dictionary = {}
	for i in nodes.size():
		var parent := int((nodes[i] as Dictionary).get("parent", -1))
		if not children_by_parent.has(parent):
			children_by_parent[parent] = []
		(children_by_parent[parent] as Array).append(i)
	var visited: Dictionary = {}
	for i in nodes.size():
		if int((nodes[i] as Dictionary).get("parent", -1)) < 0:
			_nodes_list.add_child(_build_node_card(i, nodes, children_by_parent, visited))
	for i in nodes.size():
		if not visited.has(i):
			_nodes_list.add_child(_build_node_card(i, nodes, children_by_parent, visited))


func _build_node_card(index: int, nodes: Array, children_by_parent: Dictionary, visited: Dictionary) -> PanelContainer:
	visited[index] = true
	var node: Dictionary = nodes[index]
	var panel := PanelContainer.new()
	panel.name = "NodeCard_%d" % index
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var selected := index == _selected_node
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#12233C") if selected else Color("#0B1423")
	style.border_color = Color("#38BDF8") if selected else Color("#223652")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10.0
	style.content_margin_right = 6.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_select_node(index)
	)
	var card_box := Ui.vbox(6)
	card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(card_box)
	var row := Ui.hbox(6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_box.add_child(row)
	var text_box := Ui.vbox(1)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_box)
	var part_id := str(node.get("part_id", ""))
	var part_display := _part_display_name(part_id)
	if part_display.strip_edges() == "":
		part_display = part_id
	var title := Ui.label(part_display, "BodyLabel")
	title.name = "NodeTitle"
	title.add_theme_font_size_override("font_size", 13)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(title)
	var node_name := str(node.get("name", "node"))
	var parent_index := int(node.get("parent", -1))
	var status_text := "ancre centrale"
	var status_color := Color("#A78BFA")
	if parent_index >= 0 and parent_index < nodes.size():
		status_text = "slot %s" % str(node.get("slot", ""))
		status_color = Color("#8FA6C5")
	var subtitle := Ui.label("%s · %s" % [node_name, status_text], "MutedLabel")
	subtitle.name = "NodeSubtitle"
	subtitle.add_theme_font_size_override("font_size", 10)
	subtitle.add_theme_color_override("font_color", status_color)
	subtitle.clip_text = true
	subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(subtitle)
	var remove_btn := Ui.button("", false, true)
	remove_btn.name = "NodeDelete_%d" % index
	remove_btn.custom_minimum_size = Vector2(28, 28)
	remove_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Icons.apply_icon(remove_btn, "delete", "Supprimer cette partie", 15)
	remove_btn.pressed.connect(func() -> void: _delete_node_at(index))
	row.add_child(remove_btn)
	var child_indices: Array = children_by_parent.get(index, []) if children_by_parent.has(index) else []
	var visible_children: Array = []
	for child_index_variant in child_indices:
		var child_index := int(child_index_variant)
		if not visited.has(child_index):
			visible_children.append(child_index)
	if not visible_children.is_empty():
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", 14)
		indent.add_theme_constant_override("margin_top", 2)
		indent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		indent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_box.add_child(indent)
		var branch := Ui.hbox(6)
		branch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		branch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indent.add_child(branch)
		var guide := ColorRect.new()
		guide.color = Color("#2A4162")
		guide.custom_minimum_size.x = 2
		guide.size_flags_vertical = Control.SIZE_EXPAND_FILL
		guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
		branch.add_child(guide)
		var child_list := Ui.vbox(6)
		child_list.name = "NodeChildren_%d" % index
		child_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		child_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
		branch.add_child(child_list)
		for child_index in visible_children:
			child_list.add_child(_build_node_card(int(child_index), nodes, children_by_parent, visited))
	return panel


func _rebuild_node_props() -> void:
	Ui.clear(_node_props)
	var nodes := _nodes()
	if _selected_node < 0 or _selected_node >= nodes.size():
		_node_summary.text = ""
		return
	var node: Dictionary = nodes[_selected_node]
	var parent := int(node.get("parent", -1))
	var node_name := str(node.get("name", "node"))
	if parent < 0:
		_node_summary.text = "Partie « %s » · ancre centrale" % node_name
	else:
		var parent_name := str((nodes[parent] as Dictionary).get("name", "node")) if parent < nodes.size() else "?"
		_node_summary.text = "Partie « %s » · %s · slot %s" % [node_name, parent_name, str(node.get("slot", ""))]
	var name_row := Ui.hbox(6)
	var name_lbl := Ui.muted("Nom")
	name_lbl.custom_minimum_size.x = 76
	name_row.add_child(name_lbl)
	var name_edit := Ui.line_edit(node_name, "nom du nœud")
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


func _explorer_folders() -> Array:
	var folders: Array = ["parts"]
	var seen: Dictionary = {"parts": true}
	if pack != null:
		if pack.pack_dir != "":
			var dir := DirAccess.open(pack.pack_dir)
			if dir != null:
				for folder_name in dir.get_directories():
					if folder_name.begins_with(".") or seen.has(folder_name):
						continue
					seen[folder_name] = true
					folders.append(folder_name)
		for folder_def in [["models", pack.model_defs], ["animations", pack.anim_defs], ["materials", pack.material_defs], ["shapes", pack.shape_defs], ["collision_shapes", pack.collision_shape_defs], ["voxels", pack.voxel_defs]]:
			var folder_name := str(folder_def[0])
			if not (folder_def[1] as Dictionary).is_empty() and not seen.has(folder_name):
				seen[folder_name] = true
				folders.append(folder_name)
	var others: Array = folders.slice(1)
	others.sort()
	var result: Array = ["parts"]
	result.append_array(others)
	return result


func _refresh_explorer_folders() -> void:
	Ui.clear(_explorer_folders_box)
	_explorer_folder_buttons.clear()
	for folder_variant in _explorer_folders():
		var folder_name := str(folder_variant)
		var selected := folder_name == _explorer_folder_id
		var btn := Ui.list_button(("▾ " if selected else "▸ ") + folder_name, selected, func() -> void:
			_set_explorer_folder(folder_name)
		)
		btn.name = "ExplorerFolder_" + folder_name
		btn.custom_minimum_size.y = 28
		_explorer_folders_box.add_child(btn)
		_explorer_folder_buttons[folder_name] = btn


func _set_explorer_folder(folder_name: String) -> void:
	_explorer_folder_id = folder_name
	_explorer_selected_id = ""
	_refresh_explorer_folders()
	_refresh_explorer_files()


func _explorer_entries_for_folder() -> Array:
	var entries: Array = []
	if pack == null:
		return entries
	if _explorer_folder_id == "parts":
		for id_variant in pack.part_defs.keys():
			var id := str(id_variant)
			var label := _part_display_name(id)
			entries.append({"id": id, "file": id + ".json", "label": label, "selectable": true})
	else:
		if pack.pack_dir != "":
			var dir := DirAccess.open(pack.pack_dir.path_join(_explorer_folder_id))
			if dir != null:
				for file_name in dir.get_files():
					if file_name.begins_with("."):
						continue
					entries.append({"id": file_name, "file": file_name, "label": file_name, "selectable": false})
	entries.sort_custom(func(a, b) -> bool:
		return str(a.get("file", "")).to_lower() < str(b.get("file", "")).to_lower()
	)
	return entries


func _on_explorer_search_changed(text: String) -> void:
	_explorer_query = text
	_refresh_explorer_files()


func _refresh_explorer_files() -> void:
	if _explorer_files_box == null:
		return
	Ui.clear(_explorer_files_box)
	_explorer_file_rows.clear()
	if _explorer_path_label != null:
		_explorer_path_label.text = "workspace / %s" % _explorer_folder_id
	var query := _explorer_query.strip_edges().to_lower()
	var filtered: Array = []
	for entry_variant in _explorer_entries_for_folder():
		var entry: Dictionary = entry_variant
		if query != "":
			var hay := "%s %s %s" % [str(entry.get("file", "")), str(entry.get("id", "")), str(entry.get("label", ""))]
			if not hay.to_lower().contains(query):
				continue
		filtered.append(entry)
	if _explorer_selected_id != "":
		var still_present := false
		for entry_variant in filtered:
			if str((entry_variant as Dictionary).get("id", "")) == _explorer_selected_id:
				still_present = true
				break
		if not still_present:
			_explorer_selected_id = ""
	for entry_variant in filtered:
		_explorer_files_box.add_child(_build_explorer_file_row(entry_variant as Dictionary))
	if _explorer_empty_label != null:
		_explorer_empty_label.visible = filtered.is_empty()
		if filtered.is_empty():
			_explorer_empty_label.text = ("Aucun résultat pour « %s »." % _explorer_query.strip_edges()) if query != "" else "Dossier vide."
	if _explorer_files_scroll != null:
		_explorer_files_scroll.set_deferred("scroll_vertical", 0)
	_update_explorer_selection()


func _build_explorer_file_row(entry: Dictionary) -> Button:
	var entry_id := str(entry.get("id", ""))
	var btn := Button.new()
	btn.name = "ExplorerFile_%s" % entry_id
	btn.theme_type_variation = "ListButton"
	btn.toggle_mode = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size.y = 38
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func() -> void: _select_explorer_entry(entry_id))
	btn.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).double_click and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_select_explorer_entry(entry_id)
			if bool(entry.get("selectable", false)):
				_confirm_explorer_selection()
	)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(margin)
	var row := Ui.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Icons.texture("model")
	icon.modulate = Color("#8FA6C5")
	icon.custom_minimum_size = Vector2(16, 16)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var name_label := Ui.label(str(entry.get("file", "")), "BodyLabel")
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.custom_minimum_size.x = 160
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_label)
	var key_label := Ui.label(str(entry.get("label", "")), "MutedLabel")
	key_label.add_theme_font_size_override("font_size", 12)
	key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_label.clip_text = true
	key_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(key_label)
	_explorer_file_rows[entry_id] = {"button": btn, "title_label": name_label, "key_label": key_label, "entry": entry}
	return btn


func _select_explorer_entry(entry_id: String) -> void:
	_explorer_selected_id = entry_id
	_update_explorer_selection()


func _update_explorer_selection() -> void:
	for id_variant in _explorer_file_rows:
		var row_data: Dictionary = _explorer_file_rows[id_variant]
		var btn: Button = row_data.get("button")
		if btn != null:
			btn.set_pressed_no_signal(str(id_variant) == _explorer_selected_id)
	var has_part := _explorer_folder_id == "parts" and _explorer_selected_id != "" and pack != null and pack.part_defs.has(_explorer_selected_id)
	if _explorer_add_button != null:
		_explorer_add_button.disabled = not has_part
	if _explorer_selection_label != null:
		if _explorer_selected_id == "" or not _explorer_file_rows.has(_explorer_selected_id):
			_explorer_selection_label.text = ""
		else:
			var selected_entry: Dictionary = _explorer_file_rows[_explorer_selected_id].get("entry", {})
			_explorer_selection_label.text = str(selected_entry.get("label", ""))


func _open_part_explorer() -> void:
	if _explorer_overlay == null or pack == null:
		return
	_explorer_folder_id = "parts"
	_explorer_selected_id = ""
	_explorer_query = ""
	if _explorer_search != null:
		_explorer_search.text = ""
	_refresh_explorer_folders()
	_refresh_explorer_files()
	_explorer_overlay.visible = true
	move_child(_explorer_overlay, get_child_count() - 1)
	if _explorer_search != null:
		_explorer_search.grab_focus()


func _close_part_explorer() -> void:
	if _explorer_overlay != null:
		_explorer_overlay.visible = false
	if _explorer_search != null and _explorer_search.has_focus():
		_explorer_search.release_focus()
	_explorer_selected_id = ""


func _confirm_explorer_selection() -> void:
	if pack == null or _explorer_folder_id != "parts" or _explorer_selected_id == "" or not pack.part_defs.has(_explorer_selected_id):
		return
	var part_id := _explorer_selected_id
	_close_part_explorer()
	_add_unparented_part(part_id)


func _add_unparented_part(part_id: String) -> int:
	if _selected_id == "" or not pack.model_defs.has(_selected_id) or not pack.part_defs.has(part_id):
		return -1
	var nodes := _nodes()
	var roots := 0
	for node_variant in nodes:
		if node_variant is Dictionary and int((node_variant as Dictionary).get("parent", -1)) < 0:
			roots += 1
	var spawn_y := _preview.target.y if _preview != null else 0.0
	var spawn := Vector3(1.8 + float(roots) * 0.5, spawn_y, 0.0)
	var node := {
		"name": _node_name_unique(part_id),
		"part_id": part_id,
		"parent": -1,
		"slot": "",
		"position": VoxelContentPack.a3(spawn),
		"rotation": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
	}
	nodes.append(node)
	_selected_node = -1
	_anchor_drag = {"active": false}
	pack.invalidate()
	_refresh_all()
	_message_label.text = "Partie « %s » ajoutée sur l'ancre centrale." % str(node.get("name", part_id))
	_message_label.add_theme_color_override("font_color", Color("#34D399"))
	return nodes.size() - 1


# ---------------------------------------------------------------------------
# Structural changes
# ---------------------------------------------------------------------------

func _node_structural_changed(_rebuild_add: bool = false) -> void:
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_nodes_list()
	_rebuild_node_props()
	_refresh_preview()
	_update_validation()


func _node_value_changed() -> void:
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_preview()
	_update_validation()


func _delete_node_at(node_index: int) -> bool:
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		return false
	var nodes := _nodes()
	if node_index < 0 or node_index >= nodes.size():
		return false
	var removed_name := str((nodes[node_index] as Dictionary).get("name", "node"))
	var child_indices: Array = []
	for i in nodes.size():
		if i != node_index and int((nodes[i] as Dictionary).get("parent", -1)) == node_index:
			child_indices.append(i)
	var orphan_transforms: Dictionary = {}
	if _instance != null:
		for child_index in child_indices:
			var child_name := str((nodes[child_index] as Dictionary).get("name", "node"))
			var child_element: Node3D = _instance.get_element_node(child_name)
			if child_element != null:
				orphan_transforms[child_index] = _instance.global_transform.affine_inverse() * child_element.global_transform
	var new_nodes: Array = []
	for i in nodes.size():
		if i == node_index:
			continue
		var node: Dictionary = (nodes[i] as Dictionary).duplicate(true)
		var parent := int(node.get("parent", -1))
		if child_indices.has(i):
			node["parent"] = -1
			node["slot"] = ""
			if orphan_transforms.has(i):
				var xform: Transform3D = orphan_transforms[i]
				var scale_v := xform.basis.get_scale()
				node["position"] = VoxelContentPack.a3(xform.origin)
				node["rotation"] = VoxelContentPack.a3(xform.basis.orthonormalized().get_euler() * (180.0 / PI))
				node["scale"] = VoxelContentPack.a3(Vector3(absf(scale_v.x), absf(scale_v.y), absf(scale_v.z)))
		elif parent > node_index:
			node["parent"] = parent - 1
		new_nodes.append(node)
	pack.model_defs[_selected_id]["nodes"] = new_nodes
	_selected_node = -1
	_selected_slot_marker_node = -1
	_selected_slot_marker_slot = ""
	_anchor_drag = {"active": false}
	var suffix := ""
	if not child_indices.is_empty():
		suffix = " · %d enfant(s) rattaché(s) à l'ancre centrale" % child_indices.size()
	_message_label.text = "Partie « %s » supprimée%s." % [removed_name, suffix]
	_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()
	return true


# ---------------------------------------------------------------------------
# Preview & validation
# ---------------------------------------------------------------------------

func _refresh_preview() -> void:
	if _preview == null:
		return
	_preview.clear_content()
	_instance = null
	_central_anchor_marker = null
	_slot_markers.clear()
	_root_anchor_markers.clear()
	_selected_slot_marker_node = -1
	_selected_slot_marker_slot = ""
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		_refresh_gizmo()
		return
	if pack.model_defs[_selected_id].get("nodes", []).is_empty():
		_refresh_gizmo()
		return
	var snapshot: Dictionary = pack.build_snapshot(true)
	var model: VoxelModel = pack.build_model(_selected_id)
	_instance = VoxelModelInstance.new()
	_instance.name = "ModelPreview"
	_instance.setup(model, snapshot["parts"], snapshot["animations"], _mesh_cache)
	_preview.get_content_root().add_child(_instance)
	_rebuild_slot_markers()
	_refresh_gizmo()


func _rebuild_slot_markers() -> void:
	_slot_markers.clear()
	_root_anchor_markers.clear()
	if _instance == null or _selected_id == "":
		return
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	sphere.radial_segments = 14
	sphere.rings = 7
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#FBBF24")
	gold.emission_enabled = true
	gold.emission = Color("#FBBF24")
	gold.emission_energy_multiplier = 0.6
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.no_depth_test = true
	gold.render_priority = 3
	var selected := StandardMaterial3D.new()
	selected.albedo_color = Color("#7DD3FC")
	selected.emission_enabled = true
	selected.emission = Color("#7DD3FC")
	selected.emission_energy_multiplier = 0.8
	selected.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	selected.no_depth_test = true
	selected.render_priority = 3
	var green := StandardMaterial3D.new()
	green.albedo_color = Color("#34D399")
	green.emission_enabled = true
	green.emission = Color("#34D399")
	green.emission_energy_multiplier = 0.8
	green.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	green.no_depth_test = true
	green.render_priority = 4
	_slot_marker_gold_material = gold
	_slot_marker_selected_material = selected
	_root_anchor_material = green
	var central_sphere := SphereMesh.new()
	central_sphere.radius = 0.16
	central_sphere.height = 0.32
	central_sphere.radial_segments = 18
	central_sphere.rings = 9
	var central_material := StandardMaterial3D.new()
	central_material.albedo_color = Color("#A78BFA")
	central_material.emission_enabled = true
	central_material.emission = Color("#A78BFA")
	central_material.emission_energy_multiplier = 0.9
	central_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	central_material.no_depth_test = true
	central_material.render_priority = 5
	_central_anchor_marker = MeshInstance3D.new()
	_central_anchor_marker.name = "CentralAnchorSphere"
	_central_anchor_marker.mesh = central_sphere
	_central_anchor_marker.material_override = central_material
	_central_anchor_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_instance.add_child(_central_anchor_marker)
	var nodes := _nodes()
	for i in nodes.size():
		var node: Dictionary = nodes[i]
		var part_id := str(node.get("part_id", ""))
		if not pack.part_defs.has(part_id):
			continue
		var element: Node3D = _instance.get_element_node(str(node.get("name", "node")))
		if element == null:
			continue
		var slots = pack.part_defs[part_id].get("slots", [])
		if slots is Array:
			for slot_variant in slots:
				if not (slot_variant is Dictionary):
					continue
				var slot: Dictionary = slot_variant
				var slot_name := str(slot.get("name", "slot"))
				var slot_marker := Node3D.new()
				slot_marker.name = "SlotMarker_%d_%s" % [i, slot_name]
				slot_marker.position = VoxelContentPack.v3(slot.get("position", [0.0, 0.0, 0.0]))
				slot_marker.set_meta("node_index", i)
				slot_marker.set_meta("slot_name", slot_name)
				var marker_mesh := MeshInstance3D.new()
				marker_mesh.name = "MarkerSphere"
				marker_mesh.mesh = sphere
				marker_mesh.material_override = gold
				marker_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				slot_marker.add_child(marker_mesh)
				var label := Label3D.new()
				label.text = slot_name
				label.position = Vector3(0.0, 0.26, 0.0)
				label.pixel_size = 0.004
				label.font_size = 28
				label.modulate = Color("#FDE68A")
				label.outline_size = 6
				label.outline_modulate = Color("#061120")
				label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				label.no_depth_test = true
				slot_marker.add_child(label)
				element.add_child(slot_marker)
				_slot_markers.append(slot_marker)
		if int(node.get("parent", -1)) < 0:
			var anchor_marker := Node3D.new()
			anchor_marker.name = "RootAnchor_%d" % i
			anchor_marker.set_meta("node_index", i)
			var anchor_mesh := MeshInstance3D.new()
			anchor_mesh.name = "AnchorSphere"
			anchor_mesh.mesh = sphere
			anchor_mesh.material_override = green
			anchor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			anchor_marker.add_child(anchor_mesh)
			var anchor_label := Label3D.new()
			anchor_label.text = str(node.get("name", "anchor"))
			anchor_label.position = Vector3(0.0, 0.26, 0.0)
			anchor_label.pixel_size = 0.004
			anchor_label.font_size = 24
			anchor_label.modulate = Color("#A7F3D0")
			anchor_label.outline_size = 6
			anchor_label.outline_modulate = Color("#061120")
			anchor_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			anchor_label.no_depth_test = true
			anchor_marker.add_child(anchor_label)
			element.add_child(anchor_marker)
			_root_anchor_markers.append(anchor_marker)
	_refresh_marker_visibility()
	_apply_slot_marker_selection()


func _slot_spheres_visible() -> bool:
	if bool(_anchor_drag.get("active", false)):
		return true
	if _selected_node < 0:
		return true
	var nodes := _nodes()
	if _selected_node < nodes.size() and int((nodes[_selected_node] as Dictionary).get("parent", -1)) < 0:
		return true
	return false


func _refresh_marker_visibility() -> void:
	var slots_visible := _slot_spheres_visible()
	for marker_variant in _slot_markers:
		if marker_variant is Node3D and is_instance_valid(marker_variant):
			(marker_variant as Node3D).visible = slots_visible
	var central_valid := _central_anchor_marker != null and is_instance_valid(_central_anchor_marker)
	var central_world := _central_anchor_marker.global_position if central_valid else Vector3.ZERO
	for marker_variant in _root_anchor_markers:
		if marker_variant is Node3D and is_instance_valid(marker_variant):
			var root_marker := marker_variant as Node3D
			root_marker.visible = not (central_valid and root_marker.global_position.distance_to(central_world) < 0.08)


func _apply_slot_marker_selection() -> void:
	for marker_variant in _slot_markers:
		if not (marker_variant is Node3D) or not is_instance_valid(marker_variant):
			continue
		var slot_marker := marker_variant as Node3D
		var is_selected := int(slot_marker.get_meta("node_index", -1)) == _selected_slot_marker_node and str(slot_marker.get_meta("slot_name", "")) == _selected_slot_marker_slot
		var marker_mesh := slot_marker.get_node_or_null("MarkerSphere") as MeshInstance3D
		if marker_mesh != null:
			marker_mesh.material_override = _slot_marker_selected_material if is_selected else _slot_marker_gold_material
		for child in slot_marker.get_children():
			if child is Label3D:
				(child as Label3D).modulate = Color("#BAE6FD") if is_selected else Color("#FDE68A")


func _select_slot_marker(node_index: int, slot_name: String) -> void:
	_selected_slot_marker_node = node_index
	_selected_slot_marker_slot = slot_name
	_apply_slot_marker_selection()


func _clear_slot_marker_selection() -> void:
	if _selected_slot_marker_node < 0 and _selected_slot_marker_slot == "":
		return
	_selected_slot_marker_node = -1
	_selected_slot_marker_slot = ""
	_apply_slot_marker_selection()


func _select_node(index: int) -> void:
	var nodes := _nodes()
	_selected_node = index if index >= 0 and index < nodes.size() else -1
	_gizmo_drag = {"active": false}
	_gizmo_active_axis = -1
	_gizmo_hover_axis = -1
	_anchor_drag = {"active": false}
	_refresh_marker_visibility()
	_rebuild_nodes_list()
	_rebuild_node_props()
	_refresh_gizmo()


func _find_snap_slot(node_index: int, anchor_world: Vector3, screen_position = null) -> Dictionary:
	var forbidden := _descendants(node_index)
	var best: Dictionary = {}
	var best_score := INF
	var camera: Camera3D = _preview.camera if _preview != null else null
	for marker_variant in _slot_markers:
		if not (marker_variant is Node3D) or not is_instance_valid(marker_variant):
			continue
		var slot_marker := marker_variant as Node3D
		if not slot_marker.is_visible_in_tree():
			continue
		var owner_index := int(slot_marker.get_meta("node_index", -1))
		if forbidden.has(owner_index):
			continue
		var marker_world := slot_marker.global_position
		var world_distance := anchor_world.distance_to(marker_world)
		var screen_distance := 9999.0
		if screen_position is Vector2 and camera != null and not camera.is_position_behind(marker_world):
			screen_distance = (screen_position as Vector2).distance_to(camera.unproject_position(marker_world))
		if screen_distance > 24.0 and world_distance >= ANCHOR_SNAP_DISTANCE:
			continue
		var score := screen_distance if screen_distance <= 24.0 else 100.0 + world_distance
		if score < best_score:
			best_score = score
			best = {
				"node": owner_index,
				"slot": str(slot_marker.get_meta("slot_name", "")),
				"world": marker_world,
			}
	return best


func _pick_root_anchor(screen_position: Vector2) -> int:
	if _preview == null or _preview.camera == null:
		return -1
	var best_index := -1
	var best_distance := 16.0
	for marker_variant in _root_anchor_markers:
		if not (marker_variant is Node3D) or not is_instance_valid(marker_variant):
			continue
		var anchor_marker := marker_variant as Node3D
		if not anchor_marker.is_visible_in_tree() or _preview.camera.is_position_behind(anchor_marker.global_position):
			continue
		var projected := _preview.camera.unproject_position(anchor_marker.global_position)
		var distance := screen_position.distance_to(projected)
		if distance < best_distance:
			best_distance = distance
			best_index = int(anchor_marker.get_meta("node_index", -1))
	return best_index


func _begin_anchor_drag(node_index: int, screen_position: Vector2) -> void:
	if _instance == null or _preview == null or _preview.camera == null:
		return
	var nodes := _nodes()
	if node_index < 0 or node_index >= nodes.size():
		return
	var node: Dictionary = nodes[node_index]
	if int(node.get("parent", -1)) >= 0:
		return
	var element: Node3D = _instance.get_element_node(str(node.get("name", "node")))
	if element == null:
		return
	var camera := _preview.camera
	var anchor_world := element.global_position
	var normal := camera.global_transform.basis.z.normalized()
	var plane := Plane(normal, normal.dot(anchor_world))
	var hit := _ray_plane_point(camera, screen_position, plane)
	var offset := Vector3.ZERO
	if bool(hit.get("hit", false)):
		offset = anchor_world - (hit["point"] as Vector3)
	_anchor_drag = {
		"active": true,
		"node_index": node_index,
		"plane": plane,
		"offset": offset,
		"free_position": VoxelContentPack.v3(node.get("position", [0.0, 0.0, 0.0])),
		"snap_node": -1,
		"snap_slot": "",
		"moved": false,
	}
	_refresh_marker_visibility()
	_refresh_gizmo()


func _update_anchor_drag(screen_position: Vector2) -> void:
	if not bool(_anchor_drag.get("active", false)) or _instance == null or _preview == null or _preview.camera == null:
		return
	var node_index := int(_anchor_drag.get("node_index", -1))
	var nodes := _nodes()
	if node_index < 0 or node_index >= nodes.size():
		return
	var node: Dictionary = nodes[node_index]
	if int(node.get("parent", -1)) >= 0:
		return
	var hit := _ray_plane_point(_preview.camera, screen_position, _anchor_drag["plane"] as Plane)
	if not bool(hit.get("hit", false)):
		return
	_anchor_drag["moved"] = true
	var anchor_world: Vector3 = (hit["point"] as Vector3) + (_anchor_drag["offset"] as Vector3)
	var local_pos: Vector3 = _instance.global_transform.affine_inverse() * anchor_world
	_anchor_drag["free_position"] = VoxelContentPack.a3(local_pos)
	node["position"] = VoxelContentPack.a3(local_pos)
	var element: Node3D = _instance.get_element_node(str(node.get("name", "node")))
	if element == null:
		return
	element.position = local_pos
	var snap := _find_snap_slot(node_index, anchor_world, screen_position)
	if not snap.is_empty():
		_anchor_drag["snap_node"] = int(snap["node"])
		_anchor_drag["snap_slot"] = str(snap["slot"])
		_select_slot_marker(int(snap["node"]), str(snap["slot"]))
		element.global_position = snap["world"] as Vector3
	else:
		_anchor_drag["snap_node"] = -1
		_anchor_drag["snap_slot"] = ""
		_clear_slot_marker_selection()


func _finish_anchor_drag() -> void:
	if not bool(_anchor_drag.get("active", false)):
		return
	var drag := _anchor_drag
	_anchor_drag = {"active": false}
	if not bool(drag.get("moved", false)):
		_refresh_marker_visibility()
		_refresh_gizmo()
		return
	var node_index := int(drag.get("node_index", -1))
	var nodes := _nodes()
	if node_index >= 0 and node_index < nodes.size():
		var node: Dictionary = nodes[node_index]
		var snap_node := int(drag.get("snap_node", -1))
		var snap_slot := str(drag.get("snap_slot", ""))
		if snap_node >= 0 and snap_node < nodes.size() and snap_slot != "":
			node["parent"] = snap_node
			node["slot"] = snap_slot
			node["position"] = [0.0, 0.0, 0.0]
			node["rotation"] = [0.0, 0.0, 0.0]
			var parent_name := str((nodes[snap_node] as Dictionary).get("name", "node"))
			_message_label.text = "Partie « %s » accrochée à %s · %s." % [str(node.get("name", "node")), parent_name, snap_slot]
			_message_label.add_theme_color_override("font_color", Color("#34D399"))
		else:
			node["position"] = drag.get("free_position", node.get("position", [0.0, 0.0, 0.0]))
			_message_label.text = "Partie « %s » déplacée sur l'ancre centrale." % str(node.get("name", "node"))
			_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))
	_clear_slot_marker_selection()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()


func _find_part_mesh(node_name: String) -> MeshInstance3D:
	if _instance == null:
		return null
	var element: Node3D = _instance.get_element_node(node_name)
	if element == null:
		return null
	for child in element.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("Mesh_"):
			return child as MeshInstance3D
	return null


func _pick_part(screen_position: Vector2) -> int:
	if _instance == null or _preview == null or _preview.camera == null:
		return -1
	var camera := _preview.camera
	var ray_origin := camera.project_ray_origin(screen_position)
	var ray_dir := camera.project_ray_normal(screen_position)
	var best_index := -1
	var best_distance := INF
	var nodes := _nodes()
	for i in nodes.size():
		var node_name := str(nodes[i].get("name", "node"))
		var mesh_instance := _find_part_mesh(node_name)
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var inverse_xform := mesh_instance.global_transform.affine_inverse()
		var local_origin := inverse_xform * ray_origin
		var local_dir := (inverse_xform.basis * ray_dir).normalized()
		var hit_local = mesh_instance.mesh.get_aabb().intersects_ray(local_origin, local_dir)
		if hit_local == null:
			continue
		var hit_world: Vector3 = mesh_instance.global_transform * (hit_local as Vector3)
		var distance := ray_origin.distance_to(hit_world)
		if distance < best_distance:
			best_distance = distance
			best_index = i
	return best_index


func _pick_slot_marker(screen_position: Vector2) -> Dictionary:
	if _preview == null or _preview.camera == null:
		return {}
	var best: Dictionary = {}
	var best_distance := 16.0
	for marker_variant in _slot_markers:
		if not (marker_variant is Node3D) or not is_instance_valid(marker_variant):
			continue
		var slot_marker := marker_variant as Node3D
		if not slot_marker.is_visible_in_tree() or _preview.camera.is_position_behind(slot_marker.global_position):
			continue
		var projected := _preview.camera.unproject_position(slot_marker.global_position)
		var distance := screen_position.distance_to(projected)
		if distance < best_distance:
			best_distance = distance
			best = {
				"node": int(slot_marker.get_meta("node_index", -1)),
				"slot": str(slot_marker.get_meta("slot_name", "")),
				"screen": projected,
			}
	return best


# ---------------------------------------------------------------------------
# Viewport transform gizmo (selected part node)
# ---------------------------------------------------------------------------

func _gizmo_mode_key() -> String:
	match _gizmo_mode:
		"rotate":
			return "rotation"
		"scale":
			return "scale"
		_:
			return "position"


func _gizmo_context() -> Dictionary:
	if _instance == null or _selected_id == "" or not pack.model_defs.has(_selected_id):
		return {}
	var nodes := _nodes()
	if _selected_node < 0 or _selected_node >= nodes.size():
		return {}
	var node: Dictionary = nodes[_selected_node]
	var element: Node3D = _instance.get_element_node(str(node.get("name", "node")))
	if element == null:
		return {}
	var parent_index := int(node.get("parent", -1))
	var pivot := element.global_position
	var basis := Basis.IDENTITY
	if parent_index >= 0 and parent_index < nodes.size():
		var parent_name := str(nodes[parent_index].get("name", "node"))
		var joint: Node3D = _instance.get_joint_node(parent_name, str(node.get("slot", "")))
		if joint != null:
			pivot = joint.global_position
			basis = joint.global_transform.basis.orthonormalized()
		else:
			var parent_element := element.get_parent() as Node3D
			if parent_element != null:
				pivot = parent_element.global_position
				basis = parent_element.global_transform.basis.orthonormalized()
	else:
		pivot = _instance.global_position
		basis = _instance.global_transform.basis.orthonormalized()
	return {"node": node, "element": element, "pivot": pivot, "basis": basis}


func _set_gizmo_mode(mode: String) -> void:
	if not ["translate", "rotate", "scale"].has(mode):
		return
	if bool(_gizmo_drag.get("active", false)):
		return
	_gizmo_mode = mode
	_refresh_gizmo()


func _update_gizmo_mode_buttons() -> void:
	for mode_variant in _gizmo_mode_buttons:
		var mode := str(mode_variant)
		var button: Button = _gizmo_mode_buttons[mode]
		if button != null:
			button.theme_type_variation = "PrimaryButton" if mode == _gizmo_mode else "Button"


func _ensure_gizmo() -> void:
	if _gizmo_root != null and is_instance_valid(_gizmo_root):
		return
	if _preview == null or _preview.viewport == null:
		return
	_gizmo_root = Node3D.new()
	_gizmo_root.name = "ModelGizmo"
	_preview.viewport.add_child(_gizmo_root)
	_gizmo_root.visible = false
	for mode in ["translate", "scale", "rotate"]:
		var group := Node3D.new()
		group.name = "Gizmo_" + mode
		_gizmo_root.add_child(group)
		_gizmo_groups[mode] = group
		var mats: Array = []
		for axis in 3:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = GIZMO_AXIS_COLORS[axis]
			mat.emission_enabled = true
			mat.emission = GIZMO_AXIS_COLORS[axis]
			mat.emission_energy_multiplier = 0.8
			mat.no_depth_test = true
			mat.render_priority = 2
			mats.append(mat)
			if mode == "rotate":
				var torus := TorusMesh.new()
				torus.inner_radius = GIZMO_RING_RADIUS - 0.045
				torus.outer_radius = GIZMO_RING_RADIUS + 0.045
				torus.rings = 48
				torus.ring_segments = 8
				var ring_instance := MeshInstance3D.new()
				ring_instance.mesh = torus
				ring_instance.material_override = mat
				if axis == 0:
					ring_instance.rotation_degrees = Vector3(0.0, 0.0, 90.0)
				elif axis == 2:
					ring_instance.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				group.add_child(ring_instance)
				continue
			var holder := Node3D.new()
			if axis == 0:
				holder.rotation_degrees = Vector3(0.0, 0.0, -90.0)
			elif axis == 2:
				holder.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			group.add_child(holder)
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.026
			shaft.bottom_radius = 0.026
			shaft.height = 0.64 if mode == "translate" else 0.72
			shaft.radial_segments = 8
			shaft.rings = 1
			var shaft_instance := MeshInstance3D.new()
			shaft_instance.mesh = shaft
			shaft_instance.material_override = mat
			shaft_instance.position = Vector3(0.0, shaft.height * 0.5, 0.0)
			holder.add_child(shaft_instance)
			if mode == "translate":
				var head := CylinderMesh.new()
				head.top_radius = 0.0
				head.bottom_radius = 0.085
				head.height = 0.24
				head.radial_segments = 12
				var head_instance := MeshInstance3D.new()
				head_instance.mesh = head
				head_instance.material_override = mat
				head_instance.position = Vector3(0.0, shaft.height + head.height * 0.5, 0.0)
				holder.add_child(head_instance)
			else:
				var cube := BoxMesh.new()
				cube.size = Vector3(0.15, 0.15, 0.15)
				var cube_instance := MeshInstance3D.new()
				cube_instance.mesh = cube
				cube_instance.material_override = mat
				cube_instance.position = Vector3(0.0, shaft.height + 0.06, 0.0)
				holder.add_child(cube_instance)
		_gizmo_materials[mode] = mats
	var center_mat := StandardMaterial3D.new()
	center_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	center_mat.albedo_color = Color("#F8FAFC")
	center_mat.no_depth_test = true
	center_mat.render_priority = 2
	var center_sphere := SphereMesh.new()
	center_sphere.radius = 0.04
	center_sphere.height = 0.08
	center_sphere.radial_segments = 12
	center_sphere.rings = 6
	var center := MeshInstance3D.new()
	center.mesh = center_sphere
	center.material_override = center_mat
	_gizmo_root.add_child(center)


func _refresh_gizmo() -> void:
	_ensure_gizmo()
	if _gizmo_root == null:
		return
	var ctx: Dictionary = {}
	if not bool(_anchor_drag.get("active", false)):
		ctx = _gizmo_context()
	var has_ctx := not ctx.is_empty()
	if _gizmo_mode_bar != null:
		_gizmo_mode_bar.visible = has_ctx
	_update_gizmo_mode_buttons()
	if not has_ctx:
		_gizmo_root.visible = false
		return
	if not _gizmo_groups.has(_gizmo_mode):
		_gizmo_mode = "translate"
	var pivot: Vector3 = ctx["pivot"]
	var basis: Basis = ctx["basis"]
	_gizmo_pivot_world = pivot
	_gizmo_basis_world = basis
	var dist := 9.6
	if _preview != null and _preview.camera != null:
		dist = _preview.camera.global_position.distance_to(pivot)
	_gizmo_scale = clampf(dist * 0.115, 0.25, 3.0)
	_gizmo_root.visible = true
	for group_mode in _gizmo_groups:
		(_gizmo_groups[group_mode] as Node3D).visible = group_mode == _gizmo_mode
	_gizmo_root.global_transform = Transform3D(Basis(basis.x * _gizmo_scale, basis.y * _gizmo_scale, basis.z * _gizmo_scale), pivot)
	_apply_gizmo_highlight()


func _apply_gizmo_highlight() -> void:
	for mode in _gizmo_materials:
		var mats: Array = _gizmo_materials[mode]
		for axis in 3:
			var mat: StandardMaterial3D = mats[axis]
			var base: Color = GIZMO_AXIS_COLORS[axis]
			var color := base
			if mode == _gizmo_mode and axis == _gizmo_active_axis:
				color = Color("#FDE68A")
			elif mode == _gizmo_mode and axis == _gizmo_hover_axis:
				color = base.lightened(0.45)
			mat.albedo_color = color
			mat.emission = color


func _segment_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.0001:
		return point.distance_to(a)
	var t := clampf((point - a).dot(ab) / len2, 0.0, 1.0)
	return point.distance_to(a + ab * t)


func _gizmo_pick(mouse_pos: Vector2) -> int:
	if _gizmo_root == null or not _gizmo_root.visible or _preview == null or _preview.camera == null:
		return -1
	var camera := _preview.camera
	var basis := _gizmo_basis_world
	var axes: Array = [basis.x, basis.y, basis.z]
	var origin := _gizmo_pivot_world
	var best_axis := -1
	var best_dist := 11.0
	if _gizmo_mode == "rotate":
		for axis in 3:
			var a1: Vector3 = axes[(axis + 1) % 3]
			var a2: Vector3 = axes[(axis + 2) % 3]
			var radius := GIZMO_RING_RADIUS * _gizmo_scale
			var prev := Vector2.ZERO
			for step in 49:
				var angle := TAU * float(step) / 48.0
				var world := origin + (a1 * cos(angle) + a2 * sin(angle)) * radius
				var sp := camera.unproject_position(world)
				if step > 0:
					var d := _segment_distance(mouse_pos, prev, sp)
					if d < best_dist:
						best_dist = d
						best_axis = axis
				prev = sp
	else:
		var world_len := GIZMO_AXIS_LENGTH * _gizmo_scale
		for axis in 3:
			var a: Vector3 = axes[axis]
			var p0 := camera.unproject_position(origin)
			var p1 := camera.unproject_position(origin + a * world_len)
			var d := _segment_distance(mouse_pos, p0.lerp(p1, 0.18), p1)
			if d < best_dist:
				best_dist = d
				best_axis = axis
	return best_axis


func _ray_plane_point(camera: Camera3D, screen_pos: Vector2, plane: Plane) -> Dictionary:
	if camera == null:
		return {"hit": false}
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	var hit = plane.intersects_ray(origin, direction)
	if hit == null:
		return {"hit": false}
	return {"hit": true, "point": hit}


func _on_preview_clicked(screen_position: Vector2) -> void:
	if bool(_anchor_drag.get("active", false)) or bool(_gizmo_drag.get("active", false)):
		return
	if not _gizmo_context().is_empty():
		var axis := _gizmo_pick(screen_position)
		if axis >= 0:
			_begin_gizmo_drag(axis, screen_position)
			return
	var anchor_index := _pick_root_anchor(screen_position)
	if anchor_index >= 0:
		_select_node(anchor_index)
		_begin_anchor_drag(anchor_index, screen_position)
		return
	var slot_hit := _pick_slot_marker(screen_position)
	if not slot_hit.is_empty():
		return
	var part_hit := _pick_part(screen_position)
	if part_hit >= 0:
		_select_node(part_hit)
		var nodes := _nodes()
		if part_hit < nodes.size() and int((nodes[part_hit] as Dictionary).get("parent", -1)) < 0:
			_begin_anchor_drag(part_hit, screen_position)
		return
	if _selected_node >= 0:
		_select_node(-1)


func _on_preview_pointer_moved(screen_position: Vector2) -> void:
	if bool(_anchor_drag.get("active", false)):
		_update_anchor_drag(screen_position)
		return
	if bool(_gizmo_drag.get("active", false)):
		_update_gizmo_drag(screen_position)
		return
	var hover := _gizmo_pick(screen_position)
	if hover != _gizmo_hover_axis:
		_gizmo_hover_axis = hover
		_apply_gizmo_highlight()


func _on_preview_pointer_released(_screen_position: Vector2) -> void:
	if bool(_anchor_drag.get("active", false)):
		_finish_anchor_drag()
		return
	if not bool(_gizmo_drag.get("active", false)):
		return
	_gizmo_drag = {"active": false}
	_gizmo_active_axis = -1
	_rebuild_nodes_list()
	_rebuild_node_props()
	_update_validation()
	_refresh_gizmo()
	_apply_gizmo_highlight()


func _begin_gizmo_drag(axis: int, mouse_pos: Vector2) -> void:
	var ctx := _gizmo_context()
	if ctx.is_empty():
		return
	var node: Dictionary = ctx["node"]
	var mode := _gizmo_mode
	var key := _gizmo_mode_key()
	var default_value := Vector3.ONE if key == "scale" else Vector3.ZERO
	var value := VoxelContentPack.v3(node.get(key, default_value))
	var basis: Basis = ctx["basis"]
	var pivot: Vector3 = ctx["pivot"]
	var axes: Array = [basis.x, basis.y, basis.z]
	var camera := _preview.camera
	var drag := {
		"active": true,
		"axis": axis,
		"mode": mode,
		"key": key,
		"node": node,
		"start_value": value,
		"start_rotation": VoxelContentPack.v3(node.get("rotation", [0.0, 0.0, 0.0])),
		"start_mouse": mouse_pos,
		"basis": basis,
		"pivot": pivot,
		"gizmo_scale": _gizmo_scale,
		"start_angle": 0.0,
		"ref1": Vector3.ZERO,
		"ref2": Vector3.ZERO,
		"screen_origin": Vector2.ZERO,
		"screen_axis": Vector2.ZERO,
		"screen_rotate": false,
	}
	if mode == "rotate":
		var axis_vec: Vector3 = axes[axis]
		var ref1: Vector3 = axes[(axis + 1) % 3]
		var ref2: Vector3 = axes[(axis + 2) % 3]
		drag["ref1"] = ref1
		drag["ref2"] = ref2
		var plane := Plane(axis_vec, axis_vec.dot(pivot))
		var hit := _ray_plane_point(camera, mouse_pos, plane)
		if bool(hit.get("hit", false)):
			var rel: Vector3 = (hit["point"] as Vector3) - pivot
			drag["start_angle"] = atan2(rel.dot(ref2), rel.dot(ref1))
		else:
			drag["screen_rotate"] = true
			if camera != null:
				var center := camera.unproject_position(pivot)
				drag["start_angle"] = (mouse_pos - center).angle()
	else:
		if camera != null:
			var p0 := camera.unproject_position(pivot)
			var p1 := camera.unproject_position(pivot + (axes[axis] as Vector3) * (GIZMO_AXIS_LENGTH * _gizmo_scale))
			drag["screen_origin"] = p0
			drag["screen_axis"] = p1 - p0
		if (drag["screen_axis"] as Vector2).length() < 1.0:
			var axis_dir: Vector3 = axes[axis]
			var fallback := Vector2(1.0, 0.0)
			if camera != null:
				var cam_basis := camera.global_transform.basis
				fallback = Vector2(axis_dir.dot(cam_basis.x), -axis_dir.dot(cam_basis.y))
			if fallback.length() < 0.05:
				fallback = Vector2(1.0, 0.0)
			drag["screen_axis"] = fallback.normalized() * 60.0
	_gizmo_drag = drag
	_gizmo_active_axis = axis
	_gizmo_hover_axis = axis
	_apply_gizmo_highlight()


func _update_gizmo_drag(mouse_pos: Vector2) -> void:
	if not bool(_gizmo_drag.get("active", false)):
		return
	var ctx := _gizmo_context()
	if ctx.is_empty():
		_gizmo_drag = {"active": false}
		_gizmo_active_axis = -1
		_apply_gizmo_highlight()
		return
	var node: Dictionary = ctx["node"]
	var axis := int(_gizmo_drag["axis"])
	var mode := str(_gizmo_drag["mode"])
	var key := str(_gizmo_drag["key"])
	var start_value: Vector3 = _gizmo_drag["start_value"]
	var value := start_value
	var basis: Basis = _gizmo_drag["basis"]
	var axes: Array = [basis.x, basis.y, basis.z]
	var pivot: Vector3 = _gizmo_drag["pivot"]
	if mode == "rotate":
		var delta_deg := 0.0
		if bool(_gizmo_drag.get("screen_rotate", false)):
			var camera := _preview.camera
			if camera != null:
				var center := camera.unproject_position(pivot)
				var angle := (mouse_pos - center).angle()
				delta_deg = rad_to_deg(wrapf(angle - float(_gizmo_drag["start_angle"]), -PI, PI))
		else:
			var axis_vec: Vector3 = axes[axis]
			var plane := Plane(axis_vec, axis_vec.dot(pivot))
			var hit := _ray_plane_point(_preview.camera, mouse_pos, plane)
			if bool(hit.get("hit", false)):
				var rel: Vector3 = (hit["point"] as Vector3) - pivot
				var ref1: Vector3 = _gizmo_drag["ref1"]
				var ref2: Vector3 = _gizmo_drag["ref2"]
				var angle := atan2(rel.dot(ref2), rel.dot(ref1))
				delta_deg = rad_to_deg(wrapf(angle - float(_gizmo_drag["start_angle"]), -PI, PI))
		_apply_gizmo_rotation(node, axis, delta_deg)
		return
	var screen_axis: Vector2 = _gizmo_drag["screen_axis"]
	var len_px := screen_axis.length()
	if len_px < 1.0:
		return
	var along := (mouse_pos - (_gizmo_drag["start_mouse"] as Vector2)).dot(screen_axis / len_px)
	var world_len := GIZMO_AXIS_LENGTH * float(_gizmo_drag["gizmo_scale"])
	var delta_world := along / len_px * world_len
	if mode == "translate":
		value[axis] = clampf(start_value[axis] + delta_world, -8.0, 8.0)
	else:
		value[axis] = clampf(start_value[axis] + delta_world / maxf(0.0001, world_len), 0.05, 6.0)
	_apply_gizmo_value(node, key, value)


func _apply_gizmo_rotation(node: Dictionary, axis: int, delta_deg: float) -> void:
	# Rotate only this node's local orientation relative to its articulation slot; the parent
	# part, its slot definition and the node position are left untouched so a weapon can be
	# oriented inside a hand without rotating the hand or complicating animation joints.
	var start_rotation: Vector3 = _gizmo_drag.get("start_rotation", VoxelContentPack.v3(node.get("rotation", [0.0, 0.0, 0.0])))
	var start_basis := Basis.from_euler(Vector3(deg_to_rad(start_rotation.x), deg_to_rad(start_rotation.y), deg_to_rad(start_rotation.z)))
	var axis_vec := Vector3.RIGHT
	if axis == 1:
		axis_vec = Vector3.UP
	elif axis == 2:
		axis_vec = Vector3.BACK
	var delta_basis := Basis(axis_vec, deg_to_rad(delta_deg))
	var new_basis := delta_basis * start_basis
	var new_euler := new_basis.get_euler() * (180.0 / PI)
	node["rotation"] = VoxelContentPack.a3(new_euler)
	if _instance != null:
		var element: Node3D = _instance.get_element_node(str(node.get("name", "node")))
		if element != null:
			element.rotation_degrees = new_euler
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_update_validation()
	_refresh_gizmo()


func _apply_gizmo_value(node: Dictionary, key: String, value: Vector3) -> void:
	node[key] = VoxelContentPack.a3(value)
	if _instance != null:
		var element: Node3D = _instance.get_element_node(str(node.get("name", "node")))
		if element != null:
			match key:
				"position":
					element.position = value
				"rotation":
					element.rotation_degrees = value
				"scale":
					element.scale = Vector3(maxf(0.05, value.x), maxf(0.05, value.y), maxf(0.05, value.z))
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_update_validation()
	_refresh_gizmo()


func _update_validation() -> void:
	if _selected_id == "" or not pack.model_defs.has(_selected_id):
		_validation_label.text = ""
		return
	var nodes := _nodes()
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
