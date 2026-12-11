extends CanvasLayer
## Affichage au style sombre. En bas : orbe de vie (gauche), cases de compétences
## et de dash avec recharge en balayage, orbe d'âmes (droite, niveau). En haut :
## temps, zone, gardien et événement au centre ; alliés à gauche ; abattus, série,
## Cendres et Braises à droite. Menus de montée de niveau, pause et fin.
## Reste actif pendant la pause.

const BONE := Color(0.86, 0.8, 0.68)
const BONE_DIM := Color(0.6, 0.56, 0.48)
const BRONZE := Color(0.55, 0.42, 0.24)
const GOLD := Color(0.92, 0.76, 0.45)
const BLOOD := Color(0.62, 0.08, 0.06)
const SOUL := Color(0.62, 0.8, 1.0)

signal menu_requested
signal restart_requested
signal reroll_requested
signal banish_requested(index: int)

var is_over := false
## Vrai tant que le menu de montée de niveau est ouvert (animation de sortie comprise).
var is_choosing: bool:
	get:
		return _levelup != null and (_levelup.is_choosing or _levelup.visible)
var is_paused := false
## Le menu pause demande le grimoire : main.gd y répond avec show_codex().
signal codex_requested
## Bouton « Relancer » du menu de montée de niveau.
var _codex: Control
const SettingsMenu := preload("res://scripts/settings_menu.gd")
var _settings: Control
## Vrai tant que le menu Paramètres est ouvert.
var in_settings: bool:
	get:
		return _settings != null and _settings.visible

const W := preload("res://scripts/hud_widgets.gd")
const Braises := preload("res://scripts/braises.gd")
const ICONS := "res://assets/textures/ui/icon_%s.png"
const SKILL_ICONS := "res://assets/textures/ui/skills/%s.png"
const ACTION_BAR := preload("res://assets/textures/ui/action_bar.png")
const SLOT_SIDE := 70.0
const ORB_SIZE := 168.0

var _health_orb: W.Orb
var _soul_orb: W.Orb
var _last_health := Vector2(-1, -1)
var _time_label: Label
var _kills_label: Label
var _stats_box: VBoxContainer
var _bottom: Control
var _slot_row: HBoxContainer
var _dash_slot: W.Slot
var _levelup: Control
var _levelup_bonus := false
var _on_choose: Callable
var _pause_root: Control
var _toast: Label
var _class_label: Label
var _zone_label: Label
var _zone_hint: Label
var _boss_root: Control
var _boss_name: Label
var _boss_bar: ProgressBar
var _buffs_box: HBoxContainer
var _buff_chips := {}
var _buff_max := {}
var _party_box: VBoxContainer
var _party_cards: Array = []
var _party_minis: Array = []
var _party_header: Label
var _party_mini_box: HBoxContainer
var _last_allies: Array = []
## Fiches des alliés repliées (Tab) : gardé pour toute la session.
static var party_collapsed := false
var _portraits: Node
var _event_root: Control
var _event_title: Label
var _event_bar: ProgressBar
var _event_desc: Label
var _ash_label: Label
var _braise_box: HBoxContainer
var _braise_label: Label
var _last_ashes := -1
var _pickup_label: Label
var _pickup_tween: Tween
var _fade: ColorRect
var is_fading := false
var _hurt_flash: ColorRect
var _combo_label: Label
var _combo_tween: Tween

@onready var _game_over: Label = $GameOver


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_game_over.visible = false
	_build_top_bar()
	_build_bottom()
	_build_levelup_menu()
	_build_pause_menu()
	_build_toast()
	# Touches changées dans les Paramètres : les touches des cases suivent.
	InputSetup.bindings_changed.connect(func() -> void:
		_dash_slot.setup("Dash", InputSetup.action_labels("dash"), GOLD, _skill_icon("dash"))
		if not _skills_shown.is_empty():
			setup_skills(_skills_shown))
	_build_feel_ui()
	_build_zone_ui()
	_build_party_ui()
	_build_run_panel()
	_build_event_ui()
	move_child(_fade, -1)


func update_stats(health: float, max_health: float, elapsed: float, kills: int) -> void:
	var hp := Vector2(ceilf(health), max_health)
	if hp != _last_health:
		_last_health = hp
		_health_orb.set_value(health / maxf(max_health, 1.0), "%d / %d" % [int(hp.x), int(max_health)])
	var t := _format_time(elapsed)
	if _time_label.text != t:
		_time_label.text = t
	var k := str(kills)
	if _kills_label.text != k:
		_kills_label.text = k


func update_xp(xp: int, needed: int, level: int) -> void:
	_soul_orb.set_value(float(xp) / maxf(needed, 1), "Niveau %d" % level)


func show_game_over(elapsed: float, kills: int, level: int, unlocked: Array = [], zone := 1, ashes: Dictionary = {}) -> void:
	is_over = true
	_hide_levelup()
	if is_paused:
		toggle_pause()
	_game_over.visible = false
	# Le menu de mort occupe le bas de l'écran : orbes et cases s'effacent.
	var tw := create_tween()
	tw.tween_property(_bottom, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void: _bottom.visible = false)
	_event_root.visible = false
	_build_death_menu(elapsed, kills, level, unlocked, zone, ashes)


## Menu de mort : le haut de l'écran reste dégagé pour voir les morts-vivants
## s'acharner sur le corps (death_feast.gd) ; titre, bilan et boutons en bas.
func _build_death_menu(elapsed: float, kills: int, level: int, unlocked: Array, zone: int, ashes: Dictionary = {}) -> void:
	var root := Control.new()
	root.name = "DeathMenu"
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Voile rouge sombre sur les bords, noir vers le bas pour lire le texte.
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.15, 0.0, 0.0, 0.35))
	grad.set_color(1, Color(0.0, 0.0, 0.0, 0.92))
	grad.add_point(0.45, Color(0.08, 0.0, 0.0, 0.1))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	shade.texture = tex
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 10)
	root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_bottom = -48

	var title := _label("TU AS SUCCOMBÉ", 54, BLOOD.lightened(0.15))
	title.add_theme_constant_override("outline_size", 12)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("La horde se repaît de ta dépouille…", 18, BONE_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var stats := _label("%s  ·  zone %d  ·  niveau %d  ·  %d abattus" % [_format_time(elapsed), zone, level, kills], 22, BONE)
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(stats)

	# Gain de Cendres de la partie.
	if ashes.get("total", 0) > 0:
		var gain_line := _label("+%d Cendres" % ashes.total, 22, GOLD)
		gain_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(gain_line)
		var detail_parts := []
		for line in ashes.get("lines", []):
			var value: int = line[1]
			var label: String = line[0]
			detail_parts.append("%s +%d" % [label, value])
		if not detail_parts.is_empty():
			var detail_line := _label("  ·  ".join(detail_parts), 16, BONE_DIM)
			detail_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(detail_line)
		var balance_line := _label("Solde : %d Cendres" % GameData.data.ashes, 16, BONE_DIM)
		balance_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(balance_line)
	# Diamants débloqués.
	if ashes.has("diamonds"):
		for diamond_name in ashes["diamonds"]:
			var d_line := _label("Diamant débloqué : %s" % diamond_name, 18, Color(0.6, 0.9, 1.0))
			d_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(d_line)
	# Ressources rares gagnées.
	if ashes.has("resources"):
		for res_info in ashes["resources"]:
			var r_line := _label("Ressource : %s" % res_info.name, 16, Color(0.8, 0.7, 1.0))
			r_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(r_line)

	for class_name_text in unlocked:
		var l := _label("Débloqué — %s" % class_name_text, 20, GOLD)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	box.add_child(buttons)
	var again := _menu_button("Se relever  (R)")
	again.pressed.connect(func(): restart_requested.emit())
	buttons.add_child(again)
	var menu := _menu_button("Retour au menu  (Échap)")
	menu.pressed.connect(func(): menu_requested.emit())
	buttons.add_child(menu)

	# Apparition lente : on voit d'abord le corps tomber et la horde approcher.
	root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property(root, "modulate:a", 1.0, 1.4)
	tw.tween_callback(again.grab_focus)


## Affiche le choix d'améliorations (cartes animées, voir levelup_menu.gd).
## `options` : propositions de Upgrades.pick, `levels` : rang actuel de chacune,
## `on_choose(option)` appelé une fois la carte choisie partie.
func show_level_up(level: int, options: Array, levels: Dictionary, on_choose: Callable, rerolls := 0, banishes := 0, bonus := false) -> void:
	_on_choose = on_choose
	_levelup_bonus = bonus
	move_child(_levelup, get_child_count() - 1)
	_levelup.open(level, options, levels, rerolls, banishes)


func _choose(index: int) -> void:
	_levelup.choose(index)


func _reroll() -> void:
	_levelup.reroll()


func _hide_levelup() -> void:
	_levelup.close()


func _unhandled_input(event: InputEvent) -> void:
	if is_over:
		if event.is_action_pressed("restart"):
			restart_requested.emit()
		elif event.is_action_pressed("ui_cancel"):
			menu_requested.emit()
		return
	if is_fading:
		return
	if event.is_action_pressed("ui_cancel") and not is_choosing:
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("party_toggle") and not is_paused and not is_choosing:
		toggle_party()
		get_viewport().set_input_as_handled()
	elif is_choosing and event is InputEventKey and event.pressed and not event.echo:
		# Une bénédiction se prend uniquement au clic (pas de touche : on ne la prend
		# pas par erreur en jouant). T relance les propositions, B active Bannir.
		match event.physical_keycode:
			KEY_T:
				_reroll()
				get_viewport().set_input_as_handled()
			KEY_B:
				_levelup.toggle_banish_mode()
				get_viewport().set_input_as_handled()


# ---------- construction de l'interface ----------

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _bar_style(color: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	return s


func _frame_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.03, 0.03, 0.03, 0.75)
	s.border_color = BRONZE
	s.set_border_width_all(2)
	s.set_corner_radius_all(2)
	s.set_expand_margin_all(2)
	return s


func _icon(id: String, side: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(ICONS % id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(side, side)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _build_top_bar() -> void:
	# Temps au centre, sablier à gauche.
	var time_row := HBoxContainer.new()
	time_row.alignment = BoxContainer.ALIGNMENT_CENTER
	time_row.add_theme_constant_override("separation", 6)
	time_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(time_row)
	time_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	time_row.offset_left = -120
	time_row.offset_right = 120
	time_row.offset_top = 10
	time_row.offset_bottom = 46
	time_row.add_child(_icon("hourglass", 30))
	_time_label = _label("00:00", 28, BONE)
	time_row.add_child(_time_label)

	# Colonne de droite : chaque ligne est « valeur + icône », icônes alignées
	# sur la même verticale et valeurs calées à droite contre elles.
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 4)
	_stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stats_box)
	_stats_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_stats_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stats_box.offset_left = -300
	_stats_box.offset_right = -18
	_stats_box.offset_top = 10
	_kills_label = _stat_row("skull", BONE)


## Ligne de la colonne de droite : valeur calée à droite, puis l'icône.
func _stat_row(icon_id: String, color: Color) -> Label:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_box.add_child(row)
	var l := _label("0", 22, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(0, 30)
	row.add_child(l)
	row.add_child(_icon(icon_id, 30))
	return l


## Bas de l'écran : socle, orbe de vie, cases (compétences, objet, dash), orbe d'âmes.
func _build_bottom() -> void:
	var width := 820.0
	var height := 190.0
	_bottom = Control.new()
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom)
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bottom.offset_left = -width * 0.5
	_bottom.offset_right = width * 0.5
	_bottom.offset_top = -height
	_bottom.offset_bottom = 0

	var bar := TextureRect.new()
	bar.texture = ACTION_BAR
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.stretch_mode = TextureRect.STRETCH_SCALE
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(bar)
	var bar_h := width * float(ACTION_BAR.get_height()) / ACTION_BAR.get_width()
	bar.position = Vector2(0, height - bar_h + 6)
	bar.size = Vector2(width, bar_h)

	_health_orb = W.Orb.new(ORB_SIZE, Color(0.9, 0.12, 0.08), Color(0.3, 0.0, 0.02), Color(1.0, 0.55, 0.35, 0.7))
	_health_orb.low_warning = true
	_health_orb.text_color = Color(1.0, 0.72, 0.65)
	_bottom.add_child(_health_orb)
	_health_orb.position = Vector2(-ORB_SIZE * 0.32, height - ORB_SIZE - 2)

	_soul_orb = W.Orb.new(ORB_SIZE, Color(0.55, 0.8, 1.0), Color(0.06, 0.16, 0.4), Color(0.8, 0.95, 1.0, 0.4))
	_soul_orb.trail_speed = 3.0
	_soul_orb.text_color = Color(0.72, 0.88, 1.0)
	_bottom.add_child(_soul_orb)
	_soul_orb.position = Vector2(width - ORB_SIZE * 0.68, height - ORB_SIZE - 2)
	_soul_orb.set_value(0.0, "Niveau 1")

	_slot_row = HBoxContainer.new()
	_slot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_slot_row.add_theme_constant_override("separation", 16)
	_slot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(_slot_row)
	_slot_row.position = Vector2(ORB_SIZE * 0.6, height - bar_h * 0.5 - SLOT_SIDE * 0.5 - 4)
	_slot_row.size = Vector2(width - ORB_SIZE * 1.2, SLOT_SIDE + 18)

	_dash_slot = W.Slot.new(SLOT_SIDE)
	_dash_slot.setup("Dash", InputSetup.action_labels("dash"), GOLD, _skill_icon("dash"))
	_slot_row.add_child(_dash_slot)


func _build_levelup_menu() -> void:
	_levelup = preload("res://scripts/levelup_menu.gd").new()
	add_child(_levelup)
	_levelup.chosen.connect(func(option: Dictionary) -> void: _on_choose.call(option))
	_levelup.reroll_pressed.connect(func() -> void: reroll_requested.emit())
	_levelup.banish_pressed.connect(func(index: int) -> void: banish_requested.emit(index))


func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	s.content_margin_left = 16
	s.content_margin_right = 16
	return s


func _format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%02d:%02d" % [s / 60, s % 60]


# ---------- pause, notifications ----------

func set_class_name(text: String) -> void:
	_class_label.text = text


func toggle_pause() -> void:
	is_paused = not is_paused
	_pause_root.visible = is_paused
	get_tree().paused = is_paused and not Net.active
	if is_paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		(_pause_root.find_child("Resume", true, false) as Button).grab_focus()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Message temporaire en haut de l'écran (défi accompli, etc.).
func show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 0.0
	_toast.visible = true
	var tween := create_tween()
	tween.tween_property(_toast, "modulate:a", 1.0, 0.4)
	tween.tween_interval(4.0)
	tween.tween_property(_toast, "modulate:a", 0.0, 0.8)


func _build_toast() -> void:
	_toast = _label("", 22, GOLD)
	add_child(_toast)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.offset_top = 150
	_toast.offset_bottom = 220
	_toast.visible = false

	_class_label = _label("", 16, GOLD)
	add_child(_class_label)
	_class_label.position = Vector2(20, 12)


func _build_pause_menu() -> void:
	_pause_root = Control.new()
	add_child(_pause_root)
	_pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_root.visible = false

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	_pause_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_pause_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.04, 0.96)
	style.border_color = BRONZE
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := _label("PAUSE", 34, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var resume := _menu_button("Reprendre")
	resume.name = "Resume"
	resume.pressed.connect(toggle_pause)
	box.add_child(resume)
	var codex := _menu_button("Bénédictions")
	codex.pressed.connect(func(): codex_requested.emit())
	box.add_child(codex)
	# Paramètres en pleine partie (en multijoueur, le héros reste intouchable tant
	# que le menu pause est ouvert, voir main.gd).
	var settings := _menu_button("Paramètres")
	settings.pressed.connect(func() -> void:
		_pause_root.visible = false
		_settings.open())
	box.add_child(settings)
	_settings = SettingsMenu.new()
	add_child(_settings)
	_settings.closed.connect(func() -> void:
		_pause_root.visible = is_paused
		if is_paused:
			settings.grab_focus())
	var menu := _menu_button("Retour au menu")
	menu.pressed.connect(func(): menu_requested.emit())
	box.add_child(menu)


func _menu_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 52)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", BONE)
	button.add_theme_color_override("font_hover_color", GOLD)
	button.add_theme_color_override("font_focus_color", GOLD)
	button.add_theme_stylebox_override("normal", _button_style(Color(0.09, 0.08, 0.07), Color(0.25, 0.2, 0.14)))
	button.add_theme_stylebox_override("hover", _button_style(Color(0.14, 0.11, 0.08), GOLD))
	button.add_theme_stylebox_override("focus", _button_style(Color(0.12, 0.1, 0.08), GOLD))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.18, 0.13, 0.08), GOLD))
	return button


# ---------- événements ----------

## Suivi de l'événement en cours sous la ligne de zone : nom, consigne et jauge.
## `progress` : part restante (temps) ou acquise (sanctuaire), `right` : texte à droite.
func update_event(title: String, desc: String, progress: float, right: String, color := GOLD) -> void:
	if not _event_root.visible:
		_event_root.visible = true
		_event_root.modulate = Color.WHITE
		_zone_hint.visible = false
	var t := "%s   %s" % [title, right]
	if _event_title.text != t:
		_event_title.text = t
	if _event_desc.text != desc:
		_event_desc.text = desc
	var v := snappedf(progress, 0.005)
	if not is_equal_approx(_event_bar.value, v):
		_event_bar.value = v
	if _event_bar.get_meta("color", Color.BLACK) != color:
		_event_bar.set_meta("color", color)
		_event_bar.add_theme_stylebox_override("fill", _bar_style(color, 1))
		_event_title.add_theme_color_override("font_color", color.lightened(0.2))


## Fin de l'événement : la ligne affiche l'issue puis s'efface.
func end_event(success: bool) -> void:
	if not _event_root.visible:
		return
	_event_title.text = "Réussi !" if success else "Échoué"
	_event_title.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55) if success else Color(1.0, 0.45, 0.4))
	_event_desc.text = ""
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_event_root, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void:
		_event_root.visible = false
		_zone_hint.visible = not _boss_root.visible)


func _build_event_ui() -> void:
	_event_root = VBoxContainer.new()
	_event_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_root.add_theme_constant_override("separation", 2)
	add_child(_event_root)
	_event_root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_event_root.offset_left = -220
	_event_root.offset_right = 220
	_event_root.offset_top = 70
	_event_root.offset_bottom = 130
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_root.add_child(row)
	row.add_child(_icon("horn", 24))
	_event_title = _label("", 17, GOLD)
	row.add_child(_event_title)
	_event_bar = ProgressBar.new()
	_event_bar.show_percentage = false
	_event_bar.max_value = 1.0
	_event_bar.custom_minimum_size = Vector2(0, 8)
	_event_bar.add_theme_stylebox_override("background", _frame_style())
	_event_bar.add_theme_stylebox_override("fill", _bar_style(GOLD, 1))
	_event_root.add_child(_event_bar)
	_event_desc = _label("", 13, BONE_DIM)
	_event_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_root.add_child(_event_desc)
	_event_root.visible = false


# ---------- alliés (multijoueur) ----------

## `allies` : liste de fiches (voir hud_widgets.gd, PartyCard.set_data).
func update_party(allies: Array) -> void:
	for a in allies:
		if a.has("class_id"):
			a["portrait"] = _portraits.get_portrait(a.class_id)
	_party_header.visible = not allies.is_empty()
	var cards: Array = _party_minis if party_collapsed else _party_cards
	var box: Container = _party_mini_box if party_collapsed else _party_box
	while cards.size() < allies.size():
		var card: Control = W.MiniCard.new() if party_collapsed else W.PartyCard.new()
		box.add_child(card)
		cards.append(card)
	for i in cards.size():
		var card: Control = cards[i]
		card.visible = i < allies.size()
		if card.visible:
			card.set_data(allies[i])
	_last_allies = allies


## Replie (portraits seuls, entourés de leur vie) ou déplie les fiches des alliés.
func toggle_party() -> void:
	party_collapsed = not party_collapsed
	_party_box.visible = not party_collapsed
	_party_mini_box.visible = party_collapsed
	_refresh_party_header()
	update_party(_last_allies)


func _refresh_party_header() -> void:
	_party_header.text = "%s Groupe  [%s]" % ["▸" if party_collapsed else "▾", InputSetup.action_label("party_toggle")]


func _build_party_ui() -> void:
	_party_header = _label("", 13, BONE_DIM)
	add_child(_party_header)
	_party_header.position = Vector2(20, 36)
	_party_header.visible = false
	_party_box = VBoxContainer.new()
	_party_box.add_theme_constant_override("separation", -18)
	_party_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_party_box)
	_party_box.position = Vector2(8, 52)
	_party_mini_box = HBoxContainer.new()
	_party_mini_box.add_theme_constant_override("separation", 2)
	_party_mini_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_party_mini_box)
	_party_mini_box.position = Vector2(14, 56)
	_party_mini_box.visible = party_collapsed
	_party_box.visible = not party_collapsed
	_refresh_party_header()
	InputSetup.bindings_changed.connect(_refresh_party_header)
	_portraits = preload("res://scripts/hud_portraits.gd").new()
	add_child(_portraits)


# ---------- Cendres et Braises ----------

## Cendres que rapporterait la partie si elle s'arrêtait maintenant (Braises comprises).
func update_ashes(total: int) -> void:
	if total == _last_ashes:
		return
	_last_ashes = total
	_ash_label.text = str(total)
	_ash_label.pivot_offset = _ash_label.size * Vector2(1.0, 0.5)
	var tw := create_tween()
	tw.tween_property(_ash_label, "scale", Vector2.ONE * 1.15, 0.08)
	tw.tween_property(_ash_label, "scale", Vector2.ONE, 0.2)


## Braises actives et corruption : une braise par Braise, l'œil pour la corruption.
func set_braises(active: Array, corruption: int) -> void:
	for c in _braise_box.get_children():
		c.queue_free()
	if active.is_empty() and corruption <= 0:
		_braise_label.visible = false
		return
	for id in active:
		var b := Braises.get_braise(id)
		if b.is_empty():
			continue
		var ic := _icon("braise", 24)
		_braise_box.add_child(ic)
	if corruption > 0:
		var eye := _icon("corruption", 24)
		_braise_box.add_child(eye)
		var lvl := _label(str(corruption), 15, Color(0.8, 0.5, 1.0))
		_braise_box.add_child(lvl)
	var names := []
	for id in active:
		var b := Braises.get_braise(id)
		if not b.is_empty():
			names.append(b.name)
	if corruption > 0:
		names.append("Corruption %d" % corruption)
	_braise_label.text = "%s\nCendres x%.2f" % [", ".join(names), Braises.ash_mult(active, corruption)]
	_braise_label.visible = true


func _build_run_panel() -> void:
	var box := _stats_box
	_ash_label = _stat_row("ashes", GOLD)
	_braise_box = HBoxContainer.new()
	_braise_box.alignment = BoxContainer.ALIGNMENT_END
	_braise_box.add_theme_constant_override("separation", 2)
	_braise_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_braise_box)
	_braise_label = _label("", 12, Color(1.0, 0.62, 0.35))
	_braise_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_braise_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_braise_label.custom_minimum_size = Vector2(280, 0)
	_braise_label.visible = false
	box.add_child(_braise_label)
	box.move_child(_combo_label, -1)


# ---------- zones, gardiens, objets ----------

const BUFF_NAMES := {"boots": "Bottes", "bow": "Arc"}
const BUFF_COLORS := {"boots": Color(0.45, 1.0, 0.5), "bow": Color(1.0, 0.8, 0.35)}


func set_zone(zone: int, zone_name: String) -> void:
	_zone_label.text = "Zone %d  ·  %s" % [zone, zone_name]


func update_zone_timer(seconds: float) -> void:
	_zone_hint.add_theme_color_override("font_color", BONE_DIM)
	_zone_hint.text = "Le gardien s'éveille dans %s" % _format_time(maxf(seconds, 0.0))


func set_zone_hint(text: String) -> void:
	_zone_hint.add_theme_color_override("font_color", SOUL)
	_zone_hint.text = text


func show_boss(boss_name: String) -> void:
	_boss_name.text = boss_name
	_boss_root.visible = true
	_zone_label.visible = false
	_zone_hint.visible = false
	_event_root.visible = false


func update_boss(health: float, max_health: float) -> void:
	_boss_bar.max_value = max_health
	_boss_bar.value = health


func hide_boss() -> void:
	_boss_root.visible = false
	_zone_label.visible = true
	_zone_hint.visible = true


## Bonus temporaires actifs (id -> secondes restantes) : pastilles au-dessus de
## l'orbe de vie, avec un anneau qui se vide.
func update_buffs(buffs: Dictionary) -> void:
	for id in buffs:
		var left: float = buffs[id]
		if not _buff_chips.has(id):
			var chip := W.BuffChip.new()
			_buffs_box.add_child(chip)
			_buff_chips[id] = chip
			_buff_max[id] = left
		_buff_max[id] = maxf(_buff_max[id], left)
		_buff_chips[id].set_state(BUFF_NAMES.get(id, id), BUFF_COLORS.get(id, GOLD), left, _buff_max[id])
	for id in _buff_chips.keys():
		if not buffs.has(id):
			_buff_chips[id].queue_free()
			_buff_chips.erase(id)
			_buff_max.erase(id)


## Court message au-dessus de la barre d'âmes quand on ramasse un objet.
func show_pickup(text: String, color: Color) -> void:
	_pickup_label.text = text
	_pickup_label.add_theme_color_override("font_color", color)
	_pickup_label.modulate.a = 1.0
	if _pickup_tween:
		_pickup_tween.kill()
	_pickup_tween = create_tween()
	_pickup_tween.tween_interval(1.6)
	_pickup_tween.tween_property(_pickup_label, "modulate:a", 0.0, 0.6)


## Fondu au noir (1.0) ou retour à l'image (0.0) ; fonctionne même en pause.
func fade(to: float, duration := 0.6) -> Signal:
	is_fading = to > 0.0
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", to, duration)
	return tween.finished


func _build_zone_ui() -> void:
	_zone_label = _label("", 16, BONE)
	add_child(_zone_label)
	_zone_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_label.offset_left = -300
	_zone_label.offset_right = 300
	_zone_label.offset_top = 50
	_zone_label.offset_bottom = 72

	_zone_hint = _label("", 14, BONE_DIM)
	add_child(_zone_hint)
	_zone_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_zone_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_hint.offset_left = -300
	_zone_hint.offset_right = 300
	_zone_hint.offset_top = 70
	_zone_hint.offset_bottom = 90

	_boss_root = Control.new()
	_boss_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_root)
	_boss_root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_boss_root.offset_left = -270
	_boss_root.offset_right = 270
	_boss_root.offset_top = 48
	_boss_root.offset_bottom = 92
	_boss_root.visible = false
	_boss_name = _label("", 20, Color(0.95, 0.45, 0.35))
	_boss_root.add_child(_boss_name)
	_boss_name.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.offset_bottom = 26
	_boss_bar = ProgressBar.new()
	_boss_bar.show_percentage = false
	_boss_root.add_child(_boss_bar)
	_boss_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_boss_bar.offset_top = 30
	_boss_bar.offset_bottom = 42
	_boss_bar.add_theme_stylebox_override("background", _frame_style())
	_boss_bar.add_theme_stylebox_override("fill", _bar_style(Color(0.75, 0.12, 0.08), 1))

	_buffs_box = HBoxContainer.new()
	_buffs_box.add_theme_constant_override("separation", 6)
	_buffs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(_buffs_box)
	_buffs_box.position = Vector2(ORB_SIZE * 0.85, -48)

	_pickup_label = _label("", 20, GOLD)
	add_child(_pickup_label)
	_pickup_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_pickup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pickup_label.offset_left = -300
	_pickup_label.offset_right = 300
	_pickup_label.offset_top = -236
	_pickup_label.offset_bottom = -206
	_pickup_label.modulate.a = 0.0

	# Voile noir des transitions, par-dessus tout le reste.
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ---------- dash ----------

## Case du dash : charges restantes, balayage de la prochaine charge quand il n'en
## reste aucune ; sinon un anneau fin montre la charge suivante.
func update_dash(left: int, total: int, progress: float) -> void:
	if left > 0:
		_dash_slot.set_cooldown(0.0, 1.0, left if total > 1 else -1)
	else:
		# Secondes inconnues ici : on affiche la part restante en balayage seulement.
		_dash_slot.set_cooldown(maxf(1.0 - progress, 0.001), 1.0, 0 if total > 1 else -1)


# ---------- sensations ----------

## Voile rouge bref quand le joueur est touché.
func flash_hurt(strength := 0.35) -> void:
	_hurt_flash.color.a = maxf(_hurt_flash.color.a, strength)
	var t := create_tween()
	t.tween_property(_hurt_flash, "color:a", 0.0, 0.35)


## Série d'ennemis abattus sans pause ; caché sous 5.
func update_combo(count: int) -> void:
	if count < 5:
		if _combo_label.visible and (_combo_tween == null or not _combo_tween.is_running()):
			_combo_label.visible = false
		return
	_combo_label.visible = true
	_combo_label.text = "Série  x%d" % count
	var color := GOLD
	if count >= 100:
		color = Color(1.0, 0.35, 0.25)
	elif count >= 50:
		color = Color(1.0, 0.6, 0.3)
	_combo_label.add_theme_color_override("font_color", color)
	_combo_label.add_theme_font_size_override("font_size", 22 + mini(count / 10, 14))
	_combo_label.pivot_offset = _combo_label.size * Vector2(1.0, 0.5)
	if _combo_tween:
		_combo_tween.kill()
	_combo_tween = create_tween()
	_combo_tween.tween_property(_combo_label, "scale", Vector2.ONE * 1.25, 0.04)
	_combo_tween.tween_property(_combo_label, "scale", Vector2.ONE, 0.12)


func _build_feel_ui() -> void:
	_combo_label = _label("", 22, GOLD)
	_stats_box.add_child(_combo_label)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.visible = false

	_hurt_flash = ColorRect.new()
	_hurt_flash.color = Color(0.6, 0.02, 0.0, 0.0)
	_hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hurt_flash)
	_hurt_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ---------- compétences ----------

var _skill_slots: Array = []


## Crée une case par compétence (et objet), à gauche du dash.
var _skills_shown: Array = []


func setup_skills(skills: Array) -> void:
	_skills_shown = skills
	for slot in _skill_slots:
		slot.queue_free()
	_skill_slots.clear()
	var actions := ["skill_1", "skill_2"]
	for i in skills.size():
		var action: String = skills[i].get("action", actions[mini(i, actions.size() - 1)])
		var slot := W.Slot.new(SLOT_SIDE)
		var col: Color = skills[i].get("color", GOLD)
		if action == "equipment":
			col = Color(0.75, 0.85, 0.55)
		var icon_id: String = ("eq_" if action == "equipment" else "") + str(skills[i].get("id", ""))
		slot.setup(skills[i].name, InputSetup.action_label(action), col, _skill_icon(icon_id))
		_slot_row.add_child(slot)
		_skill_slots.append(slot)
	# Le dash reste la dernière case.
	_slot_row.move_child(_dash_slot, -1)


## Icône d'un sort ou d'un objet (assets/textures/ui/skills/<id>.png), null si absente.
func _skill_icon(id: String) -> Texture2D:
	var path := SKILL_ICONS % id
	return load(path) if ResourceLoader.exists(path) else null


## `cooldowns` : secondes restantes ; `maxes` : recharge complète.
func update_skills(cooldowns: Array, maxes: Array) -> void:
	for i in mini(_skill_slots.size(), cooldowns.size()):
		_skill_slots[i].set_cooldown(cooldowns[i], maxes[i])


# ---------- grimoire des bénédictions ----------

## Affiche toutes les améliorations, avec les rangs obtenus dans cette partie.
func show_codex(levels: Dictionary, weapon_style: String) -> void:
	if _codex == null:
		_codex = preload("res://scripts/upgrade_codex.gd").new()
		add_child(_codex)
		_codex.closed.connect(func() -> void:
			_codex.visible = false
			(_pause_root.find_child("Resume", true, false) as Button).grab_focus())
	_codex.setup(levels, weapon_style, true)
	_codex.visible = true
