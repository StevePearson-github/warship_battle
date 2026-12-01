class_name UITheme
extends RefCounted
## "Tactical console" UI theme, built in code so it is easy to tweak.

const ACCENT := Color(0.25, 0.85, 1.0)
const ACCENT_DIM := Color(0.12, 0.4, 0.55)
const AMBER := Color(1.0, 0.72, 0.2)
const DANGER := Color(1.0, 0.28, 0.22)
const OK := Color(0.35, 1.0, 0.6)
const PANEL_BG := Color(0.015, 0.04, 0.08, 0.86)
const TEXT := Color(0.86, 0.94, 1.0)
const TEXT_DIM := Color(0.55, 0.68, 0.78)

static var _mono: Font
static var _display: Font
static var _body: Font
static var _theme: Theme


static func mono_font() -> Font:
	if _mono == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["DIN Alternate", "Menlo", "Consolas", "Roboto Mono", "DejaVu Sans Mono", "monospace"])
		f.font_weight = 600
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_mono = f
	return _mono


static func display_font() -> Font:
	if _display == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Avenir Next Condensed", "Bahnschrift", "Roboto Condensed", "Arial Narrow", "sans-serif"])
		f.font_weight = 800
		f.font_stretch = 75
		_display = f
	return _display


static func body_font() -> Font:
	if _body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Avenir Next", "Segoe UI", "Roboto", "Helvetica Neue", "sans-serif"])
		f.font_weight = 500
		_body = f
	return _body


static func _box(bg: Color, border: Color, bw := 2, skew := 0.0, radius := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.skew = Vector2(skew, 0)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 20

	# Buttons: skewed tactical plates.
	var normal := _box(Color(0.03, 0.09, 0.15, 0.85), ACCENT_DIM, 2, 0.18)
	var hover := _box(Color(0.06, 0.22, 0.32, 0.95), ACCENT, 2, 0.18)
	hover.shadow_color = Color(ACCENT, 0.35)
	hover.shadow_size = 10
	var pressed := _box(Color(0.15, 0.55, 0.7, 1.0), Color(0.7, 0.95, 1.0), 2, 0.18)
	var disabled := _box(Color(0.03, 0.05, 0.07, 0.6), Color(0.12, 0.16, 0.2), 2, 0.18)
	var focus := _box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.8), 2, 0.18)
	focus.draw_center = false
	for cls in ["Button", "OptionButton", "CheckButton", "MenuButton"]:
		t.set_stylebox("normal", cls, normal)
		t.set_stylebox("hover", cls, hover)
		t.set_stylebox("pressed", cls, pressed)
		t.set_stylebox("hover_pressed", cls, pressed)
		t.set_stylebox("disabled", cls, disabled)
		t.set_stylebox("focus", cls, focus)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, Color(0.4, 0.45, 0.5))
		t.set_font("font", cls, display_font())
		t.set_font_size("font_size", cls, 22)
	t.set_stylebox("normal", "CheckButton", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	t.set_stylebox("hover", "CheckButton", _box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0))
	t.set_stylebox("pressed", "CheckButton", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	t.set_stylebox("hover_pressed", "CheckButton", _box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0))

	var panel := _box(PANEL_BG, Color(ACCENT, 0.35), 1, 0.0, 2)
	panel.content_margin_left = 24
	panel.content_margin_right = 24
	panel.content_margin_top = 20
	panel.content_margin_bottom = 20
	panel.shadow_color = Color(0, 0, 0, 0.5)
	panel.shadow_size = 18
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	var popup := panel.duplicate()
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("hover", "PopupMenu", _box(Color(ACCENT, 0.25), Color(0, 0, 0, 0), 0))
	t.set_font_size("font_size", "PopupMenu", 20)

	t.set_color("font_color", "Label", TEXT)
	t.set_font_size("font_size", "Label", 20)

	var le := _box(Color(0.0, 0.02, 0.04, 0.9), ACCENT_DIM, 2)
	var le_focus := _box(Color(0.0, 0.04, 0.07, 0.95), ACCENT, 2)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_font("font", "LineEdit", mono_font())
	t.set_font_size("font_size", "LineEdit", 22)
	t.set_color("font_color", "LineEdit", Color.WHITE)
	t.set_color("caret_color", "LineEdit", ACCENT)

	var slider_bg := _box(Color(0.05, 0.1, 0.15), Color(0, 0, 0, 0), 0)
	slider_bg.content_margin_top = 3
	slider_bg.content_margin_bottom = 3
	var slider_fill := _box(ACCENT, Color(0, 0, 0, 0), 0)
	slider_fill.content_margin_top = 3
	slider_fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider_bg)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	var sep := StyleBoxLine.new()
	sep.color = Color(ACCENT, 0.25)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)

	var tip := _box(Color(0.0, 0.03, 0.06, 0.95), ACCENT_DIM, 1)
	t.set_stylebox("panel", "TooltipPanel", tip)
	_theme = t
	return t


## Big heading label.
static func heading(text: String, size := 48, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func caption(text: String, size := 16, color := TEXT_DIM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", mono_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, min_w := 280) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 54)
	b.focus_mode = Control.FOCUS_ALL
	return b


## Anchor `c` to a screen corner/edge with a pixel offset. The rect is collapsed
## onto the anchor point and grows away from the screen edge as content sizes it,
## so right/bottom-anchored panels never spill off-screen.
static func pin(c: Control, preset: Control.LayoutPreset, off: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_right = off.x
	c.offset_top = off.y
	c.offset_bottom = off.y
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if c.anchor_left == 1.0 else (Control.GROW_DIRECTION_BOTH if c.anchor_left == 0.5 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if c.anchor_top == 1.0 else (Control.GROW_DIRECTION_BOTH if c.anchor_top == 0.5 else Control.GROW_DIRECTION_END)
