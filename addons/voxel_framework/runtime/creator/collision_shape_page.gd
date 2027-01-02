extends Control
## In-game Collision Shape editor: shared SketchUp-style workspace (Crayon + Pousser/Tirer)
## for geometry-only collision shapes and explicit render import.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")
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
var _right_panel: PanelContainer
var _root_box: HBoxContainer
var _undo_button: Button
var _import_confirm: ConfirmationDialog

var _selected_id := ""
var _shape: VoxelCollisionShape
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
	if _selected_id != "" and pack.collision_shape_defs.has(_selected_id):
		_select(_selected_id, false)
	elif not pack.collision_shape_defs.is_empty():
		var ids: Array = pack.collision_shape_defs.keys()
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
	margin.add_child(root)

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

	var right := Ui.panel()
	right.custom_minimum_size.x = 336
	_right_panel = right
	_root_box = root
	root.add_child(right)
	var right_scroll := Ui.scroll()
	right.add_child(right_scroll)
	var props := Ui.vbox(8)
	props.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(props)
	props.add_child(Ui.section("PROPRIÉTÉS"))
	props.add_child(Ui.muted("Clé du nom" if VoxelTranslations.key_mode else "Nom affiché"))
	_name_edit = Ui.line_edit("", "Nom de la collision")
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.focus_exited.connect(func() -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	props.add_child(_name_edit)
	_info_label = Ui.muted("")
	props.add_child(_info_label)
	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_validation_label)
	props.add_child(Ui.divider())
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)

	_import_confirm = ConfirmationDialog.new()
	_import_confirm.title = "Remplacer la collision ?"
	_import_confirm.dialog_text = "Importer copie la géométrie de la forme de rendu et remplace la forme de collision actuelle. Continuer ?"
	_import_confirm.confirmed.connect(_on_import_confirmed)
	add_child(_import_confirm)


func _header_items() -> Array:
	var items: Array = []
	for id in _sorted_ids():
		items.append({"id": str(id), "label": pack.content_display_name(pack.collision_shape_defs[id], str(id))})
	return items


func _header_shape_items() -> Array:
	var items: Array = []
	var ids: Array = pack.shape_defs.keys()
	ids.sort()
	for id in ids:
		items.append({"id": str(id), "label": pack.content_display_name(pack.shape_defs[id], str(id))})
	return items


func _header_current_id() -> String:
	return _selected_id


func _header_open_item(id: String) -> void:
	if pack.collision_shape_defs.has(id):
		_select(id, true)


func _on_import_menu_selected(render_id: String) -> void:
	if _shape == null or render_id == "":
		return
	_import_confirm.set_meta("render_id", render_id)
	_import_confirm.popup_centered()


func _on_workspace_tool_changed(tool: String) -> void:
	if _right_panel != null:
		_right_panel.visible = tool == "select"
	if _root_box != null:
		_root_box.queue_sort()
	if tool != "select" and (_selected_face != -1 or _selected_stroke != -1):
		_selected_face = -1
		_selected_stroke = -1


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
		"tool_changed": Callable(self, "_on_workspace_tool_changed"),
		"get_strokes": Callable(self, "_workspace_strokes"),
		"get_sketch_faces": Callable(self, "_workspace_sketch_faces"),
		"add_stroke": Callable(self, "_workspace_add_stroke"),
		"select_stroke": Callable(self, "_on_workspace_stroke_selected"),
		"selected_stroke_provider": Callable(self, "_workspace_selected_stroke"),
		"delete_stroke": Callable(self, "_workspace_delete_stroke"),
		"open_label": "Ouvrir une collision",
		"items_provider": Callable(self, "_header_items"),
		"current_provider": Callable(self, "_header_current_id"),
		"open_callback": Callable(self, "_header_open_item"),
		"actions": [
			{"label": "Nouvelle", "icon": "new", "primary": true, "callback": Callable(self, "_on_new"), "tooltip": "Nouvelle collision"},
			{"label": "Dupliquer", "icon": "duplicate", "callback": Callable(self, "_on_duplicate"), "tooltip": "Dupliquer la collision"},
			{"label": "Suppr.", "icon": "delete", "danger": true, "callback": Callable(self, "_on_delete"), "tooltip": "Supprimer la collision"},
			{"label": "Vider", "icon": "clear", "callback": Callable(self, "_on_clear_shape"), "tooltip": "Vider la collision (repartir du sol y=0)"},
		],
		"menus": [
			{"label": "Importer rendu", "icon": "import", "tooltip": "Importer depuis une forme de rendu (copie sans lien)", "items_provider": Callable(self, "_header_shape_items"), "callback": Callable(self, "_on_import_menu_selected")},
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
	return ""


func _workspace_strokes() -> Array:
	return _sketch.get_stroke_view() if _sketch != null else []


func _workspace_sketch_faces() -> Array:
	return _sketch.get_faces() if _sketch != null else []


func _workspace_selected_stroke() -> int:
	return _selected_stroke


func _on_workspace_stroke_selected(index: int) -> void:
	if _sketch == null:
		return
	if index < 0 or index >= _sketch.stroke_count():
		_selected_stroke = -1
	else:
		_selected_stroke = index
		_selected_face = -1
	if _workspace != null:
		_workspace.rebuild_overlay()
		_workspace.refresh_ui()


func _snapshot() -> Dictionary:
	return {
		"data": VoxelContentPack.collision_shape_to_dict(_shape).duplicate(true),
		"sketch": _sketch.to_dict().duplicate(true),
	}


func _restore_snapshot(snapshot: Dictionary) -> void:
	if snapshot.has("data"):
		_shape.set_collision_data(snapshot.get("data", {}))
		_sketch.from_dict(snapshot.get("sketch", {}))
	else:
		_shape.set_collision_data(snapshot)


func _workspace_add_stroke(a: Vector3, b: Vector3, plane_origin: Vector3, plane_normal: Vector3, slot: String) -> Dictionary:
	if _shape == null or _selected_id == "" or _sketch == null:
		return {"ok": false, "error": "Aucune collision."}
	_push_undo()
	var result: Dictionary = _sketch.add_stroke(a, b, plane_origin, plane_normal, slot)
	if not bool(result.get("ok", false)):
		_undo_stack.pop_back()
		return result
	_selected_stroke = -1
	_selected_face = -1
	_commit_shape()
	var created := int(result.get("created_faces", 0))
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
	_set_message("Trait supprimé.")
	_commit_shape()


func _set_message(text: String, is_error: bool = false) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", Color("#F87171") if is_error else Color("#34D399"))


func _workspace_build_candidate(profile: Array[Vector3], normal: Vector3, signed_depth: float, _slot: String, _holes: Array = []) -> Dictionary:
	if _shape == null:
		return {"ok": false, "error": "Aucune collision."}
	var temp := VoxelCollisionShape.new()
	temp.set_collision_data(_shape.get_collision_data())
	var err: String = temp.push_pull_profile(PackedVector3Array(profile), normal, signed_depth)
	if err != "":
		if signed_depth < 0.0 and _shape.polygon_count() > 0 and err.contains("supprimerait toute la mati"):
			return {"ok": true, "mesh": null, "material": _collision_material(), "collapse": true}
		return {"ok": false, "error": err}
	var mesh: ArrayMesh = temp.build_preview_mesh()
	if mesh == null or mesh.get_surface_count() == 0:
		return {"ok": false, "error": "L'opération ne produit aucune géométrie."}
	return {"ok": true, "mesh": mesh, "material": _collision_material()}


func _workspace_commit_profile(profile: Array[Vector3], normal: Vector3, signed_depth: float, slot: String, _holes: Array = []) -> String:
	if _shape == null or _selected_id == "":
		return "Aucune collision."
	_push_undo()
	var packed_profile := PackedVector3Array(profile)
	var temp := VoxelCollisionShape.new()
	temp.set_collision_data(_shape.get_collision_data())
	var err: String = temp.push_pull_profile(packed_profile, normal, signed_depth)
	if err != "":
		if signed_depth < 0.0 and _shape.polygon_count() > 0 and err.contains("supprimerait toute la mati"):
			_shape.set_collision_data({})
			_selected_face = -1
			_selected_stroke = -1
			_sketch.collapse_profile_to_strokes(packed_profile, normal, signed_depth, slot)
			pack.collision_shape_defs[_selected_id]["data"] = VoxelContentPack.collision_shape_to_dict(_shape)
			pack.collision_shape_defs[_selected_id]["sketch"] = _sketch.to_dict()
			pack.invalidate()
			if creator != null:
				creator.notify_changed("")
			_refresh_all()
			_set_message("Volume annulé : arêtes converties en segments sur le plan d'origine.")
			return ""
		_undo_stack.pop_back()
		_set_message(err, true)
		return err
	_shape.set_collision_data(temp.get_collision_data())
	_selected_face = -1
	_selected_stroke = -1
	_sketch.consume_face_for_profile(packed_profile, normal)
	pack.collision_shape_defs[_selected_id]["data"] = VoxelContentPack.collision_shape_to_dict(_shape)
	pack.collision_shape_defs[_selected_id]["sketch"] = _sketch.to_dict()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()
	_set_message("Profil extrudé (%s)." % ("creuser" if signed_depth < 0.0 else "ajout"))
	return ""


func _on_workspace_refresh() -> void:
	_refresh_all()


func _collect_spinboxes(node: Node, target: Array[SpinBox]) -> void:
	for child in node.get_children():
		if child is SpinBox:
			target.append(child)
		else:
			_collect_spinboxes(child, target)


func _sorted_ids() -> Array:
	var ids: Array = pack.collision_shape_defs.keys()
	ids.sort()
	return ids


func _refresh_list() -> void:
	if _list_box == null:
		return
	Ui.clear(_list_box)
	for id in _sorted_ids():
		var def: Dictionary = pack.collision_shape_defs[id]
		var btn := Ui.list_button(pack.content_display_name(def, str(id)), str(id) == _selected_id, func(): _select(str(id), true))
		btn.tooltip_text = "id: %s" % id
		_list_box.add_child(btn)


func _select(id: String, reset_camera: bool) -> void:
	if not pack.collision_shape_defs.has(id):
		return
	_selected_id = id
	_shape = pack.collision_shape_resource(id)
	_sketch = SketchLayer.new()
	_sketch.use_bounds = true
	_sketch.bounds_min = Vector3.ZERO
	_sketch.bounds_max = Vector3.ONE
	_sketch.from_dict(pack.collision_shape_defs[id].get("sketch", {}))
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
	if entry_id != "" and pack != null and pack.collision_shape_defs.has(entry_id):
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


func _refresh_all() -> void:
	_updating = true
	var has_shape := _shape != null
	_name_edit.editable = has_shape
	if has_shape:
		_name_edit.text = str(pack.collision_shape_defs[_selected_id].get("name", _selected_id))
	else:
		_name_edit.text = ""
	if _undo_button != null:
		_undo_button.disabled = _undo_stack.is_empty()
	_updating = false
	_update_info()
	_refresh_preview()
	if _workspace != null:
		_workspace.rebuild_overlay()
		_workspace.refresh_ui()


func _collision_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.68, 0.92)
	material.roughness = 0.7
	material.metallic = 0.05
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
		mesh.surface_set_material(0, _collision_material())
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
		_faces.append({
			"positions": positions,
			"normal": _shape.face_normal(i),
			"centroid": _shape.face_centroid(i),
		})


func _update_info() -> void:
	if _shape == null:
		_info_label.text = "Aucune collision."
		_validation_label.text = ""
		return
	_info_label.text = "Polygones : %d · cube plein : %s" % [_shape.polygon_count(), "oui" if _shape.is_full_cube() else "non"]
	if _sketch != null and not _sketch.is_empty():
		_info_label.text += "\nEsquisse : %d trait(s) · %d face(s) plane(s)" % [_sketch.stroke_count(), _sketch.face_count()]
	var errors: Array = _shape.validate()
	if errors.size() == 1 and str(errors[0]).contains("aucune face") and _sketch != null and not _sketch.is_empty():
		_validation_label.text = "Esquisse valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	elif errors.is_empty():
		_validation_label.text = "Collision valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_validation_label.text = "%d erreur(s) : %s" % [errors.size(), " · ".join(errors.slice(0, 2))]
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))


func _on_name_changed(new_name: String) -> void:
	if _updating or _selected_id == "" or not pack.collision_shape_defs.has(_selected_id):
		return
	pack.collision_shape_defs[_selected_id]["name"] = new_name.strip_edges()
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


func _commit_shape() -> void:
	if _shape == null or _selected_id == "":
		return
	pack.collision_shape_defs[_selected_id]["data"] = VoxelContentPack.collision_shape_to_dict(_shape)
	pack.collision_shape_defs[_selected_id]["sketch"] = _sketch.to_dict()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()


func _on_clear_shape() -> void:
	if _shape == null:
		return
	if _workspace != null:
		_workspace.reset()
	_push_undo()
	_shape.clear()
	_sketch.clear()
	_selected_face = -1
	_selected_stroke = -1
	_set_message("Collision vidée : posez des traits avec le Crayon (les boucles planes créent des faces).")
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
	_selected_stroke = -1
	_message_label.text = "Opération rétablie."
	_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))
	_commit_shape()


func _on_import_confirmed() -> void:
	var render_id := str(_import_confirm.get_meta("render_id", ""))
	_import_from_render(render_id)

## Explicit copy-import: copies polygon positions only (slots/UVs stripped).
func _import_from_render(render_id: String) -> bool:
	if _shape == null or not pack.shape_defs.has(render_id):
		_set_message("Forme de rendu introuvable.", true)
		return false
	if _workspace != null:
		_workspace.reset()
	_push_undo()
	var data: Dictionary = pack.render_polygons_as_collision_data(render_id)
	_shape.set_collision_data(data)
	_sketch.clear()
	_selected_face = -1
	_selected_stroke = -1
	_set_message("Import copié depuis « %s » (géométrie seule)." % render_id)
	_commit_shape()
	return true


func _on_new() -> void:
	var id := VoxelContentPack.next_id("collision", pack.collision_shape_defs)
	var shape := VoxelCollisionShape.new()
	shape.make_box(Vector3.ZERO, Vector3.ONE)
	var display := pack.make_content_display_name("collision_shape", id, "Collision %d" % (pack.collision_shape_defs.size() + 1))
	pack.collision_shape_defs[id] = {"id": id, "name": display, "data": VoxelContentPack.collision_shape_to_dict(shape)}
	pack.invalidate()
	_selected_id = id
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Nouvelle collision « %s »." % display)


func _on_duplicate() -> void:
	if _selected_id == "" or not pack.collision_shape_defs.has(_selected_id):
		return
	var source: Dictionary = pack.collision_shape_defs[_selected_id]
	var id := VoxelContentPack.next_id(str(_selected_id), pack.collision_shape_defs)
	var base_name := str(source.get("name", _selected_id))
	pack.collision_shape_defs[id] = {
		"id": id,
		"name": pack.make_content_display_name("collision_shape", id, base_name + " copie", base_name),
		"data": (source.get("data", {}) as Dictionary).duplicate(true),
		"sketch": (source.get("sketch", {}) as Dictionary).duplicate(true),
	}
	pack.invalidate()
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Collision dupliquée.")


func _on_delete() -> void:
	if _selected_id == "" or not pack.collision_shape_defs.has(_selected_id):
		return
	if _workspace != null:
		_workspace.reset()
	pack.collision_shape_defs.erase(_selected_id)
	pack.invalidate()
	_selected_id = ""
	_shape = null
	_selected_face = -1
	_undo_stack.clear()
	_redo_stack.clear()
	_refresh_list()
	if not pack.collision_shape_defs.is_empty():
		var ids: Array = _sorted_ids()
		_select(str(ids[0]), true)
	else:
		_refresh_all()
	if creator != null:
		creator.notify_changed("Collision supprimée.")
