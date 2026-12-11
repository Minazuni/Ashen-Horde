extends Control
## Menu de montée de niveau : trois cartes détaillées (rareté, famille, rang, effet
## avant → après, valeurs selon la rareté) qui arrivent une à une, se soulèvent au
## survol, et s'envolent quand on en choisit une. Les cartes Or et Diamant brillent.
##
## Utilisé par hud.gd : open(...) pour afficher, choose(i) / reroll() pour répondre.

signal chosen(option: Dictionary)
signal reroll_pressed
signal banish_pressed(index: int)

const Upgrades := preload("res://scripts/upgrades.gd")
const Icon := preload("res://scripts/upgrade_icon.gd")

const BONE := Color(0.86, 0.8, 0.68)
const BONE_DIM := Color(0.6, 0.56, 0.48)
const BRONZE := Color(0.55, 0.42, 0.24)
const GOLD := Color(0.92, 0.76, 0.45)
const GAIN := Color(0.55, 0.95, 0.55)
const CARD := Vector2(272, 404)

var is_choosing := false
var _options: Array = []
var _faces: Array[Button] = []
var _icons: Array = []
var _loops: Array[Tween] = []
var _dim: ColorRect
var _rays: Control
var _title: Label
var _subtitle: Label
var _row: HBoxContainer
var _reroll_button: Button
var _banish_button: Button
var _intro: Tween
var _banish_mode := false


## Rayons lumineux derrière le titre (tournent lentement).
class Rays extends Control:
	var color := Color(0.92, 0.76, 0.45)

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5
		for k in 16:
			var a := k * TAU / 16.0
			var w := 0.09
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a - w), sin(a - w)) * r,
				c + Vector2(cos(a + w), sin(a + w)) * r]), Color(color, 0.05 if k % 2 == 0 else 0.025))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.015, 0.01, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_rays = Rays.new()
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays.size = Vector2(900, 900)
	_rays.pivot_offset = _rays.size * 0.5
	add_child(_rays)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_bottom = -70

	_title = _label("", 40, GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	column.add_child(_title)
	_subtitle = _label("Choisis une bénédiction", 16, BONE_DIM)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_subtitle)

	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 22)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_row)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 18)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)

	_reroll_button = Button.new()
	_reroll_button.custom_minimum_size = Vector2(360, 40)
	_reroll_button.add_theme_font_size_override("font_size", 15)
	_reroll_button.add_theme_color_override("font_color", BONE)
	_reroll_button.add_theme_color_override("font_hover_color", GOLD)
	_reroll_button.add_theme_color_override("font_focus_color", GOLD)
	_reroll_button.add_theme_color_override("font_disabled_color", Color(BONE_DIM, 0.45))
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		var border := GOLD if state in ["hover", "focus", "pressed"] else Color(0.3, 0.24, 0.16)
		if state == "disabled":
			border = Color(0.16, 0.14, 0.12)
		_reroll_button.add_theme_stylebox_override(state, _box(Color(0.07, 0.06, 0.05, 0.95), border, 1))
	_reroll_button.pressed.connect(reroll)
	bottom.add_child(_reroll_button)

	_banish_button = Button.new()
	_banish_button.custom_minimum_size = Vector2(360, 40)
	_banish_button.add_theme_font_size_override("font_size", 15)
	_banish_button.add_theme_color_override("font_color", BONE)
	_banish_button.add_theme_color_override("font_hover_color", GOLD)
	_banish_button.add_theme_color_override("font_focus_color", GOLD)
	_banish_button.add_theme_color_override("font_disabled_color", Color(BONE_DIM, 0.45))
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		var border := GOLD if state in ["hover", "focus", "pressed"] else Color(0.3, 0.24, 0.16)
		if state == "disabled":
			border = Color(0.16, 0.14, 0.12)
		_banish_button.add_theme_stylebox_override(state, _box(Color(0.07, 0.06, 0.05, 0.95), border, 1))
	_banish_button.pressed.connect(toggle_banish_mode)
	bottom.add_child(_banish_button)

	bottom.add_child(_label("Clique sur une carte pour la prendre", 14, BONE_DIM))


func _process(_delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(_delta)
	Prof.add(&"hud", prof_t)


func _process_step(_delta: float) -> void:
	if visible and _title:
		_rays.position = _title.get_global_rect().get_center() - _rays.size * 0.5 + Vector2(0, 150)


## Affiche le menu. Appelé à nouveau après une relance : les cartes se retournent.
func open(level: int, options: Array, levels: Dictionary, rerolls: int, banishes: int = 0) -> void:
	var refresh := visible and is_choosing
	is_choosing = true
	_banish_mode = false
	_options = options
	visible = true
	_title.text = "NIVEAU %d" % level
	_reroll_button.text = "↻  Relancer les propositions   [T]   ·   %d restante%s" % [rerolls, "s" if rerolls > 1 else ""]
	_reroll_button.disabled = rerolls <= 0
	# Bannir : bouton masqué si aucune charge n'a jamais été achetée.
	_banish_button.visible = banishes > 0
	if banishes > 0:
		_banish_button.text = "⊘  Bannir   [B]   ·   %d restante%s" % [banishes, "s" if banishes > 1 else ""]
		_banish_button.disabled = false
	else:
		_banish_button.visible = false
	for t in _loops:
		if t and t.is_valid():
			t.kill()
	_loops.clear()
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_faces.clear()
	_icons.clear()

	var has_diamond := false
	var best := 0
	for i in options.size():
		var o: Dictionary = options[i]
		has_diamond = has_diamond or o.diamond
		best = maxi(best, {"bronze": 0, "silver": 1, "gold": 2, "diamond": 3}.get(o.rarity, 0))
		_row.add_child(_card(i, o, levels))
	(_rays as Rays).color = Upgrades.DIAMOND.color if has_diamond else GOLD
	_rays.queue_redraw()
	_subtitle.text = "Choisis une bénédiction" + ("  ·  ◆ une bénédiction de diamant est apparue !" if has_diamond else "")
	_subtitle.add_theme_color_override("font_color", Upgrades.DIAMOND.color if has_diamond else BONE_DIM)

	if not refresh:
		_play_intro()
	# Les cartes arrivent une à une (ou se retournent après une relance).
	for i in _faces.size():
		_deal(i, refresh)
	var spin := create_tween().set_loops()
	spin.tween_property(_rays, "rotation", TAU, 40.0).from(0.0)
	_loops.append(spin)
	# Aucun focus clavier : les cartes se prennent à la souris uniquement.
	get_viewport().gui_release_focus()


func _play_intro() -> void:
	if _intro and _intro.is_valid():
		_intro.kill()
	_dim.color.a = 0.0
	_rays.modulate.a = 0.0
	_title.pivot_offset = _title.size * 0.5
	_title.scale = Vector2(0.6, 0.6)
	_title.modulate.a = 0.0
	_reroll_button.modulate.a = 0.0
	_banish_button.modulate.a = 0.0
	_intro = create_tween().set_parallel(true)
	_intro.tween_property(_dim, "color:a", 0.72, 0.25)
	_intro.tween_property(_rays, "modulate:a", 1.0, 0.6)
	_intro.tween_property(_title, "modulate:a", 1.0, 0.2)
	_intro.tween_property(_title, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_intro.tween_property(_reroll_button, "modulate:a", 1.0, 0.3).set_delay(0.45)
	_intro.tween_property(_banish_button, "modulate:a", 1.0, 0.3).set_delay(0.45)


## Arrivée d'une carte : glisse depuis le bas en tournant légèrement, ou se retourne.
func _deal(i: int, flip: bool) -> void:
	var face := _faces[i]
	var o: Dictionary = _options[i]
	face.pivot_offset = CARD * 0.5
	var t := create_tween()
	if flip:
		face.scale = Vector2(0.0, 1.0)
		face.modulate.a = 1.0
		t.tween_interval(0.06 * i)
		t.tween_property(face, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		face.position = Vector2(0, 90)
		face.rotation = deg_to_rad(-6.0 + 6.0 * i)
		face.scale = Vector2(0.85, 0.85)
		face.modulate.a = 0.0
		t.tween_interval(0.15 + 0.11 * i)
		t.set_parallel(true)
		t.tween_property(face, "position", Vector2.ZERO, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(face, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(face, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(face, "modulate:a", 1.0, 0.2)
		t.set_parallel(false)
	# Une fois posée : éclat et brillance pour les raretés hautes.
	t.tween_callback(_flourish.bind(i, o))


func _flourish(i: int, o: Dictionary) -> void:
	if i >= _faces.size():
		return
	var face := _faces[i]
	var icon: Control = _icons[i]
	var rarity: String = o.rarity
	if rarity == "silver" or rarity == "gold" or rarity == "diamond":
		var shine: ColorRect = face.get_node("Shine")
		shine.position = Vector2(-120, -80)
		var sweep := create_tween().set_loops()
		sweep.tween_property(shine, "position:x", CARD.x + 60.0, 0.7).set_trans(Tween.TRANS_SINE)
		sweep.tween_interval(2.6 if rarity == "silver" else 1.4)
		sweep.tween_callback(func() -> void: shine.position.x = -120.0)
		_loops.append(sweep)
	if rarity == "gold" or rarity == "diamond":
		var burst := CPUParticles2D.new()
		burst.one_shot = true
		burst.amount = 26 if rarity == "diamond" else 16
		burst.explosiveness = 0.95
		burst.lifetime = 0.8
		burst.spread = 180.0
		burst.initial_velocity_min = 90.0
		burst.initial_velocity_max = 210.0
		burst.gravity = Vector2(0, 160)
		burst.scale_amount_min = 2.0
		burst.scale_amount_max = 4.0
		burst.color = o.color
		burst.position = icon.position + icon.size * 0.5 + Vector2(0, 52)
		face.add_child(burst)
		burst.emitting = true
		get_tree().create_timer(1.2).timeout.connect(burst.queue_free)
		var pulse := create_tween().set_loops()
		pulse.tween_property(icon, "glow", 1.0, 0.7).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(icon, "glow", 0.2, 0.7).set_trans(Tween.TRANS_SINE)
		_loops.append(pulse)
	var turn := create_tween().set_loops()
	turn.tween_property(icon, "spin", TAU, 6.0 if rarity != "diamond" else 2.5).from(0.0)
	_loops.append(turn)


## Choisit la carte `index` : elle s'élève et s'illumine, les autres tombent.
## Si le mode Bannir est actif, émet banish_pressed au lieu de chosen.
func choose(index: int) -> void:
	if not is_choosing or index >= _options.size():
		return
	if _banish_mode:
		_banish_mode = false
		is_choosing = false
		Sound.play("click")
		_subtitle.text = "Choisis une bénédiction"
		_subtitle.add_theme_color_override("font_color", BONE_DIM)
		banish_pressed.emit(index)
		return
	is_choosing = false
	var option: Dictionary = _options[index]
	Sound.play("pickup" if option.get("diamond", false) else "click")
	var t := create_tween().set_parallel(true)
	for i in _faces.size():
		var face := _faces[i]
		face.disabled = true
		if i == index:
			t.tween_property(face, "scale", Vector2(1.12, 1.12), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_property(face, "modulate", Color(1.6, 1.5, 1.3, 1.0), 0.12)
			t.tween_property(face, "position:y", -40.0, 0.35).set_delay(0.12)
			t.tween_property(face, "modulate:a", 0.0, 0.2).set_delay(0.22)
		else:
			t.tween_property(face, "position:y", 120.0, 0.3).set_ease(Tween.EASE_IN)
			t.tween_property(face, "modulate:a", 0.0, 0.25)
	t.tween_property(_dim, "color:a", 0.0, 0.3).set_delay(0.15)
	t.tween_property(_title, "modulate:a", 0.0, 0.2).set_delay(0.1)
	t.tween_property(_rays, "modulate:a", 0.0, 0.25)
	t.tween_property(_reroll_button, "modulate:a", 0.0, 0.15)
	t.tween_property(_banish_button, "modulate:a", 0.0, 0.15)
	t.chain().tween_callback(func() -> void:
		if not is_choosing:
			visible = false
		chosen.emit(option))


func reroll() -> void:
	if is_choosing and not _reroll_button.disabled:
		Sound.play("reroll")
		reroll_pressed.emit()


## Active/désactive le mode Bannir (choix d'une carte à retirer).
func toggle_banish_mode() -> void:
	if not is_choosing or _banish_button.visible == false:
		return
	_banish_mode = not _banish_mode
	if _banish_mode:
		_subtitle.text = "Choisis la bénédiction à bannir pour cette partie"
		_subtitle.add_theme_color_override("font_color", Upgrades.DIAMOND.color)
	else:
		_subtitle.text = "Choisis une bénédiction"
		_subtitle.add_theme_color_override("font_color", BONE_DIM)


## Ferme sans animation (fin de partie).
func close() -> void:
	is_choosing = false
	_banish_mode = false
	visible = false


# ---------- construction d'une carte ----------

func _card(i: int, o: Dictionary, levels: Dictionary) -> Control:
	var rarity: String = o.rarity
	var color: Color = o.color
	var cat_id := Upgrades.category(o.id)
	var cat: Dictionary = Upgrades.CATEGORIES[cat_id]
	var diamond: bool = o.diamond

	# Emplacement géré par la rangée ; la carte elle-même est libre de bouger.
	var card_size := CARD if _options.size() <= 3 else Vector2(248, CARD.y)
	var slot := Control.new()
	slot.custom_minimum_size = card_size
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := Button.new()
	face.size = card_size
	face.clip_contents = true
	# Pas de focus clavier : Espace ou Entrée ne doivent pas prendre une carte par erreur.
	face.focus_mode = Control.FOCUS_NONE
	slot.add_child(face)
	var width := {"bronze": 1, "silver": 2, "gold": 2, "diamond": 3}.get(rarity, 1) as int
	var bg := Color(0.075, 0.065, 0.055).lerp(color, 0.05 if rarity == "bronze" else 0.1)
	if diamond:
		bg = Color(0.04, 0.09, 0.12)
	var normal := _box(bg, color.darkened(0.3), width)
	var hot := _box(bg.lightened(0.07), color.lightened(0.15), width + 1)
	if rarity == "gold" or diamond:
		for s in [normal, hot]:
			s.shadow_color = Color(color, 0.35 if diamond else 0.22)
			s.shadow_size = 14 if diamond else 8
	face.add_theme_stylebox_override("normal", normal)
	for state in ["hover", "focus", "pressed"]:
		face.add_theme_stylebox_override(state, hot)
	face.add_theme_stylebox_override("disabled", normal)
	face.pressed.connect(choose.bind(i))
	face.mouse_entered.connect(_lift.bind(face, true))
	face.mouse_exited.connect(_lift.bind(face, false))
	face.focus_entered.connect(_lift.bind(face, true))
	face.focus_exited.connect(_lift.bind(face, false))

	# Reflet qui balaie les cartes Argent, Or et Diamant.
	var shine := ColorRect.new()
	shine.name = "Shine"
	shine.color = Color(1, 1, 1, 0.07 if rarity == "silver" else 0.11)
	shine.size = Vector2(46, CARD.y + 200)
	shine.rotation = deg_to_rad(20)
	shine.position = Vector2(-120, -80)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(shine)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_bottom", 14)
	face.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	# Bandeau de rareté et touche.
	var ribbon := PanelContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(color, 0.22 if not diamond else 0.3)
	rs.set_corner_radius_all(0)
	rs.corner_radius_bottom_left = 6
	rs.corner_radius_bottom_right = 6
	rs.set_content_margin_all(5)
	ribbon.add_theme_stylebox_override("panel", rs)
	box.add_child(ribbon)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.add_child(head)
	var rname := _label(("◆ " if diamond else "") + ("FUSION" if o.get("fusion", false) else str(o.rarity_name).to_upper()), 14, color.lightened(0.2))
	rname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(rname)
	head.add_child(_label("[%d]" % (i + 1), 14, BONE_DIM))

	var icon := Icon.new()
	icon.kind = cat_id
	icon.color = cat.color if not diamond else color
	icon.ring_color = color
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)
	_icons.append(icon)

	var name_label := _label(o.name, 22, color.lerp(BONE, 0.2) if rarity != "bronze" else GOLD)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(name_label)

	if o.get("fusion", false):
		var source_a: String = Upgrades.base_def(o.get("source_a", "")).get("name", "???")
		var source_b: String = Upgrades.base_def(o.get("source_b", "")).get("name", "???")
		var source_label := _label("%s + %s" % [source_a, source_b], 13, BONE_DIM)
		source_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		source_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(source_label)

	var current: int = levels.get(o.id, 0)
	var u := Upgrades.base_def(o.id)
	var status := "Unique" if diamond else (
		"Nouvelle" if current == 0 else "Rang %d → %d" % [current, current + 1])
	var cat_label := _label("%s  ·  %s" % [cat.name.to_upper(), status], 12, cat.color.lerp(BONE, 0.35))
	cat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(cat_label)

	# Rang : cases pleines (déjà obtenus), case de la rareté (celui-ci), vides (restants).
	if not u.is_empty():
		var pips := HBoxContainer.new()
		pips.alignment = BoxContainer.ALIGNMENT_CENTER
		pips.add_theme_constant_override("separation", 4)
		pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var max_r: int = Upgrades.max_rank(u.id)
		for k in max_r:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(14, 6)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if k < current:
				pip.color = GOLD.darkened(0.15)
			elif k == current:
				pip.color = color.lightened(0.2)
				var blink := create_tween().set_loops()
				blink.tween_property(pip, "modulate:a", 0.35, 0.5)
				blink.tween_property(pip, "modulate:a", 1.0, 0.5)
				_loops.append(blink)
			else:
				pip.color = Color(0.22, 0.2, 0.17)
			pips.add_child(pip)
		box.add_child(pips)

	box.add_child(_rule(color))

	var desc := _label(o.desc, 15, BONE)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(desc)

	# Effet concret : avant → après.
	var pv: Dictionary = o.get("preview", {})
	if not pv.is_empty():
		var pbox := PanelContainer.new()
		pbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pbox.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.35), Color(color, 0.35), 1))
		var pcol := VBoxContainer.new()
		pcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pcol.add_theme_constant_override("separation", 0)
		pbox.add_child(pcol)
		var plabel := _label(pv.label, 12, BONE_DIM)
		plabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pcol.add_child(plabel)
		var change := _rich("[center][color=#%s]%s[/color]   [color=#%s]→[/color]   [color=#%s][b]%s[/b][/color][/center]" % [
			BONE.to_html(false), pv.before, BONE_DIM.to_html(false), GAIN.to_html(false), pv.after], 18)
		pcol.add_child(change)
		box.add_child(pbox)
	elif diamond:
		var unique := _label("Une seule fois par partie", 13, color)
		unique.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(unique)

	# Valeur selon la rareté (celle tirée en évidence).
	var values := Upgrades.rarity_values(o.id)
	if not values.is_empty():
		var parts := []
		for v in values:
			if v.id == rarity:
				parts.append("[color=#%s][b]%s %s[/b][/color]" % [v.color.to_html(false), v.name, v.text])
			else:
				parts.append("[color=#%s]%s %s[/color]" % [Color(v.color, 0.45).to_html(true), v.name, v.text])
		box.add_child(_rich("[center]" + "  ·  ".join(parts) + "[/center]", 12))

	_faces.append(face)
	return slot


## Survol : la carte se soulève et grossit un peu.
func _lift(face: Button, up: bool) -> void:
	if not is_choosing or face.disabled:
		return
	var t: Tween = face.get_meta("lift") if face.has_meta("lift") else null
	if t and t.is_valid():
		t.kill()
	t = create_tween().set_parallel(true)
	t.tween_property(face, "position:y", -14.0 if up else 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(face, "scale", Vector2(1.04, 1.04) if up else Vector2.ONE, 0.16)
	face.set_meta("lift", t)
	if up:
		Sound.play("click", -8.0, 1.5)


# ---------- outils ----------

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func _rich(bbcode: String, size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.text = bbcode
	return r


func _rule(color: Color) -> Control:
	var line := ColorRect.new()
	line.color = Color(color, 0.4)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _box(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(6)
	return s
