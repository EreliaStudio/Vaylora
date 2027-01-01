extends PanelContainer
## Compact viewport-first document bar shared by non-modeling creator pages:
## an icon-only « Ouvrir … » menu on the left plus icon-only document actions on the right.
## Every button carries a tooltip; the open popup lists pack entries with a radio check.

const Ui = preload("res://addons/voxel_framework/runtime/creator/ui_helpers.gd")
const Icons = preload("res://addons/voxel_framework/runtime/creator/icons.gd")

signal open_requested(id: String)

var open_button: MenuButton
var buttons: Dictionary = {}
var _items_provider: Callable
var _current_provider: Callable
var _empty_text := "Aucun élément"


func setup(open_tooltip: String, items_provider: Callable, current_provider: Callable, actions: Array, empty_text: String = "Aucun élément") -> void:
	_items_provider = items_provider
	_current_provider = current_provider
	_empty_text = empty_text
	buttons.clear()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0A1424")
	style.border_color = Color("#223652")
	style.border_width_bottom = 1
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	add_theme_stylebox_override("panel", style)
	var row := Ui.hbox(6)
	add_child(row)
	open_button = MenuButton.new()
	open_button.name = "OpenMenu"
	open_button.custom_minimum_size = Vector2(36, 30)
	Icons.apply_menu_icon(open_button, "open", open_tooltip, 20)
	var popup := open_button.get_popup()
	popup.about_to_popup.connect(func(): _populate(popup))
	popup.index_pressed.connect(func(index):
		if popup.is_item_disabled(index):
			return
		var entry_id := str(popup.get_item_metadata(index))
		open_requested.emit(entry_id)
	)
	row.add_child(open_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	for action_variant in actions:
		if not (action_variant is Dictionary):
			continue
		var action: Dictionary = action_variant
		var action_id := str(action.get("id", action.get("icon", "")))
		var btn := Ui.button("", false, bool(action.get("danger", false)))
		btn.custom_minimum_size = Vector2(36, 30)
		Icons.apply_icon(btn, str(action.get("icon", "new")), str(action.get("tooltip", action_id)), 20)
		var callback: Callable = action.get("callback", Callable())
		if callback.is_valid():
			btn.pressed.connect(callback)
		row.add_child(btn)
		buttons[action_id] = btn


func get_button(action_id: String) -> Button:
	return buttons.get(action_id, null) as Button


func set_button_disabled(action_id: String, disabled: bool) -> void:
	var btn := get_button(action_id)
	if btn != null:
		btn.disabled = disabled


func set_open_disabled(disabled: bool) -> void:
	if open_button != null:
		open_button.disabled = disabled


func _populate(popup: PopupMenu) -> void:
	popup.clear()
	var items: Array = []
	if _items_provider.is_valid():
		var value = _items_provider.call()
		if value is Array:
			items = value
	if items.is_empty():
		popup.add_item(_empty_text, 0)
		popup.set_item_disabled(0, true)
		return
	var current := ""
	if _current_provider.is_valid():
		var value = _current_provider.call()
		if value != null:
			current = str(value)
	for entry_variant in items:
		if not (entry_variant is Dictionary):
			continue
		var entry: Dictionary = entry_variant
		var entry_id := str(entry.get("id", ""))
		var label := str(entry.get("label", entry_id))
		var index := popup.item_count
		popup.add_radio_check_item(label, index)
		popup.set_item_metadata(index, entry_id)
		if entry_id == current:
			popup.set_item_checked(index, true)
