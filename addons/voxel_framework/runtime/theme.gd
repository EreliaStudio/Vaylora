extends RefCounted
## "Slate & Cyan" theme for the Voxel Studio creator screen (validated mockup palette).

const BG0 := Color("#0A1120")
const BG1 := Color("#0D1626")
const BG2 := Color("#111B2E")
const BG3 := Color("#15223A")
const BG4 := Color("#1C2C48")
const LINE1 := Color("#1E2D45")
const LINE2 := Color("#2A3E5C")
const TEXT0 := Color("#EAF1FC")
const TEXT1 := Color("#A9BCD8")
const TEXT2 := Color("#7389A8")
const ACCENT := Color("#38BDF8")
const ACCENT2 := Color("#7DD3FC")
const ACCENT_PRESS := Color("#0EA5E9")
const ACCENT_INK := Color("#052033")
const AMBER := Color("#FBBF24")
const GREEN := Color("#34D399")
const RED := Color("#F87171")


static func flat(bg: Color, border: Color, border_width: int = 1, radius: int = 8, margin_h: float = 12.0, margin_v: float = 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_width
	sb.border_width_top = border_width
	sb.border_width_right = border_width
	sb.border_width_bottom = border_width
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


static func _apply_button(theme: Theme, type_name: String, normal: StyleBoxFlat, hover: StyleBoxFlat, pressed: StyleBoxFlat, disabled: StyleBoxFlat, font_color: Color, font_hover: Color, font_pressed: Color, font_disabled: Color) -> void:
	theme.set_stylebox("normal", type_name, normal)
	theme.set_stylebox("hover", type_name, hover)
	theme.set_stylebox("pressed", type_name, pressed)
	theme.set_stylebox("disabled", type_name, disabled)
	var focus := flat(Color(0, 0, 0, 0), ACCENT, 2, 8)
	theme.set_stylebox("focus", type_name, focus)
	theme.set_color("font_color", type_name, font_color)
	theme.set_color("font_hover_color", type_name, font_hover)
	theme.set_color("font_pressed_color", type_name, font_pressed)
	theme.set_color("font_hover_pressed_color", type_name, font_pressed)
	theme.set_color("font_focus_color", type_name, font_hover)
	theme.set_color("font_disabled_color", type_name, font_disabled)
	theme.set_color("icon_normal_color", type_name, font_color)
	theme.set_color("icon_hover_color", type_name, font_hover)
	theme.set_color("icon_pressed_color", type_name, font_pressed)
	theme.set_color("icon_focus_color", type_name, font_hover)
	theme.set_color("icon_disabled_color", type_name, font_disabled)


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14

	var regular: Font = ThemeDB.fallback_font
	var bold := FontVariation.new()
	bold.base_font = regular
	bold.variation_embolden = 0.6

	theme.set_font("font", "Label", regular)
	theme.set_font_size("font_size", "Label", 14)
	theme.set_color("font_color", "Label", TEXT1)

	theme.set_type_variation("TitleLabel", "Label")
	theme.set_font("font", "TitleLabel", bold)
	theme.set_font_size("font_size", "TitleLabel", 19)
	theme.set_color("font_color", "TitleLabel", TEXT0)

	theme.set_type_variation("BoldLabel", "Label")
	theme.set_font("font", "BoldLabel", bold)
	theme.set_font_size("font_size", "BoldLabel", 14)
	theme.set_color("font_color", "BoldLabel", TEXT0)

	theme.set_type_variation("SectionLabel", "Label")
	theme.set_font("font", "SectionLabel", bold)
	theme.set_font_size("font_size", "SectionLabel", 11)
	theme.set_color("font_color", "SectionLabel", Color("#6E94C4"))

	theme.set_type_variation("BodyLabel", "Label")
	theme.set_font_size("font_size", "BodyLabel", 14)
	theme.set_color("font_color", "BodyLabel", TEXT1)

	theme.set_type_variation("MutedLabel", "Label")
	theme.set_font_size("font_size", "MutedLabel", 12)
	theme.set_color("font_color", "MutedLabel", TEXT2)

	theme.set_type_variation("CalloutLabel", "Label")
	theme.set_font_size("font_size", "CalloutLabel", 13)
	theme.set_color("font_color", "CalloutLabel", Color("#BFE6FA"))

	# --- Buttons -------------------------------------------------------
	_apply_button(
		theme, "Button",
		flat(Color("#1A2A45"), Color("#31496D")),
		flat(Color("#294066"), Color("#42618E")),
		flat(Color("#16243C"), Color("#2A4164")),
		flat(Color("#131F33"), Color("#1F2E46")),
		Color("#DCE8F8"), Color("#FFFFFF"), Color("#FFFFFF"), Color("#566A86"))

	theme.set_type_variation("PrimaryButton", "Button")
	_apply_button(
		theme, "PrimaryButton",
		flat(Color("#38BDF8"), Color("#6AD6FD")),
		flat(Color("#67D3FC"), Color("#9BE4FF")),
		flat(Color("#1D9CD6"), Color("#2CB2EE")),
		flat(Color("#1A2940"), Color("#253853")),
		ACCENT_INK, ACCENT_INK, Color("#02131F"), Color("#5C708D"))
	theme.set_font("font", "PrimaryButton", bold)

	theme.set_type_variation("DangerButton", "Button")
	_apply_button(
		theme, "DangerButton",
		flat(Color("#2A1821"), Color("#542B37")),
		flat(Color("#3D2029"), Color("#7A3A48")),
		flat(Color("#20121A"), Color("#4A2531")),
		flat(Color("#181F2D"), Color("#242F42")),
		Color("#F3A2A2"), Color("#FFD0D0"), Color("#FFD0D0"), Color("#5A667A"))

	theme.set_type_variation("GhostButton", "Button")
	_apply_button(
		theme, "GhostButton",
		flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0)),
		flat(Color("#192A45"), Color("#263E61")),
		flat(Color("#12203A"), Color("#1F3352")),
		flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0)),
		TEXT1, TEXT0, TEXT0, Color("#4E607B"))

	theme.set_type_variation("TabButton", "Button")
	var tab_normal := flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 9, 9.0, 6.0)
	var tab_hover := flat(Color(0.6, 0.72, 0.9, 0.06), Color(0, 0, 0, 0), 0, 9, 9.0, 6.0)
	var tab_pressed := flat(Color("#15233A"), Color("#2A3D5A"), 1, 9, 9.0, 6.0)
	tab_pressed.border_width_top = 2
	tab_pressed.border_color = ACCENT
	_apply_button(theme, "TabButton", tab_normal, tab_hover, tab_pressed, tab_normal, Color("#8FA6C5"), TEXT0, TEXT0, Color("#566A86"))
	theme.set_font("font", "TabButton", bold)

	theme.set_type_variation("ListButton", "Button")
	var list_normal := flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 7, 9.0, 4.0)
	var list_hover := flat(Color("#192A45"), Color("#263E61"), 1, 7, 9.0, 4.0)
	var list_pressed := flat(Color("#1D3152"), Color("#34527F"), 1, 7, 9.0, 4.0)
	var focus_list := flat(Color(0, 0, 0, 0), ACCENT, 2, 7)
	theme.set_stylebox("normal", "ListButton", list_normal)
	theme.set_stylebox("hover", "ListButton", list_hover)
	theme.set_stylebox("pressed", "ListButton", list_pressed)
	theme.set_stylebox("focus", "ListButton", focus_list)
	theme.set_color("font_color", "ListButton", TEXT1)
	theme.set_color("font_hover_color", "ListButton", TEXT0)
	theme.set_color("font_pressed_color", "ListButton", Color("#FFFFFF"))
	theme.set_font_size("font_size", "ListButton", 13)

	# --- Panels --------------------------------------------------------
	theme.set_stylebox("panel", "PanelContainer", flat(BG3, Color("#22334D"), 1, 11, 12.0, 10.0))
	theme.set_type_variation("InspectorPanel", "PanelContainer")
	theme.set_stylebox("panel", "InspectorPanel", flat(BG2, LINE1, 1, 0, 16.0, 14.0))
	theme.set_type_variation("PageBar", "PanelContainer")
	theme.set_stylebox("panel", "PageBar", flat(BG1, LINE1, 1, 0, 12.0, 0.0))
	theme.set_type_variation("CalloutPanel", "PanelContainer")
	var callout := flat(Color(0.22, 0.74, 0.97, 0.09), Color(0.22, 0.74, 0.97, 0.24), 1, 9, 11.0, 8.0)
	callout.border_width_left = 3
	callout.border_color = ACCENT
	theme.set_stylebox("panel", "CalloutPanel", callout)
	theme.set_type_variation("ErrorCalloutPanel", "PanelContainer")
	var error_callout := flat(Color(0.97, 0.44, 0.44, 0.09), Color(0.97, 0.44, 0.44, 0.26), 1, 9, 11.0, 8.0)
	error_callout.border_width_left = 3
	error_callout.border_color = RED
	theme.set_stylebox("panel", "ErrorCalloutPanel", error_callout)

	# --- Text fields ---------------------------------------------------
	var le_normal := flat(Color("#0C1524"), Color("#2A3D59"), 1, 7, 9.0, 5.0)
	var le_focus := flat(Color("#0C1524"), ACCENT, 1, 7, 9.0, 5.0)
	le_focus.expand_margin_left = 2.0
	le_focus.expand_margin_right = 2.0
	le_focus.expand_margin_top = 2.0
	le_focus.expand_margin_bottom = 2.0
	le_focus.shadow_color = Color(0.22, 0.74, 0.97, 0.20)
	le_focus.shadow_size = 3
	theme.set_stylebox("normal", "LineEdit", le_normal)
	theme.set_stylebox("focus", "LineEdit", le_focus)
	theme.set_stylebox("read_only", "LineEdit", flat(Color("#0E1828"), Color("#1F2E46"), 1, 7, 9.0, 5.0))
	theme.set_color("font_color", "LineEdit", TEXT0)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT2)
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_font_size("font_size", "LineEdit", 14)

	# --- CheckBox ------------------------------------------------------
	theme.set_color("font_color", "CheckBox", TEXT1)
	theme.set_color("font_hover_color", "CheckBox", TEXT0)
	theme.set_color("font_pressed_color", "CheckBox", TEXT0)
	theme.set_font_size("font_size", "CheckBox", 13)

	# --- Tooltip & misc -------------------------------------------------
	theme.set_stylebox("panel", "TooltipPanel", flat(Color("#0B1423"), Color("#2E4A70"), 1, 8, 8.0, 5.0))
	theme.set_color("font_color", "TooltipLabel", TEXT0)
	theme.set_font_size("font_size", "TooltipLabel", 12)

	# --- Scrollbars -----------------------------------------------------
	for bar_type in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", bar_type, flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4, 3.0, 3.0))
		theme.set_stylebox("grabber", bar_type, flat(Color("#2A4166"), Color("#2A4166"), 0, 4, 3.0, 3.0))
		theme.set_stylebox("grabber_highlight", bar_type, flat(Color("#3A5A8C"), Color("#3A5A8C"), 0, 4, 3.0, 3.0))
		theme.set_stylebox("grabber_pressed", bar_type, flat(Color("#38BDF8"), Color("#38BDF8"), 0, 4, 3.0, 3.0))

	return theme


static func title_label(text: String, size: int = 19) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "TitleLabel"
	label.add_theme_font_size_override("font_size", size)
	return label


static func section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "SectionLabel"
	return label


static func body_label(text: String, muted: bool = false, wrap: bool = true) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "MutedLabel" if muted else "BodyLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return label


static func bold_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "BoldLabel"
	return label
