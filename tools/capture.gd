extends SceneTree
## Capture helper for Vaylora creator screenshots. Uses a fresh temporary data pack
## (seeded starter content + prefabs) so screenshots are reproducible.
## Usage (windowed/Xvfb):
##   godot --path . -s tools/capture.gd -- --page arenas --item arena_ember_hall --out docs/screenshots/xxx/arenas.png
##   godot --path . -s tools/capture.gd -- --launcher --out docs/screenshots/xxx/launcher.png

var _out := ""
var _page := ""
var _item := ""
var _frames := 40
var _launcher := false
var _width := 1400
var _height := 900
var _scroll_field := ""
var _reveal := ""
var _feat_node := ""
var _scroll_inspector := -1
var _search := ""
var _set_fields: Array = []
var _toggle_texts: Array = []
var _voxel_tags: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var index := 0
	while index < args.size():
		match args[index]:
			"--out":
				index += 1
				_out = args[index] if index < args.size() else ""
			"--page":
				index += 1
				_page = args[index] if index < args.size() else ""
			"--item":
				index += 1
				_item = args[index] if index < args.size() else ""
			"--frames":
				index += 1
				_frames = int(args[index]) if index < args.size() else 40
			"--launcher":
				_launcher = true
			"--width":
				index += 1
				_width = int(args[index]) if index < args.size() else 1400
			"--height":
				index += 1
				_height = int(args[index]) if index < args.size() else 900
			"--scroll-field":
				index += 1
				_scroll_field = args[index] if index < args.size() else ""
			"--reveal":
				index += 1
				_reveal = args[index] if index < args.size() else ""
			"--feat-node":
				index += 1
				_feat_node = args[index] if index < args.size() else ""
			"--scroll-inspector":
				index += 1
				_scroll_inspector = int(args[index]) if index < args.size() else -1
			"--search":
				index += 1
				_search = args[index] if index < args.size() else ""
			"--set-field":
				index += 1
				_set_fields.append(args[index] if index < args.size() else "")
			"--toggle-text":
				index += 1
				_toggle_texts.append(args[index] if index < args.size() else "")
			"--voxel-tag":
				index += 1
				_voxel_tags.append(args[index] if index < args.size() else "")
		index += 1
	call_deferred("_run")


func _parse_capture_value(text: String) -> Variant:
	if text == "true":
		return true
	if text == "false":
		return false
	if text.is_valid_int():
		return text.to_int()
	if text.is_valid_float():
		return text.to_float()
	return text


func _find_check_box_by_text(node: Node, text: String) -> CheckBox:
	if node is CheckBox and (node as CheckBox).text == text:
		return node as CheckBox
	for child in node.get_children():
		var found := _find_check_box_by_text(child, text)
		if found != null:
			return found
	return null


func _find_scroll_container(node: Node) -> ScrollContainer:
	if node is ScrollContainer and (node as ScrollContainer).is_visible_in_tree():
		return node as ScrollContainer
	for child in node.get_children():
		var found := _find_scroll_container(child)
		if found != null:
			return found
	return null


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(_width, _height))
	root.size = Vector2i(_width, _height)
	var capture_pack_dir := "user://vaylora_capture_pack"
	var capture_prefab_dir := "user://vaylora_capture_prefabs"
	if not _launcher:
		VayloraDefs.prefab_dir = capture_prefab_dir
		_remove_tree(capture_pack_dir)
		_remove_tree(capture_prefab_dir)
		var pack := VoxelContentPack.load_or_create(capture_pack_dir, "res://starter_pack")
		VayloraContent.install(pack, true)
		var snapshot := pack.build_snapshot(true)
		var studio := VoxelStudio.new()
		studio.studio_title = str(ProjectSettings.get_setting("vaylora/studio_title", "Vaylora — Studio"))
		studio.studio_subtitle = str(ProjectSettings.get_setting("vaylora/studio_subtitle", "Pack de contenu · fichiers ouverts"))
		root.add_child(studio)
		studio.setup(pack, snapshot)
		VayloraCreator.install(studio, pack)
		studio.open_studio()
		for _i in 4:
			await process_frame
		var editor: VoxelCreator = studio.get_pack_editor()
		if _page != "":
			editor.open_page(_page)
			for _i in 4:
				await process_frame
			var page = editor.get_page(_page)
			if page != null and _item != "" and page.has_method("select_entry"):
				page.select_entry(_item)
			for _i in 4:
				await process_frame
			if page != null and _search != "" and page.get("_browser_search") != null:
				page._browser_search.text = _search
				page._browser_search.text_changed.emit(_search)
				await process_frame
			if page != null and page.has_method("set_field_value"):
				for assignment in _set_fields:
					var parts := str(assignment).split("=", true, 1)
					if parts.size() == 2:
						page.set_field_value(parts[0], _parse_capture_value(parts[1]))
						await process_frame
				if not _set_fields.is_empty() and editor.has_method("save_pack"):
					editor.save_pack()
					await process_frame
			if page != null:
				for toggle_text in _toggle_texts:
					var toggle := _find_check_box_by_text(page, str(toggle_text))
					if toggle != null and not toggle.button_pressed:
						toggle.button_pressed = true
						await process_frame
			if page != null and page.has_method("_add_tag"):
				for tag in _voxel_tags:
					page._add_tag(str(tag))
					await process_frame
			if page != null and _feat_node != "" and page.has_method("open_feat_node"):
				page.open_feat_node(_feat_node)
				await process_frame
			if page != null and _reveal != "" and page._preview_host != null:
				var reveal_control: Node = page._preview_host.find_child(_reveal, true, false)
				if reveal_control is Control:
					var scroll_node: Node = reveal_control
					while scroll_node != null and not (scroll_node is ScrollContainer):
						scroll_node = scroll_node.get_parent()
					if scroll_node is ScrollContainer:
						(scroll_node as ScrollContainer).ensure_control_visible(reveal_control)
						await process_frame
			var page_scroll = null
			if page != null:
				page_scroll = page.get("_form_scroll")
				var right_panel = page.get("_right_panel")
				if page_scroll == null and right_panel != null and right_panel.get_child_count() > 0 and right_panel.get_child(0) is ScrollContainer:
					page_scroll = right_panel.get_child(0)
				elif page_scroll != null and not (page_scroll is ScrollContainer):
					page_scroll = null
			if page != null and _scroll_inspector >= 0:
				if page_scroll == null:
					page_scroll = _find_scroll_container(page)
				if page_scroll != null:
					(page_scroll as ScrollContainer).scroll_vertical = _scroll_inspector
					await process_frame
			if page != null and page_scroll != null and _scroll_field != "" and page.has_method("_find_field"):
				var field = page._find_field(_scroll_field)
				var entry: Dictionary = page._field_nodes.get(_scroll_field, {})
				if not field.is_empty() and not entry.is_empty() and entry.has("wrapper"):
					if page.has_method("_expand_field_section"):
						page._expand_field_section(_scroll_field)
						await process_frame
					var wrapper_control: Control = entry["wrapper"] as Control
					var scroll_box: ScrollContainer = page_scroll as ScrollContainer
					var wrapper_delta := int(wrapper_control.get_global_rect().position.y - scroll_box.get_global_rect().position.y)
					scroll_box.scroll_vertical = maxi(0, scroll_box.scroll_vertical + wrapper_delta - 8)
					await process_frame
	else:
		var scene: PackedScene = load("res://game/main.tscn")
		var main: Node = scene.instantiate()
		root.add_child(main)
		for _i in 12:
			await process_frame
		main.call("_on_studio_closed")
		var studio_node = main.get("studio")
		if studio_node != null and studio_node.has_method("close_studio"):
			studio_node.close_studio()
		for _i in 6:
			await process_frame
	for _i in maxi(4, _frames):
		await process_frame
	if _out != "":
		var image := root.get_texture().get_image()
		var target := _out
		if not target.begins_with("/") and not target.begins_with("res://") and not target.begins_with("user://"):
			target = "res://" + target
		var absolute := ProjectSettings.globalize_path(target)
		DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
		var result := image.save_png(absolute)
		print("[capture] saved ", absolute, " result=", result)
	quit(0)
