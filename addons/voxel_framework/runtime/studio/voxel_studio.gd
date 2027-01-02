class_name VoxelStudio
extends Node3D
## Ready-made in-game content studio for games built on the Godot Voxel Framework.
##
## A dedicated "open files" HUD: a top bar with one tab per open document — the content pack
## (shapes, voxels, parts, models, animations) and any number of prefab documents (empty 1x1
## grid at y=0, creative fly camera, creative inventory + shortcut bar, oriented blocks R/T,
## tagged markers with hidden notes). Prefabs are plain editor documents saved as data-only
## JSON under `user://prefabs/` (or `prefab_dir`); there is no console involved.
##
## Game integration (the only wiring needed is the open call):
##   var studio := VoxelStudio.new()
##   add_child(studio)
##   studio.setup(pack, snapshot)          # data-only pack + C++ snapshot
##   studio.pack_saved.connect(my_reload)  # optional: reload world/registry on pack save
##   studio.open_studio()                  # <- wire this to your key / pause-menu button
## Optional signals: `closed`, `prefab_saved`, `active_document_changed`.
## The studio isolates its 3D stage (far world offset, render layer 2, own sun, camera
## environment), manages mouse capture/cameras itself and restores the previous camera on
## close, so host games only need to pause their own player controls via `opened`/`closed`.

signal opened()
signal closed()
signal pack_saved(pack: VoxelContentPack)
signal prefab_saved(path: String, prefab_name: String)
signal active_document_changed(doc_id: String)

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const ThemeBuilder = preload("res://addons/voxel_framework/runtime/theme.gd")
const TOP_BAR_HEIGHT := 58.0
const WORLD_OFFSET := Vector3(0.0, 4000.0, 0.0)

var prefab_dir := PrefabStore.DEFAULT_DIR
var pack: VoxelContentPack
var snapshot: Dictionary = {}
## Configurable studio header text (games can override these before/after setup).
@export var studio_title := "Voxel Studio"
@export var studio_subtitle := "Éditeur intégré · fichiers ouverts"
var _studio_title_label: Label
var _studio_subtitle_label: Label

var _open := false
var _world_root: Node3D
var _sun: DirectionalLight3D
var _layer: CanvasLayer
var _root: Control
var _doc_layer: Control
var _tabs_box: HBoxContainer
var _toast_label: Label
var _toast_time := 0.0
var _confirm_root: Control
var _confirm_label: Label
var _confirm_doc_id := ""
var _previous_camera: Camera3D
var _masked_lights: Array = []

var _docs: Dictionary = {}
var _doc_order: Array[String] = []
var _active_doc_id := ""
var _last_active_doc_id := ""
var _next_doc_serial := 1
var _pack_editor: VoxelCreator
var _custom_page_specs: Array[Dictionary] = []


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> void:
	if _root != null:
		return
	_build_world_3d()
	_build_ui_shell()


func _build_world_3d() -> void:
	_world_root = Node3D.new()
	_world_root.name = "StudioWorld"
	_world_root.position = WORLD_OFFSET
	add_child(_world_root)
	_sun = DirectionalLight3D.new()
	_sun.name = "StudioSun"
	_sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	_sun.light_color = Color("#FFF1DC")
	_sun.light_energy = 1.35
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 90.0
	_sun.light_cull_mask = PrefabStage.RENDER_LAYER
	add_child(_sun)


func _build_ui_shell() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "VoxelStudioLayer"
	_layer.layer = 12
	add_child(_layer)
	_root = Control.new()
	_root.name = "VoxelStudioUI"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = ThemeBuilder.build()
	_root.visible = false
	_layer.add_child(_root)

	_doc_layer = Control.new()
	_doc_layer.name = "Documents"
	_doc_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_doc_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_doc_layer)

	var top_bar := PanelContainer.new()
	top_bar.name = "OpenFilesBar"
	top_bar.theme_type_variation = "PageBar"
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 0.0
	top_bar.offset_right = 0.0
	top_bar.offset_top = 0.0
	top_bar.offset_bottom = TOP_BAR_HEIGHT
	top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(top_bar)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 7)
	margin.add_theme_constant_override("margin_bottom", 7)
	top_bar.add_child(margin)
	var row := Ui.hbox(8)
	margin.add_child(row)
	var title_box := Ui.vbox(0)
	_studio_title_label = Ui.title(studio_title)
	title_box.add_child(_studio_title_label)
	_studio_subtitle_label = Ui.muted(studio_subtitle)
	_studio_subtitle_label.add_theme_font_size_override("font_size", 10)
	title_box.add_child(_studio_subtitle_label)
	title_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_child(title_box)
	var sep := VSeparator.new()
	sep.modulate = Color("#2A3E5C")
	row.add_child(sep)
	var tabs_scroll := ScrollContainer.new()
	tabs_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_scroll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs_scroll.custom_minimum_size.y = 40.0
	tabs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(tabs_scroll)
	_tabs_box = Ui.hbox(4)
	_tabs_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs_scroll.add_child(_tabs_box)
	var new_prefab_btn := Ui.button("Nouveau prefab")
	new_prefab_btn.tooltip_text = "Nouveau prefab vide dans un nouvel onglet"
	new_prefab_btn.pressed.connect(_on_new_prefab_tab_pressed)
	row.add_child(new_prefab_btn)
	var close_btn := Ui.button("Fermer (Échap)", false, false, true)
	close_btn.pressed.connect(close_studio)
	row.add_child(close_btn)

	_toast_label = Ui.label("", "CalloutLabel")
	_toast_label.anchor_left = 0.0
	_toast_label.anchor_right = 1.0
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_left = 0.0
	_toast_label.offset_right = 0.0
	_toast_label.offset_top = TOP_BAR_HEIGHT + 8.0
	_toast_label.offset_bottom = TOP_BAR_HEIGHT + 36.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.modulate.a = 0.0
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast_label)

	_build_confirm_modal()


## Updates the configurable studio header title/subtitle (kept generic for host games).
func set_studio_header(title: String, subtitle: String = "") -> void:
	studio_title = title
	if subtitle != "":
		studio_subtitle = subtitle
	_apply_studio_header()


func _apply_studio_header() -> void:
	if _studio_title_label != null:
		_studio_title_label.text = studio_title
	if _studio_subtitle_label != null:
		_studio_subtitle_label.text = studio_subtitle


func _build_confirm_modal() -> void:
	_confirm_root = Control.new()
	_confirm_root.name = "CloseConfirm"
	_confirm_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_root.visible = false
	_root.add_child(_confirm_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.08, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var box := Ui.vbox(10)
	margin.add_child(box)
	box.add_child(Ui.title("Modifications non enregistrées"))
	_confirm_label = Ui.wrapped_muted("")
	box.add_child(_confirm_label)
	box.add_child(Ui.divider())
	var buttons := Ui.hbox(8)
	box.add_child(buttons)
	var discard_btn := Ui.button("Fermer sans enregistrer", false, true)
	discard_btn.pressed.connect(_on_confirm_discard)
	buttons.add_child(discard_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	var cancel_btn := Ui.button("Annuler")
	cancel_btn.pressed.connect(_hide_close_confirm)
	buttons.add_child(cancel_btn)
	var save_btn := Ui.button("Enregistrer et fermer", true)
	save_btn.pressed.connect(_on_confirm_save_and_close)
	buttons.add_child(save_btn)


# ---------------------------------------------------------------------------
# Setup / host sync
# ---------------------------------------------------------------------------

func setup(p_pack: VoxelContentPack, p_snapshot: Dictionary = {}) -> void:
	_ensure_initialized()
	pack = p_pack
	if p_snapshot.is_empty() and pack != null:
		snapshot = pack.build_snapshot(true)
	else:
		snapshot = p_snapshot
	if _pack_editor != null:
		_pack_editor.setup(pack, true, TOP_BAR_HEIGHT)
		_pack_editor.visible = _active_doc_id == "pack"
	for doc_id in _doc_order:
		var doc: Dictionary = _docs[doc_id]
		if str(doc["kind"]) == "prefab":
			(doc["editor"] as PrefabEditor).on_pack_reloaded(pack, snapshot)
	_refresh_tabs()


func on_pack_reloaded(p_pack: VoxelContentPack, p_snapshot: Dictionary = {}) -> void:
	_ensure_initialized()
	pack = p_pack
	if not p_snapshot.is_empty():
		snapshot = p_snapshot
	elif pack != null:
		snapshot = pack.build_snapshot(true)
	if _pack_editor != null and _pack_editor.pack != p_pack:
		_pack_editor.setup(p_pack, true, TOP_BAR_HEIGHT)
		_pack_editor.visible = _active_doc_id == "pack"
	for doc_id in _doc_order:
		var doc: Dictionary = _docs[doc_id]
		if str(doc["kind"]) == "prefab":
			(doc["editor"] as PrefabEditor).on_pack_reloaded(pack, snapshot)
	_refresh_tabs()


# ---------------------------------------------------------------------------
# Custom creator pages (game-defined content pages)
# ---------------------------------------------------------------------------

## Registers a custom page in the studio's embedded VoxelCreator (see
## VoxelCreator.register_page() for the descriptor format). Can be called before or after
## setup()/open_studio(); the page and its tab are added to the content document and its
## `prepare_pack()` registers any custom content type on the pack.
func register_content_page(spec: Dictionary) -> bool:
	_ensure_initialized()
	if not VoxelCreator.validate_page_spec(spec):
		return false
	var page_id := str(spec.get("id", "")).strip_edges()
	for existing in _custom_page_specs:
		if str(existing.get("id", "")) == page_id:
			return false
	var copy: Dictionary = spec.duplicate(true)
	if _pack_editor != null and not _pack_editor.register_page(copy):
		return false
	_custom_page_specs.append(copy)
	return true


func unregister_content_page(page_id: String) -> bool:
	if page_id == "":
		return false
	var index := -1
	for i in _custom_page_specs.size():
		if str(_custom_page_specs[i].get("id", "")) == page_id:
			index = i
			break
	if index < 0:
		return false
	_custom_page_specs.remove_at(index)
	if _pack_editor != null:
		_pack_editor.unregister_page(page_id)
	return true


func get_custom_content_page_ids() -> Array:
	var ids: Array = []
	for spec in _custom_page_specs:
		ids.append(str(spec.get("id", "")))
	return ids


func _apply_custom_pages() -> void:
	if _pack_editor == null:
		return
	for spec in _custom_page_specs:
		var copy: Dictionary = spec.duplicate(true)
		_pack_editor.register_page(copy)


func is_open() -> bool:
	return _open


func get_pack_editor() -> VoxelCreator:
	_ensure_initialized()
	_ensure_pack_doc()
	return _pack_editor


func get_active_document_id() -> String:
	return _active_doc_id


func get_active_prefab_editor() -> PrefabEditor:
	var doc := _get_active_prefab_doc()
	if doc.is_empty():
		return null
	return doc["editor"] as PrefabEditor


func get_open_documents() -> Array:
	var result: Array = []
	for doc_id in _doc_order:
		var doc: Dictionary = _docs[doc_id]
		if str(doc["kind"]) == "pack":
			result.append({
				"id": doc_id, "kind": "pack", "title": _pack_tab_title(), "active": doc_id == _active_doc_id,
				"dirty": _pack_editor != null and _pack_editor.dirty, "name": str(pack.manifest.get("name", "Pack")) if pack != null else "Pack",
			})
		else:
			var editor: PrefabEditor = doc["editor"]
			result.append({
				"id": doc_id, "kind": "prefab", "title": _prefab_tab_title(editor), "active": doc_id == _active_doc_id,
				"dirty": editor.is_dirty(), "name": editor.get_display_name(), "loaded_id": editor.get_loaded_id(),
				"blocks": editor.stage.block_count(), "markers": editor.stage.marker_count(),
			})
	return result


# ---------------------------------------------------------------------------
# Open / close API
# ---------------------------------------------------------------------------

func open_studio(prefab_name: String = "") -> void:
	_ensure_initialized()
	var was_open := _open
	_begin_open()
	if prefab_name.strip_edges() != "":
		open_prefab_document(prefab_name)
	elif not was_open or _active_doc_id == "":
		var target := _last_active_doc_id if _docs.has(_last_active_doc_id) else "pack"
		_activate_doc(target)
	if not was_open:
		opened.emit()


## Opens the studio on the content pack document (the creator pages editor) even when a
## prefab tab was active, and returns the pack editor. Generic entry point for game-provided
## "home" / content pages.
func open_content_document() -> VoxelCreator:
	_ensure_initialized()
	var was_open := _open
	_begin_open()
	_activate_doc("pack")
	if not was_open:
		opened.emit()
	return _pack_editor


func close_studio() -> void:
	if not _open:
		return
	_hide_close_confirm()
	if _active_doc_id != "" and _docs.has(_active_doc_id):
		_last_active_doc_id = _active_doc_id
		var doc: Dictionary = _docs[_active_doc_id]
		if str(doc["kind"]) == "prefab":
			var editor: PrefabEditor = doc["editor"]
			editor.fly_camera.current = false
			editor.set_active(false)
		elif _pack_editor != null:
			_pack_editor.visible = false
	_active_doc_id = ""
	_open = false
	if _root != null:
		_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().gui_release_focus()
	if _previous_camera != null and is_instance_valid(_previous_camera):
		_previous_camera.current = true
	_previous_camera = null
	_restore_game_lights()
	closed.emit()


func open_prefab_document(prefab_name: String = "") -> Dictionary:
	_ensure_initialized()
	var query := prefab_name.strip_edges()
	if query == "":
		var blank_doc := new_prefab_document("")
		var blank_editor: PrefabEditor = blank_doc["editor"]
		return {
			"ok": true, "doc_id": str(blank_doc["id"]), "name": blank_editor.get_display_name(),
			"blocks": 0, "markers": 0, "loaded_id": "",
		}
	var was_open := _open
	_begin_open()
	var wanted_id := PrefabStore.sanitize_id(query)
	var wanted_lower := query.to_lower()
	for doc_id in _doc_order:
		var existing: Dictionary = _docs[doc_id]
		if str(existing["kind"]) != "prefab":
			continue
		var existing_editor: PrefabEditor = existing["editor"]
		var loaded := existing_editor.get_loaded_id()
		if loaded != "" and (loaded == wanted_id or existing_editor.get_display_name().to_lower() == wanted_lower):
			_activate_doc(doc_id)
			if not was_open:
				opened.emit()
			return {
				"ok": true, "doc_id": doc_id, "name": existing_editor.get_display_name(), "id": loaded,
				"blocks": existing_editor.stage.block_count(), "markers": existing_editor.stage.marker_count(),
				"marker_list": existing_editor.stage.markers.duplicate(true), "activated_existing": true,
			}
	var exists := false
	for entry_variant in PrefabStore.list_prefabs(prefab_dir):
		var entry: Dictionary = entry_variant
		if str(entry["id"]) == wanted_id or str(entry["name"]).to_lower() == wanted_lower:
			exists = true
			break
	if not exists:
		_toast("Prefab introuvable : « %s »" % query)
		if not was_open:
			_activate_doc(_last_active_doc_id if _docs.has(_last_active_doc_id) else "pack")
			opened.emit()
		return {"ok": false, "error": "Prefab introuvable : « %s »." % query}
	var active_prefab := _get_active_prefab_doc()
	var target_doc: Dictionary
	if not active_prefab.is_empty() and (active_prefab["editor"] as PrefabEditor).is_pristine():
		target_doc = active_prefab
	else:
		target_doc = _create_prefab_doc("prefab")
	var editor: PrefabEditor = target_doc["editor"]
	var result := editor.load_prefab_by_name(query)
	if bool(result.get("ok", false)):
		target_doc["loaded_id"] = str(result.get("id", wanted_id))
		result["doc_id"] = str(target_doc["id"])
		_activate_doc(str(target_doc["id"]))
	else:
		_toast(str(result.get("error", "Chargement impossible.")))
		if was_open and _active_doc_id == "":
			_activate_doc(str(target_doc["id"]))
	if not was_open:
		opened.emit()
	return result


func new_prefab_document(prefab_name: String = "") -> Dictionary:
	_ensure_initialized()
	var was_open := _open
	_begin_open()
	var clean := prefab_name.strip_edges()
	if clean == "":
		clean = _unique_new_prefab_name()
	var doc := _create_prefab_doc(clean)
	_activate_doc(str(doc["id"]))
	if not was_open:
		opened.emit()
	return doc


func close_document(doc_id: String) -> void:
	if doc_id == "pack" or not _docs.has(doc_id):
		return
	var doc: Dictionary = _docs[doc_id]
	if str(doc["kind"]) == "prefab" and (doc["editor"] as PrefabEditor).is_dirty():
		_show_close_confirm(doc_id)
		return
	_remove_document(doc_id)


# ---------------------------------------------------------------------------
# Document lifecycle
# ---------------------------------------------------------------------------

func _begin_open() -> void:
	if _open:
		return
	_open = true
	_previous_camera = get_viewport().get_camera_3d() if is_inside_tree() else null
	_isolate_game_lights()
	_root.visible = true
	_ensure_pack_doc()
	_refresh_tabs()


func _ensure_pack_doc() -> void:
	if _pack_editor != null:
		return
	_pack_editor = VoxelCreator.new()
	_pack_editor.name = "PackDocument"
	_doc_layer.add_child(_pack_editor)
	_apply_custom_pages()
	_pack_editor.setup(pack, true, TOP_BAR_HEIGHT)
	_pack_editor.visible = false
	_pack_editor.pack_saved.connect(_on_pack_creator_saved)
	_pack_editor.dirty_changed.connect(_on_pack_dirty_changed)
	_docs["pack"] = {"id": "pack", "kind": "pack", "ui": _pack_editor}
	_doc_order.append("pack")


func _create_prefab_doc(blank_name: String) -> Dictionary:
	_ensure_pack_doc()
	var doc_id := "prefab_%d" % _next_doc_serial
	_next_doc_serial += 1
	var editor := PrefabEditor.new()
	editor.name = doc_id
	_world_root.add_child(editor)
	editor.setup(pack, snapshot, prefab_dir, TOP_BAR_HEIGHT)
	var editor_ui := editor.build_ui()
	_doc_layer.add_child(editor_ui)
	editor.close_requested.connect(_on_editor_close_requested.bind(doc_id))
	editor.open_prefab_requested.connect(_on_editor_open_prefab_requested)
	editor.state_changed.connect(_on_editor_state_changed)
	editor.saved.connect(_on_editor_saved.bind(doc_id))
	var doc := {"id": doc_id, "kind": "prefab", "editor": editor, "ui": editor_ui}
	_docs[doc_id] = doc
	_doc_order.append(doc_id)
	editor.set_active(false)
	editor.initialize_blank(blank_name)
	return doc


func _activate_doc(doc_id: String) -> void:
	if not _docs.has(doc_id):
		return
	var previous_id := _active_doc_id
	if previous_id != "" and previous_id != doc_id and _docs.has(previous_id):
		var previous: Dictionary = _docs[previous_id]
		if str(previous["kind"]) == "pack":
			if _pack_editor != null:
				_pack_editor.visible = false
		else:
			var previous_editor: PrefabEditor = previous["editor"]
			previous_editor.fly_camera.current = false
			previous_editor.set_active(false)
	_active_doc_id = doc_id
	var doc: Dictionary = _docs[doc_id]
	if str(doc["kind"]) == "pack":
		if _pack_editor != null:
			_pack_editor.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if is_inside_tree():
			get_viewport().gui_release_focus()
		if _previous_camera != null and is_instance_valid(_previous_camera):
			_previous_camera.current = true
	else:
		var editor: PrefabEditor = doc["editor"]
		editor.set_active(true)
		editor.fly_camera.current = true
		editor.refresh_prefab_list()
	_last_active_doc_id = doc_id
	_refresh_tabs()
	active_document_changed.emit(doc_id)


func _remove_document(doc_id: String) -> void:
	if not _docs.has(doc_id) or doc_id == "pack":
		return
	var doc: Dictionary = _docs[doc_id]
	var was_active := _active_doc_id == doc_id
	if was_active:
		var index := _doc_order.find(doc_id)
		var next_id := "pack"
		if index > 0:
			next_id = _doc_order[index - 1]
		if next_id == doc_id:
			next_id = "pack"
		_active_doc_id = ""
		_activate_doc(next_id)
	if str(doc["kind"]) == "prefab":
		var editor: PrefabEditor = doc["editor"]
		editor.fly_camera.current = false
		editor.set_active(false)
		var ui_node: Control = doc["ui"]
		if ui_node != null and ui_node.get_parent() != null:
			ui_node.get_parent().remove_child(ui_node)
		if ui_node != null:
			ui_node.queue_free()
		_world_root.remove_child(editor)
		editor.queue_free()
	_docs.erase(doc_id)
	_doc_order.erase(doc_id)
	if _last_active_doc_id == doc_id:
		_last_active_doc_id = _active_doc_id if _active_doc_id != "" else "pack"
	_refresh_tabs()


func _get_active_prefab_doc() -> Dictionary:
	if _active_doc_id == "" or not _docs.has(_active_doc_id):
		return {}
	var doc: Dictionary = _docs[_active_doc_id]
	if str(doc["kind"]) != "prefab":
		return {}
	return doc


func _unique_new_prefab_name() -> String:
	var used: Dictionary = {}
	for doc_id in _doc_order:
		var doc: Dictionary = _docs[doc_id]
		if str(doc["kind"]) == "prefab":
			var editor: PrefabEditor = doc["editor"]
			used[editor.get_display_name().to_lower()] = true
			if editor.get_loaded_id() != "":
				used[editor.get_loaded_id()] = true
	for entry_variant in PrefabStore.list_prefabs(prefab_dir):
		used[str((entry_variant as Dictionary)["id"])] = true
	var base := "nouveau_prefab"
	if not used.has(base):
		return base
	var suffix := 2
	while used.has("%s_%d" % [base, suffix]):
		suffix += 1
	return "%s_%d" % [base, suffix]


# ---------------------------------------------------------------------------
# Signals from embedded editors
# ---------------------------------------------------------------------------

func _on_new_prefab_tab_pressed() -> void:
	new_prefab_document("")


func _on_pack_dirty_changed(_is_dirty: bool) -> void:
	_refresh_tabs()


func _on_pack_creator_saved(p_pack: VoxelContentPack) -> void:
	pack = p_pack
	snapshot = pack.build_snapshot(true)
	for doc_id in _doc_order:
		var doc: Dictionary = _docs[doc_id]
		if str(doc["kind"]) == "prefab":
			(doc["editor"] as PrefabEditor).on_pack_reloaded(pack, snapshot)
	_refresh_tabs()
	pack_saved.emit(pack)


func _on_editor_state_changed() -> void:
	_refresh_tabs()


func _on_editor_saved(summary: Dictionary, doc_id: String) -> void:
	if _docs.has(doc_id):
		(_docs[doc_id] as Dictionary)["loaded_id"] = str(summary.get("id", ""))
	for other_id in _doc_order:
		var doc: Dictionary = _docs[other_id]
		if str(doc["kind"]) == "prefab":
			(doc["editor"] as PrefabEditor).refresh_prefab_list()
	_refresh_tabs()
	prefab_saved.emit(str(summary.get("path", "")), str(summary.get("name", "")))


func _on_editor_open_prefab_requested(prefab_id: String) -> void:
	open_prefab_document(prefab_id)


func _on_editor_close_requested(_doc_id: String) -> void:
	pass


# ---------------------------------------------------------------------------
# Tabs / close confirmation / input
# ---------------------------------------------------------------------------

func _pack_tab_title() -> String:
	var pack_name := str(pack.manifest.get("name", "Pack")) if pack != null else "Pack"
	var dirty_mark := " ●" if _pack_editor != null and _pack_editor.dirty else ""
	return "Contenu · %s%s" % [pack_name, dirty_mark]


func _prefab_tab_title(editor: PrefabEditor) -> String:
	return "Prefab · %s%s" % [editor.get_display_name(), " ●" if editor.is_dirty() else ""]


func _refresh_tabs() -> void:
	if _tabs_box == null:
		return
	Ui.clear(_tabs_box)
	for doc_id in _doc_order:
		var doc: Dictionary = _docs[doc_id]
		if str(doc["kind"]) == "pack":
			_tabs_box.add_child(_make_tab(doc_id, _pack_tab_title(), doc_id == _active_doc_id, false))
		else:
			var editor: PrefabEditor = doc["editor"]
			_tabs_box.add_child(_make_tab(doc_id, _prefab_tab_title(editor), doc_id == _active_doc_id, true))


func _make_tab(doc_id: String, title: String, active: bool, closable: bool) -> Control:
	var wrap := HBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var tab := Button.new()
	tab.theme_type_variation = "TabButton"
	tab.toggle_mode = true
	tab.button_pressed = active
	tab.focus_mode = Control.FOCUS_NONE
	tab.text = title
	tab.clip_text = true
	tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tab.custom_minimum_size = Vector2(clampf(46.0 + float(title.length()) * 8.6, 130.0, 320.0), 38.0)
	tab.tooltip_text = title
	tab.pressed.connect(_activate_doc.bind(doc_id))
	wrap.add_child(tab)
	if closable:
		var close_btn := Button.new()
		close_btn.theme_type_variation = "ListButton"
		close_btn.focus_mode = Control.FOCUS_NONE
		close_btn.text = "×"
		close_btn.tooltip_text = "Fermer l'onglet"
		close_btn.custom_minimum_size = Vector2(26.0, 38.0)
		close_btn.pressed.connect(close_document.bind(doc_id))
		wrap.add_child(close_btn)
	return wrap


func _show_close_confirm(doc_id: String) -> void:
	if not _docs.has(doc_id):
		return
	_confirm_doc_id = doc_id
	var editor: PrefabEditor = (_docs[doc_id] as Dictionary)["editor"]
	_confirm_label.text = "Le prefab « %s » contient des modifications non enregistrées. Que faire avant de fermer cet onglet ?" % editor.get_display_name()
	_confirm_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_inside_tree():
		get_viewport().gui_release_focus()


func _hide_close_confirm() -> void:
	_confirm_doc_id = ""
	if _confirm_root != null:
		_confirm_root.visible = false
	if _open and _active_doc_id != "":
		var editor := get_active_prefab_editor()
		if editor != null:
			editor._update_capture_state()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_confirm_save_and_close() -> void:
	var doc_id := _confirm_doc_id
	_hide_close_confirm()
	if doc_id == "" or not _docs.has(doc_id):
		return
	var editor: PrefabEditor = (_docs[doc_id] as Dictionary)["editor"]
	var result := editor.save_current_prefab()
	if bool(result.get("ok", false)):
		_remove_document(doc_id)
	else:
		_toast("Échec de l'enregistrement : %s" % str(result.get("error", "erreur inconnue")))


func _on_confirm_discard() -> void:
	var doc_id := _confirm_doc_id
	_hide_close_confirm()
	if doc_id != "" and _docs.has(doc_id):
		_remove_document(doc_id)


func _input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE:
		if _confirm_root != null and _confirm_root.visible:
			_hide_close_confirm()
			get_viewport().set_input_as_handled()
			return
		var editor := get_active_prefab_editor()
		if editor != null and editor.handle_escape():
			get_viewport().set_input_as_handled()
			return
		close_studio()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time < 0.7 and _toast_label != null:
			_toast_label.modulate.a = clampf(_toast_time / 0.7, 0.0, 1.0)


func _toast(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_time = 3.4


# ---------------------------------------------------------------------------
# Isolation from host lighting
# ---------------------------------------------------------------------------

func _isolate_game_lights() -> void:
	_restore_game_lights()
	if not is_inside_tree():
		return
	for node in get_tree().root.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light == null or light == _sun or is_ancestor_of(light):
			continue
		if (light.light_cull_mask & PrefabStage.RENDER_LAYER) != 0:
			_masked_lights.append({"light": light, "mask": light.light_cull_mask})
			light.light_cull_mask = light.light_cull_mask & ~PrefabStage.RENDER_LAYER


func _restore_game_lights() -> void:
	for entry_variant in _masked_lights:
		var entry: Dictionary = entry_variant
		var light = entry.get("light")
		if light != null and is_instance_valid(light):
			(light as Light3D).light_cull_mask = int(entry["mask"])
	_masked_lights.clear()
