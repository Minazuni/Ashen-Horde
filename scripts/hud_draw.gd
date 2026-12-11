extends RefCounted
## Petites fonctions de dessin partagées par les éléments du HUD (hud_widgets.gd).


## Texte centré sur `center`, avec contour noir.
static func text(ci: CanvasItem, value: String, center: Vector2, size: int, color: Color, outline := 5) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := Vector2(center.x - w * 0.5, center.y + (font.get_ascent(size) - font.get_descent(size)) * 0.5)
	if outline > 0:
		ci.draw_string_outline(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0, 0, 0, 0.95))
	ci.draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Part de disque (sens horaire depuis midi) commençant à `start_frac`, couvrant `frac`.
static func pie(center: Vector2, radius: float, start_frac: float, frac: float, steps := 48) -> PackedVector2Array:
	var pts := PackedVector2Array([center])
	var n := maxi(2, ceili(steps * frac))
	for i in n + 1:
		var a := TAU * (start_frac + frac * float(i) / n) - PI * 0.5
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	return pts


## Arc (contour) sens horaire depuis midi.
static func arc(ci: CanvasItem, center: Vector2, radius: float, frac: float, color: Color, width: float) -> void:
	if frac <= 0.0:
		return
	ci.draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * frac, maxi(8, ceili(48 * frac)), color, width, true)
