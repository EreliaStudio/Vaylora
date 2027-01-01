extends RefCounted
## Generic icon helpers for the SketchUp-style modeling UI. Icons are plain white-stroke
## SVGs in `addons/voxel_framework/icons/` modulated by the button icon theme colors.

const DIR := "res://addons/voxel_framework/icons/"
static var _cache: Dictionary = {}


static func texture(icon_name: String) -> Texture2D:
	if not _cache.has(icon_name):
		var path := DIR + icon_name + ".svg"
		var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
		_cache[icon_name] = tex
	return _cache[icon_name] as Texture2D


static func apply_icon(button: Button, icon_name: String, tooltip: String = "", icon_px: int = 20) -> Button:
	button.text = ""
	button.icon = texture(icon_name)
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_constant_override("icon_max_width", icon_px)
	return button


static func apply_menu_icon(button: MenuButton, icon_name: String, tooltip: String = "", icon_px: int = 20) -> MenuButton:
	button.text = ""
	button.icon = texture(icon_name)
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_constant_override("icon_max_width", icon_px)
	button.add_theme_color_override("icon_normal_color", Color("#DCE8F8"))
	button.add_theme_color_override("icon_hover_color", Color("#FFFFFF"))
	button.add_theme_color_override("icon_pressed_color", Color("#FFFFFF"))
	button.add_theme_color_override("icon_focus_color", Color("#FFFFFF"))
	button.add_theme_color_override("icon_disabled_color", Color("#566A86"))
	return button
