class_name VoxelCreator
extends Control
## Full-screen in-game content creator. Ships seven built-in pages (Material, Shape,
## Collision, Voxel, Part, Model, Animation) and lets each game register its own content pages (see
## `register_page()` and `VoxelCreatorPage`). Pages are grouped into categories displayed as a
## compact grouped navigation bar (no truncated tab strip). Edits a VoxelContentPack (data
## only), saves it and asks the game to reload the world.

signal pack_saved(pack: VoxelContentPack)
signal closed()
signal dirty_changed(is_dirty: bool)
signal pages_changed()

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const ThemeBuilder = preload("res://addons/voxel_framework/runtime/theme.gd")
const CreatorPage = preload("res://addons/voxel_framework/runtime/creator/creator_page.gd")
const PAGE_SCRIPTS := [
	{"id": "material", "title": "Matériaux", "script": preload("res://addons/voxel_framework/runtime/creator/material_page.gd"), "order": 0},
	{"id": "shape", "title": "Forme", "script": preload("res://addons/voxel_framework/runtime/creator/shape_page.gd"), "order": 1},
	{"id": "collision_shape", "title": "Collision", "script": preload("res://addons/voxel_framework/runtime/creator/collision_shape_page.gd"), "order": 2},
	{"id": "voxel", "title": "Voxel", "script": preload("res://addons/voxel_framework/runtime/creator/voxel_page.gd"), "order": 3},
	{"id": "part", "title": "Partie", "script": preload("res://addons/voxel_framework/runtime/creator/part_page.gd"), "order": 4},
	{"id": "model", "title": "Modèle", "script": preload("res://addons/voxel_framework/runtime/creator/model_page.gd"), "order": 5},
	{"id": "animation", "title": "Animation", "script": preload("res://addons/voxel_framework/runtime/creator/animation_page.gd"), "order": 6},
]
const BUILTIN_PAGE_IDS := ["material", "shape", "collision_shape", "voxel", "part", "model", "animation"]
const BUILTIN_GROUP := "assets"
const BUILTIN_GROUP_TITLE := "Visuels"
const BUILTIN_GROUP_ORDER := 40
const DEFAULT_CUSTOM_GROUP := "game"
const DEFAULT_CUSTOM_GROUP_TITLE := "Jeu"
const DEFAULT_CUSTOM_GROUP_ORDER := 100

var pack: VoxelContentPack
var current_page_id := ""
var dirty := false
var _pages: Dictionary = {}
var _page_specs: Array[Dictionary] = []
var _specs_ready := false
var _next_page_order := 100
var _next_page_serial := 0
var _page_host: Control
var _nav_row: HBoxContainer
var _page_label: Label
var _page_label_sep: Control
var _group_buttons: Dictionary = {}
var _active_group_style: StyleBoxFlat = null
var _status_label: Label
var _message_label: Label
var _save_button: Button
var _subtitle: Label
var _validation_errors: Array = []
var _embedded := false
var _shell_root: VBoxContainer
var _background: ColorRect
var _title_label: Label
var _close_button: Button
var _last_emitted_dirty := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = ThemeBuilder.build()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()


func setup(p_pack: VoxelContentPack, embedded: bool = false, top_inset: float = 58.0) -> void:
	_ensure_page_specs()
	pack = p_pack
	_embedded = embedded
	if _page_host == null:
		_build_shell()
	if _shell_root != null:
		_shell_root.offset_top = top_inset if embedded else 0.0
	if _title_label != null:
		_title_label.text = "Éditeur de contenu" if embedded else "Voxel Creator"
	if _close_button != null:
		_close_button.visible = not embedded
	if _background != null:
		_background.color = Color("#070D18") if embedded else Color("#070D18F7")
	_build_pages()
	_rebuild_nav()
	for id in _pages:
		var page: Control = _pages[id]
		if page.has_method("prepare_pack"):
			page.prepare_pack(pack)
	var subtitle_tail := "" if embedded else " · IDs stables JSON + PNG (data-only)"
	_subtitle.text = "%s · v%s%s" % [str(pack.manifest.get("name", "Pack")), str(pack.manifest.get("version", "1.0.0")), subtitle_tail]
	dirty = false
	var page_ids := get_page_ids()
	var target := current_page_id if _pages.has(current_page_id) else (str(page_ids[0]) if not page_ids.is_empty() else "")
	if target != "":
		open_page(target)
	_refresh_validation()
	_emit_dirty_changed()


# ---------------------------------------------------------------------------
# Page registry (built-in pages and game-defined custom pages)
# ---------------------------------------------------------------------------

func _ensure_page_specs() -> void:
	if _specs_ready:
		return
	_specs_ready = true
	for entry_variant in PAGE_SCRIPTS:
		var entry: Dictionary = (entry_variant as Dictionary).duplicate()
		entry["_builtin"] = true
		entry["group"] = BUILTIN_GROUP
		entry["group_title"] = BUILTIN_GROUP_TITLE
		entry["group_order"] = BUILTIN_GROUP_ORDER
		entry["seq"] = _next_page_serial
		_next_page_serial += 1
		_page_specs.append(entry)


## Checks a page descriptor before instantiation: id/title and `script` or `factory`.
static func validate_page_spec(spec: Dictionary) -> bool:
	if not (spec is Dictionary):
		return false
	var page_id := str(spec.get("id", "")).strip_edges()
	if page_id == "" or page_id.contains(" ") or page_id.contains("/") or page_id.contains("\\"):
		return false
	for builtin_id in BUILTIN_PAGE_IDS:
		if page_id == builtin_id:
			return false
	var has_script := spec.has("script") and spec["script"] != null
	var has_factory := spec.has("factory")
	if not has_script and not has_factory:
		return false
	if has_script:
		var script_ref = spec["script"]
		if not (script_ref is Script):
			if not (script_ref is String and ResourceLoader.exists(script_ref)):
				return false
	if has_factory and not (spec["factory"] is Callable and (spec["factory"] as Callable).is_valid()):
		return false
	return true


func _sorted_page_specs() -> Array:
	var sorted := _page_specs.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var order_a := int(a.get("order", 100))
		var order_b := int(b.get("order", 100))
		if order_a != order_b:
			return order_a < order_b
		var seq_a := int(a.get("seq", 0))
		var seq_b := int(b.get("seq", 0))
		if seq_a != seq_b:
			return seq_a < seq_b
		return str(a["id"]) < str(b["id"])
	)
	return sorted


func _create_page_node(spec: Dictionary) -> Control:
	var page: Control = null
	if spec.has("factory"):
		var factory: Callable = spec["factory"]
		if factory.is_valid():
			var made = factory.call(spec)
			if made is Control:
				page = made
	elif spec.has("script"):
		var script_ref = spec["script"]
		var page_script: Script = null
		if script_ref is Script:
			page_script = script_ref
		elif script_ref is String and ResourceLoader.exists(script_ref):
			page_script = load(script_ref) as Script
		if page_script != null:
			var made = page_script.new()
			if made is Control:
				page = made
	if page == null:
		return null
	page.name = "Page_" + str(spec["id"])
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.visible = false
	if page is CreatorPage:
		(page as CreatorPage).page_id = str(spec["id"])
		if spec.has("config") and page.has_method("configure"):
			page.configure(spec["config"])
	spec["_node"] = page
	return page


## Registers a custom creator page. Descriptor:
## `{id, title, script: Script|path OR factory: Callable, config?: Dictionary,
##   order?: int, tooltip?: String, group?: String, group_title?: String,
##   group_order?: int}`. Pages sharing a `group` id are displayed together in the grouped
## navigation bar (single-page groups become a direct button, multi-page groups a menu).
## Returns false for duplicate/invalid descriptors. Can be called before or after
## `setup()` / `_ready()`.
func register_page(spec: Dictionary) -> bool:
	_ensure_page_specs()
	if not validate_page_spec(spec):
		return false
	var page_id := str(spec.get("id", "")).strip_edges()
	for existing in _page_specs:
		if str(existing["id"]) == page_id:
			return false
	var entry: Dictionary = spec.duplicate(true)
	entry["id"] = page_id
	entry["title"] = str(spec.get("title", page_id.capitalize()))
	var has_order := spec.has("order")
	entry["order"] = int(spec.get("order", _next_page_order))
	if not has_order:
		_next_page_order += 1
	var group_id := str(spec.get("group", DEFAULT_CUSTOM_GROUP)).strip_edges()
	if group_id == "":
		group_id = DEFAULT_CUSTOM_GROUP
	entry["group"] = group_id
	var group_title := str(spec.get("group_title", "")).strip_edges()
	if group_title == "" and group_id == DEFAULT_CUSTOM_GROUP:
		group_title = DEFAULT_CUSTOM_GROUP_TITLE
	entry["group_title"] = group_title
	entry["group_order"] = int(spec.get("group_order", DEFAULT_CUSTOM_GROUP_ORDER))
	entry["seq"] = _next_page_serial
	_next_page_serial += 1
	entry["_builtin"] = false
	var page := _create_page_node(entry)
	if page == null:
		return false
	_page_specs.append(entry)
	if _page_host != null:
		if page.get_parent() == null:
			_page_host.add_child(page)
		_pages[page_id] = page
		if pack != null:
			if page.has_method("prepare_pack"):
				page.prepare_pack(pack)
			_refresh_validation()
			_emit_dirty_changed()
	_rebuild_nav()
	pages_changed.emit()
	return true


## Removes a game-defined page (built-in pages cannot be removed).
func unregister_page(page_id: String) -> bool:
	_ensure_page_specs()
	var index := -1
	for i in _page_specs.size():
		if str(_page_specs[i]["id"]) == page_id:
			index = i
			break
	if index < 0 or bool(_page_specs[index].get("_builtin", false)):
		return false
	var spec: Dictionary = _page_specs[index]
	_page_specs.remove_at(index)
	var page := spec.get("_node") as Control
	if page != null:
		if page.get_parent() != null:
			page.get_parent().remove_child(page)
		page.queue_free()
	_pages.erase(page_id)
	if current_page_id == page_id:
		current_page_id = ""
		var remaining := get_page_ids()
		if pack != null and not remaining.is_empty():
			open_page("shape" if _pages.has("shape") else str(remaining[0]))
	_rebuild_nav()
	pages_changed.emit()
	return true


func get_page_ids() -> Array:
	_ensure_page_specs()
	var ids: Array = []
	for entry in _sorted_page_specs():
		ids.append(str(entry["id"]))
	return ids


func get_page_specs() -> Array:
	_ensure_page_specs()
	var result: Array = []
	for entry in _sorted_page_specs():
		result.append({
			"id": str(entry["id"]),
			"title": str(entry.get("title", entry["id"])),
			"order": int(entry.get("order", 100)),
			"builtin": bool(entry.get("_builtin", false)),
			"tooltip": str(entry.get("tooltip", "")),
			"has_config": entry.has("config"),
			"group": str(entry.get("group", DEFAULT_CUSTOM_GROUP)),
			"group_title": str(entry.get("group_title", "")),
			"group_order": int(entry.get("group_order", DEFAULT_CUSTOM_GROUP_ORDER)),
		})
	return result


## Ordered page groups for the grouped navigation bar:
## `[{id, title, order, pages: [{id, title, tooltip}]}]`.
func get_page_groups() -> Array:
	_ensure_page_specs()
	return _collect_page_groups().duplicate(true)


func _collect_page_groups() -> Array:
	_ensure_page_specs()
	var groups: Dictionary = {}
	var ordered_ids: Array = []
	for entry in _sorted_page_specs():
		var group_id := str(entry.get("group", DEFAULT_CUSTOM_GROUP)).strip_edges()
		if group_id == "":
			group_id = DEFAULT_CUSTOM_GROUP
		if not groups.has(group_id):
			groups[group_id] = {
				"id": group_id,
				"title": "",
				"order": int(entry.get("group_order", DEFAULT_CUSTOM_GROUP_ORDER)),
				"seq": ordered_ids.size(),
				"pages": [],
			}
			ordered_ids.append(group_id)
		var group: Dictionary = groups[group_id]
		var title := str(entry.get("group_title", "")).strip_edges()
		if str(group["title"]) == "" and title != "":
			group["title"] = title
		var entry_order := int(entry.get("group_order", DEFAULT_CUSTOM_GROUP_ORDER))
		if entry_order < int(group["order"]):
			group["order"] = entry_order
		(group["pages"] as Array).append({
			"id": str(entry["id"]),
			"title": str(entry.get("title", entry["id"])),
			"tooltip": str(entry.get("tooltip", "")),
		})
	var result: Array = []
	for group_id in ordered_ids:
		var group: Dictionary = groups[group_id]
		if str(group["title"]) == "":
			group["title"] = str(group_id).replace("_", " ").capitalize()
		result.append(group)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["order"]) != int(b["order"]):
			return int(a["order"]) < int(b["order"])
		return int(a["seq"]) < int(b["seq"])
	)
	return result


func _rebuild_nav() -> void:
	if _nav_row == null:
		return
	for child in _nav_row.get_children():
		_nav_row.remove_child(child)
		child.queue_free()
	_group_buttons.clear()
	for group_variant in _collect_page_groups():
		var group: Dictionary = group_variant
		var group_id := str(group["id"])
		var pages: Array = group["pages"]
		var title := str(group["title"])
		if pages.size() <= 1:
			var button := Button.new()
			button.name = "PageGroup_%s" % group_id
			button.text = title
			button.theme_type_variation = "TabButton"
			button.toggle_mode = true
			button.focus_mode = Control.FOCUS_NONE
			button.custom_minimum_size.y = 34
			button.add_theme_font_size_override("font_size", 12)
			if not pages.is_empty():
				var page: Dictionary = pages[0]
				var tip := str(page.get("tooltip", ""))
				if tip != "":
					button.tooltip_text = tip
				button.pressed.connect(open_page.bind(str(page["id"])))
			else:
				button.disabled = true
			_nav_row.add_child(button)
			_group_buttons[group_id] = button
		else:
			# Regular toggle button + child PopupMenu so the active group uses the same
			# pressed/accent style as single-page groups (MenuButton ignores it).
			var menu := Button.new()
			menu.name = "PageGroup_%s" % group_id
			menu.text = title + " ▾"
			menu.theme_type_variation = "TabButton"
			menu.toggle_mode = true
			menu.focus_mode = Control.FOCUS_NONE
			menu.custom_minimum_size.y = 34
			menu.add_theme_font_size_override("font_size", 12)
			var page_titles: Array = []
			for page_variant in pages:
				page_titles.append(str((page_variant as Dictionary).get("title", "")))
			menu.tooltip_text = "Pages : %s" % ", ".join(page_titles)
			var popup := PopupMenu.new()
			popup.name = "GroupMenu"
			menu.add_child(popup)
			popup.about_to_popup.connect(_populate_group_menu.bind(group_id, popup))
			popup.index_pressed.connect(_on_group_menu_pressed.bind(popup))
			popup.popup_hide.connect(_sync_nav_state)
			menu.pressed.connect(_open_group_menu.bind(group_id, menu, popup))
			_nav_row.add_child(menu)
			_group_buttons[group_id] = menu
	_sync_nav_state()


func _open_group_menu(group_id: String, button: Button, popup: PopupMenu) -> void:
	_populate_group_menu(group_id, popup)
	if button.is_inside_tree():
		popup.position = Vector2i(button.get_screen_position()) + Vector2i(0, int(button.size.y) + 2)
	popup.reset_size()
	popup.popup()


func _populate_group_menu(group_id: String, popup: PopupMenu) -> void:
	popup.clear()
	for group_variant in _collect_page_groups():
		var group: Dictionary = group_variant
		if str(group["id"]) != group_id:
			continue
		for page_variant in group["pages"]:
			var page: Dictionary = page_variant
			var index := popup.item_count
			popup.add_radio_check_item(str(page["title"]), index)
			popup.set_item_metadata(index, str(page["id"]))
			if str(page["id"]) == current_page_id:
				popup.set_item_checked(index, true)
		break


func _on_group_menu_pressed(index: int, popup: PopupMenu) -> void:
	if popup == null or popup.is_item_disabled(index):
		return
	var page_id := str(popup.get_item_metadata(index))
	if page_id != "":
		open_page(page_id)


func _sync_nav_state() -> void:
	var active_group := ""
	var active_group_title := ""
	var active_title := ""
	for group_variant in _collect_page_groups():
		var group: Dictionary = group_variant
		for page_variant in group["pages"]:
			var page: Dictionary = page_variant
			if str(page["id"]) == current_page_id:
				active_group = str(group["id"])
				active_group_title = str(group.get("title", ""))
				active_title = str(page["title"])
				break
		if active_group != "":
			break
	for group_id in _group_buttons:
		var button := _group_buttons[group_id] as BaseButton
		if button == null:
			continue
		var is_active := str(group_id) == active_group
		if button.toggle_mode:
			button.set_pressed_no_signal(is_active)
		if is_active:
			var style := _active_group_stylebox()
			button.add_theme_stylebox_override("normal", style)
			button.add_theme_stylebox_override("hover", style)
			button.add_theme_stylebox_override("pressed", style)
			button.add_theme_color_override("font_color", Color("#FFFFFF"))
		else:
			button.remove_theme_stylebox_override("normal")
			button.remove_theme_stylebox_override("hover")
			button.remove_theme_stylebox_override("pressed")
			button.remove_theme_color_override("font_color")
	if _page_label != null:
		var show_page_label := active_title != "" and active_title != active_group_title
		_page_label.text = active_title
		_page_label.visible = show_page_label
		_page_label.tooltip_text = "Page active : %s" % active_title if show_page_label else ""
	if _page_label_sep != null:
		_page_label_sep.visible = _page_label != null and _page_label.visible


func _active_group_stylebox() -> StyleBoxFlat:
	if _active_group_style == null:
		_active_group_style = StyleBoxFlat.new()
		_active_group_style.bg_color = Color("#15233A")
		_active_group_style.border_color = Color("#38BDF8")
		_active_group_style.border_width_left = 1
		_active_group_style.border_width_top = 2
		_active_group_style.border_width_right = 1
		_active_group_style.border_width_bottom = 1
		_active_group_style.corner_radius_top_left = 9
		_active_group_style.corner_radius_top_right = 9
		_active_group_style.corner_radius_bottom_left = 9
		_active_group_style.corner_radius_bottom_right = 9
		_active_group_style.content_margin_left = 9.0
		_active_group_style.content_margin_right = 9.0
		_active_group_style.content_margin_top = 6.0
		_active_group_style.content_margin_bottom = 6.0
	return _active_group_style


func _build_pages() -> void:
	_ensure_page_specs()
	if _page_host == null:
		return
	for spec in _sorted_page_specs():
		var page_id := str(spec["id"])
		if _pages.has(page_id):
			continue
		var page: Control = spec.get("_node") as Control
		if page == null:
			page = _create_page_node(spec)
			if page == null:
				continue
		if page.get_parent() == null:
			_page_host.add_child(page)
		_pages[page_id] = page


func get_active_page() -> Control:
	return _pages.get(current_page_id)


func _emit_dirty_changed() -> void:
	if dirty != _last_emitted_dirty:
		_last_emitted_dirty = dirty
		dirty_changed.emit(dirty)


func _build_shell() -> void:
	if _page_host != null:
		return
	_background = ColorRect.new()
	_background.color = Color("#070D18F7")
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	_shell_root = root

	var top := PanelContainer.new()
	top.theme_type_variation = "PageBar"
	top.custom_minimum_size.y = 58
	root.add_child(top)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	top.add_child(margin)
	var row := Ui.hbox(10)
	margin.add_child(row)
	var title_box := Ui.vbox(0)
	title_box.custom_minimum_size.x = 196
	_title_label = Ui.title("Voxel Creator")
	_title_label.clip_text = true
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_box.add_child(_title_label)
	_subtitle = Ui.muted("Pack")
	_subtitle.clip_text = true
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_box.add_child(_subtitle)
	row.add_child(title_box)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 6
	row.add_child(spacer)
	# Pages are grouped (single-page groups are direct buttons, multi-page groups open a
	# compact menu) so games with many custom pages keep a readable header without a
	# truncated horizontal tab strip.
	_nav_row = Ui.hbox(4)
	_nav_row.name = "PageNav"
	_nav_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_nav_row)
	var nav_sep := VSeparator.new()
	nav_sep.modulate = Color("#2A3E5C")
	row.add_child(nav_sep)
	_page_label_sep = nav_sep
	_page_label = Ui.label("", "CalloutLabel")
	_page_label.name = "ActivePageLabel"
	_page_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_page_label)
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(header_spacer)
	_message_label = Ui.muted("")
	_message_label.custom_minimum_size.x = 0
	_message_label.clip_text = true
	_message_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_message_label)
	_status_label = Ui.label("Prêt", "CalloutLabel")
	_status_label.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(_status_label)
	_save_button = Ui.button("Enregistrer", true)
	_save_button.pressed.connect(save_pack)
	row.add_child(_save_button)
	_close_button = Ui.button("Fermer (F7)", false, false, true)
	_close_button.pressed.connect(close_creator)
	row.add_child(_close_button)

	_page_host = Control.new()
	_page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_page_host)
	_rebuild_nav()


func get_page(page_id: String) -> Control:
	return _pages.get(page_id)


func open_page(page_id: String) -> void:
	if pack == null or not _pages.has(page_id):
		return
	if current_page_id != "" and current_page_id != page_id and _pages.has(current_page_id):
		var previous: Control = _pages[current_page_id]
		if previous.has_method("on_hidden"):
			previous.on_hidden()
	current_page_id = page_id
	for id in _pages:
		(_pages[id] as Control).visible = id == page_id
	_sync_nav_state()
	var page: Control = _pages[page_id]
	if page.has_method("setup"):
		page.setup(pack, self)
	if page.has_method("on_shown"):
		page.on_shown()


func open_creator(p_pack: VoxelContentPack = null) -> void:
	if p_pack != null:
		pack = p_pack
	setup(pack)
	visible = true


func close_creator() -> void:
	if dirty:
		save_pack()
	visible = false
	emit_signal("closed")


func notify_changed(message: String = "", mark_dirty: bool = true) -> void:
	if message != "" and _message_label != null:
		_message_label.text = message
	if mark_dirty:
		dirty = true
	_refresh_validation()
	_emit_dirty_changed()


func _refresh_validation() -> void:
	if pack == null or _status_label == null:
		return
	_validation_errors = pack.validate()
	dirty = dirty or not _validation_errors.is_empty()
	if _validation_errors.is_empty():
		_status_label.text = "✓ Pack valide"
		_status_label.add_theme_color_override("font_color", Color("#34D399"))
		_status_label.tooltip_text = "Aucune erreur de validation."
	else:
		_status_label.text = "⚠ %d erreur(s)" % _validation_errors.size()
		_status_label.add_theme_color_override("font_color", Color("#F87171"))
		_status_label.tooltip_text = "\n".join(_validation_errors.slice(0, 12))
	_save_button.text = "Enregistrer *" if dirty else "Enregistrer"


func save_pack() -> bool:
	if pack == null:
		return false
	var errors := pack.validate()
	pack.save()
	dirty = false
	_validation_errors = errors
	_message_label.text = "Pack enregistré · %d erreur(s) de validation" % errors.size()
	_save_button.text = "Enregistrer"
	_refresh_validation()
	_emit_dirty_changed()
	emit_signal("pack_saved", pack)
	return true
