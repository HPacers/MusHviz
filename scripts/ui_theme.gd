extends RefCounted
## Общая тема HUD MusHviz: тёмные полупрозрачные панели в стиле XMB / Frutiger Aero,
## неоновый accent и крупные элементы под пальцы.

const FONT_SIZE := 30
const BUTTON_HEIGHT := 76
const CONTROL_HEIGHT := 76


static func make_style(bg: Color, border: Color, radius := 18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	var accent := Color(0.25, 0.75, 1.0)
	var text := Color(0.9, 0.95, 1.0)
	var panel_bg := Color(0.03, 0.05, 0.12, 0.85)

	theme.set_stylebox("panel", "PanelContainer", make_style(panel_bg, Color(accent, 0.5)))
	theme.set_stylebox("panel", "PopupMenu", make_style(panel_bg, Color(accent, 0.5)))

	theme.set_stylebox("normal", "Button", make_style(Color(0.08, 0.14, 0.28, 0.9), Color(accent, 0.6)))
	theme.set_stylebox("hover", "Button", make_style(Color(0.12, 0.24, 0.45, 0.95), accent))
	theme.set_stylebox("pressed", "Button", make_style(Color(0.2, 0.45, 0.8, 0.95), accent))
	theme.set_stylebox("disabled", "Button", make_style(Color(0.1, 0.1, 0.15, 0.5), Color(0.4, 0.4, 0.4, 0.4)))
	theme.set_stylebox("focus", "Button", make_style(Color(0, 0, 0, 0), accent))
	theme.set_color("font_color", "Button", text)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(0.5, 0.5, 0.55))
	theme.set_font_size("font_size", "Button", FONT_SIZE)

	theme.set_stylebox("normal", "LineEdit", make_style(Color(0.05, 0.08, 0.18, 0.92), Color(accent, 0.6)))
	theme.set_stylebox("focus", "LineEdit", make_style(Color(0.05, 0.08, 0.18, 0.95), accent))
	theme.set_color("font_color", "LineEdit", text)
	theme.set_color("font_placeholder_color", "LineEdit", Color(0.6, 0.65, 0.75))
	theme.set_font_size("font_size", "LineEdit", FONT_SIZE)

	theme.set_color("font_color", "Label", text)
	theme.set_font_size("font_size", "Label", FONT_SIZE)

	theme.set_color("font_color", "PopupMenu", text)
	theme.set_font_size("font_size", "PopupMenu", FONT_SIZE)
	return theme
