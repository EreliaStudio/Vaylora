class_name VoxelSketchWorkspace
extends Control
## Reusable SketchUp-style modeling workspace: 3D preview + floating tool palette
## (Sélection / Crayon / Rectangle / Cercle / Pousser/Tirer) + bottom status/measurement
## bar + overlays + page settings (circle point count, ground grid).
## Used by the Forme, Collision, Partie (render & collision) editors with the same UX.
##
## The host page owns the geometry kernel and provides callbacks:
##   get_faces() -> Array[{positions, normal, centroid, slot?}]
##   build_candidate(profile: Array[Vector3], normal: Vector3, signed_depth: float, slot: String)
##       -> {ok: bool, mesh: Mesh, material: Material, extra_nodes: Array?, error: String}
##   commit_profile(profile: Array[Vector3], normal: Vector3, signed_depth: float, slot: String)
##       -> String (empty = success)
##   refresh() -> void (rebuild the host's normal preview/UI after a commit or cancel)
## Optional:
##   get_ground_slot() -> String
##   bounds_min / bounds_max / use_bounds / max_depth / face_draw_radius
##   ground_grid_center / ground_grid_extent / ground_grid_step / ground_grid_overflow
##   ground_grid_visible / ground_camera_distance / circle_sides
##   get_strokes / get_sketch_faces / add_stroke / select_stroke / selected_stroke_provider / delete_stroke

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")
const GridOverlayShader = preload("res://addons/voxel_framework/shaders/grid_overlay.gdshader")
const CIRCLE_SIDES_MIN := 3
const CIRCLE_SIDES_MAX := 64
const GRID_STEP_MIN := 0.01
const GRID_STEP_MAX := 0.5
const GRID_OVERFLOW_MAX := 1.0
const GRID_MEDIUM_STEP := 0.1
const GRID_BOLD_STEP := 0.5


class GridPreview extends Control:
	var step := 0.05
	var overflow := 0.2
	var half_size := 0.5
	var center := Vector3(0.5, 0.0, 0.5)
	var medium_step := 0.1
	var bold_step := 0.5

	func _ready() -> void:
		custom_minimum_size = Vector2(252, 112)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func configure_values(p_step: float, p_overflow: float, p_half_size: float, p_center: Vector3, p_medium_step: float = 0.1, p_bold_step: float = 0.5) -> void:
		step = maxf(0.001, p_step)
		overflow = maxf(0.0, p_overflow)
		half_size = maxf(0.01, p_half_size)
		center = p_center
		medium_step = maxf(0.001, p_medium_step)
		bold_step = maxf(0.001, p_bold_step)
		queue_redraw()

	func _level(value: float) -> int:
		if absf(value / bold_step - roundf(value / bold_step)) < 1.0e-4:
			return 2
		if absf(value / medium_step - roundf(value / medium_step)) < 1.0e-4:
			return 1
		return 0

	func _fmt_number(value: float) -> String:
		var txt := "%.2f" % value
		txt = txt.rstrip("0").rstrip(".")
		return txt if txt != "" else "0"

	func _draw() -> void:
		if size.x <= 1.0 or size.y <= 1.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.08, 0.92), true)
		var pad_l := 22.0
		var pad_r := 10.0
		var pad_t := 10.0
		var pad_b := 34.0
		var area := Rect2(pad_l, pad_t, maxf(1.0, size.x - pad_l - pad_r), maxf(1.0, size.y - pad_t - pad_b))
		var total_half := half_size + overflow
		var min_x := center.x - total_half
		var max_x := center.x + total_half
		var min_z := center.z - total_half
		var max_z := center.z + total_half
		var span := maxf(0.0001, max_x - min_x)
		var model_left := area.position.x + (center.x - half_size - min_x) / span * area.size.x
		var model_right := area.position.x + (center.x + half_size - min_x) / span * area.size.x
		var model_top := area.position.y + (max_z - (center.z + half_size)) / span * area.size.y
		var model_bottom := area.position.y + (max_z - (center.z - half_size)) / span * area.size.y
		var model_rect := Rect2(Vector2(model_left, model_top), Vector2(model_right - model_left, model_bottom - model_top))
		draw_rect(model_rect, Color(0.16, 0.5, 0.9, 0.08), true)
		var start_i := int(ceil((min_x - 1.0e-4) / step))
		var end_i := int(floor((max_x + 1.0e-4) / step))
		for i in range(start_i, end_i + 1):
			var coord := float(i) * step
			if coord <= min_x + 1.0e-4 or coord >= max_x - 1.0e-4:
				continue
			var level := _level(coord)
			var color := Color(0.35, 0.62, 0.92, 0.28)
			var width := 1.0
			if level == 1:
				color = Color(0.45, 0.76, 1.0, 0.58)
				width = 2.0
			elif level == 2:
				color = Color(0.68, 0.9, 1.0, 0.92)
				width = 3.0
			var px := area.position.x + (coord - min_x) / span * area.size.x
			var pz := area.end.y - (coord - min_z) / span * area.size.y
			draw_line(Vector2(px, area.position.y), Vector2(px, area.end.y), color, width)
			draw_line(Vector2(area.position.x, pz), Vector2(area.end.x, pz), color, width)
		var font := get_theme_default_font()
		if font != null:
			if span <= 2.5:
				for raw_value in [0.0, 0.5, 1.0]:
					var value := float(raw_value)
					if value < min_x - 1.0e-4 or value > max_x + 1.0e-4 or value < min_z - 1.0e-4 or value > max_z + 1.0e-4:
						continue
					var lx := area.position.x + (value - min_x) / span * area.size.x
					var ly := area.end.y - (value - min_z) / span * area.size.y
					draw_string(font, Vector2(lx - 8.0, area.end.y + 13.0), _fmt_number(value), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.75, 0.86, 1.0, 0.9))
					draw_string(font, Vector2(2.0, ly + 3.0), _fmt_number(value), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color(0.62, 0.78, 0.98, 0.85))
			var legend := "fin: %s  ·  moyen: %s  ·  fort: %s" % [_fmt_number(step), _fmt_number(medium_step), _fmt_number(bold_step)]
			draw_string(font, Vector2(8.0, size.y - 8.0), legend, HORIZONTAL_ALIGNMENT_LEFT, size.x - 16.0, 10, Color(0.68, 0.8, 0.96, 0.95))

var preview: VoxelPreviewStage
var _stage: Control
var _header_bar: PanelContainer
var _header_row: HBoxContainer
var _open_label := "Ouvrir"
var _items_provider: Callable
var _current_provider: Callable
var _open_callback: Callable
var _header_actions: Array = []
var _header_menus: Array = []
var _toolbar_panel: PanelContainer
var _status_panel: PanelContainer
var _hint_top_label: Label
var _tool_buttons: Dictionary = {}
var _snap_toggle: Button
var _circle_tool_button: Button
var _rectangle_tool_button: Button
var _settings_button: Button
var _settings_panel: PanelContainer
var _circle_sides_spin: SpinBox
var _grid_step_spin: SpinBox
var _grid_overflow_spin: SpinBox
var _grid_visible_check: CheckBox
var _grid_preview: GridPreview
var _grid_hint_label: Label
var _status_label: Label
var _push_depth_label: Label
var _push_depth_spin: SpinBox
var _push_commit_button: Button
var _push_cancel_button: Button
var _undo_button: Button
var _redo_button: Button
var _overlay_node: Node3D

var _get_faces: Callable
var _get_ground_slot: Callable
var _build_candidate: Callable
var _commit_profile: Callable
var _refresh_callback: Callable
var _undo_callback: Callable
var _redo_callback: Callable
var _can_undo_callback: Callable
var _can_redo_callback: Callable
var _selected_face_provider: Callable
var _selected_vertex_provider: Callable
var _select_face_callback: Callable
var _tool_changed_callback: Callable
var _get_strokes_callback: Callable
var _get_sketch_faces_callback: Callable
var _add_stroke_callback: Callable
var _select_stroke_callback: Callable
var _selected_stroke_provider: Callable
var _delete_stroke_callback: Callable

var _use_bounds := true
var _bounds_min := Vector3.ZERO
var _bounds_max := Vector3.ONE
var _max_depth := 1.0
var _face_draw_radius := 0.0
var _ground_grid_center := Vector3.ZERO
var _ground_grid_extent := 3.0
var _ground_grid_step := 0.05
var _ground_grid_medium_step := GRID_MEDIUM_STEP
var _ground_grid_bold_step := GRID_BOLD_STEP
var _ground_grid_overflow := 0.2
var _ground_grid_visible := true
var _ground_camera_distance := 4.6
var _circle_sides := 32
var _updating_settings := false
var _grid_mesh: ArrayMesh
var _grid_mesh_dirty := true

var _built := false
var _tool := "select"
var _pencil_drawing := false
var _pencil_locked := false
var _pencil_face := -1
var _pencil_slot := ""
var _pencil_plane_origin := Vector3.ZERO
var _pencil_plane_normal := Vector3.UP
var _pencil_points: Array[Vector3] = []
var _rectangle_drawing := false
var _rectangle_first := Vector3.ZERO
var _rectangle_face := -1
var _rectangle_plane_origin := Vector3.ZERO
var _rectangle_plane_normal := Vector3.UP
var _rectangle_slot := ""
var _circle_drawing := false
var _circle_center := Vector3.ZERO
var _circle_face := -1
var _circle_plane_origin := Vector3.ZERO
var _circle_plane_normal := Vector3.UP
var _circle_slot := ""
var _circle_sides_active := 32
var _circle_press_screen := Vector2.ZERO
var _circle_dragging := false
var _circle_radius_preview := 0.0
var _circle_preview_valid := false
var _hover_valid := false
var _hover_point := Vector3.ZERO
var _hover_face := -1
var _hover_plane_origin := Vector3.ZERO
var _hover_plane_normal := Vector3.UP
var _last_click_msec := 0
var _last_click_screen := Vector2.ZERO
var _push_active := false
var _push_profile: Array[Vector3] = []
var _push_holes: Array = []
var _push_normal := Vector3.UP
var _push_origin := Vector3.ZERO
var _push_face := -1
var _push_slot := ""
var _push_is_pending := false
var _push_anchor_screen := Vector2.ZERO
var _push_depth := 0.0
var _push_valid := true
var _push_preview_shown := false
var _updating_push_spin := false


func _ready() -> void:
	_ensure_built()


func configure(params: Dictionary) -> void:
	_ensure_built()
	_get_faces = params.get("get_faces", Callable())
	_get_ground_slot = params.get("get_ground_slot", Callable())
	_build_candidate = params.get("build_candidate", Callable())
	_commit_profile = params.get("commit_profile", Callable())
	_refresh_callback = params.get("refresh", Callable())
	_undo_callback = params.get("undo", Callable())
	_redo_callback = params.get("redo", Callable())
	_can_undo_callback = params.get("can_undo", Callable())
	_can_redo_callback = params.get("can_redo", Callable())
	_selected_face_provider = params.get("selected_face_provider", Callable())
	_selected_vertex_provider = params.get("selected_vertex_provider", Callable())
	_select_face_callback = params.get("select_face_callback", Callable())
	_tool_changed_callback = params.get("tool_changed", Callable())
	_get_strokes_callback = params.get("get_strokes", Callable())
	_get_sketch_faces_callback = params.get("get_sketch_faces", Callable())
	_add_stroke_callback = params.get("add_stroke", Callable())
	_select_stroke_callback = params.get("select_stroke", Callable())
	_selected_stroke_provider = params.get("selected_stroke_provider", Callable())
	_delete_stroke_callback = params.get("delete_stroke", Callable())
	_open_label = str(params.get("open_label", "Ouvrir"))
	_items_provider = params.get("items_provider", Callable())
	_current_provider = params.get("current_provider", Callable())
	_open_callback = params.get("open_callback", Callable())
	_header_actions = params.get("actions", [])
	_header_menus = params.get("menus", [])
	_use_bounds = bool(params.get("use_bounds", true))
	_bounds_min = params.get("bounds_min", Vector3.ZERO)
	_bounds_max = params.get("bounds_max", Vector3.ONE)
	_max_depth = float(params.get("max_depth", 1.0))
	_face_draw_radius = float(params.get("face_draw_radius", 0.0))
	_ground_grid_center = params.get("ground_grid_center", Vector3.ZERO)
	_ground_grid_extent = float(params.get("ground_grid_extent", 3.0))
	_ground_grid_step = clampf(float(params.get("ground_grid_step", 0.05)), GRID_STEP_MIN, GRID_STEP_MAX)
	_ground_grid_medium_step = maxf(0.001, float(params.get("ground_grid_medium_step", GRID_MEDIUM_STEP)))
	_ground_grid_bold_step = maxf(0.001, float(params.get("ground_grid_bold_step", GRID_BOLD_STEP)))
	_ground_grid_overflow = clampf(float(params.get("ground_grid_overflow", 0.2)), 0.0, GRID_OVERFLOW_MAX)
	_ground_grid_visible = bool(params.get("ground_grid_visible", true))
	_ground_camera_distance = float(params.get("ground_camera_distance", 4.6))
	_circle_sides = clampi(int(params.get("circle_sides", 32)), CIRCLE_SIDES_MIN, CIRCLE_SIDES_MAX)
	_grid_mesh_dirty = true
	_grid_mesh = null
	if _hint_top_label != null:
		_hint_top_label.text = str(params.get("hint_title", "APERÇU 3D"))
	if _push_depth_spin != null:
		_push_depth_spin.min_value = -_max_depth
		_push_depth_spin.max_value = _max_depth
	_sync_settings_controls()
	_update_tool_tooltips()
	_rebuild_header()
	refresh_ui()
	rebuild_overlay()
	_layout_settings_panel.call_deferred()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 0)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_vbox)
	_header_bar = PanelContainer.new()
	var header_style := StyleBoxFlat.new()
	header_style.bg_color = Color("#0A1424")
	header_style.border_color = Color("#223652")
	header_style.border_width_bottom = 1
	header_style.content_margin_left = 10.0
	header_style.content_margin_right = 10.0
	header_style.content_margin_top = 5.0
	header_style.content_margin_bottom = 5.0
	_header_bar.add_theme_stylebox_override("panel", header_style)
	root_vbox.add_child(_header_bar)
	_header_row = Ui.hbox(6)
	_header_bar.add_child(_header_row)
	_stage = Control.new()
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(_stage)
	preview = VoxelPreviewStage.new()
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(preview)
	preview.clicked.connect(_on_preview_clicked)
	preview.pointer_released.connect(_on_preview_pointer_released)
	preview.pointer_moved.connect(_on_preview_pointer_moved)
	preview.camera_changed.connect(func(): pass)

	_hint_top_label = Ui.label("APERÇU 3D", "SectionLabel")
	_hint_top_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_top_label.position = Vector2(14, 10)
	_stage.add_child(_hint_top_label)
	var hint := Ui.muted("Clic droit glisser : orbiter  ·  Molette : zoom")
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(14, 34)
	_stage.add_child(hint)

	var tool_holder := CenterContainer.new()
	tool_holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tool_holder.offset_top = 54
	tool_holder.offset_bottom = 112
	tool_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(tool_holder)
	_toolbar_panel = PanelContainer.new()
	_toolbar_panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	tool_holder.add_child(_toolbar_panel)
	var tool_row := Ui.hbox(6)
	_toolbar_panel.add_child(tool_row)
	for entry in [
		["select", "Sélection", "Sélection (Espace)", "select"],
		["pencil", "Crayon", "Crayon (L) : dessiner un profil sur une face ou au sol y=0", "pencil"],
		["rectangle", "Rectangle", "Rectangle (R) : tracer un rectangle par deux coins opposés sur une face ou au sol y=0", "rectangle"],
		["circle", "Cercle", "Cercle (C) : placer le centre puis tirer le diamètre (32 points)", "circle"],
		["pushpull", "Pousser/Tirer", "Pousser/Tirer (P) : extruder ou creuser une face ou un profil", "pushpull"],
	]:
		var tool_btn := Button.new()
		tool_btn.custom_minimum_size = Vector2(38, 34)
		Icons.apply_icon(tool_btn, str(entry[3]), str(entry[2]), 21)
		var tool_id := str(entry[0])
		tool_btn.pressed.connect(func(): set_tool(tool_id))
		tool_row.add_child(tool_btn)
		_tool_buttons[tool_id] = tool_btn
		if tool_id == "rectangle":
			_rectangle_tool_button = tool_btn
		elif tool_id == "circle":
			_circle_tool_button = tool_btn
	_undo_button = Button.new()
	_undo_button.custom_minimum_size = Vector2(34, 34)
	Icons.apply_icon(_undo_button, "undo", "Annuler (Ctrl+Z)", 20)
	_undo_button.pressed.connect(_do_undo)
	tool_row.add_child(_undo_button)
	_redo_button = Button.new()
	_redo_button.custom_minimum_size = Vector2(34, 34)
	Icons.apply_icon(_redo_button, "redo", "Rétablir (Ctrl+Shift+Z)", 20)
	_redo_button.pressed.connect(_do_redo)
	tool_row.add_child(_redo_button)
	_snap_toggle = Button.new()
	_snap_toggle.toggle_mode = true
	_snap_toggle.button_pressed = true
	_snap_toggle.custom_minimum_size = Vector2(34, 34)
	_snap_toggle.theme_type_variation = "PrimaryButton"
	Icons.apply_icon(_snap_toggle, "snap", "Aimant grille 0.05 (actif)", 20)
	_snap_toggle.toggled.connect(func(enabled):
		_snap_toggle.theme_type_variation = "PrimaryButton" if enabled else "Button"
		_update_snap_tooltip()
	)
	tool_row.add_child(_snap_toggle)
	_settings_button = Button.new()
	_settings_button.custom_minimum_size = Vector2(34, 34)
	Icons.apply_icon(_settings_button, "settings", "Réglages de la page (cercle, grille)", 20)
	_settings_button.pressed.connect(toggle_settings_panel)
	tool_row.add_child(_settings_button)

	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	_status_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_status_panel.offset_left = 8
	_status_panel.offset_right = -8
	_status_panel.offset_top = -66
	_status_panel.offset_bottom = -8
	_stage.add_child(_status_panel)
	var status_row := Ui.hbox(8)
	_status_panel.add_child(status_row)
	_status_label = Ui.muted("")
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color("#DCE8F8"))
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(_status_label)
	_push_depth_label = Ui.muted("Prof.")
	_push_depth_label.visible = false
	status_row.add_child(_push_depth_label)
	_push_depth_spin = Ui.spin(-1.0, 1.0, 0.05, 0.0, 2)
	_push_depth_spin.custom_minimum_size.x = 86
	_push_depth_spin.visible = false
	_push_depth_spin.value_changed.connect(func(v):
		if _updating_push_spin or not _push_active:
			return
		_set_push_depth(float(v), false)
	)
	status_row.add_child(_push_depth_spin)
	_push_commit_button = Ui.button("", true)
	_push_commit_button.visible = false
	_push_commit_button.custom_minimum_size = Vector2(34, 30)
	Icons.apply_icon(_push_commit_button, "validate", "Valider (Entrée)", 18)
	_push_commit_button.pressed.connect(_commit_push)
	status_row.add_child(_push_commit_button)
	_push_cancel_button = Ui.button("")
	_push_cancel_button.visible = false
	_push_cancel_button.custom_minimum_size = Vector2(34, 30)
	Icons.apply_icon(_push_cancel_button, "deselect", "Annuler (Échap)", 18)
	_push_cancel_button.pressed.connect(cancel_active_operation)
	status_row.add_child(_push_cancel_button)
	_build_settings_panel()
	_stage.resized.connect(_layout_settings_panel)


func _rebuild_header() -> void:
	if _header_bar == null or _header_row == null:
		return
	for child in _header_row.get_children():
		_header_row.remove_child(child)
		child.queue_free()
	var has_header := not _items_provider.is_null() or not _header_actions.is_empty() or not _header_menus.is_empty()
	_header_bar.visible = has_header
	if not has_header:
		return
	if not _items_provider.is_null():
		var open_btn := MenuButton.new()
		open_btn.custom_minimum_size = Vector2(36, 30)
		Icons.apply_menu_icon(open_btn, "open", _open_label, 20)
		var popup := open_btn.get_popup()
		popup.about_to_popup.connect(func(): _populate_header_menu(popup, _items_provider, _current_provider))
		popup.index_pressed.connect(func(index):
			var item_id := str(popup.get_item_metadata(index))
			if not _open_callback.is_null():
				_open_callback.call(item_id)
		)
		_header_row.add_child(open_btn)
	for entry_variant in _header_actions:
		if not (entry_variant is Dictionary):
			continue
		var entry: Dictionary = entry_variant
		var icon_name := str(entry.get("icon", ""))
		var btn := Ui.button("" if icon_name != "" else str(entry.get("label", "")), bool(entry.get("primary", false)), bool(entry.get("danger", false)), bool(entry.get("ghost", false)))
		var tooltip_text := str(entry.get("tooltip", entry.get("label", "")))
		if icon_name != "":
			Icons.apply_icon(btn, icon_name, tooltip_text, 20)
			btn.custom_minimum_size = Vector2(36, 30)
		else:
			btn.tooltip_text = tooltip_text
			btn.focus_mode = Control.FOCUS_NONE
			btn.custom_minimum_size.y = 30
			btn.add_theme_font_size_override("font_size", 13)
		var callback: Callable = entry.get("callback", Callable())
		if callback.is_valid():
			btn.pressed.connect(func(): callback.call())
		_header_row.add_child(btn)
	for menu_variant in _header_menus:
		if not (menu_variant is Dictionary):
			continue
		var menu_entry: Dictionary = menu_variant
		var menu_btn := MenuButton.new()
		var menu_icon := str(menu_entry.get("icon", ""))
		if menu_icon != "":
			menu_btn.custom_minimum_size = Vector2(36, 30)
			Icons.apply_menu_icon(menu_btn, menu_icon, str(menu_entry.get("tooltip", menu_entry.get("label", "Menu"))), 20)
		else:
			menu_btn.text = str(menu_entry.get("label", "Menu"))
			menu_btn.tooltip_text = str(menu_entry.get("tooltip", ""))
			menu_btn.focus_mode = Control.FOCUS_NONE
			menu_btn.custom_minimum_size.y = 30
			menu_btn.add_theme_font_size_override("font_size", 13)
		var menu_popup := menu_btn.get_popup()
		var items_cb: Callable = menu_entry.get("items_provider", Callable())
		var current_cb: Callable = menu_entry.get("current_provider", Callable())
		var menu_callback: Callable = menu_entry.get("callback", Callable())
		menu_popup.about_to_popup.connect(func(): _populate_header_menu(menu_popup, items_cb, current_cb))
		menu_popup.index_pressed.connect(func(index):
			var item_id := str(menu_popup.get_item_metadata(index))
			if menu_callback.is_valid():
				menu_callback.call(item_id)
		)
		_header_row.add_child(menu_btn)


func _populate_header_menu(popup: PopupMenu, items_cb: Callable, current_cb: Callable) -> void:
	popup.clear()
	if items_cb.is_null():
		return
	var items = items_cb.call()
	if not (items is Array):
		return
	var current := ""
	if not current_cb.is_null():
		var cur = current_cb.call()
		if cur != null:
			current = str(cur)
	for entry_variant in (items as Array):
		if not (entry_variant is Dictionary):
			continue
		var entry: Dictionary = entry_variant
		var item_id := str(entry.get("id", ""))
		var label := str(entry.get("label", item_id))
		var idx := popup.item_count
		popup.add_radio_check_item(label, idx)
		popup.set_item_metadata(idx, item_id)
		if item_id == current:
			popup.set_item_checked(idx, true)


func _overlay_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.07, 0.13, 0.92)
	sb.border_color = Color(0.2, 0.32, 0.5, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb


func _build_settings_panel() -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	_settings_panel.visible = false
	_settings_panel.custom_minimum_size.x = 286
	_settings_panel.z_index = 5
	_stage.add_child(_settings_panel)
	var box := Ui.vbox(4)
	_settings_panel.add_child(box)
	var head := Ui.hbox(6)
	var title := Ui.section("RÉGLAGES")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(28, 24)
	Icons.apply_icon(close_btn, "deselect", "Fermer les réglages", 16)
	close_btn.pressed.connect(func(): set_settings_panel_open(false))
	head.add_child(close_btn)
	box.add_child(head)
	box.add_child(Ui.section("CERCLE"))
	_circle_sides_spin = Ui.spin(float(CIRCLE_SIDES_MIN), float(CIRCLE_SIDES_MAX), 1.0, float(_circle_sides), 0)
	_circle_sides_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_circle_sides_spin.tooltip_text = "Nombre de points des prochains cercles (3 à 64)"
	_circle_sides_spin.value_changed.connect(_on_circle_sides_changed)
	box.add_child(_settings_row("Points", _circle_sides_spin))
	box.add_child(Ui.wrapped_muted("Prochains cercles uniquement (3–64)."))
	box.add_child(Ui.divider())
	box.add_child(Ui.section("GRILLE AU SOL"))
	_grid_visible_check = CheckBox.new()
	_grid_visible_check.text = "Afficher la grille"
	_grid_visible_check.button_pressed = true
	_grid_visible_check.focus_mode = Control.FOCUS_NONE
	_grid_visible_check.add_theme_font_size_override("font_size", 12)
	_grid_visible_check.toggled.connect(_on_grid_visible_toggled)
	box.add_child(_grid_visible_check)
	_grid_step_spin = Ui.spin(GRID_STEP_MIN, GRID_STEP_MAX, 0.01, _ground_grid_step, 2)
	_grid_step_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_step_spin.tooltip_text = "Pas des traits fins de la grille (0.01 à 0.50)"
	_grid_step_spin.value_changed.connect(_on_grid_step_changed)
	box.add_child(_settings_row("Pas", _grid_step_spin))
	_grid_overflow_spin = Ui.spin(0.0, GRID_OVERFLOW_MAX, 0.05, _ground_grid_overflow, 2)
	_grid_overflow_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_overflow_spin.tooltip_text = "Débord de la grille en dehors de l'espace modelé"
	_grid_overflow_spin.value_changed.connect(_on_grid_overflow_changed)
	box.add_child(_settings_row("Débord", _grid_overflow_spin))
	_grid_preview = GridPreview.new()
	box.add_child(_grid_preview)
	_grid_hint_label = Ui.muted("Fin = pas · moyen = 0.1 · fort = 0.5")
	box.add_child(_grid_hint_label)
	_sync_settings_controls()
	_sync_grid_preview()


func _settings_row(label_text: String, control: Control) -> HBoxContainer:
	var row := Ui.hbox(6)
	var lbl := Ui.muted(label_text)
	lbl.custom_minimum_size.x = 66
	row.add_child(lbl)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _layout_settings_panel() -> void:
	if _settings_panel == null or _stage == null:
		return
	_settings_panel.size = Vector2(286.0, _settings_panel.size.y)
	var min_size := _settings_panel.get_combined_minimum_size()
	var panel_width := maxf(286.0, min_size.x)
	_settings_panel.size = Vector2(panel_width, maxf(1.0, min_size.y))
	var toolbar_bottom := 112.0
	if _toolbar_panel != null and _toolbar_panel.is_inside_tree() and _stage.is_inside_tree():
		toolbar_bottom = _toolbar_panel.get_global_rect().end.y - _stage.get_global_rect().position.y + 10.0
	var x := maxf(12.0, _stage.size.x - _settings_panel.size.x - 14.0)
	var max_y := maxf(12.0, _stage.size.y - _settings_panel.size.y - 76.0)
	var y := maxf(12.0, minf(toolbar_bottom, max_y))
	_settings_panel.position = Vector2(x, y)


func set_settings_panel_open(open: bool) -> void:
	if _settings_panel == null:
		return
	_settings_panel.visible = open
	if _settings_button != null:
		_settings_button.theme_type_variation = "PrimaryButton" if open else "Button"
	if open:
		_layout_settings_panel()
		_layout_settings_panel.call_deferred()


func toggle_settings_panel() -> void:
	if _settings_panel == null:
		return
	set_settings_panel_open(not _settings_panel.visible)


func _format_number(value: float) -> String:
	var txt := "%.3f" % value
	txt = txt.rstrip("0").rstrip(".")
	return txt if txt != "" else "0"


func _update_snap_tooltip() -> void:
	if _snap_toggle == null:
		return
	var active := _snap_toggle.button_pressed
	_snap_toggle.tooltip_text = "Aimant grille %s (%s)" % [_format_number(_ground_grid_step), "actif" if active else "désactivé"]


func _update_tool_tooltips() -> void:
	if _circle_tool_button != null:
		_circle_tool_button.tooltip_text = "Cercle (C) : placer le centre puis tirer le diamètre (%d points)" % _circle_sides


func _sync_settings_controls() -> void:
	_updating_settings = true
	if _circle_sides_spin != null:
		_circle_sides_spin.value = float(_circle_sides)
	if _grid_step_spin != null:
		_grid_step_spin.value = _ground_grid_step
	if _grid_overflow_spin != null:
		_grid_overflow_spin.value = _ground_grid_overflow
	if _grid_visible_check != null:
		_grid_visible_check.button_pressed = _ground_grid_visible
	_updating_settings = false
	_sync_grid_preview()
	_update_snap_tooltip()
	_update_tool_tooltips()


func _sync_grid_preview() -> void:
	if _grid_preview != null:
		_grid_preview.configure_values(_ground_grid_step, _ground_grid_overflow, _ground_grid_extent, _ground_grid_center, _ground_grid_medium_step, _ground_grid_bold_step)
	if _grid_hint_label != null:
		_grid_hint_label.text = "Fin = pas · moyen = %s · fort = %s" % [_format_number(_ground_grid_medium_step), _format_number(_ground_grid_bold_step)]


func get_circle_sides() -> int:
	return _circle_sides


func set_circle_sides(sides: int) -> void:
	var clamped := clampi(sides, CIRCLE_SIDES_MIN, CIRCLE_SIDES_MAX)
	_circle_sides = clamped
	if _circle_sides_spin != null and int(roundf(_circle_sides_spin.value)) != clamped:
		_updating_settings = true
		_circle_sides_spin.value = float(clamped)
		_updating_settings = false
	_update_tool_tooltips()
	refresh_ui()


func get_grid_step() -> float:
	return _ground_grid_step


func set_grid_step(step: float) -> void:
	var clamped := clampf(step, GRID_STEP_MIN, GRID_STEP_MAX)
	_ground_grid_step = clamped
	_grid_mesh_dirty = true
	if _grid_step_spin != null and not is_equal_approx(_grid_step_spin.value, clamped):
		_updating_settings = true
		_grid_step_spin.value = clamped
		_updating_settings = false
	_sync_grid_preview()
	_update_snap_tooltip()
	rebuild_overlay()
	refresh_ui()


func get_grid_overflow() -> float:
	return _ground_grid_overflow


func set_grid_overflow(overflow: float) -> void:
	_ground_grid_overflow = clampf(overflow, 0.0, GRID_OVERFLOW_MAX)
	_grid_mesh_dirty = true
	if _grid_overflow_spin != null and not is_equal_approx(_grid_overflow_spin.value, _ground_grid_overflow):
		_updating_settings = true
		_grid_overflow_spin.value = _ground_grid_overflow
		_updating_settings = false
	_sync_grid_preview()
	rebuild_overlay()


func is_grid_visible() -> bool:
	return _ground_grid_visible


func set_grid_visible(visible_value: bool) -> void:
	_ground_grid_visible = visible_value
	if _grid_visible_check != null and _grid_visible_check.button_pressed != visible_value:
		_updating_settings = true
		_grid_visible_check.button_pressed = visible_value
		_updating_settings = false
	rebuild_overlay()


func _on_circle_sides_changed(value: float) -> void:
	if _updating_settings:
		return
	set_circle_sides(int(roundf(value)))


func _on_grid_step_changed(value: float) -> void:
	if _updating_settings:
		return
	set_grid_step(value)


func _on_grid_overflow_changed(value: float) -> void:
	if _updating_settings:
		return
	set_grid_overflow(value)


func _on_grid_visible_toggled(enabled: bool) -> void:
	if _updating_settings:
		return
	set_grid_visible(enabled)


## Escape behavior: cancel active tool/operation, else deselect the selected face.
func handle_escape() -> bool:
	if _push_active or _pencil_drawing or _rectangle_drawing or _circle_drawing or not _pencil_points.is_empty() or _tool != "select":
		cancel_active_operation()
		return true
	if _selected_face() >= 0 and not _select_face_callback.is_null():
		_select_face_callback.call(-1)
		rebuild_overlay()
		refresh_ui()
		return true
	if _selected_stroke_index() >= 0 and not _select_stroke_callback.is_null():
		_select_stroke_callback.call(-1)
		rebuild_overlay()
		refresh_ui()
		return true
	return false


func _can_undo() -> bool:
	if _can_undo_callback.is_null():
		return false
	return bool(_can_undo_callback.call())


func _can_redo() -> bool:
	if _can_redo_callback.is_null():
		return false
	return bool(_can_redo_callback.call())


func _do_undo() -> void:
	if _undo_callback.is_null() or not _can_undo():
		return
	if _push_active or _pencil_drawing or _rectangle_drawing or _circle_drawing:
		cancel_active_operation()
	_undo_callback.call()
	rebuild_overlay()
	refresh_ui()


func _do_redo() -> void:
	if _redo_callback.is_null() or not _can_redo():
		return
	if _push_active or _pencil_drawing or _rectangle_drawing or _circle_drawing:
		cancel_active_operation()
	_redo_callback.call()
	rebuild_overlay()
	refresh_ui()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var ctrl := key.ctrl_pressed or key.meta_pressed
	if ctrl and key.keycode == KEY_Z:
		if key.shift_pressed:
			_do_redo()
		else:
			_do_undo()
		get_viewport().set_input_as_handled()
		return
	if ctrl and key.keycode == KEY_Y:
		_do_redo()
		get_viewport().set_input_as_handled()
		return
	if ctrl or key.alt_pressed:
		return
	if key.keycode == KEY_ESCAPE:
		if handle_escape():
			get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		if _push_active:
			_commit_push()
			get_viewport().set_input_as_handled()
		elif _pencil_drawing and ((_sketch_stroke_mode() and not _pencil_points.is_empty()) or _pencil_points.size() >= 3):
			if _sketch_stroke_mode():
				_finish_pencil_chain()
			else:
				_finish_pencil_profile()
			get_viewport().set_input_as_handled()
	elif _tool == "select" and (key.keycode == KEY_DELETE or key.keycode == KEY_BACKSPACE):
		if _delete_selected_stroke():
			get_viewport().set_input_as_handled()
	elif _push_active or _pencil_drawing or _rectangle_drawing or _circle_drawing:
		return
	elif key.keycode == KEY_SPACE:
		_set_tool("select")
	elif key.keycode == KEY_L:
		_set_tool("pencil")
	elif key.keycode == KEY_R:
		_set_tool("rectangle")
	elif key.keycode == KEY_C:
		_set_tool("circle")
	elif key.keycode == KEY_P:
		_set_tool("pushpull")


func get_depth_value() -> float:
	return float(_push_depth_spin.value) if _push_depth_spin != null else 0.2


func get_tool() -> String:
	return _tool


func pencil_point_count() -> int:
	return _pencil_points.size()


func is_pencil_drawing() -> bool:
	return _pencil_drawing


func is_rectangle_drawing() -> bool:
	return _rectangle_drawing


func is_circle_drawing() -> bool:
	return _circle_drawing


func is_push_active() -> bool:
	return _push_active


func is_push_pending() -> bool:
	return _push_is_pending


func push_depth() -> float:
	return _push_depth


func is_push_valid() -> bool:
	return _push_valid


func is_push_preview_shown() -> bool:
	return _push_preview_shown


func set_push_depth(depth: float, update_spin: bool = true) -> void:
	_set_push_depth(depth, update_spin)


func commit_push() -> void:
	_commit_push()


func simulate_pointer_moved(screen_position: Vector2) -> void:
	_on_preview_pointer_moved(screen_position)


func simulate_click(screen_position: Vector2) -> void:
	_on_preview_clicked(screen_position)


func simulate_pointer_released(screen_position: Vector2) -> void:
	_on_preview_pointer_released(screen_position)


## Clears tool state and overlay (used when switching selected content or before quick actions).
func reset() -> void:
	_clear_pencil_state()
	_clear_rectangle_state()
	_clear_circle_state()
	_clear_push_state()
	_tool = "select"
	if _overlay_node != null and is_instance_valid(_overlay_node):
		_overlay_node.queue_free()
	_overlay_node = null
	_notify_tool_changed()
	refresh_ui()


func refresh_ui() -> void:
	if _status_label == null:
		return
	var has_geometry := _has_geometry()
	for key in _tool_buttons:
		var btn: Button = _tool_buttons[key]
		btn.disabled = _get_faces.is_null() and _build_candidate.is_null()
		btn.theme_type_variation = "PrimaryButton" if key == _tool else "Button"
	if _snap_toggle != null:
		_snap_toggle.disabled = _get_faces.is_null() and _build_candidate.is_null()
	if _undo_button != null:
		_undo_button.disabled = not _can_undo()
	if _redo_button != null:
		_redo_button.disabled = not _can_redo()
	var push_ui := _push_active
	_push_depth_label.visible = push_ui
	_push_depth_spin.visible = push_ui
	_push_commit_button.visible = push_ui
	_push_cancel_button.visible = push_ui or _pencil_drawing or _rectangle_drawing or _circle_drawing or _tool != "select"
	if push_ui:
		_updating_push_spin = true
		_push_depth_spin.value = _push_depth
		_updating_push_spin = false
	var text := ""
	if _push_active:
		var mode := "Ajout" if _push_depth > 0.0 else ("Creuser" if _push_depth < 0.0 else "Extrusion")
		text = "Pousser/Tirer — %s %.2f · déplacez la souris puis cliquez dans l'aperçu (ou Valider)." % [mode, absf(_push_depth)]
		if not _push_valid and absf(_push_depth) >= 0.02:
			text += " Profondeur invalide."
	elif _tool == "pencil":
		if _pencil_drawing:
			var target := "Face %d" % (_pencil_face + 1) if _pencil_face >= 0 else "Sol y=0"
			if _sketch_stroke_mode():
				text = "Crayon — %s · %d trait(s) · cliquez pour continuer, double-clic/Entrée pour finir." % [target, maxi(0, _pencil_points.size() - 1)]
			else:
				text = "Crayon — %s · %d point(s). Cliquez le premier point ou double-cliquez pour fermer." % [target, _pencil_points.size()]
		elif has_geometry:
			text = "Crayon — cliquez sur une face ou sur le sol (y=0) pour commencer."
		else:
			text = "Crayon — aucune forme : cliquez sur le sol (y=0) pour commencer un trait."
	elif _tool == "rectangle":
		if _rectangle_drawing:
			var rect_pts := _current_rectangle_profile()
			if _hover_valid and rect_pts.size() == 4:
				var rect_dims := _rectangle_dimensions()
				var rect_ok := _profile_points_valid(rect_pts, _rectangle_face, _rectangle_plane_origin)
				text = "Rectangle — %.2f × %.2f%s · cliquez le coin opposé (Échap annule)." % [rect_dims.x, rect_dims.y, "" if rect_ok else " · hors limites"]
			else:
				text = "Rectangle — pointez le coin opposé sur le plan puis cliquez (Échap annule)."
		else:
			text = "Rectangle — cliquez le premier coin sur une face ou sur le sol (y=0)."
	elif _tool == "circle":
		if _circle_drawing:
			var circle_target := "Face %d" % (_circle_face + 1) if _circle_face >= 0 else "Sol y=0"
			if not _hover_valid:
				text = "Cercle (%d points) — %s · pointeur hors du plan (Échap annule)." % [_circle_sides_active, circle_target]
			elif not _circle_preview_valid:
				text = "Cercle (%d points) — %s · Ø %.2f · dépasse les limites." % [_circle_sides_active, circle_target, _circle_radius_preview * 2.0]
			else:
				text = "Cercle (%d points) — %s · Ø %.2f · tirez puis relâchez ou cliquez pour valider (Échap annule)." % [_circle_sides_active, circle_target, _circle_radius_preview * 2.0]
		else:
			text = "Cercle (%d points) — cliquez le centre sur une face ou sur le sol (y=0)." % _circle_sides
	elif _tool == "pushpull":
		if has_geometry:
			text = "Pousser/Tirer — cliquez une face, ou dessinez un profil avec le Crayon."
		elif not _sketch_faces().is_empty():
			text = "Pousser/Tirer — cliquez une face d'esquisse pour l'extruder."
		else:
			text = "Pousser/Tirer — aucune face : dessinez d'abord des traits avec le Crayon (ou au sol y=0)."
	else:
		var selected_face := _selected_face()
		if has_geometry:
			if selected_face >= 0:
				text = "Sélection — face %d sélectionnée · Échap ou clic dans le vide pour désélectionner." % (selected_face + 1)
			else:
				text = "Sélection — cliquez une face ou un trait pour l'inspecter, ou Crayon / Pousser/Tirer pour modeler."
		elif _sketch_stroke_mode() and (not _sketch_strokes().is_empty() or not _sketch_faces().is_empty()):
			text = "Sélection — cliquez un trait pour l'inspecter, ou Pousser/Tirer pour extruder une face d'esquisse."
		else:
			text = "Sélection — aucune forme : cliquez Crayon puis dessinez sur le sol (y=0)."
	_status_label.text = text


func _set_status_hint(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


func _selected_face() -> int:
	if _selected_face_provider.is_null():
		return -1
	var value = _selected_face_provider.call()
	return int(value) if value != null else -1


func _selected_vertex() -> int:
	if _selected_vertex_provider.is_null():
		return -1
	var value = _selected_vertex_provider.call()
	return int(value) if value != null else -1


func _notify_tool_changed() -> void:
	if not _tool_changed_callback.is_null():
		_tool_changed_callback.call(_tool)


func _has_geometry() -> bool:
	if _get_faces.is_null():
		return false
	var faces = _get_faces.call()
	return faces is Array and not (faces as Array).is_empty()


func _faces() -> Array:
	if _get_faces.is_null():
		return []
	var faces = _get_faces.call()
	return faces if faces is Array else []


func _sketch_strokes() -> Array:
	if _get_strokes_callback.is_null():
		return []
	var strokes = _get_strokes_callback.call()
	return strokes if strokes is Array else []


func _sketch_faces() -> Array:
	if _get_sketch_faces_callback.is_null():
		return []
	var faces = _get_sketch_faces_callback.call()
	return faces if faces is Array else []


func _combined_faces() -> Array:
	var result := _faces()
	result.append_array(_sketch_faces())
	return result


func _selected_stroke_index() -> int:
	if _selected_stroke_provider.is_null():
		return -1
	var value = _selected_stroke_provider.call()
	return int(value) if value != null else -1


func _sketch_stroke_mode() -> bool:
	return not _add_stroke_callback.is_null()


func _ground_slot() -> String:
	if _get_ground_slot.is_null():
		return ""
	var slot = _get_ground_slot.call()
	return str(slot) if slot != null else ""


func _set_tool(tool: String) -> void:
	if not ["select", "pencil", "rectangle", "circle", "pushpull"].has(tool):
		return
	if _tool == tool and not _push_active and not _pencil_drawing and not _rectangle_drawing and not _circle_drawing:
		return
	if tool != "select" and _selected_face() >= 0 and not _select_face_callback.is_null():
		_select_face_callback.call(-1)
	var had_push_preview := _push_preview_shown
	_clear_pencil_state()
	_clear_rectangle_state()
	_clear_circle_state()
	_clear_push_state()
	_tool = tool
	if ["pencil", "rectangle", "circle"].has(tool) and not _has_geometry():
		_frame_ground_camera()
	if had_push_preview:
		_refresh_host()
	_notify_tool_changed()
	rebuild_overlay()
	refresh_ui()


func set_tool(tool: String) -> void:
	_set_tool(tool)


func _frame_ground_camera() -> void:
	if preview == null:
		return
	preview.target = Vector3(_ground_grid_center.x, 0.1, _ground_grid_center.z)
	preview.distance = _ground_camera_distance
	preview.yaw = deg_to_rad(35.0)
	preview.pitch = deg_to_rad(35.0)
	preview._update_camera()


func _refresh_host() -> void:
	if not _refresh_callback.is_null():
		_refresh_callback.call()


func _clear_pencil_state() -> void:
	_pencil_drawing = false
	_pencil_locked = false
	_pencil_face = -1
	_pencil_slot = ""
	_pencil_plane_origin = Vector3.ZERO
	_pencil_plane_normal = Vector3.UP
	_pencil_points.clear()
	_hover_valid = false
	_hover_face = -1
	_hover_point = Vector3.ZERO
	_hover_plane_origin = Vector3.ZERO
	_hover_plane_normal = Vector3.UP


func _clear_rectangle_state() -> void:
	_rectangle_drawing = false
	_rectangle_first = Vector3.ZERO
	_rectangle_face = -1
	_rectangle_plane_origin = Vector3.ZERO
	_rectangle_plane_normal = Vector3.UP
	_rectangle_slot = ""
	_hover_valid = false
	_hover_face = -1
	_hover_point = Vector3.ZERO
	_hover_plane_origin = Vector3.ZERO
	_hover_plane_normal = Vector3.UP


func _clear_circle_state() -> void:
	_circle_drawing = false
	_circle_center = Vector3.ZERO
	_circle_face = -1
	_circle_plane_origin = Vector3.ZERO
	_circle_plane_normal = Vector3.UP
	_circle_slot = ""
	_circle_dragging = false
	_circle_radius_preview = 0.0
	_circle_preview_valid = false
	_hover_valid = false
	_hover_face = -1
	_hover_point = Vector3.ZERO
	_hover_plane_origin = Vector3.ZERO
	_hover_plane_normal = Vector3.UP


func _clear_push_state() -> void:
	_push_active = false
	_push_profile.clear()
	_push_holes.clear()
	_push_normal = Vector3.UP
	_push_origin = Vector3.ZERO
	_push_face = -1
	_push_slot = ""
	_push_is_pending = false
	_push_depth = 0.0
	_push_valid = true
	_push_preview_shown = false
	_updating_push_spin = true
	if _push_depth_spin != null:
		_push_depth_spin.value = 0.0
	_updating_push_spin = false


func cancel_active_operation() -> void:
	if _push_active:
		var had_preview := _push_preview_shown
		_clear_push_state()
		_hover_valid = false
		_hover_face = -1
		if had_preview:
			_refresh_host()
		rebuild_overlay()
		refresh_ui()
		return
	if _pencil_drawing or not _pencil_points.is_empty():
		_clear_pencil_state()
		rebuild_overlay()
		refresh_ui()
		return
	if _rectangle_drawing:
		_clear_rectangle_state()
		rebuild_overlay()
		refresh_ui()
		return
	if _circle_drawing:
		_clear_circle_state()
		rebuild_overlay()
		refresh_ui()
		return
	if _tool != "select":
		_tool = "select"
		_clear_pencil_state()
		_clear_rectangle_state()
		_clear_circle_state()
		_notify_tool_changed()
		rebuild_overlay()
		refresh_ui()


func _point_in_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	var inside := false
	var count := polygon.size()
	var j := count - 1
	for i in count:
		var a := polygon[i]
		var b := polygon[j]
		if ((a.y > point.y) != (b.y > point.y)) and (point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x):
			inside = not inside
		j = i
	return inside


func _pick_face_at(screen_position: Vector2, front_only: bool = true, include_sketch: bool = false) -> int:
	if preview == null or preview.camera == null:
		return -1
	var faces := _combined_faces() if include_sketch else _faces()
	var camera_pos: Vector3 = preview.camera.global_position
	var xform: Transform3D = preview.pivot.global_transform
	var best_face := -1
	var best_depth := 1.0e20
	for i in faces.size():
		var face: Dictionary = faces[i]
		var positions: PackedVector3Array = face.get("positions", PackedVector3Array())
		if positions.size() < 3:
			continue
		var screen_poly := PackedVector2Array()
		for point in positions:
			screen_poly.append(preview.project(point))
		if not _point_in_polygon(screen_position, screen_poly):
			continue
		var inside_hole := false
		for hole_variant in face.get("holes", []):
			if not (hole_variant is Dictionary):
				continue
			var hole_positions: PackedVector3Array = (hole_variant as Dictionary).get("positions", PackedVector3Array())
			if hole_positions.size() < 3:
				continue
			var hole_poly := PackedVector2Array()
			for point in hole_positions:
				hole_poly.append(preview.project(point))
			if _point_in_polygon(screen_position, hole_poly):
				inside_hole = true
				break
		if inside_hole:
			continue
		var centroid: Vector3 = face.get("centroid", Vector3.ZERO)
		var world_centroid: Vector3 = xform * centroid
		if front_only:
			var face_normal: Vector3 = face.get("normal", Vector3.UP)
			var world_normal: Vector3 = (xform.basis * face_normal).normalized()
			if world_normal.dot(camera_pos - world_centroid) <= 0.0:
				continue
		var depth := camera_pos.distance_to(world_centroid)
		if depth < best_depth:
			best_depth = depth
			best_face = i
	return best_face


func _snap_point(point: Vector3, plane_origin: Vector3, plane_normal: Vector3) -> Vector3:
	if _snap_toggle == null or not _snap_toggle.button_pressed:
		return point
	var step := maxf(0.001, _ground_grid_step)
	var snapped := Vector3(
		roundf(point.x / step) * step,
		roundf(point.y / step) * step,
		roundf(point.z / step) * step)
	snapped -= plane_normal * (snapped - plane_origin).dot(plane_normal)
	return snapped


func _point_in_bounds(point: Vector3) -> bool:
	if not _use_bounds:
		return true
	const eps := 1.0e-4
	return point.x >= _bounds_min.x - eps and point.x <= _bounds_max.x + eps and point.y >= _bounds_min.y - eps and point.y <= _bounds_max.y + eps and point.z >= _bounds_min.z - eps and point.z <= _bounds_max.z + eps


func _valid_plane_point(point: Vector3, face_index: int, plane_origin: Vector3) -> bool:
	if not _point_in_bounds(point):
		return false
	if face_index >= 0 and _face_draw_radius > 0.0:
		var faces := _faces()
		if face_index < faces.size():
			var centroid: Vector3 = faces[face_index].get("centroid", plane_origin)
			if centroid.distance_to(point) > _face_draw_radius:
				return false
	return true


func _snap_to_sketch_point(screen_position: Vector2, point: Vector3, plane_origin: Vector3, plane_normal: Vector3) -> Dictionary:
	if preview == null:
		return {"found": false, "point": point}
	var n := plane_normal.normalized()
	var best_vertex := point
	var best_vertex_dist := 14.0
	var vertex_world_limit := maxf(0.02, _ground_grid_step * 3.0)
	var edge_world_limit := maxf(0.02, _ground_grid_step * 2.0)
	var found_vertex := false
	var strokes := _sketch_strokes()
	for stroke_variant in strokes:
		if not (stroke_variant is Dictionary):
			continue
		var stroke: Dictionary = stroke_variant
		for key in ["a", "b"]:
			var vertex = stroke.get(key, null)
			if not (vertex is Vector3):
				continue
			var v: Vector3 = vertex
			if absf((v - plane_origin).dot(n)) > 3.0e-3:
				continue
			if v.distance_to(point) > vertex_world_limit:
				continue
			var dist := preview.project(v).distance_to(screen_position)
			if dist < best_vertex_dist:
				best_vertex_dist = dist
				best_vertex = v
				found_vertex = true
	if found_vertex:
		return {"found": true, "point": best_vertex}
	var best_edge = null
	var best_edge_dist := 10.0
	for stroke_variant in strokes:
		if not (stroke_variant is Dictionary):
			continue
		var stroke: Dictionary = stroke_variant
		var a = stroke.get("a", null)
		var b = stroke.get("b", null)
		if not (a is Vector3) or not (b is Vector3):
			continue
		var pa: Vector3 = a
		var pb: Vector3 = b
		if absf((pa - plane_origin).dot(n)) > 3.0e-3 or absf((pb - plane_origin).dot(n)) > 3.0e-3:
			continue
		var ab := pb - pa
		var len_sq := ab.length_squared()
		if len_sq < 1.0e-10:
			continue
		var t := clampf((point - pa).dot(ab) / len_sq, 0.0, 1.0)
		var closest := pa + ab * t
		if closest.distance_to(point) > edge_world_limit:
			continue
		var dist := preview.project(closest).distance_to(screen_position)
		if dist < best_edge_dist:
			best_edge_dist = dist
			best_edge = closest
	if best_edge is Vector3:
		return {"found": true, "point": best_edge}
	return {"found": false, "point": point}


func _project_hover_point(screen_position: Vector2) -> void:
	var hit: Dictionary = preview.screen_to_plane(screen_position, _hover_plane_origin, _hover_plane_normal)
	if not bool(hit.get("hit", false)):
		return
	var point: Vector3 = hit["point"]
	if _sketch_stroke_mode():
		var sketch_snap := _snap_to_sketch_point(screen_position, point, _hover_plane_origin, _hover_plane_normal)
		if bool(sketch_snap.get("found", false)):
			point = sketch_snap["point"]
		else:
			point = _snap_point(point, _hover_plane_origin, _hover_plane_normal)
	else:
		point = _snap_point(point, _hover_plane_origin, _hover_plane_normal)
	if not _valid_plane_point(point, _hover_face, _hover_plane_origin):
		return
	_hover_point = point
	_hover_valid = true


func _update_hover_unlocked(screen_position: Vector2) -> void:
	_hover_valid = false
	if preview == null:
		return
	var face_index := _pick_face_at(screen_position, true)
	if face_index >= 0:
		var faces := _faces()
		if face_index < faces.size():
			var face: Dictionary = faces[face_index]
			_hover_face = face_index
			_hover_plane_origin = face.get("centroid", Vector3.ZERO)
			var face_normal: Vector3 = face.get("normal", Vector3.UP)
			_hover_plane_normal = face_normal.normalized()
	else:
		_hover_face = -1
		_hover_plane_origin = Vector3.ZERO
		_hover_plane_normal = Vector3.UP
	_project_hover_point(screen_position)


func _update_hover_locked(screen_position: Vector2, face_index: int, plane_origin: Vector3, plane_normal: Vector3) -> void:
	_hover_valid = false
	if preview == null:
		return
	_hover_face = face_index
	_hover_plane_origin = plane_origin
	_hover_plane_normal = plane_normal
	_project_hover_point(screen_position)


func _update_pencil_hover(screen_position: Vector2) -> void:
	if _pencil_drawing and _pencil_locked:
		_update_hover_locked(screen_position, _pencil_face, _pencil_plane_origin, _pencil_plane_normal)
	else:
		_update_hover_unlocked(screen_position)


func _update_rectangle_hover(screen_position: Vector2) -> void:
	if _rectangle_drawing:
		_update_hover_locked(screen_position, _rectangle_face, _rectangle_plane_origin, _rectangle_plane_normal)
	else:
		_update_hover_unlocked(screen_position)


func _update_circle_hover(screen_position: Vector2) -> void:
	_circle_radius_preview = 0.0
	_circle_preview_valid = false
	if _circle_drawing:
		_update_hover_locked(screen_position, _circle_face, _circle_plane_origin, _circle_plane_normal)
		if _hover_valid:
			var normal := _circle_plane_normal.normalized()
			var delta := _hover_point - _circle_center
			delta -= normal * delta.dot(normal)
			_circle_radius_preview = delta.length()
			if _circle_radius_preview > 0.005:
				var ring := _circle_profile_points(_circle_center, normal, _circle_radius_preview, _circle_sides_active)
				_circle_preview_valid = ring.size() >= 3 and _profile_points_valid(ring, _circle_face, _circle_plane_origin)
	else:
		_update_hover_unlocked(screen_position)


func _plane_basis(normal: Vector3) -> Array:
	var n := normal.normalized()
	var u := Vector3.RIGHT - n * n.x
	if u.length_squared() < 1.0e-6:
		var fwd := Vector3.FORWARD
		u = fwd - n * fwd.dot(n)
	if u.length_squared() < 1.0e-6:
		u = Vector3.FORWARD
	u = u.normalized()
	var v := n.cross(u).normalized()
	return [u, v]


func _current_rectangle_profile() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not _rectangle_drawing or not _hover_valid:
		return result
	var normal := _rectangle_plane_normal.normalized()
	var basis := _plane_basis(normal)
	var u: Vector3 = basis[0]
	var v: Vector3 = basis[1]
	var delta := _hover_point - _rectangle_first
	delta -= normal * delta.dot(normal)
	var du := delta.dot(u)
	var dv := delta.dot(v)
	if absf(du) < 0.005 or absf(dv) < 0.005:
		return result
	result.append(_rectangle_first)
	result.append(_rectangle_first + u * du)
	result.append(_rectangle_first + u * du + v * dv)
	result.append(_rectangle_first + v * dv)
	if (result[1] - result[0]).cross(result[2] - result[0]).dot(normal) < 0.0:
		result.reverse()
	return result


func _rectangle_dimensions() -> Vector2:
	if not _rectangle_drawing or not _hover_valid:
		return Vector2.ZERO
	var normal := _rectangle_plane_normal.normalized()
	var basis := _plane_basis(normal)
	var delta := _hover_point - _rectangle_first
	delta -= normal * delta.dot(normal)
	return Vector2(absf(delta.dot(basis[0])), absf(delta.dot(basis[1])))


func _circle_profile_points(center: Vector3, normal: Vector3, radius: float, sides: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if radius <= 0.005 or sides < 3:
		return result
	var n := normal.normalized()
	var basis := _plane_basis(n)
	var u: Vector3 = basis[0]
	var v: Vector3 = basis[1]
	for i in sides:
		var angle := TAU * float(i) / float(sides)
		result.append(center + (u * cos(angle) + v * sin(angle)) * radius)
	return result


func _profile_points_valid(points: Array[Vector3], face_index: int, plane_origin: Vector3) -> bool:
	if points.is_empty():
		return false
	for point in points:
		if not _valid_plane_point(point, face_index, plane_origin):
			return false
	return true


func _centroid(points) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for point in points:
		sum += point
	return sum / float(points.size())


func _clamp_depth_to_bounds(profile: Array[Vector3], normal: Vector3, depth: float) -> float:
	var clamped := clampf(depth, -_max_depth, _max_depth)
	if not _use_bounds or profile.is_empty():
		return clamped
	var dir := normal.normalized() if clamped > 0.0 else -normal.normalized()
	var max_t := _max_depth
	for point in profile:
		for axis in 3:
			var d: float = dir[axis]
			if d > 1.0e-6:
				max_t = minf(max_t, maxf(0.0, (_bounds_max[axis] - point[axis]) / d))
			elif d < -1.0e-6:
				max_t = minf(max_t, maxf(0.0, (_bounds_min[axis] - point[axis]) / d))
	var magnitude := minf(absf(clamped), maxf(0.0, max_t))
	return magnitude if clamped >= 0.0 else -magnitude


func _start_push_pending(points: Array[Vector3], normal: Vector3, plane_origin: Vector3, face_index: int, anchor_screen: Vector2, slot: String) -> void:
	_clear_push_state()
	_tool = "pushpull"
	_push_active = true
	_push_is_pending = true
	_push_profile.clear()
	for point in points:
		_push_profile.append(point)
	_push_normal = normal.normalized()
	_push_origin = _centroid(points)
	_push_face = face_index
	_push_slot = slot
	_push_anchor_screen = anchor_screen
	_push_depth = 0.0
	_push_valid = true
	_hover_valid = false
	_hover_face = -1
	rebuild_overlay()
	refresh_ui()


func _start_push_on_face(face_index: int, screen_position: Vector2) -> void:
	var faces := _combined_faces()
	if face_index < 0 or face_index >= faces.size():
		return
	var face: Dictionary = faces[face_index]
	var positions: PackedVector3Array = face.get("positions", PackedVector3Array())
	if positions.size() < 3:
		return
	_clear_push_state()
	_tool = "pushpull"
	_push_active = true
	_push_is_pending = false
	_push_profile.clear()
	for point in positions:
		_push_profile.append(point)
	for hole_variant in face.get("holes", []):
		if hole_variant is Dictionary:
			var hole_positions = (hole_variant as Dictionary).get("positions", PackedVector3Array())
			if hole_positions is PackedVector3Array and (hole_positions as PackedVector3Array).size() >= 3:
				_push_holes.append((hole_positions as PackedVector3Array).duplicate())
	var face_normal: Vector3 = face.get("normal", Vector3.UP)
	_push_normal = face_normal.normalized()
	_push_origin = face.get("centroid", _centroid(_push_profile))
	_push_face = face_index
	_push_slot = str(face.get("slot", ""))
	_push_anchor_screen = screen_position
	_push_depth = 0.0
	_push_valid = true
	_hover_valid = false
	_hover_face = face_index
	rebuild_overlay()
	refresh_ui()


func _finish_pencil_chain() -> void:
	_clear_pencil_state()
	rebuild_overlay()
	refresh_ui()


func _delete_selected_stroke() -> bool:
	if _delete_stroke_callback.is_null():
		return false
	var index := _selected_stroke_index()
	if index < 0:
		return false
	_delete_stroke_callback.call(index)
	rebuild_overlay()
	refresh_ui()
	return true


func _finish_pencil_profile() -> void:
	if _pencil_points.size() < 3:
		return
	var points: Array[Vector3] = []
	for point in _pencil_points:
		points.append(point)
	var normal := _pencil_plane_normal
	var plane_origin := _pencil_plane_origin
	var face_index := _pencil_face
	var anchor := _last_click_screen
	var slot := _pencil_slot
	_clear_pencil_state()
	_start_push_pending(points, normal, plane_origin, face_index, anchor, slot)


func _finish_rectangle_profile(screen_position: Vector2) -> bool:
	var points := _current_rectangle_profile()
	if points.size() != 4 or not _profile_points_valid(points, _rectangle_face, _rectangle_plane_origin):
		return false
	var normal := _rectangle_plane_normal
	var plane_origin := _rectangle_plane_origin
	var face_index := _rectangle_face
	var slot := _rectangle_slot
	_clear_rectangle_state()
	_start_push_pending(points, normal, plane_origin, face_index, screen_position, slot)
	return true


func _finish_circle_profile(screen_position: Vector2) -> bool:
	if not _hover_valid or not _circle_preview_valid or _circle_radius_preview <= 0.005:
		return false
	var points := _circle_profile_points(_circle_center, _circle_plane_normal, _circle_radius_preview, _circle_sides_active)
	if points.size() < 3 or not _profile_points_valid(points, _circle_face, _circle_plane_origin):
		return false
	var normal := _circle_plane_normal
	var plane_origin := _circle_plane_origin
	var face_index := _circle_face
	var slot := _circle_slot
	_clear_circle_state()
	_start_push_pending(points, normal, plane_origin, face_index, screen_position, slot)
	return true


func _on_rectangle_click(screen_position: Vector2) -> void:
	_update_rectangle_hover(screen_position)
	if not _rectangle_drawing:
		if not _hover_valid:
			rebuild_overlay()
			return
		_rectangle_drawing = true
		_rectangle_first = _hover_point
		_rectangle_face = _hover_face
		_rectangle_plane_origin = _hover_plane_origin
		_rectangle_plane_normal = _hover_plane_normal
		if _hover_face >= 0:
			var faces := _faces()
			if _hover_face < faces.size():
				_rectangle_slot = str((faces[_hover_face] as Dictionary).get("slot", ""))
		else:
			_rectangle_slot = _ground_slot()
		refresh_ui()
		rebuild_overlay()
		return
	if not _finish_rectangle_profile(screen_position):
		refresh_ui()
		rebuild_overlay()


func _on_circle_click(screen_position: Vector2) -> void:
	if not _circle_drawing:
		_update_circle_hover(screen_position)
		if not _hover_valid:
			rebuild_overlay()
			return
		_circle_drawing = true
		_circle_center = _hover_point
		_circle_face = _hover_face
		_circle_plane_origin = _hover_plane_origin
		_circle_plane_normal = _hover_plane_normal
		_circle_sides_active = _circle_sides
		if _hover_face >= 0:
			var faces := _faces()
			if _hover_face < faces.size():
				_circle_slot = str((faces[_hover_face] as Dictionary).get("slot", ""))
		else:
			_circle_slot = _ground_slot()
		_circle_press_screen = screen_position
		_circle_dragging = false
		_circle_radius_preview = 0.0
		_circle_preview_valid = false
		refresh_ui()
		rebuild_overlay()
		return
	_update_circle_hover(screen_position)
	if not _finish_circle_profile(screen_position):
		refresh_ui()
		rebuild_overlay()


func _on_pencil_stroke_click(screen_position: Vector2) -> void:
	var now := Time.get_ticks_msec()
	_update_pencil_hover(screen_position)
	if _pencil_drawing and not _pencil_points.is_empty() and now - _last_click_msec <= 340 and screen_position.distance_to(_last_click_screen) <= 8.0 and _hover_valid and _hover_point.distance_to(_pencil_points[_pencil_points.size() - 1]) <= 0.02:
		_finish_pencil_chain()
		return
	if not _hover_valid:
		rebuild_overlay()
		return
	if not _pencil_drawing:
		_pencil_drawing = true
		_pencil_locked = true
		_pencil_face = _hover_face
		_pencil_plane_origin = _hover_plane_origin
		_pencil_plane_normal = _hover_plane_normal
		if _hover_face >= 0:
			var faces := _faces()
			if _hover_face < faces.size():
				_pencil_slot = str((faces[_hover_face] as Dictionary).get("slot", ""))
		else:
			_pencil_slot = _ground_slot()
		_pencil_points.clear()
		_pencil_points.append(_hover_point)
		_last_click_msec = now
		_last_click_screen = screen_position
		refresh_ui()
		rebuild_overlay()
		return
	var last_point: Vector3 = _pencil_points[_pencil_points.size() - 1]
	var target := _hover_point
	if target.distance_to(last_point) < 0.01:
		_finish_pencil_chain()
		return
	var result = _add_stroke_callback.call(last_point, target, _pencil_plane_origin, _pencil_plane_normal, _pencil_slot)
	var ok := result is Dictionary and bool((result as Dictionary).get("ok", false))
	if not ok:
		var err := str((result as Dictionary).get("error", "Trait invalide.")) if result is Dictionary else "Trait invalide."
		_set_status_hint("Crayon — " + err)
		return
	_pencil_points.append(target)
	_last_click_msec = now
	_last_click_screen = screen_position
	refresh_ui()
	rebuild_overlay()


func _on_pencil_click(screen_position: Vector2) -> void:
	if _sketch_stroke_mode():
		_on_pencil_stroke_click(screen_position)
		return
	var now := Time.get_ticks_msec()
	if _pencil_drawing and _pencil_points.size() >= 3 and now - _last_click_msec <= 340 and screen_position.distance_to(_last_click_screen) <= 8.0:
		_finish_pencil_profile()
		return
	_update_pencil_hover(screen_position)
	if not _hover_valid:
		rebuild_overlay()
		return
	if not _pencil_drawing:
		_pencil_drawing = true
		_pencil_locked = true
		_pencil_face = _hover_face
		_pencil_plane_origin = _hover_plane_origin
		_pencil_plane_normal = _hover_plane_normal
		if _hover_face >= 0:
			var faces := _faces()
			if _hover_face < faces.size():
				_pencil_slot = str((faces[_hover_face] as Dictionary).get("slot", ""))
		else:
			_pencil_slot = _ground_slot()
		_pencil_points.clear()
		_pencil_points.append(_hover_point)
		_last_click_msec = now
		_last_click_screen = screen_position
		refresh_ui()
		rebuild_overlay()
		return
	if _pencil_points.size() >= 3:
		var first_screen: Vector2 = preview.project(_pencil_points[0])
		if first_screen.distance_to(screen_position) <= 12.0:
			_finish_pencil_profile()
			return
	if _pencil_points[_pencil_points.size() - 1].distance_to(_hover_point) < 0.02:
		return
	if _pencil_points.size() >= 64:
		return
	_pencil_points.append(_hover_point)
	_last_click_msec = now
	_last_click_screen = screen_position
	refresh_ui()
	rebuild_overlay()


func _update_push_from_screen(screen_position: Vector2) -> void:
	if preview == null or not _push_active:
		return
	var centroid_screen: Vector2 = preview.project(_push_origin)
	var normal_screen: Vector2 = preview.project(_push_origin + _push_normal * 0.5)
	var delta := normal_screen - centroid_screen
	var pixels_per_unit := delta.length() / 0.5
	var depth := 0.0
	if pixels_per_unit >= 8.0:
		depth = (screen_position - _push_anchor_screen).dot(delta.normalized()) / pixels_per_unit
	else:
		depth = (_push_anchor_screen.y - screen_position.y) / 100.0
	if _snap_toggle != null and _snap_toggle.button_pressed:
		var snap_step := maxf(0.001, _ground_grid_step)
		depth = roundf(depth / snap_step) * snap_step
	depth = _clamp_depth_to_bounds(_push_profile, _push_normal, depth)
	if absf(depth - _push_depth) < 0.001 and _push_valid:
		return
	_set_push_depth(depth, true)


func _set_push_depth(depth: float, update_spin: bool) -> void:
	depth = _clamp_depth_to_bounds(_push_profile, _push_normal, depth)
	_push_depth = depth
	if update_spin and _push_depth_spin != null:
		_updating_push_spin = true
		_push_depth_spin.value = depth
		_updating_push_spin = false
	if absf(depth) < 0.02:
		_push_valid = false
		if _push_preview_shown:
			_push_preview_shown = false
			_refresh_host()
		rebuild_overlay()
		refresh_ui()
		return
	if _build_candidate.is_null():
		_push_valid = false
		rebuild_overlay()
		refresh_ui()
		return
	var candidate = _build_candidate.call(_push_profile, _push_normal, depth, _push_slot, _push_holes)
	var ok := candidate is Dictionary and bool((candidate as Dictionary).get("ok", false))
	if not ok:
		_push_valid = false
		rebuild_overlay()
		refresh_ui()
		return
	_push_valid = true
	_push_preview_shown = true
	_display_candidate(candidate)
	rebuild_overlay()
	refresh_ui()


func _display_candidate(candidate: Dictionary) -> void:
	if preview == null:
		return
	preview.clear_content()
	_overlay_node = null
	var mesh = candidate.get("mesh", null)
	if mesh is Mesh and (mesh as Mesh).get_surface_count() > 0:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		var material = candidate.get("material", null)
		if material is Material:
			instance.material_override = material
		preview.get_content_root().add_child(instance)
	var extra = candidate.get("extra_nodes", [])
	if extra is Array:
		for node in extra:
			if node is Node:
				preview.get_content_root().add_child(node)
	rebuild_overlay()


func _pick_stroke_at(screen_position: Vector2) -> int:
	var strokes := _sketch_strokes()
	if strokes.is_empty() or preview == null:
		return -1
	var best := -1
	var best_dist := 10.0
	for i in strokes.size():
		var stroke_variant = strokes[i]
		if not (stroke_variant is Dictionary):
			continue
		var stroke: Dictionary = stroke_variant
		var a = stroke.get("a", null)
		var b = stroke.get("b", null)
		if not (a is Vector3) or not (b is Vector3):
			continue
		var pa: Vector2 = preview.project(a)
		var pb: Vector2 = preview.project(b)
		var closest := Geometry2D.get_closest_point_to_segment(screen_position, pa, pb)
		var dist := screen_position.distance_to(closest)
		if dist < best_dist:
			best_dist = dist
			best = i
	return best


func _on_preview_clicked(screen_position: Vector2) -> void:
	if _push_active:
		_commit_push()
		return
	if _get_faces.is_null():
		return
	if _tool == "select":
		var stroke_index := _pick_stroke_at(screen_position)
		if stroke_index >= 0 and not _select_stroke_callback.is_null():
			_select_stroke_callback.call(stroke_index)
			rebuild_overlay()
			refresh_ui()
			return
		if _selected_stroke_index() >= 0 and not _select_stroke_callback.is_null():
			_select_stroke_callback.call(-1)
		var hit_face := _pick_face_at(screen_position, true)
		if not _select_face_callback.is_null():
			_select_face_callback.call(hit_face)
		rebuild_overlay()
		refresh_ui()
		return
	if _tool == "pencil":
		_on_pencil_click(screen_position)
	elif _tool == "rectangle":
		_on_rectangle_click(screen_position)
	elif _tool == "circle":
		_on_circle_click(screen_position)
	elif _tool == "pushpull":
		var face_index := _pick_face_at(screen_position, true, true)
		if face_index < 0:
			return
		_start_push_on_face(face_index, screen_position)


func _on_preview_pointer_released(screen_position: Vector2) -> void:
	if _tool != "circle" or not _circle_drawing or not _circle_dragging:
		return
	_circle_dragging = false
	_update_circle_hover(screen_position)
	if not _finish_circle_profile(screen_position):
		refresh_ui()
		rebuild_overlay()


func _on_preview_pointer_moved(screen_position: Vector2) -> void:
	if preview == null:
		return
	if _push_active:
		_update_push_from_screen(screen_position)
		return
	if _tool == "pencil":
		var previous_valid := _hover_valid
		var previous_point := _hover_point
		var previous_face := _hover_face
		_update_pencil_hover(screen_position)
		if previous_valid != _hover_valid or previous_face != _hover_face or previous_point.distance_to(_hover_point) > 0.001:
			rebuild_overlay()
	elif _tool == "rectangle":
		var rect_prev_valid := _hover_valid
		var rect_prev_point := _hover_point
		var rect_prev_face := _hover_face
		_update_rectangle_hover(screen_position)
		if rect_prev_valid != _hover_valid or rect_prev_face != _hover_face or rect_prev_point.distance_to(_hover_point) > 0.001:
			rebuild_overlay()
			if _rectangle_drawing:
				refresh_ui()
	elif _tool == "circle":
		var circle_prev_valid := _hover_valid
		var circle_prev_point := _hover_point
		var circle_prev_face := _hover_face
		var circle_prev_radius := _circle_radius_preview
		var circle_prev_ring_valid := _circle_preview_valid
		_update_circle_hover(screen_position)
		if _circle_drawing and (_circle_radius_preview > 0.005 or screen_position.distance_to(_circle_press_screen) >= 6.0):
			_circle_dragging = true
		if circle_prev_valid != _hover_valid or circle_prev_face != _hover_face or circle_prev_point.distance_to(_hover_point) > 0.001 or absf(circle_prev_radius - _circle_radius_preview) > 0.0005 or circle_prev_ring_valid != _circle_preview_valid:
			rebuild_overlay()
			if _circle_drawing:
				refresh_ui()
	elif _tool == "pushpull":
		var previous_face := _hover_face
		_hover_valid = false
		_hover_face = _pick_face_at(screen_position, true, true)
		if previous_face != _hover_face:
			rebuild_overlay()


func _commit_push() -> void:
	if not _push_active:
		return
	if not _push_valid or absf(_push_depth) < 0.02:
		return
	if _commit_profile.is_null():
		return
	var error = _commit_profile.call(_push_profile, _push_normal, _push_depth, _push_slot, _push_holes)
	if error is String and str(error) != "":
		return
	_clear_push_state()
	_clear_pencil_state()
	_clear_rectangle_state()
	_clear_circle_state()
	_hover_valid = false
	_hover_face = -1
	_refresh_host()
	rebuild_overlay()
	refresh_ui()


func rebuild_overlay() -> void:
	if _overlay_node != null:
		if is_instance_valid(_overlay_node):
			_overlay_node.queue_free()
		_overlay_node = null
	if preview == null:
		return
	var root := preview.get_content_root()
	if root == null:
		return
	_overlay_node = Node3D.new()
	_overlay_node.name = "ToolOverlay"
	root.add_child(_overlay_node)
	if _ground_grid_visible:
		_add_ground_grid(_overlay_node)
	_add_sketch_overlay(_overlay_node)
	if _push_active:
		var normal := _push_normal.normalized()
		var outline_color := Color(1.0, 0.55, 0.2, 0.95) if _push_depth >= 0.0 else Color(1.0, 0.35, 0.35, 0.95)
		_add_polygon_outline(_overlay_node, _push_profile, normal, outline_color)
		for hole_variant in _push_holes:
			if hole_variant is PackedVector3Array:
				_add_polygon_outline(_overlay_node, hole_variant, normal, outline_color)
		if absf(_push_depth) > 0.005:
			var tip := _push_origin + normal * _push_depth
			var line_color := Color(0.35, 0.95, 0.6, 0.95) if _push_depth > 0.0 else Color(1.0, 0.4, 0.35, 0.95)
			_add_line_segment(_overlay_node, _push_origin + normal * 0.01, tip + normal * 0.01, line_color, true)
			_add_dot(_overlay_node, tip, 0.035, line_color, true)
		return
	if _tool == "select":
		var select_faces := _faces()
		var selected_face := _selected_face()
		if selected_face >= 0 and selected_face < select_faces.size():
			var selected_face_data: Dictionary = select_faces[selected_face]
			var selected_positions: PackedVector3Array = selected_face_data.get("positions", PackedVector3Array())
			var selected_normal: Vector3 = selected_face_data.get("normal", Vector3.UP)
			_add_face_highlight(_overlay_node, selected_face_data, Color(0.22, 0.74, 1.0, 0.34))
			_add_polygon_outline(_overlay_node, selected_positions, selected_normal, Color(0.45, 0.86, 1.0, 0.95))
			for hole_variant in selected_face_data.get("holes", []):
				if hole_variant is Dictionary:
					_add_polygon_outline(_overlay_node, (hole_variant as Dictionary).get("positions", PackedVector3Array()), selected_normal, Color(0.45, 0.86, 1.0, 0.95))
			_add_face_vertex_numbers(_overlay_node, _face_all_positions(selected_face_data), selected_normal, _selected_vertex(), selected_face_data.get("loop_sizes", PackedInt32Array()))
		return
	if _tool == "pencil":
		var faces := _faces()
		var target_face := _pencil_face if (_pencil_drawing and _pencil_locked) else _hover_face
		if target_face >= 0 and target_face < faces.size():
			_add_face_highlight(_overlay_node, faces[target_face], Color(0.22, 0.74, 1.0, 0.28))
		if _hover_valid:
			_add_dot(_overlay_node, _hover_point, 0.035, Color(0.85, 0.98, 1.0, 0.95))
		if _sketch_stroke_mode():
			if _pencil_drawing and not _pencil_points.is_empty():
				var last_point: Vector3 = _pencil_points[_pencil_points.size() - 1]
				var offset := _pencil_plane_normal.normalized() * 0.01
				_add_dot(_overlay_node, last_point + offset, 0.03, Color(1.0, 0.85, 0.35, 0.95))
				if _hover_valid:
					_add_line_segment(_overlay_node, last_point + offset, _hover_point + offset, Color(0.62, 0.95, 1.0, 0.95))
		elif not _pencil_points.is_empty():
			_add_pencil_points_and_lines(_overlay_node)
	elif _tool == "rectangle":
		var rect_faces := _faces()
		var rect_target := _rectangle_face if _rectangle_drawing else _hover_face
		if rect_target >= 0 and rect_target < rect_faces.size():
			_add_face_highlight(_overlay_node, rect_faces[rect_target], Color(0.22, 0.74, 1.0, 0.28))
		if _rectangle_drawing:
			var rect_points := _current_rectangle_profile()
			if rect_points.size() == 4:
				var rect_ok := _profile_points_valid(rect_points, _rectangle_face, _rectangle_plane_origin)
				var rect_color := Color(0.55, 0.95, 1.0, 1.0) if rect_ok else Color(1.0, 0.4, 0.35, 1.0)
				_add_polygon_fill(_overlay_node, rect_points, _rectangle_plane_normal, Color(0.25, 0.8, 1.0, 0.14) if rect_ok else Color(1.0, 0.35, 0.3, 0.2))
				_add_polygon_outline(_overlay_node, rect_points, _rectangle_plane_normal, rect_color)
				_add_dot(_overlay_node, _rectangle_first, 0.03, Color(0.55, 0.95, 1.0))
				_add_line_segment(_overlay_node, _rectangle_first + _rectangle_plane_normal.normalized() * 0.008, _hover_point + _rectangle_plane_normal.normalized() * 0.008, rect_color)
		if _hover_valid:
			_add_dot(_overlay_node, _hover_point, 0.035, Color(0.85, 0.98, 1.0, 0.95))
	elif _tool == "circle":
		var circle_faces := _faces()
		var circle_target := _circle_face if _circle_drawing else _hover_face
		if circle_target >= 0 and circle_target < circle_faces.size():
			_add_face_highlight(_overlay_node, circle_faces[circle_target], Color(0.22, 0.74, 1.0, 0.28))
		if _circle_drawing and _hover_valid and _circle_radius_preview > 0.005:
			var ring := _circle_profile_points(_circle_center, _circle_plane_normal, _circle_radius_preview, _circle_sides_active)
			if ring.size() >= 3:
				var circle_color := Color(0.55, 0.95, 1.0, 1.0) if _circle_preview_valid else Color(1.0, 0.4, 0.35, 1.0)
				var circle_normal := _circle_plane_normal.normalized()
				_add_polygon_fill(_overlay_node, ring, circle_normal, Color(0.25, 0.8, 1.0, 0.14) if _circle_preview_valid else Color(1.0, 0.35, 0.3, 0.2))
				_add_polygon_outline(_overlay_node, ring, circle_normal, circle_color)
				_add_line_segment(_overlay_node, _circle_center + circle_normal * 0.008, _hover_point + circle_normal * 0.008, circle_color)
				_add_dot(_overlay_node, _circle_center, 0.03, Color(0.55, 0.95, 1.0))
		if _hover_valid:
			_add_dot(_overlay_node, _hover_point, 0.035, Color(0.85, 0.98, 1.0, 0.95))
	elif _tool == "pushpull" and _hover_face >= 0:
		var push_faces := _combined_faces()
		if _hover_face < push_faces.size():
			_add_face_highlight(_overlay_node, push_faces[_hover_face], Color(1.0, 0.62, 0.22, 0.30))


func _add_sketch_overlay(parent: Node3D) -> void:
	var sketch_faces := _sketch_faces()
	for i in sketch_faces.size():
		var face_variant = sketch_faces[i]
		if not (face_variant is Dictionary):
			continue
		var face: Dictionary = face_variant
		var positions = face.get("positions", PackedVector3Array())
		var normal: Vector3 = face.get("normal", Vector3.UP)
		if positions.size() >= 3:
			var hue := fmod(0.56 + float(i) * 0.13, 1.0)
			_add_polygon_fill(parent, positions, normal, Color.from_hsv(hue, 0.55, 1.0, 0.20))
			_add_polygon_outline(parent, positions, normal, Color.from_hsv(hue, 0.42, 1.0, 0.95))
	var strokes := _sketch_strokes()
	var selected := _selected_stroke_index()
	for i in strokes.size():
		var stroke_variant = strokes[i]
		if not (stroke_variant is Dictionary):
			continue
		var stroke: Dictionary = stroke_variant
		var a = stroke.get("a", null)
		var b = stroke.get("b", null)
		if not (a is Vector3) or not (b is Vector3):
			continue
		var normal: Vector3 = stroke.get("plane_normal", Vector3.UP)
		var offset := normal.normalized() * 0.006
		var is_selected := i == selected
		var color := Color(1.0, 0.78, 0.25, 1.0) if is_selected else Color(0.82, 0.93, 1.0, 0.95)
		_add_line_segment(parent, (a as Vector3) + offset, (b as Vector3) + offset, color, is_selected)
		if is_selected:
			_add_dot(parent, (a as Vector3) + offset, 0.028, color, false)
			_add_dot(parent, (b as Vector3) + offset, 0.028, color, false)


func _overlay_material(color: Color, over_depth: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = over_depth
	if color.a < 0.999:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _face_all_positions(face: Dictionary) -> PackedVector3Array:
	var provided = face.get("all_positions", null)
	if provided is PackedVector3Array:
		return provided as PackedVector3Array
	var outer: PackedVector3Array = face.get("positions", PackedVector3Array())
	var holes: Array = face.get("holes", [])
	if holes.is_empty():
		return outer
	var combined := PackedVector3Array()
	combined.append_array(outer)
	for hole_variant in holes:
		if hole_variant is Dictionary:
			var hole_positions = (hole_variant as Dictionary).get("positions", PackedVector3Array())
			if hole_positions is PackedVector3Array:
				combined.append_array(hole_positions)
	return combined


func _face_triangle_indices(face: Dictionary, positions: PackedVector3Array) -> PackedInt32Array:
	var provided = face.get("triangles", null)
	if provided is PackedInt32Array:
		var packed := provided as PackedInt32Array
		if not packed.is_empty() and packed.size() % 3 == 0:
			var valid := true
			for index in packed:
				if index < 0 or index >= positions.size():
					valid = false
					break
			if valid:
				return packed
	var fallback := PackedInt32Array()
	if positions.size() <= 4:
		for i in range(1, positions.size() - 1):
			fallback.append(0)
			fallback.append(i)
			fallback.append(i + 1)
		return fallback
	var normal: Vector3 = face.get("normal", Vector3.UP)
	var abs_normal := normal.abs()
	var poly := PackedVector2Array()
	for point in positions:
		if abs_normal.y >= abs_normal.x and abs_normal.y >= abs_normal.z:
			poly.append(Vector2(point.x, point.z))
		elif abs_normal.x >= abs_normal.z:
			poly.append(Vector2(point.y, point.z))
		else:
			poly.append(Vector2(point.x, point.y))
	var triangulated := Geometry2D.triangulate_polygon(poly)
	if not triangulated.is_empty():
		return triangulated
	for i in range(1, positions.size() - 1):
		fallback.append(0)
		fallback.append(i)
		fallback.append(i + 1)
	return fallback


func _add_polygon_fill(parent: Node3D, points, normal: Vector3, color: Color) -> void:
	if points.size() < 3:
		return
	var n := normal.normalized()
	var abs_n := n.abs()
	var flat := PackedVector2Array()
	for p in points:
		var point: Vector3 = p
		if abs_n.y >= abs_n.x and abs_n.y >= abs_n.z:
			flat.append(Vector2(point.x, point.z))
		elif abs_n.x >= abs_n.z:
			flat.append(Vector2(point.y, point.z))
		else:
			flat.append(Vector2(point.x, point.y))
	var tris := Geometry2D.triangulate_polygon(flat)
	if tris.is_empty():
		return
	var vertices := PackedVector3Array()
	for p in points:
		vertices.append((p as Vector3) + n * 0.004)
	var indices := PackedInt32Array()
	for t in range(0, tris.size(), 3):
		indices.append(tris[t])
		indices.append(tris[t + 2])
		indices.append(tris[t + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _overlay_material(color))
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)


func _add_face_highlight(parent: Node3D, face: Dictionary, color: Color) -> void:
	var positions: PackedVector3Array = _face_all_positions(face)
	if positions.size() < 3:
		return
	var normal: Vector3 = face.get("normal", Vector3.UP)
	normal = normal.normalized()
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in positions.size():
		vertices.append(positions[i] + normal * 0.004)
	var triangles := _face_triangle_indices(face, positions)
	for t in range(0, triangles.size(), 3):
		indices.append(triangles[t])
		indices.append(triangles[t + 2])
		indices.append(triangles[t + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _overlay_material(color))
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)


func _add_polygon_outline(parent: Node3D, points, normal: Vector3, color: Color) -> void:
	if points.size() < 2:
		return
	var offset := normal * 0.006
	var segments := PackedVector3Array()
	for i in points.size():
		segments.append(points[i] + offset)
		segments.append(points[(i + 1) % points.size()] + offset)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = segments
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.surface_set_material(0, _overlay_material(color))
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)


func _add_line_segment(parent: Node3D, from: Vector3, to: Vector3, color: Color, over_depth: bool = false) -> void:
	var segments := PackedVector3Array([from, to])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = segments
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.surface_set_material(0, _overlay_material(color, over_depth))
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)


func _add_dot(parent: Node3D, point: Vector3, radius: float, color: Color, over_depth: bool = false) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _overlay_material(color, over_depth)
	instance.position = point
	parent.add_child(instance)


func _add_face_vertex_numbers(parent: Node3D, positions: PackedVector3Array, normal: Vector3, selected_vertex: int, loop_sizes: PackedInt32Array = PackedInt32Array()) -> void:
	if positions.size() < 3:
		return
	var ranges: Array = []
	var loops_valid := not loop_sizes.is_empty()
	var total := 0
	if loops_valid:
		for size in loop_sizes:
			if size < 3:
				loops_valid = false
				break
			total += size
		if loops_valid and total == positions.size():
			var start_index := 0
			for size in loop_sizes:
				ranges.append(Vector2i(start_index, size))
				start_index += size
		else:
			loops_valid = false
	if not loops_valid:
		ranges = [Vector2i(0, positions.size())]
	var n := normal.normalized()
	for range_index in ranges.size():
		var range_value: Vector2i = ranges[range_index]
		var loop_centroid := Vector3.ZERO
		for k in range_value.y:
			loop_centroid += positions[range_value.x + k]
		loop_centroid /= float(range_value.y)
		for k in range_value.y:
			var i := range_value.x + k
			var point: Vector3 = positions[i]
			var selected := i == selected_vertex
			var color := Color("#FDE68A") if selected else Color("#7DD3FC")
			_add_dot(parent, point + n * 0.015, 0.045 if selected else 0.032, color, false)
			var outward := point - loop_centroid
			outward -= n * outward.dot(n)
			if outward.length() > 1.0e-4:
				outward = outward.normalized() * (0.055 if range_index > 0 else 0.095)
			else:
				outward = Vector3.ZERO
			if range_index > 0:
				# Hole vertices: place labels on the hole side (toward the hole center) so they
				# never collide with the outer loop numbers.
				if outward.length() > 1.0e-4:
					outward = -outward.normalized() * 0.075
			var label := Label3D.new()
			label.text = str(i + 1)
			label.position = point + n * 0.05 + outward
			label.pixel_size = 0.0027 if range_index > 0 else 0.003
			label.font_size = 46
			label.outline_size = 12
			label.modulate = Color("#FDE68A") if selected else Color("#EAF6FF")
			label.outline_modulate = Color(0.03, 0.06, 0.11, 0.98)
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = false
			label.shaded = false
			label.double_sided = true
			label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			label.render_priority = 10
			parent.add_child(label)


func _grid_line_level(value: float) -> int:
	if absf(value / _ground_grid_bold_step - roundf(value / _ground_grid_bold_step)) < 1.0e-4:
		return 2
	if absf(value / _ground_grid_medium_step - roundf(value / _ground_grid_medium_step)) < 1.0e-4:
		return 1
	return 0


func _append_grid_line_quad(verts: Array, indices: Array, a: Vector3, b: Vector3, width: float) -> void:
	var dir := b - a
	if dir.length_squared() < 1.0e-8:
		return
	dir = dir.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x) * (width * 0.5)
	var base: int = verts.size()
	verts.append(a - side)
	verts.append(a + side)
	verts.append(b + side)
	verts.append(b - side)
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 3)


func _grid_overlay_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GridOverlayShader
	material.set_shader_parameter("grid_color", color)
	if preview != null and preview.camera != null:
		material.set_shader_parameter("occluder_depth_limit", maxf(1.0, preview.camera.far * 0.5))
	return material


func _build_ground_grid_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var step := maxf(0.001, _ground_grid_step)
	var half := _ground_grid_extent + _ground_grid_overflow
	if half <= 0.0:
		return mesh
	var center := _ground_grid_center
	var min_x := center.x - half
	var max_x := center.x + half
	var min_z := center.z - half
	var max_z := center.z + half
	var y := center.y + 0.003
	var widths := [0.0035, 0.008, 0.013]
	var colors := [Color(0.32, 0.56, 0.86, 0.20), Color(0.42, 0.72, 0.98, 0.44), Color(0.68, 0.88, 1.0, 0.82)]
	var verts := [[], [], []]
	var indices := [[], [], []]
	var eps := 1.0e-4
	var start_x := int(ceil((min_x - eps) / step))
	var end_x := int(floor((max_x + eps) / step))
	for i in range(start_x, end_x + 1):
		var coord := float(i) * step
		if coord <= min_x + eps or coord >= max_x - eps:
			continue
		var level := _grid_line_level(coord)
		_append_grid_line_quad(verts[level], indices[level], Vector3(coord, y, min_z), Vector3(coord, y, max_z), float(widths[level]))
	var start_z := int(ceil((min_z - eps) / step))
	var end_z := int(floor((max_z + eps) / step))
	for i in range(start_z, end_z + 1):
		var coord := float(i) * step
		if coord <= min_z + eps or coord >= max_z - eps:
			continue
		var level := _grid_line_level(coord)
		_append_grid_line_quad(verts[level], indices[level], Vector3(min_x, y, coord), Vector3(max_x, y, coord), float(widths[level]))
	for level in 3:
		if (indices[level] as Array).is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(verts[level])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices[level])
		var surface := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var color: Color = colors[level]
		mesh.surface_set_material(surface, _grid_overlay_material(color))
	return mesh


func _add_ground_grid(parent: Node3D) -> void:
	if _grid_mesh == null or _grid_mesh_dirty:
		_grid_mesh = _build_ground_grid_mesh()
		_grid_mesh_dirty = false
	if _grid_mesh == null or _grid_mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.name = "GroundGrid"
	instance.mesh = _grid_mesh
	parent.add_child(instance)

func _add_pencil_points_and_lines(parent: Node3D) -> void:
	var normal_offset := _pencil_plane_normal.normalized() * 0.006
	for point in _pencil_points:
		_add_dot(parent, point, 0.03, Color(0.35, 0.92, 1.0))
	if _pencil_points.size() >= 2:
		var segments := PackedVector3Array()
		for i in range(_pencil_points.size() - 1):
			segments.append(_pencil_points[i] + normal_offset)
			segments.append(_pencil_points[i + 1] + normal_offset)
		var line_arrays: Array = []
		line_arrays.resize(Mesh.ARRAY_MAX)
		line_arrays[Mesh.ARRAY_VERTEX] = segments
		var line_mesh := ArrayMesh.new()
		line_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, line_arrays)
		line_mesh.surface_set_material(0, _overlay_material(Color(0.35, 0.92, 1.0, 0.95)))
		var line_instance := MeshInstance3D.new()
		line_instance.mesh = line_mesh
		parent.add_child(line_instance)
	if _hover_valid:
		var hover := PackedVector3Array()
		hover.append(_pencil_points[_pencil_points.size() - 1] + normal_offset)
		hover.append(_hover_point + normal_offset)
		var hover_arrays: Array = []
		hover_arrays.resize(Mesh.ARRAY_MAX)
		hover_arrays[Mesh.ARRAY_VERTEX] = hover
		var hover_mesh := ArrayMesh.new()
		hover_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, hover_arrays)
		hover_mesh.surface_set_material(0, _overlay_material(Color(1.0, 0.78, 0.25, 0.85)))
		var hover_instance := MeshInstance3D.new()
		hover_instance.mesh = hover_mesh
		parent.add_child(hover_instance)
