extends RefCounted
## Couleurs et éléments d'interface communs (écran titre, menus).

const BONE := Color(0.86, 0.8, 0.68)
const BONE_DIM := Color(0.6, 0.56, 0.48)
const BRONZE := Color(0.55, 0.42, 0.24)
const GOLD := Color(0.92, 0.76, 0.45)
const BLOOD := Color(0.62, 0.08, 0.06)
const SOUL := Color(0.62, 0.8, 1.0)
const LOCKED := Color(0.4, 0.38, 0.35)


static func label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	return l


static func panel_style(alpha := 0.92) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.045, 0.04, alpha)
	s.border_color = BRONZE
	s.set_border_width_all(2)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(22)
	s.shadow_color = Color(0, 0, 0, 0.6)
	s.shadow_size = 16
	return s


static func box_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func button(text: String, min_size := Vector2(300, 52)) -> Button:
	var b := Button.new()
	b.pressed.connect(func(): Sound.play("click"))
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", BONE)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_disabled_color", LOCKED)
	b.add_theme_stylebox_override("normal", box_style(Color(0.09, 0.08, 0.07, 0.9), Color(0.25, 0.2, 0.14)))
	b.add_theme_stylebox_override("hover", box_style(Color(0.14, 0.11, 0.08, 0.95), GOLD))
	b.add_theme_stylebox_override("focus", box_style(Color(0.12, 0.1, 0.08, 0.95), GOLD))
	b.add_theme_stylebox_override("pressed", box_style(Color(0.18, 0.13, 0.08, 0.95), GOLD))
	b.add_theme_stylebox_override("disabled", box_style(Color(0.06, 0.06, 0.06, 0.8), Color(0.18, 0.17, 0.16)))
	return b


static func progress_bar(value: float, max_value: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.max_value = max_value
	bar.value = value
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.03, 0.03, 0.9)
	bg.border_color = Color(0.25, 0.2, 0.14)
	bg.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar
