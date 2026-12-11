extends RefCounted
## Éléments dessinés du HUD : orbe de liquide, case de compétence avec balayage de
## recharge, fiche d'allié. Chacun se redessine seulement quand ce qu'il affiche
## change (valeurs arrondies), pour ne pas recalculer l'interface à chaque image.

const BONE := Color(0.86, 0.8, 0.68)
const BONE_DIM := Color(0.6, 0.56, 0.48)
const GOLD := Color(0.92, 0.76, 0.45)
const BLOOD := Color(0.62, 0.08, 0.06)
const ORB_SHADER := preload("res://shaders/hud_orb.gdshader")
const ORB_FRAME := preload("res://assets/textures/ui/orb_frame.png")
const SLOT_FRAME := preload("res://assets/textures/ui/slot_frame.png")
const PARTY_FRAME := preload("res://assets/textures/ui/party_frame.png")
const Draw := preload("res://scripts/hud_draw.gd")


# ---------------------------------------------------------------- orbe

class Orb extends Control:
	## Orbe de liquide encadré (vie, âmes). `value_text` s'écrit au centre.
	var _liquid: ColorRect
	var _mat: ShaderMaterial
	var _frame: TextureRect
	var _overlay: Control
	var _fill := 1.0
	var _trail := 1.0
	var _text := ""
	var _sub := ""
	var text_color := BONE
	var _pulse := 0.0
	## Vitesse de descente de la traînée (part par seconde).
	var trail_speed := 0.6
	var low_warning := false

	func _init(diameter: float, top: Color, bottom: Color, trail_col: Color) -> void:
		custom_minimum_size = Vector2(diameter, diameter)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mat = ShaderMaterial.new()
		_mat.shader = ORB_SHADER
		_mat.set_shader_parameter("liquid_top", top)
		_mat.set_shader_parameter("liquid_bottom", bottom)
		_mat.set_shader_parameter("trail_color", trail_col)
		_liquid = ColorRect.new()
		_liquid.material = _mat
		_liquid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_liquid)
		# Le trou du cadre généré : centre (0,5 ; 0,513), rayon 0,335 de la largeur.
		var r := diameter * 0.345
		_liquid.position = Vector2(diameter * 0.5 - r, diameter * 0.513 - r)
		_liquid.size = Vector2(r * 2.0, r * 2.0)
		_frame = TextureRect.new()
		_frame.texture = ORB_FRAME
		_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_frame.stretch_mode = TextureRect.STRETCH_SCALE
		_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.size = Vector2(diameter, diameter)
		add_child(_frame)
		# Le texte se dessine sur un calque au-dessus du liquide et du cadre.
		_overlay = Control.new()
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.size = Vector2(diameter, diameter)
		add_child(_overlay)
		_overlay.draw.connect(_draw_text)
		set_process(false)

	func set_value(fill: float, text: String, sub := "") -> void:
		fill = clampf(snappedf(fill, 0.002), 0.0, 1.0)
		if fill != _fill:
			if fill > _fill:
				_trail = maxf(_trail, fill)
			_fill = fill
			_mat.set_shader_parameter("fill", _visual(_fill))
			if _trail > _fill:
				set_process(true)
			else:
				_trail = _fill
				_mat.set_shader_parameter("trail", _visual(_trail))
			var agitated := low_warning and _fill < 0.3
			_mat.set_shader_parameter("agitation", (0.3 - _fill) / 0.3 if agitated else 0.0)
			if agitated:
				set_process(true)
		if text != _text or sub != _sub:
			_text = text
			_sub = sub
			_overlay.queue_redraw()

	## Le bas du trou est caché par le crâne du cadre : un peu de liquide reste
	## visible tant que la valeur n'est pas nulle.
	func _visual(v: float) -> float:
		return 0.0 if v <= 0.0 else lerpf(0.12, 0.97, v)

	func _process(delta: float) -> void:
		var prof_t := Prof.t()
		_process_step(delta)
		Prof.add(&"hud", prof_t)


	func _process_step(delta: float) -> void:
		var busy := false
		if _trail > _fill:
			# Courte pause puis descente : on voit ce qu'on vient de perdre.
			_trail = maxf(_fill, _trail - trail_speed * delta * (0.4 + (_trail - _fill) * 3.0))
			_mat.set_shader_parameter("trail", _visual(_trail))
			busy = true
		if low_warning and _fill < 0.3 and _fill > 0.0:
			_pulse += delta * (3.0 + (0.3 - _fill) * 12.0)
			_frame.modulate = Color(1, 1, 1).lerp(Color(1.6, 0.55, 0.5), 0.5 + 0.5 * sin(_pulse))
			busy = true
		elif _frame.modulate != Color.WHITE:
			_frame.modulate = Color.WHITE
		set_process(busy)

	## Le centre de l'orbe reste dégagé : la valeur s'écrit sur une petite plaque
	## posée au-dessus du cadre (« 730 / 730 », « Niveau 3 »).
	func _draw_text() -> void:
		var label := _text if _sub == "" else "%s %s" % [_text, _sub]
		if label == "":
			return
		var d := _overlay.size.x
		var font := ThemeDB.fallback_font
		var fs := 15
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22
		var plate := Rect2(Vector2(d * 0.5 - w * 0.5, -16), Vector2(w, 22))
		_overlay.draw_rect(plate, Color(0.04, 0.03, 0.025, 0.92))
		_overlay.draw_rect(plate, Color(0.55, 0.42, 0.24), false, 1.5)
		_overlay.draw_rect(plate.grow(-3), Color(0.92, 0.76, 0.45, 0.25), false, 1.0)
		Draw.text(_overlay, label, plate.get_center(), fs, text_color, 4)


# ---------------------------------------------------------------- case de compétence

class Slot extends Control:
	## Case carrée : nom abrégé au centre, touche en haut à gauche, balayage sombre
	## pendant la recharge avec les secondes restantes en gros, éclair quand prête.
	var color := GOLD
	var key_text := ""
	var title := ""
	## Icône du sort (null : deux lettres du nom à la place).
	var icon: Texture2D
	var _short_title := ""
	var glyph := ""
	var _frac := 0.0  # part de recharge restante (0 = prête)
	var _secs := ""
	var _charges := -1
	var _flash := 0.0
	var _ready := true
	var _side := 64.0

	func _init(side: float) -> void:
		custom_minimum_size = Vector2(side, side + 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_side = side
		set_process(false)

	func setup(name_text: String, key: String, col: Color, icon_tex: Texture2D = null) -> void:
		icon = icon_tex
		title = name_text
		# Sous la case, le nom tient dans la largeur de la case (+ marge).
		_short_title = name_text
		var f := ThemeDB.fallback_font
		while _short_title.length() > 4 and f.get_string_size(_short_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x > _side + 18:
			_short_title = _short_title.left(-1)
		if _short_title != name_text:
			_short_title = _short_title.strip_edges() + "."
		key_text = key
		color = col
		# Deux lettres : initiales des deux premiers mots, sinon début du nom.
		var words := name_text.replace("'", " ").split(" ", false)
		var big: Array[String] = []
		for w in words:
			if w.length() > 2:
				big.append(w)
		if big.size() >= 2:
			glyph = (big[0].left(1) + big[1].left(1)).to_upper()
		else:
			glyph = name_text.left(2).capitalize()
		queue_redraw()

	## `left` secondes restantes sur `total` ; `charges` < 0 : pas de charges.
	func set_cooldown(left: float, total: float, charges := -1) -> void:
		var frac := 0.0 if left <= 0.0 else clampf(left / maxf(total, 0.01), 0.0, 1.0)
		frac = snappedf(frac, 1.0 / 96.0)
		var secs := ""
		if left > 0.0:
			secs = ("%.1f" % left) if left < 3.0 else str(ceili(left))
		var ready := left <= 0.0
		if ready and not _ready:
			_flash = 1.0
			set_process(true)
		_ready = ready
		if frac != _frac or secs != _secs or charges != _charges:
			_frac = frac
			_secs = secs
			_charges = charges
			queue_redraw()

	func _process(delta: float) -> void:
		var prof_t := Prof.t()
		_process_step(delta)
		Prof.add(&"hud", prof_t)


	func _process_step(delta: float) -> void:
		_flash = maxf(_flash - delta * 2.5, 0.0)
		queue_redraw()
		if _flash <= 0.0:
			set_process(false)

	func _draw() -> void:
		var side := _side
		var inner := Rect2(Vector2(side, side) * 0.09, Vector2(side, side) * 0.82)
		var c := inner.get_center()
		# Fond teinté de la couleur du sort, plus vif quand il est prêt.
		var base := color.darkened(0.55) if _ready else color.darkened(0.82)
		if icon:
			# En recharge, l'icône est ternie ; le balayage assombrit la part restante.
			draw_texture_rect(icon, inner, false, Color.WHITE if _ready else Color(0.55, 0.55, 0.6))
		else:
			draw_rect(inner, base)
			draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.45)), Color(1, 1, 1, 0.06))
			Draw.text(self, glyph, c, int(side * 0.36), color.lightened(0.35) if _ready else color.darkened(0.3), 4)
		if _frac > 0.0:
			# Voile sombre sur la part qui reste à recharger (horaire depuis midi).
			var pts := Draw.pie(c, side * 0.75, 1.0 - _frac, _frac)
			draw_colored_polygon(_clip_to(pts, inner), Color(0, 0, 0, 0.72))
			# Aiguille lumineuse au bord du balayage.
			var a := TAU * (1.0 - _frac) - PI * 0.5
			var tip := c + Vector2(cos(a), sin(a)) * side * 0.75
			draw_line(c, _clip_point(c, tip, inner), Color(color.lightened(0.5), 0.9), 2.0)
		draw_texture_rect(SLOT_FRAME, Rect2(Vector2.ZERO, Vector2(side, side)), false, Color.WHITE if _ready else Color(0.7, 0.7, 0.7))
		if _frac > 0.0:
			Draw.text(self, _secs, c, int(side * 0.4), Color.WHITE, 7)
		if _flash > 0.0:
			draw_rect(inner, Color(1.0, 0.95, 0.8, _flash * 0.55))
			draw_rect(inner.grow(3.0 * _flash), Color(color.lightened(0.5), _flash), false, 3.0)
		# Touche en haut à gauche.
		var font := ThemeDB.fallback_font
		var ks := 14
		var kw := font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, ks).x + 10
		var krect := Rect2(Vector2(-4, -4), Vector2(maxf(kw, 20), 19))
		draw_rect(krect, Color(0.05, 0.04, 0.03, 0.92))
		draw_rect(krect, GOLD.darkened(0.3), false, 1.0)
		Draw.text(self, key_text, krect.get_center(), ks, GOLD if _ready else BONE_DIM, 0)
		# Charges en bas à droite (dash).
		if _charges >= 0:
			Draw.text(self, str(_charges), Vector2(side - 12, side - 13), 17, GOLD if _charges > 0 else BONE_DIM, 5)
		# Nom sous la case.
		Draw.text(self, _short_title, Vector2(side * 0.5, side + 10), 11, BONE if _ready else BONE_DIM, 4)

	func _clip_point(c: Vector2, p: Vector2, r: Rect2) -> Vector2:
		var d := p - c
		var t := 1.0
		if d.x != 0.0:
			t = minf(t, ((r.end.x if d.x > 0 else r.position.x) - c.x) / d.x)
		if d.y != 0.0:
			t = minf(t, ((r.end.y if d.y > 0 else r.position.y) - c.y) / d.y)
		return c + d * t

	## Le balayage est un disque plus grand que la case : on le coupe au carré.
	func _clip_to(pts: PackedVector2Array, r: Rect2) -> PackedVector2Array:
		var out := Geometry2D.intersect_polygons(pts, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
		return out[0] if not out.is_empty() else PackedVector2Array()


# ---------------------------------------------------------------- fiche d'allié

class PartyCard extends Control:
	## Allié en multijoueur, sur un cadre généré : portrait de sa classe dans le
	## médaillon, nom et niveau sur la plaque, vie dans la fente ; à terre, le
	## portrait s'assombrit et un anneau vert montre la relève.
	const WIDTH := 220.0
	# Repères du cadre (part de la largeur / hauteur de l'image).
	const PORTRAIT_C := Vector2(0.1786, 0.4774)
	const PORTRAIT_R := 0.118
	const NAME_RECT := Rect2(0.345, 0.32, 0.595, 0.20)
	const BAR_RECT := Rect2(0.3378, 0.5573, 0.6019, 0.1007)
	var _data := {}

	func _init() -> void:
		var h := WIDTH * PARTY_FRAME.get_height() / PARTY_FRAME.get_width()
		custom_minimum_size = Vector2(WIDTH, h)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## d : name, class, color, hp (0..1), level, down, revive (0..1), portrait (Texture2D)
	func set_data(d: Dictionary) -> void:
		var snapped := d.duplicate()
		snapped.hp = snappedf(d.get("hp", 1.0), 0.01)
		snapped.revive = snappedf(d.get("revive", 0.0), 0.02)
		if snapped != _data:
			_data = snapped
			queue_redraw()

	func _r(r: Rect2) -> Rect2:
		var s := custom_minimum_size
		return Rect2(r.position * s, r.size * s)

	func _draw() -> void:
		if _data.is_empty():
			return
		var s := custom_minimum_size
		var col: Color = _data.get("color", GOLD)
		var down: bool = _data.get("down", false)
		var hp: float = _data.get("hp", 1.0)
		var c := PORTRAIT_C * s
		var r := PORTRAIT_R * s.x
		# Portrait (ou disque teinté en attendant le rendu).
		draw_circle(c, r, col.darkened(0.75))
		var tex: Texture2D = _data.get("portrait", null)
		if tex:
			var pts := PackedVector2Array()
			var uvs := PackedVector2Array()
			for i in 32:
				var a := TAU * i / 32.0
				var v := Vector2(cos(a), sin(a))
				pts.append(c + v * r)
				uvs.append(Vector2(0.5, 0.5) + v * 0.5)
			var tint := Color(0.45, 0.25, 0.22) if down else Color.WHITE
			draw_polygon(pts, PackedColorArray([tint]), uvs, tex)
		# Bas de vie : le médaillon rougit.
		if not down and hp < 0.3:
			draw_circle(c, r, Color(0.9, 0.05, 0.0, 0.25))
		# Barre de vie dans la fente du cadre.
		var bar := _r(BAR_RECT).grow(-1.5)
		draw_rect(bar, Color(0.02, 0.015, 0.01, 0.95))
		if down:
			var rv: float = _data.get("revive", 0.0)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * rv, bar.size.y)), Color(0.45, 0.95, 0.45))
		else:
			var hp_col := Color(0.8, 0.1, 0.07) if hp >= 0.3 else Color(1.0, 0.3, 0.1)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp, bar.size.y)), hp_col)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp, bar.size.y * 0.35)), Color(1, 1, 1, 0.15))
		draw_texture_rect(PARTY_FRAME, Rect2(Vector2.ZERO, s), false)
		# Anneau de relève autour du médaillon.
		if down:
			Draw.arc(self, c, r + 2.0, _data.get("revive", 0.0), Color(0.45, 0.95, 0.45), 3.0)
		# Nom (couleur de classe) et niveau sur la plaque.
		var nr := _r(NAME_RECT)
		var font := ThemeDB.fallback_font
		var name_col := Color(1.0, 0.4, 0.35) if down else col.lerp(Color.WHITE, 0.45)
		var base_y := nr.position.y + nr.size.y * 0.5 + 5
		var lvl := str(_data.get("level", 1))
		var lvl_w := font.get_string_size(lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string_outline(font, Vector2(nr.position.x + 4, base_y), _data.get("name", "?"), HORIZONTAL_ALIGNMENT_LEFT, nr.size.x - lvl_w - 14, 13, 4, Color.BLACK)
		draw_string(font, Vector2(nr.position.x + 4, base_y), _data.get("name", "?"), HORIZONTAL_ALIGNMENT_LEFT, nr.size.x - lvl_w - 14, 13, name_col)
		draw_string_outline(font, Vector2(nr.end.x - lvl_w - 4, base_y), lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK)
		draw_string(font, Vector2(nr.end.x - lvl_w - 4, base_y), lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
		# Sous la fente : état à terre, sinon pourcentage discret.
		var under := Vector2(bar.get_center().x, bar.end.y + 9)
		if down:
			Draw.text(self, "À TERRE · va le relever" if _data.get("revive", 0.0) <= 0.0 else "Relève %d %%" % roundi(_data.revive * 100.0), under, 11, Color(1, 0.5, 0.45), 3)


# ---------------------------------------------------------------- bonus temporaire

class BuffChip extends Control:
	## Pastille ronde : initiale du bonus et anneau du temps restant.
	var color := GOLD
	var label := ""
	var _frac := 1.0
	var _secs := ""

	func _init() -> void:
		custom_minimum_size = Vector2(44, 58)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(text: String, col: Color, left: float, total: float) -> void:
		var frac := snappedf(clampf(left / maxf(total, 0.01), 0.0, 1.0), 1.0 / 64.0)
		var secs := str(ceili(left))
		if text != label or col != color or frac != _frac or secs != _secs:
			label = text
			color = col
			_frac = frac
			_secs = secs
			queue_redraw()

	func _draw() -> void:
		var c := Vector2(22, 22)
		draw_circle(c, 19, Color(0.03, 0.025, 0.02, 0.85))
		draw_arc(c, 19, 0, TAU, 32, Color(0.3, 0.25, 0.18), 3.0, true)
		Draw.arc(self, c, 19, _frac, color, 3.0)
		Draw.text(self, _secs, c, 16, color.lightened(0.3), 4)
		Draw.text(self, label, Vector2(22, 50), 11, color, 3)


# ---------------------------------------------------------------- allié replié

class MiniCard extends Control:
	## Version repliée d'une fiche d'allié : portrait rond entouré de sa vie
	## (anneau rouge), ou de la relève (anneau vert) quand il est à terre.
	const R := 17.0
	var _data := {}

	func _init() -> void:
		custom_minimum_size = Vector2(R * 2 + 8, R * 2 + 8)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_data(d: Dictionary) -> void:
		var snapped := d.duplicate()
		snapped.hp = snappedf(d.get("hp", 1.0), 0.02)
		snapped.revive = snappedf(d.get("revive", 0.0), 0.04)
		if snapped != _data:
			_data = snapped
			queue_redraw()

	func _draw() -> void:
		if _data.is_empty():
			return
		var c := custom_minimum_size * 0.5
		var col: Color = _data.get("color", GOLD)
		var down: bool = _data.get("down", false)
		draw_circle(c, R + 3, Color(0.03, 0.025, 0.02, 0.9))
		draw_circle(c, R, col.darkened(0.75))
		var tex: Texture2D = _data.get("portrait", null)
		if tex:
			var pts := PackedVector2Array()
			var uvs := PackedVector2Array()
			for i in 24:
				var v := Vector2(cos(TAU * i / 24.0), sin(TAU * i / 24.0))
				pts.append(c + v * R)
				uvs.append(Vector2(0.5, 0.5) + v * 0.5)
			draw_polygon(pts, PackedColorArray([Color(0.45, 0.25, 0.22) if down else Color.WHITE]), uvs, tex)
		draw_arc(c, R + 2, 0, TAU, 32, Color(0.25, 0.2, 0.15), 3.0, true)
		if down:
			Draw.arc(self, c, R + 2, _data.get("revive", 0.0), Color(0.45, 0.95, 0.45), 3.0)
		else:
			var hp: float = _data.get("hp", 1.0)
			Draw.arc(self, c, R + 2, hp, Color(0.85, 0.12, 0.08) if hp >= 0.3 else Color(1.0, 0.35, 0.1), 3.0)
