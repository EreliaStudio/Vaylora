class_name VoxelCreatorUi
extends RefCounted
## Shared UI helpers for the in-game creator (Slate & Cyan theme).

const ThemeBuilder = preload("res://addons/voxel_framework/runtime/theme.gd")


static func label(text: String, variation: String = "BodyLabel") -> Label:
	var node := Label.new()
	node.text = text
	node.theme_type_variation = variation
	return node


static func title(text: String) -> Label:
	return label(text, "TitleLabel")


static func section(text: String) -> Label:
	return label(text, "SectionLabel")


static func muted(text: String) -> Label:
	return label(text, "MutedLabel")


static func wrapped_muted(text: String) -> Label:
	var node := label(text, "MutedLabel")
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return node


static func button(text: String, primary: bool = false, danger: bool = false, ghost: bool = false) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	if primary:
		node.theme_type_variation = "PrimaryButton"
	elif danger:
		node.theme_type_variation = "DangerButton"
	elif ghost:
		node.theme_type_variation = "GhostButton"
	return node


static func hbox(separation: int = 8) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func vbox(separation: int = 8) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func panel(variation: String = "InspectorPanel") -> PanelContainer:
	var node := PanelContainer.new()
	node.theme_type_variation = variation
	return node


static func scroll() -> ScrollContainer:
	var node := ScrollContainer.new()
	node.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func line_edit(text: String = "", placeholder: String = "") -> LineEdit:
	var node := LineEdit.new()
	node.text = text
	node.placeholder_text = placeholder
	node.select_all_on_focus = true
	node.text_submitted.connect(func(_t): node.release_focus())
	return node


static func spin(minimum: float, maximum: float, step: float, value: float, decimals: int = 2) -> SpinBox:
	var node := SpinBox.new()
	node.min_value = minimum
	node.max_value = maximum
	node.step = step
	node.value = value
	node.allow_greater = false
	node.allow_lesser = false
	node.update_on_text_changed = false
	node.suffix = ""
	node.custom_arrow_step = step
	node.get_line_edit().select_all_on_focus = true
	if decimals > 0:
		node.get_line_edit().custom_minimum_size.x = 54
	return node


static func option(items: Array, selected: String = "") -> OptionButton:
	var node := OptionButton.new()
	node.focus_mode = Control.FOCUS_NONE
	for i in items.size():
		var item = items[i]
		if item is Dictionary:
			node.add_item(str(item.get("label", item.get("id", ""))), i)
			node.set_item_metadata(i, str(item.get("id", item.get("label", ""))))
		else:
			node.add_item(str(item), i)
			node.set_item_metadata(i, str(item))
	var chosen := 0
	for i in items.size():
		var item = items[i]
		var id := str(item.get("id", item.get("label", ""))) if item is Dictionary else str(item)
		if id == selected:
			chosen = i
			break
	if items.size() > 0:
		node.select(chosen)
	return node


static func option_value(node: OptionButton) -> String:
	var index := node.selected
	if index < 0:
		return ""
	var data = node.get_item_metadata(index)
	if data == null:
		return node.get_item_text(index)
	return str(data)


static func option_select(node: OptionButton, value: String) -> void:
	for i in node.item_count:
		var data = node.get_item_metadata(i)
		if (data != null and str(data) == value) or node.get_item_text(i) == value:
			node.select(i)
			return


static func clear_option(node: OptionButton) -> void:
	node.clear()


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func divider() -> HSeparator:
	var sep := HSeparator.new()
	sep.modulate = Color("#2A3E5C")
	return sep


static func vec3_editor(value: Vector3, minimum: float, maximum: float, step: float, on_changed: Callable) -> HBoxContainer:
	var row := hbox(4)
	var spins: Array[SpinBox] = []
	for axis in 3:
		var s := spin(minimum, maximum, step, value[axis], 2 if step < 0.1 else 1)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.prefix = ["X", "Y", "Z"][axis]
		row.add_child(s)
		spins.append(s)
	for s in spins:
		s.value_changed.connect(func(_v):
			on_changed.call(Vector3(spins[0].value, spins[1].value, spins[2].value))
		)
	return row


static func vec3_row(label_text: String, value: Vector3, minimum: float, maximum: float, step: float, on_changed: Callable) -> HBoxContainer:
	var row := hbox(6)
	var lbl := muted(label_text)
	lbl.custom_minimum_size.x = 76
	row.add_child(lbl)
	var editor := vec3_editor(value, minimum, maximum, step, on_changed)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(editor)
	return row


static func color_editor(color: Color, on_changed: Callable) -> ColorPickerButton:
	var picker := ColorPickerButton.new()
	picker.color = color
	picker.edit_alpha = false
	picker.custom_minimum_size = Vector2(60, 28)
	picker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	picker.color_changed.connect(func(c): on_changed.call(c))
	return picker


static func color_row(label_text: String, color: Color, on_changed: Callable) -> HBoxContainer:
	var row := hbox(6)
	var lbl := muted(label_text)
	lbl.custom_minimum_size.x = 76
	row.add_child(lbl)
	row.add_child(color_editor(color, on_changed))
	return row


static func list_button(text: String, selected: bool, on_pressed: Callable) -> Button:
	var node := Button.new()
	node.text = text
	node.theme_type_variation = "ListButton"
	node.toggle_mode = true
	node.button_pressed = selected
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.focus_mode = Control.FOCUS_NONE
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.clip_text = true
	node.custom_minimum_size.x = 0
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.pressed.connect(func(): on_pressed.call())
	return node


static func badge(text: String, color: Color = ThemeBuilder.ACCENT) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", 11)
	node.add_theme_color_override("font_color", color)
	return node
