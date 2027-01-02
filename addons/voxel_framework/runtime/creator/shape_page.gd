extends Control
## In-game Shape editor: shared SketchUp-style workspace (Crayon + Pousser/Tirer)
## for free drawn profiles on faces or y=0 ground, plus holes/base helpers.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")
const UvEditor = preload("res://addons/voxel_framework/runtime/creator/uv_editor.gd")
const SketchLayer = preload("res://addons/voxel_framework/runtime/creator/sketch_layer.gd")

var pack: VoxelContentPack
var creator = null

var _built := false
var _list_box: VBoxContainer
var _workspace: VoxelSketchWorkspace
var _preview: VoxelPreviewStage
var _name_edit: LineEdit
var _info_label: Label
var _validation_label: Label
var _message_label: Label
var _open_button: Button
var _ground_slot_select: OptionButton
var _right_panel: PanelContainer
var _root_box: HBoxContainer
var _general_panel: VBoxContainer
var _face_panel: VBoxContainer
var _stroke_panel: VBoxContainer
var _stroke_title_label: Label
var _stroke_point_spins: Array = []
var _stroke_lock_buttons: Array = []
var _stroke_length_spin: SpinBox
var _stroke_angle_spin: SpinBox
var _stroke_angle_ref_label: Label
var _stroke_plane_label: Label
var _stroke_delete_button: Button
var _updating_stroke := false
var _face_list_box: VBoxContainer
var _face_title_label: Label
var _face_name_edit: LineEdit
var _face_slot_edit: LineEdit
var _face_info_label: Label
var _uv_editor
var _uv_rows_box: VBoxContainer
var _uv_row_buttons: Array = []
var _uv_u_spins: Array = []
var _uv_v_spins: Array = []
var _selected_face_vertex := -1
var _uv_drag_active := false
var _uv_drag_snapshot_taken := false
var _updating_inspector := false

var _selected_id := ""
var _shape: VoxelShape
var _faces: Array = []
var _selected_face := -1
var _undo_stack: Array = []
var _redo_stack: Array = []
var _sketch = SketchLayer.new()
var _selected_stroke := -1
var _preview_initialized := false
var _updating := false


func setup(p_pack: VoxelContentPack, p_creator) -> void:
	pack = p_pack
	creator = p_creator
	_sketch.use_bounds = true
	_sketch.bounds_min = Vector3.ZERO
	_sketch.bounds_max = Vector3.ONE
	if not _built:
		_build()
		_built = true
	_refresh_list()
	if _selected_id != "" and pack.shape_defs.has(_selected_id):
		_select(_selected_id, false)
	elif not pack.shape_defs.is_empty():
		var ids: Array = pack.shape_defs.keys()
		ids.sort()
		_select(str(ids[0]), true)
	else:
		_selected_id = ""
		_shape = null
		_refresh_all()


func on_shown() -> void:
	_refresh_list()
	_refresh_all()


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	var root := Ui.hbox(12)
	_root_box = root
	margin.add_child(root)

	# ---- Center column: shared SketchUp-style modeling workspace ----
	var center_panel := Ui.panel("InspectorPanel")
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center_panel)
	var preview_wrap := Control.new()
	preview_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_wrap.clip_contents = true
	center_panel.add_child(preview_wrap)
	_workspace = VoxelSketchWorkspace.new()
	_workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_wrap.add_child(_workspace)
	_workspace.configure(_workspace_config())
	_preview = _workspace.preview

	# ---- Right column: contextual inspector (general shape info / face inspector) ----
	_right_panel = Ui.panel()
	_right_panel.custom_minimum_size.x = 312
	root.add_child(_right_panel)
	var right_scroll := Ui.scroll()
	_right_panel.add_child(right_scroll)
	var props := Ui.vbox(8)
	props.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(props)
	_general_panel = Ui.vbox(8)
	props.add_child(_general_panel)
	_general_panel.add_child(Ui.section("INFOS DE LA FORME"))
	_general_panel.add_child(Ui.muted("Clé du nom" if VoxelTranslations.key_mode else "Nom affiché"))
	_name_edit = Ui.line_edit("", "Nom de la forme")
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_t) -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	_name_edit.focus_exited.connect(func() -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	_general_panel.add_child(_name_edit)
	_info_label = Ui.muted("")
	_general_panel.add_child(_info_label)
	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_general_panel.add_child(_validation_label)
	_general_panel.add_child(Ui.divider())
	_general_panel.add_child(Ui.section("PROFIL AU SOL"))
	var slot_row := Ui.hbox(6)
	_general_panel.add_child(slot_row)
	var slot_lbl := Ui.muted("Slot")
	slot_lbl.custom_minimum_size.x = 40
	slot_row.add_child(slot_lbl)
	_ground_slot_select = Ui.option([], "top")
	_ground_slot_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_row.add_child(_ground_slot_select)
	_general_panel.add_child(Ui.divider())
	_general_panel.add_child(Ui.section("FACES"))
	_face_list_box = Ui.vbox(3)
	_general_panel.add_child(_face_list_box)

	_face_panel = Ui.vbox(8)
	_face_panel.visible = false
	props.add_child(_face_panel)
	_face_panel.add_child(Ui.section("INSPECTEUR DE FACE"))
	_face_title_label = Ui.label("Face", "CalloutLabel")
	_face_panel.add_child(_face_title_label)
	_face_panel.add_child(Ui.muted("Nom de la face"))
	_face_name_edit = Ui.line_edit("", "ex. Dessus")
	_face_name_edit.text_changed.connect(_on_face_name_changed)
	_face_panel.add_child(_face_name_edit)
	_face_panel.add_child(Ui.muted("Slot de la face"))
	_face_slot_edit = Ui.line_edit("", "ex. top")
	_face_slot_edit.text_submitted.connect(func(_t): _apply_face_slot(_face_slot_edit.text))
	_face_slot_edit.focus_exited.connect(func(): _apply_face_slot(_face_slot_edit.text))
	_face_panel.add_child(_face_slot_edit)
	_face_panel.add_child(Ui.wrapped_muted("Entrée/clic ailleurs pour valider le slot (voxels synchronisés)."))
	_face_info_label = Ui.muted("")
	_face_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_face_panel.add_child(_face_info_label)
	_face_panel.add_child(Ui.divider())
	_face_panel.add_child(Ui.section("UV DU SLOT"))
	_face_panel.add_child(Ui.wrapped_muted("Glissez les points 0–1 ou réglez U/V. Numéros = points 3D ; le mesher ajoute la tuile du slot."))
	var uv_holder := CenterContainer.new()
	_face_panel.add_child(uv_holder)
	_uv_editor = UvEditor.new()
	_uv_editor.custom_minimum_size = Vector2(180, 180)
	_uv_editor.uv_changed.connect(_on_uv_editor_changed)
	_uv_editor.point_selected.connect(_on_uv_point_selected)
	_uv_editor.edit_started.connect(_on_uv_edit_started)
	_uv_editor.edit_finished.connect(_on_uv_edit_finished)
	uv_holder.add_child(_uv_editor)
	var uv_scroll := Ui.scroll()
	uv_scroll.custom_minimum_size.y = 124
	_face_panel.add_child(uv_scroll)
	_uv_rows_box = Ui.vbox(3)
	_uv_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uv_scroll.add_child(_uv_rows_box)
	var deselect_btn := Ui.button("Désélectionner")
	deselect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deselect_btn.custom_minimum_size = Vector2(0, 30)
	deselect_btn.tooltip_text = "Désélectionner (Échap)"
	deselect_btn.pressed.connect(_clear_face_selection)
	_face_panel.add_child(deselect_btn)

	_stroke_panel = Ui.vbox(8)
	_stroke_panel.visible = false
	props.add_child(_stroke_panel)
	_stroke_panel.add_child(Ui.section("INSPECTEUR DE TRAIT"))
	_stroke_title_label = Ui.label("Trait", "CalloutLabel")
	_stroke_panel.add_child(_stroke_title_label)
	for point_index in 2:
		var point_row := Ui.hbox(3)
		var point_lbl := Ui.muted("Point %d" % (point_index + 1))
		point_lbl.custom_minimum_size.x = 40
		point_row.add_child(point_lbl)
		var point_spins: Array = []
		for axis in 3:
			var spin := Ui.spin(-100.0, 100.0, 0.01, 0.0, 3)
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spin.tooltip_text = ["X", "Y", "Z"][axis]
			spin.get_line_edit().custom_minimum_size.x = 16
			spin.value_changed.connect(_on_stroke_point_spin_changed.bind(point_index, axis))
			point_row.add_child(spin)
			point_spins.append(spin)
		_stroke_point_spins.append(point_spins)
		var lock_btn := Button.new()
		lock_btn.toggle_mode = true
		lock_btn.custom_minimum_size = Vector2(28, 26)
		lock_btn.tooltip_text = "Verrouiller le point %d" % (point_index + 1)
		Icons.apply_icon(lock_btn, "unlock", lock_btn.tooltip_text, 16)
		lock_btn.toggled.connect(_on_stroke_lock_toggled.bind(point_index))
		point_row.add_child(lock_btn)
		_stroke_lock_buttons.append(lock_btn)
		_stroke_panel.add_child(point_row)
	var length_row := Ui.hbox(6)
	var length_lbl := Ui.muted("Longueur")
	length_lbl.custom_minimum_size.x = 70
	length_row.add_child(length_lbl)
	_stroke_length_spin = Ui.spin(0.01, 100.0, 0.01, 0.0, 3)
	_stroke_length_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stroke_length_spin.value_changed.connect(_on_stroke_length_changed)
	length_row.add_child(_stroke_length_spin)
	_stroke_panel.add_child(length_row)
	var angle_row := Ui.hbox(6)
	var angle_lbl := Ui.muted("Angle (°)")
	angle_lbl.custom_minimum_size.x = 70
	angle_row.add_child(angle_lbl)
	_stroke_angle_spin = Ui.spin(-180.0, 180.0, 1.0, 0.0, 1)
	_stroke_angle_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stroke_angle_spin.value_changed.connect(_on_stroke_angle_changed)
	angle_row.add_child(_stroke_angle_spin)
	_stroke_panel.add_child(angle_row)
	_stroke_angle_ref_label = Ui.muted("Réf. +X → +Z")
	_stroke_panel.add_child(_stroke_angle_ref_label)
	_stroke_plane_label = Ui.muted("")
	_stroke_plane_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stroke_panel.add_child(_stroke_plane_label)
	_stroke_panel.add_child(Ui.wrapped_muted("Verrouillez un point puis réglez la longueur ou l'angle ; les points restent dans le plan du trait."))
	_stroke_delete_button = Ui.button("Supprimer le trait", false, true)
	_stroke_delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stroke_delete_button.custom_minimum_size = Vector2(0, 30)
	_stroke_delete_button.tooltip_text = "Supprimer le trait (Suppr)"
	_stroke_delete_button.pressed.connect(_on_delete_selected_stroke)
	_stroke_panel.add_child(_stroke_delete_button)

	props.add_child(Ui.divider())
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)


func _header_items() -> Array:
	var items: Array = []
	var ids: Array = pack.shape_defs.keys()
	ids.sort()
	for id in ids:
		items.append({"id": str(id), "label": pack.content_display_name(pack.shape_defs[id], str(id))})
	return items


func _header_current_id() -> String:
	return _selected_id


func _header_open_item(id: String) -> void:
	if pack.shape_defs.has(id):
		_select(id, true)


func _on_open_voxel() -> void:
	if creator != null and creator.has_method("open_page"):
		creator.open_page("voxel")


func _workspace_config() -> Dictionary:
	return {
		"get_faces": Callable(self, "_workspace_faces"),
		"get_ground_slot": Callable(self, "_workspace_ground_slot"),
		"build_candidate": Callable(self, "_workspace_build_candidate"),
		"commit_profile": Callable(self, "_workspace_commit_profile"),
		"refresh": Callable(self, "_on_workspace_refresh"),
		"undo": Callable(self, "_on_undo"),
		"redo": Callable(self, "_on_redo"),
		"can_undo": Callable(self, "_can_undo"),
		"can_redo": Callable(self, "_can_redo"),
		"selected_face_provider": Callable(self, "_workspace_selected_face"),
		"selected_vertex_provider": Callable(self, "_workspace_selected_vertex"),
		"select_face_callback": Callable(self, "_on_workspace_face_clicked"),
		"tool_changed": Callable(self, "_on_workspace_tool_changed"),
		"get_strokes": Callable(self, "_workspace_strokes"),
		"get_sketch_faces": Callable(self, "_workspace_sketch_faces"),
		"add_stroke": Callable(self, "_workspace_add_stroke"),
		"select_stroke": Callable(self, "_on_workspace_stroke_selected"),
		"selected_stroke_provider": Callable(self, "_workspace_selected_stroke"),
		"delete_stroke": Callable(self, "_workspace_delete_stroke"),
		"open_label": "Ouvrir une forme",
		"items_provider": Callable(self, "_header_items"),
		"current_provider": Callable(self, "_header_current_id"),
		"open_callback": Callable(self, "_header_open_item"),
		"actions": [
			{"label": "Nouvelle", "icon": "new", "primary": true, "callback": Callable(self, "_on_new"), "tooltip": "Nouvelle forme"},
			{"label": "Dupliquer", "icon": "duplicate", "callback": Callable(self, "_on_duplicate"), "tooltip": "Dupliquer la forme"},
			{"label": "Suppr.", "icon": "delete", "danger": true, "callback": Callable(self, "_on_delete"), "tooltip": "Supprimer la forme"},
			{"label": "Vider", "icon": "clear", "callback": Callable(self, "_on_clear_shape"), "tooltip": "Vider la forme (repartir du sol y=0)"},
			{"label": "Éditeur Voxel", "icon": "voxel", "callback": Callable(self, "_on_open_voxel"), "tooltip": "Ouvrir dans l'éditeur Voxel"},
		],
		"use_bounds": true,
		"bounds_min": Vector3.ZERO,
		"bounds_max": Vector3.ONE,
		"max_depth": 1.0,
		"face_draw_radius": 0.0,
		"ground_grid_center": Vector3(0.5, 0.0, 0.5),
		"ground_grid_extent": 0.5,
		"ground_grid_step": 0.05,
		"ground_grid_overflow": 0.2,
		"circle_sides": 32,
		"ground_camera_distance": 3.6,
	}


func _workspace_faces() -> Array:
	return _faces


func _workspace_ground_slot() -> String:
	var slot := Ui.option_value(_ground_slot_select) if _ground_slot_select != null else "top"
	if slot == "" or slot == "—":
		return "top"
	return slot


func _workspace_strokes() -> Array:
	return _sketch.get_stroke_view() if _sketch != null else []


func _workspace_sketch_faces() -> Array:
	return _sketch.get_faces() if _sketch != null else []


func _workspace_selected_stroke() -> int:
	return _selected_stroke


func _workspace_add_stroke(a: Vector3, b: Vector3, plane_origin: Vector3, plane_normal: Vector3, slot: String) -> Dictionary:
	if _shape == null or _selected_id == "" or _sketch == null:
		return {"ok": false, "error": "Aucune forme."}
	_push_undo()
	var result: Dictionary = _sketch.add_stroke(a, b, plane_origin, plane_normal, slot)
	if not bool(result.get("ok", false)):
		_undo_stack.pop_back()
		return result
	var created := int(result.get("created_faces", 0))
	_selected_stroke = -1
	_selected_face = -1
	_selected_face_vertex = -1
	_commit_shape()
	if created > 0:
		_set_message("Trait ajouté : %d face(s) plane(s) créée(s)." % created)
	else:
		_set_message("Trait ajouté.")
	return result


func _workspace_delete_stroke(index: int) -> void:
	if _shape == null or _selected_id == "" or _sketch == null:
		return
	if index < 0 or index >= _sketch.stroke_count():
		return
	_push_undo()
	if not _sketch.delete_stroke(index):
		_undo_stack.pop_back()
		return
	_selected_stroke = -1
	_selected_face = -1
	_set_message("Trait supprimé.")
	_commit_shape()


func _snapshot() -> Dictionary:
	return {
		"data": VoxelContentPack.shape_to_dict(_shape).duplicate(true),
		"sketch": _sketch.to_dict().duplicate(true),
	}


func _restore_snapshot(snapshot: Dictionary) -> void:
	if snapshot.has("data"):
		_shape.set_shape_data(snapshot.get("data", {}))
		_sketch.from_dict(snapshot.get("sketch", {}))
	else:
		_shape.set_shape_data(snapshot)


func _set_message(text: String, is_error: bool = false) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", Color("#F87171") if is_error else Color("#34D399"))


func _workspace_build_candidate(profile: Array[Vector3], normal: Vector3, signed_depth: float, slot: String, holes: Array = []) -> Dictionary:
	if _shape == null:
		return {"ok": false, "error": "Aucune forme."}
	var temp := VoxelShape.new()
	temp.set_shape_data(_shape.get_shape_data())
	var err: String = temp.push_pull_profile_with_holes(PackedVector3Array(profile), holes, normal, signed_depth, slot)
	if err != "":
		if signed_depth < 0.0 and _shape.polygon_count() > 0 and err.contains("supprimerait toute la mati"):
			return {"ok": true, "mesh": null, "material": _shape_material(), "collapse": true}
		return {"ok": false, "error": err}
	var mesh: ArrayMesh = temp.build_preview_mesh()
	if mesh == null or mesh.get_surface_count() == 0:
		return {"ok": false, "error": "L'opération ne produit aucune géométrie."}
	return {"ok": true, "mesh": mesh, "material": _shape_material()}


func _workspace_commit_profile(profile: Array[Vector3], normal: Vector3, signed_depth: float, slot: String, holes: Array = []) -> String:
	if _shape == null or _selected_id == "":
		return "Aucune forme."
	_push_undo()
	var packed_profile := PackedVector3Array(profile)
	var temp := VoxelShape.new()
	temp.set_shape_data(_shape.get_shape_data())
	var err: String = temp.push_pull_profile_with_holes(packed_profile, holes, normal, signed_depth, slot)
	if err != "":
		if signed_depth < 0.0 and _shape.polygon_count() > 0 and err.contains("supprimerait toute la mati"):
			_shape.set_polygons([])
			_selected_face = -1
			_selected_face_vertex = -1
			_selected_stroke = -1
			_sketch.collapse_profile_to_strokes(packed_profile, normal, signed_depth, slot)
			pack.shape_defs[_selected_id]["data"] = VoxelContentPack.shape_to_dict(_shape)
			pack.shape_defs[_selected_id]["sketch"] = _sketch.to_dict()
			pack.invalidate()
			if creator != null:
				creator.notify_changed("")
			_refresh_all()
			_set_message("Volume annulé : arêtes converties en segments sur le plan d'origine.")
			return ""
		_undo_stack.pop_back()
		_set_message(err, true)
		return err
	_shape.set_shape_data(temp.get_shape_data())
	_selected_face = -1
	_selected_face_vertex = -1
	_selected_stroke = -1
	_sketch.consume_face_for_profile(packed_profile, normal)
	pack.shape_defs[_selected_id]["data"] = VoxelContentPack.shape_to_dict(_shape)
	pack.shape_defs[_selected_id]["sketch"] = _sketch.to_dict()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()
	_set_message("Profil extrudé (%s)." % ("creuser" if signed_depth < 0.0 else "ajout"))
	return ""


func _on_workspace_refresh() -> void:
	_selected_face = -1
	_selected_face_vertex = -1
	_refresh_all()


func _workspace_selected_face() -> int:
	return _selected_face


func _workspace_selected_vertex() -> int:
	return _selected_face_vertex if _selected_face >= 0 else -1


func _on_workspace_tool_changed(tool: String) -> void:
	if _right_panel != null:
		_right_panel.visible = tool == "select"
	if _root_box != null:
		_root_box.queue_sort()
	if tool != "select" and (_selected_face != -1 or _selected_stroke != -1):
		_selected_face = -1
		_selected_face_vertex = -1
		_selected_stroke = -1
		_refresh_inspector()


func _on_workspace_face_clicked(index: int) -> void:
	if index >= 0 and _selected_stroke != -1:
		_selected_stroke = -1
	_select_face(index)


func _select_face(index: int) -> void:
	if _shape == null or index < 0 or index >= _faces.size():
		if _selected_face == -1:
			return
		_selected_face = -1
	else:
		if index == _selected_face:
			return
		_selected_face = index
		_selected_face_vertex = -1
		_selected_stroke = -1
	_refresh_inspector()
	if _workspace != null:
		_workspace.rebuild_overlay()
		_workspace.refresh_ui()


func _on_workspace_stroke_selected(index: int) -> void:
	if _shape == null or _sketch == null:
		return
	if index < 0 or index >= _sketch.stroke_count():
		_selected_stroke = -1
	else:
		_selected_stroke = index
		_selected_face = -1
		_selected_face_vertex = -1
	_refresh_inspector()
	if _workspace != null:
		_workspace.rebuild_overlay()
		_workspace.refresh_ui()


func _refresh_stroke_panel() -> void:
	if _stroke_panel == null:
		return
	if _sketch == null or _selected_stroke < 0 or _selected_stroke >= _sketch.stroke_count():
		return
	var info: Dictionary = _sketch.get_stroke_info(_selected_stroke)
	if info.is_empty():
		return
	_updating_stroke = true
	_stroke_title_label.text = "Trait %d" % (_selected_stroke + 1)
	var points := [info["a"], info["b"]]
	var locks := [bool(info["lock_a"]), bool(info["lock_b"])]
	for endpoint in 2:
		var point: Vector3 = points[endpoint]
		var locked: bool = locks[endpoint]
		var spins: Array = _stroke_point_spins[endpoint]
		for axis in 3:
			var spin: SpinBox = spins[axis]
			spin.value = point[axis]
			spin.editable = not locked
		var lock_btn: Button = _stroke_lock_buttons[endpoint]
		lock_btn.button_pressed = locked
		lock_btn.theme_type_variation = "PrimaryButton" if locked else "Button"
		Icons.apply_icon(lock_btn, "lock" if locked else "unlock", ("Point %d verrouillé" if locked else "Verrouiller le point %d") % (endpoint + 1), 16)
	var both_locked := bool(info["lock_a"]) and bool(info["lock_b"])
	_stroke_length_spin.value = float(info["length"])
	_stroke_length_spin.editable = not both_locked
	_stroke_angle_spin.value = float(info["angle_deg"])
	_stroke_angle_spin.editable = not both_locked
	_stroke_angle_ref_label.text = str(info.get("angle_reference", "Réf. +X → +Z"))
	var plane_normal: Vector3 = info.get("plane_normal", Vector3.UP)
	var plane_origin: Vector3 = info.get("plane_origin", Vector3.ZERO)
	if plane_normal.dot(Vector3.UP) > 0.999 and absf(plane_origin.y) < 1.0e-4:
		_stroke_plane_label.text = "Plan : sol y=0"
	else:
		_stroke_plane_label.text = "Plan de la face (normale %.2f, %.2f, %.2f)" % [plane_normal.x, plane_normal.y, plane_normal.z]
	_updating_stroke = false


func _on_stroke_point_spin_changed(_value: float, endpoint: int, _axis: int) -> void:
	if _updating_stroke or _selected_stroke < 0 or _sketch == null:
		return
	var spins: Array = _stroke_point_spins[endpoint]
	var point := Vector3(float((spins[0] as SpinBox).value), float((spins[1] as SpinBox).value), float((spins[2] as SpinBox).value))
	_push_undo()
	var err: String = _sketch.set_stroke_point(_selected_stroke, endpoint, point)
	if err != "":
		_undo_stack.pop_back()
		_set_message(err, true)
		_refresh_stroke_panel()
		return
	_commit_shape()
	_set_message("Point du trait modifié.")


func _on_stroke_length_changed(value: float) -> void:
	if _updating_stroke or _selected_stroke < 0 or _sketch == null:
		return
	_push_undo()
	var err: String = _sketch.set_stroke_length(_selected_stroke, value)
	if err != "":
		_undo_stack.pop_back()
		_set_message(err, true)
		_refresh_stroke_panel()
		return
	_commit_shape()
	_set_message("Longueur du trait modifiée.")


func _on_stroke_angle_changed(value: float) -> void:
	if _updating_stroke or _selected_stroke < 0 or _sketch == null:
		return
	_push_undo()
	var err: String = _sketch.set_stroke_angle(_selected_stroke, value)
	if err != "":
		_undo_stack.pop_back()
		_set_message(err, true)
		_refresh_stroke_panel()
		return
	_commit_shape()
	_set_message("Angle du trait modifié.")


func _on_stroke_lock_toggled(pressed: bool, endpoint: int) -> void:
	if _updating_stroke or _selected_stroke < 0 or _sketch == null:
		return
	_push_undo()
	_sketch.set_stroke_lock(_selected_stroke, endpoint, pressed)
	_commit_shape()


func _on_delete_selected_stroke() -> void:
	if _selected_stroke < 0 or _sketch == null:
		return
	_push_undo()
	_sketch.delete_stroke(_selected_stroke)
	_selected_stroke = -1
	_set_message("Trait supprimé.")
	_commit_shape()


func _clear_face_selection() -> void:
	_select_face(-1)


func _refresh_inspector() -> void:
	if _general_panel == null or _face_panel == null:
		return
	if _selected_face >= _faces.size():
		_selected_face = -1
	var stroke_count := _sketch.stroke_count() if _sketch != null else 0
	if _selected_stroke >= stroke_count:
		_selected_stroke = -1
	var stroke_mode := _shape != null and _selected_stroke >= 0 and _selected_stroke < stroke_count and _selected_face < 0
	var face_mode := _shape != null and _selected_face >= 0 and _selected_face < _faces.size() and not stroke_mode
	_general_panel.visible = not face_mode and not stroke_mode
	_face_panel.visible = face_mode
	if _stroke_panel != null:
		_stroke_panel.visible = stroke_mode
	if face_mode:
		_refresh_face_panel()
	elif stroke_mode:
		_refresh_stroke_panel()
	else:
		_refresh_face_list()


func _refresh_face_list() -> void:
	if _face_list_box == null:
		return
	Ui.clear(_face_list_box)
	if _faces.is_empty():
		_face_list_box.add_child(Ui.muted("Aucune face."))
		return
	for i in _faces.size():
		var face: Dictionary = _faces[i]
		var face_name := str(face.get("name", ""))
		var slot := str(face.get("slot", ""))
		var text := "Face %d" % (i + 1)
		if face_name != "":
			text += " — " + face_name
		text += "  ·  " + slot
		var btn := Ui.list_button(text, i == _selected_face, func(): _select_face(i))
		_face_list_box.add_child(btn)


func _refresh_face_panel() -> void:
	if _face_title_label == null:
		return
	_updating_inspector = true
	if _shape == null or _selected_face < 0 or _selected_face >= _faces.size():
		_face_title_label.text = "Face"
		_face_name_edit.text = ""
		_face_slot_edit.text = ""
		_face_info_label.text = ""
		if _uv_editor != null:
			_uv_editor.set_uvs(PackedVector2Array(), -1)
		_rebuild_uv_rows(PackedVector2Array())
		_updating_inspector = false
		return
	var face: Dictionary = _faces[_selected_face]
	var face_name := str(face.get("name", ""))
	_face_title_label.text = "Face %d%s" % [_selected_face + 1, (" · " + face_name) if face_name != "" else ""]
	_face_name_edit.text = face_name
	_face_slot_edit.text = str(face.get("slot", ""))
	var positions: PackedVector3Array = face.get("positions", PackedVector3Array())
	var all_positions: PackedVector3Array = face.get("all_positions", positions)
	var normal: Vector3 = face.get("normal", Vector3.UP)
	var tri_indices: PackedInt32Array = face.get("triangles", PackedInt32Array())
	var area := 0.0
	if tri_indices.size() >= 3 and tri_indices.size() % 3 == 0:
		for t in range(0, tri_indices.size(), 3):
			var ia: int = tri_indices[t]
			var ib: int = tri_indices[t + 1]
			var ic: int = tri_indices[t + 2]
			if ia >= 0 and ib >= 0 and ic >= 0 and ia < all_positions.size() and ib < all_positions.size() and ic < all_positions.size():
				area += (all_positions[ib] - all_positions[ia]).cross(all_positions[ic] - all_positions[ia]).length() * 0.5
	elif all_positions.size() >= 3:
		for i in range(1, all_positions.size() - 1):
			area += (all_positions[i] - all_positions[0]).cross(all_positions[i + 1] - all_positions[0]).length() * 0.5
	var hole_count: int = (face.get("holes", []) as Array).size()
	var info_text := "%d sommets" % all_positions.size()
	if hole_count > 0:
		info_text += " · %d trou%s" % [hole_count, "s" if hole_count > 1 else ""]
	info_text += " · %d triangles · aire %.4f\nNormale (%.2f, %.2f, %.2f)" % [tri_indices.size() / 3, area, normal.x, normal.y, normal.z]
	_face_info_label.text = info_text
	var uvs: PackedVector2Array = face.get("uvs", PackedVector2Array())
	if _selected_face_vertex >= uvs.size():
		_selected_face_vertex = -1
	if _uv_editor != null:
		_uv_editor.set_uvs(uvs, _selected_face_vertex, tri_indices, face.get("loop_sizes", PackedInt32Array()))
	_rebuild_uv_rows(uvs)
	_updating_inspector = false


func _rebuild_uv_rows(uvs: PackedVector2Array) -> void:
	if _uv_rows_box == null:
		return
	Ui.clear(_uv_rows_box)
	_uv_row_buttons.clear()
	_uv_u_spins.clear()
	_uv_v_spins.clear()
	if uvs.is_empty():
		_uv_rows_box.add_child(Ui.muted("Aucun sommet."))
		return
	_updating_inspector = true
	for i in uvs.size():
		var row := Ui.hbox(4)
		_uv_rows_box.add_child(row)
		var num_btn := Button.new()
		num_btn.text = str(i + 1)
		num_btn.focus_mode = Control.FOCUS_NONE
		num_btn.custom_minimum_size = Vector2(28, 24)
		num_btn.add_theme_font_size_override("font_size", 11)
		num_btn.tooltip_text = "Sélectionner le sommet %d" % (i + 1)
		num_btn.theme_type_variation = "PrimaryButton" if i == _selected_face_vertex else "Button"
		num_btn.pressed.connect(_on_uv_row_selected.bind(i))
		row.add_child(num_btn)
		var u_lbl := Ui.muted("U")
		u_lbl.custom_minimum_size.x = 10
		row.add_child(u_lbl)
		var u_spin := Ui.spin(0.0, 1.0, 0.01, uvs[i].x, 2)
		u_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		u_spin.get_line_edit().custom_minimum_size.x = 30
		row.add_child(u_spin)
		var v_lbl := Ui.muted("V")
		v_lbl.custom_minimum_size.x = 10
		row.add_child(v_lbl)
		var v_spin := Ui.spin(0.0, 1.0, 0.01, uvs[i].y, 2)
		v_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v_spin.get_line_edit().custom_minimum_size.x = 30
		row.add_child(v_spin)
		_uv_row_buttons.append(num_btn)
		_uv_u_spins.append(u_spin)
		_uv_v_spins.append(v_spin)
		u_spin.value_changed.connect(_on_uv_spin_changed.bind(i, 0))
		v_spin.value_changed.connect(_on_uv_spin_changed.bind(i, 1))
	_updating_inspector = false


func _update_uv_row_selection() -> void:
	for i in _uv_row_buttons.size():
		var btn: Button = _uv_row_buttons[i]
		btn.theme_type_variation = "PrimaryButton" if i == _selected_face_vertex else "Button"
	if _uv_editor != null:
		_uv_editor.set_selected(_selected_face_vertex)


func _on_uv_row_selected(index: int) -> void:
	_selected_face_vertex = index
	_update_uv_row_selection()
	if _workspace != null:
		_workspace.rebuild_overlay()


func _on_uv_point_selected(index: int) -> void:
	_selected_face_vertex = index
	_update_uv_row_selection()
	if _workspace != null:
		_workspace.rebuild_overlay()


func _on_uv_edit_started() -> void:
	_uv_drag_active = true
	_uv_drag_snapshot_taken = false


func _on_uv_edit_finished() -> void:
	_uv_drag_active = false
	_uv_drag_snapshot_taken = false


func _on_uv_editor_changed(index: int, uv: Vector2) -> void:
	if _updating_inspector:
		return
	var take_snapshot := not (_uv_drag_active and _uv_drag_snapshot_taken)
	var changed := _apply_face_uv(index, uv, take_snapshot)
	if changed and _uv_drag_active:
		_uv_drag_snapshot_taken = true
	if index >= 0 and index < _uv_u_spins.size():
		_updating_inspector = true
		(_uv_u_spins[index] as SpinBox).value = uv.x
		(_uv_v_spins[index] as SpinBox).value = uv.y
		_updating_inspector = false


func _on_uv_spin_changed(value: float, index: int, axis: int) -> void:
	if _updating_inspector or _selected_face < 0 or _selected_face >= _faces.size():
		return
	var uvs: PackedVector2Array = _faces[_selected_face].get("uvs", PackedVector2Array())
	if index < 0 or index >= uvs.size():
		return
	var uv := uvs[index]
	if axis == 0:
		uv.x = clampf(value, 0.0, 1.0)
	else:
		uv.y = clampf(value, 0.0, 1.0)
	_apply_face_uv(index, uv, true)
	if _uv_editor != null:
		_uv_editor.update_point(index, uv)


func _apply_face_uv(index: int, uv: Vector2, take_snapshot: bool = true) -> bool:
	if _shape == null or _selected_face < 0 or _selected_face >= _faces.size():
		return false
	var uvs: PackedVector2Array = _faces[_selected_face].get("uvs", PackedVector2Array())
	if index < 0 or index >= uvs.size():
		return false
	uv = Vector2(clampf(uv.x, 0.0, 1.0), clampf(uv.y, 0.0, 1.0))
	if uvs[index].distance_to(uv) < 1.0e-5:
		return false
	if take_snapshot:
		_push_undo()
	var err: String = _shape.set_face_uv(_selected_face, index, uv)
	if err != "":
		if take_snapshot and not _undo_stack.is_empty():
			_undo_stack.pop_back()
		_set_message(err, true)
		return false
	uvs[index] = uv
	_faces[_selected_face]["uvs"] = uvs
	_persist_shape_data()
	return true


func _persist_shape_data() -> void:
	if _shape == null or _selected_id == "" or not pack.shape_defs.has(_selected_id):
		return
	pack.shape_defs[_selected_id]["data"] = VoxelContentPack.shape_to_dict(_shape)
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")


func _on_face_name_changed(text: String) -> void:
	if _updating_inspector or _shape == null or _selected_face < 0 or _selected_face >= _faces.size():
		return
	var err: String = _shape.set_face_name(_selected_face, text)
	if err != "":
		return
	_faces[_selected_face]["name"] = text.strip_edges()
	_face_title_label.text = "Face %d%s" % [_selected_face + 1, (" · " + text.strip_edges()) if text.strip_edges() != "" else ""]
	_persist_shape_data()
	_refresh_face_list()


func _apply_face_slot(raw_text: String) -> void:
	if _updating_inspector or _shape == null or _selected_face < 0 or _selected_face >= _faces.size():
		return
	var new_slot := VoxelContentPack.slug(raw_text, "slot")
	_updating_inspector = true
	if _face_slot_edit != null:
		_face_slot_edit.text = new_slot
	_updating_inspector = false
	var polygon: Dictionary = _shape.get_polygon(_selected_face)
	var old_slot := str(polygon.get("slot", ""))
	if new_slot == old_slot:
		return
	var old_slots: Array = []
	for slot in _shape.get_slots():
		old_slots.append(str(slot))
	var err: String = _shape.set_face_slot(_selected_face, new_slot)
	if err != "":
		_set_message(err, true)
		return
	var new_slots: Array = []
	for slot in _shape.get_slots():
		new_slots.append(str(slot))
	_sync_voxel_slots_for_shape(old_slots, new_slots, old_slot)
	_persist_shape_data()
	_refresh_all()
	_set_message("Slot de la face nommé « %s »." % new_slot)


func _sync_voxel_slots_for_shape(_old_slots: Array, new_slots: Array, old_slot: String) -> void:
	for id in pack.voxel_defs:
		var vdef: Dictionary = pack.voxel_defs[id]
		var render_info = vdef.get("render", null)
		if not (render_info is Dictionary) or str((render_info as Dictionary).get("shape", "")) != _selected_id:
			continue
		var vslots: Dictionary = vdef.get("slots", {}) if vdef.get("slots", null) is Dictionary else {}
		var old_config: Dictionary = {}
		if vslots.get(old_slot, null) is Dictionary:
			old_config = (vslots[old_slot] as Dictionary).duplicate(true)
		var fallback_config: Dictionary = old_config.duplicate(true)
		if fallback_config.is_empty():
			for key in vslots:
				if vslots[key] is Dictionary:
					fallback_config = (vslots[key] as Dictionary).duplicate(true)
					break
		if fallback_config.is_empty():
			fallback_config = {"tile": 0}
		var updated: Dictionary = {}
		for slot_name in new_slots:
			if vslots.get(slot_name, null) is Dictionary:
				updated[slot_name] = (vslots[slot_name] as Dictionary).duplicate(true)
			else:
				updated[slot_name] = fallback_config.duplicate(true)
		vdef["slots"] = updated


func _refresh_all() -> void:
	_updating = true
	var has_shape := _shape != null
	_name_edit.editable = has_shape
	if has_shape:
		_name_edit.text = str(pack.shape_defs[_selected_id].get("name", _selected_id))
	else:
		_name_edit.text = ""
	_updating = false
	_refresh_ground_slot_options()
	_update_info()
	_refresh_preview()
	if _selected_face >= _faces.size():
		_selected_face = -1
	if _sketch != null and _selected_stroke >= _sketch.stroke_count():
		_selected_stroke = -1
	_refresh_inspector()
	if _workspace != null:
		_workspace.rebuild_overlay()
		_workspace.refresh_ui()
	if creator != null:
		creator.notify_changed("", false)


func _refresh_ground_slot_options() -> void:
	if _ground_slot_select == null:
		return
	var current := Ui.option_value(_ground_slot_select)
	Ui.clear_option(_ground_slot_select)
	var slots: Array = []
	if _shape != null:
		for slot in _shape.get_slots():
			slots.append(str(slot))
	if slots.is_empty():
		slots.append("top")
	for slot in slots:
		_ground_slot_select.add_item(str(slot), _ground_slot_select.item_count)
		_ground_slot_select.set_item_metadata(_ground_slot_select.item_count - 1, str(slot))
	if current != "" and slots.has(current):
		Ui.option_select(_ground_slot_select, current)
	elif slots.has("top"):
		Ui.option_select(_ground_slot_select, "top")
	else:
		Ui.option_select(_ground_slot_select, str(slots[0]))


func _refresh_list() -> void:
	if _list_box == null:
		return
	Ui.clear(_list_box)
	var ids: Array = pack.shape_defs.keys()
	ids.sort()
	for id in ids:
		var def: Dictionary = pack.shape_defs[id]
		var text := pack.content_display_name(def, str(id))
		var btn := Ui.list_button(text, str(id) == _selected_id, func(): _select(str(id), true))
		btn.tooltip_text = "id: %s" % id
		_list_box.add_child(btn)


func _select(id: String, reset_camera: bool) -> void:
	if not pack.shape_defs.has(id):
		return
	_selected_id = id
	_shape = pack.shape_resource(id)
	_sketch = SketchLayer.new()
	_sketch.use_bounds = true
	_sketch.bounds_min = Vector3.ZERO
	_sketch.bounds_max = Vector3.ONE
	_sketch.from_dict(pack.shape_defs[id].get("sketch", {}))
	_selected_face = -1
	_selected_stroke = -1
	_undo_stack.clear()
	_redo_stack.clear()
	_message_label.text = ""
	_preview_initialized = false
	if _workspace != null:
		_workspace.reset()
	_refresh_list()
	_refresh_all()
	if reset_camera or not _preview_initialized:
		_frame_camera()


func open_entry_or_new(entry_id: String = "") -> void:
	if entry_id != "" and pack != null and pack.shape_defs.has(entry_id):
		_select(entry_id, true)
	else:
		_on_new()


func _frame_camera() -> void:
	_preview.target = Vector3(0.5, 0.5, 0.5)
	_preview.distance = 3.6
	_preview.yaw = deg_to_rad(35.0)
	_preview.pitch = deg_to_rad(24.0)
	_preview._update_camera()
	_preview_initialized = true


func _shape_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.56, 0.66, 0.82)
	material.roughness = 0.62
	material.metallic = 0.08
	return material


func _refresh_preview() -> void:
	if _preview == null:
		return
	_preview.clear_content()
	_faces = []
	if _shape == null:
		if _workspace != null:
			_workspace.rebuild_overlay()
		return
	_collect_faces()
	var mesh: ArrayMesh = _shape.build_preview_mesh()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _shape_material())
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		_preview.get_content_root().add_child(instance)
	if _workspace != null:
		_workspace.rebuild_overlay()


func _collect_faces() -> void:
	if _shape == null:
		return
	for i in _shape.polygon_count():
		var polygon: Dictionary = _shape.get_polygon(i)
		var positions: PackedVector3Array = polygon.get("positions", PackedVector3Array())
		if positions.size() < 3:
			continue
		var outer_uvs: PackedVector2Array = polygon.get("uvs", PackedVector2Array())
		var all_positions := PackedVector3Array()
		all_positions.append_array(positions)
		var all_uvs := PackedVector2Array()
		all_uvs.append_array(outer_uvs)
		var loop_sizes := PackedInt32Array()
		loop_sizes.append(positions.size())
		var face_holes: Array = []
		for hole_variant in polygon.get("holes", []):
			if not (hole_variant is Dictionary):
				continue
			var hole: Dictionary = hole_variant
			var hole_positions: PackedVector3Array = hole.get("positions", PackedVector3Array())
			if hole_positions.size() < 3:
				continue
			var hole_uvs: PackedVector2Array = hole.get("uvs", PackedVector2Array())
			if hole_uvs.size() != hole_positions.size():
				hole_uvs.resize(hole_positions.size())
			face_holes.append({"positions": hole_positions, "uvs": hole_uvs})
			all_positions.append_array(hole_positions)
			all_uvs.append_array(hole_uvs)
			loop_sizes.append(hole_positions.size())
		_faces.append({
			"positions": positions,
			"holes": face_holes,
			"all_positions": all_positions,
			"normal": _shape.face_normal(i),
			"centroid": _shape.face_centroid(i),
			"slot": str(polygon.get("slot", "")),
			"name": str(polygon.get("name", "")),
			"uvs": all_uvs,
			"triangles": _shape.get_face_triangles(i),
			"loop_sizes": loop_sizes,
		})


func _update_info() -> void:
	if _shape == null:
		_info_label.text = "Aucune forme."
		_validation_label.text = ""
		return
	var info: Dictionary = _shape.get_mesh_info()
	var volume := float(info.get("material_volume", 0.0))
	_info_label.text = "Faces : %d  ·  Triangles : %d\nVolume matière : %.3f\nCoques : %d (%d ext. / %d int.)  ·  Fermée : %s\nCube plein : %s" % [
		int(info.get("polygons", 0)), int(info.get("triangles", 0)), volume,
		int(info.get("shells", 0)), int(info.get("outer_shells", 0)), int(info.get("inner_shells", 0)),
		"oui" if bool(info.get("closed", false)) else "non",
		"oui" if bool(info.get("is_full_cube", false)) else "non"]
	if _sketch != null and not _sketch.is_empty():
		_info_label.text += "\nEsquisse : %d trait(s)  ·  %d face(s) plane(s)" % [_sketch.stroke_count(), _sketch.face_count()]
	var errors: Array = _shape.validate()
	if errors.size() == 1 and str(errors[0]).contains("aucune face") and _sketch != null and not _sketch.is_empty():
		_validation_label.text = "Esquisse valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	elif errors.is_empty():
		_validation_label.text = "Forme valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_validation_label.text = "%d erreur(s) : %s" % [errors.size(), " · ".join(errors.slice(0, 2))]
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))


func _on_name_changed(new_name: String) -> void:
	if _updating or _selected_id == "" or not pack.shape_defs.has(_selected_id):
		return
	pack.shape_defs[_selected_id]["name"] = new_name.strip_edges()
	if creator != null:
		creator.notify_changed("")


func _push_undo() -> void:
	if _shape == null:
		return
	_undo_stack.append(_snapshot())
	if _undo_stack.size() > 32:
		_undo_stack.pop_front()
	_redo_stack.clear()


func _can_undo() -> bool:
	return not _undo_stack.is_empty()


func _can_redo() -> bool:
	return not _redo_stack.is_empty()


func _on_clear_shape() -> void:
	if _shape == null:
		return
	if _workspace != null:
		_workspace.reset()
	_push_undo()
	_shape.set_polygons([])
	_sketch.clear()
	_selected_face = -1
	_selected_face_vertex = -1
	_selected_stroke = -1
	_set_message("Forme vidée : posez des traits avec le Crayon (les boucles planes créent des faces).")
	_commit_shape()
	if _workspace != null and _faces.is_empty():
		_workspace.set_tool("pencil")


func _on_undo() -> void:
	if _shape == null or _undo_stack.is_empty():
		return
	_redo_stack.append(_snapshot())
	var snapshot: Dictionary = _undo_stack.pop_back()
	_restore_snapshot(snapshot)
	_selected_face = -1
	_selected_face_vertex = -1
	_selected_stroke = -1
	_message_label.text = "Opération annulée."
	_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))
	_commit_shape()


func _on_redo() -> void:
	if _shape == null or _redo_stack.is_empty():
		return
	_undo_stack.append(_snapshot())
	var snapshot: Dictionary = _redo_stack.pop_back()
	_restore_snapshot(snapshot)
	_selected_face = -1
	_selected_face_vertex = -1
	_selected_stroke = -1
	_message_label.text = "Opération rétablie."
	_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))
	_commit_shape()


func _commit_shape() -> void:
	if _shape == null or _selected_id == "":
		return
	pack.shape_defs[_selected_id]["data"] = VoxelContentPack.shape_to_dict(_shape)
	pack.shape_defs[_selected_id]["sketch"] = _sketch.to_dict()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()


func _on_new() -> void:
	var id := VoxelContentPack.next_id("shape", pack.shape_defs)
	var shape := VoxelShape.new()
	shape.make_box(1.0)
	var display := pack.make_content_display_name("shape", id, "Forme %d" % (pack.shape_defs.size() + 1))
	pack.shape_defs[id] = {"id": id, "name": display, "data": VoxelContentPack.shape_to_dict(shape)}
	pack.invalidate()
	_selected_id = id
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Nouvelle forme « %s »." % display)


func _on_duplicate() -> void:
	if _selected_id == "" or not pack.shape_defs.has(_selected_id):
		return
	var source: Dictionary = pack.shape_defs[_selected_id]
	var id := VoxelContentPack.next_id(str(_selected_id), pack.shape_defs)
	var base_name := str(source.get("name", _selected_id))
	pack.shape_defs[id] = {
		"id": id,
		"name": pack.make_content_display_name("shape", id, base_name + " copie", base_name),
		"data": (source.get("data", {}) as Dictionary).duplicate(true),
		"sketch": (source.get("sketch", {}) as Dictionary).duplicate(true),
	}
	pack.invalidate()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Forme dupliquée.")
	_refresh_list()


func _on_delete() -> void:
	if _selected_id == "" or not pack.shape_defs.has(_selected_id):
		return
	if _workspace != null:
		_workspace.reset()
	pack.shape_defs.erase(_selected_id)
	pack.invalidate()
	_selected_id = ""
	_shape = null
	_selected_face = -1
	_undo_stack.clear()
	_redo_stack.clear()
	_refresh_list()
	if not pack.shape_defs.is_empty():
		var ids: Array = pack.shape_defs.keys()
		ids.sort()
		_select(str(ids[0]), true)
	else:
		_refresh_all()
	if creator != null:
		creator.notify_changed("Forme supprimée.")
