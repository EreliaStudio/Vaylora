class_name PrefabEditor
extends Node3D
## Prefab document editor used inside VoxelStudio (one instance per open prefab tab).
## Owns an empty PrefabStage (1x1 grid at y=0), a PrefabFlyCamera, the prefab HUD (creative
## inventory + 9-slot shortcut bar, oriented block placement with R/T, tagged markers with
## hidden notes) and saves data-only JSON prefabs under user://prefabs/.
## The editor does not own a CanvasLayer: VoxelStudio parents `build_ui()` into its shell and
## places this Node3D under its isolated world root (render layer 2, studio sun only).

signal close_requested()
signal open_prefab_requested(prefab_id: String)
signal state_changed()
signal saved(summary: Dictionary)

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const ThemeBuilder = preload("res://addons/voxel_framework/runtime/theme.gd")

const HOTBAR_SIZE := 9
const DEFAULT_HOTBAR := [8, 20, 21, 22, 23, 24, 15, 18, 17]
const HOTBAR_SHORT_NAMES := {
	8: "Brique", 20: "Mur pierre", 21: "Muret pierre", 22: "Mur bois", 23: "Muret bois",
	24: "Esc. pierre", 15: "Esc. bois", 18: "Pente pierre", 17: "Pente bois",
	11: "Dalle pierre", 13: "Poteau",
}
const DEFAULT_VIEW_POSITION := Vector3(9.0, 7.0, 12.0)
const DEFAULT_VIEW_YAW := 35.0
const DEFAULT_VIEW_PITCH := -27.0
const SUGGESTED_TAGS := ["anchor", "connection", "spawnA", "ChestA"]

var pack: VoxelContentPack
var snapshot: Dictionary = {}
var registry: VoxelRegistry
var stage: PrefabStage
var fly_camera: PrefabFlyCamera
var prefab_dir := PrefabStore.DEFAULT_DIR

var _active := false
var _loaded_id := ""
var _last_state_key := ""
var _top_inset := 58.0
var _pending_name := "prefab"
var _hotbar_ids: Array = []
var _selected_slot := 0
var _place_turns := 0
var _place_flip := false
var _mode := "blocks"
var _cursor_mode := false
var _target: Dictionary = {"hit": false, "kind": "none"}
var _defs_by_registry: Dictionary = {}
var _ghost_meshes: Dictionary = {}
var _ghost_key := ""
var _ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D
var _highlight: MeshInstance3D
var _highlight_material: StandardMaterial3D
var _marker_cursor: MeshInstance3D
var _marker_cursor_material: StandardMaterial3D

var _inventory_open := false
var _marker_dialog_open := false
var _editing_marker_id := -1
var _pending_marker_position := Vector3.ZERO
var _dirty := false
var _suppress_dirty := false
var _camera_initialized := false
var _toast_time := 0.0

var _ui_root: Control
var _hud_root: Control
var _name_edit: LineEdit
var _dirty_label: Label
var _placement_label: Label
var _mode_label: Label
var _target_label: Label
var _stats_label: Label
var _prefab_list_box: VBoxContainer
var _marker_list_box: VBoxContainer
var _markers_count_label: Label
var _hotbar_box: HBoxContainer
var _hotbar_hint: Label
var _toast_label: Label
var _crosshair: Control
var _inventory_root: Control
var _inventory_grid: GridContainer
var _inventory_hotbar: HBoxContainer
var _inventory_slot_label: Label
var _marker_dialog: Control
var _marker_dialog_title: Label
var _marker_dialog_pos: Label
var _marker_tag_edit: LineEdit
var _marker_text_edit: TextEdit
var _marker_dialog_error: Label
var _marker_delete_btn: Button


func _ready() -> void:
	_ensure_3d_initialized()


func _ensure_3d_initialized() -> void:
	if fly_camera != null:
		return
	visible = false
	fly_camera = PrefabFlyCamera.new()
	fly_camera.name = "FlyCamera"
	fly_camera.current = false
	fly_camera.environment = _build_environment()
	add_child(fly_camera)
	stage = PrefabStage.new()
	stage.name = "PrefabStage"
	add_child(stage)
	stage.changed.connect(_on_stage_changed)
	_build_cursor_meshes()


func _build_environment() -> Environment:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#0B1E3A")
	sky_material.sky_horizon_color = Color("#3E6FA8")
	sky_material.ground_horizon_color = Color("#27405F")
	sky_material.ground_bottom_color = Color("#070C15")
	sky_material.sun_angle_max = 30.0
	sky_material.sun_curve = 0.15
	sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = false
	return env


func _build_cursor_meshes() -> void:
	_ghost = MeshInstance3D.new()
	_ghost.name = "GhostPreview"
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.layers = PrefabStage.RENDER_LAYER
	_ghost.visible = false
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.albedo_color = Color(0.3, 0.8, 1.0, 0.42)
	_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost.material_override = _ghost_material
	add_child(_ghost)

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(1.004, 1.004, 1.004)
	_highlight = MeshInstance3D.new()
	_highlight.name = "CellHighlight"
	_highlight.mesh = box_mesh
	_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_highlight.layers = PrefabStage.RENDER_LAYER
	_highlight.visible = false
	_highlight_material = StandardMaterial3D.new()
	_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight_material.albedo_color = Color(1.0, 0.42, 0.42, 0.28)
	_highlight.material_override = _highlight_material
	add_child(_highlight)

	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = 0.14
	marker_mesh.height = 0.32
	marker_mesh.radial_segments = 12
	marker_mesh.rings = 6
	_marker_cursor = MeshInstance3D.new()
	_marker_cursor.name = "MarkerCursor"
	_marker_cursor.mesh = marker_mesh
	_marker_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker_cursor.layers = PrefabStage.RENDER_LAYER
	_marker_cursor.visible = false
	_marker_cursor_material = StandardMaterial3D.new()
	_marker_cursor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker_cursor_material.albedo_color = Color("#FBBF24")
	_marker_cursor_material.no_depth_test = true
	_marker_cursor.material_override = _marker_cursor_material
	add_child(_marker_cursor)


# ---------------------------------------------------------------------------
# Setup / activation / content
# ---------------------------------------------------------------------------

func setup(p_pack: VoxelContentPack, p_snapshot: Dictionary, p_prefab_dir: String = PrefabStore.DEFAULT_DIR, p_top_inset: float = 58.0) -> void:
	_ensure_3d_initialized()
	prefab_dir = p_prefab_dir
	_top_inset = p_top_inset
	_suppress_dirty = true
	_configure_content(p_pack, p_snapshot)
	_suppress_dirty = false


func on_pack_reloaded(p_pack: VoxelContentPack, p_snapshot: Dictionary) -> void:
	_suppress_dirty = true
	_configure_content(p_pack, p_snapshot)
	_suppress_dirty = false
	_ghost_key = ""
	_ghost_meshes.clear()
	_refresh_all_ui()


func refresh_prefab_list() -> void:
	_refresh_prefab_list()


func get_prefab_info() -> Dictionary:
	return {
		"name": get_display_name(),
		"id": _loaded_id,
		"blocks": stage.block_count() if stage != null else 0,
		"markers": stage.marker_count() if stage != null else 0,
		"dirty": _dirty,
		"marker_list": stage.markers.duplicate(true) if stage != null else [],
	}


func is_dirty() -> bool:
	return _dirty


func get_display_name() -> String:
	if _name_edit != null:
		var clean := _name_edit.text.strip_edges()
		return clean if clean != "" else "prefab"
	return _pending_name


func get_loaded_id() -> String:
	return _loaded_id


func is_pristine() -> bool:
	return stage != null and stage.block_count() == 0 and stage.marker_count() == 0 and not _dirty and _loaded_id == ""


func set_prefab_name(new_name: String) -> void:
	var clean := new_name.strip_edges()
	if clean == "":
		clean = "prefab"
	_set_name_text(clean)
	if not _suppress_dirty:
		_dirty = true
	_refresh_dirty_indicator()


func set_active(active: bool) -> void:
	_active = active
	visible = active
	if _ui_root != null:
		_ui_root.visible = active
	if not active:
		if fly_camera != null:
			fly_camera.set_controls_enabled(false)
			fly_camera.velocity = Vector3.ZERO
		_hide_cursor_meshes()
		if is_inside_tree():
			get_viewport().gui_release_focus()
	_update_capture_state()


func handle_escape() -> bool:
	if _marker_dialog_open:
		_close_marker_dialog()
		return true
	if _inventory_open:
		_close_inventory()
		return true
	if _cursor_mode:
		_set_cursor_mode(false)
		return true
	return false


func _set_name_text(text: String) -> void:
	_pending_name = text
	if _name_edit != null:
		_name_edit.text = text


func _notify_state() -> void:
	var key := "%s|%s" % [get_display_name(), "1" if _dirty else "0"]
	if key != _last_state_key:
		_last_state_key = key
		state_changed.emit()


func _hide_cursor_meshes() -> void:
	if _ghost != null:
		_ghost.visible = false
	if _highlight != null:
		_highlight.visible = false
	if _marker_cursor != null:
		_marker_cursor.visible = false


func _configure_content(p_pack: VoxelContentPack, p_snapshot: Dictionary) -> void:
	pack = p_pack
	if p_snapshot.is_empty() and pack != null:
		p_snapshot = pack.build_snapshot(true)
	snapshot = p_snapshot
	registry = snapshot.get("registry", null)
	_defs_by_registry.clear()
	if pack != null:
		for voxel_key in pack.voxel_defs:
			var def: Dictionary = pack.voxel_defs[voxel_key]
			var rid := int(def.get("registry_id", 0))
			if rid > 0:
				_defs_by_registry[rid] = def
	if stage != null:
		stage.setup(registry)
	if _hotbar_ids.is_empty():
		_init_hotbar()
	else:
		for i in HOTBAR_SIZE:
			var rid := int(_hotbar_ids[i])
			if rid != 0 and not _defs_by_registry.has(rid):
				_hotbar_ids[i] = 0
	_selected_slot = clampi(_selected_slot, 0, HOTBAR_SIZE - 1)
	_ghost_meshes.clear()
	_ghost_key = ""


func _init_hotbar() -> void:
	_hotbar_ids.clear()
	for i in HOTBAR_SIZE:
		var rid := int(DEFAULT_HOTBAR[i]) if i < DEFAULT_HOTBAR.size() else 0
		_hotbar_ids.append(rid if _defs_by_registry.has(rid) else 0)


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Tab/Ctrl+S are handled before GUI focus so they always work, even while the name field
	# or a dialog text field owns the keyboard focus. Escape is routed by VoxelStudio through
	# `handle_escape()`.
	if not _active or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.ctrl_pressed and key.physical_keycode == KEY_S and not _marker_dialog_open:
		_save_prefab()
		get_viewport().set_input_as_handled()
		return
	if key.physical_keycode == KEY_TAB and not _inventory_open and not _marker_dialog_open:
		_set_cursor_mode(not _cursor_mode)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if _marker_dialog_open:
			return
		if key.physical_keycode == KEY_E:
			if _inventory_open:
				_close_inventory()
			else:
				_open_inventory()
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
			_select_slot(int(key.physical_keycode - KEY_1))
			get_viewport().set_input_as_handled()
			return
		if _inventory_open or _cursor_mode:
			return
		match key.physical_keycode:
			KEY_M:
				_set_mode("markers" if _mode == "blocks" else "blocks")
				get_viewport().set_input_as_handled()
			KEY_R:
				_place_turns = (_place_turns + 1) % 4
				_ghost_key = ""
				_refresh_placement_labels()
				get_viewport().set_input_as_handled()
			KEY_T:
				_place_flip = not _place_flip
				_ghost_key = ""
				_refresh_placement_labels()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if _inventory_open or _marker_dialog_open or _cursor_mode:
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_handle_left_click()
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_handle_right_click()
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_UP:
				_cycle_slot(-1)
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				_cycle_slot(1)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _active:
		return
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time < 0.7:
			_toast_label.modulate.a = clampf(_toast_time / 0.7, 0.0, 1.0)
	var aiming := not _inventory_open and not _marker_dialog_open and not _cursor_mode
	if not aiming:
		_hide_cursor_meshes()
		_target = {"hit": false, "kind": "none"}
		if _target_label != null:
			_target_label.text = "Cible : —"
		return
	# The editor root sits under the studio's offset world root: aim in local coordinates so
	# cells, ghosts and raycast targets share the stage coordinate space.
	var origin := fly_camera.position
	var direction := -fly_camera.transform.basis.z
	_target = stage.raycast(origin, direction, PrefabStage.RAY_DISTANCE)
	_update_cursor_preview()
	_update_target_label()


func _update_capture_state() -> void:
	var gameplay := _active and not _inventory_open and not _marker_dialog_open and not _cursor_mode
	if fly_camera != null:
		fly_camera.set_controls_enabled(gameplay)
	if _active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if gameplay else Input.MOUSE_MODE_VISIBLE
		if gameplay:
			get_viewport().gui_release_focus()
	if _crosshair != null:
		_crosshair.visible = _active and gameplay
	if not gameplay:
		_hide_cursor_meshes()
	_refresh_placement_labels()


# ---------------------------------------------------------------------------
# Aiming / placement / breaking / markers
# ---------------------------------------------------------------------------

func _selected_voxel_id() -> int:
	if _selected_slot >= 0 and _selected_slot < _hotbar_ids.size():
		return int(_hotbar_ids[_selected_slot])
	return 0


func _select_slot(index: int) -> void:
	if index < 0 or index >= HOTBAR_SIZE:
		return
	_selected_slot = index
	_ghost_key = ""
	_refresh_hotbar()
	_refresh_placement_labels()
	if _inventory_open:
		_refresh_inventory_hotbar()


func _cycle_slot(direction: int) -> void:
	_select_slot(posmod(_selected_slot + direction, HOTBAR_SIZE))


func _set_mode(new_mode: String) -> void:
	_mode = "markers" if new_mode == "markers" else "blocks"
	_ghost.visible = false
	_highlight.visible = false
	_marker_cursor.visible = false
	_ghost_key = ""
	_refresh_placement_labels()


func _set_cursor_mode(enabled: bool) -> void:
	_cursor_mode = enabled
	_update_capture_state()


func _update_cursor_preview() -> void:
	_ghost.visible = false
	_highlight.visible = false
	_marker_cursor.visible = false
	if not bool(_target.get("hit", false)):
		return
	if _mode == "blocks":
		var target_cell: Vector3i = _target.get("target_cell", Vector3i.ZERO)
		var rid := _selected_voxel_id()
		var can_place := rid > 0 and stage.in_bounds(target_cell) and not stage.cells.has(target_cell) and _defs_by_registry.has(rid)
		if can_place:
			var orient := (_place_turns & 3) | (4 if _place_flip else 0)
			var key := "%d:%d" % [rid, orient]
			if key != _ghost_key or _ghost.mesh == null:
				_ghost.mesh = _ghost_mesh(rid, orient)
				_ghost_key = key
			_ghost.position = Vector3(target_cell.x, target_cell.y, target_cell.z)
			_ghost.visible = _ghost.mesh != null
		else:
			var center := _hit_cell_center(_target)
			_highlight_material.albedo_color = Color(1.0, 0.42, 0.42, 0.28)
			_highlight.position = center
			_highlight.visible = true
	else:
		var marker_pos := stage.marker_position_for_hit(_target)
		_marker_cursor.position = marker_pos
		_marker_cursor.visible = true
		var center := _hit_cell_center(_target)
		_highlight_material.albedo_color = Color(0.98, 0.75, 0.14, 0.22)
		_highlight.position = center
		_highlight.visible = true


func _hit_cell_center(hit: Dictionary) -> Vector3:
	var cell: Vector3i = hit.get("cell", Vector3i.ZERO)
	if str(hit.get("kind", "")) == "grid":
		return Vector3(cell.x + 0.5, 0.5, cell.z + 0.5)
	return Vector3(cell.x + 0.5, cell.y + 0.5, cell.z + 0.5)


func _ghost_mesh(rid: int, orient: int) -> ArrayMesh:
	var key := "%d:%d" % [rid, orient]
	if _ghost_meshes.has(key):
		return _ghost_meshes[key]
	if registry == null:
		return null
	var definition := registry.get_definition(rid)
	if definition == null:
		return null
	var mesh: ArrayMesh = registry.build_definition_mesh(definition, orient)
	_ghost_meshes[key] = mesh
	return mesh


func _update_target_label() -> void:
	if _target_label == null:
		return
	if not bool(_target.get("hit", false)):
		_target_label.text = "Cible : —"
		return
	var cell: Vector3i = _target.get("cell", Vector3i.ZERO)
	if str(_target.get("kind", "")) == "voxel":
		_target_label.text = "Cible : bloc (%d, %d, %d)" % [cell.x, cell.y, cell.z]
	else:
		_target_label.text = "Cible : grille (%d, %d) · y=0" % [cell.x, cell.z]


func _handle_left_click() -> void:
	if not bool(_target.get("hit", false)):
		return
	if _mode == "blocks":
		if str(_target.get("kind", "")) == "voxel":
			var cell: Vector3i = _target["cell"]
			if stage.remove_voxel(cell):
				_toast("Bloc retiré en (%d, %d, %d)" % [cell.x, cell.y, cell.z])
	else:
		var marker_id := _marker_near_crosshair()
		if marker_id >= 0:
			_open_marker_dialog_for_id(marker_id)
		else:
			_toast("Visez un marqueur pour l'éditer · clic droit pour en poser un")


func _handle_right_click() -> void:
	if not bool(_target.get("hit", false)):
		return
	if _mode == "blocks":
		var target_cell: Vector3i = _target.get("target_cell", Vector3i.ZERO)
		var rid := _selected_voxel_id()
		if rid <= 0:
			_toast("Aucun bloc sélectionné · E pour ouvrir l'inventaire créatif")
			return
		if not stage.in_bounds(target_cell):
			_toast("Hors de la grille (x/z de -%d à %d, y de 0 à %d)" % [PrefabStage.GRID_HALF, PrefabStage.GRID_HALF - 1, PrefabStage.MAX_Y - 1])
			return
		if stage.cells.has(target_cell):
			_toast("Case déjà occupée")
			return
		if stage.set_voxel(target_cell, rid, _place_turns, _place_flip):
			_refresh_placement_labels()
	else:
		_open_marker_dialog_new(stage.marker_position_for_hit(_target))


func _marker_near_crosshair() -> int:
	var viewport_size := get_viewport().get_visible_rect().size
	var center := viewport_size * 0.5
	var best_id := -1
	var best_dist := 48.0
	for marker_variant in stage.markers:
		var marker: Dictionary = marker_variant
		var world_pos: Vector3 = to_global(marker["position"] + Vector3(0.0, 0.25, 0.0))
		if fly_camera.is_position_behind(world_pos):
			continue
		var screen := fly_camera.unproject_position(world_pos)
		var dist := screen.distance_to(center)
		if dist < best_dist:
			best_dist = dist
			best_id = int(marker["id"])
	return best_id


# ---------------------------------------------------------------------------
# Marker dialog
# ---------------------------------------------------------------------------

func _open_marker_dialog_new(world_position: Vector3) -> void:
	if _inventory_open:
		_close_inventory(false)
	_editing_marker_id = -1
	_pending_marker_position = world_position
	_marker_dialog_title.text = "Nouveau marqueur"
	_marker_dialog_pos.text = "Position : (%.2f, %.2f, %.2f)" % [world_position.x, world_position.y, world_position.z]
	_marker_tag_edit.text = ""
	_marker_text_edit.text = ""
	_marker_dialog_error.text = ""
	_marker_delete_btn.visible = false
	_show_marker_dialog()


func _open_marker_dialog_for_id(marker_id: int) -> void:
	var marker := stage.get_marker(marker_id)
	if marker.is_empty():
		return
	if _inventory_open:
		_close_inventory(false)
	_editing_marker_id = marker_id
	var world_position: Vector3 = marker["position"]
	_pending_marker_position = world_position
	_marker_dialog_title.text = "Modifier le marqueur"
	_marker_dialog_pos.text = "Position : (%.2f, %.2f, %.2f)" % [world_position.x, world_position.y, world_position.z]
	_marker_tag_edit.text = str(marker["tag"])
	_marker_text_edit.text = str(marker["text"])
	_marker_dialog_error.text = ""
	_marker_delete_btn.visible = true
	_show_marker_dialog()


func _show_marker_dialog() -> void:
	_marker_dialog_open = true
	_marker_dialog.visible = true
	_update_capture_state()
	_marker_tag_edit.grab_focus()
	_marker_tag_edit.select_all()


func _close_marker_dialog() -> void:
	_marker_dialog_open = false
	_editing_marker_id = -1
	if _marker_dialog != null:
		_marker_dialog.visible = false
	_update_capture_state()


func _on_marker_tag_selected(tag: String) -> void:
	_marker_tag_edit.text = tag
	_marker_tag_edit.grab_focus()
	_marker_tag_edit.caret_column = tag.length()


func _on_marker_save_pressed() -> void:
	var tag := _marker_tag_edit.text.strip_edges()
	if tag == "":
		_marker_dialog_error.text = "Le tag est obligatoire (ex. anchor, spawnA, ChestA)."
		_marker_tag_edit.grab_focus()
		return
	var text := _marker_text_edit.text
	if _editing_marker_id >= 0:
		var updated := stage.update_marker(_editing_marker_id, tag, text)
		_close_marker_dialog()
		if updated:
			_toast("Marqueur mis à jour : %s" % tag)
	else:
		stage.add_marker(_pending_marker_position, tag, text)
		_close_marker_dialog()
		_toast("Marqueur ajouté : %s" % tag)


func _on_marker_delete_pressed() -> void:
	if _editing_marker_id >= 0:
		var marker := stage.get_marker(_editing_marker_id)
		var tag := str(marker.get("tag", "marqueur"))
		if stage.remove_marker(_editing_marker_id):
			_toast("Marqueur supprimé : %s" % tag)
	_close_marker_dialog()


# ---------------------------------------------------------------------------
# Inventory / hotbar assignments
# ---------------------------------------------------------------------------

func _open_inventory() -> void:
	if not _active:
		return
	_cursor_mode = false
	_inventory_open = true
	_inventory_root.visible = true
	_refresh_inventory()
	_update_capture_state()


func _close_inventory(update_capture := true) -> void:
	if not _inventory_open:
		return
	_inventory_open = false
	if _inventory_root != null:
		_inventory_root.visible = false
	if update_capture:
		_update_capture_state()


func _assign_hotbar_slot(index: int, rid: int) -> void:
	if index < 0 or index >= HOTBAR_SIZE:
		return
	if rid != 0 and not _defs_by_registry.has(rid):
		return
	while _hotbar_ids.size() < HOTBAR_SIZE:
		_hotbar_ids.append(0)
	_hotbar_ids[index] = rid
	if index == _selected_slot:
		_ghost_key = ""
	_refresh_hotbar()
	_refresh_placement_labels()
	if _inventory_open:
		_refresh_inventory_hotbar()
		_refresh_inventory_slot_label()


func _on_inventory_item_pressed(rid: int) -> void:
	_assign_hotbar_slot(_selected_slot, rid)


func _on_inventory_slot_pressed(index: int) -> void:
	_select_slot(index)


func _on_inventory_clear_slot_pressed() -> void:
	_assign_hotbar_slot(_selected_slot, 0)


func _refresh_inventory() -> void:
	if _inventory_grid == null:
		return
	Ui.clear(_inventory_grid)
	var ids: Array = _defs_by_registry.keys()
	ids.sort()
	for rid_variant in ids:
		var rid := int(rid_variant)
		var def: Dictionary = _defs_by_registry[rid]
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(172, 58)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var render_info: Dictionary = def.get("render", {}) if def.get("render", null) is Dictionary else {}
		button.tooltip_text = "%s (ID %d · forme %s · matériau %s)" % [str(def.get("name", "Voxel")), rid, str(render_info.get("shape", "")), str(def.get("material", ""))]
		button.pressed.connect(_on_inventory_item_pressed.bind(rid))
		_fill_item_button(button, def)
		_inventory_grid.add_child(button)
	_refresh_inventory_hotbar()
	_refresh_inventory_slot_label()


func _fill_item_button(button: Button, def: Dictionary) -> void:
	for child in button.get_children():
		button.remove_child(child)
		child.queue_free()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(margin)
	var row := Ui.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var icon := _make_icon(def, 34.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var column := Ui.vbox(1)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	var name_label := Ui.label(str(def.get("name", "Voxel")), "BoldLabel")
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_label)
	var render_info: Dictionary = def.get("render", {}) if def.get("render", null) is Dictionary else {}
	var sub := Ui.muted("%s · #%d" % [str(render_info.get("shape", "cube")), int(def.get("registry_id", 0))])
	sub.add_theme_font_size_override("font_size", 10)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(sub)


func _make_icon(def: Dictionary, icon_size: float) -> Control:
	var material_id := str(def.get("material", "")) if def.get("material", null) is String else ""
	var tile := _primary_tile(def)
	var material_def: Dictionary = pack.material_defs.get(material_id, {}) if pack != null else {}
	var atlas_def: Dictionary = material_def.get("atlas", {}) if material_def.get("atlas", null) is Dictionary else {}
	var columns := maxi(1, int(atlas_def.get("columns", 1)))
	var rows := maxi(1, int(atlas_def.get("rows", 1)))
	var texture: Texture2D = pack.material_texture(material_id) if pack != null and material_id != "" else null
	if texture != null and tile >= 0:
		var tile_w := float(texture.get_width()) / float(columns)
		var tile_h := float(texture.get_height()) / float(rows)
		var col := tile % columns
		var row := tile / columns
		var atlas_tex := AtlasTexture.new()
		atlas_tex.atlas = texture
		atlas_tex.region = Rect2(col * tile_w, row * tile_h, tile_w, tile_h)
		atlas_tex.filter_clip = true
		var rect := TextureRect.new()
		rect.texture = atlas_tex
		rect.custom_minimum_size = Vector2(icon_size, icon_size)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return rect
	var swatch := ColorRect.new()
	var tint: Array = material_def.get("tint", [0.7, 0.76, 0.86, 1.0]) if material_def.get("tint", null) is Array else [0.7, 0.76, 0.86, 1.0]
	swatch.color = VoxelContentPack.color_of(tint)
	swatch.custom_minimum_size = Vector2(icon_size, icon_size)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return swatch


func _primary_tile(def: Dictionary) -> int:
	if pack == null:
		return -1
	var render_info: Dictionary = def.get("render", {}) if def.get("render", null) is Dictionary else {}
	var shape_id := str(render_info.get("shape", ""))
	var shape: VoxelShape = pack.shape_resource(shape_id)
	var slots: Dictionary = def.get("slots", {}) if def.get("slots", null) is Dictionary else {}
	var preferred: Array = []
	if shape != null:
		for slot in shape.get_slots():
			preferred.append(str(slot))
	if preferred.has("top"):
		preferred.erase("top")
		preferred.push_front("top")
	if preferred.has("side"):
		preferred.erase("side")
		preferred.insert(1 if not preferred.is_empty() else 0, "side")
	for slot in preferred:
		var cfg = slots.get(str(slot), null)
		if cfg is Dictionary and (cfg as Dictionary).has("tile"):
			return int((cfg as Dictionary)["tile"])
	return -1

func _short_name(rid: int) -> String:
	if HOTBAR_SHORT_NAMES.has(rid):
		return str(HOTBAR_SHORT_NAMES[rid])
	if _defs_by_registry.has(rid):
		return str(_defs_by_registry[rid].get("name", "Voxel"))
	return "Vide"


func _refresh_inventory_slot_label() -> void:
	if _inventory_slot_label == null:
		return
	var rid := _selected_voxel_id()
	var name := _short_name(rid) if rid > 0 else "vide"
	_inventory_slot_label.text = "Emplacement sélectionné : %d — %s  (touches 1–9 ou clic sur la barre)" % [_selected_slot + 1, name]


# ---------------------------------------------------------------------------
# Prefab files
# ---------------------------------------------------------------------------

func initialize_blank(prefab_name: String = "prefab") -> void:
	var clean := prefab_name.strip_edges()
	if clean == "":
		clean = "prefab"
	_suppress_dirty = true
	stage.clear_all()
	_loaded_id = ""
	_set_name_text(clean)
	_suppress_dirty = false
	_dirty = false
	_ghost_key = ""
	_reset_transient_ui()
	if not _camera_initialized:
		fly_camera.set_view(DEFAULT_VIEW_POSITION, deg_to_rad(DEFAULT_VIEW_YAW), deg_to_rad(DEFAULT_VIEW_PITCH))
		_camera_initialized = true
	_refresh_all_ui()
	_update_capture_state()
	_notify_state()


func new_prefab(prefab_name: String = "prefab") -> void:
	initialize_blank(prefab_name)


func _reset_transient_ui() -> void:
	_inventory_open = false
	_marker_dialog_open = false
	_cursor_mode = false
	_editing_marker_id = -1
	_target = {"hit": false, "kind": "none"}
	if _inventory_root != null:
		_inventory_root.visible = false
	if _marker_dialog != null:
		_marker_dialog.visible = false
	_hide_cursor_meshes()


func _load_prefab_path(path: String) -> Dictionary:
	var loaded := PrefabStore.load_file(path)
	if not bool(loaded.get("ok", false)):
		var load_error := str(loaded.get("error", "erreur"))
		_toast("Chargement impossible : %s" % load_error)
		return {"ok": false, "error": load_error}
	var data: Dictionary = loaded["data"]
	_suppress_dirty = true
	_set_name_text(str(data.get("name", "prefab")))
	var errors := stage.from_data(data)
	_suppress_dirty = false
	_loaded_id = str(data.get("id", PrefabStore.sanitize_id(str(data.get("name", "prefab")))))
	_dirty = false
	_ghost_key = ""
	_reset_transient_ui()
	_refresh_dirty_indicator()
	_refresh_counts()
	_refresh_marker_list()
	var message := "Prefab chargé : %s (%d blocs, %d marqueurs)" % [str(data.get("name", "")), stage.block_count(), stage.marker_count()]
	if not errors.is_empty():
		message += " · %d avertissement(s)" % errors.size()
	_toast(message)
	var result := {
		"ok": true, "id": _loaded_id, "name": str(data.get("name", "")), "blocks": stage.block_count(),
		"markers": stage.marker_count(), "errors": errors, "marker_list": stage.markers.duplicate(true),
		"path": path,
	}
	_notify_state()
	return result


func load_prefab_by_name(query: String) -> Dictionary:
	var clean := query.strip_edges()
	if clean == "":
		return {"ok": false, "error": "Nom de prefab manquant."}
	var wanted_id := PrefabStore.sanitize_id(clean)
	var wanted_lower := clean.to_lower()
	var match_path := ""
	for entry_variant in PrefabStore.list_prefabs(prefab_dir):
		var entry: Dictionary = entry_variant
		if str(entry["id"]) == wanted_id or str(entry["name"]).to_lower() == wanted_lower:
			match_path = str(entry["path"])
			break
	if match_path == "":
		return {"ok": false, "error": "Prefab introuvable : « %s »." % clean}
	return _load_prefab_path(match_path)


func clear_current_prefab() -> void:
	if stage == null:
		return
	_suppress_dirty = true
	stage.clear_all()
	_suppress_dirty = false
	_dirty = true
	_ghost_key = ""
	_reset_transient_ui()
	_refresh_dirty_indicator()
	_refresh_counts()
	_refresh_marker_list()
	_toast("Prefab vidé")
	_notify_state()


func _on_clear_pressed() -> void:
	clear_current_prefab()


func _save_prefab() -> Dictionary:
	if stage == null:
		return {"ok": false, "error": "Éditeur de prefab non initialisé."}
	if _name_edit == null:
		return {"ok": false, "error": "Interface de l'éditeur non construite."}
	var prefab_name := _name_edit.text.strip_edges()
	if prefab_name == "":
		prefab_name = "prefab"
		_name_edit.text = prefab_name
	var data := stage.to_data(prefab_name)
	var result := PrefabStore.save_data(data, prefab_dir)
	if bool(result.get("ok", false)):
		_dirty = false
		_loaded_id = str(result.get("id", ""))
		_refresh_dirty_indicator()
		_refresh_prefab_list()
		var summary := {
			"ok": true, "path": str(result["path"]), "id": _loaded_id,
			"name": prefab_name, "blocks": stage.block_count(), "markers": stage.marker_count(),
		}
		_toast("Enregistré : %s (%d blocs, %d marqueurs)" % [str(summary["path"]), int(summary["blocks"]), int(summary["markers"])])
		saved.emit(summary)
		_notify_state()
		return summary
	var error := str(result.get("error", "erreur inconnue"))
	_toast("Échec de l'enregistrement : %s" % error)
	return {"ok": false, "error": error}


func save_current_prefab() -> Dictionary:
	return _save_prefab()


func save_prefab_as(prefab_name: String = "") -> Dictionary:
	var clean := prefab_name.strip_edges()
	if clean != "" and _name_edit != null:
		_name_edit.text = clean
	return _save_prefab()


func _on_name_changed(_new_text: String) -> void:
	if _suppress_dirty or not _active:
		return
	_dirty = true
	_refresh_dirty_indicator()


# ---------------------------------------------------------------------------
# Stage change callbacks / refresh
# ---------------------------------------------------------------------------

func _on_stage_changed() -> void:
	if stage == null:
		return
	_refresh_counts()
	_refresh_marker_list()
	if not _suppress_dirty:
		_dirty = true
		_refresh_dirty_indicator()


func _refresh_all_ui() -> void:
	if _ui_root == null:
		return
	_refresh_counts()
	_refresh_prefab_list()
	_refresh_marker_list()
	_refresh_hotbar()
	_refresh_placement_labels()
	_refresh_dirty_indicator()
	_update_target_label()
	if _inventory_open:
		_refresh_inventory()


func _refresh_counts() -> void:
	if _stats_label != null:
		_stats_label.text = "Blocs : %d · Marqueurs : %d" % [stage.block_count(), stage.marker_count()]
	if _markers_count_label != null:
		_markers_count_label.text = "MARQUEURS (%d)" % stage.marker_count()


func _refresh_dirty_indicator() -> void:
	if _dirty_label == null:
		return
	if _dirty:
		_dirty_label.text = "● non enregistré"
		_dirty_label.add_theme_color_override("font_color", Color("#FBBF24"))
	else:
		_dirty_label.text = "✓ enregistré"
		_dirty_label.add_theme_color_override("font_color", Color("#7389A8"))
	_notify_state()


func _refresh_placement_labels() -> void:
	if _placement_label != null:
		if _mode == "blocks":
			var rid := _selected_voxel_id()
			var block_name := "— aucun bloc —"
			if rid > 0 and _defs_by_registry.has(rid):
				block_name = str(_defs_by_registry[rid].get("name", "Voxel"))
			_placement_label.text = "Bloc : %s\nRotation %d° · %s" % [block_name, _place_turns * 90, "inversé verticalement" if _place_flip else "sens normal"]
		else:
			_placement_label.text = "Marqueur : clic droit pour poser\nClic gauche sur un marqueur pour l'éditer"
	if _mode_label != null:
		_mode_label.text = "Mode : %s%s" % ["BLOCS" if _mode == "blocks" else "MARQUEURS", " · curseur UI actif (Tab)" if _cursor_mode else ""]
	if _hotbar_hint != null:
		var hint := "Clic gauche : casser · Clic droit : poser · R : tourner · T : inverser verticalement · E : inventaire · M : mode marqueurs · Tab : curseur UI · Échap : fermer le studio"
		if _cursor_mode:
			hint = "Curseur UI actif : cliquez les panneaux (préfabriqués, marqueurs, nom, enregistrer) · Tab pour reprendre le vol"
		_hotbar_hint.text = hint


func _refresh_hotbar() -> void:
	if _hotbar_box == null:
		return
	Ui.clear(_hotbar_box)
	while _hotbar_ids.size() < HOTBAR_SIZE:
		_hotbar_ids.append(0)
	for i in HOTBAR_SIZE:
		_hotbar_box.add_child(_make_hud_hotbar_slot(i))
	if _inventory_open:
		_refresh_inventory_hotbar()


func _make_hud_hotbar_slot(index: int) -> Control:
	var selected := index == _selected_slot
	var rid := int(_hotbar_ids[index])
	var panel := PanelContainer.new()
	panel.theme_type_variation = "InspectorPanel" if selected else "CalloutPanel"
	panel.custom_minimum_size = Vector2(130, 40)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := Ui.hbox(5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var key_label := Ui.label(str(index + 1), "CalloutLabel" if selected else "MutedLabel")
	key_label.add_theme_font_size_override("font_size", 12)
	key_label.custom_minimum_size.x = 12
	key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(key_label)
	if rid > 0 and _defs_by_registry.has(rid):
		var icon := _make_icon(_defs_by_registry[rid], 22.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	var name_label := Ui.label(_short_name(rid) if rid > 0 else "— vide —", "CalloutLabel" if selected else "BodyLabel")
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.add_theme_color_override("font_color", Color("#EAF6FF") if selected else Color("#BBCDE4"))
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.custom_minimum_size.x = 66
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_label)
	return panel


func _refresh_inventory_hotbar() -> void:
	if _inventory_hotbar == null:
		return
	Ui.clear(_inventory_hotbar)
	while _hotbar_ids.size() < HOTBAR_SIZE:
		_hotbar_ids.append(0)
	for i in HOTBAR_SIZE:
		var selected := i == _selected_slot
		var rid := int(_hotbar_ids[i])
		var button := Button.new()
		button.theme_type_variation = "TabButton"
		button.toggle_mode = true
		button.button_pressed = selected
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(98, 54)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_inventory_slot_pressed.bind(i))
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 4)
		margin.add_theme_constant_override("margin_right", 4)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 4)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(margin)
		var column := Ui.vbox(2)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(column)
		var top_row := Ui.hbox(4)
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(top_row)
		var key_label := Ui.muted(str(i + 1))
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(key_label)
		if rid > 0 and _defs_by_registry.has(rid):
			var icon := _make_icon(_defs_by_registry[rid], 20.0)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			top_row.add_child(icon)
		var name_label := Ui.label(_short_name(rid) if rid > 0 else "— vide —", "BodyLabel")
		name_label.add_theme_font_size_override("font_size", 10)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(name_label)
		_inventory_hotbar.add_child(button)


func _refresh_prefab_list() -> void:
	if _prefab_list_box == null:
		return
	Ui.clear(_prefab_list_box)
	var prefabs := PrefabStore.list_prefabs(prefab_dir)
	if prefabs.is_empty():
		var empty := Ui.wrapped_muted("Aucun prefab enregistré.\nUtilise « Enregistrer » (ou Ctrl+S).")
		_prefab_list_box.add_child(empty)
		return
	for prefab_variant in prefabs:
		var prefab: Dictionary = prefab_variant
		var button := Button.new()
		button.theme_type_variation = "ListButton"
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s\n%d blocs · %d marqueurs" % [str(prefab["name"]), int(prefab["blocks"]), int(prefab["markers"])]
		button.tooltip_text = str(prefab["path"])
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_on_prefab_entry_pressed.bind(str(prefab["id"])))
		_prefab_list_box.add_child(button)


func _on_prefab_entry_pressed(prefab_id: String) -> void:
	open_prefab_requested.emit(prefab_id)


func _refresh_marker_list() -> void:
	if _marker_list_box == null:
		return
	Ui.clear(_marker_list_box)
	if stage.markers.is_empty():
		var empty := Ui.wrapped_muted("Aucun marqueur.\nPasse en mode marqueur (M) puis clic droit sur la grille ou un bloc.")
		empty.add_theme_font_size_override("font_size", 11)
		_marker_list_box.add_child(empty)
		return
	for marker_variant in stage.markers:
		var marker: Dictionary = marker_variant
		var tag := str(marker["tag"])
		var text := str(marker["text"]).strip_edges()
		var pos: Vector3 = marker["position"]
		var button := Button.new()
		button.theme_type_variation = "ListButton"
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.text = "%s · %s" % [tag, text if text != "" else "(sans texte)"]
		var color := PrefabStage.tag_color(tag)
		button.add_theme_color_override("font_color", color.lightened(0.18))
		button.add_theme_color_override("font_hover_color", color.lightened(0.38))
		button.tooltip_text = "%s\n%s\n(%.2f, %.2f, %.2f)" % [tag, text, pos.x, pos.y, pos.z]
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_open_marker_dialog_for_id.bind(int(marker["id"])))
		_marker_list_box.add_child(button)


func _toast(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_time = 3.4


# ---------------------------------------------------------------------------
# UI construction
# ---------------------------------------------------------------------------

func build_ui() -> Control:
	if _ui_root != null:
		return _ui_root
	_ui_root = Control.new()
	_ui_root.name = "PrefabEditorUI"
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = ThemeBuilder.build()
	_ui_root.visible = false

	_hud_root = Control.new()
	_hud_root.name = "HUD"
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_hud_root)

	_build_doc_toolbar()
	_build_left_panel()
	_build_right_panel()
	_build_bottom_hud()
	_build_crosshair_and_toast()
	_build_inventory()
	_build_marker_dialog()
	return _ui_root


func get_ui_root() -> Control:
	return _ui_root


func _build_doc_toolbar() -> void:
	var bar := PanelContainer.new()
	bar.theme_type_variation = "PageBar"
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 0.0
	bar.offset_right = 0.0
	bar.offset_top = _top_inset
	bar.offset_bottom = _top_inset + 48.0
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_root.add_child(bar)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	bar.add_child(margin)
	var row := Ui.hbox(10)
	margin.add_child(row)
	var caption := Ui.muted("Prefab")
	row.add_child(caption)
	_name_edit = Ui.line_edit(_pending_name, "nom_du_prefab")
	_name_edit.custom_minimum_size.x = 210
	_name_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name_edit.text_submitted.connect(func(_text): _save_prefab())
	_name_edit.text_changed.connect(_on_name_changed)
	row.add_child(_name_edit)
	_dirty_label = Ui.muted("")
	_dirty_label.custom_minimum_size.x = 116
	row.add_child(_dirty_label)
	var hint := Ui.muted("Monde vide · grille 1×1 à y=0 · vol créatif · marqueurs cachés en jeu")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.clip_text = true
	hint.add_theme_font_size_override("font_size", 11)
	row.add_child(hint)
	var clear_button := Ui.button("Vider", false, false, true)
	clear_button.tooltip_text = "Vider ce prefab (blocs et marqueurs)"
	clear_button.pressed.connect(_on_clear_pressed)
	row.add_child(clear_button)
	var save_button := Ui.button("Enregistrer", true)
	save_button.pressed.connect(_save_prefab)
	row.add_child(save_button)


func _build_left_panel() -> void:
	var panel := Ui.panel()
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 14.0
	panel.offset_top = _top_inset + 60.0
	panel.offset_right = 314.0
	panel.offset_bottom = -126.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_root.add_child(panel)
	var box := Ui.vbox(7)
	panel.add_child(box)
	box.add_child(Ui.section("CONTRÔLES"))
	var controls := Ui.wrapped_muted("Vol : ZQSD / WASD · Espace monter · Maj descendre · Ctrl rapide\nClic gauche : casser · Clic droit : poser\nR : tourner (0/90/180/270°) · T : inversion verticale\nE : inventaire créatif · M : mode blocs / marqueurs\nTab : curseur UI · Échap : quitter")
	controls.add_theme_font_size_override("font_size", 11)
	box.add_child(controls)
	box.add_child(Ui.divider())
	box.add_child(Ui.section("PLACEMENT"))
	_placement_label = Ui.label("", "CalloutLabel")
	_placement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_placement_label.add_theme_font_size_override("font_size", 12)
	box.add_child(_placement_label)
	_mode_label = Ui.label("Mode : BLOCS", "BodyLabel")
	_mode_label.add_theme_font_size_override("font_size", 12)
	box.add_child(_mode_label)
	_target_label = Ui.muted("Cible : —")
	_target_label.add_theme_font_size_override("font_size", 11)
	box.add_child(_target_label)
	_stats_label = Ui.muted("Blocs : 0 · Marqueurs : 0")
	_stats_label.add_theme_font_size_override("font_size", 11)
	box.add_child(_stats_label)
	box.add_child(Ui.divider())
	box.add_child(Ui.section("PRÉFABRIQUÉS"))
	var prefab_hint := Ui.wrapped_muted("Clic sur un prefab pour l'ouvrir dans un nouvel onglet (Tab pour le curseur UI).")
	prefab_hint.add_theme_font_size_override("font_size", 10)
	box.add_child(prefab_hint)
	var scroll := Ui.scroll()
	box.add_child(scroll)
	_prefab_list_box = Ui.vbox(4)
	_prefab_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_prefab_list_box)


func _build_right_panel() -> void:
	var panel := Ui.panel()
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -280.0
	panel.offset_top = _top_inset + 60.0
	panel.offset_right = -14.0
	panel.offset_bottom = -126.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_root.add_child(panel)
	var box := Ui.vbox(7)
	panel.add_child(box)
	_markers_count_label = Ui.section("MARQUEURS (0)")
	box.add_child(_markers_count_label)
	var hint := Ui.wrapped_muted("M : mode marqueurs.\nClic droit : poser sur la grille ou un bloc.\nClic gauche sur un marqueur (ou la liste) : éditer son tag et son texte caché.")
	hint.add_theme_font_size_override("font_size", 10)
	box.add_child(hint)
	var scroll := Ui.scroll()
	box.add_child(scroll)
	_marker_list_box = Ui.vbox(4)
	_marker_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_marker_list_box)


func _build_bottom_hud() -> void:
	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.0
	bottom.anchor_right = 1.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = 0.0
	bottom.offset_right = 0.0
	bottom.offset_top = -122.0
	bottom.offset_bottom = -14.0
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 5)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(bottom)
	var hotbar_center := CenterContainer.new()
	hotbar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(hotbar_center)
	_hotbar_box = Ui.hbox(5)
	_hotbar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hotbar_center.add_child(_hotbar_box)
	_hotbar_hint = Ui.muted("")
	_hotbar_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hotbar_hint.add_theme_font_size_override("font_size", 11)
	_hotbar_hint.add_theme_color_override("font_color", Color("#A9BCD8"))
	_hotbar_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_hotbar_hint)


func _build_crosshair_and_toast() -> void:
	_crosshair = CenterContainer.new()
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.visible = false
	_ui_root.add_child(_crosshair)
	var cross := Control.new()
	cross.custom_minimum_size = Vector2(18, 18)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(cross)
	var h_line := ColorRect.new()
	h_line.color = Color(1, 1, 1, 0.85)
	h_line.position = Vector2(0, 8)
	h_line.size = Vector2(18, 2)
	h_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.add_child(h_line)
	var v_line := ColorRect.new()
	v_line.color = Color(1, 1, 1, 0.85)
	v_line.position = Vector2(8, 0)
	v_line.size = Vector2(2, 18)
	v_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.add_child(v_line)

	_toast_label = Ui.label("", "CalloutLabel")
	_toast_label.anchor_left = 0.0
	_toast_label.anchor_right = 1.0
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_left = 0.0
	_toast_label.offset_right = 0.0
	_toast_label.offset_top = _top_inset + 52.0
	_toast_label.offset_bottom = _top_inset + 80.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.modulate.a = 0.0
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_toast_label)


func _build_inventory() -> void:
	_inventory_root = Control.new()
	_inventory_root.name = "CreativeInventory"
	_inventory_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inventory_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_inventory_root.visible = false
	_ui_root.add_child(_inventory_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.08, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_inventory_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inventory_root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1010, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var box := Ui.vbox(10)
	margin.add_child(box)
	var header := Ui.hbox(10)
	box.add_child(header)
	var title_box := Ui.vbox(1)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_child(Ui.title("Inventaire créatif"))
	title_box.add_child(Ui.muted("Clique un bloc pour l'assigner à l'emplacement sélectionné de la barre de raccourcis. 1–9 ou clic sur la barre pour changer d'emplacement."))
	header.add_child(title_box)
	var close_btn := Ui.button("Fermer (E)", false, false, true)
	close_btn.pressed.connect(_close_inventory)
	header.add_child(close_btn)
	box.add_child(Ui.divider())
	_inventory_grid = GridContainer.new()
	_inventory_grid.columns = 5
	_inventory_grid.add_theme_constant_override("h_separation", 8)
	_inventory_grid.add_theme_constant_override("v_separation", 8)
	_inventory_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_inventory_grid)
	box.add_child(Ui.divider())
	var footer := Ui.hbox(10)
	box.add_child(footer)
	_inventory_slot_label = Ui.label("", "CalloutLabel")
	_inventory_slot_label.add_theme_font_size_override("font_size", 12)
	_inventory_slot_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_inventory_slot_label)
	var clear_btn := Ui.button("Vider l'emplacement", false, false, true)
	clear_btn.pressed.connect(_on_inventory_clear_slot_pressed)
	footer.add_child(clear_btn)
	_inventory_hotbar = Ui.hbox(5)
	_inventory_hotbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_inventory_hotbar)


func _build_marker_dialog() -> void:
	_marker_dialog = Control.new()
	_marker_dialog.name = "MarkerDialog"
	_marker_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marker_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	_marker_dialog.visible = false
	_ui_root.add_child(_marker_dialog)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.08, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_marker_dialog.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_dialog.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var box := Ui.vbox(9)
	margin.add_child(box)
	_marker_dialog_title = Ui.title("Nouveau marqueur")
	box.add_child(_marker_dialog_title)
	_marker_dialog_pos = Ui.muted("Position : —")
	box.add_child(_marker_dialog_pos)
	box.add_child(Ui.wrapped_muted("Marqueur fantôme : un tag anchor définit la cellule utilisée pour placer le prefab dans le monde (les autres tags sont des métadonnées de jeu)."))
	box.add_child(Ui.divider())
	box.add_child(Ui.section("TAG"))
	_marker_tag_edit = Ui.line_edit("", "anchor, connection, spawnA, ChestA…")
	_marker_tag_edit.custom_minimum_size.y = 34
	box.add_child(_marker_tag_edit)
	var chips := Ui.hbox(6)
	var chips_label := Ui.muted("Suggestions :")
	chips.add_child(chips_label)
	for suggested in SUGGESTED_TAGS:
		var chip := Ui.button(str(suggested), false, false, true)
		chip.add_theme_font_size_override("font_size", 11)
		chip.pressed.connect(_on_marker_tag_selected.bind(str(suggested)))
		chips.add_child(chip)
	box.add_child(chips)
	box.add_child(Ui.section("TEXTE / NOTE INTERNE (INVISIBLE POUR LE JOUEUR)"))
	_marker_text_edit = TextEdit.new()
	_marker_text_edit.custom_minimum_size = Vector2(540, 92)
	_marker_text_edit.placeholder_text = "Note interne, rôle, identifiant de cible… jamais affiché en jeu."
	_marker_text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_marker_text_edit.add_theme_font_size_override("font_size", 13)
	box.add_child(_marker_text_edit)
	_marker_dialog_error = Ui.label("", "CalloutLabel")
	_marker_dialog_error.add_theme_color_override("font_color", Color("#F87171"))
	_marker_dialog_error.add_theme_font_size_override("font_size", 12)
	box.add_child(_marker_dialog_error)
	var buttons := Ui.hbox(8)
	box.add_child(buttons)
	_marker_delete_btn = Ui.button("Supprimer", false, true)
	_marker_delete_btn.pressed.connect(_on_marker_delete_pressed)
	buttons.add_child(_marker_delete_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	var cancel_btn := Ui.button("Annuler")
	cancel_btn.pressed.connect(_close_marker_dialog)
	buttons.add_child(cancel_btn)
	var save_btn := Ui.button("Enregistrer le marqueur", true)
	save_btn.pressed.connect(_on_marker_save_pressed)
	buttons.add_child(save_btn)
