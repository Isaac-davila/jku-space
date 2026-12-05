class_name Look
## Design aus dem Figma (Farben, Schrift, Größen). NUR hier ändern.
## Schriftgrößen sind in vh = Prozent der Bildschirmhöhe → passen sich jedem Gerät an.

const FRAME := Color("5b5c86")        # Rahmenfarbe, Schriftfarbe
const BOX := Color("c4bfc3")          # Sprechblasenbox
const BUTTON := Color("bab6bc")       # Buttons
const BUTTON_SHADOW := Color("8b7ea1")  # Schatten Buttons
const BUTTON_HIGHLIGHT := Color("d1c5ae")  # Highlights Buttons
const BLACK := Color("000000")
const WHITE := Color("f4f2f6")

const H1_VH := 4.5   # Namedisplay & Buttons
const H2_VH := 3.5   # Black Screens
const P_VH := 3.0    # Text

static var _font: FontFile


static func font() -> FontFile:
	if _font == null:
		_font = load("res://assets/fonts/Datatype-Regular.woff2")
	return _font


## Pixelgröße für einen vh-Wert bei Bildschirmhöhe h.
static func vh(value: float, h: float) -> int:
	return maxi(8, roundi(h * value / 100.0))


static func label(color: Color = FRAME) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font())
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Button im Figma-Stil (grau, lila Rahmen, lila Schatten, beige beim Drüberfahren/Tippen).
static func button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, FRAME)
	b.add_theme_stylebox_override("normal", _button_box(BUTTON))
	b.add_theme_stylebox_override("hover", _button_box(BUTTON_HIGHLIGHT))
	b.add_theme_stylebox_override("pressed", _button_box(BUTTON_HIGHLIGHT.darkened(0.08)))
	b.add_theme_stylebox_override("hover_pressed", _button_box(BUTTON_HIGHLIGHT.darkened(0.08)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


static func _button_box(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = FRAME
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.shadow_color = BUTTON_SHADOW
	s.shadow_size = 1
	s.shadow_offset = Vector2(-4, 4)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


## Passt die Button-Polsterung an die Bildschirmhöhe an.
static func size_button(b: Button, h: float, font_size: int) -> void:
	b.add_theme_font_size_override("font_size", font_size)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var s: StyleBoxFlat = b.get_theme_stylebox(st)
		s.content_margin_left = h * 0.025
		s.content_margin_right = h * 0.02
		s.content_margin_top = h * 0.008
		s.content_margin_bottom = h * 0.008
		s.shadow_offset = Vector2(-1, 1) * maxf(3.0, h * 0.006)
		s.set_border_width_all(maxi(2, roundi(h * 0.003)))
