extends Control
## Emblème d'une famille d'amélioration, dessiné en formes simples (aucune image) :
## arme (épée), survie (cœur), mobilité (chevrons), fortune (œil), compétences
## (étoile), bénédiction unique (gemme). `glow` (0 à 1) fait pulser l'anneau.

var kind := "weapon"
var color := Color(0.92, 0.76, 0.45)
var ring_color := Color(0.55, 0.42, 0.24)
var glow := 0.0:
	set(v):
		glow = v
		queue_redraw()
var spin := 0.0:
	set(v):
		spin = v
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(76, 76)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 3.0
	# Halo, disque sombre et anneau de la rareté.
	if glow > 0.0:
		draw_circle(c, r + 3.0, Color(ring_color, 0.25 * glow))
	draw_circle(c, r, Color(0.06, 0.05, 0.045))
	draw_circle(c, r * 0.82, Color(color.darkened(0.75), 0.9))
	draw_arc(c, r, 0.0, TAU, 48, ring_color.lerp(Color.WHITE, 0.25 * glow), 2.5, true)
	draw_arc(c, r * 0.82, spin, spin + TAU * 0.75, 32, Color(color, 0.35), 1.2, true)
	var s := r * 0.5
	match kind:
		"weapon":
			_sword(c, s)
		"survival":
			_heart(c, s)
		"mobility":
			_chevrons(c, s)
		"skill":
			_star(c, s * 1.15, 5)
		"diamond":
			_gem(c, s * 1.2)
		_:
			_eye(c, s)


func _sword(c: Vector2, s: float) -> void:
	var d := Vector2(1, -1).normalized()
	var n := Vector2(d.y, -d.x)
	var tip := c + d * s * 1.3
	var base := c - d * s * 0.55
	draw_colored_polygon(PackedVector2Array([tip, base + n * s * 0.18, base - n * s * 0.18]), color)
	draw_line(base + n * s * 0.55, base - n * s * 0.55, color, 3.0, true)
	draw_line(base, c - d * s * 1.15, color.darkened(0.2), 3.5, true)
	draw_circle(c - d * s * 1.2, 3.0, color)


func _heart(c: Vector2, s: float) -> void:
	var off := Vector2(s * 0.45, -s * 0.2)
	draw_circle(c + Vector2(-off.x, off.y), s * 0.52, color)
	draw_circle(c + off, s * 0.52, color)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-s * 0.97, -s * 0.05), c + Vector2(s * 0.97, -s * 0.05), c + Vector2(0, s * 1.05)]), color)


func _chevrons(c: Vector2, s: float) -> void:
	for k in 2:
		var x := c.x - s * 0.55 + k * s * 0.7
		draw_polyline(PackedVector2Array([Vector2(x, c.y - s * 0.75), Vector2(x + s * 0.55, c.y), Vector2(x, c.y + s * 0.75)]),
				color if k == 1 else color.darkened(0.3), 4.0, true)


func _star(c: Vector2, s: float, points: int) -> void:
	var pts := PackedVector2Array()
	for k in points * 2:
		var a := -PI / 2.0 + k * PI / points + spin * 0.15
		pts.append(c + Vector2(cos(a), sin(a)) * (s if k % 2 == 0 else s * 0.45))
	draw_colored_polygon(pts, color)


func _gem(c: Vector2, s: float) -> void:
	var top := PackedVector2Array([c + Vector2(-s, -s * 0.2), c + Vector2(-s * 0.55, -s * 0.7),
		c + Vector2(s * 0.55, -s * 0.7), c + Vector2(s, -s * 0.2)])
	var body := PackedVector2Array([c + Vector2(-s, -s * 0.2), c + Vector2(s, -s * 0.2), c + Vector2(0, s * 0.95)])
	draw_colored_polygon(body, color.darkened(0.15))
	draw_colored_polygon(top, color.lightened(0.25))
	draw_line(c + Vector2(-s * 0.3, -s * 0.2), c + Vector2(0, s * 0.95), Color(1, 1, 1, 0.5), 1.5, true)
	draw_line(c + Vector2(s * 0.3, -s * 0.2), c + Vector2(0, s * 0.95), Color(1, 1, 1, 0.3), 1.5, true)


func _eye(c: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	for k in 25:
		var t := k / 24.0
		pts.append(c + Vector2(lerpf(-s, s, t), -sin(t * PI) * s * 0.6))
	for k in range(1, 24):
		var t := 1.0 - k / 24.0
		pts.append(c + Vector2(lerpf(-s, s, t), sin(t * PI) * s * 0.6))
	draw_colored_polygon(pts, color.darkened(0.35))
	draw_circle(c, s * 0.42, color)
	draw_circle(c, s * 0.18, Color(0.05, 0.04, 0.03))
