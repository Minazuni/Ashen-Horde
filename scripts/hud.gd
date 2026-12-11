extends CanvasLayer
## Affichage au style sombre : barre de vie, temps, ennemis abattus, barre d'âmes (XP),
## menu de montée de niveau et écran de fin. Reste actif pendant la pause.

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

var _health_bar: ProgressBar
var _health_label: Label
var _time_label: Label
var _kills_label: Label
var _xp_bar: ProgressBar
var _level_label: Label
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
var _buffs_label: Label
var _pickup_label: Label
var _pickup_tween: Tween
var _fade: ColorRect
var is_fading := false
var _dash_label: Label
var _dash_box: HBoxContainer
var _dash_pips: Array[ProgressBar] = []
var _hurt_flash: ColorRect
var _combo_label: Label
var _combo_tween: Tween
# HUD détaillé : niveau et régénération dans le bloc du héros, caractéristiques,
# âmes en chiffres, bénédictions obtenues en bas à gauche.
const Upgrades := preload("res://scripts/upgrades.gd")
const UpgradeIcon := preload("res://scripts/upgrade_icon.gd")
const STAT_ORDER := ["damage", "rate", "crit", "shots", "armor", "regen", "speed", "range"]
const STAT_NAMES := {"damage": "Dégâts", "rate": "Cadence", "crit": "Critique", "shots": "Tirs",
	"armor": "Armure", "regen": "Régén.", "speed": "Vitesse", "range": "Portée"}
## Rafraîchissement des chiffres détaillés (s) : inutile de recalculer à chaque image.
const DETAIL_INTERVAL := 0.25
var _hero_level: Label
var _regen_label: Label
var _stat_values := {}
var _xp_text: Label
var _blessings: HFlowContainer
var _blessings_key := ""
var _detail_next := 0

@onready var _game_over: Label = $GameOver


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_game_over.visible = false
	_build_top_bar()
	_build_xp_bar()
	_build_levelup_menu()
	_build_pause_menu()
	_build_toast()
	_build_dash_ui()
	# Touches changées dans les Paramètres : les textes « [E] » suivent.
	InputSetup.bindings_changed.connect(func() -> void:
		_dash_label.text = "Dash  [%s]" % InputSetup.action_labels("dash")
		if not _skills_shown.is_empty():
			setup_skills(_skills_shown))
	_build_feel_ui()
	_build_zone_ui()


func update_stats(health: float, max_health: float, elapsed: float, kills: int) -> void:
	_health_bar.max_value = max_health
	_health_bar.value = health
	_health_label.text = "%d / %d" % [ceili(health), int(max_health)]
	_time_label.text = _format_time(elapsed)
	# Rythme d'abattage, affiché après la première demi-minute (avant, il ne veut rien dire).
	if elapsed >= 30.0:
		_kills_label.text = "Abattus  %d   ·   %d / min" % [kills, roundi(kills / (elapsed / 60.0))]
	else:
		_kills_label.text = "Abattus  %d" % kills


func update_xp(xp: int, needed: int, level: int) -> void:
	_xp_bar.max_value = needed
	_xp_bar.value = xp
	_level_label.text = "Niveau %d" % level
	_hero_level.text = "Niv. %d" % level
	_xp_text.text = "%d / %d âmes" % [xp, needed]


## Caractéristiques actuelles du héros et bénédictions obtenues (appelé à chaque
## image, recalculé quatre fois par seconde).
func update_details(player: Node, weapon: Node, levels: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if now < _detail_next:
		return
	_detail_next = now + int(DETAIL_INTERVAL * 1000.0)
	var rate: float = weapon.fire_rate_multiplier * weapon.skill_rate_mult * weapon.cast_rate_mult
	var armor := 1.0 - float(player.armor_mult) * float(player.damage_taken_mult)
	var regen: float = player.health_regen + player.skill_regen
	_set_stat("damage", "%.1f" % (weapon.damage * weapon.damage_mult))
	_set_stat("rate", "×%.2f" % rate)
	_set_stat("crit", "%d %%" % roundi(weapon.crit_chance * 100.0))
	_set_stat("shots", "%d" % weapon.projectile_count + ("  +%d" % weapon.pierce if weapon.pierce > 0 else ""))
	_set_stat("armor", "%d %%" % roundi(armor * 100.0))
	_set_stat("regen", "%.1f/s" % regen)
	_set_stat("speed", "%.1f" % (player.move_speed * player.speed_multiplier))
	_set_stat("range", "%d m" % roundi(weapon.attack_range))
	_regen_label.text = "+%.1f/s" % regen if regen > 0.0 else ""
	_update_blessings(levels)


func _set_stat(id: String, text: String) -> void:
	var l: Label = _stat_values[id]
	if l.text != text:
		l.text = text


## Une petite icône par bénédiction obtenue, avec son rang ; reconstruite
## seulement quand la liste change (nouveau choix au passage de niveau).
func _update_blessings(levels: Dictionary) -> void:
	var key := str(levels)
	if key == _blessings_key:
		return
	_blessings_key = key
	for c in _blessings.get_children():
		c.queue_free()
	for id in levels:
		var rank: int = levels[id]
		if rank <= 0:
			continue
		var cat_id := Upgrades.category(id)
		var cat: Dictionary = Upgrades.CATEGORIES[cat_id]
		var icon: Control = UpgradeIcon.new()
		icon.kind = cat_id
		icon.color = cat.color
		icon.custom_minimum_size = Vector2(34, 34)
		icon.tooltip_text = "%s  (rang %d)" % [_upgrade_name(id), rank]
		var rank_label := _label(str(rank), 12, BONE)
		rank_label.add_theme_constant_override("outline_size", 4)
		icon.add_child(rank_label)
		rank_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		rank_label.offset_left = -12
		rank_label.offset_top = -16
		rank_label.offset_right = 2
		rank_label.offset_bottom = 2
		_blessings.add_child(icon)


func _upgrade_name(id: String) -> String:
	for list in [Upgrades.LIST, Upgrades.DIAMONDS]:
		for u in list:
			if u.id == id:
				return u.name
	return id


func show_game_over(elapsed: float, kills: int, level: int, unlocked: Array = [], zone := 1, ashes: Dictionary = {}) -> void:
	is_over = true
	_hide_levelup()
	if is_paused:
		toggle_pause()
	_game_over.visible = false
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


func _build_top_bar() -> void:
	# Bloc du héros en haut à gauche : classe et niveau, vie (avec régénération),
	# puis les caractéristiques actuelles en deux lignes.
	var panel := PanelContainer.new()
	var ps := _frame_style()
	ps.bg_color = Color(0.03, 0.03, 0.03, 0.55)
	ps.set_border_width_all(1)
	ps.content_margin_left = 12
	ps.content_margin_right = 12
	ps.content_margin_top = 8
	ps.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", ps)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.position = Vector2(16, 12)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	_class_label = _label("", 16, GOLD)
	_class_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_class_label)
	_hero_level = _label("Niv. 1", 16, BONE)
	head.add_child(_hero_level)

	_health_bar = ProgressBar.new()
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(440, 26)
	_health_bar.add_theme_stylebox_override("background", _frame_style())
	_health_bar.add_theme_stylebox_override("fill", _bar_style(BLOOD, 1))
	box.add_child(_health_bar)
	# Les PV s'écrivent dans la barre elle-même, la régénération à droite.
	_health_label = _label("", 16, BONE)
	_health_bar.add_child(_health_label)
	_health_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_regen_label = _label("", 12, Color(0.6, 0.95, 0.6))
	_health_bar.add_child(_regen_label)
	_regen_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_regen_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_regen_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_regen_label.offset_right = -8

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	box.add_child(grid)
	for id in STAT_ORDER:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.custom_minimum_size = Vector2(98, 0)
		grid.add_child(cell)
		cell.add_child(_label(STAT_NAMES[id], 12, BONE_DIM))
		var value := _label("—", 13, BONE)
		cell.add_child(value)
		_stat_values[id] = value

	# Temps au centre.
	_time_label = _label("00:00", 26, BONE)
	add_child(_time_label)
	_time_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.offset_left = -80
	_time_label.offset_right = 80
	_time_label.offset_top = 14
	_time_label.offset_bottom = 50

	# Ennemis abattus à droite.
	_kills_label = _label("Abattus  0", 18, BONE_DIM)
	add_child(_kills_label)
	_kills_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_kills_label.offset_left = -260
	_kills_label.offset_right = -24
	_kills_label.offset_top = 18
	_kills_label.offset_bottom = 44


func _build_xp_bar() -> void:
	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	add_child(_xp_bar)
	_xp_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_xp_bar.offset_left = 200
	_xp_bar.offset_right = -200
	_xp_bar.offset_top = -28
	_xp_bar.offset_bottom = -18
	_xp_bar.add_theme_stylebox_override("background", _frame_style())
	_xp_bar.add_theme_stylebox_override("fill", _bar_style(SOUL, 1))
	_xp_bar.max_value = 5
	_xp_bar.value = 0

	_level_label = _label("Niveau 1", 18, GOLD)
	add_child(_level_label)
	_level_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.offset_left = -100
	_level_label.offset_right = 100
	_level_label.offset_top = -58
	_level_label.offset_bottom = -32

	# Âmes en chiffres, au-dessus du bout droit de la barre.
	_xp_text = _label("", 13, SOUL.lerp(BONE, 0.3))
	add_child(_xp_text)
	_xp_text.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_xp_text.offset_left = -420
	_xp_text.offset_right = -200
	_xp_text.offset_top = -50
	_xp_text.offset_bottom = -30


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
	_toast.offset_top = 90
	_toast.offset_bottom = 160
	_toast.visible = false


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


func update_boss(health: float, max_health: float) -> void:
	_boss_bar.max_value = max_health
	_boss_bar.value = health


func hide_boss() -> void:
	_boss_root.visible = false
	_zone_label.visible = true
	_zone_hint.visible = true


## Bonus temporaires actifs (id -> secondes restantes), en bas à gauche.
func update_buffs(buffs: Dictionary) -> void:
	var lines := []
	for id in buffs:
		lines.append("%s  %.1f s" % [BUFF_NAMES.get(id, id), buffs[id]])
	_buffs_label.text = "\n".join(lines)
	if buffs.size() == 1:
		_buffs_label.add_theme_color_override("font_color", BUFF_COLORS.get(buffs.keys()[0], GOLD))
	else:
		_buffs_label.add_theme_color_override("font_color", GOLD)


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

	# En bas à gauche : bonus temporaires, puis les bénédictions obtenues (la pile
	# grandit vers le haut).
	var corner := VBoxContainer.new()
	corner.alignment = BoxContainer.ALIGNMENT_END
	corner.add_theme_constant_override("separation", 6)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	corner.offset_left = 20
	corner.offset_right = 320
	corner.offset_top = -200
	corner.offset_bottom = -40
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_buffs_label = _label("", 18, GOLD)
	_buffs_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	corner.add_child(_buffs_label)
	_blessings = HFlowContainer.new()
	_blessings.add_theme_constant_override("h_separation", 4)
	_blessings.add_theme_constant_override("v_separation", 4)
	_blessings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(_blessings)

	_pickup_label = _label("", 20, GOLD)
	add_child(_pickup_label)
	_pickup_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_pickup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pickup_label.offset_left = -300
	_pickup_label.offset_right = 300
	_pickup_label.offset_top = -96
	_pickup_label.offset_bottom = -66
	_pickup_label.modulate.a = 0.0

	# Voile noir des transitions, par-dessus tout le reste.
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ---------- dash ----------

## Une jauge par charge : pleine = prête, la suivante se remplit pendant la recharge.
func update_dash(left: int, total: int, progress: float) -> void:
	while _dash_pips.size() < total:
		var pip := ProgressBar.new()
		pip.show_percentage = false
		pip.custom_minimum_size = Vector2(34, 10)
		pip.max_value = 1.0
		pip.add_theme_stylebox_override("background", _frame_style())
		pip.add_theme_stylebox_override("fill", _bar_style(GOLD, 1))
		_dash_box.add_child(pip)
		_dash_pips.append(pip)
	for i in _dash_pips.size():
		if i < left:
			_dash_pips[i].value = 1.0
		elif i == left:
			_dash_pips[i].value = progress
		else:
			_dash_pips[i].value = 0.0
		_dash_pips[i].modulate = Color.WHITE if i < left else Color(1, 1, 1, 0.55)


func _build_dash_ui() -> void:
	# Lettre réellement imprimée sur la touche (A en AZERTY, Q en QWERTY).
	var key := InputSetup.action_labels("dash")
	_dash_label = _label("Dash  [%s]" % key, 15, BONE_DIM)
	add_child(_dash_label)
	_dash_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_dash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dash_label.offset_left = -190
	_dash_label.offset_right = -24
	_dash_label.offset_top = -66
	_dash_label.offset_bottom = -46
	_dash_box = HBoxContainer.new()
	_dash_box.alignment = BoxContainer.ALIGNMENT_END
	_dash_box.add_theme_constant_override("separation", 6)
	add_child(_dash_box)
	_dash_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_dash_box.offset_left = -190
	_dash_box.offset_right = -24
	_dash_box.offset_top = -40
	_dash_box.offset_bottom = -28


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
	add_child(_combo_label)
	_combo_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.offset_left = -300
	_combo_label.offset_right = -24
	_combo_label.offset_top = 46
	_combo_label.offset_bottom = 84
	_combo_label.visible = false

	_hurt_flash = ColorRect.new()
	_hurt_flash.color = Color(0.6, 0.02, 0.0, 0.0)
	_hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hurt_flash)
	_hurt_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ---------- compétences ----------

var _skill_box: HBoxContainer
var _skill_slots: Array = []


## Crée une case par compétence, au-dessus du dash : touche, nom et recharge.
var _skills_shown: Array = []


func setup_skills(skills: Array) -> void:
	_skills_shown = skills
	if _skill_box == null:
		_skill_box = HBoxContainer.new()
		_skill_box.alignment = BoxContainer.ALIGNMENT_END
		_skill_box.add_theme_constant_override("separation", 10)
		add_child(_skill_box)
		_skill_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_skill_box.offset_left = -600
		_skill_box.offset_right = -24
		_skill_box.offset_top = -124
		_skill_box.offset_bottom = -76
		# Les cases (plus larges avec la recharge en secondes) poussent vers la gauche.
		_skill_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	for slot in _skill_slots:
		slot.panel.queue_free()
	_skill_slots.clear()
	var actions := ["skill_1", "skill_2"]
	for i in skills.size():
		var action: String = skills[i].get("action", actions[mini(i, actions.size() - 1)])
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(180, 44)
		panel.add_theme_stylebox_override("panel", _frame_style())
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		var key := InputSetup.action_label(action)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var title := _label("[%s]  %s" % [key, skills[i].name], 15, GOLD)
		title.tooltip_text = skills[i].desc
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		# Recharge restante en secondes, ou « Prêt ».
		var cd := _label("Prêt", 13, SOUL)
		row.add_child(cd)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		bar.max_value = 1.0
		bar.add_theme_stylebox_override("background", _frame_style())
		bar.add_theme_stylebox_override("fill", _bar_style(skills[i].get("color", GOLD) if skills[i].has("action") else GOLD, 1))
		box.add_child(bar)
		_skill_box.add_child(panel)
		_skill_slots.append({"panel": panel, "title": title, "bar": bar, "cd": cd})


## `cooldowns` : secondes restantes ; `maxes` : recharge complète.
func update_skills(cooldowns: Array, maxes: Array) -> void:
	for i in _skill_slots.size():
		var slot: Dictionary = _skill_slots[i]
		var left: float = cooldowns[i]
		var ready := left <= 0.0
		var value := 1.0 if ready else snappedf(1.0 - left / maxf(maxes[i], 0.01), 0.01)
		if not is_equal_approx(slot.bar.value, value):
			slot.bar.value = value
		# Texte changé seulement au dixième de seconde près (pas à chaque image).
		var cd_text := "Prêt" if ready else ("%.1f s" % left if left < 10.0 else "%d s" % ceili(left))
		if slot.cd.text != cd_text:
			slot.cd.text = cd_text
		# Couleurs changées seulement quand l'état change : les modifier à chaque
		# image forçait l'interface à se recalculer.
		if slot.get("ready") != ready:
			slot.ready = ready
			slot.panel.modulate = Color.WHITE if ready else Color(1, 1, 1, 0.6)
			slot.title.add_theme_color_override("font_color", GOLD if ready else BONE_DIM)
			slot.cd.add_theme_color_override("font_color", SOUL if ready else BONE)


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
