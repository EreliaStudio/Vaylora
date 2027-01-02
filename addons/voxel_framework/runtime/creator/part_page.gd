extends Control
## In-game Model Part editor: free geometric forms combined with CSG, articulation slots,
## baked geometry and a generated UV texture that can be repainted outside and reloaded.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")
const SketchLayer = preload("res://addons/voxel_framework/runtime/creator/sketch_layer.gd")

const PALETTE := [
	Color(0.34, 0.5, 0.7), Color(0.46, 0.64, 0.86), Color(0.27, 0.82, 0.96),
	Color(0.36, 0.4, 0.47), Color(0.75, 0.55, 0.32), Color(0.52, 0.72, 0.38),
	Color(0.78, 0.36, 0.36), Color(0.66, 0.5, 0.82)]

var pack: VoxelContentPack
var creator = null

var _built := false
var _list_box: VBoxContainer
var _preview: VoxelPreviewStage
var _name_edit: LineEdit
var _color_picker: ColorPickerButton
var _info_label: Label
var _slots_list: VBoxContainer
var _add_anchor_button: Button
var _slot_props: VBoxContainer
var _slot_summary: Label
var _texture_rect: TextureRect
var _ppu_spin: SpinBox
var _texture_path_label: Label
var _texture_hint: Label
var _validation_label: Label
var _message_label: Label
var _right_panel: PanelContainer
var _root_box: HBoxContainer
var _delete_button: Button
var _open_model_button: Button
var _regenerate_button: Button
var _export_button: Button
var _reload_button: Button
var _copy_path_button: Button

var _selected_id := ""
var _selected_slot := -1
var _updating := false
var _preview_initialized := false
var _geometry_dirty := false
var _undo_stack: Array = []
var _redo_stack: Array = []

# Shared SketchUp-style modeling workspace (Crayon + Pousser/Tirer).
var _workspace: VoxelSketchWorkspace
var _baked_faces: Array = []
var _sketch = SketchLayer.new()
var _selected_stroke := -1

func setup(p_pack: VoxelContentPack, p_creator) -> void:
	pack = p_pack
	creator = p_creator
	_sketch.use_bounds = true
	_sketch.bounds_min = Vector3(-8.0, -8.0, -8.0)
	_sketch.bounds_max = Vector3(8.0, 8.0, 8.0)
	if not _built:
		_build()
		_built = true
	_refresh_list()
	var ids := _sorted_ids()
	if _selected_id != "" and pack.part_defs.has(_selected_id):
		_select(_selected_id, false)
	elif not ids.is_empty():
		_select(str(ids[0]), true)
	else:
		_selected_id = ""
		_refresh_all()


func on_shown() -> void:
	_refresh_list()
	_refresh_all()


func _sorted_ids() -> Array:
	var ids: Array = pack.part_defs.keys()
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

	# ---- Center: preview ----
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

	# ---- Right: properties ----
	var right := Ui.panel()
	right.custom_minimum_size.x = 380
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
	_name_edit = Ui.line_edit("", "Nom de la partie")
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.focus_exited.connect(func() -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	props.add_child(_name_edit)
	var color_row := Ui.hbox(6)
	var color_lbl := Ui.muted("Couleur de base")
	color_lbl.custom_minimum_size.x = 76
	color_row.add_child(color_lbl)
	_color_picker = Ui.color_editor(Color(0.34, 0.5, 0.7), _on_color_changed)
	color_row.add_child(_color_picker)
	props.add_child(color_row)
	_info_label = Ui.muted("")
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_info_label)
	props.add_child(Ui.divider())


	# Slots / anchors: row list (name + relative position + trash icon), wide add button below.
	props.add_child(Ui.section("EMPLACEMENTS D'ARTICULATION"))
	_slots_list = Ui.vbox(4)
	props.add_child(_slots_list)
	_add_anchor_button = Ui.button("Ajouter un ancrage", true)
	_add_anchor_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_anchor_button.custom_minimum_size = Vector2(0, 32)
	_add_anchor_button.tooltip_text = "Ajouter un ancrage (emplacement d'articulation)"
	_add_anchor_button.pressed.connect(_on_add_slot)
	props.add_child(_add_anchor_button)
	_slot_summary = Ui.muted("Sélectionnez un ancrage pour régler sa position et son orientation.")
	props.add_child(_slot_summary)
	_slot_props = Ui.vbox(6)
	props.add_child(_slot_props)
	props.add_child(Ui.divider())

	# Texture
	props.add_child(Ui.section("TEXTURE GÉNÉRÉE"))
	_texture_hint = Ui.muted("Texture PNG produite à partir des faces de la partie. Redessinez-la dans un logiciel externe puis rechargez-la.")
	_texture_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_texture_hint)
	var ppu_row := Ui.hbox(6)
	var ppu_lbl := Ui.muted("Pixels / unité")
	ppu_lbl.custom_minimum_size.x = 96
	ppu_row.add_child(ppu_lbl)
	_ppu_spin = Ui.spin(4.0, 512.0, 4.0, 64.0, 0)
	_ppu_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ppu_spin.tooltip_text = "Pixels par unité de taille pour les zones de la texture générée (référence 512×512)"
	_ppu_spin.value_changed.connect(_on_pixels_per_unit_changed)
	ppu_row.add_child(_ppu_spin)
	props.add_child(ppu_row)
	props.add_child(Ui.wrapped_muted("Chaque face reçoit une zone de pixels proportionnelle à ses dimensions réelles (plus de cases carrées uniques)."))
	var tex_holder := CenterContainer.new()
	props.add_child(tex_holder)
	_texture_rect = TextureRect.new()
	_texture_rect.custom_minimum_size = Vector2(200, 200)
	_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex_holder.add_child(_texture_rect)
	_texture_path_label = Ui.muted("")
	_texture_path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	props.add_child(_texture_path_label)
	var tex_actions := GridContainer.new()
	tex_actions.columns = 2
	tex_actions.add_theme_constant_override("h_separation", 6)
	tex_actions.add_theme_constant_override("v_separation", 6)
	props.add_child(tex_actions)
	_copy_path_button = Ui.button("Copier le chemin")
	_copy_path_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_path_button.custom_minimum_size = Vector2(0, 30)
	_copy_path_button.tooltip_text = "Copier le chemin de la texture"
	_copy_path_button.pressed.connect(func():
		if _selected_id != "":
			DisplayServer.clipboard_set(ProjectSettings.globalize_path(pack.part_texture_path(_selected_id)))
			_message_label.text = "Chemin de la texture copié."
			_message_label.add_theme_color_override("font_color", Color("#34D399"))
	)
	tex_actions.add_child(_copy_path_button)
	_regenerate_button = Ui.button("Régénérer", true)
	_regenerate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_regenerate_button.custom_minimum_size = Vector2(0, 30)
	_regenerate_button.tooltip_text = "Régénérer la texture (écrase le PNG)"
	_regenerate_button.pressed.connect(regenerate_texture)
	tex_actions.add_child(_regenerate_button)
	_reload_button = Ui.button("Recharger")
	_reload_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reload_button.custom_minimum_size = Vector2(0, 30)
	_reload_button.tooltip_text = "Recharger la texture depuis le PNG"
	_reload_button.pressed.connect(reload_texture)
	tex_actions.add_child(_reload_button)
	_export_button = Ui.button("Exporter")
	_export_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_export_button.custom_minimum_size = Vector2(0, 30)
	_export_button.tooltip_text = "Exporter la texture vers user://exports"
	_export_button.pressed.connect(export_texture)
	tex_actions.add_child(_export_button)
	props.add_child(Ui.divider())

	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_validation_label)
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)


# ---------------------------------------------------------------------------
# List & selection
# ---------------------------------------------------------------------------

func _refresh_list() -> void:
	if _list_box == null:
		return
	Ui.clear(_list_box)
	for id in _sorted_ids():
		var def: Dictionary = pack.part_defs[id]
		var text := pack.content_display_name(def, str(id))
		var btn := Ui.list_button(text, str(id) == _selected_id, func(): _select(str(id), true))
		btn.tooltip_text = "id: %s · %d forme(s) · %d slot(s)" % [id, (def.get("forms", []) as Array).size(), (def.get("slots", []) as Array).size()]
		_list_box.add_child(btn)


func _select(id: String, reset_camera: bool) -> void:
	if not pack.part_defs.has(id):
		return
	_selected_id = id
	_selected_slot = -1
	_geometry_dirty = false
	_sketch = SketchLayer.new()
	_sketch.use_bounds = true
	_sketch.bounds_min = Vector3(-8.0, -8.0, -8.0)
	_sketch.bounds_max = Vector3(8.0, 8.0, 8.0)
	_sketch.from_dict(pack.part_defs[id].get("sketch", {}))
	_selected_stroke = -1
	_undo_stack.clear()
	_redo_stack.clear()
	_message_label.text = ""
	if _workspace != null:
		_workspace.reset()
	_preview_initialized = false if reset_camera else _preview_initialized
	_refresh_list()
	_refresh_all()
	if _workspace != null:
		_workspace.refresh_ui()
	if reset_camera or not _preview_initialized:
		_frame_camera()


func _frame_camera() -> void:
	var part := pack.build_part(_selected_id)
	var info: Dictionary = part.get_bake_info()
	var aabb := AABB(Vector3(-0.5, -0.5, -0.5), Vector3(1, 1, 1))
	if info.has("bounds_min") and info.has("bounds_size"):
		aabb = AABB(info["bounds_min"], info["bounds_size"])
	_preview.yaw = deg_to_rad(35.0)
	_preview.pitch = deg_to_rad(24.0)
	_preview.frame_aabb(aabb, 1.12)
	_preview_initialized = true


func _refresh_all() -> void:
	_updating = true
	var has_part := _selected_id != "" and pack.part_defs.has(_selected_id)
	var def: Dictionary = pack.part_defs.get(_selected_id, {}) if has_part else {}
	_name_edit.editable = has_part
	_color_picker.disabled = not has_part
	_regenerate_button.disabled = not has_part
	_export_button.disabled = not has_part
	_reload_button.disabled = not has_part
	_copy_path_button.disabled = not has_part
	_name_edit.text = str(def.get("name", _selected_id)) if has_part else ""
	_color_picker.color = VoxelContentPack.color_of(def.get("base_color", [0.34, 0.5, 0.7, 1.0])) if has_part else Color(0.34, 0.5, 0.7)
	if _ppu_spin != null:
		_ppu_spin.value = float(def.get("pixels_per_unit", 64.0))
		_ppu_spin.editable = has_part
	_updating = false
	_rebuild_slots_list()
	_rebuild_slot_props()
	_refresh_texture_preview()
	_refresh_preview()
	_update_validation()
	if creator != null:
		creator.notify_changed("", false)


func _def() -> Dictionary:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return {}
	return pack.part_defs[_selected_id]


func _forms() -> Array:
	var d := _def()
	if not d.has("forms"):
		d["forms"] = []
	return d["forms"]


func _slots() -> Array:
	var d := _def()
	if not d.has("slots"):
		d["slots"] = []
	return d["slots"]



# ---------------------------------------------------------------------------
# Slots
# ---------------------------------------------------------------------------

func _rebuild_slots_list() -> void:
	Ui.clear(_slots_list)
	var slots := _slots()
	if slots.is_empty():
		_slots_list.add_child(Ui.muted("Aucun ancrage."))
		return
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var pos := VoxelContentPack.v3(slot.get("position", [0, 0, 0]))
		var slot_name := str(slot.get("name", "slot"))
		var row := Ui.hbox(4)
		_slots_list.add_child(row)
		var select_btn := Ui.list_button("%s   ·   (%.2f, %.2f, %.2f)" % [slot_name, pos.x, pos.y, pos.z], i == _selected_slot, func():
			_selected_slot = i
			_rebuild_slots_list()
			_rebuild_slot_props()
		)
		select_btn.tooltip_text = "Position relative à la partie : (%.2f, %.2f, %.2f)" % [pos.x, pos.y, pos.z]
		row.add_child(select_btn)
		var remove_btn := Ui.button("", false, true)
		remove_btn.custom_minimum_size = Vector2(32, 30)
		Icons.apply_icon(remove_btn, "delete", "Retirer l'ancrage", 16)
		remove_btn.pressed.connect(func(): _on_delete_slot_at(i))
		row.add_child(remove_btn)


func _on_add_slot() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	var slots := _slots()
	var used: Dictionary = {}
	for slot in slots:
		used[str(slot.get("name", ""))] = true
	var index := 1
	while used.has("anchor_%d" % index):
		index += 1
	slots.append({"name": "anchor_%d" % index, "position": [0.0, 0.5, 0.0], "rotation": [0.0, 0.0, 0.0]})
	_selected_slot = slots.size() - 1
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_slots_list()
	_rebuild_slot_props()
	_refresh_preview()
	_update_validation()
	_message_label.text = "Ancrage « anchor_%d » ajouté." % index
	_message_label.add_theme_color_override("font_color", Color("#34D399"))


func _on_delete_slot() -> void:
	_on_delete_slot_at(_selected_slot)


func _on_delete_slot_at(index: int) -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	var slots := _slots()
	if index < 0 or index >= slots.size():
		return
	var removed_name := str((slots[index] as Dictionary).get("name", "anchor"))
	slots.remove_at(index)
	if _selected_slot == index:
		_selected_slot = -1
	elif _selected_slot > index:
		_selected_slot -= 1
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_slots_list()
	_rebuild_slot_props()
	_refresh_preview()
	_update_validation()
	_message_label.text = "Ancrage « %s » retiré." % removed_name
	_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))


func _slot_changed() -> void:
	if _updating or _selected_id == "":
		return
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_preview()
	_update_validation()
	_rebuild_slots_list()


func _rebuild_slot_props() -> void:
	Ui.clear(_slot_props)
	var slots := _slots()
	if _selected_slot < 0 or _selected_slot >= slots.size():
		_slot_summary.text = "Aucun ancrage sélectionné." if slots.is_empty() else "Sélectionnez un ancrage dans la liste."
		return
	var slot: Dictionary = slots[_selected_slot]
	_slot_summary.text = "Ancrage « %s »" % str(slot.get("name", "slot"))
	var name_row := Ui.hbox(6)
	var lbl := Ui.muted("Nom")
	lbl.custom_minimum_size.x = 76
	name_row.add_child(lbl)
	var name_edit := Ui.line_edit(str(slot.get("name", "slot")), "nom de l'ancrage")
	name_edit.text_changed.connect(func(text):
		if _updating:
			return
		slot["name"] = VoxelContentPack.slug(text, "slot")
		_slot_changed()
	)
	name_row.add_child(name_edit)
	_slot_props.add_child(name_row)
	_slot_props.add_child(Ui.vec3_row("Position", VoxelContentPack.v3(slot.get("position", [0, 0, 0])), -8.0, 8.0, 0.05, func(v):
		slot["position"] = VoxelContentPack.a3(v)
		_slot_changed()
	))
	_slot_props.add_child(Ui.vec3_row("Rotation", VoxelContentPack.v3(slot.get("rotation", [0, 0, 0])), -180.0, 180.0, 5.0, func(v):
		slot["rotation"] = VoxelContentPack.a3(v)
		_slot_changed()
	))


# ---------------------------------------------------------------------------
# Texture & preview
# ---------------------------------------------------------------------------

func _refresh_texture_preview() -> void:
	if _texture_rect == null:
		return
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		_texture_rect.texture = null
		_texture_path_label.text = ""
		return
	var image := pack.part_image(_selected_id, true)
	if image != null:
		_texture_rect.texture = ImageTexture.create_from_image(image)
	_texture_path_label.text = "PNG : %s" % pack.part_texture_path(_selected_id)
	if _geometry_dirty:
		_texture_hint.text = "Géométrie modifiée : la disposition UV a changé. Utilisez « Régénérer la texture » (écrase le PNG) ou adaptez votre texture."
		_texture_hint.add_theme_color_override("font_color", Color("#FBBF24"))
	else:
		_texture_hint.text = "Texture PNG produite à partir des faces de la partie. Redessinez-la dans un logiciel externe puis rechargez-la."
		_texture_hint.add_theme_color_override("font_color", Color("#7389A8"))


func _refresh_preview(reset_camera: bool = false) -> void:
	if _preview == null:
		return
	_preview.clear_content()
	_baked_faces = []
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	var part := pack.build_part(_selected_id)
	_baked_faces = part.get_baked_faces()
	var mesh := part.build_mesh()
	if mesh != null and mesh.get_surface_count() > 0:
		var material := StandardMaterial3D.new()
		material.roughness = 0.82
		material.metallic = 0.0
		var image := pack.part_image(_selected_id, true)
		if image != null:
			material.albedo_texture = ImageTexture.create_from_image(image)
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		else:
			material.albedo_color = part.get_base_color()
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		_preview.get_content_root().add_child(instance)
	_preview.get_content_root().add_child(_preview.make_slot_markers(part.get_slots()))
	if _workspace != null:
		_workspace.rebuild_overlay()
	if reset_camera:
		_frame_camera()


func regenerate_texture() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	var part := pack.build_part(_selected_id)
	var image := part.generate_texture(512)
	pack.save_part_texture(_selected_id, image)
	_geometry_dirty = false
	_persist_part_meta()
	_refresh_texture_preview()
	_refresh_preview()
	_update_validation()
	var image_size := image.get_size()
	var bake: Dictionary = part.get_bake_info()
	_message_label.text = "Texture régénérée (%d×%d, %d px/u) et enregistrée dans le pack." % [image_size.x, image_size.y, int(round(float(bake.get("pixels_per_unit", 64.0))))]
	_message_label.add_theme_color_override("font_color", Color("#34D399"))
	if creator != null:
		creator.notify_changed("")


func reload_texture() -> void:
	if _selected_id == "":
		return
	if pack.reload_part_texture(_selected_id):
		_refresh_texture_preview()
		_refresh_preview()
		_message_label.text = "Texture rechargée depuis le PNG du pack."
		_message_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_message_label.text = "Aucun PNG trouvé pour cette partie."
		_message_label.add_theme_color_override("font_color", Color("#F87171"))


func export_texture() -> void:
	if _selected_id == "":
		return
	var image := pack.part_image(_selected_id, true)
	if image == null:
		return
	var export_dir := "user://exports"
	DirAccess.make_dir_recursive_absolute(export_dir)
	var path := export_dir.path_join("%s.png" % _selected_id)
	image.save_png(path)
	_message_label.text = "Texture exportée : %s" % ProjectSettings.globalize_path(path)
	_message_label.add_theme_color_override("font_color", Color("#34D399"))


func _on_pixels_per_unit_changed(value: float) -> void:
	if _updating or _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	pack.part_defs[_selected_id]["pixels_per_unit"] = float(value)
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	regenerate_texture()


func _on_color_changed(color: Color) -> void:
	if _updating or _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	pack.part_defs[_selected_id]["base_color"] = VoxelContentPack.acolor(color)
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_preview()
	_update_validation()


func _on_name_changed(text: String) -> void:
	if _updating or _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	pack.part_defs[_selected_id]["name"] = text.strip_edges()
	if creator != null:
		creator.notify_changed("")


func _persist_part_meta() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	pack.part_defs[_selected_id]["texture"] = "textures/parts/%s.png" % _selected_id


func _update_validation() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		_validation_label.text = ""
		_info_label.text = "Aucune partie."
		if _workspace != null:
			_workspace.refresh_ui()
		return
	var part := pack.build_part(_selected_id)
	var info: Dictionary = part.get_bake_info()
	var atlas_size := int(info.get("texture_size", 512))
	var effective_ppu := int(round(float(info.get("pixels_per_unit", info.get("requested_pixels_per_unit", 64.0)))))
	_info_label.text = "%d polygones · %d triangles · %d slot(s)\natlas %d×%d · %d px/u" % [
		int(info.get("polygons", 0)), int(info.get("triangles", 0)), int(info.get("slots", 0)),
		atlas_size, atlas_size, effective_ppu]
	if _sketch != null and not _sketch.is_empty():
		_info_label.text += "\nEsquisse : %d trait(s) · %d face(s) plane(s)" % [_sketch.stroke_count(), _sketch.face_count()]
	var errors: Array = part.validate()
	if errors.is_empty():
		_validation_label.text = "Partie valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_validation_label.text = "%d erreur(s) : %s" % [errors.size(), " · ".join(errors.slice(0, 2))]
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))
	if _workspace != null:
		_workspace.refresh_ui()


# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# Undo / redo (forms + sketch snapshots)
# ---------------------------------------------------------------------------

func _snapshot() -> Dictionary:
	return {
		"forms": (_forms() as Array).duplicate(true),
		"sketch": _sketch.to_dict().duplicate(true),
	}


func _push_undo_snapshot() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	_undo_stack.append(_snapshot())
	if _undo_stack.size() > 32:
		_undo_stack.pop_front()
	_redo_stack.clear()


func _can_undo() -> bool:
	return not _undo_stack.is_empty()


func _can_redo() -> bool:
	return not _redo_stack.is_empty()


func _restore_forms_snapshot(snapshot) -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	if snapshot is Dictionary and (snapshot as Dictionary).has("forms"):
		var snap: Dictionary = snapshot
		pack.part_defs[_selected_id]["forms"] = (snap.get("forms", []) as Array).duplicate(true)
		_sketch.from_dict(snap.get("sketch", {}))
	else:
		pack.part_defs[_selected_id]["forms"] = (snapshot as Array).duplicate(true)
	pack.part_defs[_selected_id]["sketch"] = _sketch.to_dict()
	_selected_stroke = -1
	_geometry_dirty = true
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_on_workspace_refresh()


func _on_undo() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id) or _undo_stack.is_empty():
		return
	_redo_stack.append(_snapshot())
	var snapshot = _undo_stack.pop_back()
	_restore_forms_snapshot(snapshot)
	_set_message("Opération annulée.")


func _on_redo() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id) or _redo_stack.is_empty():
		return
	_undo_stack.append(_snapshot())
	var snapshot = _redo_stack.pop_back()
	_restore_forms_snapshot(snapshot)
	_set_message("Opération rétablie.")


func _header_items() -> Array:
	var items: Array = []
	for id in _sorted_ids():
		items.append({"id": str(id), "label": pack.content_display_name(pack.part_defs[id], str(id))})
	return items


func _header_current_id() -> String:
	return _selected_id


func _header_open_item(id: String) -> void:
	if pack.part_defs.has(id):
		_select(id, true)


func _on_open_model() -> void:
	if creator != null and creator.has_method("open_page"):
		creator.open_page("model")


# Shared SketchUp-style modeling workspace callbacks
# ---------------------------------------------------------------------------

func _on_workspace_tool_changed(tool: String) -> void:
	if _right_panel != null:
		_right_panel.visible = tool == "select"
	if _root_box != null:
		_root_box.queue_sort()
	if tool != "select" and _selected_stroke != -1:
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
		"open_label": "Ouvrir une partie",
		"items_provider": Callable(self, "_header_items"),
		"current_provider": Callable(self, "_header_current_id"),
		"open_callback": Callable(self, "_header_open_item"),
		"actions": [
			{"label": "Nouvelle", "icon": "new", "primary": true, "callback": Callable(self, "_on_new"), "tooltip": "Nouvelle partie"},
			{"label": "Dupliquer", "icon": "duplicate", "callback": Callable(self, "_on_duplicate"), "tooltip": "Dupliquer la partie"},
			{"label": "Suppr.", "icon": "delete", "danger": true, "callback": Callable(self, "_on_delete"), "tooltip": "Supprimer la partie"},
			{"label": "Éditeur Modèle", "icon": "model", "callback": Callable(self, "_on_open_model"), "tooltip": "Ouvrir dans l'éditeur Modèle"},
		],
		"hint_title": "APERÇU 3D  ·  PASTILLES OR = SLOTS",
		"use_bounds": true,
		"bounds_min": Vector3(-8.0, -8.0, -8.0),
		"bounds_max": Vector3(8.0, 8.0, 8.0),
		"max_depth": 4.0,
		"face_draw_radius": 4.0,
		"ground_grid_center": Vector3.ZERO,
		"ground_grid_extent": 3.0,
		"ground_grid_step": 0.25,
		"ground_grid_medium_step": 0.5,
		"ground_grid_bold_step": 1.0,
		"ground_grid_overflow": 0.2,
		"circle_sides": 32,
		"ground_camera_distance": 4.6,
	}


func _workspace_faces() -> Array:
	return _baked_faces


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
	if _workspace != null:
		_workspace.rebuild_overlay()
		_workspace.refresh_ui()


func _workspace_add_stroke(a: Vector3, b: Vector3, plane_origin: Vector3, plane_normal: Vector3, slot: String) -> Dictionary:
	if _selected_id == "" or not pack.part_defs.has(_selected_id) or _sketch == null:
		return {"ok": false, "error": "Aucune partie."}
	_push_undo_snapshot()
	var result: Dictionary = _sketch.add_stroke(a, b, plane_origin, plane_normal, slot)
	if not bool(result.get("ok", false)):
		_undo_stack.pop_back()
		return result
	_selected_stroke = -1
	pack.part_defs[_selected_id]["sketch"] = _sketch.to_dict()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_on_workspace_refresh()
	var created := int(result.get("created_faces", 0))
	if created > 0:
		_set_message("Trait ajouté : %d face(s) plane(s) créée(s)." % created)
	else:
		_set_message("Trait ajouté.")
	return result


func _workspace_delete_stroke(index: int) -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id) or _sketch == null:
		return
	if index < 0 or index >= _sketch.stroke_count():
		return
	_push_undo_snapshot()
	if not _sketch.delete_stroke(index):
		_undo_stack.pop_back()
		return
	_selected_stroke = -1
	pack.part_defs[_selected_id]["sketch"] = _sketch.to_dict()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_on_workspace_refresh()
	_set_message("Trait supprimé.")


func _set_message(text: String, is_error: bool = false) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", Color("#F87171") if is_error else Color("#34D399"))


func _profile_form_for(signed_depth: float, profile: Array[Vector3], normal: Vector3) -> Dictionary:
	var payload: Array = []
	for point in profile:
		payload.append(VoxelContentPack.a3(point))
	return {
		"op": "subtract" if signed_depth < 0.0 else "add",
		"kind": "profile",
		"profile": payload,
		"normal": VoxelContentPack.a3(normal.normalized()),
		"depth": absf(signed_depth),
		"position": [0.0, 0.0, 0.0],
		"rotation": [0.0, 0.0, 0.0],
	}


func _make_temp_part(forms_arr: Array) -> VoxelModelPart:
	var def: Dictionary = pack.part_defs.get(_selected_id, {})
	var part := VoxelModelPart.new()
	part.set_part_id(str(def.get("id", _selected_id)))
	part.set_part_name(str(def.get("name", _selected_id)))
	part.set_forms(pack.forms_to_runtime(forms_arr))
	part.set_slots(pack._to_slots_array(_selected_id))
	part.set_base_color(VoxelContentPack.color_of(def.get("base_color", [0.62, 0.72, 0.84, 1.0])))
	return part


func _workspace_build_candidate(profile: Array[Vector3], normal: Vector3, signed_depth: float, _slot: String, _holes: Array = []) -> Dictionary:
	var snapshot: Array = _forms().duplicate(true)
	snapshot.append(_profile_form_for(signed_depth, profile, normal))
	var temp_part := _make_temp_part(snapshot)
	var errors: Array = temp_part.validate()
	var info: Dictionary = temp_part.get_bake_info()
	if not errors.is_empty() or int(info.get("polygons", 0)) == 0:
		return {"ok": false, "error": str(errors[0]) if not errors.is_empty() else "L'opération ne produit aucune géométrie."}
	var mesh := temp_part.build_mesh()
	if mesh == null or mesh.get_surface_count() == 0:
		return {"ok": false, "error": "L'opération ne produit aucune géométrie."}
	var material := StandardMaterial3D.new()
	material.roughness = 0.82
	material.metallic = 0.0
	material.albedo_color = temp_part.get_base_color()
	var extra: Array = []
	extra.append(_preview.make_slot_markers(temp_part.get_slots()))
	return {"ok": true, "mesh": mesh, "material": material, "extra_nodes": extra}


func _workspace_commit_profile(profile: Array[Vector3], normal: Vector3, signed_depth: float, _slot: String, _holes: Array = []) -> String:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return "Aucune partie."
	if absf(signed_depth) < 0.02:
		return "Profondeur trop faible."
	var form := _profile_form_for(signed_depth, profile, normal)
	var forms := _forms()
	var snapshot: Array = forms.duplicate(true)
	snapshot.append(form)
	var temp_part := _make_temp_part(snapshot)
	var errors: Array = temp_part.validate()
	var info: Dictionary = temp_part.get_bake_info()
	if not errors.is_empty() or int(info.get("polygons", 0)) == 0:
		return str(errors[0]) if not errors.is_empty() else "L'opération ne produit aucune géométrie."
	_push_undo_snapshot()
	forms.append(form)
	_sketch.consume_face_for_profile(PackedVector3Array(profile), normal)
	pack.part_defs[_selected_id]["sketch"] = _sketch.to_dict()
	_geometry_dirty = true
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_set_message("Profil extrudé (%s). Régénérez la texture pour mettre à jour la disposition UV." % ("creuser" if signed_depth < 0.0 else "ajout"))
	_message_label.add_theme_color_override("font_color", Color("#FBBF24"))
	return ""


func _on_workspace_refresh() -> void:
	_refresh_preview()
	_refresh_texture_preview()
	_update_validation()
	if _workspace != null:
		_workspace.rebuild_overlay()
		_workspace.refresh_ui()


# ---------------------------------------------------------------------------
# CRUD
# ---------------------------------------------------------------------------

func _on_new() -> void:
	var id := VoxelContentPack.next_id("part", pack.part_defs)
	var color: Color = PALETTE[pack.part_defs.size() % PALETTE.size()]
	var def := {
		"id": id,
		"name": pack.make_content_display_name("part", id, "Partie %d" % (pack.part_defs.size() + 1)),
		"forms": [{"op": "add", "kind": "box", "position": [0.0, 0.0, 0.0], "rotation": [0.0, 0.0, 0.0], "size": [1.0, 1.0, 1.0], "sides": 6}],
		"slots": [{"name": "top", "position": [0.0, 0.5, 0.0], "rotation": [0.0, 0.0, 0.0]}],
		"base_color": VoxelContentPack.acolor(color),
		"pixels_per_unit": 64.0,
		"texture": "textures/parts/%s.png" % id,
	}
	pack.part_defs[id] = def
	pack.invalidate()
	var part := pack.build_part(id)
	pack.save_part_texture(id, part.generate_texture(512))
	_selected_id = id
	_selected_slot = -1
	_geometry_dirty = false
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Nouvelle partie « %s »." % def["name"])


func _on_duplicate() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	var source: Dictionary = pack.part_defs[_selected_id]
	var id := VoxelContentPack.next_id(str(_selected_id), pack.part_defs)
	var copy: Dictionary = source.duplicate(true)
	copy["id"] = id
	var base_name := str(source.get("name", _selected_id))
	copy["name"] = pack.make_content_display_name("part", id, base_name + " copie", base_name)
	copy["texture"] = "textures/parts/%s.png" % id
	pack.part_defs[id] = copy
	var image := pack.part_image(_selected_id, true)
	if image != null:
		pack.save_part_texture(id, image.duplicate())
	pack.invalidate()
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Partie dupliquée.")


func _on_delete() -> void:
	if _selected_id == "" or not pack.part_defs.has(_selected_id):
		return
	var old_id := _selected_id
	pack.part_defs.erase(old_id)
	pack.invalidate()
	_selected_id = ""
	_selected_slot = -1
	_undo_stack.clear()
	_redo_stack.clear()
	_refresh_list()
	var ids := _sorted_ids()
	if not ids.is_empty():
		_select(str(ids[0]), true)
	else:
		_refresh_all()
	if creator != null:
		creator.notify_changed("Partie supprimée.")
