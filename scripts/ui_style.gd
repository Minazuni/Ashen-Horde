extends RefCounted
## Couleurs et éléments d'interface communs (écran titre, menus).

const BONE := Color(0.9, 0.82, 0.68)
const BONE_DIM := Color(0.63, 0.56, 0.47)
const BRONZE := Color(0.55, 0.37, 0.25)
const GOLD := Color(0.95, 0.76, 0.47)
const BLOOD := Color(0.62, 0.10, 0.10)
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


static func panel_style(alpha := 0.92) -> StyleBox:
	var cathedral := _texture_style("res://assets/ui/cathedrale/panel.svg", 22, 24, 24, 20, 20)
	if cathedral != null:
		(cathedral as StyleBoxTexture).modulate_color = Color(1, 1, 1, alpha)
		return cathedral
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.045, 0.045, 0.05, alpha)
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
	b.add_theme_stylebox_override("normal", box_style(Color(0.07, 0.065, 0.065, 0.96), Color(0.32, 0.23, 0.18)))
	b.add_theme_stylebox_override("hover", box_style(Color(0.24, 0.07, 0.08, 0.96), BLOOD))
	b.add_theme_stylebox_override("focus", box_style(Color(0.16, 0.08, 0.07, 0.98), GOLD))
	b.add_theme_stylebox_override("pressed", box_style(Color(0.32, 0.10, 0.08, 0.98), GOLD))
	b.add_theme_stylebox_override("disabled", box_style(Color(0.06, 0.06, 0.06, 0.8), Color(0.18, 0.17, 0.16)))
	style_forged_button(b)
	return b


## Métal sombre au repos, velours bordeaux au survol et liseré doré au focus.
static func style_forged_button(b: Button) -> Button:
	var normal := _texture_style("res://assets/ui/cathedrale/button.svg", 18, 24, 24, 6, 6)
	var active := _texture_style("res://assets/ui/cathedrale/button_active.svg", 18, 24, 24, 6, 6)
	if normal == null or active == null:
		return b
	var focus := active.duplicate() as StyleBoxTexture
	focus.modulate_color = Color(1.15, 1.08, 0.92)
	var pressed := active.duplicate() as StyleBoxTexture
	pressed.modulate_color = Color(0.8, 0.8, 0.8)
	var disabled := normal.duplicate() as StyleBoxTexture
	disabled.modulate_color = Color(0.6, 0.6, 0.6, 0.6)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", active)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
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


# ---------- menu d'accueil et chargement ----------

const EMBER := Color(0.91, 0.51, 0.23)

## Police à empattements pour les titres et le menu d'accueil. Polices du système :
## Cinzel / Trajan si elles sont installées, sinon Palatino ou Georgia (Windows).
static func serif_font(weight := 600, spacing := 0, italic := false) -> FontVariation:
	var sys := SystemFont.new()
	if italic:
		sys.font_names = PackedStringArray(["EB Garamond", "Garamond", "Palatino Linotype", "Georgia", "serif"])
		sys.font_italic = true
	else:
		sys.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Palatino Linotype", "Book Antiqua", "Georgia", "serif"])
	sys.font_weight = weight
	var f := FontVariation.new()
	f.base_font = sys
	f.spacing_glyph = spacing
	return f


static func serif_label(text: String, size: int, color: Color, weight := 600, spacing := 0, italic := false) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", serif_font(weight, spacing, italic))
	return l


static func _texture_style(path: String, margin: int, content_left: int, content_right: int, content_top: int, content_bottom: int) -> StyleBox:
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	var style := StyleBoxTexture.new()
	style.texture = tex
	style.texture_margin_left = margin
	style.texture_margin_right = margin
	style.texture_margin_top = margin
	style.texture_margin_bottom = margin
	style.content_margin_left = content_left
	style.content_margin_right = content_right
	style.content_margin_top = content_top
	style.content_margin_bottom = content_bottom
	return style


## Petit losange blanc aux bords adoucis (repère du menu, roue de chargement).
static func diamond_texture(size := 16) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) / 2.0
	for y in size:
		for x in size:
			var d := absf(x - c) + absf(y - c)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(c - d + 0.5, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Entrée du menu d'accueil : texte seul en capitales, un losange doré
## apparaît devant l'entrée survolée ou choisie au clavier.
static func menu_item(text: String, color := BONE) -> Button:
	var b := Button.new()
	b.pressed.connect(func(): Sound.play("click"))
	b.text = text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(340, 44)
	b.icon = diamond_texture(14)
	b.add_theme_constant_override("h_separation", 16)
	b.add_theme_font_override("font", serif_font(600, 1))
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	b.add_theme_constant_override("outline_size", 5)
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, GOLD)
	b.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0))
	for state in ["icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(state, GOLD)
	var normal := _texture_style("res://assets/ui/cathedrale/button.svg", 18, 24, 24, 8, 8)
	if normal != null:
		var hover := normal.duplicate() as StyleBoxTexture
		hover.modulate_color = Color(1.18, 0.72, 0.66)
		var focus := normal.duplicate() as StyleBoxTexture
		focus.modulate_color = Color(1.2, 0.95, 0.7)
		var pressed := normal.duplicate() as StyleBoxTexture
		pressed.modulate_color = Color(0.8, 0.45, 0.42)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("focus", focus)
		b.add_theme_stylebox_override("pressed", pressed)
		b.add_theme_stylebox_override("hover_pressed", pressed)
		b.add_theme_stylebox_override("disabled", normal.duplicate())
	# Une seule entrée en surbrillance : le survol déplace aussi le focus clavier.
	style_forged_button(b)
	b.mouse_entered.connect(b.grab_focus)
	return b


## Voile sombre en dégradé (lisibilité du texte posé sur la scène 3D).
## `vertical` : du bas (opaque) vers le haut ; sinon de la gauche vers la droite.
static func scrim(stops: PackedFloat32Array, alphas: PackedFloat32Array, vertical := false) -> TextureRect:
	var g := Gradient.new()
	g.offsets = stops
	var colors := PackedColorArray()
	for a in alphas:
		colors.append(Color(0.03, 0.03, 0.045, a))
	g.colors = colors
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 8 if vertical else 256
	t.height = 256 if vertical else 8
	t.fill_from = Vector2(0.5, 1.0) if vertical else Vector2(0.0, 0.5)
	t.fill_to = Vector2(0.5, 0.0) if vertical else Vector2(1.0, 0.5)
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Braises qui montent doucement du sol (écran titre, chargement).
static func embers(amount := 36) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.direction = Vector2(0, -1)
	p.spread = 18.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 60.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(1, 0.6, 0.25, 0), Color(1, 0.62, 0.3, 0.95), Color(0.95, 0.4, 0.15, 0.6), Color(0.6, 0.2, 0.1, 0)])
	p.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	return p


## Place des braises sur toute la largeur de `holder`, au ras de son bas.
static func attach_embers(holder: Control, amount := 36) -> void:
	var p := embers(amount)
	holder.add_child(p)
	var fit := func() -> void:
		p.position = Vector2(holder.size.x / 2.0, holder.size.y)
		p.emission_rect_extents = Vector2(holder.size.x / 2.0, 4.0)
	holder.resized.connect(fit)
	fit.call()
