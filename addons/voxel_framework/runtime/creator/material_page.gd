extends Control
## In-game Material editor: per-voxel atlas PNG + tile grid + render parameters + emission.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const DocumentBar = preload("res://addons/voxel_framework/runtime/creator/document_bar.gd")
const ALPHA_MODES := ["opaque", "alpha_scissor", "alpha_blend"]
const CULL_MODES := ["back", "disabled"]
const PREVIEW_ENVS := [{"id": "day", "label": "Jour"}, {"id": "neutral", "label": "Neutre"}, {"id": "dark", "label": "Sombre"}]


class MaterialAtlasPreview extends Control:
	var texture: Texture2D
	var columns := 4
	var rows := 4

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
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


var pack: VoxelContentPack
var creator = null

var _built := false
var _document_bar
var _preview: VoxelPreviewStage
var _name_edit: LineEdit
var _texture_path_label: Label
var _columns_spin: SpinBox
var _rows_spin: SpinBox
var _tint_picker: ColorPickerButton
var _roughness_spin: SpinBox
var _metallic_spin: SpinBox
var _alpha_select: OptionButton
var _cull_select: OptionButton
var _emission_picker: ColorPickerButton
var _emission_energy_spin: SpinBox
var _env_select: OptionButton
var _atlas_preview: MaterialAtlasPreview
var _validation_label: Label
var _message_label: Label
var _delete_button: Button
var _file_dialog: FileDialog

var _selected_id := ""
var _updating := false
var _preview_initialized := false


func setup(p_pack: VoxelContentPack, p_creator) -> void:
	pack = p_pack
	creator = p_creator
	if not _built:
		_build()
		_built = true
	_refresh_list()
	var ids := _sorted_ids()
	if _selected_id != "" and pack.material_defs.has(_selected_id):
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
	var ids: Array = pack.material_defs.keys()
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

	var center_panel := Ui.panel("InspectorPanel")
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center_panel)
	var center_box := Ui.vbox(0)
	center_panel.add_child(center_box)
	_document_bar = DocumentBar.new()
	center_box.add_child(_document_bar)
	_document_bar.setup(
		"Ouvrir un matériau",
		Callable(self, "_open_menu_items"),
		Callable(self, "_current_id"),
		[
			{"id": "new", "icon": "new", "tooltip": "Nouveau matériau", "callback": Callable(self, "_on_new")},
			{"id": "duplicate", "icon": "duplicate", "tooltip": "Dupliquer le matériau", "callback": Callable(self, "_on_duplicate")},
			{"id": "delete", "icon": "delete", "tooltip": "Supprimer le matériau", "danger": true, "callback": Callable(self, "_on_delete")},
			{"id": "import", "icon": "import", "tooltip": "Importer un atlas PNG", "callback": Callable(self, "_open_file_dialog")},
		],
		"Aucun matériau")
	_document_bar.open_requested.connect(func(material_id: String): _select(material_id, true))
	_delete_button = _document_bar.get_button("delete")
	var preview_wrap := Control.new()
	preview_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_wrap.clip_contents = true
	center_box.add_child(preview_wrap)
	_preview = VoxelPreviewStage.new()
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_wrap.add_child(_preview)
	var hint_top := Ui.label("APERÇU DU MATÉRIAU", "SectionLabel")
	hint_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_top.position = Vector2(14, 10)
	preview_wrap.add_child(hint_top)
	var hint := Ui.muted("Clic droit glisser : orbiter  ·  Molette : zoom")
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(14, 34)
	preview_wrap.add_child(hint)
	var env_row := Ui.hbox(6)
	env_row.position = Vector2(14, 60)
	var env_lbl := Ui.muted("Environnement")
	env_row.add_child(env_lbl)
	_env_select = Ui.option(PREVIEW_ENVS, "neutral")
	_env_select.item_selected.connect(func(_i): _apply_preview_env())
	env_row.add_child(_env_select)
	preview_wrap.add_child(env_row)

	var right := Ui.panel()
	right.custom_minimum_size.x = 340
	root.add_child(right)
	var right_scroll := Ui.scroll()
	right.add_child(right_scroll)
	var props := Ui.vbox(8)
	props.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(props)
	props.add_child(Ui.section("DÉFINITION"))
	props.add_child(Ui.muted("Clé du nom" if VoxelTranslations.key_mode else "Nom affiché"))
	_name_edit = Ui.line_edit("", "Nom du matériau")
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.focus_exited.connect(func() -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	props.add_child(_name_edit)
	_texture_path_label = Ui.muted("")
	_texture_path_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_texture_path_label)
	props.add_child(Ui.wrapped_muted("L'atlas est découpé en tuiles égales (colonnes × lignes). Les PNG peuvent être retravaillés à l'extérieur puis réimportés."))
	var grid_row := Ui.hbox(6)
	var col_lbl := Ui.muted("Colonnes")
	col_lbl.custom_minimum_size.x = 58
	grid_row.add_child(col_lbl)
	_columns_spin = Ui.spin(1, 64, 1, 4, 0)
	_columns_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns_spin.get_line_edit().custom_minimum_size.x = 28
	_columns_spin.value_changed.connect(func(v): _on_grid_changed(int(v), -1))
	grid_row.add_child(_columns_spin)
	var row_lbl := Ui.muted("Lignes")
	row_lbl.custom_minimum_size.x = 46
	grid_row.add_child(row_lbl)
	_rows_spin = Ui.spin(1, 64, 1, 4, 0)
	_rows_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_spin.get_line_edit().custom_minimum_size.x = 28
	_rows_spin.value_changed.connect(func(v): _on_grid_changed(-1, int(v)))
	grid_row.add_child(_rows_spin)
	props.add_child(grid_row)
	var atlas_holder := CenterContainer.new()
	props.add_child(atlas_holder)
	_atlas_preview = MaterialAtlasPreview.new()
	atlas_holder.add_child(_atlas_preview)
	props.add_child(Ui.divider())
	props.add_child(Ui.section("RENDU"))
	var tint_row := Ui.hbox(6)
	var tint_lbl := Ui.muted("Teinte")
	tint_lbl.custom_minimum_size.x = 68
	tint_row.add_child(tint_lbl)
	_tint_picker = Ui.color_editor(Color.WHITE, _on_tint_changed)
	tint_row.add_child(_tint_picker)
	props.add_child(tint_row)
	var pbr_row := Ui.hbox(6)
	var rough_lbl := Ui.muted("Rugosité")
	rough_lbl.custom_minimum_size.x = 56
	pbr_row.add_child(rough_lbl)
	_roughness_spin = Ui.spin(0.0, 1.0, 0.05, 0.85, 2)
	_roughness_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roughness_spin.get_line_edit().custom_minimum_size.x = 30
	_roughness_spin.value_changed.connect(func(v): _on_pbr_changed(float(v), -1.0))
	pbr_row.add_child(_roughness_spin)
	var metal_lbl := Ui.muted("Métal")
	metal_lbl.custom_minimum_size.x = 42
	pbr_row.add_child(metal_lbl)
	_metallic_spin = Ui.spin(0.0, 1.0, 0.05, 0.0, 2)
	_metallic_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_metallic_spin.get_line_edit().custom_minimum_size.x = 30
	_metallic_spin.value_changed.connect(func(v): _on_pbr_changed(-1.0, float(v)))
	pbr_row.add_child(_metallic_spin)
	props.add_child(pbr_row)
	for entry in [
		["Mode alpha", ALPHA_MODES, "_alpha_select", "_on_alpha_selected"],
		["Cull mode", CULL_MODES, "_cull_select", "_on_cull_selected"],
	]:
		var row := Ui.hbox(6)
		var lbl := Ui.muted(str(entry[0]))
		lbl.custom_minimum_size.x = 68
		row.add_child(lbl)
		var select := Ui.option([], "")
		select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for item in entry[1]:
			select.add_item(str(item), select.item_count)
			select.set_item_metadata(select.item_count - 1, str(item))
		if entry[2] == "_alpha_select":
			_alpha_select = select
			_alpha_select.item_selected.connect(_on_alpha_selected)
		else:
			_cull_select = select
			_cull_select.item_selected.connect(_on_cull_selected)
		row.add_child(select)
		props.add_child(row)
	props.add_child(Ui.divider())
	props.add_child(Ui.section("ÉMISSION"))
	var em_row := Ui.hbox(6)
	var em_lbl := Ui.muted("Couleur")
	em_lbl.custom_minimum_size.x = 68
	em_row.add_child(em_lbl)
	_emission_picker = Ui.color_editor(Color(0, 0, 0, 1), _on_emission_changed)
	em_row.add_child(_emission_picker)
	props.add_child(em_row)
	var energy_row := Ui.hbox(6)
	var energy_lbl := Ui.muted("Énergie")
	energy_lbl.custom_minimum_size.x = 68
	energy_row.add_child(energy_lbl)
	_emission_energy_spin = Ui.spin(0.0, 32.0, 0.1, 0.0, 2)
	_emission_energy_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_emission_energy_spin.get_line_edit().custom_minimum_size.x = 34
	_emission_energy_spin.value_changed.connect(func(v): _on_emission_energy_changed(float(v)))
	energy_row.add_child(_emission_energy_spin)
	props.add_child(energy_row)
	props.add_child(Ui.wrapped_muted("L'émission est une propriété du matériau (bloom) ; elle ne remplace pas le profil de lumière dynamique du voxel."))
	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_validation_label)
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)

	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.png ; Image PNG"])
	_file_dialog.file_selected.connect(_on_atlas_file_selected)
	add_child(_file_dialog)


func _open_file_dialog() -> void:
	if _selected_id != "":
		_file_dialog.popup_centered_ratio(0.7)


func _on_atlas_file_selected(path: String) -> void:
	if _selected_id == "":
		return
	if pack.import_material_atlas(_selected_id, path):
		_message_label.text = "Atlas importé : %s" % path.get_file()
		_message_label.add_theme_color_override("font_color", Color("#34D399"))
		_preview_initialized = false
		_commit()
	else:
		_message_label.text = "Impossible de lire l'image."
		_message_label.add_theme_color_override("font_color", Color("#F87171"))


func _open_menu_items() -> Array:
	var items: Array = []
	for id_variant in _sorted_ids():
		var id := str(id_variant)
		var def: Dictionary = pack.material_defs[id]
		var atlas: Dictionary = def.get("atlas", {})
		items.append({"id": id, "label": "%s · %d×%d" % [pack.content_display_name(def, id), int(atlas.get("columns", 1)), int(atlas.get("rows", 1))]})
	return items


func _current_id() -> String:
	return _selected_id


func _refresh_list() -> void:
	var has_material := _selected_id != "" and pack.material_defs.has(_selected_id)
	if _document_bar != null:
		_document_bar.set_open_disabled(pack.material_defs.is_empty())
		_document_bar.set_button_disabled("duplicate", not has_material)
		_document_bar.set_button_disabled("delete", not has_material)
		_document_bar.set_button_disabled("import", not has_material)


func _select(id: String, reset_camera: bool) -> void:
	if not pack.material_defs.has(id):
		return
	_selected_id = id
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


func open_entry_or_new(entry_id: String = "") -> void:
	if entry_id != "" and pack != null and pack.material_defs.has(entry_id):
		_select(entry_id, true)
	else:
		_on_new()


func _refresh_all() -> void:
	_updating = true
	var has_material := _selected_id != "" and pack.material_defs.has(_selected_id)
	var def: Dictionary = pack.material_defs.get(_selected_id, {}) if has_material else {}
	var atlas: Dictionary = def.get("atlas", {})
	var emission: Dictionary = def.get("emission", {})
	_name_edit.editable = has_material
	_columns_spin.editable = has_material
	_rows_spin.editable = has_material
	_tint_picker.disabled = not has_material
	_roughness_spin.editable = has_material
	_metallic_spin.editable = has_material
	_alpha_select.disabled = not has_material
	_cull_select.disabled = not has_material
	_emission_picker.disabled = not has_material
	_emission_energy_spin.editable = has_material
	_delete_button.disabled = not has_material
	if has_material:
		_name_edit.text = str(def.get("name", _selected_id))
		_texture_path_label.text = "Atlas : %s" % pack.material_atlas_relative_path(_selected_id)
		_columns_spin.set_value_no_signal(float(int(atlas.get("columns", 1))))
		_rows_spin.set_value_no_signal(float(int(atlas.get("rows", 1))))
		_tint_picker.color = VoxelContentPack.color_of(def.get("tint", [1, 1, 1, 1]), Color.WHITE)
		_roughness_spin.set_value_no_signal(float(def.get("roughness", 0.85)))
		_metallic_spin.set_value_no_signal(float(def.get("metallic", 0.0)))
		Ui.option_select(_alpha_select, str(def.get("alpha_mode", "opaque")))
		Ui.option_select(_cull_select, str(def.get("cull_mode", "back")))
		_emission_picker.color = VoxelContentPack.color_of(emission.get("color", [0, 0, 0, 1]), Color(0, 0, 0, 1))
		_emission_energy_spin.set_value_no_signal(float(emission.get("energy", 0.0)))
		_atlas_preview.texture = pack.material_texture(_selected_id, true)
		_atlas_preview.columns = maxi(1, int(atlas.get("columns", 1)))
		_atlas_preview.rows = maxi(1, int(atlas.get("rows", 1)))
	else:
		_name_edit.text = ""
		_texture_path_label.text = ""
		_atlas_preview.texture = null
	_atlas_preview.queue_redraw()
	_updating = false
	_update_validation()
	_apply_preview_env()
	_refresh_preview()


func _apply_preview_env() -> void:
	if _preview == null:
		return
	var mode := Ui.option_value(_env_select) if _env_select != null else "neutral"
	if _preview.has_method("set_preview_environment"):
		_preview.set_preview_environment(mode)


func _sample_material_definition() -> VoxelDefinition:
	var shape := VoxelShape.new()
	shape.make_box(1.0)
	var definition := VoxelDefinition.new()
	definition.set_registry_id(1)
	definition.set_display_name("preview")
	definition.set_render_shape(shape)
	definition.set_material_id(_selected_id)
	definition.set_slots({"bottom": {"tile": 0}, "side": {"tile": 0}, "top": {"tile": 0}})
	return definition


func _find_voxel_using_material(material_id: String) -> Dictionary:
	var ids: Array = pack.voxel_defs.keys()
	ids.sort_custom(func(a, b): return int(pack.voxel_defs[a].get("registry_id", 0)) < int(pack.voxel_defs[b].get("registry_id", 0)))
	for id in ids:
		var def: Dictionary = pack.voxel_defs[id]
		if str(def.get("material", "")) == material_id:
			return def
	return {}


func _preview_definition_from_voxel(voxel_def: Dictionary) -> VoxelDefinition:
	var render_info: Dictionary = voxel_def.get("render", {}) if voxel_def.get("render", null) is Dictionary else {}
	var shape: VoxelShape = pack.shape_resource(str(render_info.get("shape", "")))
	if shape == null:
		shape = VoxelShape.new()
		shape.make_box(1.0)
	var definition := VoxelDefinition.new()
	definition.set_registry_id(maxi(1, int(voxel_def.get("registry_id", 1))))
	definition.set_display_name(str(voxel_def.get("name", "preview")))
	definition.set_render_shape(shape)
	definition.set_material_id(_selected_id)
	var slots: Dictionary = voxel_def.get("slots", {}) if voxel_def.get("slots", null) is Dictionary else {}
	definition.set_slots(slots.duplicate(true))
	definition.set_tags(PackedStringArray(voxel_def.get("tags", [])))
	return definition


func set_preview_environment(mode: String) -> void:
	if _env_select == null:
		return
	if Ui.option_value(_env_select) != mode:
		Ui.option_select(_env_select, mode)
	_apply_preview_env()


func _refresh_preview() -> void:
	if _preview == null:
		return
	_preview.clear_content()
	if _selected_id == "" or not pack.material_defs.has(_selected_id):
		return
	var material := pack.material_resource(_selected_id)
	if material == null:
		return
	var voxel_def := _find_voxel_using_material(_selected_id)
	var preview_definition := _preview_definition_from_voxel(voxel_def) if not voxel_def.is_empty() else _sample_material_definition()
	var registry := VoxelRegistry.new()
	registry.set_materials([material])
	registry.set_definitions([preview_definition])
	var mesh: ArrayMesh = registry.build_definition_mesh(preview_definition, 0)
	if mesh != null and mesh.get_surface_count() > 0:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		_preview.get_content_root().add_child(instance)


func _update_validation() -> void:
	if _selected_id == "" or not pack.material_defs.has(_selected_id):
		_validation_label.text = "Aucun matériau."
		return
	var errors: Array = []
	for err in pack._validate_material_def(_selected_id):
		errors.append(str(err))
	if errors.is_empty():
		_validation_label.text = "Matériau valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_validation_label.text = "%d erreur(s) : %s" % [errors.size(), " · ".join(errors.slice(0, 2))]
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))


func _commit(refresh_list: bool = false) -> void:
	if _selected_id == "":
		return
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()
	if refresh_list:
		_refresh_list()


func _on_name_changed(text: String) -> void:
	if _updating or _selected_id == "" or not pack.material_defs.has(_selected_id):
		return
	pack.material_defs[_selected_id]["name"] = text.strip_edges()
	if creator != null:
		creator.notify_changed("")


func _on_grid_changed(columns: int, rows: int) -> void:
	if _updating or _selected_id == "" or not pack.material_defs.has(_selected_id):
		return
	var def: Dictionary = pack.material_defs[_selected_id]
	var atlas: Dictionary = def.get("atlas", {})
	if columns > 0:
		atlas["columns"] = columns
	if rows > 0:
		atlas["rows"] = rows
	def["atlas"] = atlas
	_commit()


func _on_tint_changed(color: Color) -> void:
	if _updating or _selected_id == "":
		return
	pack.material_defs[_selected_id]["tint"] = VoxelContentPack.acolor(color)
	_commit()


func _on_pbr_changed(roughness: float, metallic: float) -> void:
	if _updating or _selected_id == "":
		return
	if roughness >= 0.0:
		pack.material_defs[_selected_id]["roughness"] = clampf(roughness, 0.0, 1.0)
	if metallic >= 0.0:
		pack.material_defs[_selected_id]["metallic"] = clampf(metallic, 0.0, 1.0)
	_commit()


func _on_alpha_selected(_index: int) -> void:
	if _updating or _selected_id == "":
		return
	pack.material_defs[_selected_id]["alpha_mode"] = Ui.option_value(_alpha_select)
	_commit()


func _on_cull_selected(_index: int) -> void:
	if _updating or _selected_id == "":
		return
	pack.material_defs[_selected_id]["cull_mode"] = Ui.option_value(_cull_select)
	_commit()


func _on_emission_changed(color: Color) -> void:
	if _updating or _selected_id == "":
		return
	var def: Dictionary = pack.material_defs[_selected_id]
	var emission: Dictionary = def.get("emission", {})
	emission["color"] = VoxelContentPack.acolor(color)
	def["emission"] = emission
	_commit()


func _on_emission_energy_changed(energy: float) -> void:
	if _updating or _selected_id == "":
		return
	var def: Dictionary = pack.material_defs[_selected_id]
	var emission: Dictionary = def.get("emission", {})
	emission["energy"] = maxf(0.0, energy)
	def["emission"] = emission
	_commit()


func _default_placeholder_image() -> Image:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var cell := ((x / 16) + (y / 16)) % 2
			image.set_pixel(x, y, Color(0.72, 0.76, 0.84) if cell == 0 else Color(0.58, 0.63, 0.72))
	return image


func _on_new() -> void:
	var id := VoxelContentPack.next_id("material", pack.material_defs)
	var atlas_rel := "textures/materials/%s.png" % id
	pack.write_png_file(atlas_rel, _default_placeholder_image())
	var def := {
		"id": id,
		"name": pack.make_content_display_name("material", id, "Matériau %d" % (pack.material_defs.size() + 1)),
		"atlas": {"texture": atlas_rel, "columns": 4, "rows": 4},
		"tint": [1.0, 1.0, 1.0, 1.0],
		"roughness": 0.85,
		"metallic": 0.0,
		"alpha_mode": "opaque",
		"cull_mode": "back",
		"emission": {"color": [0.0, 0.0, 0.0, 1.0], "energy": 0.0},
	}
	pack.material_defs[id] = def
	pack.clear_material_texture_cache()
	_selected_id = id
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Nouveau matériau « %s »." % def["name"])


func _on_duplicate() -> void:
	if _selected_id == "" or not pack.material_defs.has(_selected_id):
		return
	var source: Dictionary = pack.material_defs[_selected_id]
	var id := VoxelContentPack.next_id(str(_selected_id), pack.material_defs)
	var copy: Dictionary = source.duplicate(true)
	copy["id"] = id
	var base_name := str(source.get("name", _selected_id))
	copy["name"] = pack.make_content_display_name("material", id, base_name + " copie", base_name)
	var atlas: Dictionary = copy.get("atlas", {})
	atlas["texture"] = "textures/materials/%s.png" % id
	copy["atlas"] = atlas
	var source_path := pack.material_texture_path(_selected_id)
	if FileAccess.file_exists(source_path):
		DirAccess.make_dir_recursive_absolute(pack.pack_dir.path_join("textures/materials"))
		DirAccess.copy_absolute(source_path, pack.material_texture_path(id))
	pack.material_defs[id] = copy
	pack.clear_material_texture_cache()
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Matériau dupliqué.")


func _on_delete() -> void:
	if _selected_id == "" or not pack.material_defs.has(_selected_id):
		return
	pack.material_defs.erase(_selected_id)
	pack.clear_material_texture_cache()
	_selected_id = ""
	_refresh_list()
	var ids := _sorted_ids()
	if not ids.is_empty():
		_select(str(ids[0]), true)
	else:
		_refresh_all()
	if creator != null:
		creator.notify_changed("Matériau supprimé.")
