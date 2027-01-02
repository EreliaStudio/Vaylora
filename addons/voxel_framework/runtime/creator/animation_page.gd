extends Control
## In-game Animation editor: Sparkle-style step/keyframe animations (rotation at joints,
## translation and scale on elements) with timeline preview.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const DocumentBar = preload("res://addons/voxel_framework/runtime/creator/document_bar.gd")


## Dope sheet drawn under the playback bar: one lane per articulation/track with a dot for
## every keyframe of that articulation, plus a movable time cursor. Clicking a dot selects
## the matching track/key in the inspector; clicking elsewhere on a lane scrubs time.
class AnimationDopeSheet extends Control:
	const ROW_HEIGHT := 21.0
	const RULER_HEIGHT := 20.0
	const LABEL_WIDTH := 148.0
	const RIGHT_PAD := 10.0
	const TOP_PAD := 2.0
	const BOTTOM_PAD := 4.0

	signal key_selected(track_index: int, key_index: int)
	signal key_time_dragged(track_index: int, key_index: int, time: float)
	signal lane_clicked(track_index: int, time: float)
	signal key_time_drag_finished(track_index: int, key_index: int)
	signal time_scrubbed(time: float)

	var page = null
	var _drag_track := -1
	var _drag_key := -1
	var _drag_offset_x := 0.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func is_dragging_key() -> bool:
		return _drag_track >= 0 and _drag_key >= 0

	func _tracks_list() -> Array:
		if page == null:
			return []
		var tracks = page._tracks()
		return tracks if tracks is Array else []

	func lane_count() -> int:
		return _tracks_list().size()

	func _px_per_sec() -> float:
		if page == null:
			return 256.0
		return page._pixels_per_second()

	func _view_start() -> float:
		if page == null:
			return 0.0
		return float(page._timeline_view_start)

	func _visible_span() -> float:
		return maxf(20.0, size.x - LABEL_WIDTH - RIGHT_PAD) / _px_per_sec()

	func required_height() -> float:
		return TOP_PAD + RULER_HEIGHT + float(maxi(1, lane_count())) * ROW_HEIGHT + BOTTOM_PAD

	func lane_rect(index: int) -> Rect2:
		return Rect2(0.0, TOP_PAD + RULER_HEIGHT + float(index) * ROW_HEIGHT, size.x, ROW_HEIGHT)

	func lane_center_y(index: int) -> float:
		return TOP_PAD + RULER_HEIGHT + (float(index) + 0.5) * ROW_HEIGHT

	func time_to_x(time: float) -> float:
		return LABEL_WIDTH + (time - _view_start()) * _px_per_sec()

	func x_to_time(x: float) -> float:
		return _view_start() + (x - LABEL_WIDTH) / _px_per_sec()

	func key_dot_position(track_index: int, key_index: int) -> Vector2:
		var tracks := _tracks_list()
		if track_index < 0 or track_index >= tracks.size():
			return Vector2.ZERO
		var keys: Array = (tracks[track_index] as Dictionary).get("keys", [])
		if key_index < 0 or key_index >= keys.size():
			return Vector2.ZERO
		return Vector2(time_to_x(float((keys[key_index] as Dictionary).get("time", 0.0))), lane_center_y(track_index))

	func key_at(pos: Vector2) -> Vector2i:
		var tracks := _tracks_list()
		var view_start := _view_start()
		var view_end := view_start + _visible_span()
		for track_index in tracks.size():
			var keys: Array = (tracks[track_index] as Dictionary).get("keys", [])
			for key_index in keys.size():
				if pos.distance_to(key_dot_position(track_index, key_index)) <= 9.0:
					return Vector2i(track_index, key_index)
		return Vector2i(-1, -1)

	func _channel_color(track: Dictionary) -> Color:
		match str(track.get("target", "rotation")):
			"translation":
				return Color("#FBBF24")
			"scale":
				return Color("#34D399")
			_:
				return Color("#38BDF8")

	func _short_label(track: Dictionary) -> String:
		var target := str(track.get("target", "rotation"))
		if target == "rotation":
			return "%s :: %s" % [str(track.get("node", "")), str(track.get("slot", ""))]
		return "%s · %s" % [target, str(track.get("node", ""))]

	func _get_tooltip(at_position: Vector2) -> String:
		var hit := key_at(at_position)
		if hit.x >= 0:
			var track: Dictionary = _tracks_list()[hit.x]
			var keys: Array = track.get("keys", [])
			var key: Dictionary = keys[hit.y]
			var value: Vector3 = VoxelContentPack.v3(key.get("value", [0, 0, 0]))
			return "%s — clé %d · t=%.2f s · (%.2f, %.2f, %.2f) · %s" % [
				_short_label(track), hit.y + 1, float(key.get("time", 0.0)),
				value.x, value.y, value.z, str(key.get("interpolation", "linear")),
			]
		if at_position.x >= LABEL_WIDTH and at_position.y >= TOP_PAD:
			return "Cliquez une ligne pour créer/sélectionner une clé à cet instant · glissez un point pour changer son temps (Maj : pas fin) · molette : défiler."
		return ""

	func _gui_input(event: InputEvent) -> void:
		if page == null:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_RIGHT):
				page._pan_timeline(4.0 if mb.shift_pressed else 1.0)
				accept_event()
				return
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_LEFT):
				page._pan_timeline(-(4.0 if mb.shift_pressed else 1.0))
				accept_event()
				return
			if mb.button_index != MOUSE_BUTTON_LEFT:
				return
			if not mb.pressed:
				if _drag_track >= 0 and _drag_key >= 0:
					var finished_track := _drag_track
					var finished_key := _drag_key
					_drag_track = -1
					_drag_key = -1
					key_time_drag_finished.emit(finished_track, finished_key)
					accept_event()
				return
			var hit := key_at(mb.position)
			if hit.x >= 0:
				_drag_track = hit.x
				_drag_key = hit.y
				var tracks := _tracks_list()
				var keys: Array = (tracks[hit.x] as Dictionary).get("keys", [])
				var key_time := float((keys[hit.y] as Dictionary).get("time", 0.0)) if hit.y < keys.size() else 0.0
				_drag_offset_x = mb.position.x - time_to_x(key_time)
				key_selected.emit(hit.x, hit.y)
				accept_event()
				return
			if mb.position.x >= LABEL_WIDTH and mb.position.y >= TOP_PAD + RULER_HEIGHT * 0.5:
				var snapped: float = page._snap_time(maxf(0.0, x_to_time(mb.position.x)), mb.shift_pressed)
				var lanes_top := TOP_PAD + RULER_HEIGHT
				var lanes_bottom := lanes_top + float(maxi(1, _tracks_list().size())) * ROW_HEIGHT
				if mb.position.y >= lanes_top and mb.position.y < lanes_bottom:
					var lane_index := int((mb.position.y - lanes_top) / ROW_HEIGHT)
					if lane_index >= 0 and lane_index < _tracks_list().size():
						lane_clicked.emit(lane_index, snapped)
						accept_event()
						return
				time_scrubbed.emit(snapped)
				accept_event()
			return
		if event is InputEventMouseMotion and _drag_track >= 0 and _drag_key >= 0:
			var mm := event as InputEventMouseMotion
			var raw_time := x_to_time(mm.position.x - _drag_offset_x)
			var snapped_time: float = page._snap_time(maxf(0.0, raw_time), mm.shift_pressed)
			key_time_dragged.emit(_drag_track, _drag_key, snapped_time)
			accept_event()

	func _draw() -> void:
		var font: Font = get_theme_font("font", "Label")
		var width := size.x
		var tracks := _tracks_list()
		var view_start := _view_start()
		var view_end := view_start + _visible_span()
		var step: float = maxf(0.01, page._step_duration())
		var frame: float = maxf(0.001, page._frame_duration())
		var px_sec := _px_per_sec()
		draw_rect(Rect2(0.0, 0.0, width, size.y), Color("#0B1423"), true)
		var x0 := LABEL_WIDTH
		var x1 := maxf(x0 + 20.0, width - RIGHT_PAD)
		var lanes_top := TOP_PAD + RULER_HEIGHT
		var lanes_bottom := lanes_top + float(maxi(1, tracks.size())) * ROW_HEIGHT
		var selected_track: int = int(page._selected_track)
		var selected_key: int = int(page._selected_key)
		for track_index in tracks.size():
			var y0 := lanes_top + float(track_index) * ROW_HEIGHT
			var bg := Color(0.07, 0.13, 0.22, 0.55) if track_index % 2 == 0 else Color(0.0, 0.0, 0.0, 0.0)
			if track_index == selected_track:
				bg = Color(0.22, 0.74, 0.97, 0.12)
			draw_rect(Rect2(0.0, y0, width, ROW_HEIGHT), bg, true)
		# Fine frame grid then major step columns.
		if frame < step - 0.0001 and frame * px_sec >= 4.0:
			var first_frame := int(floor(view_start / frame))
			var last_frame := int(ceil(view_end / frame))
			var frame_guard := 0
			while first_frame <= last_frame and frame_guard < 6000:
				frame_guard += 1
				var ft := float(first_frame) * frame
				first_frame += 1
				if ft < view_start - 0.0001:
					continue
				var near_step := absf(ft / step - round(ft / step)) * step < frame * 0.25
				if near_step:
					continue
				var fx := time_to_x(ft)
				if fx < x0 or fx > x1:
					continue
				draw_line(Vector2(fx, lanes_top), Vector2(fx, lanes_bottom), Color(0.12, 0.19, 0.29, 0.55), 1.0)
		var first_step := int(floor(view_start / step))
		var last_step := int(ceil(view_end / step))
		var step_guard := 0
		while first_step <= last_step and step_guard < 4000:
			step_guard += 1
			var time_value := float(first_step) * step
			first_step += 1
			if time_value < -0.0001:
				continue
			var x := time_to_x(time_value)
			if x < x0 - 0.5 or x > x1 + 0.5:
				continue
			draw_line(Vector2(x, lanes_top), Vector2(x, lanes_bottom), Color(0.20, 0.30, 0.44, 0.9), 1.0)
			var label := "%.2f s" % time_value
			var text_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			var text_x := x + 3.0
			if text_x + text_w > width - 2.0:
				text_x = x - text_w - 3.0
			if text_x >= LABEL_WIDTH:
				draw_string(font, Vector2(text_x, TOP_PAD + 11.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7B93B4"))
		draw_line(Vector2(0.0, lanes_top - 1.0), Vector2(width, lanes_top - 1.0), Color("#1E2D45"), 1.0)
		if tracks.is_empty():
			draw_string(font, Vector2(LABEL_WIDTH, lanes_top + 24.0), "Aucune articulation dans cette animation.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#7389A8"))
		for track_index in tracks.size():
			var track: Dictionary = tracks[track_index]
			var y0 := lanes_top + float(track_index) * ROW_HEIGHT
			var cy := y0 + ROW_HEIGHT * 0.5
			var channel := _channel_color(track)
			draw_rect(Rect2(0.0, y0 + 2.0, 3.0, ROW_HEIGHT - 4.0), channel, true)
			var text_color := Color("#EAF1FC") if track_index == selected_track else Color("#A9BCD8")
			draw_string(font, Vector2(9.0, cy + 4.0), _short_label(track), HORIZONTAL_ALIGNMENT_LEFT, LABEL_WIDTH - 14.0, 11, text_color)
			draw_line(Vector2(x0, cy), Vector2(x1, cy), Color("#223652"), 1.5)
			var keys: Array = track.get("keys", [])
			for key_index in keys.size():
				var key: Dictionary = keys[key_index]
				var key_time := float(key.get("time", 0.0))
				if key_time < view_start - 0.05 or key_time > view_end + 0.05:
					continue
				var kx := time_to_x(key_time)
				if kx < x0 - 9.0 or kx > x1 + 9.0:
					continue
				var kp := Vector2(kx, cy)
				var is_selected := track_index == selected_track and key_index == selected_key
				if is_selected:
					draw_arc(kp, 8.5, 0.0, TAU, 24, Color("#FDE68A"), 2.0, true)
				draw_circle(kp, 6.0, Color("#07101E"))
				draw_circle(kp, 4.0, Color("#FFFFFF") if is_selected else channel)
			draw_line(Vector2(0.0, y0 + ROW_HEIGHT), Vector2(width, y0 + ROW_HEIGHT), Color(0.1, 0.16, 0.26, 0.6), 1.0)
		var playhead_time := float(page._preview_time)
		if playhead_time >= view_start - 0.05 and playhead_time <= view_end + 0.05:
			var playhead_x := time_to_x(playhead_time)
			draw_line(Vector2(playhead_x, lanes_top), Vector2(playhead_x, lanes_bottom), Color("#38BDF8"), 1.5)
			draw_colored_polygon(PackedVector2Array([
				Vector2(playhead_x - 4.0, lanes_top - 6.0),
				Vector2(playhead_x + 4.0, lanes_top - 6.0),
				Vector2(playhead_x, lanes_top),
			]), Color("#38BDF8"))
		draw_rect(Rect2(0.5, 0.5, width - 1.0, size.y - 1.0), Color("#1E2D45"), false, 1.0)
const INTERPOLATIONS := ["linear", "quadratic", "cubic", "logarithmic", "step"]
const TARGETS := [{"id": "rotation", "label": "Rotation (joint)"}, {"id": "translation", "label": "Translation (nœud)"}, {"id": "scale", "label": "Échelle (nœud)"}]
const GIZMO_AXIS_COLORS := [Color("#F87171"), Color("#34D399"), Color("#38BDF8")]
const GIZMO_AXIS_LENGTH := 0.92
const GIZMO_RING_RADIUS := 0.86
const DEFAULT_FRAME_DURATION := 0.05
const DEFAULT_STEP_DURATION := 0.25
const DOPE_PIXELS_PER_STEP := 64.0

var pack: VoxelContentPack
var creator = null

var _built := false
var _document_bar
var _preview: VoxelPreviewStage
var _instance: VoxelModelInstance
var _name_edit: LineEdit
var _model_select: OptionButton
var _duration_label: Label
var _frame_spin: SpinBox
var _step_spin: SpinBox
var _loop_check: CheckBox
var _info_label: Label
var _validation_label: Label
var _message_label: Label
var _delete_button: Button
var _tracks_list: VBoxContainer
var _track_target: OptionButton
var _track_target_select: OptionButton
var _add_track_button: Button
var _track_summary: Label
var _track_props: VBoxContainer
var _delete_track_button: Button
var _keys_list: VBoxContainer
var _key_props: VBoxContainer
var _add_key_button: Button
var _add_pose_key_button: Button
var _delete_key_button: Button
var _key_summary: Label
var _timeline: HSlider
var _time_label: Label
var _play_button: Button
var _stop_button: Button
var _dope_sheet: AnimationDopeSheet
var _dope_scrollbar: HScrollBar
var _timeline_view_start := 0.0
var _timeline_extent := 0.0
var _updating_timeline_scroll := false
var _gizmo_hint: Label
var _key_value_spins: Array[SpinBox] = []
var _key_time_spin: SpinBox
var _gizmo_root: Node3D
var _gizmo_groups: Dictionary = {}
var _gizmo_materials: Dictionary = {}
var _gizmo_mode := ""
var _gizmo_hover_axis := -1
var _gizmo_active_axis := -1
var _gizmo_pivot_world := Vector3.ZERO
var _gizmo_basis_world := Basis.IDENTITY
var _gizmo_scale := 1.0
var _gizmo_drag: Dictionary = {"active": false}

var _selected_id := ""
var _selected_track := -1
var _selected_key := -1
var _preview_time := 0.0
var _playing := false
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
	if _selected_id != "" and pack.anim_defs.has(_selected_id):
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


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _playing and _instance != null and _instance.current_animation != null:
		_preview_time = _instance.animation_time
		_update_timeline_widgets()


func _sorted_ids() -> Array:
	var ids: Array = pack.anim_defs.keys()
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

	# ---- Center ----
	var center_panel := Ui.panel("InspectorPanel")
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center_panel)
	var center_box := Ui.vbox(0)
	center_panel.add_child(center_box)
	_document_bar = DocumentBar.new()
	center_box.add_child(_document_bar)
	_document_bar.setup(
		"Ouvrir une animation",
		Callable(self, "_open_menu_items"),
		Callable(self, "_current_id"),
		[
			{"id": "new", "icon": "new", "tooltip": "Nouvelle animation", "callback": Callable(self, "_on_new")},
			{"id": "duplicate", "icon": "duplicate", "tooltip": "Dupliquer l'animation", "callback": Callable(self, "_on_duplicate")},
			{"id": "delete", "icon": "delete", "tooltip": "Supprimer l'animation", "danger": true, "callback": Callable(self, "_on_delete")},
			{"id": "open_model", "icon": "model", "tooltip": "Ouvrir l'éditeur Modèle", "callback": Callable(self, "_open_model_editor")},
		],
		"Aucune animation")
	_document_bar.open_requested.connect(func(anim_id: String): _select(anim_id, true))
	_delete_button = _document_bar.get_button("delete")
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
	var hint_top := Ui.label("APERÇU DE L'ANIMATION", "SectionLabel")
	hint_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_top.position = Vector2(14, 10)
	preview_wrap.add_child(hint_top)
	var hint := Ui.muted("Clic droit : orbiter  ·  Molette : zoom  ·  Gizmo : clic gauche pour manipuler la clé")
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(14, 34)
	preview_wrap.add_child(hint)
	_gizmo_hint = Ui.label("", "CalloutLabel")
	_gizmo_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gizmo_hint.position = Vector2(14, 56)
	preview_wrap.add_child(_gizmo_hint)
	var bar := Ui.panel("PageBar")
	bar.custom_minimum_size.y = 46
	center_box.add_child(bar)
	var bar_row := Ui.hbox(8)
	bar.add_child(bar_row)
	_play_button = Ui.button("Lire", true)
	_play_button.pressed.connect(_on_play)
	bar_row.add_child(_play_button)
	_stop_button = Ui.button("Stop")
	_stop_button.pressed.connect(_on_stop)
	bar_row.add_child(_stop_button)
	_timeline = HSlider.new()
	_timeline.min_value = 0.0
	_timeline.max_value = 1.0
	_timeline.step = 0.001
	_timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.focus_mode = Control.FOCUS_NONE
	_timeline.value_changed.connect(_on_timeline_changed)
	bar_row.add_child(_timeline)
	_time_label = Ui.muted("0.00 s")
	_time_label.custom_minimum_size.x = 92
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar_row.add_child(_time_label)

	# Dope sheet under the timeline bar: one lane per articulation, one dot per keyframe.
	var dope_panel := PanelContainer.new()
	dope_panel.custom_minimum_size.y = 212
	var dope_style := StyleBoxFlat.new()
	dope_style.bg_color = Color("#0B1423")
	dope_style.border_color = Color("#1E2D45")
	dope_style.border_width_top = 1
	dope_style.content_margin_left = 10.0
	dope_style.content_margin_right = 10.0
	dope_style.content_margin_top = 7.0
	dope_style.content_margin_bottom = 8.0
	dope_panel.add_theme_stylebox_override("panel", dope_style)
	center_box.add_child(dope_panel)
	var dope_box := Ui.vbox(4)
	dope_panel.add_child(dope_box)
	var dope_header := Ui.hbox(8)
	dope_header.add_child(Ui.section("ARTICULATIONS"))
	var dope_hint := Ui.muted("Clic ligne : créer une clé · glisser un point : temps · molette : défiler")
	dope_hint.tooltip_text = "Maj : pas fin (frame) · glisser un point change son temps · molette : défiler la timeline"
	dope_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dope_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dope_hint.clip_text = true
	dope_header.add_child(dope_hint)
	dope_box.add_child(dope_header)
	var dope_scroll := ScrollContainer.new()
	dope_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dope_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	dope_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dope_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dope_box.add_child(dope_scroll)
	_dope_sheet = AnimationDopeSheet.new()
	_dope_sheet.page = self
	_dope_sheet.key_selected.connect(_on_dope_key_selected)
	_dope_sheet.key_time_dragged.connect(_on_dope_key_time_dragged)
	_dope_sheet.lane_clicked.connect(_on_dope_lane_clicked)
	_dope_sheet.key_time_drag_finished.connect(_on_dope_key_time_drag_finished)
	_dope_sheet.time_scrubbed.connect(_on_dope_time_scrubbed)
	_dope_sheet.resized.connect(_on_dope_sheet_resized)
	dope_scroll.add_child(_dope_sheet)
	_dope_scrollbar = HScrollBar.new()
	_dope_scrollbar.custom_minimum_size.y = 12
	_dope_scrollbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dope_scrollbar.value_changed.connect(_on_dope_scrollbar_changed)
	dope_box.add_child(_dope_scrollbar)

	# ---- Right ----
	var right := Ui.panel()
	right.custom_minimum_size.x = 400
	root.add_child(right)
	var right_scroll := Ui.scroll()
	right.add_child(right_scroll)
	var props := Ui.vbox(8)
	props.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(props)
	props.add_child(Ui.section("CLIP D'ANIMATION"))
	props.add_child(Ui.muted("Clé du nom" if VoxelTranslations.key_mode else "Nom affiché"))
	_name_edit = Ui.line_edit("", "Nom de l'animation")
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.focus_exited.connect(func() -> void:
		pack.ensure_display_name_key(str(_name_edit.text))
		_refresh_list()
	)
	props.add_child(_name_edit)
	var model_row := Ui.hbox(6)
	var model_lbl := Ui.muted("Modèle")
	model_lbl.custom_minimum_size.x = 76
	model_row.add_child(model_lbl)
	_model_select = Ui.option([], "")
	_model_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_select.item_selected.connect(_on_model_selected)
	model_row.add_child(_model_select)
	props.add_child(model_row)
	var duration_row := Ui.hbox(6)
	var dur_lbl := Ui.muted("Durée")
	dur_lbl.custom_minimum_size.x = 76
	duration_row.add_child(dur_lbl)
	_duration_label = Ui.label("1.00 s", "BodyLabel")
	_duration_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	duration_row.add_child(_duration_label)
	props.add_child(duration_row)
	var duration_hint := Ui.wrapped_muted("Durée calculée automatiquement depuis la dernière clé ; la timeline s'étend sans limite.")
	duration_hint.add_theme_font_size_override("font_size", 11)
	props.add_child(duration_hint)
	_frame_spin = Ui.spin(0.01, 1.0, 0.01, DEFAULT_FRAME_DURATION, 2)
	_frame_spin.suffix = " s"
	_frame_spin.tooltip_text = "Durée d'une frame : plus petite unité de la grille temporelle (snap fin avec Maj)."
	_frame_spin.value_changed.connect(_on_frame_duration_changed)
	props.add_child(_labeled("Frame", _frame_spin))
	_step_spin = Ui.spin(0.01, 10.0, 0.01, DEFAULT_STEP_DURATION, 2)
	_step_spin.suffix = " s"
	_step_spin.tooltip_text = "Durée d'une step : intervalle de la grille et pas de magnétisation des clés."
	_step_spin.value_changed.connect(_on_step_duration_changed)
	props.add_child(_labeled("Step", _step_spin))
	_loop_check = CheckBox.new()
	_loop_check.text = "Boucler l'animation"
	_loop_check.toggled.connect(_on_loop_toggled)
	props.add_child(_loop_check)
	_info_label = Ui.muted("")
	props.add_child(_info_label)
	_validation_label = Ui.label("", "CalloutLabel")
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_validation_label)
	props.add_child(Ui.divider())

	# Tracks
	props.add_child(Ui.section("PISTES"))
	_tracks_list = Ui.vbox(3)
	props.add_child(_tracks_list)
	_delete_track_button = Ui.button("Supprimer la piste", false, true)
	_delete_track_button.pressed.connect(_on_delete_track)
	props.add_child(_delete_track_button)
	_track_summary = Ui.muted("Sélectionnez une piste.")
	props.add_child(_track_summary)
	_track_props = Ui.vbox(6)
	props.add_child(_track_props)
	props.add_child(Ui.divider())

	props.add_child(Ui.section("AJOUTER UNE PISTE"))
	var add_target_row := Ui.hbox(6)
	var target_lbl := Ui.muted("Cible")
	target_lbl.custom_minimum_size.x = 76
	add_target_row.add_child(target_lbl)
	_track_target = Ui.option(TARGETS, "rotation")
	_track_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_target.item_selected.connect(func(_i): _refresh_add_target_select())
	add_target_row.add_child(_track_target)
	props.add_child(add_target_row)
	_track_target_select = Ui.option([], "")
	props.add_child(_track_target_select)
	_add_track_button = Ui.button("Ajouter la piste", true)
	_add_track_button.pressed.connect(_on_add_track)
	props.add_child(_add_track_button)
	props.add_child(Ui.divider())

	# Keys of the selected track
	props.add_child(Ui.section("CLÉS DE LA PISTE SÉLECTIONNÉE"))
	_keys_list = Ui.vbox(3)
	props.add_child(_keys_list)
	var key_actions := Ui.hbox(6)
	props.add_child(key_actions)
	_add_key_button = Ui.button("+ Clé au temps courant", true)
	_add_key_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_key_button.pressed.connect(_on_add_key)
	key_actions.add_child(_add_key_button)
	_delete_key_button = Ui.button("Supprimer la clé", false, true)
	_delete_key_button.pressed.connect(_on_delete_key)
	key_actions.add_child(_delete_key_button)
	_add_pose_key_button = Ui.button("+ Clé de pose complète (toutes les pistes)")
	_add_pose_key_button.pressed.connect(_on_add_pose_key)
	props.add_child(_add_pose_key_button)
	_key_summary = Ui.muted("Sélectionnez une clé.")
	props.add_child(_key_summary)
	_key_props = Ui.vbox(6)
	props.add_child(_key_props)
	_message_label = Ui.muted("")
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_message_label)
	props.add_child(Ui.divider())
	props.add_child(Ui.wrapped_muted("Aucune déformation de sommets : la géométrie bakeée est seulement transformée par les nœuds et les joints."))


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _def() -> Dictionary:
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return {}
	return pack.anim_defs[_selected_id]


func _tracks() -> Array:
	var d := _def()
	if not d.has("tracks"):
		d["tracks"] = []
	return d["tracks"]


func _keys() -> Array:
	var tracks := _tracks()
	if _selected_track < 0 or _selected_track >= tracks.size():
		return []
	var track: Dictionary = tracks[_selected_track]
	if not track.has("keys"):
		track["keys"] = []
	return track["keys"]


func _model_nodes() -> Array:
	var d := _def()
	var model_id := str(d.get("model", ""))
	if model_id == "" or not pack.model_defs.has(model_id):
		return []
	return pack.model_defs[model_id].get("nodes", [])


func _track_label(track: Dictionary) -> String:
	var target := str(track.get("target", "rotation"))
	if target == "rotation":
		return "rotation · %s :: %s" % [str(track.get("node", "")), str(track.get("slot", ""))]
	return "%s · %s" % [target, str(track.get("node", ""))]


func _default_value(target: String) -> Vector3:
	return Vector3.ONE if target == "scale" else Vector3.ZERO


func _sample_track_value(track: Dictionary, time: float) -> Vector3:
	var keys: Array = (track.get("keys", []) as Array).duplicate()
	if keys.is_empty():
		return _default_value(str(track.get("target", "rotation")))
	keys.sort_custom(func(a, b): return float((a as Dictionary).get("time", 0.0)) < float((b as Dictionary).get("time", 0.0)))
	var first: Dictionary = keys[0]
	if time <= float(first.get("time", 0.0)):
		return VoxelContentPack.v3(first.get("value", [0, 0, 0]))
	var last: Dictionary = keys[keys.size() - 1]
	if time >= float(last.get("time", 0.0)):
		return VoxelContentPack.v3(last.get("value", [0, 0, 0]))
	for i in range(1, keys.size()):
		var k1: Dictionary = keys[i]
		if time <= float(k1.get("time", 0.0)):
			var k0: Dictionary = keys[i - 1]
			var t0 := float(k0.get("time", 0.0))
			var t1 := float(k1.get("time", 0.0))
			var u := 0.0 if absf(t1 - t0) < 1.0e-6 else (time - t0) / (t1 - t0)
			u = clampf(u, 0.0, 1.0)
			match str(k1.get("interpolation", "linear")):
				"step":
					u = 0.0
				"quadratic":
					u = u * u
				"cubic":
					u = u * u * u
				"logarithmic":
					u = log(1.0 + u * 9.0) / log(10.0)
			return VoxelContentPack.v3(k0.get("value", [0, 0, 0])).lerp(VoxelContentPack.v3(k1.get("value", [0, 0, 0])), u)
	return VoxelContentPack.v3(last.get("value", [0, 0, 0]))


func _frame_duration_for(def: Dictionary) -> float:
	return clampf(float(def.get("frame_duration", DEFAULT_FRAME_DURATION)), 0.01, 1.0)


func _step_duration_for(def: Dictionary) -> float:
	var frame := _frame_duration_for(def)
	return clampf(float(def.get("step_duration", DEFAULT_STEP_DURATION)), maxf(0.01, frame), 10.0)


func _frame_duration() -> float:
	return _frame_duration_for(_def())


func _step_duration() -> float:
	return _step_duration_for(_def())


func _pixels_per_second() -> float:
	return DOPE_PIXELS_PER_STEP / maxf(0.001, _step_duration())


func _snap_time(time: float, fine: bool = false) -> float:
	var quantum := _frame_duration() if fine else _step_duration()
	return maxf(0.0, snappedf(maxf(0.0, time), quantum))


func _computed_duration() -> float:
	var max_time := -1.0
	for track_variant in _tracks():
		if not (track_variant is Dictionary):
			continue
		for key_variant in (track_variant as Dictionary).get("keys", []):
			if key_variant is Dictionary:
				max_time = maxf(max_time, float((key_variant as Dictionary).get("time", 0.0)))
	if max_time < 0.0:
		return maxf(1.0, _step_duration())
	return maxf(max_time, maxf(_step_duration(), 0.1))


func _recompute_duration() -> void:
	var def := _def()
	if def.is_empty():
		return
	def["duration"] = _computed_duration()


func _timeline_span_seconds() -> float:
	if _dope_sheet == null:
		return 2.0
	var width := _dope_sheet.size.x
	if width < 10.0:
		width = 600.0
	var area := maxf(40.0, width - AnimationDopeSheet.LABEL_WIDTH - AnimationDopeSheet.RIGHT_PAD)
	return area / _pixels_per_second()


func _min_timeline_extent() -> float:
	var step := _step_duration()
	var span := _timeline_span_seconds()
	return maxf(maxf(_computed_duration() + 2.0 * step, span + 2.0 * step), 4.0 * step)


func _ensure_timeline_extent() -> void:
	_timeline_extent = maxf(_timeline_extent, _min_timeline_extent())


func _clamp_timeline_view() -> void:
	_ensure_timeline_extent()
	var span := _timeline_span_seconds()
	_timeline_view_start = clampf(_timeline_view_start, 0.0, maxf(0.0, _timeline_extent - span))


func _update_timeline_scroll_range() -> void:
	if _dope_scrollbar == null:
		return
	_ensure_timeline_extent()
	var span := _timeline_span_seconds()
	_timeline_view_start = clampf(_timeline_view_start, 0.0, maxf(0.0, _timeline_extent - span))
	_updating_timeline_scroll = true
	_dope_scrollbar.min_value = 0.0
	_dope_scrollbar.max_value = maxf(_timeline_extent, span)
	_dope_scrollbar.page = span
	_dope_scrollbar.step = maxf(0.01, _step_duration())
	_dope_scrollbar.value = _timeline_view_start
	_updating_timeline_scroll = false


func _pan_timeline(steps: float) -> void:
	var span := _timeline_span_seconds()
	var new_start := maxf(0.0, _timeline_view_start + steps * _step_duration())
	if new_start + span > _timeline_extent - 0.001:
		_timeline_extent = new_start + span + maxf(span, 4.0 * _step_duration())
	_timeline_view_start = new_start
	_update_timeline_scroll_range()
	if _dope_sheet != null:
		_dope_sheet.queue_redraw()


func _ensure_time_visible(time: float) -> void:
	var span := _timeline_span_seconds()
	if time < _timeline_view_start or time > _timeline_view_start + span:
		_timeline_view_start = maxf(0.0, time - span * 0.35)
		_update_timeline_scroll_range()
		if _dope_sheet != null:
			_dope_sheet.queue_redraw()


func _on_dope_scrollbar_changed(value: float) -> void:
	if _updating_timeline_scroll:
		return
	var span := _timeline_span_seconds()
	_timeline_view_start = maxf(0.0, value)
	if _timeline_view_start + span >= _timeline_extent - 0.001:
		_timeline_extent += maxf(span, 4.0 * _step_duration())
		_update_timeline_scroll_range()
	if _dope_sheet != null:
		_dope_sheet.queue_redraw()


func _on_dope_sheet_resized() -> void:
	_ensure_timeline_extent()
	_clamp_timeline_view()
	_update_timeline_scroll_range()
	if _dope_sheet != null:
		_dope_sheet.queue_redraw()


func _labeled(text: String, control: Control) -> HBoxContainer:
	var row := Ui.hbox(6)
	var lbl := Ui.muted(text)
	lbl.custom_minimum_size.x = 76
	row.add_child(lbl)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


# ---------------------------------------------------------------------------
# List / selection / refresh
# ---------------------------------------------------------------------------

func _open_menu_items() -> Array:
	var items: Array = []
	for id_variant in _sorted_ids():
		var id := str(id_variant)
		var def: Dictionary = pack.anim_defs[id]
		var model_id := str(def.get("model", "—"))
		var model_label := pack.content_display_name(pack.model_defs.get(model_id, {}), model_id)
		items.append({"id": id, "label": "%s   [%s]" % [pack.content_display_name(def, id), model_label]})
	return items


func _current_id() -> String:
	return _selected_id


func _open_model_editor() -> void:
	if creator != null and creator.has_method("open_page"):
		creator.open_page("model")


func _refresh_list() -> void:
	var has_anim := _selected_id != "" and pack.anim_defs.has(_selected_id)
	if _document_bar != null:
		_document_bar.set_open_disabled(pack.anim_defs.is_empty())
		_document_bar.set_button_disabled("duplicate", not has_anim)
		_document_bar.set_button_disabled("delete", not has_anim)
		_document_bar.set_button_disabled("open_model", not has_anim)


func _select(id: String, reset_camera: bool) -> void:
	if not pack.anim_defs.has(id):
		return
	if id != _selected_id:
		_playing = false
		_timeline_view_start = 0.0
		_timeline_extent = 0.0
	_selected_id = id
	_selected_track = -1
	_selected_key = -1
	_gizmo_drag = {"active": false}
	_gizmo_hover_axis = -1
	_gizmo_active_axis = -1
	_preview_time = 0.0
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
	var has_anim := _selected_id != "" and pack.anim_defs.has(_selected_id)
	var def: Dictionary = pack.anim_defs.get(_selected_id, {}) if has_anim else {}
	_name_edit.editable = has_anim
	_model_select.disabled = not has_anim
	_frame_spin.editable = has_anim
	_step_spin.editable = has_anim
	_loop_check.disabled = not has_anim
	_delete_button.disabled = not has_anim
	_name_edit.text = str(def.get("name", _selected_id)) if has_anim else ""
	_frame_spin.set_value_no_signal(_frame_duration_for(def) if has_anim else DEFAULT_FRAME_DURATION)
	_step_spin.set_value_no_signal(_step_duration_for(def) if has_anim else DEFAULT_STEP_DURATION)
	_loop_check.set_pressed_no_signal(bool(def.get("loop", true)))
	Ui.clear_option(_model_select)
	var model_ids: Array = pack.model_defs.keys()
	model_ids.sort()
	for id in model_ids:
		_model_select.add_item(pack.content_display_name(pack.model_defs[id], str(id)), _model_select.item_count)
		_model_select.set_item_metadata(_model_select.item_count - 1, str(id))
	VoxelCreatorUi.option_select(_model_select, str(def.get("model", "")))
	_updating = false
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_add_target_select()
	_recompute_duration()
	_refresh_preview_instance()
	_update_timeline_widgets()
	_update_validation()
	if creator != null:
		creator.notify_changed("", false)


func _rebuild_tracks_list() -> void:
	Ui.clear(_tracks_list)
	var tracks := _tracks()
	for i in tracks.size():
		var track: Dictionary = tracks[i]
		var keys_count: int = (track.get("keys", []) as Array).size()
		var btn := Ui.list_button("%d  %s   ·  %d clé(s)" % [i + 1, _track_label(track), keys_count], i == _selected_track, func():
			_selected_track = i
			_selected_key = -1
			_rebuild_tracks_list()
			_rebuild_track_props()
			_rebuild_keys_list()
			_rebuild_key_props()
		)
		_tracks_list.add_child(btn)
	_refresh_dope_sheet()


func _rebuild_track_props() -> void:
	Ui.clear(_track_props)
	var tracks := _tracks()
	_delete_track_button.disabled = _selected_track < 0 or _selected_track >= tracks.size()
	_add_key_button.disabled = _selected_track < 0 or _selected_track >= tracks.size()
	_add_pose_key_button.disabled = tracks.is_empty()
	_delete_key_button.disabled = _selected_track < 0 or _selected_key < 0
	if _selected_track < 0 or _selected_track >= tracks.size():
		_track_summary.text = "Aucune piste sélectionnée." if tracks.is_empty() else "Sélectionnez une piste dans la liste."
		return
	var track: Dictionary = tracks[_selected_track]
	var target := str(track.get("target", "rotation"))
	_track_summary.text = "Piste %d · %s" % [_selected_track + 1, _track_label(track)]
	_track_props.add_child(Ui.muted("Cible : %s" % target + (" — rotation appliquée au joint (nœud parent + slot)." if target == "rotation" else " — appliquée au nœud.")))
	if target == "scale":
		_track_props.add_child(Ui.muted("Échelle de base 1 ; les clés multiplient l'échelle du nœud."))


func _rebuild_keys_list() -> void:
	Ui.clear(_keys_list)
	var keys := _keys()
	for i in keys.size():
		var key: Dictionary = keys[i]
		var value := VoxelContentPack.v3(key.get("value", [0, 0, 0]))
		var btn := Ui.list_button("t=%.2f s  ·  (%.2f, %.2f, %.2f)  ·  %s" % [float(key.get("time", 0.0)), value.x, value.y, value.z, str(key.get("interpolation", "linear"))], i == _selected_key, func():
			_select_key(i)
		)
		_keys_list.add_child(btn)


func _rebuild_key_props() -> void:
	Ui.clear(_key_props)
	_key_value_spins.clear()
	_key_time_spin = null
	var keys := _keys()
	_delete_key_button.disabled = _selected_key < 0 or _selected_key >= keys.size()
	if _selected_key < 0 or _selected_key >= keys.size():
		_key_summary.text = "Aucune clé sélectionnée." if keys.is_empty() else "Sélectionnez une clé."
		return
	var key: Dictionary = keys[_selected_key]
	_key_summary.text = "Clé %d" % (_selected_key + 1)
	var time_row := Ui.hbox(6)
	var time_lbl := Ui.muted("Temps")
	time_lbl.custom_minimum_size.x = 76
	time_row.add_child(time_lbl)
	var time_spin := Ui.spin(0.0, 3600.0, maxf(0.01, _frame_duration()), float(key.get("time", 0.0)), 2)
	time_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_spin.suffix = " s"
	time_spin.value_changed.connect(func(v):
		if _updating:
			return
		key["time"] = maxf(0.0, v)
		_preview_time = maxf(0.0, v)
		_key_changed(true)
		_ensure_time_visible(_preview_time)
	)
	time_row.add_child(time_spin)
	_key_props.add_child(time_row)
	_key_time_spin = time_spin
	var target := str((_tracks()[_selected_track] as Dictionary).get("target", "rotation"))
	var step := 1.0 if target == "rotation" else 0.05
	var minimum := -360.0 if target == "rotation" else (-8.0 if target == "translation" else 0.05)
	var maximum := 360.0 if target == "rotation" else 8.0
	var value_row := Ui.hbox(6)
	var value_lbl := Ui.muted("Valeur")
	value_lbl.custom_minimum_size.x = 76
	value_row.add_child(value_lbl)
	var value_box := Ui.hbox(4)
	value_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_row.add_child(value_box)
	var value := VoxelContentPack.v3(key.get("value", [0, 0, 0]))
	for axis in 3:
		var spin := Ui.spin(minimum, maximum, step, value[axis], 2 if step < 0.1 else 1)
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.prefix = ["X", "Y", "Z"][axis]
		value_box.add_child(spin)
		_key_value_spins.append(spin)
	for spin in _key_value_spins:
		spin.value_changed.connect(func(_v): _on_key_value_spin_changed())
	_key_props.add_child(value_row)
	var interp_select := Ui.option(INTERPOLATIONS, str(key.get("interpolation", "linear")))
	interp_select.item_selected.connect(func(_i):
		key["interpolation"] = Ui.option_value(interp_select)
		_key_changed(true)
	)
	_key_props.add_child(_labeled("Interpolation", interp_select))


func _select_key(index: int) -> void:
	var keys := _keys()
	if index < 0 or index >= keys.size():
		return
	_selected_key = index
	_playing = false
	_preview_time = maxf(0.0, float((keys[index] as Dictionary).get("time", 0.0)))
	_ensure_time_visible(_preview_time)
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_current_pose()
	_update_timeline_widgets()
	_refresh_dope_sheet()


func _set_key_value_spins(value: Vector3) -> void:
	for axis in _key_value_spins.size():
		_key_value_spins[axis].set_value_no_signal(value[axis])


func _on_key_value_spin_changed() -> void:
	if _updating or _selected_id == "" or _selected_track < 0 or _selected_key < 0:
		return
	var keys := _keys()
	if _selected_key >= keys.size() or _key_value_spins.size() < 3:
		return
	var key: Dictionary = keys[_selected_key]
	key["value"] = VoxelContentPack.a3(Vector3(_key_value_spins[0].value, _key_value_spins[1].value, _key_value_spins[2].value))
	_key_changed(false)


func _key_changed(rebuild_list: bool) -> void:
	if _updating or _selected_id == "":
		return
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	if rebuild_list:
		_rebuild_keys_list()
		_rebuild_track_props()
	_refresh_current_pose()
	_refresh_dope_sheet()
	_update_validation()


func _refresh_add_target_select() -> void:
	if _track_target_select == null:
		return
	Ui.clear_option(_track_target_select)
	var target := Ui.option_value(_track_target)
	var nodes := _model_nodes()
	var any := false
	if target == "rotation":
		for node in nodes:
			var parent := int(node.get("parent", -1))
			if parent < 0 or parent >= nodes.size():
				continue
			var parent_name := str(nodes[parent].get("name", ""))
			var slot := str(node.get("slot", ""))
			if parent_name == "" or slot == "":
				continue
			_track_target_select.add_item("%s :: %s" % [parent_name, slot], _track_target_select.item_count)
			_track_target_select.set_item_metadata(_track_target_select.item_count - 1, "%s|%s" % [parent_name, slot])
			any = true
	else:
		for node in nodes:
			var node_name := str(node.get("name", ""))
			if node_name == "":
				continue
			_track_target_select.add_item(node_name, _track_target_select.item_count)
			_track_target_select.set_item_metadata(_track_target_select.item_count - 1, node_name)
			any = true
	if not any:
		_track_target_select.add_item("— aucun nœud disponible —", 0)
		_track_target_select.set_item_metadata(0, "")
	_track_target_select.disabled = not any
	_add_track_button.disabled = not any


# ---------------------------------------------------------------------------
# Editing handlers
# ---------------------------------------------------------------------------

func _on_name_changed(text: String) -> void:
	if _updating or _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	pack.anim_defs[_selected_id]["name"] = text.strip_edges()
	if creator != null:
		creator.notify_changed("")


func _on_model_selected(index: int) -> void:
	if _updating or _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	pack.anim_defs[_selected_id]["model"] = str(_model_select.get_item_metadata(index))
	_selected_track = -1
	_selected_key = -1
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_all()


func _on_frame_duration_changed(value: float) -> void:
	if _updating or _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	var def := _def()
	var frame := clampf(value, 0.01, 1.0)
	def["frame_duration"] = frame
	if _step_duration_for(def) < frame:
		def["step_duration"] = frame
		if _step_spin != null:
			_step_spin.set_value_no_signal(frame)
	if _frame_spin != null:
		_frame_spin.set_value_no_signal(frame)
	_after_timing_changed()


func _on_step_duration_changed(value: float) -> void:
	if _updating or _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	var def := _def()
	var frame := _frame_duration_for(def)
	var step := clampf(value, maxf(0.01, frame), 10.0)
	def["step_duration"] = step
	if _step_spin != null:
		_step_spin.set_value_no_signal(step)
	_after_timing_changed()


func _after_timing_changed() -> void:
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_current_pose()
	_refresh_dope_sheet()
	_update_validation()


func _on_loop_toggled(pressed: bool) -> void:
	if _updating or _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	pack.anim_defs[_selected_id]["loop"] = pressed
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_preview_instance()


func _on_add_track() -> void:
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	var target := Ui.option_value(_track_target)
	var raw := Ui.option_value(_track_target_select)
	if raw == "":
		_message_label.text = "Aucun nœud ou joint disponible pour cette cible."
		_message_label.add_theme_color_override("font_color", Color("#F87171"))
		return
	var node := raw
	var slot := ""
	if target == "rotation":
		var parts := raw.split("|", true, 1)
		node = parts[0]
		slot = parts[1] if parts.size() > 1 else ""
		var exists := false
		for t in _tracks():
			if str(t.get("target", "")) == "rotation" and str(t.get("node", "")) == node and str(t.get("slot", "")) == slot:
				exists = true
				break
		if exists:
			_message_label.text = "Cette piste existe déjà."
			_message_label.add_theme_color_override("font_color", Color("#FBBF24"))
			return
		_tracks().append({"target": "rotation", "node": node, "slot": slot, "keys": [
			{"time": 0.0, "value": [0.0, 0.0, 0.0], "interpolation": "linear"},
			{"time": 1.0, "value": [0.0, 0.0, 0.0], "interpolation": "linear"}]})
	else:
		var exists := false
		for t in _tracks():
			if str(t.get("target", "")) == target and str(t.get("node", "")) == node:
				exists = true
				break
		if exists:
			_message_label.text = "Cette piste existe déjà."
			_message_label.add_theme_color_override("font_color", Color("#FBBF24"))
			return
		var base := [1.0, 1.0, 1.0] if target == "scale" else [0.0, 0.0, 0.0]
		_tracks().append({"target": target, "node": node, "slot": "", "keys": [
			{"time": 0.0, "value": base, "interpolation": "linear"},
			{"time": 1.0, "value": base, "interpolation": "linear"}]})
	var duration := maxf(0.1, float(_def().get("duration", 1.0)))
	var track: Dictionary = _tracks()[_tracks().size() - 1]
	track["keys"][1]["time"] = duration
	_selected_track = _tracks().size() - 1
	_selected_key = 0
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_message_label.text = "Piste ajoutée : %s." % _track_label(track)
	_message_label.add_theme_color_override("font_color", Color("#34D399"))
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_preview_instance()
	_update_validation()


func _on_delete_track() -> void:
	if _selected_track < 0:
		return
	var tracks := _tracks()
	if _selected_track >= tracks.size():
		return
	tracks.remove_at(_selected_track)
	_selected_track = -1
	_selected_key = -1
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_preview_instance()
	_update_validation()


func _on_add_key() -> void:
	var keys := _keys()
	if _selected_track < 0:
		return
	var track: Dictionary = _tracks()[_selected_track]
	var target := str(track.get("target", "rotation"))
	var value := _default_value(target)
	if keys.size() > 0:
		var last: Dictionary = keys[keys.size() - 1]
		value = VoxelContentPack.v3(last.get("value", value), value)
	var time := _snap_time(maxf(0.0, _preview_time))
	keys.append({"time": time, "value": VoxelContentPack.a3(value), "interpolation": "linear"})
	_selected_key = keys.size() - 1
	_preview_time = time
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_current_pose()
	_ensure_time_visible(_preview_time)
	_update_validation()


func _on_delete_key() -> void:
	var keys := _keys()
	if _selected_track < 0 or _selected_key < 0 or _selected_key >= keys.size():
		return
	keys.remove_at(_selected_key)
	_selected_key = -1
	_recompute_duration()
	_preview_time = clampf(_preview_time, 0.0, _computed_duration())
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_current_pose()
	_update_validation()


# ---------------------------------------------------------------------------
# Preview
# ---------------------------------------------------------------------------

func _refresh_preview_instance() -> void:
	if _preview == null:
		return
	_instance = null
	_preview.clear_content()
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	var model_id := str(_def().get("model", ""))
	if model_id == "" or not pack.model_defs.has(model_id):
		return
	if pack.model_defs[model_id].get("nodes", []).is_empty():
		return
	_preview.clear_content()
	var snapshot: Dictionary = pack.build_snapshot(true)
	var model: VoxelModel = pack.build_model(model_id)
	_instance = VoxelModelInstance.new()
	_instance.name = "AnimationPreview"
	_instance.setup(model, snapshot["parts"], {}, _mesh_cache)
	_preview.get_content_root().add_child(_instance)
	_refresh_current_pose()


func _refresh_current_pose() -> void:
	if _instance == null or _selected_id == "" or not pack.anim_defs.has(_selected_id):
		_refresh_gizmo()
		return
	var animation := pack.build_animation(_selected_id)
	var duration := maxf(0.1, animation.get_duration())
	_preview_time = maxf(0.0, _preview_time)
	_instance.play_animation(animation)
	var pose_time := clampf(_preview_time, 0.0, maxf(0.0, duration - 0.0001))
	_instance.animation_time = pose_time
	_instance.seek(pose_time)
	_instance.playing = _playing
	_update_timeline_widgets()


func _update_timeline_widgets() -> void:
	if _timeline == null:
		return
	var duration := maxf(0.1, float(_def().get("duration", 1.0)))
	_updating = true
	_timeline.set_value_no_signal(clampf(_preview_time / duration, 0.0, 1.0))
	_updating = false
	if _preview_time > duration + 0.0001:
		_time_label.text = "%.2f s (+%.2f)" % [_preview_time, _preview_time - duration]
	else:
		_time_label.text = "%.2f / %.2f s" % [_preview_time, duration]
	if _duration_label != null:
		_duration_label.text = "%.2f s (auto)" % duration
	_play_button.disabled = _selected_id == ""
	_stop_button.disabled = _selected_id == ""
	if _dope_sheet != null:
		_dope_sheet.queue_redraw()
	_refresh_gizmo()


func _refresh_dope_sheet() -> void:
	if _dope_sheet == null:
		return
	_dope_sheet.custom_minimum_size = Vector2(0.0, maxf(64.0, _dope_sheet.required_height()))
	_ensure_timeline_extent()
	_clamp_timeline_view()
	_update_timeline_scroll_range()
	_dope_sheet.queue_redraw()


func _on_dope_key_selected(track_index: int, key_index: int) -> void:
	var tracks := _tracks()
	if track_index < 0 or track_index >= tracks.size():
		return
	var keys: Array = (tracks[track_index] as Dictionary).get("keys", [])
	if key_index < 0 or key_index >= keys.size():
		return
	_selected_track = track_index
	_playing = false
	_select_key(key_index)


func _on_dope_lane_clicked(track_index: int, time: float) -> void:
	var tracks := _tracks()
	if track_index < 0 or track_index >= tracks.size():
		return
	var track: Dictionary = tracks[track_index]
	if not track.has("keys"):
		track["keys"] = []
	var keys: Array = track["keys"]
	var tolerance := maxf(0.001, _frame_duration() * 0.25)
	for i in keys.size():
		if absf(float((keys[i] as Dictionary).get("time", 0.0)) - time) <= tolerance:
			_selected_track = track_index
			_playing = false
			_select_key(i)
			return
	var value := _sample_track_value(track, time)
	var new_key := {"time": time, "value": VoxelContentPack.a3(value), "interpolation": "linear"}
	keys.append(new_key)
	keys.sort_custom(func(a, b): return float((a as Dictionary).get("time", 0.0)) < float((b as Dictionary).get("time", 0.0)))
	var new_index := -1
	for i in keys.size():
		if is_same(keys[i], new_key):
			new_index = i
			break
	if new_index < 0:
		for i in keys.size():
			if absf(float((keys[i] as Dictionary).get("time", 0.0)) - time) <= tolerance:
				new_index = i
				break
	if new_index < 0:
		new_index = 0
	_selected_track = track_index
	_selected_key = new_index
	_playing = false
	_preview_time = time
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_current_pose()
	_ensure_time_visible(_preview_time)
	_refresh_dope_sheet()
	_update_validation()
	_message_label.text = "Clé créée à t=%.2f s." % time
	_message_label.add_theme_color_override("font_color", Color("#34D399"))


func _on_add_pose_key() -> void:
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	var tracks := _tracks()
	if tracks.is_empty():
		return
	var time := _snap_time(maxf(0.0, _preview_time))
	var tolerance := maxf(0.001, _frame_duration() * 0.25)
	var added := 0
	for track_variant in tracks:
		if not (track_variant is Dictionary):
			continue
		var track: Dictionary = track_variant
		if not track.has("keys"):
			track["keys"] = []
		var keys: Array = track["keys"]
		var exists := false
		for key_variant in keys:
			if absf(float((key_variant as Dictionary).get("time", 0.0)) - time) <= tolerance:
				exists = true
				break
		if exists:
			continue
		var value := _sample_track_value(track, time)
		keys.append({"time": time, "value": VoxelContentPack.a3(value), "interpolation": "linear"})
		keys.sort_custom(func(a, b): return float((a as Dictionary).get("time", 0.0)) < float((b as Dictionary).get("time", 0.0)))
		added += 1
	_selected_key = -1
	if _selected_track >= 0 and _selected_track < tracks.size():
		var keys_sel: Array = (tracks[_selected_track] as Dictionary).get("keys", [])
		for i in keys_sel.size():
			if absf(float((keys_sel[i] as Dictionary).get("time", 0.0)) - time) <= tolerance:
				_selected_key = i
				break
	_playing = false
	_preview_time = time
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_rebuild_tracks_list()
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_current_pose()
	_ensure_time_visible(_preview_time)
	_refresh_dope_sheet()
	_update_validation()
	_message_label.text = "Pose complète à t=%.2f s : %d clé(s) ajoutée(s)." % [time, added]
	_message_label.add_theme_color_override("font_color", Color("#34D399"))


func _on_dope_time_scrubbed(time: float) -> void:
	_scrub_to_time(time)


func _scrub_to_time(time: float) -> void:
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	var duration := maxf(0.1, float(_def().get("duration", 1.0)))
	_playing = false
	_preview_time = clampf(time, 0.0, maxf(duration, _timeline_extent))
	_ensure_timeline_extent()
	var pose_time := clampf(_preview_time, 0.0, maxf(0.0, duration - 0.0001))
	if _instance != null:
		_instance.playing = false
		_instance.animation_time = pose_time
		if _instance.current_animation != null:
			_instance.seek(pose_time)
	_update_timeline_widgets()


func _on_dope_key_time_dragged(track_index: int, key_index: int, time: float) -> void:
	var tracks := _tracks()
	if track_index < 0 or track_index >= tracks.size():
		return
	var keys: Array = (tracks[track_index] as Dictionary).get("keys", [])
	if key_index < 0 or key_index >= keys.size():
		return
	_selected_track = track_index
	_selected_key = key_index
	_playing = false
	var key: Dictionary = keys[key_index]
	var new_time := maxf(0.0, time)
	if is_equal_approx(float(key.get("time", 0.0)), new_time):
		return
	key["time"] = new_time
	_preview_time = new_time
	_recompute_duration()
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	if _key_time_spin != null:
		_key_time_spin.set_value_no_signal(new_time)
	_refresh_current_pose()
	_rebuild_keys_list()
	_refresh_dope_sheet()
	_update_validation()


func _on_dope_key_time_drag_finished(track_index: int, key_index: int) -> void:
	if _selected_track != track_index or _selected_key != key_index:
		return
	_rebuild_track_props()
	_rebuild_keys_list()
	_rebuild_key_props()
	_refresh_current_pose()
	_refresh_dope_sheet()
	_update_validation()


# ---------------------------------------------------------------------------
# Viewport transform gizmo (selected keyframe)
# ---------------------------------------------------------------------------

func _selected_track_dict() -> Dictionary:
	var tracks := _tracks()
	if _selected_track < 0 or _selected_track >= tracks.size():
		return {}
	return tracks[_selected_track]


func _gizmo_context() -> Dictionary:
	if _instance == null or _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return {}
	var track := _selected_track_dict()
	if track.is_empty():
		return {}
	var keys: Array = track.get("keys", [])
	if _selected_key < 0 or _selected_key >= keys.size():
		return {}
	var key: Dictionary = keys[_selected_key]
	var target := str(track.get("target", "rotation"))
	var node_name := str(track.get("node", ""))
	var slot := str(track.get("slot", ""))
	var target_node: Node3D = null
	var basis := Basis.IDENTITY
	var pivot := Vector3.ZERO
	if target == "rotation":
		var joint: Node3D = _instance.get_joint_node(node_name, slot)
		if joint == null:
			return {}
		target_node = joint
		pivot = joint.global_position
		var parent := joint.get_parent() as Node3D
		if parent != null:
			basis = parent.global_transform.basis.orthonormalized()
	else:
		var element: Node3D = _instance.get_element_node(node_name)
		if element == null:
			return {}
		target_node = element
		pivot = element.global_position
		var parent_node := element.get_parent() as Node3D
		if parent_node != null:
			basis = parent_node.global_transform.basis.orthonormalized()
	return {"track": track, "key": key, "target": target, "node": target_node, "pivot": pivot, "basis": basis}


func _ensure_gizmo() -> void:
	if _gizmo_root != null and is_instance_valid(_gizmo_root):
		return
	if _preview == null or _preview.viewport == null:
		return
	_gizmo_root = Node3D.new()
	_gizmo_root.name = "AnimationGizmo"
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
	var ctx := _gizmo_context()
	if ctx.is_empty():
		_gizmo_root.visible = false
		_gizmo_mode = ""
		if _gizmo_hint != null:
			_gizmo_hint.text = ""
		return
	var target := str(ctx["target"])
	var mode := "rotate"
	if target == "translation":
		mode = "translate"
	elif target == "scale":
		mode = "scale"
	_gizmo_mode = mode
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
		(_gizmo_groups[group_mode] as Node3D).visible = group_mode == mode
	_gizmo_root.global_transform = Transform3D(Basis(basis.x * _gizmo_scale, basis.y * _gizmo_scale, basis.z * _gizmo_scale), pivot)
	_apply_gizmo_highlight()
	if _gizmo_hint != null:
		match mode:
			"rotate":
				_gizmo_hint.text = "Gizmo Rotation (joint) — glissez un anneau X/Y/Z pour modifier la clé."
			"translate":
				_gizmo_hint.text = "Gizmo Déplacement — glissez une flèche X/Y/Z pour modifier la clé."
			_:
				_gizmo_hint.text = "Gizmo Échelle — glissez une poignée X/Y/Z pour modifier la clé."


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
	if bool(_gizmo_drag.get("active", false)):
		return
	if _gizmo_context().is_empty():
		return
	var axis := _gizmo_pick(screen_position)
	if axis >= 0:
		_begin_gizmo_drag(axis, screen_position)


func _on_preview_pointer_moved(screen_position: Vector2) -> void:
	if bool(_gizmo_drag.get("active", false)):
		_update_gizmo_drag(screen_position)
		return
	var hover := _gizmo_pick(screen_position)
	if hover != _gizmo_hover_axis:
		_gizmo_hover_axis = hover
		_apply_gizmo_highlight()


func _on_preview_pointer_released(_screen_position: Vector2) -> void:
	if not bool(_gizmo_drag.get("active", false)):
		return
	_gizmo_drag = {"active": false}
	_gizmo_active_axis = -1
	_rebuild_keys_list()
	_rebuild_track_props()
	_refresh_dope_sheet()
	_apply_gizmo_highlight()


func _begin_gizmo_drag(axis: int, mouse_pos: Vector2) -> void:
	var ctx := _gizmo_context()
	if ctx.is_empty():
		return
	var key: Dictionary = ctx["key"]
	var key_time := maxf(0.0, float(key.get("time", 0.0)))
	if not is_equal_approx(_preview_time, key_time):
		_preview_time = key_time
		_playing = false
		_ensure_time_visible(key_time)
		_refresh_current_pose()
		ctx = _gizmo_context()
		if ctx.is_empty():
			return
		key = ctx["key"]
	var value := VoxelContentPack.v3(key.get("value", [0, 0, 0]))
	var target := str(ctx["target"])
	var basis: Basis = ctx["basis"]
	var pivot: Vector3 = ctx["pivot"]
	var axes: Array = [basis.x, basis.y, basis.z]
	var camera := _preview.camera
	var drag := {
		"active": true,
		"axis": axis,
		"target": target,
		"start_value": value,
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
	if target == "rotation":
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
	var key: Dictionary = ctx["key"]
	var axis := int(_gizmo_drag["axis"])
	var target := str(_gizmo_drag["target"])
	var start_value: Vector3 = _gizmo_drag["start_value"]
	var value := start_value
	var basis: Basis = _gizmo_drag["basis"]
	var axes: Array = [basis.x, basis.y, basis.z]
	var pivot: Vector3 = _gizmo_drag["pivot"]
	if target == "rotation":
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
		value[axis] = clampf(start_value[axis] + delta_deg, -360.0, 360.0)
	else:
		var screen_axis: Vector2 = _gizmo_drag["screen_axis"]
		var len_px := screen_axis.length()
		if len_px < 1.0:
			return
		var along := (mouse_pos - (_gizmo_drag["start_mouse"] as Vector2)).dot(screen_axis / len_px)
		var world_len := GIZMO_AXIS_LENGTH * float(_gizmo_drag["gizmo_scale"])
		var delta_world := along / len_px * world_len
		if target == "translation":
			value[axis] = clampf(start_value[axis] + delta_world, -8.0, 8.0)
		else:
			value[axis] = clampf(start_value[axis] + delta_world / maxf(0.0001, world_len), 0.05, 8.0)
	_apply_gizmo_value(key, value)


func _apply_gizmo_value(key: Dictionary, value: Vector3) -> void:
	key["value"] = VoxelContentPack.a3(value)
	_set_key_value_spins(value)
	pack.invalidate()
	if creator != null:
		creator.notify_changed("")
	_refresh_current_pose()
	_update_validation()
	_refresh_dope_sheet()


func _on_play() -> void:
	if _instance == null:
		return
	_playing = true
	_refresh_current_pose()


func _on_stop() -> void:
	_playing = false
	if _instance != null:
		_instance.playing = false
	_update_timeline_widgets()


func _on_timeline_changed(value: float) -> void:
	if _updating:
		return
	var duration := maxf(0.1, float(_def().get("duration", 1.0)))
	_scrub_to_time(clampf(value, 0.0, 1.0) * duration)


# ---------------------------------------------------------------------------
# Validation & CRUD
# ---------------------------------------------------------------------------

func _update_validation() -> void:
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		_info_label.text = "Aucune animation."
		_validation_label.text = ""
		return
	var animation := pack.build_animation(_selected_id)
	var errors: Array = animation.validate()
	var model_id := str(animation.get_model_id())
	var nodes: Array = []
	if model_id == "" or not pack.model_defs.has(model_id):
		errors.append("modèle « %s » introuvable" % model_id)
	else:
		nodes = pack.model_defs[model_id].get("nodes", [])
		var by_name: Dictionary = {}
		for node in nodes:
			by_name[str(node.get("name", ""))] = node
		for track in animation.get_tracks():
			if not (track is Dictionary):
				continue
			var node_name := str(track.get("node", ""))
			if not by_name.has(node_name):
				errors.append("nœud « %s » introuvable dans le modèle" % node_name)
				continue
			if str(track.get("target", "")) == "rotation":
				var slot := str(track.get("slot", ""))
				var found := false
				for child in nodes:
					if int(child.get("parent", -1)) >= 0:
						var parent_name := str(nodes[int(child.get("parent", -1))].get("name", ""))
						if parent_name == node_name and str(child.get("slot", "")) == slot:
							found = true
							break
				if not found:
					errors.append("joint %s :: %s introuvable" % [node_name, slot])
	var key_count := 0
	for track in animation.get_tracks():
		if track is Dictionary:
			key_count += (track.get("keys", []) as Array).size()
	_info_label.text = "%d piste(s) · %d clé(s) · durée %.2f s · %s" % [animation.get_tracks().size(), key_count, animation.get_duration(), "boucle" if animation.get_loop() else "une fois"]
	if errors.is_empty():
		_validation_label.text = "Animation valide."
		_validation_label.add_theme_color_override("font_color", Color("#34D399"))
	else:
		_validation_label.text = "%d erreur(s) : %s" % [errors.size(), " · ".join(errors.slice(0, 2))]
		_validation_label.add_theme_color_override("font_color", Color("#F87171"))


func _on_new() -> void:
	var id := VoxelContentPack.next_id("anim", pack.anim_defs)
	var model_ids: Array = pack.model_defs.keys()
	model_ids.sort()
	var model_id := str(model_ids[0]) if not model_ids.is_empty() else ""
	if _selected_id != "" and pack.anim_defs.has(_selected_id):
		var current_model := str(pack.anim_defs[_selected_id].get("model", ""))
		if current_model != "":
			model_id = current_model
	pack.anim_defs[id] = {
		"id": id,
		"name": pack.make_content_display_name("animation", id, "Animation %d" % (pack.anim_defs.size() + 1)),
		"model": model_id,
		"duration": 1.0,
		"loop": true,
		"frame_duration": DEFAULT_FRAME_DURATION,
		"step_duration": DEFAULT_STEP_DURATION,
		"tracks": [],
	}
	pack.invalidate()
	_selected_id = ""
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Nouvelle animation créée.")


func _on_duplicate() -> void:
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	var source: Dictionary = pack.anim_defs[_selected_id]
	var id := VoxelContentPack.next_id(str(_selected_id), pack.anim_defs)
	var copy: Dictionary = source.duplicate(true)
	copy["id"] = id
	var base_name := str(source.get("name", _selected_id))
	copy["name"] = pack.make_content_display_name("animation", id, base_name + " copie", base_name)
	pack.anim_defs[id] = copy
	pack.invalidate()
	_refresh_list()
	_select(id, true)
	if creator != null:
		creator.notify_changed("Animation dupliquée.")


func _on_delete() -> void:
	if _selected_id == "" or not pack.anim_defs.has(_selected_id):
		return
	pack.anim_defs.erase(_selected_id)
	pack.invalidate()
	_selected_id = ""
	_selected_track = -1
	_selected_key = -1
	_playing = false
	_refresh_list()
	var ids := _sorted_ids()
	if not ids.is_empty():
		_select(str(ids[0]), true)
	else:
		_refresh_all()
	if creator != null:
		creator.notify_changed("Animation supprimée.")
