class_name UiTheme
extends RefCounted
## Zentrales UI-Theme (Panels, Buttons, Labels, ProgressBar). Palette siehe docs/ART.md.
## Verwendung: `control.theme = UiTheme.get_theme()`; Varianten per `theme_type_variation`:
## PanelContainer: "PanelAccent" | Label: "GoldLabel", "Big", "Title", "Huge", "Hint" | Button: "ShopButton", "Choice", "Primary".

const INK := Color("1b1722")
const PANEL_BG := Color(0.106, 0.118, 0.165, 0.93)
const PANEL_ACCENT_BG := Color(0.13, 0.12, 0.20, 0.97)
const BORDER := Color("8a6a3c")
const BORDER_LIGHT := Color("cfa96b")
const BTN := Color("2c3446")
const BTN_HOVER := Color("3a4560")
const BTN_PRESSED := Color("4b5a80")
const TEXT := Color("f5ecd6")
const TEXT_DIM := Color("a9a79f")
const GOLD := Color("f5c83b")
const EXP := Color("a66bf0")

static var _theme: Theme

static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme

static func box(bg: Color, border: Color, border_w := 2, radius := 8, margin := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	s.anti_aliasing = true
	return s

static func _build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16

	# Panels
	var panel := box(PANEL_BG, BORDER)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 6
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_type_variation("PanelAccent", "PanelContainer")
	var accent := box(PANEL_ACCENT_BG, BORDER_LIGHT, 3, 12, 14)
	accent.shadow_color = Color(0, 0, 0, 0.5)
	accent.shadow_size = 10
	t.set_stylebox("panel", "PanelAccent", accent)

	# Buttons
	t.set_stylebox("normal", "Button", box(BTN, Color("4b5670"), 2, 6, 8))
	t.set_stylebox("hover", "Button", box(BTN_HOVER, BORDER_LIGHT, 2, 6, 8))
	t.set_stylebox("pressed", "Button", box(BTN_PRESSED, GOLD, 2, 6, 8))
	t.set_stylebox("hover_pressed", "Button", box(BTN_PRESSED, GOLD, 2, 6, 8))
	t.set_stylebox("disabled", "Button", box(Color(0.17, 0.19, 0.25, 0.8), Color("353c4e"), 2, 6, 8))
	var focus := box(Color(0, 0, 0, 0), Color("fff2c4"), 3, 6, 8)   # gut sichtbarer Tastatur-Fokusrahmen
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("focus", "CheckButton", focus)
	t.set_stylebox("focus", "OptionButton", focus)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", TEXT_DIM)
	t.set_color("icon_normal_color", "Button", Color.WHITE)
	t.set_constant("h_separation", "Button", 8)
	t.set_constant("icon_max_width", "Button", 44)
	t.set_type_variation("ShopButton", "Button")
	t.set_font_size("font_size", "ShopButton", 15)
	t.set_type_variation("Choice", "Button")
	t.set_font_size("font_size", "Choice", 18)
	t.set_type_variation("Primary", "Button")
	t.set_stylebox("normal", "Primary", box(Color("3d6b3a"), Color("7bbd62"), 2, 8, 10))
	t.set_stylebox("hover", "Primary", box(Color("4c8247"), Color("a8e08c"), 2, 8, 10))
	t.set_stylebox("pressed", "Primary", box(Color("2f5530"), GOLD, 2, 8, 10))
	t.set_font_size("font_size", "Primary", 20)

	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 3)
	t.set_type_variation("GoldLabel", "Label")
	t.set_color("font_color", "GoldLabel", GOLD)
	t.set_font_size("font_size", "GoldLabel", 20)
	t.set_type_variation("Title", "Label")
	t.set_font_size("font_size", "Title", 28)
	t.set_color("font_color", "Title", Color("fff2c4"))
	t.set_type_variation("Big", "Label")
	t.set_font_size("font_size", "Big", 20)
	t.set_type_variation("Huge", "Label")
	t.set_font_size("font_size", "Huge", 40)
	t.set_color("font_color", "Huge", Color("fff2c4"))
	t.set_type_variation("Hint", "Label")
	t.set_font_size("font_size", "Hint", 13)
	t.set_color("font_color", "Hint", TEXT_DIM)
	t.set_constant("outline_size", "Hint", 2)

	# Fortschrittsbalken (EXP)
	var bg := box(Color(0.07, 0.07, 0.11, 0.9), Color("4b5670"), 1, 5, 0)
	var fill := box(EXP, Color("d8b4ff"), 1, 5, 0)
	t.set_stylebox("background", "ProgressBar", bg)
	t.set_stylebox("fill", "ProgressBar", fill)
	return t

## Icon-Textur aus dem Atlas (gold, exp, heart, wave, pause, speed1..3).
static func icon(name: String) -> AtlasTexture:
	return Art.tex("icon/" + name)
