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

var is_over := false
var is_choosing := false
var is_paused := false
## Le menu pause demande le grimoire : main.gd y répond avec show_codex().
signal codex_requested
## Bouton « Relancer » du menu de montée de niveau.
signal reroll_requested
var _codex: Control

var _health_bar: ProgressBar
var _health_label: Label
var _time_label: Label
var _kills_label: Label
var _xp_bar: ProgressBar
var _level_label: Label
var _levelup_root: Control
var _levelup_title: Label
var _choice_buttons: Array[Button] = []
var _choice_options: Array[Dictionary] = []
var _reroll_button: Button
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
	_build_feel_ui()
	_build_zone_ui()


func update_stats(health: float, max_health: float, elapsed: float, kills: int) -> void:
	_health_bar.max_value = max_health
	_health_bar.value = health
	_health_label.text = "%d / %d" % [ceili(health), int(max_health)]
	_time_label.text = _format_time(elapsed)
	_kills_label.text = "Abattus  %d" % kills


func update_xp(xp: int, needed: int, level: int) -> void:
	_xp_bar.max_value = needed
	_xp_bar.value = xp
	_level_label.text = "Niveau %d" % level


func show_game_over(elapsed: float, kills: int, level: int, unlocked: Array = [], zone := 1) -> void:
	is_over = true
	_hide_levelup()
	var text := "TU AS SUCCOMBÉ\n\n%s  ·  zone %d  ·  niveau %d  ·  %d abattus" % [_format_time(elapsed), zone, level, kills]
	for class_name_text in unlocked:
		text += "\n\nDébloqué — %s" % class_name_text
	text += "\n\nR pour te relever     ·     Échap pour revenir au menu"
	_game_over.text = text
	_game_over.visible = true


## Affiche le choix d'améliorations. `options` : entrées de Upgrades.LIST,
## `levels` : niveau actuel de chaque amélioration, `on_choose(id)` appelé au choix.
func show_level_up(level: int, options: Array, levels: Dictionary, on_choose: Callable, rerolls := 0) -> void:
	_reroll_button.text = "Relancer les propositions   [T]   ·   %d restante%s" % [rerolls, "s" if rerolls > 1 else ""]
	_reroll_button.disabled = rerolls <= 0
	is_choosing = true
	_on_choose = on_choose
	_levelup_title.text = "NIVEAU %d" % level
	_choice_options.clear()
	for i in _choice_buttons.size():
		var button := _choice_buttons[i]
		if i < options.size():
			var u: Dictionary = options[i]
			var current: int = levels.get(u.id, 0)
			var tag := "inédit" if u.diamond else ("nouveau" if current == 0 else "rang %d → %d" % [current, current + 1])
			var gem := "◆ " if u.diamond else ""
			button.text = "%d   %s%s   ·   %s   ·   %s\n      %s" % [i + 1, gem, u.name, u.rarity_name.to_upper(), tag, u.desc]
			_style_choice(button, u.rarity, u.color)
			button.visible = true
			_choice_options.append(u)
		else:
			button.visible = false
	_levelup_root.visible = true
	_choice_buttons[0].grab_focus()


## Couleurs d'une carte selon sa rareté (bronze, argent, or, diamant).
func _style_choice(button: Button, rarity: String, color: Color) -> void:
	var width := {"bronze": 1, "silver": 2, "gold": 2, "diamond": 3}.get(rarity, 1) as int
	var bg := Color(0.09, 0.08, 0.07).lerp(color, 0.06 if rarity == "bronze" else 0.12)
	if rarity == "diamond":
		bg = Color(0.05, 0.1, 0.13)
	for state in ["normal", "hover", "focus", "pressed"]:
		var s := _button_style(bg.lightened(0.06) if state != "normal" else bg, color if state != "normal" else color.darkened(0.25))
		s.set_border_width_all(width + (1 if state != "normal" else 0))
		if rarity == "diamond" or rarity == "gold":
			s.shadow_color = Color(color, 0.35 if rarity == "diamond" else 0.2)
			s.shadow_size = 10 if rarity == "diamond" else 5
		button.add_theme_stylebox_override(state, s)
	var text_color := BONE if rarity == "bronze" else color.lerp(BONE, 0.25)
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", color.lightened(0.2))
	button.add_theme_color_override("font_focus_color", color.lightened(0.2))
	button.add_theme_color_override("font_pressed_color", color.lightened(0.2))


func _choose(index: int) -> void:
	if not is_choosing or index >= _choice_options.size():
		return
	var option: Dictionary = _choice_options[index]
	_hide_levelup()
	Sound.play("pickup" if option.get("diamond", false) else "click")
	_on_choose.call(option)


func _reroll() -> void:
	if is_choosing and not _reroll_button.disabled:
		Sound.play("reroll")
		reroll_requested.emit()


func _hide_levelup() -> void:
	is_choosing = false
	_levelup_root.visible = false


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
		# Touches physiques 1/2/3 (rangée du haut, sans Maj en AZERTY) ou pavé numérique.
		var keys := [KEY_1, KEY_2, KEY_3]
		var pad := [KEY_KP_1, KEY_KP_2, KEY_KP_3]
		for i in 3:
			if event.physical_keycode == keys[i] or event.keycode == pad[i]:
				_choose(i)
				get_viewport().set_input_as_handled()
				return
		if event.physical_keycode == KEY_T:
			_reroll()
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
	# Barre de vie en haut à gauche.
	_health_bar = ProgressBar.new()
	_health_bar.show_percentage = false
	add_child(_health_bar)
	_health_bar.position = Vector2(24, 24)
	_health_bar.size = Vector2(320, 16)
	_health_bar.add_theme_stylebox_override("background", _frame_style())
	_health_bar.add_theme_stylebox_override("fill", _bar_style(BLOOD, 1))
	_health_label = _label("", 14, BONE_DIM)
	add_child(_health_label)
	_health_label.position = Vector2(26, 42)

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


func _build_levelup_menu() -> void:
	_levelup_root = Control.new()
	add_child(_levelup_root)
	_levelup_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_levelup_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_levelup_root.visible = false

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	_levelup_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_levelup_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.045, 0.04, 0.96)
	style.border_color = BRONZE
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(28)
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 18
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	_levelup_title = _label("", 34, GOLD)
	_levelup_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_levelup_title)

	var subtitle := _label("Choisis une bénédiction  ·  clic ou touches 1, 2, 3  ·  T pour relancer", 15, BONE_DIM)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	var sep := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = BRONZE
	line.thickness = 1
	sep.add_theme_stylebox_override("separator", line)
	box.add_child(sep)

	for i in 3:
		var button := Button.new()
		button.custom_minimum_size = Vector2(620, 76)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 18)
		button.add_theme_color_override("font_color", BONE)
		button.add_theme_color_override("font_hover_color", GOLD)
		button.add_theme_color_override("font_focus_color", GOLD)
		button.add_theme_color_override("font_pressed_color", GOLD)
		button.add_theme_stylebox_override("normal", _button_style(Color(0.09, 0.08, 0.07), Color(0.25, 0.2, 0.14)))
		button.add_theme_stylebox_override("hover", _button_style(Color(0.14, 0.11, 0.08), GOLD))
		button.add_theme_stylebox_override("focus", _button_style(Color(0.12, 0.1, 0.08), GOLD))
		button.add_theme_stylebox_override("pressed", _button_style(Color(0.18, 0.13, 0.08), GOLD))
		button.pressed.connect(_choose.bind(i))
		box.add_child(button)
		_choice_buttons.append(button)

	_reroll_button = Button.new()
	_reroll_button.custom_minimum_size = Vector2(0, 42)
	_reroll_button.add_theme_font_size_override("font_size", 16)
	_reroll_button.add_theme_color_override("font_color", BONE)
	_reroll_button.add_theme_color_override("font_hover_color", GOLD)
	_reroll_button.add_theme_color_override("font_focus_color", GOLD)
	_reroll_button.add_theme_color_override("font_disabled_color", Color(BONE_DIM, 0.5))
	_reroll_button.add_theme_stylebox_override("normal", _button_style(Color(0.07, 0.065, 0.06), Color(0.3, 0.24, 0.16)))
	_reroll_button.add_theme_stylebox_override("hover", _button_style(Color(0.12, 0.1, 0.08), GOLD))
	_reroll_button.add_theme_stylebox_override("focus", _button_style(Color(0.12, 0.1, 0.08), GOLD))
	_reroll_button.add_theme_stylebox_override("pressed", _button_style(Color(0.16, 0.12, 0.08), GOLD))
	_reroll_button.add_theme_stylebox_override("disabled", _button_style(Color(0.05, 0.05, 0.045), Color(0.18, 0.16, 0.13)))
	_reroll_button.pressed.connect(_reroll)
	box.add_child(_reroll_button)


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
	get_tree().paused = is_paused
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

	_class_label = _label("", 14, BONE_DIM)
	add_child(_class_label)
	_class_label.position = Vector2(26, 66)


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

	_buffs_label = _label("", 18, GOLD)
	add_child(_buffs_label)
	_buffs_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_buffs_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_buffs_label.offset_left = 24
	_buffs_label.offset_right = 260
	_buffs_label.offset_top = -110
	_buffs_label.offset_bottom = -40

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
	var key := OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(KEY_Q))
	_dash_label = _label("Dash  [%s / Maj]" % key, 15, BONE_DIM)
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
func setup_skills(skills: Array) -> void:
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
	for slot in _skill_slots:
		slot.panel.queue_free()
	_skill_slots.clear()
	var keys := [KEY_E, KEY_R]
	for i in skills.size():
		var keycode: int = skills[i].get("key", keys[mini(i, keys.size() - 1)])
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(180, 44)
		panel.add_theme_stylebox_override("panel", _frame_style())
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		var key := OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(keycode))
		var title := _label("[%s]  %s" % [key, skills[i].name], 15, GOLD)
		title.tooltip_text = skills[i].desc
		box.add_child(title)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		bar.max_value = 1.0
		bar.add_theme_stylebox_override("background", _frame_style())
		bar.add_theme_stylebox_override("fill", _bar_style(skills[i].get("color", GOLD) if skills[i].has("key") else GOLD, 1))
		box.add_child(bar)
		_skill_box.add_child(panel)
		_skill_slots.append({"panel": panel, "title": title, "bar": bar})


## `cooldowns` : secondes restantes ; `maxes` : recharge complète.
func update_skills(cooldowns: Array, maxes: Array) -> void:
	for i in _skill_slots.size():
		var slot: Dictionary = _skill_slots[i]
		var left: float = cooldowns[i]
		var ready := left <= 0.0
		var value := 1.0 if ready else snappedf(1.0 - left / maxf(maxes[i], 0.01), 0.01)
		if not is_equal_approx(slot.bar.value, value):
			slot.bar.value = value
		# Couleurs changées seulement quand l'état change : les modifier à chaque
		# image forçait l'interface à se recalculer.
		if slot.get("ready") != ready:
			slot.ready = ready
			slot.panel.modulate = Color.WHITE if ready else Color(1, 1, 1, 0.6)
			slot.title.add_theme_color_override("font_color", GOLD if ready else BONE_DIM)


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
