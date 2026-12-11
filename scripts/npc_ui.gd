extends RefCounted
## Habillage graphique des écrans des PNJ (Forge, Reliquaire, Contrats).
## Textures générées dans assets/textures/ui ; retombe sur le style de base
## si elles sont absentes.

const UI := preload("res://scripts/ui_style.gd")

const PANEL_MARGIN := 48
const CARD_MARGIN := 24
## Le bouton a des coins biseautés : marges plus larges sur les côtés.
const BUTTON_MARGIN := Vector2i(24, 14)

static func _texture_style(path: String, margin: int, content_left: int, content_right: int, content_top: int, content_bottom: int) -> StyleBox:
	if ResourceLoader.exists(path):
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
	return null

static func panel_style() -> StyleBox:
	var tex_style := _texture_style("res://assets/ui/cathedrale/panel.svg", 22, 32, 32, 26, 26)
	if tex_style != null:
		return tex_style
	tex_style = _texture_style("res://assets/textures/ui/npc_panel.png", PANEL_MARGIN, 44, 44, 34, 34)
	if tex_style != null:
		return tex_style
	return UI.panel_style(0.9)

static func card_style(accent := Color(1, 1, 1)) -> StyleBox:
	var tex_style := _texture_style("res://assets/ui/cathedrale/card.svg", 18, 18, 18, 14, 14)
	if tex_style != null:
		(tex_style as StyleBoxTexture).modulate_color = Color(1, 1, 1).lerp(accent, 0.18)
		return tex_style
	tex_style = _texture_style("res://assets/textures/ui/npc_card.png", CARD_MARGIN, 16, 16, 11, 11)
	if tex_style != null:
		var style := tex_style as StyleBoxTexture
		style.modulate_color = Color(1, 1, 1).lerp(accent, 0.35)
		return style
	return UI.box_style(Color(0.07, 0.065, 0.06, 0.95), accent)

static func style_button(b: Button) -> Button:
	var normal_style := _texture_style("res://assets/ui/cathedrale/button.svg", 18, 24, 24, 8, 8)
	if normal_style == null:
		normal_style = _texture_style("res://assets/textures/ui/npc_button.png", BUTTON_MARGIN.y, 24, 24, 5, 5)
	if normal_style != null:
		(normal_style as StyleBoxTexture).texture_margin_left = BUTTON_MARGIN.x
		(normal_style as StyleBoxTexture).texture_margin_right = BUTTON_MARGIN.x
	if normal_style != null:
		var hover_style := normal_style.duplicate() as StyleBoxTexture
		hover_style.modulate_color = Color(1.18, 0.72, 0.66)
		var pressed_style := normal_style.duplicate() as StyleBoxTexture
		pressed_style.modulate_color = Color(0.8, 0.45, 0.42)
		var focus_style := normal_style.duplicate() as StyleBoxTexture
		focus_style.modulate_color = Color(1.2, 0.95, 0.7)
		var disabled_style := normal_style.duplicate() as StyleBoxTexture
		disabled_style.modulate_color = Color(1, 1, 1, 0.45)
		b.add_theme_stylebox_override("normal", normal_style)
		b.add_theme_stylebox_override("hover", hover_style)
		b.add_theme_stylebox_override("pressed", pressed_style)
		b.add_theme_stylebox_override("disabled", disabled_style)
		b.add_theme_stylebox_override("focus", focus_style)
	b.add_theme_font_size_override("font_size", 15)
	UI.style_forged_button(b)
	return b

static func button(text: String, min_size := Vector2(0, 34)) -> Button:
	var b := UI.button(text, min_size)
	b.add_theme_font_size_override("font_size", 15)
	return style_button(b)

static func banner(text: String) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(0, 74)
	var tex_path := "res://assets/ui/cathedrale/banner.svg"
	if not ResourceLoader.exists(tex_path):
		tex_path = "res://assets/textures/ui/npc_banner.png"
	if ResourceLoader.exists(tex_path):
		var tex: Texture2D = load(tex_path)
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(tr)
	var label := UI.serif_label(text, 30, UI.GOLD)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(label)
	return root

static func tile(accent: Color, min_size := Vector2(232, 0)) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel", card_style(accent))
	tile.custom_minimum_size = min_size
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return tile
