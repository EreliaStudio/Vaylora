class_name VoxelCreatorPage
extends Control
## Base class for Voxel Creator pages (built-in pages and game-defined custom pages).
##
## A page is registered on VoxelCreator (or VoxelStudio.register_content_page) with a
## descriptor `{id, title, script|factory, config?, order?, tooltip?}`. It is instantiated
## once, attached under the creator page host and receives:
##   - `configure(config)` before the first setup when the descriptor has `config`;
##   - `prepare_pack(pack)` whenever a pack is bound (register custom content types here);
##   - `setup(pack, creator)` when opened (calls `_build_page()` once, then `refresh()`);
##   - `on_shown()` / `on_hidden()` when the active tab changes.
## Subclasses override `_build_page()` and `refresh()`, and call `notify_changed()` after
## mutating the pack so validation and the dirty marker update.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")

var pack: VoxelContentPack
var creator = null
var page_id := ""
var page_config: Dictionary = {}
var is_built := false


## Called once with the descriptor's `config` dictionary before the page is built.
func configure(config: Dictionary) -> void:
	page_config = config.duplicate(true) if config != null else {}


## Override to register custom content types or prepare resources on a new pack.
## Called before `setup()`/`refresh()` whenever a pack is bound to the creator.
func prepare_pack(_p_pack: VoxelContentPack) -> void:
	pass


## Build the page UI once. Use `make_standard_layout()` and `VoxelCreatorUi` helpers.
func _build_page() -> void:
	pass


## Sync the UI with `pack` (called on setup and whenever the tab is reopened).
func refresh() -> void:
	pass


func on_shown() -> void:
	pass


func on_hidden() -> void:
	pass


func setup(p_pack: VoxelContentPack, p_creator) -> void:
	pack = p_pack
	creator = p_creator
	if not is_built:
		_build_page()
		is_built = true
	refresh()


## Forwards a message/dirty change to the VoxelCreator host (validation + tab marker).
func notify_changed(message: String = "", mark_dirty: bool = true) -> void:
	if creator != null and creator.has_method("notify_changed"):
		creator.notify_changed(message, mark_dirty)


## Opens another creator page by id (e.g. jump from a custom item page to Voxel).
func open_page(other_page_id: String) -> void:
	if creator != null and creator.has_method("open_page"):
		creator.open_page(other_page_id)


## Builds the standard viewport-first creator layout: an expandable center preview workspace
## (hosts the page document bar at the top) and a right scrollable inspector panel. There is
## no left list panel: entries are opened from the document bar's « Ouvrir … » menu.
## Returns the inner boxes plus the panel nodes: {root, center_panel, center_box, right, right_panel}.
func make_standard_layout(right_width: int = 340, center_variation: String = "InspectorPanel") -> Dictionary:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	var root := Ui.hbox(12)
	margin.add_child(root)

	var center_panel := Ui.panel(center_variation)
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center_panel)
	var center_box := Ui.vbox(0)
	center_panel.add_child(center_box)

	var right_panel := Ui.panel()
	right_panel.custom_minimum_size.x = right_width
	root.add_child(right_panel)
	var right_scroll := Ui.scroll()
	right_panel.add_child(right_scroll)
	var right_box := Ui.vbox(8)
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right_box)

	return {
		"root": root,
		"center_panel": center_panel,
		"center_box": center_box,
		"right": right_box,
		"right_panel": right_panel,
	}
