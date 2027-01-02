extends Control
## In-game Voxel editor: registry ID, render/collision shapes, single material, per-slot
## tiles + flipbook parameters, free tags, optional dynamic light profile, textured preview.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")
const DocumentBar = preload("res://addons/voxel_framework/runtime/creator/document_bar.gd")


class AtlasGrid extends Control:
	var texture: Texture2D
	var columns := 4
	var rows := 4
	var selected_index := 0
	var on_selected: Callable

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(220, 220)

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color("#0A1120"))
		if texture != null:
			draw_texture_rect(texture, rect, false)
		var cols := maxi(1, columns)
		var rws := maxi(1, rows)
		for x in cols + 1:
			var px := size.x * float(x) / float(cols)
			draw_line(Vector2(px, 0), Vector2(px, size.y), Color(0.02, 0.04, 0.08, 0.85), 1.0)
		for y in rws + 1:
			var py := size.y * float(y) / float(rws)
			draw_line(Vector2(0, py), Vector2(size.x, py), Color(0.02, 0.04, 0.08, 0.85), 1.0)
		if selected_index >= 0 and selected_index < cols * rws:
			var col := selected_index % cols
			var row := selected_index / cols
			var cell := Rect2(Vector2(size.x * col / cols, size.y * row / rws), Vector2(size.x / cols, size.y / rws))
			draw_rect(cell.grow(-2.0), Color(0.22, 0.74, 1.0, 0.9), false, 3.0)
			draw_rect(cell.grow(-5.0), Color(0.22, 0.74, 1.0, 0.12), true)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var cols := maxi(1, columns)
				var rws := maxi(1, rows)
				var col := clampi(int(mb.position.x / maxf(1.0, size.x) * cols), 0, cols - 1)
				var row := clampi(int(mb.position.y / maxf(1.0, size.y) * rws), 0, rws - 1)
				if on_selected.is_valid():
					on_selected.call(row * cols + col)
				accept_event()


var pack: VoxelContentPack
var creator = null

var _built := false
var _document_bar
var _preview: VoxelPreviewStage
var _name_edit: LineEdit
var _id_spin: SpinBox
var _shape_select: OptionButton
var _collision_select: OptionButton
var _material_select: OptionButton
var _open_shape_button: Button
var _open_collision_button: Button
var _open_material_button: Button
var _slots_box: VBoxContainer
var _atlas_grid: AtlasGrid
var _atlas_info: Label
var _slot_tile_spin: SpinBox
var _slot_span_x_spin: SpinBox
var _slot_span_y_spin: SpinBox
var _slot_anim_check: CheckBox
var _slot_frame_count_spin: SpinBox
var _slot_duration_spin: SpinBox
var _slot_stride_spin: SpinBox
var _slot_controls: Array[Control] = []
var _tags_box: HFlowContainer
var _tag_edit: LineEdit
var _light_check: CheckBox
var _light_controls: VBoxContainer
var _light_type_select: OptionButton
var _light_color_picker: ColorPickerButton
var _light_energy_spin: SpinBox
var _light_range_spin: SpinBox
var _light_attenuation_spin: SpinBox
var _light_offset_spins: Array[SpinBox] = []
var _light_shadow_check: CheckBox
var _light_priority_spin: SpinBox
var _light_flicker_amp_spin: SpinBox
var _light_flicker_speed_spin: SpinBox
var _light_direction_spins: Array[SpinBox] = []
var _light_angle_spin: SpinBox
var _light_angle_attenuation_spin: SpinBox
var _info_label: Label
var _validation_label: Label
var _message_label: Label
var _delete_button: Button
var _preview_rot_select: OptionButton
var _preview_flip_check: CheckBox

var _selected_id := ""
var _selected_slot := ""
var _updating := false
var _preview_initialized := false
var _preview_turns := 0
var _preview_flip := false


func setup(p_pack: VoxelContentPack, p_creator) -> void:
	pack = p_pack
	creator = p_creator
	if not _built:
		_build()
		_built = true
	_refresh_list()
	var ids := _sorted_ids()
	if _selected_id != "" and pack.voxel_defs.has(_selected_id):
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
	var ids: Array = pack.voxel_defs.keys()
	ids.sort_custom(func(a, b): return int(pack.voxel_defs[a].get("registry_id", 0)) < int(pack.voxel_defs[b].get("registry_id", 0)))
	return ids


func _collect_spinboxes(node: Node, target: Array[SpinBox]) -> void:
	for child in node.get_children():
		if child is SpinBox:
			target.append(child)
		else:
			_collect_spinboxes(child, target)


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
	var center_box := Ui.vbox(0)
	center_panel.add_child(center_box)
	_document_bar = DocumentBar.new()
	center_box.add_child(_document_bar)
	_document_bar.setup(
		"Ouvrir un voxel",
		Callable(self, "_open_menu_items"),
		Callable(self, "_current_id"),
		[
			{"id": "new", "icon": "new", "tooltip": "Nouveau voxel", "callback": Callable(self, "_on_new")},
			{"id": "duplicate", "icon": "duplicate", "tooltip": "Dupliquer le voxel", "callback": Callable(self, "_on_duplicate")},
			{"id": "delete", "icon": "delete", "tooltip": "Supprimer le voxel", "danger": true, "callback": Callable(self, "_on_delete")},
		],
		"Aucun voxel")
	_document_bar.open_requested.connect(func(voxel_id: String): _select(voxel_id, true))
	_delete_button = _document_bar.get_button("delete")
	var preview_wrap := Control.new()
	preview_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_wrap.clip_contents = true
	center_box.add_child(preview_wrap)
	_preview = VoxelPreviewStage.new()
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_wrap.add_child(_preview)
	var hint_top := Ui.label("APERÇU DU VOXEL", "SectionLabel")
	hint_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_top.position = Vector2(14, 10)
	preview_wrap.add_child(hint_top)
	var hint := Ui.muted("Clic droit glisser : orbiter  ·  Molette : zoom")
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(14, 34)
	preview_wrap.add_child(hint)
	var orient_row := Ui.hbox(6)
	orient_row.position = Vector2(14, 62)
	var orient_lbl := Ui.muted("Orientation")
	orient_row.add_child(orient_lbl)
	_preview_rot_select = Ui.option([{"id": "0", "label": "0°"}, {"id": "1", "label": "90°"}, {"id": "2", "label": "180°"}, {"id": "3", "label": "270°"}], "0")
	_preview_rot_select.item_selected.connect(func(i):
		_preview_turns = i
		_refresh_preview()
	)
	orient_row.add_child(_preview_rot_select)
	_preview_flip_check = CheckBox.new()
	_preview_flip_check.text = "Renverser"
	_preview_flip_check.toggled.connect(func(pressed):
		_preview_flip = pressed
		_refresh_preview()
	)
	orient_row.add_child(_preview_flip_check)
	preview_wrap.add_child(orient_row)

	var right := Ui.panel()
	right.custom_minimum_size.x = 372
	root.add_child(right)
	var right_scroll := Ui.scroll()
	right.add_child(right_scroll)
	var props := Ui.vbox(8)
	props.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(props)

	props.add_child(Ui.section("DÉFINITION"))
	props.add_child(Ui.wrapped_muted("Un voxel = une forme de rendu, une collision optionnelle, un matériau, des slots (tuiles + flipbook), des tags et une lumière optionnelle."))
	props.add_child(Ui.muted("Clé du nom" if VoxelTranslations.key_mode else "Nom affiché"))
	_name_edit = Ui.line_edit("", "Nom du voxel")
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.focus_exited.connect(func() -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	props.add_child(_name_edit)
	var id_row := Ui.hbox(6)
	var id_lbl := Ui.muted("ID registre")
	id_lbl.custom_minimum_size.x = 88
	id_row.add_child(id_lbl)
	_id_spin = Ui.spin(1, 999999, 1, 1, 0)
	_id_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_id_spin.value_changed.connect(_on_id_changed)
	id_row.add_child(_id_spin)
	props.add_child(id_row)

	_shape_select = _add_selector(props, "Forme de rendu", "render", "_on_shape_selected", "Ouvrir l'éditeur Forme", "shape")
	_collision_select = _add_selector(props, "Collision", "collision", "_on_collision_selected", "Ouvrir l'éditeur Collision", "collision_shape")
	_material_select = _add_selector(props, "Matériau", "material", "_on_material_selected", "Ouvrir l'éditeur Matériaux", "material")

	props.add_child(Ui.divider())
	props.add_child(Ui.section("SLOTS · TUILES & FLIPBOOK"))
	var slots_scroll := ScrollContainer.new()
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	slots_scroll.custom_minimum_size.y = 96
	props.add_child(slots_scroll)
	_slots_box = Ui.vbox(3)
	_slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_scroll.add_child(_slots_box)
	var atlas_holder := CenterContainer.new()
	props.add_child(atlas_holder)
	_atlas_grid = AtlasGrid.new()
	_atlas_grid.custom_minimum_size = Vector2(220, 220)
	_atlas_grid.on_selected = _on_atlas_cell_selected
	atlas_holder.add_child(_atlas_grid)
	_atlas_info = Ui.muted("")
	props.add_child(_atlas_info)
	var tile_row := Ui.hbox(6)
	var tile_lbl := Ui.muted("Tuile départ")
	tile_lbl.custom_minimum_size.x = 88
	tile_row.add_child(tile_lbl)
	_slot_tile_spin = Ui.spin(0, 4096, 1, 0, 0)
	_slot_tile_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_tile_spin.value_changed.connect(func(v): _on_slot_tile_changed(int(v)))
	tile_row.add_child(_slot_tile_spin)
	props.add_child(tile_row)
	_slot_controls.append(_slot_tile_spin)
	var span_row := Ui.hbox(6)
	var span_lbl := Ui.muted("Étendue")
	span_lbl.custom_minimum_size.x = 88
	span_row.add_child(span_lbl)
	_slot_span_x_spin = Ui.spin(1, 64, 1, 1, 0)
	_slot_span_x_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_span_x_spin.value_changed.connect(func(_v): _on_slot_span_changed())
	span_row.add_child(_slot_span_x_spin)
	_slot_controls.append(_slot_span_x_spin)
	var times_lbl := Ui.muted("×")
	span_row.add_child(times_lbl)
	_slot_span_y_spin = Ui.spin(1, 64, 1, 1, 0)
	_slot_span_y_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_span_y_spin.value_changed.connect(func(_v): _on_slot_span_changed())
	span_row.add_child(_slot_span_y_spin)
	_slot_controls.append(_slot_span_y_spin)
	props.add_child(span_row)
	_slot_anim_check = CheckBox.new()
	_slot_anim_check.text = "Animation flipbook"
	_slot_anim_check.toggled.connect(_on_slot_animation_toggled)
	props.add_child(_slot_anim_check)
	_slot_controls.append(_slot_anim_check)
	var frames_row := Ui.hbox(6)
	var frames_lbl := Ui.muted("Frames")
	frames_lbl.custom_minimum_size.x = 88
	frames_row.add_child(frames_lbl)
	_slot_frame_count_spin = Ui.spin(2, 1024, 1, 2, 0)
	_slot_frame_count_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_frame_count_spin.value_changed.connect(func(_v): _on_slot_animation_changed())
	frames_row.add_child(_slot_frame_count_spin)
	_slot_controls.append(_slot_frame_count_spin)
	var stride_lbl := Ui.muted("Pas")
	stride_lbl.custom_minimum_size.x = 36
	frames_row.add_child(stride_lbl)
	_slot_stride_spin = Ui.spin(1, 256, 1, 1, 0)
	_slot_stride_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_stride_spin.value_changed.connect(func(_v): _on_slot_animation_changed())
	frames_row.add_child(_slot_stride_spin)
	_slot_controls.append(_slot_stride_spin)
	props.add_child(frames_row)
	var duration_row := Ui.hbox(6)
	var dur_lbl := Ui.muted("Durée (ms)")
	dur_lbl.custom_minimum_size.x = 88
	duration_row.add_child(dur_lbl)
	_slot_duration_spin = Ui.spin(1.0, 600000.0, 1.0, 800.0, 1)
	_slot_duration_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_duration_spin.value_changed.connect(func(_v): _on_slot_animation_changed())
	duration_row.add_child(_slot_duration_spin)
	_slot_controls.append(_slot_duration_spin)
	props.add_child(duration_row)
	props.add_child(Ui.wrapped_muted("Frames consécutives dans l'atlas, même taille. Pas par défaut = largeur de l'étendue. Aucune phase par cellule : toutes les instances sont synchronisées."))

	props.add_child(Ui.divider())
	props.add_child(Ui.section("TAGS"))
	_tags_box = HFlowContainer.new()
	props.add_child(_tags_box)
	var tag_row := Ui.hbox(6)
	_tag_edit = Ui.line_edit("", "Nouveau tag (libre)")
	_tag_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag_edit.text_submitted.connect(func(_t): _on_add_tag_pressed())
	tag_row.add_child(_tag_edit)
	var tag_add := Ui.button("Ajouter")
	tag_add.pressed.connect(_on_add_tag_pressed)
	tag_row.add_child(tag_add)
	props.add_child(tag_row)

	props.add_child(Ui.divider())
	props.add_child(Ui.section("LUMIÈRE DYNAMIQUE (OPTIONNELLE)"))
	_light_check = CheckBox.new()
	_light_check.text = "Émet une lumière dynamique"
	_light_check.toggled.connect(_on_light_toggled)
	props.add_child(_light_check)
	_light_controls = Ui.vbox(6)
	props.add_child(_light_controls)
	_light_type_select = _add_option_row(_light_controls, "Type", ["omni", "spot"])
	_light_type_select.item_selected.connect(func(_i): _on_light_field_changed())
	var light_color_row := Ui.hbox(6)
	var lc_lbl := Ui.muted("Couleur")
	lc_lbl.custom_minimum_size.x = 88
	light_color_row.add_child(lc_lbl)
	_light_color_picker = Ui.color_editor(Color(1.0, 0.72, 0.35, 1.0), func(_c): _on_light_field_changed())
	light_color_row.add_child(_light_color_picker)
	_light_controls.add_child(light_color_row)
	_light_energy_spin = _add_spin_row(_light_controls, "Énergie", 0.0, 64.0, 0.05, 1.6, 2)
	_light_range_spin = _add_spin_row(_light_controls, "Portée", 0.1, 128.0, 0.1, 9.0, 2)
	_light_attenuation_spin = _add_spin_row(_light_controls, "Atténuation", 0.0, 4.0, 0.05, 1.2, 2)
	var offset_row := Ui.vec3_row("Offset", Vector3(0.5, 0.5, 0.5), 0.0, 1.0, 0.05, func(_v): _on_light_field_changed())
	_light_controls.add_child(offset_row)
	_collect_spinboxes(offset_row, _light_offset_spins)
	_light_shadow_check = CheckBox.new()
	_light_shadow_check.text = "Ombre (selon budget)"
	_light_shadow_check.toggled.connect(func(_p): _on_light_field_changed())
	_light_controls.add_child(_light_shadow_check)
	_light_priority_spin = _add_spin_row(_light_controls, "Priorité", -100, 100, 1, 0, 0)
	_light_flicker_amp_spin = _add_spin_row(_light_controls, "Flicker amp.", 0.0, 1.0, 0.01, 0.08, 2)
	_light_flicker_speed_spin = _add_spin_row(_light_controls, "Flicker vit.", 0.0, 64.0, 0.1, 6.0, 2)
	var direction_row := Ui.vec3_row("Direction", Vector3(0, -1, 0), -1.0, 1.0, 0.05, func(_v): _on_light_field_changed())
	_light_controls.add_child(direction_row)
	_collect_spinboxes(direction_row, _light_direction_spins)
	_light_angle_spin = _add_spin_row(_light_controls, "Angle°", 1.0, 180.0, 1.0, 45.0, 1)
	_light_angle_attenuation_spin = _add_spin_row(_light_controls, "Angle att.", 0.0, 4.0, 0.05, 1.0, 2)

	_info_label = Ui.muted("")
	props.add_child(_info_label)
	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_validation_label)
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)


func _open_related_editor(page_id: String, key: String) -> void:
	if creator == null or not creator.has_method("open_page"):
		return
	var selected_id := ""
	match key:
		"render":
			selected_id = Ui.option_value(_shape_select)
		"collision":
			selected_id = Ui.option_value(_collision_select)
		"material":
			selected_id = Ui.option_value(_material_select)
	creator.open_page(page_id)
	var page = creator.get_page(page_id)
	if page != null and page.has_method("open_entry_or_new"):
		page.open_entry_or_new(selected_id)


func _add_selector(parent: VBoxContainer, label_text: String, key: String, callback: String, open_tooltip: String, open_page_id: String) -> OptionButton:
	var row := Ui.hbox(6)
	var lbl := Ui.muted(label_text)
	lbl.custom_minimum_size.x = 88
	row.add_child(lbl)
	var select := Ui.option([], "")
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if callback == "_on_shape_selected":
		select.item_selected.connect(_on_shape_selected)
	elif callback == "_on_collision_selected":
		select.item_selected.connect(_on_collision_selected)
	else:
		select.item_selected.connect(_on_material_selected)
	row.add_child(select)
	var open_button := Ui.button("")
	open_button.custom_minimum_size = Vector2(32, 30)
	Icons.apply_icon(open_button, "open", open_tooltip, 16)
	open_button.pressed.connect(func(): _open_related_editor(open_page_id, key))
	row.add_child(open_button)
	if key == "render":
		_open_shape_button = open_button
	elif key == "collision":
		_open_collision_button = open_button
	else:
		_open_material_button = open_button
	parent.add_child(row)
	return select


func _add_option_row(parent: VBoxContainer, label_text: String, items: Array) -> OptionButton:
	var row := Ui.hbox(6)
	var lbl := Ui.muted(label_text)
	lbl.custom_minimum_size.x = 88
	row.add_child(lbl)
	var select := Ui.option([], "")
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		select.add_item(str(item), select.item_count)
		select.set_item_metadata(select.item_count - 1, str(item))
	parent.add_child(row)
	row.add_child(select)
	return select


func _add_spin_row(parent: VBoxContainer, label_text: String, minimum: float, maximum: float, step: float, value: float, decimals: int) -> SpinBox:
	var row := Ui.hbox(6)
	var lbl := Ui.muted(label_text)
	lbl.custom_minimum_size.x = 88
	row.add_child(lbl)
	var spin := Ui.spin(minimum, maximum, step, value, decimals)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value_changed.connect(func(_v): _on_light_field_changed())
	parent.add_child(row)
	row.add_child(spin)
	return spin


func _open_menu_items() -> Array:
	var items: Array = []
	for id_variant in _sorted_ids():
		var id := str(id_variant)
		var def: Dictionary = pack.voxel_defs[id]
		items.append({"id": id, "label": "%d · %s" % [int(def.get("registry_id", 0)), pack.content_display_name(def, id)]})
	return items


func _current_id() -> String:
	return _selected_id


func _refresh_list() -> void:
	var has_voxel := _selected_id != "" and pack.voxel_defs.has(_selected_id)
	if _document_bar != null:
		_document_bar.set_open_disabled(pack.voxel_defs.is_empty())
		_document_bar.set_button_disabled("duplicate", not has_voxel)
		_document_bar.set_button_disabled("delete", not has_voxel)


func _select(id: String, reset_camera: bool) -> void:
	if not pack.voxel_defs.has(id):
		return
	_selected_id = id
	_selected_slot = ""
	_preview_initialized = not reset_camera and _preview_initialized
	_refresh_list()
	_refresh_all()
	if reset_camera or not _preview_initialized:
		_preview.target = Vector3(0.5, 0.5, 0.5)
		_preview.distance = 3.4
		_preview.yaw = deg_to_rad(35.0)
		_preview.pitch = deg_to_rad(-24.0)
		_preview._update_camera()
		_preview_initialized = true


func _shape_slots() -> Array:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return []
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var render_info: Dictionary = def.get("render", {})
	var shape: VoxelShape = pack.shape_resource(str(render_info.get("shape", "")))
	if shape == null:
		return []
	var result: Array = []
	for slot in shape.get_slots():
		result.append(str(slot))
	return result


func _selected_material_atlas_info() -> Dictionary:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return {"columns": 1, "rows": 1, "material": ""}
	var material_id := str(pack.voxel_defs[_selected_id].get("material", ""))
	var def: Dictionary = pack.material_defs.get(material_id, {})
	var atlas: Dictionary = def.get("atlas", {})
	return {"columns": maxi(1, int(atlas.get("columns", 1))), "rows": maxi(1, int(atlas.get("rows", 1))), "material": material_id}


func _refresh_all() -> void:
	_updating = true
	var has_voxel := _selected_id != "" and pack.voxel_defs.has(_selected_id)
	var def: Dictionary = pack.voxel_defs.get(_selected_id, {}) if has_voxel else {}
	_name_edit.editable = has_voxel
	_id_spin.editable = has_voxel
	_shape_select.disabled = not has_voxel
	_collision_select.disabled = not has_voxel
	_material_select.disabled = not has_voxel
	_open_shape_button.disabled = not has_voxel
	_open_collision_button.disabled = not has_voxel
	_open_material_button.disabled = not has_voxel
	_delete_button.disabled = not has_voxel
	if has_voxel:
		_name_edit.text = str(def.get("name", _selected_id))
		_id_spin.set_value_no_signal(float(int(def.get("registry_id", 1))))
		var render_info: Dictionary = def.get("render", {}) if def.get("render", {}) is Dictionary else {}
		_populate_options(_shape_select, pack.shape_defs, str(render_info.get("shape", "")), false)
		var collision_info: Dictionary = def.get("collision", {}) if def.get("collision", {}) is Dictionary else {}
		_populate_options(_collision_select, pack.collision_shape_defs, str(collision_info.get("shape", "")), true)
		_populate_options(_material_select, pack.material_defs, str(def.get("material", "")), false)
		if _selected_slot == "":
			var slots := _shape_slots()
			if not slots.is_empty():
				_selected_slot = str(slots[0])
	else:
		_name_edit.text = ""
		Ui.clear_option(_shape_select)
		_shape_select.add_item("—")
		Ui.clear_option(_collision_select)
		_collision_select.add_item("—")
		Ui.clear_option(_material_select)
		_material_select.add_item("—")
	var atlas_info := _selected_material_atlas_info()
	var material_id := str(atlas_info["material"])
	_atlas_grid.texture = pack.material_texture(material_id, true) if material_id != "" else null
	_atlas_grid.columns = int(atlas_info["columns"])
	_atlas_grid.rows = int(atlas_info["rows"])
	_atlas_info.text = "Atlas %d×%d" % [_atlas_grid.columns, _atlas_grid.rows]
	_sync_slot_controls()
	_rebuild_slots()
	_rebuild_tags()
	_refresh_light_controls()
	_atlas_grid.queue_redraw()
	_updating = false
	_update_info_and_validation()
	_refresh_preview()


func _populate_options(select: OptionButton, defs: Dictionary, selected: String, with_none: bool) -> void:
	Ui.clear_option(select)
	if with_none:
		select.add_item("— Aucune (traversable)", select.item_count)
		select.set_item_metadata(select.item_count - 1, "")
	var ids: Array = defs.keys()
	ids.sort()
	for id in ids:
		select.add_item(pack.content_display_name(defs[id], str(id)), select.item_count)
		select.set_item_metadata(select.item_count - 1, str(id))
	VoxelCreatorUi.option_select(select, selected)


func _selected_slot_config() -> Dictionary:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id) or _selected_slot == "":
		return {}
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var slots: Dictionary = def.get("slots", {}) if def.get("slots", {}) is Dictionary else {}
	if not slots.has(_selected_slot) or not (slots[_selected_slot] is Dictionary):
		return {}
	return slots[_selected_slot]


func _set_slot_controls_enabled(enabled: bool, has_animation: bool = false) -> void:
	_slot_tile_spin.editable = enabled
	_slot_span_x_spin.editable = enabled
	_slot_span_y_spin.editable = enabled
	_slot_anim_check.disabled = not enabled
	_slot_frame_count_spin.editable = enabled and has_animation
	_slot_duration_spin.editable = enabled and has_animation
	_slot_stride_spin.editable = enabled and has_animation


func _sync_slot_controls() -> void:
	var cfg := _selected_slot_config()
	var has_slot := not cfg.is_empty()
	_set_slot_controls_enabled(has_slot)
	if not has_slot:
		return
	_updating = true
	var tile := int(cfg.get("tile", 0))
	_atlas_grid.selected_index = tile
	var span = cfg.get("tile_span", [1, 1])
	var span_x := 1
	var span_y := 1
	if span is Array and span.size() >= 2:
		span_x = int(span[0])
		span_y = int(span[1])
	_slot_tile_spin.set_value_no_signal(float(tile))
	_slot_span_x_spin.set_value_no_signal(float(span_x))
	_slot_span_y_spin.set_value_no_signal(float(span_y))
	var anim = cfg.get("animation", null)
	var has_anim := anim is Dictionary
	_slot_anim_check.set_pressed_no_signal(has_anim)
	_set_slot_controls_enabled(true, has_anim)
	if has_anim:
		var animation: Dictionary = anim
		_slot_frame_count_spin.set_value_no_signal(float(int(animation.get("frame_count", 2))))
		var duration_ms := float(animation.get("duration_ms", 0.0))
		if duration_ms <= 0.0:
			duration_ms = float(animation.get("duration", 0.8)) * 1000.0
		_slot_duration_spin.set_value_no_signal(maxf(1.0, duration_ms))
		var stride := int(animation.get("frame_stride", span_x))
		_slot_stride_spin.set_value_no_signal(float(maxi(1, stride)))
	_updating = false


func _rebuild_slots() -> void:
	Ui.clear(_slots_box)
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	var def: Dictionary = pack.voxel_defs[_selected_id]
	if not def.get("slots", null) is Dictionary:
		def["slots"] = {}
	var slots: Dictionary = def["slots"]
	for slot in _shape_slots():
		if not slots.has(slot) or not (slots[slot] is Dictionary):
			slots[slot] = {"tile": 0}
		var cfg: Dictionary = slots[slot]
		var suffix := ""
		if cfg.has("animation") and cfg["animation"] is Dictionary:
			suffix = " · anim %d×%dms" % [int((cfg["animation"] as Dictionary).get("frame_count", 2)), int((cfg["animation"] as Dictionary).get("duration_ms", 800))]
		var text := "%s  →  tuile %d%s" % [slot, int(cfg.get("tile", 0)), suffix]
		var btn := Ui.list_button(text, slot == _selected_slot, func():
			_selected_slot = slot
			_sync_slot_controls()
			_rebuild_slots()
			_atlas_grid.queue_redraw()
		)
		_slots_box.add_child(btn)


func _on_atlas_cell_selected(index: int) -> void:
	if _updating or _selected_slot == "":
		return
	var cfg := _selected_slot_config()
	if cfg.is_empty():
		return
	cfg["tile"] = index
	_slot_tile_spin.set_value_no_signal(float(index))
	_message_label.text = "Slot « %s » → tuile %d." % [_selected_slot, index]
	_message_label.add_theme_color_override("font_color", Color("#34D399"))
	_commit_slot()


func _on_slot_tile_changed(value: int) -> void:
	if _updating:
		return
	var cfg := _selected_slot_config()
	if cfg.is_empty():
		return
	cfg["tile"] = maxi(0, value)
	_atlas_grid.selected_index = value
	_atlas_grid.queue_redraw()
	_commit_slot()


func _on_slot_span_changed() -> void:
	if _updating:
		return
	var cfg := _selected_slot_config()
	if cfg.is_empty():
		return
	cfg["tile_span"] = [maxi(1, int(_slot_span_x_spin.value)), maxi(1, int(_slot_span_y_spin.value))]
	_commit_slot()


func _on_slot_animation_toggled(pressed: bool) -> void:
	if _updating:
		return
	var cfg := _selected_slot_config()
	if cfg.is_empty():
		return
	if pressed:
		var span_x := maxi(1, int(_slot_span_x_spin.value))
		cfg["animation"] = {"frame_count": maxi(2, int(_slot_frame_count_spin.value)), "duration_ms": maxf(1.0, float(_slot_duration_spin.value)), "frame_stride": span_x}
	else:
		cfg.erase("animation")
	_commit_slot()


func _on_slot_animation_changed() -> void:
	if _updating:
		return
	var cfg := _selected_slot_config()
	if cfg.is_empty() or not cfg.has("animation"):
		return
	var animation: Dictionary = cfg["animation"]
	animation["frame_count"] = maxi(2, int(_slot_frame_count_spin.value))
	animation["duration_ms"] = maxf(1.0, float(_slot_duration_spin.value))
	animation["frame_stride"] = maxi(1, int(_slot_stride_spin.value))
	_commit_slot()


func _commit_slot() -> void:
	_message_label.text = ""
	_message_label.add_theme_color_override("font_color", Color("#A9BCD8"))
	_commit(true)


func _rebuild_tags() -> void:
	Ui.clear(_tags_box)
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var tags = def.get("tags", [])
	if not (tags is Array):
		return
	for tag_variant in tags:
		var tag := str(tag_variant)
		var btn := Ui.badge(tag + "  ×", Color("#38BDF8"))
		btn.tooltip_text = "Cliquer pour retirer le tag"
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.gui_input.connect(func(event):
			if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_remove_tag(tag)
		)
		_tags_box.add_child(btn)


func _on_add_tag_pressed() -> void:
	if _selected_id == "":
		return
	var tag := _tag_edit.text.strip_edges()
	if tag == "":
		return
	_tag_edit.text = ""
	if _add_tag(tag):
		_message_label.text = "Tag « %s » ajouté." % tag
		_message_label.add_theme_color_override("font_color", Color("#34D399"))


func _add_tag(tag: String) -> bool:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return false
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var tags: Array = def.get("tags", []) if def.get("tags", []) is Array else []
	var clean := tag.strip_edges()
	if clean == "" or tags.has(clean):
		return false
	tags.append(clean)
	def["tags"] = tags
	_commit()
	return true


func _remove_tag(tag: String) -> void:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var tags: Array = def.get("tags", []) if def.get("tags", []) is Array else []
	tags.erase(tag)
	def["tags"] = tags
	_commit()


func _refresh_light_controls() -> void:
	_updating = true
	var has_voxel := _selected_id != "" and pack.voxel_defs.has(_selected_id)
	var light = pack.voxel_defs.get(_selected_id, {}).get("light", null) if has_voxel else null
	var has_light := light is Dictionary
	_light_check.disabled = not has_voxel
	_light_check.set_pressed_no_signal(has_light)
	_light_controls.visible = has_light
	if has_light:
		var data: Dictionary = light
		Ui.option_select(_light_type_select, str(data.get("type", "omni")))
		_light_color_picker.color = VoxelContentPack.color_of(data.get("color", [1.0, 0.72, 0.35, 1.0]), Color(1.0, 0.72, 0.35, 1.0))
		_light_energy_spin.set_value_no_signal(float(data.get("energy", 1.0)))
		_light_range_spin.set_value_no_signal(float(data.get("range", 8.0)))
		_light_attenuation_spin.set_value_no_signal(float(data.get("attenuation", 1.0)))
		var offset: Array = data.get("offset", [0.5, 0.5, 0.5]) if data.get("offset", null) is Array else [0.5, 0.5, 0.5]
		for i in mini(3, offset.size()):
			_light_offset_spins[i].set_value_no_signal(float(offset[i]))
		_light_shadow_check.set_pressed_no_signal(bool(data.get("shadow", true)))
		_light_priority_spin.set_value_no_signal(float(int(data.get("priority", 0))))
		var flicker: Dictionary = data.get("flicker", {}) if data.get("flicker", {}) is Dictionary else {}
		_light_flicker_amp_spin.set_value_no_signal(float(flicker.get("amplitude", 0.0)))
		_light_flicker_speed_spin.set_value_no_signal(float(flicker.get("speed", 0.0)))
		var direction: Array = data.get("direction", [0, -1, 0]) if data.get("direction", null) is Array else [0, -1, 0]
		for i in mini(3, direction.size()):
			_light_direction_spins[i].set_value_no_signal(float(direction[i]))
		_light_angle_spin.set_value_no_signal(float(data.get("angle", 45.0)))
		_light_angle_attenuation_spin.set_value_no_signal(float(data.get("angle_attenuation", 1.0)))
		var spot := str(data.get("type", "omni")) == "spot"
		for spin in _light_direction_spins:
			spin.editable = true
		_light_angle_spin.editable = true
		_light_angle_attenuation_spin.editable = true
		_light_direction_spins[0].get_parent().get_parent().modulate.a = 1.0 if spot else 0.45
		_light_angle_spin.get_parent().modulate.a = 1.0 if spot else 0.45
		_light_angle_attenuation_spin.get_parent().modulate.a = 1.0 if spot else 0.45
	_updating = false


func _default_light_profile() -> Dictionary:
	return {
		"type": "omni", "color": [1.0, 0.72, 0.35, 1.0], "energy": 1.6, "range": 9.0,
		"attenuation": 1.2, "offset": [0.5, 0.5, 0.5], "shadow": true, "priority": 0,
		"flicker": {"amplitude": 0.08, "speed": 6.0}, "direction": [0, -1, 0], "angle": 45.0, "angle_attenuation": 1.0,
	}


func _on_light_toggled(pressed: bool) -> void:
	if _updating or _selected_id == "":
		return
	var def: Dictionary = pack.voxel_defs[_selected_id]
	if pressed:
		def["light"] = _default_light_profile()
	else:
		def.erase("light")
	_commit()


func _on_light_field_changed() -> void:
	if _updating or _selected_id == "":
		return
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var data: Dictionary = def.get("light", {}) if def.get("light", {}) is Dictionary else _default_light_profile()
	data["type"] = Ui.option_value(_light_type_select)
	data["color"] = VoxelContentPack.acolor(_light_color_picker.color)
	data["energy"] = float(_light_energy_spin.value)
	data["range"] = float(_light_range_spin.value)
	data["attenuation"] = float(_light_attenuation_spin.value)
	data["offset"] = [float(_light_offset_spins[0].value), float(_light_offset_spins[1].value), float(_light_offset_spins[2].value)]
	data["shadow"] = _light_shadow_check.button_pressed
	data["priority"] = int(_light_priority_spin.value)
	data["flicker"] = {"amplitude": float(_light_flicker_amp_spin.value), "speed": float(_light_flicker_speed_spin.value)}
	data["direction"] = [float(_light_direction_spins[0].value), float(_light_direction_spins[1].value), float(_light_direction_spins[2].value)]
	data["angle"] = float(_light_angle_spin.value)
	data["angle_attenuation"] = float(_light_angle_attenuation_spin.value)
	def["light"] = data
	_commit()


func _on_name_changed(text: String) -> void:
	if _updating or _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	pack.voxel_defs[_selected_id]["name"] = text.strip_edges()
	if creator != null:
		creator.notify_changed("")


func _on_id_changed(value: float) -> void:
	if _updating or _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	pack.voxel_defs[_selected_id]["registry_id"] = int(value)
	_commit(false, true)
	_refresh_list()


func _on_shape_selected(index: int) -> void:
	if _updating or _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	var shape_id := str(_shape_select.get_item_metadata(index))
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var render_info: Dictionary = def.get("render", {}) if def.get("render", {}) is Dictionary else {}
	render_info["shape"] = shape_id
	def["render"] = render_info
	var shape: VoxelShape = pack.shape_resource(shape_id)
	var old_slots: Dictionary = def.get("slots", {}) if def.get("slots", {}) is Dictionary else {}
	var new_slots: Dictionary = {}
	if shape != null:
		for slot in shape.get_slots():
			var old = old_slots.get(str(slot), null)
			if old is Dictionary:
				new_slots[str(slot)] = (old as Dictionary).duplicate(true)
			else:
				new_slots[str(slot)] = {"tile": 0}
	def["slots"] = new_slots
	_selected_slot = ""
	_commit(true)


func _on_collision_selected(index: int) -> void:
	if _updating or _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	var collision_id := str(_collision_select.get_item_metadata(index))
	var def: Dictionary = pack.voxel_defs[_selected_id]
	if collision_id == "":
		def.erase("collision")
	else:
		def["collision"] = {"shape": collision_id}
	_commit(true)


func _on_material_selected(index: int) -> void:
	if _updating or _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	pack.voxel_defs[_selected_id]["material"] = str(_material_select.get_item_metadata(index))
	_commit(false)


func _commit(reset_slot: bool = false, refresh_list: bool = false) -> void:
	if _selected_id == "":
		return
	if reset_slot:
		_selected_slot = str(_selected_slot) if pack.voxel_defs.has(_selected_id) and _shape_slots().has(_selected_slot) else ""
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()
	if refresh_list:
		_refresh_list()


func _make_definition(def: Dictionary) -> VoxelDefinition:
	var definition := VoxelDefinition.new()
	definition.set_registry_id(maxi(1, int(def.get("registry_id", 1))))
	definition.set_display_name(str(def.get("name", "voxel")))
	var render_info: Dictionary = def.get("render", {}) if def.get("render", {}) is Dictionary else {}
	var shape: VoxelShape = pack.shape_resource(str(render_info.get("shape", "")))
	if shape == null:
		shape = VoxelShape.new()
		shape.make_box(1.0)
	definition.set_render_shape(shape)
	var collision_info = def.get("collision", null)
	if collision_info is Dictionary:
		var collision := pack.collision_shape_resource(str((collision_info as Dictionary).get("shape", "")))
		if collision != null:
			definition.set_collision_shape(collision)
	definition.set_material_id(str(def.get("material", "")))
	var slots: Dictionary = def.get("slots", {}) if def.get("slots", {}) is Dictionary else {}
	definition.set_slots(slots.duplicate(true))
	definition.set_tags(PackedStringArray(def.get("tags", [])))
	var light: Dictionary = def.get("light", {}) if def.get("light", {}) is Dictionary else {}
	definition.set_light(light.duplicate(true))
	return definition


func _refresh_preview() -> void:
	if _preview == null:
		return
	_preview.clear_content()
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	var definition := _make_definition(pack.voxel_defs[_selected_id])
	var registry := VoxelRegistry.new()
	var material_id := str(pack.voxel_defs[_selected_id].get("material", ""))
	if material_id != "":
		var material := pack.material_resource(material_id)
		if material != null:
			registry.set_materials([material])
	registry.set_definitions([definition])
	var orientation: int = (_preview_turns & 3) | (4 if _preview_flip else 0)
	var mesh: ArrayMesh = registry.build_definition_mesh(definition, orientation)
	if mesh != null and mesh.get_surface_count() > 0:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		_preview.get_content_root().add_child(instance)


func _update_info_and_validation() -> void:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		_info_label.text = "Aucun voxel."
		_validation_label.text = ""
		return
	var def: Dictionary = pack.voxel_defs[_selected_id]
	var errors: Array = []
	var render_info: Dictionary = def.get("render", {}) if def.get("render", {}) is Dictionary else {}
	var shape_id := str(render_info.get("shape", ""))
	if shape_id == "" or not pack.shape_defs.has(shape_id):
		errors.append("forme de rendu introuvable")
	var material_id := str(def.get("material", ""))
	if material_id == "" or not pack.material_defs.has(material_id):
		errors.append("matériau introuvable")
	if shape_id != "" and pack.shape_defs.has(shape_id) and material_id != "" and pack.material_defs.has(material_id):
		for err in pack._validate_voxel_slots(def):
			errors.append(str(err))
	for err in pack._validate_voxel_tags(def):
		errors.append(str(err))
	for err in pack._validate_voxel_light(def):
		errors.append(str(err))
	var rid := int(def.get("registry_id", 0))
	for other_id in pack.voxel_defs:
		if other_id != _selected_id and int(pack.voxel_defs[other_id].get("registry_id", 0)) == rid:
			errors.append("ID registre %d déjà utilisé par %s" % [rid, other_id])
	var shape: VoxelShape = pack.shape_resource(shape_id)
	if shape != null:
		_info_label.text = "Forme : %s · %d faces · matériau : %s · collision : %s" % [shape_id, shape.polygon_count(), material_id, "oui" if def.has("collision") else "non (traversable)"]
	if errors.is_empty():
		_validation_label.text = "Voxel valide. Utilisé par le monde avec l'ID %d." % rid
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_validation_label.text = "%d erreur(s) : %s" % [errors.size(), " · ".join(errors.slice(0, 2))]
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))


func _on_new() -> void:
	var shape_id := ""
	var shape_ids: Array = pack.shape_defs.keys()
	shape_ids.sort()
	if not shape_ids.is_empty():
		shape_id = str(shape_ids[0])
	var material_id := ""
	var material_ids: Array = pack.material_defs.keys()
	material_ids.sort()
	if not material_ids.is_empty():
		material_id = str(material_ids[0])
	var id := VoxelContentPack.next_id("voxel", pack.voxel_defs)
	var shape: VoxelShape = pack.shape_resource(shape_id)
	var slots: Dictionary = {}
	if shape != null:
		for slot in shape.get_slots():
			slots[str(slot)] = {"tile": 0}
	var def := {
		"id": id,
		"name": pack.make_content_display_name("voxel", id, "Voxel %d" % (pack.voxel_defs.size() + 1)),
		"registry_id": pack.next_voxel_registry_id(),
		"render": {"shape": shape_id},
		"material": material_id,
		"slots": slots,
		"tags": [],
	}
	if pack.collision_shape_defs.has(shape_id + "_collision"):
		def["collision"] = {"shape": shape_id + "_collision"}
	pack.voxel_defs[id] = def
	pack.invalidate()
	_selected_id = id
	_selected_slot = ""
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Nouveau voxel « %s » (ID %d)." % [def["name"], def["registry_id"]])


func _on_duplicate() -> void:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	var source: Dictionary = pack.voxel_defs[_selected_id]
	var id := VoxelContentPack.next_id(str(_selected_id), pack.voxel_defs)
	var copy: Dictionary = source.duplicate(true)
	copy["id"] = id
	var base_name := str(source.get("name", _selected_id))
	copy["name"] = pack.make_content_display_name("voxel", id, base_name + " copie", base_name)
	copy["registry_id"] = pack.next_voxel_registry_id()
	pack.voxel_defs[id] = copy
	pack.invalidate()
	_selected_slot = ""
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Voxel dupliqué.")


func _on_delete() -> void:
	if _selected_id == "" or not pack.voxel_defs.has(_selected_id):
		return
	pack.voxel_defs.erase(_selected_id)
	pack.invalidate()
	_selected_id = ""
	_selected_slot = ""
	_refresh_list()
	var ids := _sorted_ids()
	if not ids.is_empty():
		_select(str(ids[0]), true)
	else:
		_refresh_all()
	if creator != null:
		creator.notify_changed("Voxel supprimé.")
